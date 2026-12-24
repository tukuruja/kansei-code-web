#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
予定ツクルンジャー 価格案と収益シミュレーション（24か月・月次）
再現方法:  python3 finance_model.py   （標準ライブラリのみ。乱数なし＝毎回同じ結果）
出力:      finance_result.json（同じフォルダ）、_tables.md（07_*.md に差し込む表の断片）

区分の凡例（すべての入力に付けています）
  事実   = 公式ページ等を開いて確認（出典は 07_*.md と素材01〜06の出典台帳）
  推計   = 事実から計算
  仮定   = 根拠を述べた置き
  仮定(根拠なし) = 根拠となる資料が無い置き。実測で置き換えること
  申告   = 依頼者メモ（未検証）
このモデルは保証ではありません。実績ゼロのため顧客数・解約率・支払意思額は不明です。
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
FX = 157.80  # 円/ドル 事実→推計: 三菱UFJ銀行 2026-11-02 TTS158.80 / TTB156.80 の中値（素材02 [S1]）
MONTHS = 24

# ---------------------------------------------------------------------------
# 1. 価格案（会社単位・月額・税別）
#    すべて「無料プラン（3アカウント・予定表と基本の日報。地図の自動計算・見積・出来高は対象外）」と併用
# ---------------------------------------------------------------------------
PLANS = {
    "L": dict(label="L 超低価格", price=1980, accounts=20, maps_cap=60,
              note="競合最安帯の約1/5。サクミル9,800円(20アカウント込み・税別)の約2割"),
    "M": dict(label="M 低価格", price=3980, accounts=20, maps_cap=120,
              note="素材06の支払意思額の仮定3,000〜6,000円の中央付近。サクミルの約4割"),
    "S": dict(label="S 標準", price=7800, accounts=20, maps_cap=300,
              note="サクミル9,800円の約8割。写真台帳・電話サポートが無い分を約2割引"),
}
REF_PRICE = 3980  # 弾力性の基準価格（M）

# ---------------------------------------------------------------------------
# 2. シナリオ入力（悲観・基本・楽観）
# ---------------------------------------------------------------------------
SCEN = {
    "悲観": dict(
        launch=4,            # 最初の試用コホートの月（公開前の整備が終わる月）→ 有料開始月 = launch+2 = 6か月目
        org0=1.0, org_growth=0.05,   # 自力で集める試用開始社数/月（知人・協力業者・団体）
        ref_rate=0.02,       # 有料1社あたり、紹介で生まれる試用開始社数/月
        conv=0.08, free_keep=0.15,   # 試用→有料、試用→無料プランに残る
        churn=0.05, free_churn=0.05,
        trial_cost=50000,    # 広告で試用1社を取る費用（04: CPC500円/登録1%）
        ad_off=(1, 3), ad_spend=30000,   # 広告は公開(launch)の翌月から3か月の実験（04の5万円プラン）
        maps_demand=600, maps_pro=True,   # 1社あたり調べ物/月、Routes を Pro 単価にするか
        infra_var_usd=2.0,   # 1社あたり従量(Egress/DB/Vercel超過) ドル/月
        sup_h=2.0, onb_h=6.0, dev_h=24.0, sales_h=8.0, inc_h=3.0, build_h=200.0,
        baddebt=0.03,
        legal=400000, vuln=500000,
    ),
    "基本": dict(
        launch=3, org0=2.5, org_growth=0.15, ref_rate=0.04,
        conv=0.20, free_keep=0.10, churn=0.03, free_churn=0.05,
        trial_cost=17500, ad_off=(1, 3), ad_spend=30000,
        maps_demand=120, maps_pro=False, infra_var_usd=0.5,
        sup_h=1.0, onb_h=4.0, dev_h=16.0, sales_h=6.0, inc_h=2.0, build_h=120.0,
        baddebt=0.01, legal=250000, vuln=500000,
    ),
    "楽観": dict(
        launch=2, org0=5.0, org_growth=0.40, ref_rate=0.08,
        conv=0.35, free_keep=0.10, churn=0.02, free_churn=0.05,
        trial_cost=5000, ad_off=(1, 99), ad_spend=30000,
        maps_demand=20, maps_pro=False, infra_var_usd=0.1,
        sup_h=0.5, onb_h=2.0, dev_h=10.0, sales_h=4.0, inc_h=1.0, build_h=80.0,
        baddebt=0.005, legal=150000, vuln=500000,
    ),
}

COMMON = dict(
    trial_months=2,          # 無料試用8週間 ≒ 2か月（計画上の仮定）
    H=40.0,                  # 経営者が事業に割ける月間時間（依頼者への確認事項。仮定の幅20〜60）
    free_sup_h=0.1,          # 無料プラン1社あたり月間サポート時間（仮定(根拠なし)）
    users_per_co=8, codes_per_user=4,   # メール送信数の計算用（素材02の仮定の幅内）
    card_mix=0.60, card_fee=0.043,      # Stripe カード3.6%+Billing0.7%（素材02 S27・日付不明）
    inv_mix=0.40, inv_fee=0.019,        # 請求書0.4%+銀行振込1.5%（読み取り不確実のため保守的に合算）
    store_fee=0.15,                     # ストア課金にした場合（Apple小規模10%+5%、Google定期10%+5%。素材02 S19,S22）
    store_share=0.0,                    # 基本はストア課金なし（Web・請求書。Apple 3.1.3(c)の適用は審査で未確認）
    inv_lag=2,                          # 請求書払いの入金遅れ（月）仮定(根拠なし)
    insurance_m=5000, ins_start=2,      # 賠償責任・サイバー保険 月換算（仮定(根拠なし)）
    trademark=50000, taxadv=50000,      # 商標出願・税理士相談（仮定(根拠なし)）
    vuln_trigger_paid=15,               # 有料がこの社数に達したら外部脆弱性診断（二次の目安50万円〜）
    tax_low=0.21, tax_high=0.33, tax_limit=8_000_000,  # 国税庁: 15%/23.2%（事実）＋地方税等（仮定）
    tax_whole=0.33,                     # 本業が800万円超の黒字で損益通算できる場合の限界税率（仮定）
    rates=dict(A=3229, B=6000, C=5000), # 円/時。A=25,834円÷8h（推計, 国交省 令和8年3月）、B・C=仮定
    elast=dict(conv=-0.5, churn=0.3, org=-0.3),  # 価格弾力性 仮定(根拠なし)
)

