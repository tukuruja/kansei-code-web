#!/usr/bin/env python3
"""C1 段階プランと価格帯 -- 計算モデル（外部通信なし・標準ライブラリのみ・乱数なし）。
実行: python3 C1_plan_model.py   -> C1_result.json を同じフォルダに書く。
入力は同フォルダの B1_コストモデル.py（原価関数 monthly）、B3_result.json（人間時間）、A4 の漏斗、
A3 の競合価格（円・税別）。置いた値は全て【仮定】で、本文の表に出所区分を付ける。
"""
import importlib.util, json, math, os

HERE = os.path.dirname(os.path.abspath(__file__))
FX = 157.80  # 円/ドル（A2 §0。11-02 公示値。当日値は取得できず）

# ---------- B1 の原価関数を読み込む（自前のファイル。main は実行しない） ----------
_spec = importlib.util.spec_from_file_location("b1", os.path.join(HERE, "B1_コストモデル.py"))
b1 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(b1)
B1S = b1.SCEN["基本"]
b3 = json.load(open(os.path.join(HERE, "B3_result.json"), encoding="utf-8"))
SC = ["悲観", "基本", "楽観"]

WAGE = {"事務員": 2196, "労務単価": 3229, "機会費用": 4500}  # A4 §4-2
MAPS_JPY = 3.945   # 1調べ物（Geocoding2＋Routes1, Enterprise）の円/回。B1 maps_unit
ONE_TIME = 129_200  # B1 基本の一回費（法務10万＋商標29,200）

# ============================================================ 1. 規模別の削減時間（月）
# 規模: S=〜5人(1.5班) M=6〜15人(3班) L=16〜30人(6班)。分/枚・分/日の「いま→アプリ後」は全て【仮定】
SCALES = {
    "S": dict(label="〜5人", teams=1.5, A_before=10, A_after=4, B_before=5, B_after=2, C_before=10, C_after=5, D_sites=3),
    "M": dict(label="6〜15人", teams=3, A_before=10, A_after=4, B_before=15, B_after=7, C_before=20, C_after=10, D_sites=8),
    "L": dict(label="16〜30人", teams=6, A_before=10, A_after=4, B_before=25, B_after=10, C_before=40, C_after=20, D_sites=20),
}
DAYS = 20  # 稼働日/月
D_BEFORE, D_AFTER = 40, 15  # 出来高→請求元データ 分/現場締め（COMPANY_BIZ ON 後のみ）


def benefit(scale, cons=False, opt=False):
    s = SCALES[scale]
    reports = s["teams"] * DAYS
    # A=日報の転記・回収（分/枚）、B=未提出の確認・催促（分/日）、C=予定の共有・変更連絡（分/日）
    a_save = s["A_before"] - s["A_after"]  # 全規模 10分→4分 = 6分/枚
    b_save = s["B_before"] - s["B_after"]
    c_save = s["C_before"] - s["C_after"]
    fb = 1.0
    if cons:
        a_save, fb = 4, 0.5
    if opt:
        a_save, fb = 8, 1.5
    hA = reports * a_save / 60
    hB = DAYS * b_save * fb / 60
    hC = DAYS * c_save * fb / 60
    hD = s["D_sites"] * (D_BEFORE - D_AFTER) / 60
    return dict(hA=hA, hB=hB, hC=hC, core=hA + hB + hC, hD=hD, with_D=hA + hB + hC + hD)


def before_hours(scale):
    s = SCALES[scale]
    return s["teams"] * DAYS * s["A_before"] / 60 + DAYS * s["B_before"] / 60 + DAYS * s["C_before"] / 60


# ============================================================ 2. 競合の代表価格（A3・円・税別）
P_COMP = {"S": 4400, "M": 9800, "L": 13500}  # S=現場ナビ工程(工程のみ,二次) M=サクミル(20acc込) L=現場ポケット年間(公式)


