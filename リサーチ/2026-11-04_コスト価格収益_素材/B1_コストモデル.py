#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
B1_コストモデル.py  予定ツクルンジャー ランニングコストモデル（2026-11-04・Claude Code コスト算出担当）
再現:  python3 B1_コストモデル.py      標準ライブラリのみ・乱数なし・外部通信なし
出力:  B1_result.json（同じフォルダ）と、標準出力に主要な表

前提（本人の指示 2026-11-04）: Vercel Pro 以上 / Supabase Pro 以上の有料プランを使う。為替は A2 の 157.80 円/ドル。
単価の出典は A2_公式価格_確認済み.md（公式ページ、確認日 2026-11-04）。使用量の置きは全て【仮定】または【推計】で、
各行に区分を付ける。実測（Google Cloud の SKU 別リクエスト数、pg_database_size、Supabase/Vercel の使用量画面）で置き換えること。

区分:  公式=A2 で公式ページ確認 / 前回確認=2026-11-03 資料 / 推計=計算 / 仮定=根拠を述べた置き / 不明=確認できず
"""
import json
import os
import copy

HERE = os.path.dirname(os.path.abspath(__file__))
FX = 157.80                         # 円/ドル  A2 §0（三菱UFJ 公示相場 TTS158.80/TTB156.80 の中値。当日値は取得できず 11-02 の値）
NS = [1, 5, 10, 20, 50, 100]        # 契約会社数
MONTHS_AMORT = 36                   # 一回費の月割に使う期間（仮定）

# --------------------------------------------------------------------------------------------
# 公式単価（A2 から。ドル）
# --------------------------------------------------------------------------------------------
P = dict(
    vercel_seat=20.0,               # Pro 1席目を含む 20 ドル、追加席 20 ドル（A2 §1-1 公式）
    vercel_credit=20.0,             # 月 20 ドルの利用クレジット
    vercel_fdt_incl_gb=1000.0, vercel_fdt_per_gb=0.16,        # 東京 hnd1（A2 §1-2）
    vercel_cdn_incl_req=1_000_000, vercel_cdn_per_m=2.60,     # 枠は 10M/1M で食い違い（不確実）→ 保守的に 1M
    vercel_fn_per_m=0.60, vercel_cpu_per_h=0.202, vercel_mem_per_gbh=0.0167,
    sb_pro=25.0, sb_credit=10.0,
    sb_compute={"Micro": 10.0, "Small": 15.0, "Medium": 60.0},   # 月額ドル（A2 §2-2）
    sb_pitr7=100.0,                 # PITR 7 日（Small 以上が必須）
    sb_db_incl_gb=8.0, sb_db_per_gb=0.125,
    sb_sto_incl_gb=100.0, sb_sto_per_gb=0.0213,
    sb_egr_incl_gb=250.0, sb_egr_per_gb=0.09,
    sb_edge_incl=2_000_000, sb_edge_per_m=2.0,
    sb_mau_incl=100_000, sb_mau_per=0.00325,
    # Google Maps（A2 §3）  1,000 リクエストあたりドル。段: 〜10万 / 〜50万 / 〜100万 / 〜500万 / 超
    maps_tiers_edges=[100_000, 500_000, 1_000_000, 5_000_000, 1e18],
    geo_ess=[5.00, 4.00, 3.00, 1.50, 0.38], geo_free=10_000,
    route_ess=[5.00, 4.00, 3.00, 1.50, 0.38], route_ess_free=10_000,
    route_pro=[10.00, 8.00, 6.00, 3.00, 0.75], route_pro_free=5_000,
    route_ent=[15.00, 12.00, 9.00, 4.50, 1.14], route_ent_free=1_000,
    # メール（Resend）
    resend_free_month=3000, resend_free_day=100, resend_pro20=(20.0, 50_000), resend_pro35=(35.0, 100_000), resend_over_per_k=0.90,
    # その他
    apple_year=99.0, google_once=25.0, domain_com_year=16.0, domain_jp_year=54.0,
    openmeteo_std=29.0,             # 2023 年の公式投稿ベースで不確実（A2 §4）
    uptime_solo=10.0, sentry_team=29.0, freshdesk=23.0,  # 前回確認（02）。Freshdesk 19 ドルは年払い、月払いは約2割高→23
    ext_backup=1.0,                 # 日次ダンプの外部保管（仮定）
    # Anthropic（A2 §7）  1 ターンの円（日本語 +30% 込み）
    ai_turn_sonnet55=2.0, ai_turn_haiku55=0.10,
    # 決済（A2 §8-1）
    card_rate=0.036 + 0.007, inv_rate=0.004 + 0.015,   # カード 3.6%+Billing 0.7% / Invoicing 0.4%+振込 1.5%（1.5% は読取り不確実）
    store_rate=0.15,
)

# --------------------------------------------------------------------------------------------
# シナリオ（使用量・方針の置き。全て【仮定】。根拠は B1_コスト算出.md §2）
# --------------------------------------------------------------------------------------------
BASE = dict(
    name="基本",
    users_per_co=8,                 # 1社の登録人数。本番自社は約4名（事実メモ）。顧客は 5〜30 人想定の中央付近
    codes_per_user=4,               # 6 桁コードの送信数/人/月
    invites_per_user=0.25,          # 招待・再送の月平均/人（入退社・再送）
    searches_per_co=100,            # 1社が 1 か月に行う「調べ物」の回数（1 調べ物 = Geocoding×2 + Routes×1）
    daily_cap_per_co=30,            # アプリ側の会社ごと日次上限（実値は不明。仮置き）。月の上限 = ×30日
    route_sku="Enterprise",         # 通行料(TOLLS)を使うため Enterprise 課金（A2 §3-3）
    db_mb_per_co_year=15.0, db_years=2.0, db_base_mb=50.0,     # DB 増加 15MB/社/年、24 か月分、土台 50MB
    photo_gb_per_co=1.0,            # 現場の写真ライブラリ（Storage）1社あたり累計 GB
    egress_mb_per_user=150.0,       # Supabase 通信量 MB/人/月（写真・PDF 含む）
    edge_calls_per_user=1500,       # Supabase Edge 呼出 回/人/月（会社の予定の通信は Edge 経由と仮定）
    vercel_mb_per_user=50.0, vercel_req_per_user=300, vercel_invoc_per_user=200,
    vercel_cpu_s=0.15, vercel_mem_gb=0.25, vercel_mem_s=0.25,
    seats=1,
    # Supabase の構成方針: [(N の下限, サイズ)]、PITR を入れる N の下限（None=入れない）
    compute_policy=[(1, "Micro"), (11, "Small"), (61, "Medium")], pitr_from=20,
    domain="com", domains=1,
    workspace_jpy=800,              # 問合せ専用メールボックス 1 席（Google Workspace Business Starter 800円/月・A3）
    monitor_from=10,                # この N 以上で UptimeRobot Solo + Sentry Team を契約
    helpdesk_from=10,
    ai_inq_per_co=3, ai_turns=4, ai_model="sonnet", ai_ops_jpy=2000,   # サポートAI: 問合せ/社/月、往復数、AI運用(障害要約等)の固定円
    ins_year_jpy=120_000, ins_step=[(50, 1.5), (100, 2.5)],            # 保険 年額と、売上増に伴う上積み倍率（N の下限, 倍率）
    tax_month_jpy=8_000,            # 税理士・会計の増分/月（仮定）
    tax_year_once_jpy=0,
    openmeteo=True,
    arpu_ex_tax=4980, card_share=0.60, store_share=0.0,
    onetime=dict(legal=100_000, tm=29_200, vuln_from=None, vuln=0),
    vat_nondeductible=False,        # True: 仕入税額控除なし(免税事業者等) → 海外SaaS等に +10%
)

PESS = copy.deepcopy(BASE)
PESS.update(name="悲観", users_per_co=15, codes_per_user=10, invites_per_user=0.5, searches_per_co=300, db_mb_per_co_year=40.0,
            photo_gb_per_co=4.0, egress_mb_per_user=500.0, edge_calls_per_user=6000, vercel_mb_per_user=200.0,
            vercel_req_per_user=1500, vercel_invoc_per_user=1000, seats=2,
            compute_policy=[(1, "Small"), (21, "Medium")], pitr_from=1,
            workspace_jpy=1600, monitor_from=5, helpdesk_from=5, ai_inq_per_co=8, ai_turns=6, ai_ops_jpy=5000,
            ins_year_jpy=300_000, tax_month_jpy=20_000, domains=2,
            onetime=dict(legal=150_000, tm=29_200, vuln_from=20, vuln=500_000))
OPT = copy.deepcopy(BASE)
OPT.update(name="楽観", users_per_co=5, codes_per_user=2, invites_per_user=0.1, searches_per_co=30, db_mb_per_co_year=5.0,
           photo_gb_per_co=0.3, egress_mb_per_user=50.0, edge_calls_per_user=500, vercel_mb_per_user=20.0,
           vercel_req_per_user=100, vercel_invoc_per_user=50, seats=1, route_sku="Pro",
           compute_policy=[(1, "Micro"), (31, "Small"), (151, "Medium")], pitr_from=None,
           workspace_jpy=0, monitor_from=20, helpdesk_from=20, ai_inq_per_co=1, ai_turns=3, ai_ops_jpy=1000,
           ins_year_jpy=50_000, tax_month_jpy=3_000, openmeteo=False, domains=1,
           onetime=dict(legal=50_000, tm=0, vuln_from=None, vuln=0))
SCEN = {"悲観": PESS, "基本": BASE, "楽観": OPT}


# --------------------------------------------------------------------------------------------
# 部品
# --------------------------------------------------------------------------------------------
def tiered(req, free, rates):
    """月間リクエスト数 req から無料枠 free を引いた分に、1,000件あたりの段階単価を掛ける（ドル）"""
    left = max(0.0, req - free)
    cost, prev = 0.0, 0.0
    for edge, r in zip(P["maps_tiers_edges"], rates):
        take = max(0.0, min(left, edge) - prev)
        cost += take / 1000.0 * r
        prev = edge
        if left <= edge:
            break
    return cost


def route_params(sku):
    return {"Essentials": (P["route_ess"], P["route_ess_free"]), "Pro": (P["route_pro"], P["route_pro_free"]),
            "Enterprise": (P["route_ent"], P["route_ent_free"])}[sku]


def compute_size(N, s):
    size = s["compute_policy"][0][1]
    for lo, sz in s["compute_policy"]:
        if N >= lo:
            size = sz
    if s["pitr_from"] is not None and N >= s["pitr_from"] and size == "Micro":
        size = "Small"              # PITR は Small 以上が必須
    return size


def usage(N, s):
    """N 社の月間使用量"""
    U = N * s["users_per_co"]
    searches_co = min(s["searches_per_co"], s["daily_cap_per_co"] * 30)
    searches = N * searches_co
    emails = U * s["codes_per_user"] + U * s["invites_per_user"]
    return dict(
        users=U, searches=searches, geo_req=2 * searches, route_req=searches,
        emails=emails, emails_day_peak=emails / 22.0 * 2.0,    # 営業日 22 日、ピーク日は平均の 2 倍（仮定）
        db_gb=(s["db_base_mb"] + N * s["db_mb_per_co_year"] * s["db_years"]) / 1024.0,
        sto_gb=N * s["photo_gb_per_co"],
        egr_gb=U * s["egress_mb_per_user"] / 1024.0,
        edge=U * s["edge_calls_per_user"] + 3 * searches,      # geo_route は 1 調べ物で 3 回
        mau=U,
        v_fdt_gb=U * s["vercel_mb_per_user"] / 1024.0, v_req=U * s["vercel_req_per_user"], v_inv=U * s["vercel_invoc_per_user"],
    )


def cost_usd_metered(N, s, free=True):
    """従量部分（ドル）。free=False なら無料枠・含有枠を無視して全量課金した場合"""
    u = usage(N, s)
    rp, rfree = route_params(s["route_sku"])
    f = (lambda x: x) if free else (lambda x: 0.0)
    out = {}
    out["maps_geo"] = tiered(u["geo_req"], f(P["geo_free"]), P["geo_ess"])
    out["maps_route"] = tiered(u["route_req"], f(rfree), rp)
    out["sb_db"] = max(0.0, u["db_gb"] - f(P["sb_db_incl_gb"])) * P["sb_db_per_gb"]
    out["sb_sto"] = max(0.0, u["sto_gb"] - f(P["sb_sto_incl_gb"])) * P["sb_sto_per_gb"]
    out["sb_egr"] = max(0.0, u["egr_gb"] - f(P["sb_egr_incl_gb"])) * P["sb_egr_per_gb"]
    out["sb_edge"] = max(0.0, u["edge"] - f(P["sb_edge_incl"])) / 1e6 * P["sb_edge_per_m"]
    out["sb_mau"] = max(0.0, u["mau"] - f(P["sb_mau_incl"])) * P["sb_mau_per"]
    vusage = (max(0.0, u["v_fdt_gb"] - f(P["vercel_fdt_incl_gb"])) * P["vercel_fdt_per_gb"]
              + max(0.0, u["v_req"] - f(P["vercel_cdn_incl_req"])) / 1e6 * P["vercel_cdn_per_m"]
              + u["v_inv"] / 1e6 * P["vercel_fn_per_m"]
              + u["v_inv"] * s["vercel_cpu_s"] / 3600.0 * P["vercel_cpu_per_h"]
              + u["v_inv"] * s["vercel_mem_gb"] * s["vercel_mem_s"] / 3600.0 * P["vercel_mem_per_gbh"])
    out["vercel_usage_gross"] = vusage
    out["vercel_usage_billed"] = max(0.0, vusage - (P["vercel_credit"] if free else 0.0))
    return out, u


def resend_usd(u):
    m, d = u["emails"], u["emails_day_peak"]
    if m <= P["resend_free_month"] and d <= P["resend_free_day"]:
        return 0.0
    if m <= P["resend_pro20"][1]:
        return P["resend_pro20"][0]
    if m <= P["resend_pro35"][1]:
        return P["resend_pro35"][0]
    return P["resend_pro35"][0] + (m - P["resend_pro35"][1]) / 1000.0 * P["resend_over_per_k"]


def ai_support_jpy(N, s):
    per = P["ai_turn_sonnet55"] if s["ai_model"] == "sonnet" else P["ai_turn_haiku55"]
    return N * s["ai_inq_per_co"] * s["ai_turns"] * per


def monthly(N, s):
    """N 社のときの月額（円）。戻り: 各行（円/月）と合計"""
    met, u = cost_usd_metered(N, s)
    size = compute_size(N, s)
    pitr = (s["pitr_from"] is not None and N >= s["pitr_from"])
    vat = 1.10 if s["vat_nondeductible"] else 1.0
    L = {}
    # --- 固定（社数に関係なくかかる）
    L["Vercel Pro 基本料(席)"] = s["seats"] * P["vercel_seat"] * FX
    L["Supabase Pro 基本料"] = P["sb_pro"] * FX
    L["Supabase コンピュート差額"] = max(0.0, P["sb_compute"][size] - P["sb_credit"]) * FX
    L["Supabase PITR 7日"] = (P["sb_pitr7"] if pitr else 0.0) * FX
    dom = (P["domain_com_year"] if s["domain"] == "com" else P["domain_jp_year"]) * s["domains"]
    L["ドメイン(月割)"] = dom / 12.0 * FX
    L["Apple Developer(月割)"] = P["apple_year"] / 12.0 * FX
    L["Google Play 登録(36か月割)"] = P["google_once"] / MONTHS_AMORT * FX
    L["問合せ用メールボックス"] = s["workspace_jpy"] * 1.0
    L["天気API Open-Meteo 商用"] = (P["openmeteo_std"] if s["openmeteo"] else 0.0) * FX
    L["稼働・エラー監視"] = ((P["uptime_solo"] + P["sentry_team"]) * FX) if N >= s["monitor_from"] else 0.0
    L["ヘルプデスク道具"] = (P["freshdesk"] * FX) if N >= s["helpdesk_from"] else 0.0
    L["外部バックアップ保管"] = P["ext_backup"] * FX
    L["サポートAI 運用(固定)"] = s["ai_ops_jpy"]
    mult = 1.0
    for lo, m in s["ins_step"]:
        if N >= lo:
            mult = m
    L["保険(年額の月割)"] = s["ins_year_jpy"] * mult / 12.0
    L["税理士・会計の増分"] = s["tax_month_jpy"]
    # --- 変動（社数で増える）
    L["Google Maps Geocoding"] = met["maps_geo"] * FX
    L["Google Maps Routes"] = met["maps_route"] * FX
    L["Supabase DB超過"] = met["sb_db"] * FX
    L["Supabase Storage超過"] = met["sb_sto"] * FX
    L["Supabase 通信量超過"] = met["sb_egr"] * FX
    L["Supabase Edge超過"] = met["sb_edge"] * FX
    L["Supabase MAU超過"] = met["sb_mau"] * FX
    L["Vercel 従量(クレジット超過)"] = met["vercel_usage_billed"] * FX
    L["メール送信 Resend"] = resend_usd(u) * FX
    L["サポートAI 問合せ分"] = ai_support_jpy(N, s)
    FIXED = ["Vercel Pro 基本料(席)", "Supabase Pro 基本料", "Supabase コンピュート差額", "Supabase PITR 7日", "ドメイン(月割)",
             "Apple Developer(月割)", "Google Play 登録(36か月割)", "問合せ用メールボックス", "天気API Open-Meteo 商用",
             "稼働・エラー監視", "ヘルプデスク道具", "外部バックアップ保管", "サポートAI 運用(固定)", "保険(年額の月割)", "税理士・会計の増分"]
    # 税: 仕入税額控除なしの場合、海外・国内の課税仕入に +10%（保険・税理士報酬の一部は非課税/課税が混在するが単純化）
    if vat != 1.0:
        for k in L:
            if k not in ("保険(年額の月割)",):
                L[k] *= vat
    fixed = sum(L[k] for k in FIXED)
    var = sum(v for k, v in L.items() if k not in FIXED)
    # 一回費の月割
    ot = s["onetime"]
    one = ot["legal"] + ot["tm"] + (ot["vuln"] if (ot["vuln_from"] is not None and N >= ot["vuln_from"]) else 0)
    one_m = one / MONTHS_AMORT
    # 決済手数料（税込の決済額にかかると仮定）
    ar = s["arpu_ex_tax"] * 1.10
    rate = (1 - s["store_share"]) * (s["card_share"] * P["card_rate"] + (1 - s["card_share"]) * P["inv_rate"]) + s["store_share"] * P["store_rate"]
    pay_per_co = ar * rate
    total_recurring = fixed + var
    return dict(N=N, size=size, pitr=pitr, lines=L, fixed=fixed, var=var, recurring=total_recurring,
                one_time_total=one, one_time_month=one_m, pay_per_co=pay_per_co, pay_total=pay_per_co * N,
                per_co_recurring=total_recurring / N, per_co_with_one=(total_recurring + one_m) / N,
                per_co_all=(total_recurring + one_m + pay_per_co * N) / N, usage=u, metered_usd=met)


# --------------------------------------------------------------------------------------------
# 最初の1ドル目の境界（基本シナリオ。N を 1 から増やして初めて 0 円を超える N）
# --------------------------------------------------------------------------------------------
def first_dollar(s, limit=5000):
    keys = [("Google Maps Geocoding", "maps_geo"), ("Google Maps Routes", "maps_route"), ("Supabase DB超過", "sb_db"),
            ("Supabase Storage超過", "sb_sto"), ("Supabase 通信量超過", "sb_egr"), ("Supabase Edge超過", "sb_edge"),
            ("Supabase MAU超過", "sb_mau"), ("Vercel 従量(クレジット超過)", "vercel_usage_billed")]
    res = {}
    for label, k in keys:
        n = None
        for N in range(1, limit + 1):
            met, _ = cost_usd_metered(N, s)
            if met[k] > 1e-12:
                n = N
                break
        res[label] = n
    # メール
    n = None
    for N in range(1, limit + 1):
        if resend_usd(usage(N, s)) > 0:
            n = N
            break
    res["メール送信 Resend(無料枠を超える)"] = n
    # 構成の段差
    for lab, f in [("Supabase が Small 以上に", lambda N: compute_size(N, s) != "Micro"),
                   ("Supabase が Medium に", lambda N: compute_size(N, s) == "Medium"),
                   ("PITR を入れる", lambda N: s["pitr_from"] is not None and N >= s["pitr_from"]),
                   ("監視ツール契約", lambda N: N >= s["monitor_from"])]:
        res[lab] = next((N for N in range(1, limit + 1) if f(N)), None)
    return res


def free_value(N, s):
    """無料枠・含有枠の価値（円/月）= 全量課金した場合の従量費 − 実際の従量費。固定の基本料・コンピュートクレジットは別掲"""
    a, _ = cost_usd_metered(N, s, free=True)
    b, _ = cost_usd_metered(N, s, free=False)
    rows = {}
    for k, lab in [("maps_geo", "Google Maps Geocoding 無料1万件"), ("maps_route", "Google Maps Routes 無料枠"),
                   ("sb_db", "Supabase DB 8GB 含有"), ("sb_sto", "Supabase Storage 100GB 含有"),
                   ("sb_egr", "Supabase 通信量 250GB 含有"), ("sb_edge", "Supabase Edge 200万回 含有"),
                   ("sb_mau", "Supabase MAU 10万 含有")]:
        rows[lab] = (b[k] - a[k]) * FX
    rows["Vercel 20ドル利用クレジット"] = (min(P["vercel_credit"], a["vercel_usage_gross"])) * FX
    rows["Vercel 転送1TB・CDN枠(クレジット前)"] = (b["vercel_usage_gross"] - a["vercel_usage_gross"]) * FX
    rows["Supabase コンピュート10ドルクレジット(Micro分)"] = P["sb_credit"] * FX
    return rows


# --------------------------------------------------------------------------------------------
# 感度分析
# --------------------------------------------------------------------------------------------
def variant(base, **kw):
    s = copy.deepcopy(base)
    for k, v in kw.items():
        if k == "onetime":
            s["onetime"] = {**s["onetime"], **v}
        else:
            s[k] = v
    return s


def sens_table(base):
    V = {}
    V["基本（そのまま）"] = base
    V["Maps 利用 2倍"] = variant(base, searches_per_co=base["searches_per_co"] * 2)
    V["Maps 利用 5倍"] = variant(base, searches_per_co=base["searches_per_co"] * 5)
    V["Maps 5倍 かつ Routes を Pro 課金"] = variant(base, searches_per_co=base["searches_per_co"] * 5, route_sku="Pro")
    V["Maps 会社1日10回の上限（月300回）"] = variant(base, searches_per_co=base["searches_per_co"] * 5, daily_cap_per_co=10)
    V["Maps 上限いっぱい（会社1日30回=月900回）"] = variant(base, searches_per_co=900)
    V["DB 容量 5倍"] = variant(base, db_mb_per_co_year=base["db_mb_per_co_year"] * 5, photo_gb_per_co=base["photo_gb_per_co"] * 5)
    V["DB・写真 5倍＋通信量 5倍"] = variant(base, db_mb_per_co_year=base["db_mb_per_co_year"] * 5, photo_gb_per_co=base["photo_gb_per_co"] * 5,
                                       egress_mb_per_user=base["egress_mb_per_user"] * 5)
    V["Vercel 席 2"] = variant(base, seats=2)
    V["Vercel 席 3"] = variant(base, seats=3)
    V["Supabase を常に Small"] = variant(base, compute_policy=[(1, "Small")])
    V["Supabase を常に Medium"] = variant(base, compute_policy=[(1, "Medium")])
    V["PITR を最初から（Small）"] = variant(base, pitr_from=1, compute_policy=[(1, "Small"), (61, "Medium")])
    V["保険 年5万円"] = variant(base, ins_year_jpy=50_000)
    V["保険 年30万円"] = variant(base, ins_year_jpy=300_000)
    V["税理士増分 月2万円"] = variant(base, tax_month_jpy=20_000)
    V["仕入税額控除なし（+10%）"] = variant(base, vat_nondeductible=True)
    V["サポート問合せ 月8件・6往復"] = variant(base, ai_inq_per_co=8, ai_turns=6)
    V["外部脆弱性診断 50万円（N20以上）"] = variant(base, onetime={"vuln_from": 20, "vuln": 500_000})
    return V


# --------------------------------------------------------------------------------------------
def main():
    out = dict(meta=dict(date="2026-11-04", fx=FX, Ns=NS, months_amort=MONTHS_AMORT,
                         note="単価=A2（公式・2026-11-04確認）。使用量・方針は全て仮定または推計。"),
               scenarios={}, sensitivity={}, first_dollar={}, free_value={}, fixed_matrix={}, maps_unit={}, assumptions={})
    for nm, s in SCEN.items():
        out["scenarios"][nm] = {str(N): monthly(N, s) for N in NS}
        out["assumptions"][nm] = {k: v for k, v in s.items()}
        out["first_dollar"][nm] = first_dollar(s)
    out["free_value"] = {str(N): free_value(N, BASE) for N in NS}
    out["sensitivity"] = {k: {str(N): dict(recurring=monthly(N, v)["recurring"], per_co_recurring=monthly(N, v)["per_co_recurring"],
                                           per_co_with_one=monthly(N, v)["per_co_with_one"], per_co_all=monthly(N, v)["per_co_all"],
                                           maps=monthly(N, v)["lines"]["Google Maps Geocoding"] + monthly(N, v)["lines"]["Google Maps Routes"])
                              for N in NS} for k, v in sens_table(BASE).items()}
    # 固定費マトリクス（円/月）: Vercel 席 × Supabase 構成
    fm = {}
    for seats in (1, 2, 3):
        for label, size, pitr in [("Micro", "Micro", False), ("Small", "Small", False), ("Medium", "Medium", False),
                                  ("Small+PITR7日", "Small", True), ("Medium+PITR7日", "Medium", True)]:
            usd = seats * P["vercel_seat"] + P["sb_pro"] + max(0.0, P["sb_compute"][size] - P["sb_credit"]) + (P["sb_pitr7"] if pitr else 0)
            fm[f"席{seats}|{label}"] = dict(usd=usd, jpy=usd * FX)
    out["fixed_matrix"] = fm
    # Maps 1調べ物の単価（無料枠を使い切った後の最初の段）
    for sku in ("Essentials", "Pro", "Enterprise"):
        rp, _ = route_params(sku)
        usd = 2 * P["geo_ess"][0] / 1000 + rp[0] / 1000
        out["maps_unit"][sku] = dict(usd=usd, jpy=usd * FX)
    out["onetime_items"] = {nm: s["onetime"] for nm, s in SCEN.items()}
    # 参考: 最小構成（必須のみ: Vercel 1席 + Supabase Pro Micro + Apple + ドメイン1つ）
    mn = (P["vercel_seat"] + P["sb_pro"] + P["apple_year"] / 12 + P["domain_com_year"] / 12) * FX
    out["minimum_fixed_jpy_month"] = mn
    # 参考: Maps 費の 1社あたり（N 大・無料枠の影響を小さくした場合）と、人手対応を円換算した場合（含めない）
    out["maps_per_co_jpy"] = {}
    for sk in ("Essentials", "Pro", "Enterprise"):
        for sc in (30, 100, 200, 300, 500, 900):
            s2 = variant(BASE, route_sku=sk, searches_per_co=sc, daily_cap_per_co=1000)
            m = monthly(100, s2)
            out["maps_per_co_jpy"][f"{sk}|{sc}"] = (m["lines"]["Google Maps Geocoding"] + m["lines"]["Google Maps Routes"]) / 100
    out["human_time_reference_jpy_per_co"] = {f"{h}時間/社/月": h * 3229 for h in (0.1, 0.25, 0.5, 1.0)}
    out["daily_cap_ceiling_note"] = "会社1日上限×30日×(Geocoding2+Routes1)。上限の実値は不明（仮置き30回/日）"
    # 損益分岐の社数（原価のみ。経常費＋一回費の月割＋決済手数料 = 売上(税別) となる最小の N）。人件費(本人の時間)は含まない
    be = {}
    for nm, s0 in SCEN.items():
        be[nm] = {}
        for arpu in (2980, 3980, 4980, 5980, 7800, 9800):
            s2 = variant(s0, arpu_ex_tax=arpu)
            n_hit = None
            for N in range(1, 2001):
                m = monthly(N, s2)
                if m["per_co_all"] <= arpu:
                    n_hit = N
                    break
            be[nm][str(arpu)] = n_hit
    out["breakeven_N_cost_only"] = be
    json.dump(out, open(os.path.join(HERE, "B1_result.json"), "w"), ensure_ascii=False, indent=1, default=str)

    # ---- 画面出力
    def yen(x):
        return f"{x:,.0f}"
    print("=== 1社あたり月額原価（経常費のみ／円）===")
    print("N      " + "".join(f"{N:>9}" for N in NS))
    for nm in ("悲観", "基本", "楽観"):
        print(f"{nm}  " + "".join(f"{yen(out['scenarios'][nm][str(N)]['per_co_recurring']):>9}" for N in NS))
    print("=== 同・一回費の月割込み ===")
    for nm in ("悲観", "基本", "楽観"):
        print(f"{nm}  " + "".join(f"{yen(out['scenarios'][nm][str(N)]['per_co_with_one']):>9}" for N in NS))
    print("=== 同・決済手数料込み(ARPU 4,980円税別) ===")
    for nm in ("悲観", "基本", "楽観"):
        print(f"{nm}  " + "".join(f"{yen(out['scenarios'][nm][str(N)]['per_co_all']):>9}" for N in NS))
    print("=== 月額総額（経常費／円）===")
    for nm in ("悲観", "基本", "楽観"):
        print(f"{nm}  " + "".join(f"{yen(out['scenarios'][nm][str(N)]['recurring']):>9}" for N in NS))
    print("=== 基本: 内訳 ===")
    for k in out["scenarios"]["基本"]["1"]["lines"]:
        print(f"{k:<28}" + "".join(f"{yen(out['scenarios']['基本'][str(N)]['lines'][k]):>9}" for N in NS))
    print("size/pitr:", [(out['scenarios']['基本'][str(N)]['size'], out['scenarios']['基本'][str(N)]['pitr']) for N in NS])
    print("=== 最初の1ドル目（基本）===")
    for k, v in out["first_dollar"]["基本"].items():
        print(f"  {k}: N={v}")
    print("=== 感度（基本）1社あたり経常費 ===")
    for k, v in out["sensitivity"].items():
        print(f"{k:<34}" + "".join(f"{yen(v[str(N)]['per_co_recurring']):>9}" for N in NS))
    print("=== Maps 1調べ物 ===", {k: round(v['jpy'], 2) for k, v in out["maps_unit"].items()})
    print("=== 無料枠の価値(基本) ===")
    for N in NS:
        fv = out["free_value"][str(N)]
        print(N, {k: round(v) for k, v in fv.items() if v > 0.5})


if __name__ == "__main__":
    main()
