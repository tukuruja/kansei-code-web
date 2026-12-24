#!/usr/bin/env python3
"""X2 数字照合 r1（2026-12-06）: 3 社宛の資料の数字を V1 r4 と突き合わせ、相手に見せない語・古い表記が無いかを確かめる。
実行: python3 X2_数字照合.py   （build/*_提案資料.html を全部見る。TEST は除く）
"""
import importlib.util, pathlib, sys, math, re

D = pathlib.Path(__file__).parent
OLD = D.parent / "2026-12-06_大手協業と取り分_プレゼン_素材"
spec = importlib.util.spec_from_file_location("v1", OLD / "V1_取り分と価値の計算.py")
v1 = importlib.util.module_from_spec(spec); spec.loader.exec_module(v1)
C = v1.MODELS[2]
m = v1.m

ok = ng = 0
def check(label, cond, msg=""):
    global ok, ng
    if cond:
        ok += 1
    else:
        ng += 1; print(f"NG  {label} {msg}")

files = [f for f in sorted((D / "build").glob("*_提案資料.html")) if not f.name.startswith("TEST")]
check("資料の数", len(files) == 3, f"{len(files)} 本")
for f in files:
    A = f.read_text(encoding="utf-8")
    k = f.stem
    text = re.sub(r"<[^>]+>", "", A)
    # 1) 採算の表
    for price in (4980, 6980, 9800):
        d = v1.fullcost_breakeven(price, False); r = v1.fullcost_breakeven(price, True)
        for lab, val in (("直販 貢献", f"<td>{d[0]:,.0f} 円</td>"), ("直販 分岐", f"<td>{d[2]:,} 社</td>"),
                         ("販売店 貢献", f"<td>{r[0]:,.0f} 円</td>"), ("販売店 分岐", f"<td>{r[2]:,} 社</td>")):
            check(f"{k} 採算 {price} {lab}", val in A, f"「{val}」が無い")
    s05 = v1.fullcost_breakeven(4980, True, 0.5)[2]; s05b = v1.fullcost_breakeven(9800, True, 0.5)[2]
    check(f"{k} 窓口 0.5h", f"{s05:,} 社、9,800 円なら {s05b:,} 社" in A)
    for n, word in ((100, "22.5"), (300, "47.5")):
        check(f"{k} 当社への支払い {n}社", m(v1.author(C, n)[1]) == word and f"{word} 万円" in A)
    # 2) 割合
    for price, pct in ((4980, "25%"), (6980, "18%"), (9800, "13%")):
        check(f"{k} 割合 {price}", f"<td>約 {pct}</td>" in A and f"{round(v1.P['per_co_fee'] / price * 100)}%" == pct)
    # 3) 条件の一貫性
    for needle in ("月 1,250 円", "月 10 万円", "15 時間", "非独占", "当社が保有", "90 日", "第三者診断", "700 円", "2,500 円", "100 万円", "年 120 万円", "4 倍", "180 日前"):
        check(f"{k} 条件「{needle}」", needle in text)
    # 4) 市場の数字
    for needle in ("48.4", "98.9%", "94.9", "40.3 万", "68%", "113 件", "n=426"):
        check(f"{k} 市場「{needle}」", needle in text)
    # 5) 相手に見せない語・古い表記
    for bad in ("撤退", "手取り", "合意の幅", "これ以下", "値切", "50〜100 万円", "60〜120 万円", "作者", "TODO", "仮データ", "テスト用", "全費用込み", "約 477", "1,000 円未満"):
        check(f"{k} 社内向け・古い語「{bad}」が無い", bad not in text)
    # 6) 宛名の一貫性（表紙の会社名がタイトルにもある）
    title = re.search(r"<title>(.*?) 御中", A)
    check(f"{k} タイトルの宛名", bool(title) and title.group(1) in text.split("御中")[0])
    # 7) ページ数
    check(f"{k} ページ数 16", A.count('<section class="slide') == 16, str(A.count('<section class="slide')))
    # 8) 他社名の混入（ほかの宛先・次点の会社名が本文に出ない）
    OTHERS = {"FBJ": ["大塚", "ルクレ", "蔵衛門", "リコー", "RICOH", "キヤノン"],
              "OTSUKA": ["富士フイルム", "FUJIFILM", "ルクレ", "蔵衛門", "リコー", "RICOH", "キヤノン"],
              "LUCRE": ["富士フイルム", "FUJIFILM", "大塚", "リコー", "RICOH", "キヤノン"]}
    key = k.split("_")[0]
    for bad in OTHERS.get(key, []):
        check(f"{k} ほかの宛先「{bad}」が無い", bad not in text)
    check(f"{k} 宛先の一覧に登録", key in OTHERS)
print(f"OK {ok} / NG {ng}")
sys.exit(1 if ng else 0)