def price_band(scale):
    b_c = benefit(scale, cons=True)["core"]
    b_b = benefit(scale)["core"]
    b_o = benefit(scale, opt=True)["core"]
    w = WAGE["労務単価"]
    val_c, val_b = b_c * w, b_b * w
    out = dict(h_cons=b_c, h_base=b_b, h_opt=b_o,
               val_cons=val_c, val_base=val_b,
               val_cons_clerk=b_c * WAGE["事務員"], val_base_clerk=b_b * WAGE["事務員"],
               tenth_cons=val_c / 10, fifth_cons=val_c / 5, third_cons=val_c / 3,
               tenth_base=val_b / 10, fifth_base=val_b / 5, third_base=val_b / 3,
               comp=P_COMP[scale], anxious=0.30 * P_COMP[scale], comp60=0.60 * P_COMP[scale],
               before_h=before_hours(scale), before_yen_clerk=before_hours(scale) * WAGE["事務員"],
               before_yen_labor=before_hours(scale) * w)
    # 高いと感じ始める＝競合代表と「保守的便益の1/3」の小さい方
    out["high"] = min(P_COMP[scale], out["third_cons"])
    return out


# ============================================================ 3. プラン定義
PLANS = {
    "start": dict(name="会社スタート", users=4, limit=5, launch=2980, regular=3480, fee=0.043 * 1.10, disc=2 / 12,
                  maps=30, ai=25, b_scale=0.13 / 0.22, onboard=3.0, extra_h=0.0, scale="S"),
    "std": dict(name="会社標準", users=9, limit=15, launch=4980, regular=6980, disc=2 / 12, fee=(0.043 * 0.6 + 0.019 * 0.4) * 1.10,
                maps=100, ai=37, b_scale=1.0, onboard=6.5, extra_h=0.0, scale="M"),
    "plus": dict(name="会社プラス", users=18, limit=30, launch=9800, regular=12800, disc=1 / 12, fee=0.019 * 1.10,
                 maps=200, ai=80, b_scale=1.0, onboard=8.0, extra_h=0.65 + 0.17, scale="L"),
}
PLUS_MAX_COMPANIES = 8  # B3 §7-1
OTHER_VAR = 50  # メール・通信など（円/社/月）【仮定】


def human_h(plan, sc=1):
    p = PLANS[plan]
    sup = b3["support_h_per_company_month"][sc] * p["users"] / 6
    b = b3["fixed_b_total"][sc] * p["b_scale"]
    onb = p["onboard"] * b3["per_new_h"][sc] / 6.5
    churn = b3["churn_month"][sc]
    extra = p["extra_h"] * (1.5, 1.0, 0.65)[sc]
    return dict(support=sup, b=b, onboard_amort=churn * onb, extra=extra,
                total=sup + b + churn * onb + extra, onboard=onb)


def var_cash(plan):
    p = PLANS[plan]
    return p["maps"] * MAPS_JPY + p["ai"] + OTHER_VAR


def floors(plan, N, rate, sc=1):
    p = PLANS[plan]
    r = b1.monthly(N, B1S)
    fixed_share = r["fixed"] / N
    ot_share = r["one_time_month"] / N
    hum = human_h(plan, sc)["total"]
    cost = fixed_share + ot_share + var_cash(plan) + rate * hum
    return dict(price=cost / (1 - p["fee"]), cost=cost, fixed_share=fixed_share, ot_share=ot_share,
                var=var_cash(plan), time=rate * hum, hum=hum)


def marginal_floor(plan, rate, sc=1):
    p = PLANS[plan]
    hum = human_h(plan, sc)["total"]
    cost = var_cash(plan) + rate * hum
    return cost / (1 - p["fee"])


# ============================================================ 4. 支払い手数料
def pay_table(prices):
    rows = {}
    for pr in prices:
        gross = pr * 1.10
        rows[pr] = dict(
            card=gross * 0.036, card_billing=gross * 0.043, invoice_bank=gross * (0.004 + 0.015),
            apple_iap_small=pr * 0.15, apple_iap_std=pr * 0.26, play_sub=pr * 0.15, apple_linkout=pr * 0.15,
        )
    return rows


# ============================================================ 5. 需要×供給のシミュレーション
FUNNEL = {  # A4 §5-2
    "悲観": dict(trial=3, rate=0.10, churn=0.25), "基本": dict(trial=8, rate=0.20, churn=0.12),
    "楽観": dict(trial=20, rate=0.30, churn=0.06)}
MIX = {"悲観": dict(start=0.35, std=0.55, plus=0.10), "基本": dict(start=0.20, std=0.65, plus=0.15),
       "楽観": dict(start=0.15, std=0.65, plus=0.20)}