USD = dict(vercel=20, supabase=25, apple_y=99, domain_y=16, sb_small=5, sb_medium=50,
           pitr=100, resend=20, freshdesk=19)


def maps_cost_jpy(n_active, searches, pro_routes):
    """Geocoding×2回 + Compute Routes×1回 = 1回の調べ物3リクエスト（素材05）。
    Geocoding/Routes Essentials: 無料枠10,000件/月、5ドル/1,000件(〜10万)、4ドル(10万〜50万)。Routes Pro: 無料5,000件、10ドル/1,000件(〜10万)、8ドル(10万〜50万)。素材02 S12。"""
    def tier(req, free, rates):
        req = max(0.0, req - free)
        cost, prev = 0.0, 0.0
        for lim, r in rates:
            take = max(0.0, min(req, lim) - prev)
            cost += take / 1000 * r
            prev = lim
            if req <= lim:
                break
        return cost
    ess = [(100000, 5.0), (500000, 4.0), (1e12, 3.0)]
    pro = [(100000, 10.0), (500000, 8.0), (1e12, 6.0)]
    geo = tier(n_active * searches * 2, 10000, ess)
    rt = tier(n_active * searches * 1, 5000 if pro_routes else 10000, pro if pro_routes else ess)
    return (geo + rt) * FX


def plan_mults(price):
    e = COMMON["elast"]
    r = price / REF_PRICE
    return dict(conv=r ** e["conv"], churn=r ** e["churn"], org=r ** e["org"])


def run(scn_name, plan_key, ov=None, price_override=None, cap_override=None):
    """1シナリオ×1価格案を24か月計算。ov は感度分析用の上書き辞書。"""
    s = dict(SCEN[scn_name])
    c = dict(COMMON)
    ov = ov or {}
    for k, v in ov.items():
        if k in s:
            s[k] = v
        elif k in c:
            c[k] = v
    plan = dict(PLANS[plan_key])
    price = price_override if price_override else plan["price"]
    cap = cap_override if cap_override is not None else plan["maps_cap"]
    m = plan_mults(price)
    conv = min(0.6, s["conv"] * m["conv"] * ov.get("conv_mult", 1.0))
    churn = min(0.5, s["churn"] * m["churn"] * ov.get("churn_mult", 1.0))
    org_mult = m["org"] * ov.get("org_mult", 1.0)
    keep = s["free_keep"]
    T = c["trial_months"]

    A = [0.0] * (MONTHS + 1)         # 試用開始社数（キャパ制約後）
    P_prev = F_prev = N_prev = 0.0
    rows = []
    legal_done = False
    vuln_done = False
    cum_cash = 0.0
    for t in range(1, MONTHS + 1):
        # ---- コホート処理（試用期間 T か月後に判定）
        resolving = A[t - T] if t - T >= 1 else 0.0
        conv_new = resolving * conv
        keep_new = resolving * keep
        trial_drop = resolving - conv_new - keep_new
        paid_churn = P_prev * churn
        free_churn = F_prev * s["free_churn"]
        P = P_prev - paid_churn + conv_new
        F = F_prev - free_churn + keep_new
        # ---- 新規試用（希望値 → 経営者の時間で上限）
        desired = 0.0
        if t >= s["launch"]:
            desired += (s["org0"] + s["org_growth"] * (t - s["launch"])) * org_mult
            desired += s["ref_rate"] * P_prev * ov.get("org_mult", 1.0)
        ad_spend = s["ad_spend"] if (s["launch"] + s["ad_off"][0] <= t <= s["launch"] + s["ad_off"][0] + s["ad_off"][1] - 1) else 0.0
        ad_spend = ov.get("ad_spend_override", ad_spend)
        tc = s["trial_cost"] * ov.get("trial_cost_mult", 1.0)
        if t >= s["launch"] and ad_spend > 0:
            desired += ad_spend / tc
        prev_trial = A[t - 1] if t >= 2 else 0.0
        fixed_h = s["dev_h"] + (s["sales_h"] if t >= s["launch"] else 0.0) + s["inc_h"]
        # 公開前の整備工数（入口・規約・書き出し復元・一括入力・実機検証）は運用の枠Hとは別枠で、公開前の各月に均等に投入（時間コストには算入）
        build_t = s["build_h"] / max(1, s["launch"] - 1) if t < s["launch"] else 0.0
        sup = s["sup_h"] * ov.get("sup_mult", 1.0)
        base_h = fixed_h + sup * (prev_trial + P) + c["free_sup_h"] * F
        a_max = (c["H"] - base_h) / (sup + s["onb_h"])
        A[t] = max(0.0, min(desired, a_max))
        trial_active = A[t] + prev_trial
        N = trial_active + P + F
        C = trial_drop + paid_churn + free_churn
        assert abs(N - (N_prev + A[t] - C)) < 1e-9, "N_t = N_(t-1) + A_t - C_t が成り立ちません"
        ops_hours = fixed_h + sup * (trial_active + P) + c["free_sup_h"] * F + s["onb_h"] * A[t]
        overload = max(0.0, ops_hours - c["H"])
        hours = ops_hours + build_t

        # ---- 売上（試用中は0）
        rev = P * price
        store_fee = rev * c["store_share"] * c["store_fee"]
        web_rev = rev * (1 - c["store_share"])
        pay_fee = web_rev * (c["card_mix"] * c["card_fee"] + c["inv_mix"] * c["inv_fee"])
        fees = store_fee + pay_fee
        baddebt = web_rev * c["inv_mix"] * s["baddebt"]
        # ---- 経常費
        fixed_infra = (USD["vercel"] + USD["supabase"] + USD["apple_y"] / 12 + USD["domain_y"] / 12) * FX
        step = 0.0
        if N >= 50: step += USD["sb_small"]
        if N >= 200: step += USD["sb_medium"]
        if P >= 25: step += USD["pitr"]
        if N * c["users_per_co"] * c["codes_per_user"] > 3000: step += USD["resend"]
        if N >= 10: step += USD["freshdesk"]
        step_jpy = step * FX
        line = 5000.0 if N >= 20 else 0.0
        var_infra = s["infra_var_usd"] * N * FX
        searches = min(s["maps_demand"], cap)
        maps = maps_cost_jpy(trial_active + P, searches, s["maps_pro"])
        ins = c["insurance_m"] if t >= c["ins_start"] else 0.0
        recurring = fixed_infra + step_jpy + line + var_infra + maps + ins + fees + baddebt + ad_spend
        # ---- 一回費
        onetime = 0.0
        if t == 1: onetime += s["legal"]
        if t == 2: onetime += c["trademark"] + c["taxadv"]
        if (not vuln_done) and P >= c["vuln_trigger_paid"]:
            onetime += s["vuln"]; vuln_done = True
        op = rev - recurring - onetime
        # ---- 現金（請求書払いは inv_lag か月遅れで入金）
        card_cash = web_rev * c["card_mix"] + rev * c["store_share"] * (1 - c["store_fee"])
        inv_bill = web_rev * c["inv_mix"] * (1 - s["baddebt"])   # 貸倒を除いた請求書払いの請求額（入金は後処理で inv_lag か月遅れ）
        rows.append(dict(
            t=t, A=A[t], trial=trial_active, P=P, F=F, N=N, C=C, conv_new=conv_new,
            rev=rev, fees=fees, baddebt=baddebt, fixed_infra=fixed_infra + step_jpy + line,
            var_infra=var_infra, maps=maps, ads=ad_spend, ins=ins, recurring=recurring,
            onetime=onetime, op=op, hours=hours, ops_hours=ops_hours, build_h=build_t, overload=overload,
            card_cash=card_cash, inv_bill=inv_bill, searches=searches,
        ))
        P_prev, F_prev, N_prev = P, F, N

    # 請求書払いの入金遅れを後処理（inv_lag か月後に受け取る）
    lag = c["inv_lag"]
    cum = 0.0
    for i, r in enumerate(rows):
        inv_cash = rows[i - lag]["inv_bill"] if i - lag >= 0 else 0.0
        r["cash_in"] = r["card_cash"] + inv_cash
        # 貸倒は cash_in から既に除外済みなので、recurring に含まれる貸倒分は二重に引かない
        r["cash_net"] = r["cash_in"] - (r["recurring"] - r["baddebt"]) - r["onetime"]
        cum += r["cash_net"]
        r["cum_cash"] = cum
    cumop = 0.0
    for r in rows:
        cumop += r["op"]
        r["cum_op"] = cumop
    return dict(rows=rows, price=price, conv=conv, churn=churn, plan=plan, scn=scn_name,
                params=dict(s=s, c={k: v for k, v in c.items() if k != "rates"}), H=c["H"])


