#!/usr/bin/env python3
"""B3 AIサポート設計と人間時間 -- 本人の時間(1日2時間)で何社まで足りるかの計算。
作成日 2026-11-04 / 標準ライブラリのみ・外部通信なし。
実行: python3 -I B3_support_model.py   -> B3_result.json を同じ場所に書き、主な表を標準出力へ出す。

区分:
 【事実】 公式ページ・公開資料で確認した値(出典は B3_AIサポート設計と人間時間.md の出典台帳)
 【仮定】 根拠が弱い置いた値。必ず感度分析(tornado)で幅を見る。出所のない数字を事実として使わない。
 シナリオの並びは全て (悲観, 基本, 楽観) の順。
"""
import json, os, math

HERE = os.path.dirname(os.path.abspath(__file__))
SCN = ("悲観", "基本", "楽観")
FX = 157.80  # 円/ドル (A2 §0。三菱UFJ公示TTS/TTBの中値。11-02表示。1円の変動は結論に効かない)

# ---------------------------------------------------------------- 1. 問い合わせの分類
# tickets : 1社・1か月あたりの問い合わせ件数 (悲観=多い, 基本, 楽観=少ない)
#   根拠(方向): Zendesk 2025 を引いた二次資料 B2B SaaS 年4〜8件/顧客(=月0.3〜0.7)。これを
#   「実際に使う人数(5/6/9人)」へ掛けた 1.5/3.0/6.0 件が総数の目安【仮定】。内訳は【仮定】。
# ai      : AIだけで完結する割合 (悲観, 基本, 楽観)
#   悲観の物差し: Gartner 2023 の問い合わせ種類別の解決率(トラブル解決36%, アカウント変更27%,
#     登録・有効化24%, 請求争い17%, 口座情報43%, 支払40%) ※生成AI前の調査
#   楽観の上限: Intercom の自社発表 76%(定義: 人の介入なしで完全に解決。日付なし・全問い合わせの平均)
#   独立の小規模検証 38〜53% は二次情報。いずれも「建設業の小規模SaaS」の値ではない=不確実。
# minutes : AIで解決しなかった1件に人間がかける分(基本値)。AIが要約・再現手順・下書きを付ける前提
CATS = [
    dict(id="C1", name="使い方の質問",
         tickets=(2.0, 1.0, 0.6), ai=(0.40, 0.60, 0.76), minutes=8),
    dict(id="C2", name="不具合の一次切り分け",
         tickets=(1.0, 0.5, 0.25), ai=(0.25, 0.40, 0.55), minutes=15),
    dict(id="C3", name="データ修正の依頼",
         tickets=(0.8, 0.4, 0.2), ai=(0.20, 0.35, 0.50), minutes=15),
    dict(id="C4", name="権限・招待・ログイン不具合(6桁コード不達ほか)",
         tickets=(0.8, 0.4, 0.2), ai=(0.25, 0.45, 0.60), minutes=10),
    dict(id="C5", name="請求・契約・解約",
         tickets=(0.30, 0.15, 0.08), ai=(0.17, 0.35, 0.50), minutes=15),
    dict(id="C6", name="機能要望",
         tickets=(0.6, 0.3, 0.1), ai=(0.85, 0.92, 0.97), minutes=3),
    dict(id="C7", name="障害・データ消失・個人情報の疑い",
         tickets=(0.05, 0.02, 0.005), ai=(0.0, 0.0, 0.0), minutes=60),
    dict(id="C8", name="電話でしか話さない顧客(折返し)",
         tickets=(0.40, 0.15, 0.05), ai=(0.0, 0.0, 0.0), minutes=20),
]
MIN_MULT = (1.5, 1.0, 0.65)   # 1件あたり人間の所要時間の倍率【仮定】
FIX_MULT = (1.5, 1.0, 0.6)    # 固定業務の時間の倍率【仮定】
# C9 現場導入の立会い・教育 は「新規の有料1社あたり」の1回事象として別に持つ
ONBOARD_H = 1.5    # 基本: 30分の初回オンライン+事前準備+フォロー【仮定】
SALES_PER_NEW_H = 5.0  # 基本: 有料1社を取るまでの営業・試用対応(転換率20%で試用5社×約1h)【仮定。A4の転換率と整合】
ANNUAL_CHURN = (0.25, 0.12, 0.06)  # A4 の年間解約率(悲観/基本/楽観)。下限は許可失効3.7%/年【事実】