ANNUAL_SHARE = 0.30  # 年払い比率【仮定】。割引は PLANS[...]["disc"]（スタート・標準=2か月分、プラス=1か月分）
RATE_T = WAGE["労務単価"]


def simulate(sc, cap, price_set, mix=None, horizon=36, flat_plan=None, conv_mult=1.0, slots=10, improve=None):
    """price_set: 'launch' / 'regular' / 'staged'（先行枠 slots 社までは先行価格を固定、以後は通常価格）/ 数値（一律）"""
    f = FUNNEL[SC[sc]]
    mix = mix or MIX[SC[sc]]
    names = ["start", "std", "plus"]
    if flat_plan:
        names = [flat_plan]
        mix = {flat_plan: 1.0}
    coh = ("L", "R")
    n = {k: {c: 0.0 for c in coh} for k in names}
    acquired_L = 0.0
    mchurn = 1 - (1 - f["churn"]) ** (1 / 12)
    imp = improve or dict(sup=1.0, b=1.0, a=1.0)
    a = b3["fixed_a_total"][sc] * imp["a"]
    cum, cum_t = -ONE_TIME, -ONE_TIME
    mincum, mincum_t = cum, cum_t
    first_pos, bind_months, rows, hit300 = None, 0, [], None
    per = {k: human_h(k, sc) for k in names}
    run = lambda k: per[k]["support"] * imp["sup"] + per[k]["b"] * imp["b"] + per[k]["extra"]
    tot = lambda k: n[k]["L"] + n[k]["R"]
    def price_of(k, c):
        if price_set == "launch" or (price_set == "staged" and c == "L"):
            return PLANS[k]["launch"]
        if price_set in ("regular", "staged"):
            return PLANS[k]["regular"]
        return price_set
    for m in range(1, horizon + 1):
        for k in n:
            for c in coh:
                n[k][c] *= (1 - mchurn)
        trials = f["trial"] * (0.5 if m <= 6 else 1.0)
        dem = trials * f["rate"] * conv_mult if m >= 3 else 0.0
        want = {k: dem * mix[k] for k in names}
        if "plus" in want:
            room = max(0.0, PLUS_MAX_COMPANIES - tot("plus"))
            if want["plus"] > room:
                want["std"] += want["plus"] - room
                want["plus"] = room
        base_h = a + sum(tot(k) * run(k) for k in n)
        budget = cap - base_h
        need = sum(want[k] * (per[k]["onboard"] + run(k)) for k in names)
        fac = 1.0 if need <= 0 else max(0.0, min(1.0, budget / need))
        if need > 0 and fac < 0.999:
            bind_months += 1
        for k in names:
            add = want[k] * fac
            if price_set == "staged":
                room_L = max(0.0, slots - acquired_L)
                addL = min(add, room_L)
                acquired_L += addL
                n[k]["L"] += addL
                n[k]["R"] += add - addL
            else:
                n[k]["L" if price_set == "launch" else "R"] += add
        hours = a + sum(tot(k) * run(k) for k in n) + sum(want[k] * fac * per[k]["onboard"] for k in n)
        N = sum(tot(k) for k in n)
        eff = lambda k: 1 - ANNUAL_SHARE * PLANS[k]["disc"]
        rev = sum(n[k][c] * price_of(k, c) * eff(k) for k in n for c in coh)
        fee = sum(n[k][c] * price_of(k, c) * eff(k) * PLANS[k]["fee"] for k in n for c in coh)
        Nc = max(1, int(round(N)))
        cost = (lambda r: r["fixed"] + r["var"])(b1.monthly(Nc, B1S))
        cash = rev - fee - cost
        cum += cash
        cum_t += cash - hours * RATE_T
        mincum, mincum_t = min(mincum, cum), min(mincum_t, cum_t)
        if first_pos is None and cash > 0:
            first_pos = m
        if hit300 is None and cum < -300_000:
            hit300 = m
        rows.append(dict(m=m, N=N, n={k: tot(k) for k in n}, rev=rev, fee=fee, cost=cost, cash=cash,
                         hours=hours, cum=cum, cum_t=cum_t))
    r9, r12, r24, r36 = rows[8], rows[11], rows[23], rows[35]
    return dict(N9=r9["N"], N12=r12["N"], N24=r24["N"], N36=r36["N"], n36={k: round(v, 1) for k, v in r36["n"].items()},
                mrr36=r36["rev"], cash36=r36["cash"], cum12=r12["cum"], cum36=r36["cum"], cum36_t=r36["cum_t"],
                min_cum=mincum, min_cum_t=mincum_t, first_pos=first_pos, hours36=r36["hours"],
                util36=r36["hours"] / cap, bind_months=bind_months, cum24=r24["cum"], mrr24=r24["rev"],
                mrr12=r12["rev"], rev_per_hour36=r36["rev"] / max(r36["hours"], 1e-9),
                cash_per_hour36=r36["cash"] / max(r36["hours"], 1e-9), fee36=r36["fee"], cost36=r36["cost"],
                month_hit_300k=hit300)