def tax_calc(profits, c=COMMON):
    """profits=[Y1,Y2] 税引前（人件費なし）。事業単体: 赤字は翌期へ繰越。法人全体: 本業と損益通算（赤字は節税）。"""
    out = {"standalone": [], "whole": []}
    cf = 0.0
    for p in profits:
        if p < 0:
            cf += -p
            out["standalone"].append(0.0)
        else:
            use = min(cf, p); cf -= use
            ti = p - use
            tax = min(ti, c["tax_limit"]) * c["tax_low"] + max(0.0, ti - c["tax_limit"]) * c["tax_high"]
            out["standalone"].append(tax)
        out["whole"].append(p * c["tax_whole"])
    return out


def summarize(res):
    rows = res["rows"]
    y1, y2 = rows[:12], rows[12:]
    def s(rs, k): return sum(r[k] for r in rs)
    out = {}
    for name, rs in (("y1", y1), ("y2", y2)):
        out[name] = dict(
            revenue=s(rs, "rev"), recurring=s(rs, "recurring"), onetime=s(rs, "onetime"),
            fees=s(rs, "fees"), baddebt=s(rs, "baddebt"), fixed_infra=s(rs, "fixed_infra"),
            var_infra=s(rs, "var_infra"), maps=s(rs, "maps"), ads=s(rs, "ads"), ins=s(rs, "ins"),
            op=s(rs, "op"), hours=s(rs, "hours"), ops_hours=s(rs, "ops_hours"), build_h=s(rs, "build_h"), overload=s(rs, "overload"),
            cash_net=s(rs, "cash_net"),
            end_N=rs[-1]["N"], end_P=rs[-1]["P"], end_F=rs[-1]["F"], end_trial=rs[-1]["trial"],
            cum_cash_end=rs[-1]["cum_cash"],
        )
    tx = tax_calc([out["y1"]["op"], out["y2"]["op"]])
    for i, name in enumerate(("y1", "y2")):
        out[name]["tax_standalone"] = tx["standalone"][i]
        out[name]["tax_whole"] = tx["whole"][i]
        out[name]["net_standalone"] = out[name]["op"] - tx["standalone"][i]
        out[name]["net_whole"] = out[name]["op"] - tx["whole"][i]
        for k, rate in COMMON["rates"].items():
            out[name]["time_cost_" + k] = out[name]["hours"] * rate
            out[name]["op_after_time_" + k] = out[name]["op"] - out[name]["hours"] * rate
    # 損益分岐
    be_month = next((r["t"] for r in rows if r["rev"] > 0 and (r["rev"] - r["recurring"]) >= 0), None)
    be_cum = next((r["t"] for i, r in enumerate(rows) if r["cum_cash"] >= 0 and r["t"] > 1 and any(x["cum_cash"] < 0 for x in rows[:i])), None)
    first_rev = next((r["t"] for r in rows if r["rev"] > 0), None)
    out["first_revenue_month"] = first_rev
    out["breakeven_month_monthly"] = be_month   # 経常損益(売上−経常費)が初めて0以上になる月
    out["breakeven_month_cumulative"] = be_cum  # 累計現金が負から0以上へ戻る月
    out["min_cum_cash"] = min(r["cum_cash"] for r in rows)
    out["peak_hours"] = max(r["hours"] for r in rows)
    return out


