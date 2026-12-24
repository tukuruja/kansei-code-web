#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
予定ツクルンジャー 制約つき収益シミュレーション（月次・36か月、報告は24か月）
再現:  python3 C_model.py        （標準ライブラリのみ。乱数なし＝毎回同じ結果）
出力:  C_result.json、C_tables.md（C_制約つき収益シミュレーション.md に差し込む表の断片）

制約（依頼者の回答 2026-11-03）
  (a) 追加の現金支出: 累計の持ち出し(売上入金を差し引いた最大の落ち込み)が 300,000 円以下。
      参考に「売上を差し引かない総支出」も出す（厳しい側の判定）。
  (b) 経営者の時間: 月 20 時間（開発・保守・サポート・営業・事務のすべて込み）。
  (c) 協力業者(声かけ可)の無料試用 8 週間から始め、有料開始の時期をモデルで決める。
  (d) 既存の固定費(Apple・ドメイン等、Vercel/Supabaseが既にProならそれも)は「追加の持ち出し」に入れない。
      事業全体の損益(既存を含む)は別表。

区分: 事実=公式ページ等で確認(出典は C_*.md の出典台帳) / 推計=事実から計算 / 仮定=根拠を述べた置き /
      仮定(根拠なし)=根拠資料が無い置き。実測で置き換えること。