# ---------------------------------------------------------------- 2. サポート以外の固定業務(月あたり時間, 基本値)
# a=会社数に関係なくかかる時間, b=1社増えるごとに増える時間
FIXED = [
    dict(name="請求・入金確認・督促", a=1.0, b=0.12, note="請求書払い40%・カード60%の想定(前回07の構成比)。カード自動なら b は約0.03"),
    dict(name="経理(記帳・インボイス・消費税)", a=2.0, b=0.02, note="課税事業者か未確認"),
    dict(name="OS/SDK/依存パッケージ/セキュリティ更新", a=4.0, b=0.0, note="年間約48時間を月に均した値"),
    dict(name="ストア審査対応(iOS/Play)", a=2.25, b=0.0, note="月1.5回の版 x 1回1.5時間"),
    dict(name="障害対応(監視・復旧・事後説明)", a=3.0, b=0.03, note="Supabase Pro/Vercel Pro にSLAなし(A2)。自前で見る範囲"),
    dict(name="法務・契約・個人情報の対応", a=0.5, b=0.0, note="開示請求・規約更新・弁護士連絡"),
    dict(name="クラウド費用・取引先の管理", a=0.5, b=0.0, note="Maps 上限・請求確認"),
    dict(name="合同説明会/オフィスアワー", a=1.5, b=0.0, note="月2回 x 45分。個別対応をここへ寄せる"),
    dict(name="AIサポートの運用(週次レビュー・手引更新・評価セット)", a=3.0, b=0.005, note="週20会話の抜き取り30分 x 4 + 手引更新1h"),
    dict(name="営業の基本(SNS・問い合わせ・資料)", a=3.0, b=0.0, note="新規1社あたりの営業は別項(SALES_PER_NEW_H)"),
    dict(name="不具合修正(AI実装+人間の確認・配備)", a=4.5, b=0.045, note="件数=(3+0.03 x 社数)件/月 x 1件1.5時間"),
]
DEV_SUPERVISION_H = 10.0  # 新機能の指示・検収。0=保守専念, 10=開発継続【仮定】

def churn_month(sc):
    return 1 - (1 - ANNUAL_CHURN[sc]) ** (1 / 12)

def support_h_per_company(sc, ai_override=None, tickets_override=None, min_mult_override=None):
    """1社・1か月の、サポート対応に使う人間の時間(h)。電話などの折返しを含む。"""
    tot = 0.0
    for c in CATS:
        t = c["tickets"][sc] if tickets_override is None else c["tickets"][1] * tickets_override
        ai = c["ai"][sc] if ai_override is None else min(1.0, max(0.0, c["ai"][1] + ai_override)) if c["ai"][1] > 0 else 0.0
        mm = MIN_MULT[sc] if min_mult_override is None else min_mult_override
        tot += t * (1 - ai) * c["minutes"] * mm / 60.0
    return tot

def tickets_total(sc):
    return sum(c["tickets"][sc] for c in CATS)

def ai_share_weighted(sc):
    """件数ベースのAI完結率(全問い合わせのうちAIだけで終わる割合)"""
    tt = tickets_total(sc)
    return sum(c["tickets"][sc] * c["ai"][sc] for c in CATS) / tt

def fixed_a(sc, dev=0.0):
    return sum(f["a"] for f in FIXED) * FIX_MULT[sc] + dev

def fixed_b(sc):
    return sum(f["b"] for f in FIXED) * FIX_MULT[sc]

def per_new_h(sc):
    return (ONBOARD_H + SALES_PER_NEW_H) * FIX_MULT[sc]

def hours(N, sc, growth=0.0, dev=0.0, **ov):
    sup = support_h_per_company(sc, **ov)
    slope = sup + fixed_b(sc) + (churn_month(sc) + growth) * per_new_h(sc)
    return fixed_a(sc, dev) + N * slope

def slope(sc, growth=0.0, **ov):
    return support_h_per_company(sc, **ov) + fixed_b(sc) + (churn_month(sc) + growth) * per_new_h(sc)

def n_max(cap, sc, growth=0.0, dev=0.0, **ov):
    a = fixed_a(sc, dev)
    if cap <= a:
        return 0
    return int(math.floor((cap - a) / slope(sc, growth, **ov)))

