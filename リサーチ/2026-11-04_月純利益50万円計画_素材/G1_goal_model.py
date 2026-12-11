#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
G1_goal_model.py  月純利益50万円 目標の成立条件モデル（2026-11-04）
再現: python3 -I G1_goal_model.py   標準ライブラリのみ・乱数なし・外部通信なし
入力: ../2026-11-04_コスト価格収益_素材/B1_コストモデル.py（原価 monthly）, B3_result.json（人間時間）
出力: 同じフォルダの G1_result.json と標準出力

目標（依頼者）: 月純利益 平均50万円 / 3か月で単月黒字 / 6か月で月20万円の黒字 / 以降右肩上がり。
          紹介謝礼 1万円相当を予算に組み込む。本人の時間は1日2時間程度。

「純利益」の扱い:
  op  = 税引前の営業利益（本人の人件費 0 円）。前回 D1 と同じ定義。
  net = op から法人税等を概算控除した値（既定 実効 30%【仮定】。黒字月のみ）。
税別。消費税は計算に入れない。全ての置きは PARAM と SCENARIOS に明示。区分: 【公式】【推計】【仮定】。
"""
import copy
import importlib.util
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PRIOR = os.path.join(os.path.dirname(HERE), "2026-11-04_コスト価格収益_素材")


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


b1 = _load("b1", os.path.join(PRIOR, "B1_コストモデル.py"))
b3 = json.load(open(os.path.join(PRIOR, "B3_result.json"), encoding="utf-8"))
LV = ["悲観", "基本", "楽観"]
HORIZON = 36
TAX = 0.30          # 実効税率【仮定】。同一法人内なら本業の利益と合算で 21〜33% 程度の幅（前回 D1）
TARGETS = dict(m3=0, m6=200_000, goal=500_000)

# ---------------------------------------------------------------- 人間時間（B3 の基本値を起点）
PARAM = dict(
    # 固定業務（請求・経理・更新・審査・不具合修正・営業）h/月。B3 基本 25.25h（悲観 37.88 / 楽観 15.15）【仮定】
    fixed_h=(37.88, 25.25, 15.15),
    pre_h=(12.0, 8.0, 5.0),          # 公開前の固定保守 h/月（D1）【仮定】
    ramp_n=5.0,                      # 固定業務が満額になる会社数（D1）【仮定】
    dev_h=10.0,                      # 新機能の指示・検収 h/月（B3）【仮定】。段階で変える
    b_h=(0.33, 0.22, 0.132),         # 社数比例の固定業務 h/社/月（B3）
    support_h=(1.286, 0.326, 0.076), # AI込みのサポート h/社/月（6ユーザー換算。B3）
    # 1社獲得に要する本人の時間（失敗した試用分を含む）【仮定】
    new_h=dict(seed=6.5, referral=5.0, ads=3.5),
    # 自社の整備時間（本人拘束）。D1 の H1=90h / H2=74h を段階に分けて R3 で見直す【仮定】
    churn_m=(0.03, 0.02, 0.01),      # 月次解約率。前回 D1 は基本 1.06%/月。実績 0 の小規模向けとして基本 2%/月に悪化【仮定】
    ai_contract=10_000,              # 開発・運用AI契約料の按分 月額【仮定。実額は本人回答待ち】
    reward=10_000,                   # 紹介謝礼 1件【依頼者指定】
    reward_lag=3,                    # 紹介先が有料3か月続いたら支払う【設計案】
    reward_tax_rate=0.0,             # 消費税・源泉の扱いは R2 参照。ここでは額面のみ
    onetime_legal=129_200,           # 法務10万+商標29,200（B1）
    onetime_ref_legal=30_000,        # 紹介制度の税理士・弁護士確認【仮定】
    fee_rate=0.035,                  # 決済手数料（カード+請求書の混合）【仮定。C1 の 2.5〜4.7% の間】
    annual_discount=0.05,            # 年払い30%×2か月引き=実質 -5%（C1）
    contractor_yen_h=2_000,          # 外注サポート時給【仮定。R4 の相場で確認】
    delegable=0.6,                   # 超過時間のうち外注に出せる割合【仮定】
)

# 紹介: 既存の有料1社が「1か月あたりに連れてくる有料社数」【仮定。実測 0】
REF_K = (0.005, 0.02, 0.04)
# 知り合いの直接紹介で有料になる社数/月（知人・協力業者から。最初の12か月）【仮定。実測 0】
SEED = (0.5, 1.5, 3.0)
# 上の社数は価格 4,980 円を基準とした値。価格を上げると減る【仮定。実測 0】
PRICE_DEMAND = [(4_980, 1.00), (7_980, 0.75), (9_800, 0.60), (14_800, 0.40), (19_800, 0.28)]
# 広告の 1社獲得単価（有料化まで。価格 4,980 円基準）。R1 で確認【仮定】
CAC_ADS = (120_000, 60_000, 30_000)


def price_factor(p):
    """価格と需要の関係を区分線形で。4,980 円未満は 1.0 で頭打ち"""
    pts = PRICE_DEMAND
    if p <= pts[0][0]:
        return pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if p <= x1:
            return y0 + (y1 - y0) * (p - x0) / (x1 - x0)
    return pts[-1][1]


def ad_schedule(k_since, stages):
    """stages=[(開始月(公開からの経過), 月額)]。k_since は 1 始まり"""
    v = 0
    for s, y in stages:
        if k_since >= s:
            v = y
    return v


# ---------------------------------------------------------------- シナリオ
# tiers: (名称, 通常価格, 先行価格, 構成比, ユーザー数)。先行枠は最初の slots 社
SCENARIOS = {
    "A_現行案": dict(
        desc="標準 4,980 円中心。人は本人のみ。広告は控えめ",
        tiers=[("スタート", 3_480, 2_980, 0.4, 4), ("標準", 6_980, 4_980, 0.6, 9)],
        slots=10, setup_fee=0, setup_share=0.0, support_mult=1.0, fixed_mult=1.0, new_mult=1.0, dev_h=10.0,
        contractor=False, ads=[(7, 30_000)], launch_setup_h=164.0),
    "B_値上げ少数": dict(
        desc="標準 9,800 円・上位 19,800 円・導入費 29,800 円。少数に手厚く。人は本人のみ",
        tiers=[("ライト", 4_980, 4_980, 0.2, 4), ("標準", 9_800, 7_800, 0.6, 9), ("上位", 19_800, 14_800, 0.2, 15)],
        slots=10, setup_fee=29_800, setup_share=0.7, support_mult=1.2, fixed_mult=1.0, new_mult=1.2, dev_h=10.0,
        contractor=False, ads=[(7, 30_000), (13, 60_000)], launch_setup_h=164.0),
    "C_薄利多売": dict(
        desc="全社 4,980 円のセルフ登録中心。サポートをAIで極限まで減らす。広告を厚く",
        tiers=[("標準", 4_980, 4_980, 1.0, 9)],
        slots=0, setup_fee=0, setup_share=0.0, support_mult=0.5, fixed_mult=0.8, new_mult=0.6, dev_h=10.0,
        contractor=False, ads=[(4, 50_000), (7, 150_000), (13, 300_000)], launch_setup_h=220.0),
    "D_値上げ外注": dict(
        desc="B と同じ価格。超過した対応を外注サポートへ。広告を増やす",
        tiers=[("ライト", 4_980, 4_980, 0.2, 4), ("標準", 9_800, 7_800, 0.6, 9), ("上位", 19_800, 14_800, 0.2, 15)],
        slots=10, setup_fee=29_800, setup_share=0.7, support_mult=1.0, fixed_mult=0.85, new_mult=1.0, dev_h=8.0,
        contractor=True, ads=[(4, 30_000), (7, 100_000), (13, 200_000), (19, 300_000)], launch_setup_h=200.0),
    "E_推奨案": dict(
        desc="標準 9,800 円の一本足＋導入費。最初の10社は紹介のみ。サポート半減の整備後に外注と広告を足す",
        tiers=[("標準", 9_800, 7_800, 0.8, 9), ("上位", 19_800, 14_800, 0.2, 15)],
        slots=10, setup_fee=29_800, setup_share=0.7, support_mult=0.8, fixed_mult=0.9, new_mult=1.0, dev_h=8.0,
        contractor=True, ads=[(7, 30_000), (10, 80_000), (13, 150_000), (19, 250_000)], launch_setup_h=180.0),
}


def tier_stats(sc, launch=False):
    z = sum(t[3] for t in sc["tiers"]) or 1.0
    idx = 2 if launch else 1
    arpu = sum(t[idx] * t[3] for t in sc["tiers"]) / z
    users = sum(t[4] * t[3] for t in sc["tiers"]) / z
    return arpu, users


def scn_for_cost(level, searches=100.0):
    s = copy.deepcopy(b1.SCEN[LV[level]])
    s["searches_per_co"] = min(s["searches_per_co"], searches)
    s["daily_cap_per_co"] = 1000
    return s


def simulate(name, level, cap, start_m=1, **over):
    """cap: 本人の h/月。start_m: 計画の 1 か月目を何月とみなすか（記録用）。
    m は計画起点（2026-12 を 1）からの月。整備が終わると公開（launch）し、以後は k_since を数える。"""
    P = dict(PARAM)
    sc = dict(SCENARIOS[name])
    sc.update(over)
    seed_lv = sc.get("seed", SEED[level])
    k_lv = sc.get("ref_k", REF_K[level])
    cac_lv = sc.get("cac", CAC_ADS[level])
    churn = sc.get("churn", P["churn_m"][level])
    ai_contract = sc.get("ai_contract", P["ai_contract"])
    arpu_r, users = tier_stats(sc)
    arpu_l, _ = tier_stats(sc, launch=True)
    pf = price_factor(arpu_r) if not sc.get("no_price_demand") else 1.0
    seed = seed_lv * pf
    k = k_lv * pf
    cac = cac_lv / pf
    fixed_full = P["fixed_h"][level] * sc["fixed_mult"]
    pre = P["pre_h"][level]
    run_h = (P["support_h"][level] * sc["support_mult"] * users / 6.0) + P["b_h"][level]
    rem = sc["launch_setup_h"] * (1.4, 1.0, 0.7)[level]
    s_cost = scn_for_cost(level)
    n_l = n_r = 0.0
    launch_m = None
    rows = []
    ref_due = {}
    cum = 0.0
    n_step = 0
    legal_paid = False
    acq_l = 0.0
    for m in range(1, HORIZON + 1):
        launched = launch_m is not None and m >= launch_m
        n_l *= (1 - churn)
        n_r *= (1 - churn)
        N = n_l + n_r
        h_setup = h_new = h_run = 0.0
        new = new_seed = new_ref = new_ads = 0.0
        over_h = 0.0
        contractor_h = 0.0
        ad = 0.0
        if not launched:
            use = max(0.0, cap - pre)
            d = min(rem, use)
            rem -= d
            h_setup = d
            h_fixed = pre
            if rem <= 1e-9 and launch_m is None:
                launch_m = m + 1
        else:
            k_since = m - launch_m + 1
            ramp = min(1.0, max(0.2, N / P["ramp_n"]))
            h_fixed = pre + (fixed_full - pre) * ramp
            dev = sc["dev_h"]
            h_run = N * run_h
            avail = cap - h_fixed - dev - h_run
            ad = ad_schedule(k_since, sc["ads"])
            # 需要
            d_seed = seed if k_since <= sc.get("seed_months", 12) else seed * 0.3
            d_ref = k * N
            d_ads = ad / cac if cac > 0 else 0.0
            hs = P["new_h"]["seed"] * sc["new_mult"]
            hr = P["new_h"]["referral"] * sc["new_mult"]
            ha = P["new_h"]["ads"] * sc["new_mult"]
            need = d_seed * hs + d_ref * hr + d_ads * ha
            if sc["contractor"]:
                # 既存対応と新規の超過分は delegable の割合まで外注へ。残りは本人が受ける
                total_need = h_fixed + dev + h_run + need
                over_total = max(0.0, total_need - cap)
                contractor_h = over_total * 1.0
                # 外注に出せる範囲の上限（サポート+新規の delegable）
                max_del = (h_run + need) * P["delegable"]
                contractor_h = min(contractor_h, max_del)
                residual_over = over_total - contractor_h
                fac = 1.0
                if residual_over > 1e-9 and need > 0:
                    fac = max(0.0, 1 - residual_over / max(need, 1e-9))
                over_h = max(0.0, residual_over - need * (1 - fac))
            else:
                fac = 1.0 if need <= 1e-12 else max(0.0, min(1.0, max(0.0, avail) / need))
                over_h = max(0.0, -avail)
            new_seed, new_ref, new_ads = d_seed * fac, d_ref * fac, d_ads * fac
            new = new_seed + new_ref + new_ads
            h_new = new_seed * hs + new_ref * hr + new_ads * ha
            # 実際に出した広告費は受け入れられた分だけ（新規停止時は止める）
            ad = ad * fac
            room_l = max(0.0, sc["slots"] - acq_l)
            add_l = min(new, room_l)
            acq_l += add_l
            n_l += add_l
            n_r += new - add_l
            N = n_l + n_r
            if new_ref + new_seed * sc.get("seed_ref_share", 0.7) > 0:
                # 紹介経由（既存客紹介+知り合い紹介の share）。条件達成まで生き残った分だけ支払う
                due = (new_ref + new_seed * sc.get("seed_ref_share", 0.7)) * (1 - churn) ** P["reward_lag"]
                ref_due[m + P["reward_lag"]] = ref_due.get(m + P["reward_lag"], 0.0) + due
        rev_m = (n_l * arpu_l + n_r * arpu_r) * (1 - P["annual_discount"])
        rev_setup = new * sc["setup_share"] * sc["setup_fee"]
        rev = rev_m + rev_setup
        fee = rev * P["fee_rate"]
        # 原価
        if launched:
            Ni = max(1, int(round(N)))
            n_step = max(n_step, Ni)
            c = b1.monthly(Ni, s_cost)
            Ls = b1.monthly(n_step, s_cost)
            infra_other = Ls["fixed"]
            var = c["var"]
        else:
            # 公開前はインフラ+ドメイン等のみ（D1 と同じく公開の前月から有料インフラ）
            base = b1.monthly(1, s_cost)["lines"]
            infra_other = sum(base[k] for k in ["ドメイン(月割)", "Apple Developer(月割)", "Google Play 登録(36か月割)"])
            if launch_m is not None and m == launch_m - 1:
                infra_other += sum(base[k] for k in ["Vercel Pro 基本料(席)", "Supabase Pro 基本料", "Supabase コンピュート差額"])
            var = 0.0
        one = 0.0
        if launch_m is not None and m == launch_m - 1 and not legal_paid:
            one = P["onetime_legal"] + P["onetime_ref_legal"]
            legal_paid = True
        reward = ref_due.pop(m, 0.0) * P["reward"]
        contractor_cost = contractor_h * P["contractor_yen_h"]
        exp = fee + infra_other + var + one + reward + ad + contractor_cost + ai_contract
        op = rev - exp
        net = op * (1 - TAX) if op > 0 else op
        cum += op
        hours = h_fixed + (sc["dev_h"] if launched else 0.0) + h_run + h_new + h_setup - contractor_h
        rows.append(dict(m=m, launched=bool(launched), N=round(N, 2), new=round(new, 2), new_seed=round(new_seed, 2),
                         new_ref=round(new_ref, 2), new_ads=round(new_ads, 2), rev=round(rev), rev_setup=round(rev_setup),
                         ad=round(ad), reward=round(reward), contractor=round(contractor_cost), fixed=round(infra_other + var + ai_contract),
                         one=round(one), fee=round(fee), op=round(op), net=round(net), cum=round(cum), hours=round(hours, 1),
                         over_h=round(over_h, 1), setup_left=round(rem, 1)))
    return dict(rows=rows, launch_m=launch_m, arpu_r=arpu_r, arpu_l=arpu_l, run_h=run_h, price_factor=pf, seed=seed, k=k, cac=cac, churn=churn)


def first_month(rows, pred, launch=None):
    for r in rows:
        if pred(r):
            return r["m"]
    return None


def first_sustained(rows, thr, field="op", span=3):
    """以後 span か月連続で thr を超える最初の月（一時的な導入費の山を除く）"""
    for i in range(len(rows) - span + 1):
        if all(rows[i + j][field] >= thr for j in range(span)):
            return rows[i]["m"]
    return None


def ym(m):
    idx = 11 + m - 1   # m=1 → 2026-12
    y = 2026 + idx // 12
    return f"{y}-{idx % 12 + 1:02d}"


def summary(res):
    rows = res["rows"]
    L = res["launch_m"]
    mins = min(r["cum"] for r in rows)
    pick = lambda m: next((r for r in rows if r["m"] == m), None)
    be = first_sustained(rows, 0)
    m200 = first_sustained(rows, 200_000)
    m500 = first_sustained(rows, 500_000)
    n500 = first_sustained(rows, 500_000, field="net")
    out = dict(launch=ym(L) if L else None, launch_m=L, arpu_regular=round(res["arpu_r"]), arpu_launch=round(res["arpu_l"]),
               run_h=round(res["run_h"], 3), seed=round(res["seed"], 2), k=round(res["k"], 4), cac=round(res["cac"]),
               breakeven=ym(be) if be else None, breakeven_since_launch=(be - L + 1) if be and L else None,
               m200=ym(m200) if m200 else None, m200_since_launch=(m200 - L + 1) if m200 and L else None,
               m500=ym(m500) if m500 else None, m500_since_launch=(m500 - L + 1) if m500 and L else None,
               net500=ym(n500) if n500 else None,
               max_outlay=-mins, cum24=pick(24)["cum"], cum36=pick(36)["cum"],
               over_months=sum(1 for r in rows if r["over_h"] > 0.05))
    for mm in (3, 6, 12, 18, 24, 36):
        r = pick(mm)
        out[f"m{mm}"] = dict(ym=ym(mm), N=r["N"], op=r["op"], hours=r["hours"], ad=r["ad"], reward=r["reward"], contractor=r["contractor"])
    for k_since in (3, 6, 12, 18, 24):
        if L and L + k_since - 1 <= HORIZON:
            r = pick(L + k_since - 1)
            out[f"L{k_since}"] = dict(ym=ym(r["m"]), N=r["N"], op=r["op"], hours=r["hours"], ad=r["ad"], reward=r["reward"], contractor=r["contractor"], new=r["new"])
    return out


# ---------------------------------------------------------------- 逆算: 目標に必要な社数（定常）
def required_companies(target, price, users=9, level=1, ad=0, ai=None, setup_month=0, contractor_rate=0.0, support_mult=1.0, fixed_mult=1.0, dev_h=8.0, churn=None):
    """定常状態で営業利益が target に届く有料社数を探す。"""
    P = PARAM
    ai = P["ai_contract"] if ai is None else ai
    s = scn_for_cost(level)
    churn = P["churn_m"][level] if churn is None else churn
    for N in range(1, 2000):
        c = b1.monthly(N, s)
        rev = N * price * (1 - P["annual_discount"]) + setup_month
        fee = rev * P["fee_rate"]
        # 定常の補充: 解約分の紹介謝礼は別途加算（全量を紹介で埋める前提）
        replace = N * churn
        reward = replace * P["reward"]
        op = rev - fee - c["recurring"] - ai - ad - reward
        if op >= target:
            run_h = P["support_h"][level] * support_mult * users / 6.0 + P["b_h"][level]
            hours = P["fixed_h"][level] * fixed_mult + dev_h + N * run_h + replace * P["new_h"]["referral"]
            return dict(N=N, price=price, rev=round(rev), cost=round(c["recurring"]), hours=round(hours, 1), run_h=round(run_h, 3),
                        replace_per_month=round(replace, 2), reward=round(reward), h_per_co_max40=round((40 - P["fixed_h"][level] * fixed_mult - dev_h - replace * P["new_h"]["referral"]) / N, 3),
                        h_per_co_max60=round((60 - P["fixed_h"][level] * fixed_mult - dev_h - replace * P["new_h"]["referral"]) / N, 3))
    return None


def reverse_table():
    out = {}
    for tgt_name, tgt in (("黒字(0円)", 0), ("月20万円", 200_000), ("月50万円(税引前)", 500_000), ("月50万円(税引後≈71.4万円)", 500_000 / (1 - TAX))):
        rows = []
        for price in (4_980, 6_980, 7_980, 9_800, 14_800, 19_800, 29_800):
            rows.append(required_companies(tgt, price))
        out[tgt_name] = rows
    return out


def ramp_requirement():
    """公開後 k か月で必要な有料社数に届くには、月に何社増やす必要があるか（解約込み）"""
    out = {}
    for price in (4_980, 9_800, 14_800, 19_800):
        for target, kk, label in ((0, 3, "3か月で黒字"), (200_000, 6, "6か月で月20万円"), (500_000, 12, "12か月で月50万円"), (500_000, 24, "24か月で月50万円")):
            N = required_companies(target, price)["N"]
            ch = PARAM["churn_m"][1]
            # n(k)=a*(1-(1-ch)^k)/ch を解く
            a = N * ch / (1 - (1 - ch) ** kk)
            out.setdefault(str(price), {})[label] = dict(N=N, per_month=round(a, 2), hours_only_new=round(a * PARAM["new_h"]["referral"], 1))
    return out


# ---------------------------------------------------------------- 感度（推奨案の基本・60h）
def sens():
    base = ("E_推奨案", 1, 60.0)
    def metric(**over):
        r = simulate(base[0], base[1], base[2], **over)
        s = summary(r)
        rr = {x["m"]: x for x in r["rows"]}
        return dict(N24=rr[24]["N"], op24=rr[24]["op"], cum24=rr[24]["cum"], m200=s["m200"], m500=s["m500"], max_outlay=s["max_outlay"])
    items = {
        "基準": {},
        "紹介 k=0.5%/月 (悲観)": dict(ref_k=0.005),
        "紹介 k=4%/月 (楽観)": dict(ref_k=0.04),
        "知り合い 月0.5社": dict(seed=0.5),
        "知り合い 月3社": dict(seed=3.0),
        "広告CAC 12万円": dict(cac=120_000),
        "広告CAC 3万円": dict(cac=30_000),
        "解約 3%/月": dict(churn=0.03),
        "解約 1%/月": dict(churn=0.01),
        "AI契約 月3万円": dict(ai_contract=30_000),
        "AI契約 0円": dict(ai_contract=0),
        "価格で需要が減らない": dict(no_price_demand=True),
        "サポート 0.5倍": dict(support_mult=0.4),
        "サポート 1.5倍": dict(support_mult=1.2),
        "外注なし": dict(contractor=False),
        "広告なし": dict(ads=[]),
    }
    return {k: metric(**v) for k, v in items.items()}


def reward_economics():
    """紹介謝礼1万円の採算: 1社の粗利回収月数、紹介チャネルのCAC比較"""
    out = {}
    for price in (4_980, 9_800):
        margin = price * (1 - PARAM["annual_discount"]) * (1 - PARAM["fee_rate"]) - 400  # 変動費 約400円/社/月【B1 の 100回距離+AI 分】
        out[str(price)] = dict(margin_per_month=round(margin), payback_months=round(PARAM["reward"] / margin, 1),
                               ltv_12m=round(margin * 12), ltv_24m=round(margin * 24))
    budget = {}
    for name in SCENARIOS:
        for lv in range(3):
            r = simulate(name, lv, 60.0)["rows"]
            budget[f"{name}|{LV[lv]}"] = dict(reward_total_24=sum(x["reward"] for x in r if x["m"] <= 24),
                                              ad_total_24=sum(x["ad"] for x in r if x["m"] <= 24),
                                              contractor_total_24=sum(x["contractor"] for x in r if x["m"] <= 24))
    out["budget"] = budget
    return out


def main():
    res = dict(meta=dict(date="2026-11-04", plan_start="2026-12", tax=TAX, param={k: v for k, v in PARAM.items()},
                         seed=SEED, ref_k=REF_K, cac_ads=CAC_ADS, price_demand=PRICE_DEMAND))
    res["reverse"] = reverse_table()
    res["ramp_requirement"] = ramp_requirement()
    res["scenarios"] = {}
    for name, sc in SCENARIOS.items():
        res["scenarios"][name] = dict(desc=sc["desc"])
        for cap in (40.0, 60.0):
            for lv in range(3):
                r = simulate(name, lv, cap)
                res["scenarios"][name][f"{int(cap)}h|{LV[lv]}"] = dict(summary=summary(r))
    # 月別表（推奨案）
    for name in SCENARIOS:
        for cap in (40.0, 60.0):
            r = simulate(name, 1, cap)
            res["scenarios"][name][f"{int(cap)}h|基本"]["monthly"] = r["rows"][:36]
    res["sens"] = sens()
    res["reward"] = reward_economics()
    json.dump(res, open(os.path.join(HERE, "G1_result.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    # 標準出力
    print("== 逆算: 定常で必要な有料社数 ==")
    for k, rows in res["reverse"].items():
        print(k, [(r["price"], r["N"], r["hours"]) for r in rows])
    print("== 立ち上げの必要速度 ==")
    print(json.dumps(res["ramp_requirement"], ensure_ascii=False))
    print("== シナリオ（公開からの月数で表示）==")
    for name in SCENARIOS:
        for cap in ("40h", "60h"):
            for lv in LV:
                s = res["scenarios"][name][f"{cap}|{lv}"]["summary"]
                print(name, cap, lv, "公開", s["launch"], "黒字", s["breakeven"], s["breakeven_since_launch"], "20万", s["m200"], s["m200_since_launch"], "50万", s["m500"], s["m500_since_launch"],
                      "24か月目N", s["m24"]["N"], "op", s["m24"]["op"], "累計24", s["cum24"], "最大持出", s["max_outlay"], "超過月", s["over_months"])
    print("== 感度 ==")
    for k, v in res["sens"].items():
        print(k, v)
    print("== 謝礼 ==")
    print({k: v for k, v in res["reward"].items() if k != "budget"})


if __name__ == "__main__":
    main()
