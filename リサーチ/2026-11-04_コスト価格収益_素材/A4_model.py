#!/usr/bin/env python3
"""A4 市場の需要と供給 -- SAM/SOM・価格の根拠・人間サポート上限の計算（外部通信なし・標準ライブラリのみ）。
作成日 2026-11-04。実行: python3 -I A4_model.py  -> A4_result.json を同じ場所に書く。
【事実】は公的統計・公式ページで確認した値。【仮定】は根拠が弱く、感度分析で幅を見る値。
"""
import json, os

# ---------- 【事実】国土交通省 建設業許可業者数調査（令和8年3月末、2026-05-15公表） ----------
TAM = 483_823                      # 許可業者数
KOJIN = 65_733                     # 個人
CAP = {  # 資本金階層
    "個人": 65_733, "200万未満": 35_389, "200万-500万未満": 109_134, "500万-1000万未満": 97_086,
    "1000万-5000万未満": 158_476, "5000万-1億未満": 12_565, "1億-10億未満": 4_289, "10億以上": 1_151,
}
assert sum(CAP.values()) == TAM
GYOSHU = {"とび・土工": 184_825, "土木": 130_833, "舗装": 99_042, "石": 81_636,
          "タイル・れんが・ブロック": 56_066, "造園": 24_070, "解体": 72_204}
KENSU = {"新規許可": 18_121, "廃業届": 8_273, "更新せず失効": 9_725}
# 中小企業庁 2025年版白書 付属統計 1表（令和3年経済センサス再編）建設業の企業数
FIRMS = {"合計": 425_250, "中小企業": 424_976, "うち小規模企業(従業者20人以下)": 403_449, "大企業": 274}
small_share_firms = FIRMS["うち小規模企業(従業者20人以下)"] / FIRMS["合計"]

# ---------- SAM（前提を明示。3ケース） ----------
# 各段の率は【仮定】。ただし「3業種のいずれか」の下限は事実から出る: とび・土工単独で38.2%
LOW_ANY3 = GYOSHU["とび・土工"] / TAM
cases = {
    #                  法人=1-個人  いずれかの3業種  5〜30人規模  未導入・導入余地
    "低": dict(any3=0.40, size=0.30, room=0.80),
    "中": dict(any3=0.55, size=0.45, room=0.90),
    "高": dict(any3=0.70, size=0.60, room=0.95),
}
sam = {}
for k, v in cases.items():
    step1 = TAM - KOJIN                      # 個人を除く（事実）
    step2 = step1 * v["any3"]
    step3 = step2 * v["size"]
    step4 = step3 * v["room"]
    sam[k] = dict(step1_法人=round(step1), step2_業種=round(step2), step3_規模=round(step3), SAM=round(step4), **v)

# ---------- 金額換算（年間・全社が入ったと仮定した上限。市場規模ではなく天井） ----------
arpu_month = [3_980, 4_980, 7_800, 9_800]
sam_yen = {k: {str(p): round(sam[k]["SAM"] * p * 12) for p in arpu_month} for k in sam}

# ---------- 経営者が得と思う価格の根拠: 削減時間×時給 ----------
# 【仮定】10名規模・現場代理人2〜3名・事務1名（社長兼務含む）の月間削減時間
wage = {"事務員(賃金構造基本統計 小企業305,600円×1.15÷160h)": round(305_600 * 1.15 / 160),
        "労務単価ベース(25,834円÷8h)": round(25_834 / 8),
        "現場代理人・社長の機会費用【仮定】": 4_500}
hours = {  # 月あたりの削減時間
    "保守的": dict(日報二重入力=4, 予定調整の電話LINE=2, 出来高_請求元データ=2),
    "基本":   dict(日報二重入力=8, 予定調整の電話LINE=4, 出来高_請求元データ=6),
    "楽観":   dict(日報二重入力=12, 予定調整の電話LINE=6, 出来高_請求元データ=12),
}
value = {}
for hk, hv in hours.items():
    h = sum(hv.values())
    value[hk] = {"月間削減時間": h, **{wk: h * w for wk, w in wage.items()}}