# ============================================================ 6. 年払いの損得
def annual_vs_monthly(plan, sc=1):
    p = PLANS[plan]
    price = p["launch"]
    hum = human_h(plan, sc)
    save_h = 0.09  # 請求・入金確認 0.12h→カード自動 0.03h
    contrib_m = price * (1 - p["fee"]) - var_cash(plan) - RATE_T * hum["total"]
    price_a = price * (1 - p["disc"])
    contrib_a = price_a * (1 - p["fee"]) - var_cash(plan) - RATE_T * (hum["total"] - save_h)
    m_m = b3["churn_month"][sc]
    # 同じ生涯貢献になる月次解約率（年払いでの更新時解約率に換算）
    need_churn_m = m_m * contrib_a / contrib_m if contrib_m > 0 else None
    return dict(price=price, contrib_m=contrib_m, contrib_a=contrib_a, churn_m=m_m, need_churn_m=need_churn_m,
                need_churn_y=(1 - (1 - need_churn_m) ** 12) if need_churn_m else None,
                disc_yen=price - price_a)


def main():
    out = {"fx": FX}
    # 規模別の便益と価格帯
    out["benefit"] = {s: {k: (round(v, 2) if isinstance(v, float) else v) for k, v in benefit(s).items()} for s in SCALES}
    out["benefit_cons"] = {s: {k: round(v, 2) for k, v in benefit(s, cons=True).items()} for s in SCALES}
    out["benefit_opt"] = {s: {k: round(v, 2) for k, v in benefit(s, opt=True).items()} for s in SCALES}
    out["bands"] = {s: {k: round(v, 1) for k, v in price_band(s).items()} for s in SCALES}
    # 人間時間
    out["human_h"] = {pl: {sc: {k: round(v, 3) for k, v in human_h(pl, i).items()} for i, sc in enumerate(SC)} for pl in PLANS}
    out["var_cash"] = {pl: round(var_cash(pl), 1) for pl in PLANS}
    # 価格下限
    fl = {}
    for pl in PLANS:
        fl[pl] = {"marginal": {str(r): round(marginal_floor(pl, r)) for r in (0, 3229, 5000)}}
        for N in (10, 20, 30, 50):
            fl[pl][f"N{N}"] = {str(r): {k: round(v, 1) for k, v in floors(pl, N, r).items()} for r in (0, 3229, 5000)}
    out["floors"] = fl
    # 1時間あたり売上
    out["rev_per_hour"] = {pl: {sc: {"launch": round(PLANS[pl]["launch"] / human_h(pl, i)["total"]),
                                     "regular": round(PLANS[pl]["regular"] / human_h(pl, i)["total"])} for i, sc in enumerate(SC)} for pl in PLANS}
    out["pay"] = {str(k): {kk: round(vv, 1) for kk, vv in v.items()} for k, v in pay_table([2980, 3980, 4980, 6980, 9800, 12800]).items()}
    out["annual"] = {pl: {k: (round(v, 4) if isinstance(v, float) else v) for k, v in annual_vs_monthly(pl).items()} for pl in PLANS}
    # シミュレーション
    sim = {}
    clean = lambda r: {k: (round(v, 1) if isinstance(v, float) else v) for k, v in r.items()}
    for ps in ("launch", "regular", "staged"):
        for cap in (40.0, 60.0):
            for i, sc in enumerate(SC):
                sim[f"{ps}|{int(cap)}|{sc}"] = clean(simulate(i, cap, ps))
    for cap in (40.0, 60.0):
        for i, sc in enumerate(SC):
            sim[f"flat4980|{int(cap)}|{sc}"] = clean(simulate(i, cap, 4980, flat_plan="std"))
            sim[f"nocap_launch|{int(cap)}|{sc}"] = clean(simulate(i, 9999.0, "launch"))
            sim[f"nocap_regular|{int(cap)}|{sc}"] = clean(simulate(i, 9999.0, "regular"))
    for cm in (0.7, 0.5):
        for i, sc in enumerate(SC):
            sim[f"regular_conv{cm}|40|{sc}"] = clean(simulate(i, 40.0, "regular", conv_mult=cm))
            sim[f"staged_conv{cm}|40|{sc}"] = clean(simulate(i, 40.0, "staged", conv_mult=cm))
    imp = dict(sup=0.5, b=0.5, a=0.8)
    for cap in (40.0, 60.0):
        for i, sc in enumerate(SC):
            sim[f"staged_improved|{int(cap)}|{sc}"] = clean(simulate(i, cap, "staged", improve=imp))
    out["sim"] = sim
    st = sim["staged|40|基本"]
    out["iap_fallback_staged40_base"] = dict(
        mrr=st["mrr36"], fee_now=st["fee36"], fee_if_15pct=0.15 * st["mrr36"],
        extra=0.15 * st["mrr36"] - st["fee36"], cash_now=st["cash36"],
        cash_after=st["cash36"] - (0.15 * st["mrr36"] - st["fee36"]))
    # 損益分岐の社数（標準1種ではなく基本ミックス）。現金のみ／時間込み
    mixb = MIX["基本"]
    def arpu(ps):
        return sum(mixb[k] * PLANS[k][ps] * (1 - ANNUAL_SHARE * PLANS[k]["disc"]) for k in mixb)
    def be(ps, rate):
        for N in range(1, 400):
            r = b1.monthly(N, B1S)
            cost = r["fixed"] + r["var"] + r["one_time_month"]
            hum = sum(mixb[k] * human_h(k)["total"] for k in mixb) * N
            fee = sum(mixb[k] * PLANS[k][ps] * PLANS[k]["fee"] * (1 - ANNUAL_SHARE * PLANS[k]["disc"]) for k in mixb) * N
            hours_total = b3["fixed_a_total"][1] + hum
            if arpu(ps) * N - fee - cost - rate * hours_total * (1 if rate else 0) >= 0:
                return N
        return None
    out["arpu"] = {ps: round(arpu(ps)) for ps in ("launch", "regular")}
    out["breakeven"] = {ps: {"cash_only": be(ps, 0), "time_3229": be(ps, 3229)} for ps in ("launch", "regular")}
    # 人間時間の天井（社数）: ミックス別
    ceil = {}
    for cap in (40.0, 60.0):
        for i, sc in enumerate(SC):
            a = b3["fixed_a_total"][i]
            per_mix = sum(MIX[sc][k] * (human_h(k, i)["support"] + human_h(k, i)["b"] + human_h(k, i)["extra"]
                                         + b3["churn_month"][i] * human_h(k, i)["onboard"]) for k in MIX[sc])
            ceil[f"{int(cap)}|{sc}"] = int(math.floor((cap - a) / per_mix)) if cap > a else 0
    out["ceiling_mix"] = ceil
    ceil2 = {}
    for cap in (40.0, 60.0):
        for i, sc in enumerate(SC):
            a = b3["fixed_a_total"][i] * 0.8
            per_mix = sum(MIX[sc][k] * (human_h(k, i)["support"] * 0.5 + human_h(k, i)["b"] * 0.5 + human_h(k, i)["extra"]
                                         + b3["churn_month"][i] * human_h(k, i)["onboard"]) for k in MIX[sc])
            ceil2[f"{int(cap)}|{sc}"] = int(math.floor((cap - a) / per_mix)) if cap > a else 0
    out["ceiling_mix_improved"] = ceil2
    json.dump(out, open(os.path.join(HERE, "C1_result.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return out


if __name__ == "__main__":
    o = main()
    print("C1_result.json を書きました:", len(json.dumps(o)), "bytes")