このモデルは保証ではありません。実績ゼロのため、顧客数・転換率・解約率・支払意思額は不明です。
"""
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
FX = 157.80          # 円/ドル。前回素材02/07の仮定(三菱UFJ 2026-11-02 TTS158.80/TTB156.80の中値)を継続
MONTHS = 48          # 計算期間(48か月)。報告の主指標は24か月、36か月も併記
REP = 24
H = 20.0             # 経営者が割ける時間(月)。依頼者の回答
CAP_CASH = 300_000   # 持ち出し上限(円)。依頼者の回答
START_Y, START_M = 2026, 11   # M1 = 2026-11

USD = dict(vercel=20, supabase=25, apple_y=99, domain_y=16, resend=20)
INFRA_PRO_JPY = (USD["vercel"] + USD["supabase"]) * FX                 # 7,101円/月
EXISTING_ALL_JPY = (USD["vercel"] + USD["supabase"] + USD["apple_y"] / 12 + USD["domain_y"] / 12) * FX  # 8,613円/月
EXISTING_MIN_JPY = (USD["apple_y"] / 12 + USD["domain_y"] / 12) * FX   # 1,512円/月 (Apple+ドメインのみ)
RESEND_JPY = USD["resend"] * FX                                        # 3,156円/月

REF_PRICE = 4980.0
ELAST = dict(conv=-0.5, churn=0.3)   # 価格弾力性。仮定(根拠なし)。前回と同じ「弱い」側

# ---------------------------------------------------------------- 顧客の人数分布(アカウント数) 仮定(根拠なし)
SIZE_MIX = [("5名以下", 0.20), ("6〜10名", 0.50), ("11〜15名", 0.15), ("16〜30名", 0.15)]

# ---------------------------------------------------------------- 料金3案(定額1つ・段階2つ) 税別
# 規模区分ごとの月額。SIZE_MIX の順(5名以下/6〜10名/11〜15名/16〜30名)
BUCKET_PRICE = {"定額": [4980, 4980, 4980, 4980], "段階2": [3980, 3980, 6980, 6980], "段階3": [2980, 4980, 4980, 7980]}
SUP_COEF = [0.8, 1.0, 1.15, 1.4]   # 規模別のサポート時間の係数(仮定(根拠なし)。アカウントが多いほど問い合わせが増える想定)
PLANS = {
    "定額": dict(label="定額 月4,980円", tiers=[(1.0, 4980)],
                note="会社ごと・20アカウント込み・人数で変わらない"),
    "段階2": dict(label="2段 〜10名3,980円／11〜30名6,980円",
                tiers=[(0.70, 3980), (0.30, 6980)],
                note="5名以下〜10名=70%、11〜30名=30%の仮定(前回B案Cと同じ)"),
    "段階3": dict(label="3段 〜5名2,980円／6〜15名4,980円／16〜30名7,980円",
                tiers=[(0.20, 2980), (0.65, 4980), (0.15, 7980)],
                note="5名以下20%・6〜15名65%・16〜30名15%の仮定"),
}


def avg_price(plan):
    return sum(w * p for w, p in plan["tiers"])


# ---------------------------------------------------------------- シナリオ(悲観・基本・楽観)
# 区分は C_制約つき収益シミュレーション.md の「入力値の表」に全て書く
SCEN = {
    "悲観": dict(
        build_h=72, m_prep=8, m_ops=16, sup=1.5, sup_trial=1.5, onb=4.0,
        pool_n=4, conv_pool=0.10, conv_gen=0.03, org_rate=0.25, ref_rate=0.02,
        churn=0.05, baddebt=0.03, lag=3, var_usd=2.0, maps_demand=600, maps_pro=True, maps_cap=None, resend=True,
        lawyer1=100_000, lawyer2=50_000, ins=100_000, tm=55_000, tax=10_000),
    "基本": dict(
        build_h=48, m_prep=6, m_ops=12, sup=1.0, sup_trial=1.0, onb=3.0,
        pool_n=6, conv_pool=0.20, conv_gen=0.10, org_rate=0.50, ref_rate=0.04,
        churn=0.03, baddebt=0.01, lag=2, var_usd=0.5, maps_demand=120, maps_pro=False, maps_cap=120, resend=False,
        lawyer1=50_000, lawyer2=50_000, ins=26_120, tm=29_200, tax=10_000),
    "楽観": dict(
        build_h=36, m_prep=5, m_ops=9, sup=0.5, sup_trial=0.5, onb=2.0,
        pool_n=8, conv_pool=0.30, conv_gen=0.25, org_rate=1.00, ref_rate=0.08,
        churn=0.02, baddebt=0.005, lag=2, var_usd=0.1, maps_demand=20, maps_pro=False, maps_cap=120, resend=False,
        lawyer1=50_000, lawyer2=0, ins=26_120, tm=29_200, tax=10_000),
}
TRIAL_MONTHS = 2   # 無料試用 8週間 ≒ 2か月


def ym(t):
    y = START_Y + (START_M - 1 + t - 1) // 12
    m = (START_M - 1 + t - 1) % 12 + 1
    return f"{y}-{m:02d}"


def maps_cost_jpy(n_active, searches, pro_routes):
    """1回の調べ物=Geocoding×2＋Routes×1(素材05)。無料枠: Essentials 10,000/SKU月、Routes Pro 5,000。
    超過: Essentials 5ドル/1,000件(〜10万)、Routes Pro 10ドル/1,000件(〜10万)。(A素材6-3, 前回02-S12)"""
    def tier(req, free, rate):
        return max(0.0, req - free) / 1000 * rate
    geo = tier(n_active * searches * 2, 10000, 5.0)
    rt = tier(n_active * searches * 1, 5000 if pro_routes else 10000, 10.0 if pro_routes else 5.0)
    return (geo + rt) * FX


def run(scn, plan_key, case="Y", ov=None, forced_P=None, stop=None, price_override=None):
    """
    scn: シナリオ名。plan_key: 料金案。case: 'Y'=VercelがHobby/SupabaseがFree(Pro化が追加の持ち出し) / 'X'=既にPro(追加0)。
    ov: 上書き辞書(感度分析)。 forced_P: {月:有料社数} を渡すと有料社数を固定(スケジュール型)。
    stop: [(月, 必要有料社数)] を渡すと、その月に有料が足りなければ事業を止める(以後の支出と売上を止める)。
    """
    s = dict(SCEN[scn])
    ov = dict(ov or {})
    Hh = ov.pop("H", H)
    infra_start_shift = ov.pop("infra_from_m1", False)
    gen_conv_all = ov.pop("conv_all", None)          # 知人も一般の転換率にする(一般10%併記用)
    price_mult = ov.pop("price_mult", 1.0)
    for k, v in list(ov.items()):
        if k in s:
            s[k] = v
            ov.pop(k)
    mult_conv = ov.pop("conv_mult", 1.0)
    mult_churn = ov.pop("churn_mult", 1.0)
    mult_sup = ov.pop("sup_mult", 1.0)
    pool_delay = ov.pop("pool_delay", 0)
    assert not ov, f"未使用の上書き: {ov}"

    plan = PLANS[plan_key]
    price = (price_override if price_override else avg_price(plan)) * price_mult
    r = price / REF_PRICE
    em_conv = r ** ELAST["conv"]
    em_churn = r ** ELAST["churn"]
    conv_pool = min(0.6, (gen_conv_all if gen_conv_all is not None else s["conv_pool"]) * em_conv * mult_conv)
    conv_gen = min(0.6, (gen_conv_all if gen_conv_all is not None else s["conv_gen"]) * em_conv * mult_conv)
    churn = min(0.5, s["churn"] * em_churn * mult_churn)
    sup = s["sup"] * mult_sup
    sup_t = s["sup_trial"] * mult_sup
    onb = s["onb"]

    # 試用開始月 L: 公開前の整備(build_h)を、(H − 準備期の固定保守 m_prep) の残り時間で終える月の翌月
    prep_cap = max(0.1, Hh - s["m_prep"])
    prep_months = math.ceil(s["build_h"] / prep_cap)
    L = 1 + prep_months + pool_delay
    existing = EXISTING_ALL_JPY if case == "X" else EXISTING_MIN_JPY

    Ap, Ag = [0.0] * (MONTHS + 1), [0.0] * (MONTHS + 1)
    pool_rem = float(s["pool_n"])
    P_prev = 0.0
    rows = []
    cum_cash = 0.0
    cum_gross = 0.0
    cum_op = 0.0
    cum_whole = 0.0
    first_go = None
    bought_ins = []     # 保険の購入月
    tm_done = False
    stopped = None
    inv_bill = []
    build_left = float(s["build_h"])
    for t in range(1, MONTHS + 1):
        active = stopped is None
        # ---- 時間: 整備期 / 運用期
        if t < L:
            used = min(build_left, prep_cap)
            build_left -= used
            hours = s["m_prep"] + used
            A_p = A_g = 0.0
            conv_new = 0.0
            P = P_prev * (1 - churn)
            overload = max(0.0, hours - Hh)
            A_prev = 0.0
        else:
            res_p = Ap[t - TRIAL_MONTHS] if t - TRIAL_MONTHS >= 1 else 0.0
            res_g = Ag[t - TRIAL_MONTHS] if t - TRIAL_MONTHS >= 1 else 0.0
            conv_new = res_p * conv_pool + res_g * conv_gen
            P = P_prev * (1 - churn) + conv_new
            if forced_P is not None:
                P = float(forced_P.get(t, forced_P.get("default", 0.0)))
                conv_new = max(0.0, P - P_prev)
            if stop and stopped is None:
                for (gm, need) in stop:
                    if t == gm and P < need - 1e-9:
                        stopped = t          # この月の判定で基準に届かなければ、この月から事業を止める(新たな支出なし)
                        active = False
            if not active:
                P, conv_new = 0.0, 0.0
            A_prev = (Ap[t - 1] + Ag[t - 1]) if t >= 2 else 0.0
            cap = max(0.0, (Hh - s["m_ops"] - sup * P - sup_t * A_prev) / (onb + sup_t))
            if active and forced_P is None:
                A_p = min(pool_rem, cap)
                pool_rem -= A_p
                desired_g = s["org_rate"] + s["ref_rate"] * P_prev
                A_g = min(desired_g, max(0.0, cap - A_p))
            else:
                A_p = A_g = 0.0
            hours = s["m_ops"] + sup * P + sup_t * (A_prev + A_p + A_g) + onb * (A_p + A_g) if active else 0.0
            overload = max(0.0, hours - Hh)
        Ap[t], Ag[t] = A_p, A_g
        A_t = A_p + A_g
        N = A_t + A_prev + P

        # ---- 売上(請求) と 回収
        rev = P * price if active else 0.0
        bd = s["baddebt"]
        inv_bill.append(rev * (1 - bd))
        cash_in = inv_bill[t - 1 - s["lag"]] if t - 1 - s["lag"] >= 0 else 0.0

        # ---- 経常費
        pro_on = (t >= L - 1) and active
        if infra_start_shift:
            pro_on = active
        infra_incr = INFRA_PRO_JPY if (case == "Y" and pro_on) else 0.0
        resend = RESEND_JPY if (s["resend"] and t >= L and active) else 0.0
        var = s["var_usd"] * FX * N if (t >= L and active) else 0.0
        searches = s["maps_demand"] if s["maps_cap"] is None else min(s["maps_demand"], s["maps_cap"])
        maps = maps_cost_jpy(N, searches, s["maps_pro"]) if (t >= L and active) else 0.0
        # ---- 一回費(段階ごと。ゲートを通った月に発生)
        one = 0.0
        ins_cash = 0.0
        if active and t == L - 1:
            one += s["lawyer1"]                       # 試用同意書・規約の初版(弁護士スポット)
        if active and first_go is None and conv_new > 1e-9 and t >= L:
            first_go = t
            one += s["lawyer2"] + s["tax"]            # 有料開始の規約確認・税理士スポット
            ins_cash += s["ins"]
            bought_ins.append(t)
        if active and bought_ins and t - bought_ins[-1] == 12:
            ins_cash += s["ins"]                      # 年次更新(一時払の期間が年1回と仮定)
            bought_ins.append(t)
        if active and (not tm_done) and P >= 1.5:
            one += s["tm"]
            tm_done = True
        ins_amort = (s["ins"] / 12.0) if (bought_ins and active) else 0.0
        recurring = infra_incr + resend + var + maps + ins_amort
        op = rev * (1 - bd) - recurring - one
        cash_out = infra_incr + resend + var + maps + one + ins_cash
        cash_net = cash_in - cash_out
        cum_cash += cash_net
        cum_gross += cash_out
        cum_op += op
        whole_op = op - (existing if (t >= 1) else 0.0) - (0.0 if case == "X" else 0.0)
        cum_whole += whole_op
        rows.append(dict(t=t, ym=ym(t), phase="整備" if t < L else "運用", A_pool=A_p, A_gen=A_g, trial=A_t + A_prev, P=P, N=N,
                         conv_new=conv_new, rev=rev, infra=infra_incr, resend=resend, var=var, maps=maps, ins_amort=ins_amort,
                         one=one, ins_cash=ins_cash, recurring=recurring, op=op, cash_in=cash_in, cash_out=cash_out,
                         cash_net=cash_net, cum_cash=cum_cash, cum_gross=cum_gross, cum_op=cum_op,
                         hours=hours, overload=overload, existing=existing, whole_op=whole_op, cum_whole=cum_whole,
                         stopped=stopped is not None))
        P_prev = P
        # 止めた後は、入金遅れ分だけ回収して終わり(以後 active=False)
    return dict(rows=rows, L=L, price=price, conv_pool=conv_pool, conv_gen=conv_gen, churn=churn, scn=scn, plan=plan_key, case=case,
                stopped=stopped, prep_months=prep_months, sup=sup, onb=onb, H=Hh)


def summarize(res):
    rows = res["rows"]
    r24 = rows[REP - 1]
    r36 = rows[35]
    peak_net = -min(0.0, min(r["cum_cash"] for r in rows[:REP]))
    peak_net36 = -min(0.0, min(r["cum_cash"] for r in rows[:36]))
    peak_net48 = -min(0.0, min(r["cum_cash"] for r in rows))
    peak_month = min(rows[:REP], key=lambda r: r["cum_cash"])["ym"]
    gross24 = rows[REP - 1]["cum_gross"]
    first_rev = next((r["ym"] for r in rows if r["rev"] > 0), None)
    # 月次黒字: 運用期で売上(貸倒控除後)が経常費以上になった最初の月(有料が立ち上がって以後)
    bd_ = SCEN[res["scn"]]["baddebt"]
    def sustained(f):
        # 「その月以降、最後の月まで ずっと黒字」になる最初の月(一時的な黒字は数えない)
        for i, r in enumerate(rows):
            if r["rev"] > 0 and all(f(x) >= 0 for x in rows[i:]):
                return r["ym"]
        return None
    def first(f):
        return next((r["ym"] for r in rows if r["rev"] > 0 and f(r) >= 0), None)
    mb = sustained(lambda r: r["rev"] * (1 - bd_) - r["recurring"])
    mb_first = first(lambda r: r["rev"] * (1 - bd_) - r["recurring"])
    mb_wh = sustained(lambda r: r["rev"] * (1 - bd_) - r["recurring"] - r["existing"])

    def cum_be(key):
        seen_neg = False
        for r in rows:
            if r[key] < -1:
                seen_neg = True
            if seen_neg and r[key] >= 0:
                return r["ym"]
        return None
    over_month = next((r["ym"] for r in rows if (-r["cum_cash"]) > CAP_CASH), None)
    over_gross = next((r["ym"] for r in rows if r["cum_gross"] > CAP_CASH), None)
    out = dict(
        L=res["L"], launch_ym=ym(res["L"]), first_rev=first_rev, monthly_be=mb, monthly_be_first=mb_first, monthly_be_whole=mb_wh,
        cum_be_cash=cum_be("cum_cash"), cum_be_whole=cum_be("cum_whole"),
        peak_net_out_24=peak_net, peak_net_out_36=peak_net36, peak_month=peak_month,
        gross_out_24=gross24, over300_net_month=over_month, over300_gross_month=over_gross,
        peak_net_out_48=peak_net48,
        P12=rows[11]["P"], P24=r24["P"], N24=r24["N"], P36=r36["P"],
        cum_cash_24=r24["cum_cash"], cum_cash_36=r36["cum_cash"], cum_cash_48=rows[-1]["cum_cash"],
        cum_op_24=r24["cum_op"], cum_whole_24=r24["cum_whole"], cum_whole_36=r36["cum_whole"],
        rev_y1=sum(r["rev"] for r in rows[:12]), rev_y2=sum(r["rev"] for r in rows[12:24]),
        op_y1=sum(r["op"] for r in rows[:12]), op_y2=sum(r["op"] for r in rows[12:24]),
        whole_y1=sum(r["whole_op"] for r in rows[:12]), whole_y2=sum(r["whole_op"] for r in rows[12:24]),
        hours24=sum(r["hours"] for r in rows[:REP]), peak_hours=max(r["hours"] for r in rows), overload24=sum(r["overload"] for r in rows[:REP]),
        month24_op=r24["rev"] * (1 - bd_) - r24["recurring"], stopped=res["stopped"], stopped_ym=ym(res["stopped"]) if res["stopped"] else None,
        trial_total=sum(r["A_pool"] + r["A_gen"] for r in rows[:REP]),
    )
    out["fits_cash_30"] = out["peak_net_out_24"] <= CAP_CASH
    out["fits_cash_30_gross"] = out["gross_out_24"] <= CAP_CASH
    out["fits_time_20"] = out["overload24"] < 1e-9 and out["peak_hours"] <= H + 1e-9
    return out


# ---------------------------------------------------------------- 静的な損益分岐(式)
def fixed_recurring(scn, case, with_ins=True):
    s = SCEN[scn]
    f = (INFRA_PRO_JPY if case == "Y" else 0.0) + (RESEND_JPY if s["resend"] else 0.0)
    if with_ins:
        f += s["ins"] / 12.0
    return f


def contrib(scn, price):
    s = SCEN[scn]
    var = s["var_usd"] * FX
    return price * (1 - s["baddebt"]) - var


def be_companies(scn, case, price, whole=False):
    f = fixed_recurring(scn, case)
    if whole:
        f += EXISTING_ALL_JPY if case == "X" else EXISTING_MIN_JPY
    return f / contrib(scn, price)


def capacity_table():
    out = []
    for fixed in (8, 9, 12, 16):
        row = {"fixed": fixed}
        for sup in (0.5, 1.0, 1.5, 2.0):
            row[str(sup)] = max(0.0, (H - fixed) / sup)
        out.append(row)
    return out


def recover_months(scn, case, price, n_paid, one_time, fixed_m, start_offset=0):
    """有料n社が一定で、一回費one_timeを回収するのに要る月数(売上入金のみ・遅れなし)。"""
    c = n_paid * contrib(scn, price) - fixed_m
    return (one_time / c) if c > 0 else float("inf")


def ramp_path(L, g, n):
    """初回課金(L+2)から判定月 g まで有料が直線的に n 社へ増え、以後は n 社で一定。"""
    first = L + 2
    fp = {"default": 0.0}
    for t in range(1, MONTHS + 1):
        if t < first:
            fp[t] = 0.0
        elif t >= g:
            fp[t] = float(n)
        else:
            fp[t] = n * (t - first + 1) / (g - first + 1)
    return fp


def gate_thresholds(scn, plan_key, case, gates):
    """判定月 g に有料 n 社(整数)で、以後一定という経路ごとに、次の最小の n を返す。
       月次黒字(判定月の売上が経常費以上) / 30万円を守る(36か月・48か月内の累計現金の底が -30万円以上) /
       累計回収(36か月末・48か月末に累計現金が0以上)。 初回課金から g までは直線で増えると置く。"""
    L = run(scn, plan_key, case)["L"]
    out = []
    for g in gates:
        row = {"month": g, "ym": ym(g)}
        keys = ("n_month", "n_cap36", "n_cap48", "n_cum36", "n_cum48")
        found = {k: None for k in keys}
        for n in range(1, 31):
            res = run(scn, plan_key, case, forced_P=ramp_path(L, g, n))
            rows = res["rows"]
            bd = SCEN[scn]["baddebt"]
            if found["n_month"] is None and rows[g - 1]["rev"] * (1 - bd) - rows[g - 1]["recurring"] >= 0:
                found["n_month"] = n
            if found["n_cap36"] is None and min(r["cum_cash"] for r in rows[:36]) >= -CAP_CASH:
                found["n_cap36"] = n
            if found["n_cap48"] is None and min(r["cum_cash"] for r in rows) >= -CAP_CASH:
                found["n_cap48"] = n
            if found["n_cum36"] is None and rows[35]["cum_cash"] >= 0:
                found["n_cum36"] = n
            if found["n_cum48"] is None and rows[-1]["cum_cash"] >= 0:
                found["n_cum48"] = n
        row.update(found)
        out.append(row)
    return out


def int_paths(L):
    """整数の有料社数の経路(止めるルールの試験用)。L=試用開始月。初回課金=L+2。"""
    first = L + 2
    def mk(f):
        fp = {"default": 0.0}
        for t in range(1, MONTHS + 1):
            fp[t] = float(f(t)) if t >= first else 0.0
        return fp
    return {
        "ゼロ型(誰も払わない)": mk(lambda t: 0),
        "知人のみ型(1社→6か月後に2社で横ばい)": mk(lambda t: 1 if t < first + 4 else 2),
        "遅い型(1社から3か月ごと+1、最大4社)": mk(lambda t: min(4, 1 + (t - first) // 3)),
        "早い型(2社から2か月ごと+1、最大8社)": mk(lambda t: min(8, 2 + (t - first) // 2)),
    }


def mix_avg(plan_key, mix):
    return sum(w * p for w, p in zip(mix, BUCKET_PRICE[plan_key]))


def fmt(x): return f"{x:,.0f}"


def man(x): return f"{x / 10000:,.1f}"


def main():
    res_all = {}
    for scn in SCEN:
        for pk in PLANS:
            for case in ("Y", "X"):
                r = run(scn, pk, case)
                res_all[(scn, pk, case)] = (r, summarize(r))
    res_gen = {}
    for scn in SCEN:
        for pk in PLANS:
            r = run(scn, pk, "Y", ov=dict(conv_all=0.10))
            res_gen[(scn, pk)] = (r, summarize(r))

    # ---------------------------------------------------- 静的な損益分岐
    be = {}
    for scn in SCEN:
        for pk in PLANS:
            p = avg_price(PLANS[pk])
            be[f"{scn}/{pk}"] = dict(price=p, contrib=contrib(scn, p),
                                     fixed_Y=fixed_recurring(scn, "Y"), fixed_X=fixed_recurring(scn, "X"),
                                     n_month_Y=be_companies(scn, "Y", p), n_month_X=be_companies(scn, "X", p),
                                     n_month_whole_Y=be_companies(scn, "Y", p, True), n_month_whole_X=be_companies(scn, "X", p, True))

    # ---------------------------------------------------- 感度分析(基本×定額×Y)
    def sm_of(ov=None, scn="基本", plan="定額", case="Y", price_override=None):
        return summarize(run(scn, plan, case, ov=ov, price_override=price_override))

    sens_defs = [
        ("月額(定額)", [("3,980円", dict(price_override=3980)), ("4,980円(基準)", dict()), ("5,980円", dict(price_override=5980)), ("6,980円", dict(price_override=6980))]),
        ("知人の試用→有料の転換率", [("10%", dict(ov=dict(conv_pool=0.10))), ("20%(基準)", dict()), ("30%", dict(ov=dict(conv_pool=0.30))), ("40%", dict(ov=dict(conv_pool=0.40)))]),
        ("一般の転換率", [("3%", dict(ov=dict(conv_gen=0.03))), ("10%(基準)", dict()), ("25%", dict(ov=dict(conv_gen=0.25)))]),
        ("有料の月次解約率", [("1%", dict(ov=dict(churn=0.01))), ("3%(基準)", dict()), ("5%", dict(ov=dict(churn=0.05))), ("8%", dict(ov=dict(churn=0.08)))]),
        ("声かけで試用に参加する社数", [("3社", dict(ov=dict(pool_n=3))), ("6社(基準)", dict()), ("8社", dict(ov=dict(pool_n=8))), ("10社", dict(ov=dict(pool_n=10)))]),
        ("継続的な試用の供給(社/月。紹介・商工会・SNS)", [("0", dict(ov=dict(org_rate=0.0))), ("0.5(基準)", dict()), ("1.0", dict(ov=dict(org_rate=1.0))), ("2.0", dict(ov=dict(org_rate=2.0)))]),
        ("1社あたりサポート(h/月)", [("0.5h", dict(ov=dict(sup=0.5, sup_trial=0.5))), ("1.0h(基準)", dict()), ("1.5h", dict(ov=dict(sup=1.5, sup_trial=1.5))), ("2.0h", dict(ov=dict(sup=2.0, sup_trial=2.0)))]),
        ("固定の保守・営業・事務(h/月)", [("8h", dict(ov=dict(m_ops=8))), ("12h(基準)", dict()), ("16h", dict(ov=dict(m_ops=16))), ("19h", dict(ov=dict(m_ops=19)))]),
        ("経営者が割ける時間 H(h/月)", [("20h(基準)", dict()), ("30h", dict(ov=dict(H=30))), ("40h", dict(ov=dict(H=40)))]),
        ("公開前の整備の工数(h)", [("36h", dict(ov=dict(build_h=36))), ("48h(基準)", dict()), ("80h", dict(ov=dict(build_h=80))), ("120h", dict(ov=dict(build_h=120))), ("200h", dict(ov=dict(build_h=200)))]),
        ("弁護士費用(試用前+有料開始時)", [("5万+0", dict(ov=dict(lawyer1=50000, lawyer2=0))), ("5万+5万(基準)", dict()), ("10万+5万", dict(ov=dict(lawyer1=100000, lawyer2=50000))), ("15万+15万", dict(ov=dict(lawyer1=150000, lawyer2=150000))), ("20万+20万", dict(ov=dict(lawyer1=200000, lawyer2=200000)))]),
        ("インフラ(Vercel/Supabase)", [("既にPro(追加0)", dict(case="X")), ("Hobby/Free→Pro化(基準)", dict()), ("Pro化を今月(M1)から", dict(ov=dict(infra_from_m1=True)))]),
        ("メール送信(Resend Pro)", [("不要(基準)", dict()), ("必要(月3,156円)", dict(ov=dict(resend=True)))]),
        ("地図APIの調べ物", [("120回/社(上限あり・基準)", dict()), ("600回/社・上限なし・Pro単価", dict(ov=dict(maps_demand=600, maps_cap=None, maps_pro=True)))]),
        ("請求書の入金遅れ(月)", [("1", dict(ov=dict(lag=1))), ("2(基準)", dict()), ("3", dict(ov=dict(lag=3)))]),
    ]
    sens = []
    for name, opts in sens_defs:
        block = {"name": name, "rows": []}
        for label, d in opts:
            sm = sm_of(ov=d.get("ov"), case=d.get("case", "Y"), price_override=d.get("price_override"))
            block["rows"].append(dict(label=label, launch=sm["launch_ym"], P24=sm["P24"], peak_net=sm["peak_net_out_24"], cum24=sm["cum_cash_24"],
                                      cum36=sm["cum_cash_36"], mb=sm["monthly_be"], cumbe=sm["cum_be_cash"], month24_op=sm["month24_op"],
                                      overload=sm["overload24"]))
        sens.append(block)
    # 時間が効く条件: 試用の供給を増やした場合(月2社、声かけ10社)
    BASE_HI = dict(org_rate=2.0, pool_n=10)
    hi_defs = [
        ("経営者が割ける時間 H", [("20h", dict(H=20)), ("30h", dict(H=30)), ("40h", dict(H=40))]),
        ("試用1社の導入時間(h)", [("1.5h(集団説明+動画)", dict(onb=1.5)), ("3h(基準)", dict(onb=3.0)), ("5h", dict(onb=5.0))]),
        ("試用中・有料のサポート(h/社・月)", [("0.5h", dict(sup=0.5, sup_trial=0.5)), ("1.0h(基準)", dict(sup=1.0, sup_trial=1.0)), ("2.0h", dict(sup=2.0, sup_trial=2.0))]),
        ("固定の保守・営業・事務(h/月)", [("9h", dict(m_ops=9)), ("12h(基準)", dict(m_ops=12)), ("16h", dict(m_ops=16))]),
    ]
    hi = []
    for name, opts in hi_defs:
        block = {"name": name, "rows": []}
        for label, d in opts:
            ov = dict(BASE_HI)
            ov.update(d)
            sm = sm_of(ov=ov)
            block["rows"].append(dict(label=label, launch=sm["launch_ym"], P24=sm["P24"], trials=sm["trial_total"], peak_net=sm["peak_net_out_24"],
                                      cum24=sm["cum_cash_24"], cum36=sm["cum_cash_36"], mb=sm["monthly_be"], cumbe=sm["cum_be_cash"],
                                      overload=sm["overload24"]))
        hi.append(block)

    # ---------------------------------------------------- 黒字転換マトリクス(基本。試用の供給 × 一般の転換率)
    TPK = dict(onb=1.5, sup_trial=0.5, sup=0.5, m_ops=9)    # 集団説明・動画・手順書化で時間を減らした場合
    grid = {}
    for tag, case, extra in (("基本の時間配分×Pro化が必要", "Y", {}), ("基本の時間配分×既にPro", "X", {}), ("時間を減らした場合×Pro化が必要", "Y", TPK), ("時間を減らした場合×既にPro", "X", TPK)):
        g = []
        for org in (0.5, 1.0, 1.5, 2.0):
            row = {"org": org, "cells": []}
            for cg in (0.10, 0.15, 0.20, 0.25):
                ov = dict(org_rate=org, conv_gen=cg)
                ov.update(extra)
                sm = sm_of(ov=ov, case=case)
                row["cells"].append(dict(cg=cg, P24=sm["P24"], cum24=sm["cum_cash_24"], cum36=sm["cum_cash_36"], cum48=sm["cum_cash_48"],
                                         mb=sm["monthly_be"], cumbe=sm["cum_be_cash"], peak=sm["peak_net_out_24"], peak48=sm["peak_net_out_48"],
                                         overload=sm["overload24"]))
            g.append(row)
        grid[tag] = g

    # ---------------------------------------------------- 価格スキャン(定額)
    scan = []
    for p in (1980, 2980, 3980, 4980, 5980, 6980, 7800):
        row = dict(price=p)
        for scn in ("悲観", "基本", "楽観"):
            sm = sm_of(scn=scn, price_override=p)
            row[scn] = dict(P24=sm["P24"], peak_net=sm["peak_net_out_24"], cum24=sm["cum_cash_24"], cum36=sm["cum_cash_36"],
                            mb=sm["monthly_be"], cumbe=sm["cum_be_cash"], month24_op=sm["month24_op"])
        scan.append(row)
    # 弾力性が強い仮定
    keep = dict(ELAST)
    ELAST.update(conv=-1.2, churn=0.6)
    scan_strong = []
    for p in (1980, 2980, 3980, 4980, 5980, 6980, 7800):
        sm = sm_of(price_override=p)
        scan_strong.append(dict(price=p, P24=sm["P24"], cum24=sm["cum_cash_24"], cum36=sm["cum_cash_36"], mb=sm["monthly_be"]))
    ELAST.update(keep)

    cap_tab = capacity_table()

    # ---------------------------------------------------- 規模構成を変えた場合の平均月額と、サポート1時間あたりの売上
    MIXES = {"基準(5名以下20%/6〜10名50%/11〜15名15%/16〜30名15%)": [0.20, 0.50, 0.15, 0.15],
             "小さい会社中心(40%/50%/8%/2%)": [0.40, 0.50, 0.08, 0.02],
             "大きめの会社中心(5%/30%/30%/35%)": [0.05, 0.30, 0.30, 0.35]}
    mixes = {}
    for name, mix in MIXES.items():
        sc = sum(w * c for w, c in zip(mix, SUP_COEF))
        mixes[name] = dict(sup_coef=sc, plans={pk: dict(avg=mix_avg(pk, mix), per_sup_h=mix_avg(pk, mix) / sc) for pk in PLANS})
    bucket_table = {pk: [dict(bucket=b[0], price=BUCKET_PRICE[pk][i], coef=SUP_COEF[i], per_sup_h=BUCKET_PRICE[pk][i] / SUP_COEF[i]) for i, b in enumerate(SIZE_MIX)] for pk in PLANS}
    mix_runs = {}
    for name, mix in MIXES.items():
        for pk in PLANS:
            sm = sm_of(plan=pk, price_override=mix_avg(pk, mix))
            mix_runs[f"{name}/{pk}"] = dict(avg=mix_avg(pk, mix), P24=sm["P24"], cum24=sm["cum_cash_24"], cum36=sm["cum_cash_36"], peak=sm["peak_net_out_24"])

    # ---------------------------------------------------- 判定月ごとの最低有料社数
    L_base = res_all[("基本", "定額", "Y")][0]["L"]
    gate_off = (2, 8, 14, 20)
    gates_m = [L_base + o for o in gate_off]
    thr = {}
    for pk in PLANS:
        thr[pk] = {c: gate_thresholds("基本", pk, c, gates_m) for c in ("Y", "X")}

    # ---------------------------------------------------- 止めるルールと、整数経路での試験
    # 止めるルール(hard)= 初回(L+2)は「継続希望で請求に合意」1社以上。以後は 月次黒字ライン と 30万円を守る(48か月)ライン の大きい方。
    # 見直しルール(review)= 36か月以内に累計回収できる最小の有料社数。下回ったら新規試用を止めて縮小運転に切り替える。
    STOP_RULES = {}
    REVIEW_RULES = {}
    for c in ("Y", "X"):
        hard = [(gates_m[0], 1)]
        rev_ = []
        for g in thr["定額"][c][1:]:
            hard.append((g["month"], max(g["n_month"] or 0, g["n_cap48"] or 0)))
            rev_.append((g["month"], g["n_cum36"]))
        STOP_RULES[c] = hard
        REVIEW_RULES[c] = rev_
    paths = int_paths(L_base)
    path_res = {}
    for case in ("Y", "X"):
        for pname, fp in paths.items():
            for tag, st in (("ルールなし", None), ("ルールあり", STOP_RULES[case])):
                r = run("基本", "定額", case, forced_P=fp, stop=st)
                sm = summarize(r)
                rows = r["rows"]
                path_res[f"{case}/{pname}/{tag}"] = dict(stopped=sm["stopped_ym"], peak24=sm["peak_net_out_24"], peak36=sm["peak_net_out_36"], peak48=sm["peak_net_out_48"],
                                                         gross_to_stop=(rows[r["stopped"] - 1]["cum_gross"] if r["stopped"] else None),
                                                         P24=sm["P24"], cum24=sm["cum_cash_24"], cum36=sm["cum_cash_36"], cum48=sm["cum_cash_48"],
                                                         mb=sm["monthly_be"], cumbe=sm["cum_be_cash"], over300=sm["over300_net_month"])

    # ---------------------------------------------------- 段階ごとの支出(基本・悲観・楽観)
    stages = {}
    for scn in SCEN:
        s = SCEN[scn]
        row = {}
        for case in ("Y", "X"):
            r0 = run(scn, "定額", case, forced_P={"default": 0.0})
            L = r0["L"]
            rows0 = r0["rows"]
            pro_m = INFRA_PRO_JPY if case == "Y" else 0.0
            row[case] = dict(
                L=L, launch=ym(L),
                stage1=rows0[L - 2]["cum_gross"],                       # 試用開始の前月末(弁護士の初版+Pro化1か月)
                stage2=rows0[L]["cum_gross"],                           # 8週間の試用が終わる月(L+1)末まで
                go=s["lawyer2"] + s["tax"] + s["ins"],
                tm=s["tm"],
                pro_year=pro_m * 12,
            )
            row[case]["stage3"] = row[case]["stage2"] + row[case]["go"]
            row[case]["stage4"] = row[case]["stage3"] + row[case]["tm"]
        stages[scn] = row

    # ---------------------------------------------------- 必要な試用社数
    need = {}
    need["trials_for_paid"] = {str(n): {str(c): n / c for c in (0.10, 0.15, 0.20, 0.30, 0.40)} for n in (2, 3, 4, 6, 8)}
    need["trial_hours_each"] = SCEN["基本"]["onb"] + SCEN["基本"]["sup_trial"] * TRIAL_MONTHS
    need["hours_per_paid"] = {str(c): need["trial_hours_each"] / c for c in (0.10, 0.20, 0.30, 0.40)}

    # ---------------------------------------------------- 前回(finance_model.py)との照合用の数字
    prev_ref = dict(H=40, prev_basic_M_2y_cum=-625665, prev_basic_M_peak=-636534, prev_cap_basic_H40=16.0)

    # ---------------------------------------------------- JSON
    def clean(o):
        if isinstance(o, float):
            if o != o or o in (float("inf"), float("-inf")):
                return None
            return round(o, 2)
        if isinstance(o, dict):
            return {str(k): clean(v) for k, v in o.items()}
        if isinstance(o, (list, tuple)):
            return [clean(v) for v in o]
        return o
    results_json = {}
    for (scn, pk, case), (r, sm) in res_all.items():
        results_json[f"{scn}/{pk}/{case}"] = dict(summary=sm, price=r["price"], conv_pool=r["conv_pool"], conv_gen=r["conv_gen"], churn=r["churn"], monthly=r["rows"])
    gen_json = {f"{scn}/{pk}": dict(summary=sm) for (scn, pk), (r, sm) in res_gen.items()}
    out = dict(generated="2026-11-03", fx=FX, months=MONTHS, report_months=REP, H=H, cap_cash=CAP_CASH,
               costs=dict(infra_pro_jpy=INFRA_PRO_JPY, existing_all_jpy=EXISTING_ALL_JPY, existing_min_jpy=EXISTING_MIN_JPY, resend_jpy=RESEND_JPY),
               plans={k: dict(avg_price=avg_price(v), tiers=v["tiers"], label=v["label"], note=v["note"], bucket_price=BUCKET_PRICE[k]) for k, v in PLANS.items()},
               scenarios=SCEN, size_mix=SIZE_MIX, sup_coef=SUP_COEF, results=results_json, general_conv10=gen_json, static_breakeven=be,
               sensitivity=sens, sensitivity_time_binding=hi, grid=grid, price_scan=scan, price_scan_strong_elasticity=scan_strong, capacity=cap_tab,
               mixes=mixes, bucket_table=bucket_table, mix_runs=mix_runs,
               gate_thresholds=thr, gate_months=[dict(m=g, ym=ym(g)) for g in gates_m], stop_rules={c: [dict(ym=ym(m), need=n) for m, n in v] for c, v in STOP_RULES.items()},
               review_rules={c: [dict(ym=ym(m), need=n) for m, n in v] for c, v in REVIEW_RULES.items()},
               path_results=path_res, stages=stages, needs=need, prev_ref=prev_ref, time_package=TPK)
    with open(os.path.join(HERE, "C_result.json"), "w", encoding="utf-8") as f:
        json.dump(clean(out), f, ensure_ascii=False, indent=1)

    # ---------------------------------------------------- 表の断片(Markdown)
    md = []
    def add(t=""): md.append(t)
    NONE = "48か月内になし"

    def hdr(cols):
        add("| " + " | ".join(cols) + " |")
        add("|" + "---|" * len(cols))

    add("<!--TABLE:main_Y-->")
    hdr(["シナリオ", "料金案", "1社あたり月額(平均)", "試用開始", "初回課金", "月次黒字になる月(以後ずっと黒字)", "累計黒字になる月", "24か月末の有料(社)", "24か月の追加持ち出しの最大額(売上入金を引いた後)", "同・売上を引かない総支出", "30万円", "月20時間", "24か月末の累計現金", "36か月末の累計現金"])
    for scn in SCEN:
        for pk in PLANS:
            r, sm = res_all[(scn, pk, "Y")]
            add(f"| {scn} | {PLANS[pk]['label']} | {fmt(r['price'])}円 | {sm['launch_ym']} | {sm['first_rev'] or 'なし'} | {sm['monthly_be'] or NONE} | {sm['cum_be_cash'] or NONE} | {sm['P24']:.1f} | {fmt(sm['peak_net_out_24'])}円 | {fmt(sm['gross_out_24'])}円 | {'収まる' if sm['fits_cash_30'] else '超過'} | {'収まる' if sm['fits_time_20'] else '超過'} | {fmt(sm['cum_cash_24'])}円 | {fmt(sm['cum_cash_36'])}円 |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:main_X-->")
    hdr(["シナリオ", "料金案", "月次黒字になる月(以後ずっと黒字)", "累計黒字になる月", "24か月末の有料(社)", "24か月の追加持ち出しの最大額", "同・売上を引かない総支出", "30万円", "24か月末の累計現金", "36か月末の累計現金"])
    for scn in SCEN:
        for pk in PLANS:
            r, sm = res_all[(scn, pk, "X")]
            add(f"| {scn} | {PLANS[pk]['label']} | {sm['monthly_be'] or NONE} | {sm['cum_be_cash'] or NONE} | {sm['P24']:.1f} | {fmt(sm['peak_net_out_24'])}円 | {fmt(sm['gross_out_24'])}円 | {'収まる' if sm['fits_cash_30'] else '超過'} | {fmt(sm['cum_cash_24'])}円 | {fmt(sm['cum_cash_36'])}円 |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:whole-->")
    hdr(["シナリオ×料金案", "インフラの前提", "1年目 事業全体の損益(既存の固定費を含む)", "2年目", "24か月累計", "36か月累計", "事業全体で月次黒字になる月", "事業全体で累計黒字になる月"])
    for scn in SCEN:
        for pk in PLANS:
            for case, lab in (("Y", "Hobby/Free→Pro化"), ("X", "既にPro")):
                r, sm = res_all[(scn, pk, case)]
                add(f"| {scn}×{pk} | {lab} | {fmt(sm['whole_y1'])}円 | {fmt(sm['whole_y2'])}円 | {fmt(sm['cum_whole_24'])}円 | {fmt(sm['cum_whole_36'])}円 | {sm['monthly_be_whole'] or NONE} | {sm['cum_be_whole'] or NONE} |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:general10-->")
    hdr(["シナリオ", "料金案", "24か月末の有料(社)", "月次黒字の月", "累計黒字の月", "24か月の追加持ち出しの最大額", "24か月末の累計現金", "36か月末の累計現金"])
    for scn in SCEN:
        for pk in PLANS:
            r, sm = res_gen[(scn, pk)]
            add(f"| {scn} | {PLANS[pk]['label']} | {sm['P24']:.1f} | {sm['monthly_be'] or NONE} | {sm['cum_be_cash'] or NONE} | {fmt(sm['peak_net_out_24'])}円 | {fmt(sm['cum_cash_24'])}円 | {fmt(sm['cum_cash_36'])}円 |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:static_be-->")
    hdr(["シナリオ/料金案", "1社の月額(平均)", "1社あたりの限界利益", "追加の固定的な月の費用 Y(Pro化+保険の月割)", "同 X(既にPro)", "月次黒字に要る有料社数 Y", "同 X", "事業全体(既存の固定費を含む)で月次黒字 Y", "同 X"])
    for k, v in be.items():
        add(f"| {k} | {fmt(v['price'])}円 | {fmt(v['contrib'])}円 | {fmt(v['fixed_Y'])}円 | {fmt(v['fixed_X'])}円 | {v['n_month_Y']:.2f}社 | {v['n_month_X']:.2f}社 | {v['n_month_whole_Y']:.2f}社 | {v['n_month_whole_X']:.2f}社 |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:capacity-->")
    hdr(["固定の保守・営業・事務(h/月)", "サポート0.5h/社", "1.0h/社", "1.5h/社", "2.0h/社"])
    for row in cap_tab:
        add(f"| {row['fixed']}h | {row['0.5']:.1f}社 | {row['1.0']:.1f}社 | {row['1.5']:.1f}社 | {row['2.0']:.1f}社 |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:sens-->")
    for blk in sens:
        add(f"**{blk['name']}**（基本×定額4,980円×Pro化が必要、で1項目ずつ変更）")
        add()
        hdr(["値", "試用開始", "24か月末の有料(社)", "24か月の追加持ち出しの最大額", "24か月末の累計現金", "36か月末の累計現金", "月次黒字の月", "累計黒字の月", "24か月目の月次の経常損益(一回費を除く)", "時間超過(h・24か月)"])
        for r in blk["rows"]:
            add(f"| {r['label']} | {r['launch']} | {r['P24']:.1f} | {fmt(r['peak_net'])}円 | {fmt(r['cum24'])}円 | {fmt(r['cum36'])}円 | {r['mb'] or 'なし'} | {r['cumbe'] or 'なし'} | {fmt(r['month24_op'])}円 | {r['overload']:.0f} |")
        add()
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:sens_hi-->")
    for blk in hi:
        add(f"**{blk['name']}**（試用の供給を月2社・声かけ10社に増やした条件で、1項目ずつ変更）")
        add()
        hdr(["値", "試用開始", "24か月の試用開始(社)", "24か月末の有料(社)", "24か月の追加持ち出しの最大額", "24か月末の累計現金", "36か月末の累計現金", "月次黒字の月", "累計黒字の月", "時間超過(h)"])
        for r in blk["rows"]:
            add(f"| {r['label']} | {r['launch']} | {r['trials']:.1f} | {r['P24']:.1f} | {fmt(r['peak_net'])}円 | {fmt(r['cum24'])}円 | {fmt(r['cum36'])}円 | {r['mb'] or 'なし'} | {r['cumbe'] or 'なし'} | {r['overload']:.0f} |")
        add()
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:grid-->")
    for tag, g in grid.items():
        add(f"**{tag}**（基本の需要・定額4,980円。セルは「24か月末の有料社数 ／ 36か月末の累計現金 ／ 月次黒字になる月」）")
        add()
        hdr(["継続的な試用の供給(社/月) ＼ 一般の転換率"] + [f"{int(c['cg']*100)}%" for c in g[0]["cells"]])
        for row in g:
            add(f"| {row['org']} | " + " | ".join(f"{c['P24']:.1f}社 ／ {fmt(c['cum36'])}円 ／ {c['mb'] or 'なし'}" for c in row["cells"]) + " |")
        add()
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:scan-->")
    hdr(["月額(定額・税別)", "悲観 24か月末の有料", "悲観 24か月末の累計現金", "基本 24か月末の有料", "基本 24か月末の累計現金", "基本 36か月末の累計現金", "基本 月次黒字の月", "基本 累計黒字の月", "楽観 24か月末の有料", "楽観 24か月末の累計現金", "楽観 累計黒字の月"])
    for r in scan:
        add(f"| {r['price']:,}円 | {r['悲観']['P24']:.1f} | {fmt(r['悲観']['cum24'])}円 | {r['基本']['P24']:.1f} | {fmt(r['基本']['cum24'])}円 | {fmt(r['基本']['cum36'])}円 | {r['基本']['mb'] or 'なし'} | {r['基本']['cumbe'] or 'なし'} | {r['楽観']['P24']:.1f} | {fmt(r['楽観']['cum24'])}円 | {r['楽観']['cumbe'] or 'なし'} |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:scan_strong-->")
    hdr(["月額(定額・税別)", "基本 24か月末の有料(弾力性が強い仮定)", "24か月末の累計現金", "36か月末の累計現金", "月次黒字の月"])
    for r in scan_strong:
        add(f"| {r['price']:,}円 | {r['P24']:.1f} | {fmt(r['cum24'])}円 | {fmt(r['cum36'])}円 | {r['mb'] or 'なし'} |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:buckets-->")
    hdr(["規模(アカウント数)", "分布(基準)", "サポート時間の係数(仮定)", "定額: 月額 / サポート1hあたり", "2段: 月額 / サポート1hあたり", "3段: 月額 / サポート1hあたり"])
    for i, (b, w) in enumerate(SIZE_MIX):
        cells = []
        for pk in ("定額", "段階2", "段階3"):
            bt = bucket_table[pk][i]
            cells.append(f"{fmt(bt['price'])}円 / {fmt(bt['per_sup_h'])}円")
        add(f"| {b} | {int(w*100)}% | {SUP_COEF[i]} | " + " | ".join(cells) + " |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:mixes-->")
    hdr(["顧客の規模構成", "定額 平均月額", "2段 平均月額", "3段 平均月額", "定額 サポート1hあたり", "2段", "3段", "基本×Pro化 24か月末の累計現金(定額/2段/3段)"])
    for name, m in mixes.items():
        pr = m["plans"]
        c24 = " / ".join(fmt(mix_runs[f"{name}/{pk}"]["cum24"]) for pk in ("定額", "段階2", "段階3"))
        add(f"| {name} | {fmt(pr['定額']['avg'])}円 | {fmt(pr['段階2']['avg'])}円 | {fmt(pr['段階3']['avg'])}円 | {fmt(pr['定額']['per_sup_h'])}円 | {fmt(pr['段階2']['per_sup_h'])}円 | {fmt(pr['段階3']['per_sup_h'])}円 | {c24}円 |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:gates-->")
    for pk in PLANS:
        for case in ("Y", "X"):
            add(f"**{PLANS[pk]['label']} ／ {'Pro化が必要(Y)' if case == 'Y' else '既にPro(X)'}**")
            add()
            hdr(["判定月", "月次黒字に要る有料社数", "30万円を守る(36か月内の底が−30万円以上)", "30万円を守る(48か月内)", "36か月末までに累計回収", "48か月末までに累計回収"])
            for g in thr[pk][case]:
                def nn(v): return str(v) if v is not None else "30社超"
                add(f"| {g['ym']} | {nn(g['n_month'])} | {nn(g['n_cap36'])} | {nn(g['n_cap48'])} | {nn(g['n_cum36'])} | {nn(g['n_cum48'])} |")
            add()
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:stages-->")
    hdr(["シナリオ", "インフラ", "試用開始", "①試用開始の前月末まで(弁護士の初版+Pro化1か月)", "②8週間の試用が終わる月末まで", "③有料開始を決めた月(規約確認+税理士+保険)で足す額", "③後の累計", "④有料2社以上で商標を足す額", "④後の累計", "Pro化の年額(Yのみ)"])
    for scn in SCEN:
        for case in ("Y", "X"):
            v = stages[scn][case]
            add(f"| {scn} | {'Pro化が必要' if case == 'Y' else '既にPro'} | {v['launch']} | {fmt(v['stage1'])}円 | {fmt(v['stage2'])}円 | {fmt(v['go'])}円 | {fmt(v['stage3'])}円 | {fmt(v['tm'])}円 | {fmt(v['stage4'])}円 | {fmt(v['pro_year'])}円 |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:rules-->")
    hdr(["インフラ", "判定月", "止める基準(下回れば事業を止める)", "見直し基準(下回れば新規試用を止めて縮小運転)"])
    for c in ("Y", "X"):
        rv = dict(REVIEW_RULES[c])
        for m, n in STOP_RULES[c]:
            add(f"| {'Pro化が必要(Y)' if c == 'Y' else '既にPro(X)'} | {ym(m)} | 有料{n}社以上 | {('有料' + str(rv[m]) + '社以上') if m in rv else '-(初回は継続希望の社数で判定)'} |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:paths-->")
    hdr(["インフラ", "有料社数の経路(基本×定額)", "ルール", "止めた月", "止めるまでの総支出", "24か月の追加持ち出しの最大額", "48か月内の最大額", "24か月末の累計現金", "36か月末の累計現金", "累計黒字の月", "30万円を超える月"])
    for k, v in path_res.items():
        case, pname, tag = k.split("/")
        add(f"| {'Pro化が必要' if case == 'Y' else '既にPro'} | {pname} | {tag} | {v['stopped'] or '止まらない'} | {fmt(v['gross_to_stop']) + '円' if v['gross_to_stop'] is not None else '-'} | {fmt(v['peak24'])}円 | {fmt(v['peak48'])}円 | {fmt(v['cum24'])}円 | {fmt(v['cum36'])}円 | {v['cumbe'] or 'なし'} | {v['over300'] or 'なし'} |")
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:monthly_base-->")
    for case in ("Y", "X"):
        r = res_all[("基本", "定額", case)][0]
        add(f"【基本×定額 月4,980円×{'Pro化が必要(Y)' if case == 'Y' else '既にPro(X)'}】月次（円。有料P・試用中は期待値の社数）")
        add()
        hdr(["月", "段階", "試用開始(知人)", "試用開始(一般)", "試用中", "有料P", "売上", "経常費", "一回費", "保険の購入", "営業利益", "入金", "累計現金", "投入h"])
        for x in r["rows"][:REP]:
            add(f"| {x['ym']} | {x['phase']} | {x['A_pool']:.2f} | {x['A_gen']:.2f} | {x['trial']:.2f} | {x['P']:.2f} | {fmt(x['rev'])} | {fmt(x['recurring'])} | {fmt(x['one'])} | {fmt(x['ins_cash'])} | {fmt(x['op'])} | {fmt(x['cash_in'])} | {fmt(x['cum_cash'])} | {x['hours']:.1f} |")
        add()
    add("<!--/TABLE-->")
    add()
    add("<!--TABLE:needs-->")
    hdr(["目標の有料社数", "転換率10%なら必要な試用社数", "15%", "20%", "30%", "40%"])
    for n in (2, 3, 4, 6, 8):
        d = need["trials_for_paid"][str(n)]
        add(f"| {n}社 | {d['0.1']:.0f}社 | {d['0.15']:.0f}社 | {d['0.2']:.0f}社 | {d['0.3']:.1f}社 | {d['0.4']:.1f}社 |")
    add("<!--/TABLE-->")
    with open(os.path.join(HERE, "C_tables.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(md))

    # ---------------------------------------------------- 検算
    for key, (r, sm) in res_all.items():
        rows = r["rows"]
        assert abs(sum(x["cash_net"] for x in rows) - rows[-1]["cum_cash"]) < 1e-6
        assert abs(rows[-1]["cum_gross"] - sum(x["cash_out"] for x in rows)) < 1e-6
        for x in rows:
            assert abs(x["op"] - (x["rev"] * (1 - SCEN[key[0]]["baddebt"]) - x["recurring"] - x["one"])) < 1e-6
            assert x["P"] >= -1e-9 and x["trial"] >= -1e-9
            assert x["hours"] <= H + 1e-6 or x["overload"] > 0, (key, x["ym"], x["hours"])
    # 静的な損益分岐 = 動的モデルの定常値の一致確認(基本×定額×X: P=1とP=0で月次の経常損益が符号反転する)
    assert abs(be["基本/定額"]["n_month_X"] - fixed_recurring("基本", "X") / contrib("基本", 4980)) < 1e-9
    print("検算OK（累計現金=月次現金の合計、営業利益=売上-経常費-一回費、時間は月20h以内または超過として記録）")
    for key, (r, sm) in res_all.items():
        print(key, "L", sm["launch_ym"], "P24 %.2f" % sm["P24"], "peak24 %.0f" % sm["peak_net_out_24"], "cum24 %.0f" % sm["cum_cash_24"], "cum36 %.0f" % sm["cum_cash_36"],
              "MB", sm["monthly_be"], "CB", sm["cum_be_cash"], "ovl %.1f" % sm["overload24"], "gross24 %.0f" % sm["gross_out_24"])


if __name__ == "__main__":
    main()
