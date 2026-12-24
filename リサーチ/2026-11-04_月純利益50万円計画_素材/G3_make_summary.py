#!/usr/bin/env python3
# G3_result.json から G3_概要.md を作る（数字の転記ミスを防ぐため。外部通信なし）
import json, os
HERE = os.path.dirname(os.path.abspath(__file__))
r = json.load(open(os.path.join(HERE, "G3_result.json"), encoding="utf-8"))
LV = ["悲観", "基本", "楽観"]
y = lambda v: "届かない" if v is None else v
man = lambda v: f"{v/10000:+.1f}万"
out = []
w = out.append
w("# G3 第2版モデルの概要（自動生成・2026-11-04）")
w("")
w("税別・税引前の営業利益・本人の人件費0円。計画の1か月目=2026-12。需要・時間・解約はすべて実測0件の仮定。詳細は G3_goal_model_v2.py と G3_result.json。")
w("")
w("## 1. 定常で必要な有料社数（AI契約1万円・代替要員1.5万円・解約補充の謝礼込み）")
w("")
w("| 目標 | " + " | ".join(f"{p['price']:,}円" for p in r["reverse"]["黒字"]) + " |")
w("|---|" + "---|" * len(r["reverse"]["黒字"]))
for k, rows in r["reverse"].items():
    w(f"| {k} | " + " | ".join(f"{p['N']}社（今{p['hours_now']}h／改善後{p['hours_after']}h）" for p in rows) + " |")
w("")
w("## 2. 道ごとの結果")
w("")
w("| 道 | 需要 | 最初の有料 | 3か月続く黒字 | 月20万円 | 月50万円 | 12か月平均50万円 | 2028-11(24か月目) 社数/月利益 | 2029-11(36か月目) 社数/月利益 | 2031-11(60か月目) 社数/月利益 | 24か月の最大持ち出し | 最大の本人時間 |")
w("|---|---|---|---|---|---|---|---|---|---|---|---|")
for n, p in r["paths"].items():
    for lv in LV:
        s = p[lv]
        w(f"| {n} | {lv} | {y(s['first_paid'])} | {y(s['breakeven'])} | {y(s['m200'])} | {y(s['m500'])} | {y(s['avg500'])} | {s['m24']['N']:.1f}社/{man(s['m24']['op'])} | {s['m36']['N']:.1f}社/{man(s['m36']['op'])} | {s['m60']['N']:.1f}社/{man(s['m60']['op'])} | {s['max_outlay_24']:,}円 | {s['peak_hours']}h |")
w("")
w("## 3. 基本の需要を何倍にすれば届くか（「届かない」は時間と体制で頭打ち）")
w("")
names = list(next(iter(r["paths"].values()))["demand_mult"].keys())
w("| 道 | " + " | ".join(names) + " |")
w("|---|" + "---|" * len(names))
for n, p in r["paths"].items():
    w(f"| {n} | " + " | ".join(("届かない" if p["demand_mult"][k] is None else f"{p['demand_mult'][k]}倍") for k in names) + " |")
w("")
w("## 4. 道の定義")
w("")
for n, p in r["paths"].items():
    w(f"- **{n}**: {p['desc']}")
w("")
w("## 5. 謝礼の採算")
w("")
w("| 月額 | 1社の月の粗利 | 謝礼1万円の回収 | 年売上に占める割合 |")
w("|---|---|---|---|")
for k, v in r["reward"]["payback"].items():
    w(f"| {int(k):,}円 | {v['margin']:,}円 | {v['payback_months']}か月 | {v['share_of_year']}% |")
w("")
w("| 道・需要 | 謝礼 1年目 | 2年目 | 3年目 | 広告 1年目 | 2年目 | 3年目 |")
w("|---|---|---|---|---|---|---|")
for key in ("K_推奨_毎日|悲観", "K_推奨_毎日|基本", "K_推奨_毎日|楽観", "L_推奨_製品のみ_毎日|基本", "L_推奨_製品のみ_毎日|楽観"):
    v = r["reward"]["by_path"][key]
    w(f"| {key} | {v['y1']:,}円 | {v['y2']:,}円 | {v['y3']:,}円 | {v['ad_y1']:,}円 | {v['ad_y2']:,}円 | {v['ad_y3']:,}円 |")
w("")
w("## 6. 月別（K_推奨_毎日）")
w("")
for lab, key in (("基本", "monthly_基本"), ("楽観", "monthly_楽観")):
    w(f"### {lab}")
    w("")
    w("| 月 | 本人の枠(85%) | 有料社数 | 月額売上 | 導入費 | 別売り | 謝礼 | 広告 | 人 | 固定費等 | 一回費 | 月利益 | 累計 | 本人時間 |")
    w("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    for x in r["paths"]["K_推奨_毎日"][key]:
        w(f"| {x['ym']} | {x['usable']} | {x['N']} | {x['rev_m']:,} | {x['rev_setup']:,} | {x['rev_svc']:,} | {x['reward']:,} | {x['ad']:,} | {x['people']:,} | {x['fixed']+x['ai']+x['backup']+x['fee']:,} | {x['one']:,} | {x['op']:,} | {x['cum']:,} | {x['hours']} |")
    w("")
w("## 7. 製品だけの月別（L_推奨_製品のみ_毎日・基本）")
w("")
w("| 月 | 有料社数 | 売上 | 謝礼 | 広告 | 人 | 月利益 | 累計 | 本人時間 |")
w("|---|---|---|---|---|---|---|---|---|")
for x in r["paths"]["L_推奨_製品のみ_毎日"]["monthly_基本"]:
    w(f"| {x['ym']} | {x['N']} | {x['rev']:,} | {x['reward']:,} | {x['ad']:,} | {x['people']:,} | {x['op']:,} | {x['cum']:,} | {x['hours']} |")
open(os.path.join(HERE, "G3_概要.md"), "w", encoding="utf-8").write("\n".join(out) + "\n")
print("written", len(out))