def steady_breakeven(scn_name, plan_key, price=None):
    """損益分岐の有料社数＝固定的な経常費÷(1社あたり月額×(1−手数料率)−1社あたり変動費)。"""
    s, c = SCEN[scn_name], COMMON
    plan = PLANS[plan_key]
    price = price or plan["price"]
    fee = c["card_mix"] * c["card_fee"] + c["inv_mix"] * c["inv_fee"]
    fixed = (USD["vercel"] + USD["supabase"] + USD["apple_y"] / 12 + USD["domain_y"] / 12 + USD["freshdesk"]) * FX + c["insurance_m"]
    var_infra = s["infra_var_usd"] * FX
    maps = maps_cost_jpy(1, min(s["maps_demand"], plan["maps_cap"]), s["maps_pro"])
    # Maps は無料枠があるため少数社では0。ここでは1社あたりの限界費用を保守的に無料枠なしで評価
    geo = min(s["maps_demand"], plan["maps_cap"]) * (2 * 5.0 / 1000 + (10.0 if s["maps_pro"] else 5.0) / 1000) * FX
    contrib = price * (1 - fee - s["baddebt"] * c["inv_mix"]) - var_infra - geo
    n = fixed / contrib if contrib > 0 else float("inf")
    # 経営者の時間を含める場合（サポート工数のみ、アンカー別）
    n_time = {}
    for k, rate in c["rates"].items():
        cc = contrib - s["sup_h"] * rate
        n_time[k] = fixed / cc if cc > 0 else float("inf")
    return dict(fixed_month=fixed, contrib_per_co=contrib, breakeven_paid=n, breakeven_paid_with_support_time=n_time,
                maps_per_co_no_free_tier=geo)



def scale_table(ns=(10, 50, 100, 300)):
    """全社が有料・一定の使い方になった定常状態の月額（円）。顧客数が増えたときの費用の増え方の目安（人件費なし）。
    基本シナリオの従量単価(infra_var 0.5ドル/社)で、地図は『上限あり(M=120回)』『上限なし(需要120回)』『悲観の需要600回・上限なし・Pro』の3通り。"""
    out = []
    c = COMMON
    for n in ns:
        base_usd = USD["vercel"] + USD["supabase"] + USD["apple_y"] / 12 + USD["domain_y"] / 12
        step = 0.0
        if n >= 50: step += USD["sb_small"]
        if n >= 200: step += USD["sb_medium"]
        if n >= 25: step += USD["pitr"]
        if n * c["users_per_co"] * c["codes_per_user"] > 3000: step += USD["resend"]
        if n >= 10: step += USD["freshdesk"]
        infra = (base_usd + step + 0.5 * n) * FX + (5000 if n >= 20 else 0) + c["insurance_m"]
        row = dict(n=n, infra=infra)
        for key, (searches, pro) in {"cap120": (120, False), "uncapped120": (120, False), "stress600": (600, True)}.items():
            row["maps_" + key] = maps_cost_jpy(n, searches, pro)
        for pk in ("M", "S"):
            price = PLANS[pk]["price"]
            rev = n * price
            fee = rev * (c["card_mix"] * c["card_fee"] + c["inv_mix"] * c["inv_fee"])
            row["rev_" + pk] = rev
            row["profit_" + pk] = rev - fee - infra - row["maps_cap120"]
            row["profit_stress_" + pk] = rev - fee - infra - row["maps_stress600"]
        out.append(row)
    return out



def min_price(scn_name, rate, sup_mult=1.0):
    """1社のサポート工数(時間)×時給を月額で賄える最低月額（税別）。式: (サポートh×時給 + 従量インフラ) ÷ (1−手数料率−貸倒率)。地図は無料枠内と仮定。"""
    s, c = SCEN[scn_name], COMMON
    fee = c["card_mix"] * c["card_fee"] + c["inv_mix"] * c["inv_fee"] + c["inv_mix"] * s["baddebt"]
    return (s["sup_h"] * sup_mult * rate + s["infra_var_usd"] * FX) / (1 - fee)


def capacity(scn_name):
    s, c = SCEN[scn_name], COMMON
    fixed_h = s["dev_h"] + s["sales_h"] + s["inc_h"]
    return dict(fixed_hours=fixed_h, cap_companies=max(0.0, (c["H"] - fixed_h) / s["sup_h"]))


def fmt(x): return f"{x:,.0f}"