def n_custom(cap, sc=1, a_scale=1.0, b_scale=1.0, t_scale=1.0, ai_delta=0.0, m_scale=1.0, growth=0.0, dev=0.0):
    """改善策を重ねた場合の上限社数。各倍率は基本値に対する倍率/加算(ai_delta は完結率の加算, 0がない項目は不変)。"""
    sup = 0.0
    for c in CATS:
        t = c["tickets"][sc] * t_scale
        ai = c["ai"][sc]
        ai = max(0.0, min(0.99, ai + ai_delta)) if ai > 0 else 0.0
        sup += t * (1 - ai) * c["minutes"] * MIN_MULT[sc] * m_scale / 60.0
    a = fixed_a(sc, 0.0) * a_scale + dev
    sl = sup + fixed_b(sc) * b_scale + (churn_month(sc) + growth) * per_new_h(sc)
    if cap <= a:
        return 0
    return int(math.floor((cap - a) / sl))

# ---------------------------------------------------------------- 3. 人間時間の天井
CAPS = {"平日のみ(1日2h x 20日)": 40.0, "毎日(1日2h x 30日)": 60.0}
WEEKDAY_EXACT = 2.0 * 21.7  # 参考: 平日21.7日 => 43.4h (A4は44hを使用)
RESERVE = 0.85              # 計画上は天井の85%までに抑える(突発の余白)

# ---------------------------------------------------------------- 4. AI費用 (A2 §7 の公式単価 USD/100万トークン)
PRICE = {
    "Haiku 5.5":  dict(inp=0.10, out=0.50, cread=0.01, cw5=0.125),
    "Sonnet 5.5": dict(inp=2.00, out=10.0, cread=0.10, cw5=2.50),
}
JP_TOKEN = 1.30          # 日本語でトークンが約30%増える(A2 §7-1。内容次第)
BASE_CTX = 6000          # 手引き・規則のプロンプト部分(キャッシュ対象)【仮定】
USER_MSG = 600           # 1ターンのユーザー文+画面の状態【仮定】
OUT_TOK = 500            # 1回答の出力【仮定】
TURNS = 4

def conv_cost_usd(model, hit, turns=TURNS):
    p = PRICE[model]
    total = 0.0
    for k in range(1, turns + 1):
        new_in = (USER_MSG + 500 * (k - 1)) * JP_TOKEN
        cached = BASE_CTX * JP_TOKEN
        out = OUT_TOK * JP_TOKEN
        if hit <= 0:
            c_cached = cached * p["inp"]
        else:
            c_cached = cached * (hit * p["cread"] + (1 - hit) * p["cw5"])
        total += (c_cached + new_in * p["inp"] + out * p["out"]) / 1e6
    return total

# ---------------------------------------------------------------- 5. プラン別の人間時間と下限価格
FREE_H = 0.02           # 無料: 人間が受けるのは安全(障害・個人情報)の通報と不正対策のみ【仮定】
PREMIUM_EXTRA_H = 0.65 + 0.17  # 月1回30分の立会い(準備込み0.65h) + 折返し電話の追加(0.5回x20分)
FREE_PER_PAID = 3.0     # 有料1社あたりの無料利用社数【仮定】
PREMIUM_SHARE = 0.15    # 有料のうち上位の割合【仮定】
WAGES = {"3,229円/h(労務単価25,834円/8h)": 3229, "5,000円/h(外注単価の仮置き)": 5000, "6,000円/h(本業の粗利/時)": 6000}
TOOLS_YEN_PER_CO = 0.0  # 管理ツールは自前(Supabase表+管理画面)で0円。外部ツールを入れる場合は md を参照

def plan_slope(sc, plan, growth=0.0):
    base = slope(sc, growth)
    if plan == "標準":
        return base
    if plan == "上位":
        return base + PREMIUM_EXTRA_H
    if plan == "無料":
        return FREE_H
    raise ValueError(plan)

def n_max_mix(cap, sc, growth=0.0, dev=0.0, premium_share=PREMIUM_SHARE, free_per_paid=FREE_PER_PAID):
    a = fixed_a(sc, dev)
    if cap <= a:
        return 0
    s = (1 - premium_share) * plan_slope(sc, "標準", growth) + premium_share * plan_slope(sc, "上位", growth) \
        + free_per_paid * FREE_H
    return int(math.floor((cap - a) / s))

