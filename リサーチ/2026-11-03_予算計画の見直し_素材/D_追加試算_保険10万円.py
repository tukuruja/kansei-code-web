"""
D_追加試算_保険10万円.py  (2026-11-03)
最終計画（2026-11-03_予算計画の見直し_黒字化と売りの設計.md）が使う追加試算。
C_model.py を読み込み、基本シナリオの保険を 26,120円 -> 100,000円（検証者の指摘: 建設会社名義では26,120円のプランに入れない見込み）
に置き直して、次を出す。標準ライブラリのみ・乱数なし。
  python3 D_追加試算_保険10万円.py
出力: 24か月/12か月の累計現金・総支出・有料社数、判定月ごとの必要社数、停止ルール時の総支出。
全て【推計】。入力（転換率・供給・時間）は C_model.py の【仮定(根拠なし)】を含む。
"""
import os
import importlib.util

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("cm", os.path.join(HERE, "C_model.py"))
cm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cm)

ROUTE_FULL = dict(onb=1.5, sup=0.5, sup_trial=0.5, m_ops=9, org_rate=1.5, conv_gen=0.20)    # ルート: 全部効く
ROUTE_HALF = dict(onb=2.25, sup=0.75, sup_trial=0.75, m_ops=10.5, org_rate=1.0, conv_gen=0.15)  # ルート: 効果が半分
INS = 100_000
cm.SCEN["基本"]["ins"] = INS


def line(label, scn, case, ov=None):
    res = cm.run(scn, "定額", case, ov=ov)
    s = cm.summarize(res)
    R = res["rows"]
    bd = cm.SCEN[scn]["baddebt"]
    print(f"{label}|{case}|試用開始{s['launch_ym']}|有料 12m={R[11]['P']:.1f} 24m={R[23]['P']:.1f} 36m={R[35]['P']:.1f}"
          f"|累計現金 12m={R[11]['cum_cash']:,.0f} 24m={R[23]['cum_cash']:,.0f} 36m={R[35]['cum_cash']:,.0f}"
          f"|総支出 12m={R[11]['cum_gross']:,.0f} 24m={R[23]['cum_gross']:,.0f}"
          f"|入金差引の最大持ち出し24m={s['peak_net_out_24']:,.0f}"
          f"|月次黒字={s['monthly_be']}|累計黒字={s['cum_be_cash']}|総支出が30万円を超える月={s['over300_gross_month']}")


print("# 1. シナリオ別（保険=%s円/年）" % f"{INS:,}")
for case in "YX":
    line("悲観", "悲観", case)
    line("基本", "基本", case)
    line("楽観", "楽観", case)
    line("ルート全部効く", "基本", case, ROUTE_FULL)
    line("ルート効果半分", "基本", case, ROUTE_HALF)

print("\n# 2. 判定月ごとの必要社数（月次黒字 n_month / 36か月内に累計回収 n_cum36 / 48か月 n_cum48）")
for case in "YX":
    for r in cm.gate_thresholds("基本", "定額", case, [7, 12, 13, 19, 25]):
        print(case, r)

print("\n# 3. 停止ルール（有料0社なら2027-05=t7に止める）の総支出")
for case in "YX":
    res = cm.run("基本", "定額", case, forced_P={"default": 0.0}, stop=[(7, 1)])
    t = res["stopped"]
    print(case, "停止月", cm.ym(t), "総支出", f"{res['rows'][t - 1]['cum_gross']:,.0f}")
for case in "YX":
    res = cm.run("悲観", "定額", case, forced_P={"default": 0.0}, stop=[(9, 1)])
    t = res["stopped"]
    print("悲観", case, "停止月", cm.ym(t), "総支出", f"{res['rows'][t - 1]['cum_gross']:,.0f}")

print("\n# 4. 月次黒字に要る社数（式: 追加の毎月の費用 / 1社の限界利益）")
for price in (3980, 4980, 5980, 6980):
    m = price * 0.99 - 0.5 * cm.FX
    fy = cm.INFRA_PRO_JPY + INS / 12
    fx = INS / 12
    print(f"価格{price}円 限界利益{m:,.0f}円 Y={fy / m:.2f}社 X={fx / m:.2f}社 事業全体(Apple・ドメイン等を含む)={(fx + cm.EXISTING_ALL_JPY) / m:.2f}社")

print("\n# 5. 有料n社のときの月の損益（追加分のみ。保険の月割を含む）")
m = 4980 * 0.99 - 0.5 * cm.FX
for n in (2, 3, 4, 6, 8):
    print(f"{n}社 Y={n * m - (cm.INFRA_PRO_JPY + INS / 12):,.0f}円 X={n * m - INS / 12:,.0f}円")

print("\n# 6. 費目別の累計総支出（基本、停止しない場合）")
for case in "YX":
    R = cm.run("基本", "定額", case)["rows"]
    for t, label in ((4, "2027-02"), (6, "2027-04"), (7, "2027-05"), (10, "2027-08"), (12, "2027-10"), (13, "2027-11"), (14, "2027-12")):
        sub = R[:t]
        print(case, label,
              f"インフラ={sum(r['infra'] for r in sub):,.0f} 従量・地図={sum(r['var'] + r['maps'] + r['resend'] for r in sub):,.0f} "
              f"一回費={sum(r['one'] for r in sub):,.0f} 保険={sum(r['ins_cash'] for r in sub):,.0f} 総支出={R[t - 1]['cum_gross']:,.0f}")
