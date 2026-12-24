#!/usr/bin/env python3
"""V1 取り分と価値の計算 r4（2026-12-06）
r4: Codex C3 を受け、損益分岐を切り上げ・「挙げた月次費用込み」に表現を限定・窓口時間の感度を追加。
r3: 批判 4 本（W1）を受け、勧める形を「1 社あたり月 1,250 円の定額ライセンス料（卸値方式）＋監視役 月 10 万円」に変更。
    大手の全費用込みの損益分岐（売価別・直販／販売店経由）を追加。

目的: 協業の形ごとに「作者（監視役）の月の受取・手取り」「作業時間」「大手の残り」を社数別に出す。
原則（Codex C2 と合意）: 知財の対価＝売上の％、働く対価＝固定報酬。混ぜない。
すべて【推計】。前提値は PARAMS。出典は報告書の表。
実行: python3 V1_取り分と価値の計算.py > V1_計算結果.md
"""

P = {
    "price": 4980,             # 円/社月（税抜）11-18 本人決定の提示価格
    "infra_fixed": 8284,       # 円/月（11-18 Codex CF）
    "infra_per_co": 220,       # 円/社月（同）
    "infra_100_high": 117000,  # 円/月 100 社の高め（11-04 報告）。低めは fixed+per_co
    "ai_tools": 10000,         # 円/月 作者の AI 契約料【仮定】
    "card_fee": 0.036,         # 作者が自分で請求する時（Stripe 国内カード 3.6%）
    "ops_fixed_h": 16,         # 時間/月 作者が基盤を持つ時の固定運用【仮定】
    "l1_h_per_co": 0.5,        # 時間/社月 作者が一次対応（11-18 Codex CF）
    "l2_h_per_co": 0.15,       # 時間/社月 作者が二次対応だけ【仮定】
    "per_co_fee": 1250,        # 円/社月 勧める形のライセンス料（4,980 円の約 25%・9,800 円の約 13%）【交渉案】
    "per_co_floor": 1000,      # 円/社月 下限（撤退線）【交渉案】
}
SCALES = [30, 100, 300, 1000]


def infra_low(n):
    return P["infra_fixed"] + P["infra_per_co"] * n


def infra_high(n):
    # 1 社 3.4 万・100 社 11.7 万（11-04 報告）を直線でつなぐ
    return 34000 + (117000 - 34000) * (n - 1) / 99 if n <= 100 else 117000 + (n - 100) * 830


# name, share, fixed_fee, fixed_hours, author_pays_infra, author_bills, support, note
MODELS = [
    ("A 紹介（相手は紹介だけ）", 0.80, 0, None, True, True, "L1",
     "相手 20%（紹介手数料の相場 20〜30% の下側）。契約・請求・対応は全部作者"),
    ("B 再販（相手が売って請求）", 0.75, 0, None, True, False, "L2",
     "相手 25%（卸値＝定価の 70〜80% の中ほど）。作者は基盤・二次対応・規約上の責任"),
    ("C 勧める形：1 社 1,250 円＋監視役", "per_co", 100000, 15, False, False, "-",
     "ライセンス料 1 社あたり月 1,250 円（売価は相手が決める）＋監視役 月 10 万円（15h まで）。作者は本番データに触れない"),
    ("C' 同上＋監視を厚く", "per_co", 150000, 20, False, False, "-",
     "ライセンス料は同じ、仕事が増える分を固定報酬 15 万円（20h まで、超過 8,000 円/h）で。匿名の稼働指標だけ"),
    ("D Gemini 案：低料率＋一時金", 0.10, 200000, 15, False, False, "-",
     "10%＋月 20 万円（15〜25 万の中ほど）＋一時金 150〜300 万円（月の表には含めない）"),
]


def lic(model, n, price=None):
    """作者のライセンス料の受取（円/月）"""
    share = model[1]
    price = P["price"] if price is None else price
    return P["per_co_fee"] * n if share == "per_co" else price * n * share


def author(model, n):
    name, share, fee, fh, pays_infra, bills, sup, _ = model
    rev = P["price"] * n
    recv = lic(model, n) + fee
    cost = P["ai_tools"]
    if pays_infra:
        cost += infra_low(n)  # 作者が持つ時は安い側で（高い側は報告で注記）
    if bills:
        cost += rev * P["card_fee"]
    if fh is not None:
        hours = fh
    else:
        hours = P["ops_fixed_h"] + n * (P["l1_h_per_co"] if sup == "L1" else P["l2_h_per_co"])
    return rev, recv, recv - cost, hours


def partner_left(model, n, infra_fn):
    name, share, fee, fh, pays_infra, bills, sup, _ = model
    rev = P["price"] * n
    left = rev - lic(model, n) - fee
    if not pays_infra:
        left -= infra_fn(n)
    return left


FC = {  # 大手側の全費用の仮定（W1 事業責任者の批判の置き方。すべて【仮定】）
    "support_h": 0.3, "support_rate": 4000,   # 一次対応 0.3h/社月 × 4,000 円/h
    "dealer": 0.25,                            # 販売店経由の時の販売店の取り分（売価の 25%）
    "engineers": 400000,                       # 代わりの技術者 2 名 × 各 0.25 人分（合計 0.5 人分）＝ 約 40 万円/月
}


def fullcost_breakeven(price, dealer, support_h=None):
    """挙げた月次費用だけでの損益分岐（初期投資の回収・営業獲得費・決済費の前）。社数は切り上げ。"""
    import math
    sh = FC["support_h"] if support_h is None else support_h
    per = price * (1 - (FC["dealer"] if dealer else 0)) - P["per_co_fee"] - P["infra_per_co"] - sh * FC["support_rate"]
    fixed = 100000 + FC["engineers"] + P["infra_fixed"]
    return per, fixed, (math.ceil(fixed / per) if per > 0 else float("inf"))