# ---------------------------------------------------------------- 6. 実装工数(AI実装+本人の確認)
IMPL = [
    ("support-chat Edge Function(認証・上限・Anthropic呼び出し・ログ)", 6),
    ("アプリ内チャット画面(Web/Capacitor)・同意画面・引き継ぎボタン・評価ボタン", 10),
    ("取扱説明書(Notion)を参照データ化+同期手順", 6),
    ("QA拡充(約150問)・画面別ヘルプの文面", 12),
    ("問い合わせ表+管理画面+メール通知(Resend)+期限の時計", 12),
    ("評価セット100問+回帰実行+指標画面", 10),
    ("個人情報の隠し処理・保管期限・同意文", 6),
    ("障害の自動告知(監視→status.json→アプリ内バナー+メール)", 6),
    ("プロンプト注入・情報漏えいの試験(赤チーム)", 6),
    ("規約・SLA・サポート範囲・プライバシーの文案(弁護士確認は別)", 8),
    ("動画マニュアル3本(ログイン/日報/予定)", 8),
]
IMPL_MULT = (1.4, 1.0, 0.7)
HUMAN_SHARE = 0.40  # 実装作業のうち本人の指示・確認・試験・録画に取られる割合【仮定】

# ---------------------------------------------------------------- 7. 誤案内の見込み(リスク予算, 全て【仮定】)
ERR_RATE = (0.10, 0.05, 0.02)     # AIが答えた回答のうち誤りを含む割合
HARM_SHARE = (0.15, 0.10, 0.05)   # 誤りのうち金額・法務・データに響く割合

# ---------------------------------------------------------------- 8. A4 のSOM(有料社数, 36か月) ※マイルストーンのみ
SOM = {"悲観": {12: 2, 24: 5, 36: 7}, "基本": {12: 12, 24: 29, 36: 44}, "楽観": {12: 47, 24: 114, 36: 177}}

def crossing_month(sc, cap_n):
    pts = [(0, 0)] + sorted(SOM[sc].items())
    for (m0, n0), (m1, n1) in zip(pts, pts[1:]):
        if n1 >= cap_n > n0:
            return round(m0 + (m1 - m0) * (cap_n - n0) / (n1 - n0), 1)
    return None  # 36か月でも届かない

