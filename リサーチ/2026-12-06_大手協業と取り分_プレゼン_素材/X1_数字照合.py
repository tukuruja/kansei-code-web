#!/usr/bin/env python3
"""X1 数字照合 r2（2026-12-06）
V1 r3 の計算を読み込み直して、提案資料 A・社内資料 B・最終報告に書いた数字が計算と一致するかを確かめる。
V1 の main() は呼ばない（importlib で関数だけ使う）。
実行: python3 X1_数字照合.py
"""
import importlib.util, pathlib, sys

D = pathlib.Path(__file__).parent
spec = importlib.util.spec_from_file_location("v1", D / "V1_取り分と価値の計算.py")
v1 = importlib.util.module_from_spec(spec); spec.loader.exec_module(v1)

A = (D / "build" / "A_提案資料.html").read_text(encoding="utf-8")
B = (D / "build" / "B_社内判断資料.html").read_text(encoding="utf-8")
RP = D.parent / "2026-12-06_大手協業と取り分_最終報告.md"
R = RP.read_text(encoding="utf-8") if RP.exists() else ""

ok = ng = 0
def check(label, text, needle):
    global ok, ng
    if needle in text:
        ok += 1
    else:
        ng += 1; print(f"NG  {label}: 「{needle}」が見つからない")

m = v1.m
C, Cp, Bm, Dm = v1.MODELS[2], v1.MODELS[3], v1.MODELS[1], v1.MODELS[4]

# 1) B6 の表（作者の手取り）
for md, lab in ((C, "C"), (Cp, "C'"), (Bm, "B 再販"), (Dm, "D")):
    for n in v1.SCALES:
        check(f"B6 {lab} {n}社", B, f"<td>{m(v1.author(md, n)[2])}</td>")

# 2) 全費用込みの損益分岐（A10 の表・B6 の本文）
for price in (4980, 6980, 9800):
    d = v1.fullcost_breakeven(price, False); r = v1.fullcost_breakeven(price, True)
    for lab, val in (("直販 貢献", f"<td>{d[0]:,.0f} 円</td>"), ("直販 分岐", f"<td>{d[2]:,} 社</td>"),
                     ("販売店 貢献", f"<td>{r[0]:,.0f} 円</td>"), ("販売店 分岐", f"<td>{r[2]:,} 社</td>")):
        check(f"A10 {price} {lab}", A, val)
    check(f"B6 {price} 分岐", B, f"{r[2]:,} 社")
    check(f"報告 {price} 分岐", R, f"| {d[2]:,} 社 | {r[2]:,} 社 |") if R else None
half = 4980 * (1 - v1.FC["dealer"]) - v1.P["per_co_fee"] / 2 - v1.P["infra_per_co"] - v1.FC["support_h"] * v1.FC["support_rate"]
fixed = 100000 + v1.FC["engineers"] + v1.P["infra_fixed"]
import math
check("B6 半額でも", B, f"{math.ceil(fixed/half):,} 社まで")
s05 = v1.fullcost_breakeven(4980, True, 0.5)[2]; s05b = v1.fullcost_breakeven(9800, True, 0.5)[2]
check("A10 窓口 0.5h", A, f"{s05:,} 社、9,800 円なら {s05b:,} 社")
check("B6 窓口 0.5h", B, f"{s05:,} 社")

# 3) A10 の作者への支払い（ライセンス料＋報酬）
for n, word in ((100, "22.5"), (300, "47.5")):
    recv = v1.author(C, n)[1]
    assert m(recv) == word, (n, m(recv)); check(f"A10 作者へ {n}社", A, f"{word} 万円")

# 4) 1,250 円の割合
for price, pct in ((4980, "25%"), (6980, "18%"), (9800, "13%")):
    assert f"{round(v1.P['per_co_fee'] / price * 100)}%" == pct, price
    check(f"A9 割合 {price}", A, f"<td>約 {pct}</td>")

# 5) B2 結論の手取り
for n, word in ((100, "21.5"), (300, "46.5"), (1000, "134")):
    net = v1.author(C, n)[2] / 10000
    assert abs(net - float(word)) < 0.06, (n, net, word)
    check(f"B2 手取り {n}社", B, f"約 {word} 万円")

# 6) 価値（B4・B2）
for needle in ("暫定 0〜300", "230〜260", "320〜1,200", "141〜222", "176〜278", "約 51", "16〜209", "1,100", "8.6%", "600〜1,800", "年 150 万円", "600 万円"):
    check(f"B4 価値 {needle}", B, needle)
# 残り工数の換算 176〜278h × 8,000 円
assert round(176 * 8000 / 10000) == 141 and round(278 * 8000 / 10000) == 222
# 100 社の年売上 × 1〜3 倍
arr = v1.P["price"] * 100 * 12
assert round(arr / 10000) == 598

# 7) 一般的な比率（B3）と市場（A2）
for needle in ("4.8%", "7.5%", "10%", "17%", "7.46%", "8.7%", "31%"):
    check(f"B3 比率 {needle}", B, needle)
for needle in ("48.4", "98.9%", "94.9", "40.3 万", "68%", "113 件"):
    check(f"A2 市場 {needle}", A, needle)

# 8) A に社内向けの語が無いこと
for bad in ("撤退", "手取り", "合意の幅", "これ以下", "値切", "50〜100 万円", "60〜120 万円"):
    if bad in A:
        ng += 1; print(f"NG  A に社内向けの語「{bad}」がある")
    else:
        ok += 1

# 9) 報告書（あれば）
if R:
    for needle in ("1,250 円", "月 10 万円", "暫定 0〜300 万円", "21.5", "46.5", "134", "約 478 社", "約 109 社", "1,919 社", "1,560 万円", "16〜209"):
        check(f"報告書 {needle}", R, needle)
for name, text in (("A", A), ("B", B), ("報告", R)):
    for old in ("約 477", "約 198 社", "約 71 社", "約 220 社", "16〜208", "全費用込みの"):
        if old in text:
            ng += 1; print(f"NG  {name} に古い値「{old}」が残っている")
        else:
            ok += 1
print(f"OK {ok} / NG {ng}")
sys.exit(1 if ng else 0)