def fullcost_table():
    out = ["前提【仮定】: 作者へ 1 社 1,250 円＋固定 10 万円、基盤 1 社 220 円＋固定 8,284 円（安い側）、一次対応 0.3h/社月×4,000 円、代わりの技術者 2 名×各 0.25 人分（合計 0.5 人分）月 40 万円、販売店経由は売価の 25% を販売店へ。挙げた月次費用だけの計算で、初期投資（診断・課金開発・法務・引継ぎ）の回収・営業獲得費・決済費は含まない。社数は切り上げ。\n",
           "| 売価（円/社月） | 直販: 1 社の貢献 | 直販: 損益分岐 | 販売店経由: 1 社の貢献 | 販売店経由: 損益分岐 |", "|---|---|---|---|---|"]
    for price in (4980, 6980, 9800):
        d = fullcost_breakeven(price, False); r = fullcost_breakeven(price, True)
        out.append(f"| {price:,} | {d[0]:,.0f} 円 | {d[2]:,} 社 | {r[0]:,.0f} 円 | {r[2]:,} 社 |")
    out.append("")
    import math
    half = 4980 * (1 - FC["dealer"]) - P["per_co_fee"] / 2 - P["infra_per_co"] - FC["support_h"] * FC["support_rate"]
    fixed = 100000 + FC["engineers"] + P["infra_fixed"]
    out.append(f"→ 大手の採算を大きく動かすのは作者の取り分より売価と 1 社の窓口時間。4,980 円で販売店経由だと {fullcost_breakeven(4980, True)[2]:,} 社要る。作者の 1 社 1,250 円を半分にしても {math.ceil(fixed/half):,} 社まで。一方、窓口時間を 0.3h→0.5h/社月にすると {fullcost_breakeven(4980, True, 0.5)[2]:,} 社に増える（9,800 円なら {fullcost_breakeven(9800, True, 0.5)[2]:,} 社）。")
    return "\n".join(out) + "\n"


def m(x):
    """万円・小数 1 桁の四捨五入（.x5 は切り上げ。資料の表記と揃える）"""
    from decimal import Decimal, ROUND_HALF_UP
    v = (Decimal(str(round(x))) / Decimal(10000)).quantize(Decimal("0.1"), rounding=ROUND_HALF_UP)
    return f"{v:,.1f}"


def main():
    print("# V1 計算結果 r4（単位: 万円/月。価格 4,980 円/社月・税抜・全社月払い）\n")
    print("手取り＝作者の受取−作者が持つ費用（AI 契約 1 万円、作者が基盤を持つ形は基盤費の安い側、自分で請求する形はカード手数料 3.6%）。税・社保・専門家費用は除く。【推計】\n")
    print("## 1. 作者の手取りと作業時間\n")
    print("| 形 | 料率 | 固定報酬 | " + " | ".join(f"{n}社" for n in SCALES) + " |")
    print("|---|---|---|" + "---|" * len(SCALES))
    for md in MODELS:
        cells = []
        for n in SCALES:
            rev, recv, net, h = author(md, n)
            cells.append(f"{m(net)}（{h:.0f}h）")
        rate = "1,250円/社" if md[1] == "per_co" else f"{int(md[1]*100)}%"
        print(f"| {md[0]} | {rate} | {m(md[2])} | " + " | ".join(cells) + " |")
    print("\n括弧内は作者の月の作業時間。A・B は社数に比例して増える（1,000 社で 166〜516h＝人を雇う規模）。C・C' は契約の上限時間。\n")
    print("## 2. 大手の手元に残る額（営業・一次対応・修理・初期投資の前）\n")
    print("| 形 | 基盤費 | " + " | ".join(f"{n}社" for n in SCALES) + " |")
    print("|---|---|" + "---|" * len(SCALES))
    for md in MODELS[1:]:
        for lab, fn in (("安い側", infra_low), ("高い側", infra_high)):
            if md[4] and lab == "高い側":
                continue
            cells = [m(partner_left(md, n, fn)) for n in SCALES]
            print(f"| {md[0]} | {lab if not md[4] else '作者持ち'} | " + " | ".join(cells) + " |")
    print()
    print("| 社数 | 売上 | 基盤費 安い側 | 基盤費 高い側 |")
    print("|---|---|---|---|")
    for n in SCALES:
        print(f"| {n} | {m(P['price']*n)} | {m(infra_low(n))} | {m(infra_high(n))} |")
    print()
    for md in MODELS:
        print(f"- {md[0]}: {md[7]}")
    print()
    # 損益分岐: C で大手が固定報酬と基盤費を回収する社数
    for md in (MODELS[2], MODELS[3]):
        for lab, fn in (("安い側", infra_low), ("高い側", infra_high)):
            n = 1
            while partner_left(md, n, fn) < 0 and n < 5000:
                n += 1
            print(f"- {md[0]}・基盤費{lab}: 大手の残りがプラスになるのは {n} 社から（営業・一次対応の費用は別）")
    print()
    print("## 2b. 大手の損益分岐（挙げた月次費用込み・初期投資の回収前。W1 の事業責任者の仮定を明記して再計算）\n")
    print(fullcost_table())
    print("## 3. 単独で続ける場合（比較）\n")
    print("- 11-04 計画の基本の需要: 5 年後でも約 18 社・月の利益 約 2 万円（相談・代行を全部売っても約 20 万円）。【推計・記録】")
    print("- つまり C は、大手が 30 社売るだけで単独の 5 年後を上回る（30 社で作者の手取り 約 12.8 万円/月、うち 10 万円は固定報酬）。")


if __name__ == "__main__":
    main()