def main():
    R = {}
    # --- 分類表
    rows = []
    for c in CATS:
        r = dict(id=c["id"], name=c["name"], tickets=c["tickets"], ai=c["ai"], minutes_base=c["minutes"])
        r["human_min_per_company_month"] = [round(c["tickets"][i] * (1 - c["ai"][i]) * c["minutes"] * MIN_MULT[i], 1) for i in range(3)]
        rows.append(r)
    R["categories"] = rows
    R["tickets_total"] = [round(tickets_total(i), 3) for i in range(3)]
    R["ai_share_weighted"] = [round(ai_share_weighted(i), 3) for i in range(3)]
    R["support_h_per_company_month"] = [round(support_h_per_company(i), 3) for i in range(3)]
    # AIが無い場合
    noai = []
    for i in range(3):
        t = 0
        for c in CATS:
            t += c["tickets"][i] * c["minutes"] * MIN_MULT[i] / 60
        noai.append(round(t, 3))
    R["support_h_per_company_month_noai"] = noai
    R["human_time_cut_by_ai"] = [round(1 - R["support_h_per_company_month"][i] / noai[i], 3) for i in range(3)]

    # --- 固定業務
    R["fixed_a_total"] = [round(fixed_a(i), 2) for i in range(3)]
    R["fixed_b_total"] = [round(fixed_b(i), 3) for i in range(3)]
    R["per_new_h"] = [round(per_new_h(i), 2) for i in range(3)]
    R["churn_month"] = [round(churn_month(i), 4) for i in range(3)]
    R["slope_h_per_company"] = {
        "維持(成長0%/月)": [round(slope(i, 0.0), 3) for i in range(3)],
        "成長中(3%/月)": [round(slope(i, 0.03), 3) for i in range(3)],
    }

    # --- 天井: 何社まで
    ceil = {}
    for capname, cap in CAPS.items():
        for dev in (0.0, DEV_SUPERVISION_H):
            for g in (0.0, 0.03):
                key = f"{capname}|開発{'継続' if dev else '専念なし(保守のみ)'}|成長{int(g*100)}%/月"
                ceil[key] = {SCN[i]: n_max(cap, i, g, dev) for i in range(3)}
    R["ceiling"] = ceil
    # 計画上限(85%)
    ceil85 = {}
    for capname, cap in CAPS.items():
        ceil85[capname] = {SCN[i]: n_max(cap * RESERVE, i, 0.0, 0.0) for i in range(3)}
    R["ceiling_85pct_maintenance_no_growth"] = ceil85
    R["ceiling_exact_weekday_43_4h"] = {SCN[i]: n_max(WEEKDAY_EXACT, i, 0.0, 0.0) for i in range(3)}
    # 無料枠を含む混在(標準85%/上位15% + 有料1社あたり無料3社)
    mix = {}
    for capname, cap in CAPS.items():
        mix[capname] = {SCN[i]: n_max_mix(cap, i, 0.0, 0.0) for i in range(3)}
    R["ceiling_with_plan_mix_maintenance_no_growth"] = mix
    # 内訳(基本, 20社と50社の月間時間)
    brk = {}
    for N in (10, 20, 30, 50, 100):
        sc = 1
        sup = N * support_h_per_company(sc)
        fb = N * fixed_b(sc)
        nw = N * (churn_month(sc)) * per_new_h(sc)
        fa = fixed_a(sc)
        brk[N] = dict(固定a=round(fa, 1), サポート=round(sup, 1), 社数比例の固定業務=round(fb, 1),
                      新規対応=round(nw, 1), 合計=round(fa + sup + fb + nw, 1))
    R["breakdown_base"] = brk

    # --- SOMとの交点
    cross = {}
    for i, sc in enumerate(SCN):
        for capname, cap in CAPS.items():
            n = n_max(cap, i, 0.0, 0.0)
            cross[f"{sc}|{capname}"] = dict(cap_n=n, cross_month=crossing_month(sc, n) if n > 0 else 0,
                                           som36=SOM[sc][36])
    R["som_vs_ceiling"] = cross

    # --- 感度(基本, 平日40h, 成長0, 開発なし): 1要素ずつ動かす
    base_n = n_max(40.0, 1)
    tor = {"基準": base_n}
    tor["問い合わせ件数 x0.5"] = n_max(40.0, 1, tickets_override=0.5)
    tor["問い合わせ件数 x2"] = n_max(40.0, 1, tickets_override=2.0)
    tor["AI完結率 +15pt"] = n_max(40.0, 1, ai_override=0.15)
    tor["AI完結率 -15pt"] = n_max(40.0, 1, ai_override=-0.15)
    tor["1件の人間時間 x0.5"] = n_max(40.0, 1, min_mult_override=0.5)
    tor["1件の人間時間 x2"] = n_max(40.0, 1, min_mult_override=2.0)
    # 固定a を ±30%
    def n_with_fixed_scale(f):
        a = fixed_a(1) * f
        return int(math.floor((40.0 - a) / slope(1)))
    tor["固定業務(a) x0.7"] = n_with_fixed_scale(0.7)
    tor["固定業務(a) x1.3"] = n_with_fixed_scale(1.3)
    # 社数比例の固定業務 b を 半分/2倍
    def n_with_b_scale(f):
        s = support_h_per_company(1) + fixed_b(1) * f + churn_month(1) * per_new_h(1)
        return int(math.floor((40.0 - fixed_a(1)) / s))
    tor["社数比例の固定業務(b) x0.5(カード自動請求)"] = n_with_b_scale(0.5)
    tor["社数比例の固定業務(b) x2"] = n_with_b_scale(2.0)
    R["sensitivity_base_weekday40_maintenance"] = tor

    # --- 目標設計: 50社を平日40h/開発なしで回すための1社あたりサポート時間の上限
    a = fixed_a(1)
    other = fixed_b(1) + churn_month(1) * per_new_h(1)
    target = {}
    for tn in (20, 30, 50, 100):
        s_need = (40.0 - a) / tn - other
        target[tn] = round(s_need, 3)
    R["required_support_h_per_company_for_N_weekday40"] = target
    target60 = {tn: round((60.0 - a) / tn - other, 3) for tn in (20, 30, 50, 100)}
    R["required_support_h_per_company_for_N_daily60"] = target60

    # --- AI費用
    ai = {}
    for model in PRICE:
        ai[model] = {}
        for hit in (0.0, 0.5, 1.0):
            usd = conv_cost_usd(model, hit)
            ai[model][f"キャッシュ命中{int(hit*100)}%"] = dict(usd=round(usd, 5), yen=round(usd * FX, 2))
    R["ai_cost_per_conversation_4turns"] = ai
    monthly = {}
    for N in (20, 50, 100, 200):
        conv = N * tickets_total(1) + N * FREE_PER_PAID * 1.0  # 無料は1社月1会話【仮定】
        monthly[N] = dict(会話数=round(conv),
                          Haiku5_5_円=round(conv * conv_cost_usd("Haiku 5.5", 0.5) * FX),
                          Sonnet5_5_円=round(conv * conv_cost_usd("Sonnet 5.5", 0.5) * FX))
    R["ai_cost_monthly_base"] = monthly

    # --- プラン別 1社・月の人間時間と費用、下限価格
    plans = {}
    for pl in ("無料", "標準", "上位"):
        h = plan_slope(1, pl)
        ai_yen = (conv_cost_usd("Sonnet 5.5", 0.5) * FX) * (1.0 if pl == "無料" else tickets_total(1))
        d = dict(human_h=round(h, 3), ai_yen=round(ai_yen, 1))
        for wn, w in WAGES.items():
            cost = h * w + ai_yen + TOOLS_YEN_PER_CO
            d[f"費用/{wn}"] = round(cost)
            for ratio in (0.20, 0.30):
                d[f"下限価格(費用比{int(ratio*100)}%)/{wn}"] = round(cost / ratio) if pl != "無料" else None
        plans[pl] = d
    R["plans"] = plans
    # 4,980円の価格に対する、サポート人間時間のコスト比
    R["support_cost_ratio_at_4980"] = {
        wn: round((plan_slope(1, "標準") * w) / 4980, 3) for wn, w in WAGES.items()
    }
    R["support_only_cost_ratio_at_4980"] = {
        wn: round((support_h_per_company(1) * w) / 4980, 3) for wn, w in WAGES.items()
    }
    # SaaS Capital(前回02): サポート/サクセス 9% を満たす1社あたりサポート時間
    R["h_per_company_for_9pct_support_at_4980"] = {wn: round(0.09 * 4980 / w, 3) for wn, w in WAGES.items()}

    # --- 実装工数
    impl = []
    tot = sum(h for _, h in IMPL)
    for i in range(3):
        w = tot * IMPL_MULT[i]
        impl.append(dict(scenario=SCN[i], work_h=round(w), human_h=round(w * HUMAN_SHARE)))
    R["impl_hours"] = impl
    R["impl_items"] = IMPL

    # --- 誤案内の見込み(基本, 50社)
    err = {}
    for i, sc in enumerate(SCN):
        N = 50
        conv = N * tickets_total(i)
        ai_answered = conv * ai_share_weighted(i)
        # AIが答えた(人間に引き継がない)会話に限る。引き継ぎ会話の下書きの誤りは人間が止める前提
        wrong = ai_answered * ERR_RATE[i]
        harm = wrong * HARM_SHARE[i]
        err[sc] = dict(月の会話数=round(conv), AIだけで終えた会話=round(ai_answered), 誤りを含む=round(wrong, 1),
                       うち影響大=round(harm, 2), 影響大の間隔_月=round(1 / harm, 1) if harm > 0 else None)
    R["wrong_answer_budget_50companies"] = err

    # --- 月次の「信号」: 実測時間が天井の何%か。基本で社数に換算
    sig = {}
    for capname, cap in CAPS.items():
        sig[capname] = {f"{int(f*100)}%": n_max(cap * f, 1) for f in (0.6, 0.85, 1.0)}
    R["signals_base_maintenance"] = sig

    # --- 改善を重ねたときの上限(基本, 開発なし, 成長0)
    steps = [
        ("現状の設計(基本)", dict()),
        ("A 請求をカード自動課金へ(社数比例の固定業務 x0.5)", dict(b_scale=0.5)),
        ("B +手引き・画面改善で問い合わせ半減(件数 x0.5)", dict(b_scale=0.5, t_scale=0.5)),
        ("C +AI完結率+15pt・1件の人間時間 x0.8", dict(b_scale=0.5, t_scale=0.5, ai_delta=0.15, m_scale=0.8)),
        ("D +固定業務(更新・審査・不具合)を2割削減", dict(b_scale=0.5, t_scale=0.5, ai_delta=0.15, m_scale=0.8, a_scale=0.8)),
    ]
    imp = []
    for nm, kw in steps:
        imp.append(dict(step=nm, weekday40=n_custom(40.0, **kw), daily60=n_custom(60.0, **kw),
                        weekday40_dev10=n_custom(40.0, dev=DEV_SUPERVISION_H, **kw), daily60_dev10=n_custom(60.0, dev=DEV_SUPERVISION_H, **kw)))
    R["improvement_steps_base"] = imp
    # AIが全くない場合(AI完結率0%)との比較
    noai_c = {}
    for capname, cap in CAPS.items():
        noai_c[capname] = {SCN[i]: dict(AIなし=n_custom(cap, sc=i, ai_delta=-1.0), AIあり=n_custom(cap, sc=i)) for i in range(3)}
    R["ceiling_ai_vs_noai_maintenance"] = noai_c

    # --- 本人の時間1時間あたりの売上(天井の社数で満員のとき), 外部原価は引かない
    rev = {}
    for price in (3980, 4980, 7800, 9800):
        rev[price] = {}
        for capname, cap in CAPS.items():
            n = n_max(cap, 1)
            rev[price][capname] = dict(N=n, 売上_月=n * price, 円_per_本人時間=round(n * price / cap))
    R["revenue_per_owner_hour_base"] = rev

    R["_meta"] = dict(fx=FX, scn=SCN, caps=CAPS, reserve=RESERVE, weekday_exact_h=WEEKDAY_EXACT,
                      dev_supervision_h=DEV_SUPERVISION_H, onboard_h=ONBOARD_H, sales_per_new_h=SALES_PER_NEW_H,
                      min_mult=MIN_MULT, fix_mult=FIX_MULT)
    with open(os.path.join(HERE, "B3_result.json"), "w", encoding="utf-8") as f:
        json.dump(R, f, ensure_ascii=False, indent=1)
    return R