# 「得」の基準: 価格が便益の何分の1か（経営者が即決しやすい目安は 1/5〜1/10 と【仮定】）
ratio_rule = {"即決しやすい(便益の1/10以下)": 0.10, "納得(1/5以下)": 0.20, "迷う(1/3以下)": 0.33}
price_ceiling = {}
base_wage = wage["労務単価ベース(25,834円÷8h)"]
for hk in hours:
    b = value[hk]["月間削減時間"] * base_wage
    price_ceiling[hk] = {rk: round(b * r) for rk, r in ratio_rule.items()}

# ---------- 競合の価格帯（公式で確認できたもの、税別、2026-11-03/04） ----------
comp_month_10staff = {
    "サクミル(20acc込)": 9_800, "コンクルーAI(1名〜、人数で変動)": 9_900,
    "蔵衛門 プレミアム 10ID(年額一括)": 12_000, "kintone スタンダード 10user": 18_000,
    "Google Workspace Starter 10user(参考:汎用)": 8_000, "freee会計 スターター(参考:会計)": 5_480,
}

# ---------- 人間サポート上限（1日2時間） ----------
def capacity(h_total, fixed_h, per_firm_h):
    return max(0, int((h_total - fixed_h) / per_firm_h))
cap = {}
for label, hours_month in [("平日のみ(22日×2h)", 44), ("毎日(30日×2h)", 60)]:
    for fixed in (8, 15):
        for pf in (0.10, 0.25, 0.50, 1.00):
            cap[f"{label}/固定{fixed}h/1社{pf}h"] = capacity(hours_month, fixed, pf)

# ---------- SOM（36か月、漏斗）。入口は広告費ゼロ〜小の経営者個人の営業力を前提とした【仮定】 ----------
som_scn = {
    "悲観": dict(trial_per_month=3, paid_rate=0.10, annual_churn=0.25),
    "基本": dict(trial_per_month=8, paid_rate=0.20, annual_churn=0.12),
    "楽観": dict(trial_per_month=20, paid_rate=0.30, annual_churn=0.06),
}
som = {}
for k, p in som_scn.items():
    paying = 0.0
    series = []
    mchurn = 1 - (1 - p["annual_churn"]) ** (1 / 12)
    for m in range(1, 37):
        # 試用開始の3か月後に有料化（無料期間2か月+立ち上げ）
        start = p["trial_per_month"] * (0.5 if m <= 6 else 1.0)   # 最初の半年は立ち上げで半分
        new_paid = (start * p["paid_rate"]) if m >= 3 else 0
        paying = paying * (1 - mchurn) + new_paid
        series.append(paying)
    som[k] = dict(m12=round(series[11], 1), m24=round(series[23], 1), m36=round(series[35], 1), **p)

# 市場浸透の外部比較（事実）
penetration = {"サクミル契約社数4,000(2026-09自己申告)÷許可業者": 4_000 / TAM,
               "コンクルーAI累計5,000(自己申告)÷許可業者": 5_000 / TAM}
som_share = {k: v["m36"] / TAM for k, v in som.items()}

out = dict(TAM=TAM, 資本金階層=CAP, 業種別=GYOSHU, 許可の増減=KENSU,
           企業数_経済センサス再編=FIRMS, 小規模企業比=round(small_share_firms, 4),
           とび土工単独の最低比=round(LOW_ANY3, 4), SAM=sam, SAM_年間金額上限=sam_yen,
           時給=wage, 削減時間と価値=value, 価格上限の目安=price_ceiling, 競合月額_10名=comp_month_10staff,
           人間サポート上限社数=cap, SOM_36か月=som, SOM_許可業者比=som_share, 外部の浸透率=penetration)
here = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(here, "A4_result.json"), "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=1)
print(json.dumps(dict(SAM=sam, SOM=som, 価格上限=price_ceiling, 価値=value, 上限社数=cap, 浸透=penetration), ensure_ascii=False, indent=1))