def main():
    results = {}
    for scn in SCEN:
        for pk in PLANS:
            res = run(scn, pk)
            results[(scn, pk)] = (res, summarize(res))

    # ------------------------------------------------------------------ 感度分析（基本×M）
    BASE = ("基本", "M")
    base_sum = results[BASE][1]
    def y2cum_op(sm): return sm["y1"]["op"] + sm["y2"]["op"]
    sens_defs = [
        ("試用→有料の転換率", dict(conv_mult=0.5), dict(conv_mult=1.75)),
        ("月次解約率（有料）", dict(churn_mult=1.67), dict(churn_mult=0.5)),
        ("価格（弾力性なしの単純変更）", dict(_price=2985), dict(_price=4975)),
        ("広告の試用1社費用(CAC)", dict(trial_cost_mult=3.0), dict(trial_cost_mult=0.5)),
        ("自力の試用開始数（知人・団体）", dict(org_mult=0.5), dict(org_mult=1.5)),
        ("1社あたりサポート時間", dict(sup_mult=2.0), dict(sup_mult=0.5)),
        ("経営者が割ける時間 H（月）", dict(H=20.0), dict(H=60.0)),
        ("公開(試用開始)の遅れ・早まり（月）", dict(launch=4), dict(launch=1)),
    ]
    sens = []
    for name, lo, hi in sens_defs:
        row = {"name": name}
        for tag, ov in (("bad", lo), ("good", hi)):
            ov = dict(ov)
            po = ov.pop("_price", None)
            r = run(BASE[0], BASE[1], ov=ov, price_override=po)
            sm = summarize(r)
            row[tag] = dict(y1_op=sm["y1"]["op"], y2_op=sm["y2"]["op"], two_year=y2cum_op(sm),
                            end_P=sm["y2"]["end_P"], end_N=sm["y2"]["end_N"],
                            two_year_after_time_B=y2cum_op(sm) - (sm["y1"]["hours"] + sm["y2"]["hours"]) * COMMON["rates"]["B"])
        row["swing"] = abs(row["good"]["two_year"] - row["bad"]["two_year"])
        sens.append(row)
    sens.sort(key=lambda r: -r["swing"])

    # その他の単発感度
    extra = {}
    r = run("基本", "M", ov=dict(store_share=1.0)); extra["ストア課金100%（基本×M）"] = summarize(r)
    r = run("基本", "M", cap_override=1e9); extra["地図の上限なし（基本×M）"] = summarize(r)
    r = run("悲観", "M", cap_override=1e9); extra["地図の上限なし（悲観×M）"] = summarize(r)
    r = run("基本", "M", ov=dict(ad_spend_override=0.0)); extra["広告費ゼロ（基本×M）"] = summarize(r)
    r = run("基本", "M", ov=dict(H=60.0)); extra["割ける時間60h（基本×M）"] = summarize(r)
    r = run("基本", "M", ov=dict(H=20.0)); extra["割ける時間20h（基本×M）"] = summarize(r)
    r = run("基本", "M", ov=dict(sup_mult=0.5, H=40.0)); extra["サポート時間半減（基本×M）"] = summarize(r)
    r = run("基本", "S", ov=dict(sup_mult=0.5)); extra["サポート時間半減（基本×S）"] = summarize(r)

    # ------------------------------------------------------------------ 価格スキャン（基本・弾力性仮定あり）
    scan = []
    for p in (1000, 1980, 2980, 3980, 4980, 5980, 6800, 7800, 9800):
        k = "L" if p < 3000 else ("M" if p < 6000 else "S")
        r = run("基本", k, price_override=p)
        sm = summarize(r)
        two = sm["y1"]["op"] + sm["y2"]["op"]
        hrs = sm["y1"]["hours"] + sm["y2"]["hours"]
        scan.append(dict(price=p, two_year_op=two, y2_op=sm["y2"]["op"], end_P=sm["y2"]["end_P"],
                         two_year_after_time_A=two - hrs * COMMON["rates"]["A"],
                         two_year_after_time_B=two - hrs * COMMON["rates"]["B"],
                         y2_rev=sm["y2"]["revenue"]))

    # ------------------------------------------------------------------ 事業化せず自社利用のみ（F案）
    own_cost = (USD["vercel"] + USD["supabase"]) * 12 * FX + (USD["apple_y"] + USD["domain_y"]) * FX
    own_benefit_low, own_benefit_high = 9687 + 1614, 64580 + 32290 + 24218 + 6458 + 6458 + 16145  # 素材06 4-2の月額幅(仮定)
    own = dict(annual_cost=own_cost, benefit_month_low=own_benefit_low, benefit_month_high=own_benefit_high,
               benefit_year_low=own_benefit_low * 12, benefit_year_high=own_benefit_high * 12)

    # ------------------------------------------------------------------ 損益分岐・一人対応の上限
    be = {f"{s}/{p}": steady_breakeven(s, p) for s in SCEN for p in PLANS}
    cap = {s: capacity(s) for s in SCEN}
    scale = scale_table()
    minp = {scn: {k: min_price(scn, v) for k, v in COMMON["rates"].items()} for scn in SCEN}
    minp_half = {scn: {k: min_price(scn, v, 0.5) for k, v in COMMON["rates"].items()} for scn in SCEN}
    # 価格弾力性が強い場合の価格スキャン（基本シナリオ）
    keep_e = dict(COMMON["elast"])
    COMMON["elast"] = dict(conv=-1.2, churn=0.6, org=-0.8)
    scan_strong = []
    for p_ in (1980, 3980, 5980, 7800, 9800):
        k_ = "L" if p_ < 3000 else ("M" if p_ < 6000 else "S")
        sm_ = summarize(run("基本", k_, price_override=p_))
        scan_strong.append(dict(price=p_, two_year_op=sm_["y1"]["op"] + sm_["y2"]["op"], end_P=sm_["y2"]["end_P"], y2_op=sm_["y2"]["op"]))
    COMMON["elast"] = keep_e

    # ------------------------------------------------------------------ 持ち出し上限額ごとのGo/No-Go
    gonogo = []
    for lim in (300_000, 1_000_000, 3_000_000):
        row = {"limit": lim}
        for scn in SCEN:
            sm = results[(scn, "M")][1]
            row[scn] = dict(min_cum_cash=sm["min_cum_cash"], ok=(-sm["min_cum_cash"] <= lim))
        gonogo.append(row)

    # ------------------------------------------------------------------ 市場規模
    tam = 484_000   # 許可業者(約48.4万。素材03・厚労省資料)
    share_sector = (0.20, 0.30, 0.40)   # 外構・舗装・土木・とび土工系 仮定(二次の延べ比率とび土工38%・土木27%は重複あり)
    share_small = (0.80, 0.85, 0.90)    # 従業員30名以下 仮定(根拠なし)
    share_dx = (0.30, 0.45, 0.60)       # スマホ・クラウドの業務利用に前向き 仮定(根拠なし。素材03: 現場ICT非活用74.4%は別指標)
    sam = [tam * a * b * c_ for a, b, c_ in zip(share_sector, share_small, share_dx)]
    som_reach = (0.0005, 0.002, 0.005)  # 2年以内に有料化する割合(SAMに対し)仮定(根拠なし)
    som = [x * y for x, y in zip(sam, som_reach)]
    market = dict(tam=tam, sam=sam, som=som, cap_companies={k: v["cap_companies"] for k, v in cap.items()})

    # ------------------------------------------------------------------ JSON 出力
    def clean(o):
        if isinstance(o, float):
            return round(o, 2)
        if isinstance(o, dict):
            return {str(k): clean(v) for k, v in o.items()}
        if isinstance(o, (list, tuple)):
            return [clean(v) for v in o]
        return o
    out = dict(
        generated="2026-11-03", fx=FX, months=MONTHS, plans=PLANS, scenarios=SCEN, common={k: v for k, v in COMMON.items()},
        results={f"{s}/{p}": dict(summary=sm, monthly=res["rows"], conv=res["conv"], churn=res["churn"])
                 for (s, p), (res, sm) in results.items()},
        sensitivity=sens, extra_sensitivity={k: dict(y1_op=v["y1"]["op"], y2_op=v["y2"]["op"], end_P=v["y2"]["end_P"]) for k, v in extra.items()},
        price_scan=scan, price_scan_strong_elasticity=scan_strong, min_price=minp, min_price_half_support=minp_half, scale=scale, own_use=own, breakeven=be, capacity=cap, gonogo=gonogo, market=market,
    )
    with open(os.path.join(HERE, "finance_result.json"), "w", encoding="utf-8") as f:
        json.dump(clean(out), f, ensure_ascii=False, indent=1)

    # ------------------------------------------------------------------ 表の断片（Markdown）
    md = []
    def add(t=""): md.append(t)

    add("<!--TABLE:summary-->")
    add("| シナリオ | 価格案 | 有料開始月 | 1年末 有料/全体(社) | 2年末 有料/全体(社) | 1年目 売上 | 1年目 経常費 | 1年目 一回費 | 1年目 税引前 | 2年目 売上 | 2年目 経常費 | 2年目 税引前 | 24か月 最低累計現金 | 経常黒字化月 |")
    add("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    for scn in SCEN:
        for pk in PLANS:
            sm = results[(scn, pk)][1]
            add(f"| {scn} | {pk} {PLANS[pk]['price']:,}円 | {sm['first_revenue_month']} | {sm['y1']['end_P']:.1f} / {sm['y1']['end_N']:.1f} | {sm['y2']['end_P']:.1f} / {sm['y2']['end_N']:.1f} | {fmt(sm['y1']['revenue'])} | {fmt(sm['y1']['recurring'])} | {fmt(sm['y1']['onetime'])} | {fmt(sm['y1']['op'])} | {fmt(sm['y2']['revenue'])} | {fmt(sm['y2']['recurring'])} | {fmt(sm['y2']['op'])} | {fmt(sm['min_cum_cash'])} | {sm['breakeven_month_monthly'] or '24か月内になし'} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:profit-->")
    add("| シナリオ | 価格案 | 1年目 税引前 | 1年目 税引後(事業単体) | 1年目 税引後(法人全体) | 2年目 税引前 | 2年目 税引後(事業単体・繰越後) | 2年目 税引後(法人全体) | 2年累計 税引前 |")
    add("|---|---|---|---|---|---|---|---|---|")
    for scn in SCEN:
        for pk in PLANS:
            sm = results[(scn, pk)][1]
            add(f"| {scn} | {pk} | {fmt(sm['y1']['op'])} | {fmt(sm['y1']['net_standalone'])} | {fmt(sm['y1']['net_whole'])} | {fmt(sm['y2']['op'])} | {fmt(sm['y2']['net_standalone'])} | {fmt(sm['y2']['net_whole'])} | {fmt(sm['y1']['op'] + sm['y2']['op'])} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:time-->")
    add("| シナリオ | 価格案 | 1年目 経営者の投入時間(h) | 2年目 投入時間(h) | 2年累計 税引前(人件費なし) | 〃 時給A 3,229円で換算後 | 〃 時給B 6,000円 | 〃 時給C 5,000円 | 超過時間(h・2年) |")
    add("|---|---|---|---|---|---|---|---|---|")
    for scn in SCEN:
        for pk in PLANS:
            sm = results[(scn, pk)][1]
            two = sm["y1"]["op"] + sm["y2"]["op"]
            hrs = sm["y1"]["hours"] + sm["y2"]["hours"]
            add(f"| {scn} | {pk} | {sm['y1']['hours']:.0f} | {sm['y2']['hours']:.0f} | {fmt(two)} | {fmt(two - hrs * 3229)} | {fmt(two - hrs * 6000)} | {fmt(two - hrs * 5000)} | {sm['y1']['overload'] + sm['y2']['overload']:.0f} |")
    add("<!--/TABLE-->")
    add()

    for key, title in (("基本/M", "基本×M"), ("悲観/M", "悲観×M"), ("楽観/M", "楽観×M")):
        scn, pk = key.split("/")
        res = results[(scn, pk)][0]
        add(f"<!--TABLE:monthly_{scn}-->")
        add(f"【{title}】月次（1〜12か月目。円。A_t=新規試用、N_t=試用中＋有料＋無料の有効社数、P_t=有料社数）")
        add()
        add("| 月 | A_t | 試用中 | P_t(有料) | 無料 | N_t | 解約等C_t | 売上 | 手数料 | インフラ固定 | インフラ従量 | 地図API | 広告 | 保険等 | 貸倒 | 一回費 | 営業利益 | 累計現金 | 投入h |")
        add("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
        for r in res["rows"][:12]:
            add(f"| {r['t']} | {r['A']:.2f} | {r['trial']:.2f} | {r['P']:.2f} | {r['F']:.2f} | {r['N']:.2f} | {r['C']:.2f} | {fmt(r['rev'])} | {fmt(r['fees'])} | {fmt(r['fixed_infra'])} | {fmt(r['var_infra'])} | {fmt(r['maps'])} | {fmt(r['ads'])} | {fmt(r['ins'])} | {fmt(r['baddebt'])} | {fmt(r['onetime'])} | {fmt(r['op'])} | {fmt(r['cum_cash'])} | {r['hours']:.0f} |")
        add()
        add(f"2年目（四半期合計。円）")
        add()
        add("| 四半期 | 期末 有料P | 期末 N | 売上 | 経常費 | 一回費 | 営業利益 | 期末 累計現金 | 投入h |")
        add("|---|---|---|---|---|---|---|---|---|")
        for q in range(4):
            rs = res["rows"][12 + 3 * q: 15 + 3 * q]
            add(f"| 2年目Q{q+1} | {rs[-1]['P']:.1f} | {rs[-1]['N']:.1f} | {fmt(sum(x['rev'] for x in rs))} | {fmt(sum(x['recurring'] for x in rs))} | {fmt(sum(x['onetime'] for x in rs))} | {fmt(sum(x['op'] for x in rs))} | {fmt(rs[-1]['cum_cash'])} | {sum(x['hours'] for x in rs):.0f} |")
        add("<!--/TABLE-->")
        add()

    add("<!--TABLE:breakdown-->")
    add("| シナリオ×価格案 | 年 | 売上 | 手数料 | インフラ(固定＋段階) | インフラ(従量) | 地図API | 広告費 | 保険等 | 貸倒 | 経常費計 | 一回費 |")
    add("|---|---|---|---|---|---|---|---|---|---|---|---|")
    for scn in SCEN:
        sm = results[(scn, "M")][1]
        for yn, y in (("1年目", sm["y1"]), ("2年目", sm["y2"])):
            add(f"| {scn}×M | {yn} | {fmt(y['revenue'])} | {fmt(y['fees'])} | {fmt(y['fixed_infra'])} | {fmt(y['var_infra'])} | {fmt(y['maps'])} | {fmt(y['ads'])} | {fmt(y['ins'])} | {fmt(y['baddebt'])} | {fmt(y['recurring'])} | {fmt(y['onetime'])} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:sens-->")
    add("| 順位 | 前提 | 悪い側の値 → 2年累計 税引前 | 良い側の値 → 2年累計 税引前 | 振れ幅 | 悪い側 2年末の有料社数 | 良い側 2年末の有料社数 |")
    add("|---|---|---|---|---|---|---|")
    for i, r in enumerate(sens, 1):
        add(f"| {i} | {r['name']} | {fmt(r['bad']['two_year'])} | {fmt(r['good']['two_year'])} | {fmt(r['swing'])} | {r['bad']['end_P']:.1f} | {r['good']['end_P']:.1f} |")
    add(f"| 基準 | 基本×M | {fmt(y2cum_op(base_sum))} | （同左） | - | {base_sum['y2']['end_P']:.1f} | - |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:extra-->")
    add("| 条件 | 1年目 税引前 | 2年目 税引前 | 2年末 有料(社) |")
    add("|---|---|---|---|")
    for k, v in extra.items():
        add(f"| {k} | {fmt(v['y1']['op'])} | {fmt(v['y2']['op'])} | {v['y2']['end_P']:.1f} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:scan-->")
    add("| 月額(税別) | 2年目 売上 | 2年末 有料(社) | 2年累計 税引前(人件費なし) | 〃 時給A換算後 | 〃 時給B換算後 |")
    add("|---|---|---|---|---|---|")
    for r in scan:
        add(f"| {r['price']:,}円 | {fmt(r['y2_rev'])} | {r['end_P']:.1f} | {fmt(r['two_year_op'])} | {fmt(r['two_year_after_time_A'])} | {fmt(r['two_year_after_time_B'])} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:breakeven-->")
    add("| シナリオ/価格案 | 固定的な経常費(月) | 1社あたり限界利益(月) | 損益分岐の有料社数(人件費なし) | 時給A込み(サポート工数のみ) | 時給B込み | 時給C込み |")
    add("|---|---|---|---|---|---|---|")
    for k, v in be.items():
        def f(x): return "成立せず" if x == float("inf") else f"{x:.1f}"
        add(f"| {k} | {fmt(v['fixed_month'])} | {fmt(v['contrib_per_co'])} | {f(v['breakeven_paid'])} | {f(v['breakeven_paid_with_support_time']['A'])} | {f(v['breakeven_paid_with_support_time']['B'])} | {f(v['breakeven_paid_with_support_time']['C'])} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:capacity-->")
    add("| シナリオ | 固定的な月間工数(開発保守＋営業＋障害)h | H=40hでの一人対応の上限(社) | H=20hの場合 | H=60hの場合 |")
    add("|---|---|---|---|---|")
    for scn in SCEN:
        s = SCEN[scn]; fh = cap[scn]["fixed_hours"]
        add(f"| {scn} | {fh:.0f} | {max(0,(40-fh)/s['sup_h']):.1f} | {max(0,(20-fh)/s['sup_h']):.1f} | {max(0,(60-fh)/s['sup_h']):.1f} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:gonogo-->")
    add("| 持ち出し上限額(仮定) | 悲観×M | 基本×M | 楽観×M |")
    add("|---|---|---|---|")
    mc = {scn: results[(scn, "M")][1]["min_cum_cash"] for scn in SCEN}
    add(f"| （参考）24か月内の最低累計現金 | {fmt(mc['悲観'])}円 | {fmt(mc['基本'])}円 | {fmt(mc['楽観'])}円 |")
    for g in gonogo:
        add(f"| {g['limit']:,}円 | " + " | ".join(("上限内" if g[s_]['ok'] else "超過") for s_ in SCEN) + " |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:scale-->")
    add("| 顧客数(全社有料と仮定) | 経常費(インフラ＋保険等・地図除く) | 地図API 上限あり(120回/社) | 地図API 上限なし(120回/社) | 地図API 悲観の需要(600回/社・Pro・上限なし) | M売上 | M利益(地図上限あり) | M利益(悲観の地図) | S売上 | S利益(地図上限あり) | S利益(悲観の地図) |")
    add("|---|---|---|---|---|---|---|---|---|---|---|")
    for r in scale:
        add(f"| {r['n']}社 | {fmt(r['infra'])} | {fmt(r['maps_cap120'])} | {fmt(r['maps_uncapped120'])} | {fmt(r['maps_stress600'])} | {fmt(r['rev_M'])} | {fmt(r['profit_M'])} | {fmt(r['profit_stress_M'])} | {fmt(r['rev_S'])} | {fmt(r['profit_S'])} | {fmt(r['profit_stress_S'])} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:minprice-->")
    add("| シナリオ(サポート時間/社・月) | 時給A 3,229円 | 時給C 5,000円 | 時給B 6,000円 | サポート半減・時給A | 半減・時給C | 半減・時給B |")
    add("|---|---|---|---|---|---|---|")
    for scn in SCEN:
        add(f"| {scn}（{SCEN[scn]['sup_h']}h） | {fmt(minp[scn]['A'])} | {fmt(minp[scn]['C'])} | {fmt(minp[scn]['B'])} | {fmt(minp_half[scn]['A'])} | {fmt(minp_half[scn]['C'])} | {fmt(minp_half[scn]['B'])} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:scan_strong-->")
    add("| 月額(税別) | 2年目 税引前 | 2年累計 税引前(人件費なし) | 2年末 有料(社) |")
    add("|---|---|---|---|")
    for r in scan_strong:
        add(f"| {r['price']:,}円 | {fmt(r['y2_op'])} | {fmt(r['two_year_op'])} | {r['end_P']:.1f} |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:market-->")
    add(f"| 段階 | 低 | 中 | 高 | 根拠・区分 |")
    add("|---|---|---|---|---|")
    add(f"| TAM 建設業許可業者数 | {tam:,} | {tam:,} | {tam:,} | 約48.4万（令和6年度末）。厚労省資料（素材03）。事実 |")
    add(f"| SAM 外構・舗装・土木・とび土工系かつ従業員30名以下かつ業務のクラウド利用に前向き | {sam[0]:,.0f} | {sam[1]:,.0f} | {sam[2]:,.0f} | 系統の割合20/30/40%、小規模80/85/90%、前向き30/45/60%。すべて仮定(根拠なし)。二次の延べ比率（とび・土工38%、土木27%）は重複あり |")
    add(f"| SOM 2年以内に有料化できる社数 | {som[0]:,.0f} | {som[1]:,.0f} | {som[2]:,.0f} | SAMの0.05/0.2/0.5%。仮定(根拠なし) |")
    add(f"| 一人対応の上限(H=40h) | {cap['悲観']['cap_companies']:.0f} | {cap['基本']['cap_companies']:.0f} | {cap['楽観']['cap_companies']:.0f} | 悲観/基本/楽観の工数仮定から計算。推計 |")
    add("<!--/TABLE-->")
    add()

    add("<!--TABLE:own-->")
    add(f"| F案 自社利用のみ | 年額コスト {fmt(own['annual_cost'])}円（Vercel Pro＋Supabase Pro＋Apple＋ドメイン） | 自社の削減効果の仮定の幅 月 {fmt(own['benefit_month_low'])}〜{fmt(own['benefit_month_high'])}円（年 {fmt(own['benefit_year_low'])}〜{fmt(own['benefit_year_high'])}円。素材06 4-2の仮定。実測なし） |")
    add("<!--/TABLE-->")

    with open(os.path.join(HERE, "_tables.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(md))

    # 検算（合計・累計・符号）
    for (scn, pk), (res, sm) in results.items():
        rows = res["rows"]
        assert abs(sum(r["op"] for r in rows) - (sm["y1"]["op"] + sm["y2"]["op"])) < 1e-6
        assert abs(rows[-1]["cum_op"] - (sm["y1"]["op"] + sm["y2"]["op"])) < 1e-6
        for r in rows:
            assert abs(r["op"] - (r["rev"] - r["recurring"] - r["onetime"])) < 1e-6
            assert r["P"] >= -1e-9 and r["N"] >= -1e-9
    print("検算OK（N_t=N_(t-1)+A_t-C_t、営業利益=売上-経常費-一回費、24か月合計=累計）")
    for (scn, pk), (res, sm) in results.items():
        print(scn, pk, "Y1 rev %.0f op %.0f | Y2 rev %.0f op %.0f | P1 %.1f P2 %.1f | N2 %.1f | mincash %.0f | BE %s | hrs %.0f/%.0f" % (
            sm["y1"]["revenue"], sm["y1"]["op"], sm["y2"]["revenue"], sm["y2"]["op"], sm["y1"]["end_P"], sm["y2"]["end_P"],
            sm["y2"]["end_N"], sm["min_cum_cash"], sm["breakeven_month_monthly"], sm["y1"]["hours"], sm["y2"]["hours"]))


if __name__ == "__main__":
    main()