if __name__ == "__main__":
    R = main()
    P = lambda *a: print(*a)
    P("== 問い合わせ総数(件/社・月)", R["tickets_total"], " AI完結率(件数加重)", R["ai_share_weighted"])
    P("== サポート人間時間 h/社・月 (AIあり)", R["support_h_per_company_month"], " (AIなし)", R["support_h_per_company_month_noai"],
      " AIによる削減", R["human_time_cut_by_ai"])
    P("== 固定業務 a(h/月)", R["fixed_a_total"], " b(h/社)", R["fixed_b_total"], " 新規1社(h)", R["per_new_h"], " 月解約率", R["churn_month"])
    P("== 1社増えるごとの月間時間 h", R["slope_h_per_company"])
    P("== 何社まで(天井)")
    for k, v in R["ceiling"].items():
        P("  ", k, v)
    P("== 85%計画(維持・開発なし)", R["ceiling_85pct_maintenance_no_growth"])
    P("== 43.4h(平日21.7日)", R["ceiling_exact_weekday_43_4h"])
    P("== プラン混在(標準85/上位15、有料1社あたり無料3社)", R["ceiling_with_plan_mix_maintenance_no_growth"])
    P("== 内訳(基本)", R["breakdown_base"])
    P("== SOMとの交点", json.dumps(R["som_vs_ceiling"], ensure_ascii=False))
    P("== 感度(基本・平日40h・維持・開発なし)", R["sensitivity_base_weekday40_maintenance"])
    P("== 必要なサポート時間/社(平日40h)", R["required_support_h_per_company_for_N_weekday40"],
      " (毎日60h)", R["required_support_h_per_company_for_N_daily60"])
    P("== AI費用/会話(4往復)", json.dumps(R["ai_cost_per_conversation_4turns"], ensure_ascii=False))
    P("== AI費用/月(基本)", R["ai_cost_monthly_base"])
    P("== プラン", json.dumps(R["plans"], ensure_ascii=False, indent=1))
    P("== 4,980円に対するサポート人件費比(標準全体/サポートのみ)", R["support_cost_ratio_at_4980"], R["support_only_cost_ratio_at_4980"])
    P("== 9%を満たす h/社 @4,980円", R["h_per_company_for_9pct_support_at_4980"])
    P("== 実装工数", R["impl_hours"])
    P("== 誤案内(50社)", json.dumps(R["wrong_answer_budget_50companies"], ensure_ascii=False))
    P("== 信号", R["signals_base_maintenance"])
    P("== 改善を重ねた上限(基本)")
    for r in R["improvement_steps_base"]:
        P("  ", r)
    P("== AIあり/なしの上限", json.dumps(R["ceiling_ai_vs_noai_maintenance"], ensure_ascii=False))
    P("== 本人1時間あたり売上", json.dumps(R["revenue_per_owner_hour_base"], ensure_ascii=False))
