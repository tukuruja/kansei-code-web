#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
D1_forecast_model.py  予定ツクルンジャー 24か月 収益予測モデル（2026-11-04・Claude Code 収益予測担当）
再現:  python3 -I D1_forecast_model.py     標準ライブラリのみ・乱数なし・外部通信なし
入力(同じフォルダ): B1_コストモデル.py(原価関数 monthly) / B3_result.json(人間時間) / C1_plan_model.py(プラン・価格・人間時間関数)
出力: D1_result.json（同じフォルダ）と、標準出力に主要な数字

モデルの骨格（月次・2026-11 を m=1 とする。24か月=2028-10、参考で36か月=2029-10まで計算）
  1. 本人の時間（cap: 平日のみ40h / 毎日60h）から、毎月の固定業務→既存客の対応→（導入・試用・整備）の順に使い、残りが社数の天井。
  2. 整備(H1=試用を始められるまで / H2=請求できるようになるまで)は、固定業務を引いた残りの時間で進む。H1完了の翌月に試用開始。
  3. 試用→(2か月後)→有料。請求の準備(H2)が済むまでは有料化を待たせる。試用の受入は、時間で切る(H2前は月2社のベータ枠)。
  4. 原価は B1 の monthly(N) をそのまま使う（N=有料+試用中の会社数）。Vercel Pro・Supabase Pro 以上の有料前提。
  5. 売上は C1 の段階プラン(スタート/標準/プラス、先行10社は24か月固定)。年払い30%、決済手数料はプラス別。
全ての置き(仮定)は assumptions と各関数の定数に明示。区分: 公式=A2確認 / 推計=計算 / 仮定=根拠を述べた置き / 不明
"""
import copy
import importlib.util
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, fname):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, fname))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


b1 = _load("b1", "B1_コストモデル.py")
c1 = _load("c1", "C1_plan_model.py")
b3 = json.load(open(os.path.join(HERE, "B3_result.json"), encoding="utf-8"))
FX0 = 157.80  # 円/ドル（A2 §0。三菱UFJ公示相場の中値）
SC = ["悲観", "基本", "楽観"]
HORIZON = 36   # 計算は36か月、報告は24か月が主
REPORT = 24

# ---------------------------------------------------------------- 定数（仮定は全て【仮定】）
FUNNEL = c1.FUNNEL           # A4 §5-2: 試用開始/月・転換率・年間解約率（悲観/基本/楽観）
MIX = c1.MIX                 # C1: スタート/標準/プラス の新規構成比
PLANS = c1.PLANS
PLUS_MAX = c1.PLUS_MAX_COMPANIES   # 8社
ANNUAL_SHARE = c1.ANNUAL_SHARE     # 年払い比率 30%
LAG = 2                      # 試用8週間 → 有料化は2か月後
MULT_T = (1.5, 1.0, 0.6)     # B3 §5-1: 新規対応の倍率（悲観/基本/楽観）
SETUP_MULT = (1.4, 1.0, 0.7)  # B3 §4-8: 実装工数の悲観/楽観倍率
A_PRE = (12.0, 8.0, 5.0)     # 公開前の固定保守(h/月)。前回は6h（月20h計画）。直近ストア提出が6日で3回(事実メモ)のため基本8h【仮定】
BETA_CAP = 2.0               # 請求の準備(H2)前の試用受入の上限(社/月)。前回計画「月2社まで」を継承【仮定】
H2_SHARE = 0.5               # H2前、導入後の残り時間のうち整備(H2)に回す割合【仮定】
TRIAL_WEIGHT = 0.5          # 試用中の会社を原価計算で何社分に数えるか（利用は本稼働より少ない）【仮定】
HOLD_LOSS = 0.10             # 請求準備待ちで待たされる間に離脱する割合/月【仮定】
RAMP_N = 5.0                 # 固定業務が満額(a)になる会社数【仮定】
SLOTS = 10                   # 先行価格枠
WAGES = {"0円": 0, "最低賃金並み1,177円/h": 1177, "労務単価3,229円/h": 3229, "外注単価5,000円/h": 5000}

# 整備の内訳（本人の拘束時間 h, 基本）【仮定】。出典: 前回(11-03)の最小整備54h、B3 §4-8 の本人拘束36h(重複8hを引く)、B2 §7 のブロッカー
SETUP_ITEMS = [
    # (フェーズ, 項目, 時間h, 根拠)
    ("H1", "前回の最小整備（実機比較3・見積取得3・通し確認6・書出し復元手順6・導入手順/動画/サンプル12・規約同意書8・自己点検6・声かけ5・運営手順4、前回54h）", 54, "2026-11-03 見直し計画 5-1"),
    ("H1", "AIサポート（B3 §4-8: 本人拘束36h。前回の手順書・規約と重なる8hを引く）", 28, "B3。重複は未確認のため8hは仮定"),
    ("H1", "距離計算の出発地・燃料・燃費の会社別設定／プラン別の月回数上限の仕様確認と実機検証", 8, "B2 §7 #2。仮定"),
    ("H2", "課金・請求書（Web料金ページ・カード/請求書・年払い・解約・適格請求書・プラン別上限）", 14, "B2 #6・C1 §5。仮定"),
    ("H2", "有料条項の規約（料金・解約・返金・データ返却・責任上限）と弁護士とのやり取り", 8, "B2 #5,#9,#12。仮定"),
    ("H2", "会社作成の入口（自己登録）・体験モード・サンプルデータ", 16, "B2 #1。仮定"),
    ("H2", "CSV一括追加（現場・作業員）・データ移行の入口", 10, "B2 #3。仮定"),
    ("H2", "役割・権限の統一と確認", 8, "B2 #4。仮定"),
    ("H2", "アカウント削除・退会・全データ書き出し（ストア審査で必須）", 8, "B2 #12・前回F8。仮定"),
    ("H2", "実機（iPhone・Android）の通し検証・ストア提出", 10, "B2 #10。仮定"),
]
H1_BASE = sum(x[2] for x in SETUP_ITEMS if x[0] == "H1")
H2_BASE = sum(x[2] for x in SETUP_ITEMS if x[0] == "H2")

# ---------------------------------------------------------------- B3: AI完結率を動かしたときの人間のサポート時間
CATS = b3["categories"]
MIN_MULT = b3["_meta"]["min_mult"]


def support_h(sc, delta=0.0):
    tot = 0.0
    for c in CATS:
        ai = c["ai"][sc]
        if ai > 0:
            ai = min(0.99, max(0.0, ai + delta))
        tot += c["tickets"][sc] * (1 - ai) * c["minutes_base"] * MIN_MULT[sc] / 60.0
    return tot


# ---------------------------------------------------------------- パラメータ
def default_params(sc, cap, **kw):
    f = FUNNEL[SC[sc]]
    P = dict(sc=sc, name=SC[sc], cap=float(cap), horizon=HORIZON,
             strategy="staged", slots=SLOTS, price_mult=1.0, conv_mult=1.0, trial_mult=1.0, churn_annual=f["churn"],
             ai_delta=0.0, support_mult=1.0, setup_mult=1.0, fee_override=None, fx=FX0,
             ins_year=None, tax_month=None, searches_mult=1.0, paid_from="launch1", cost_mode="b1",
             beta_cap=BETA_CAP, h2_share=H2_SHARE, sequence="full", trial_weight=TRIAL_WEIGHT, plans=["start", "std", "plus"], mix=dict(MIX[SC[sc]]),
             H1=H1_BASE * SETUP_MULT[sc], H2=H2_BASE * SETUP_MULT[sc], a_pre=A_PRE[sc], a_full=b3["fixed_a_total"][sc],
             streams=[dict(fn=(lambda k, r=f["trial"]: r * (0.5 if k <= 6 else 1.0)), conv=f["rate"])],
             trial_h=1.0 * MULT_T[sc], ob={"start": 0.75 * MULT_T[sc], "std": 1.5 * MULT_T[sc], "plus": 3.0 * MULT_T[sc]},
             run=None, annual_share=ANNUAL_SHARE, onetime_legal=None, vuln_override=None, label="", extra_monthly=0.0, defer_until_paying=False, legal_total=None)
    P.update(kw)
    return P


def plan_run_hours(P):
    """既存1社あたりの毎月の人間時間（サポート＋社数比例の固定業務b＋プラスの立会い）"""
    if P.get("run") is not None:
        return P["run"]
    sc = P["sc"]
    base0 = support_h(sc, 0.0)
    f = support_h(sc, P["ai_delta"]) / base0 if base0 else 1.0
    out = {}
    for k in ("start", "std", "plus"):
        h = c1.human_h(k, sc)
        out[k] = h["support"] * f * P["support_mult"] + h["b"] + h["extra"]
    return out


def price_table(P):
    pm = P["price_mult"]
    tab = {}
    for k in P["plans"]:
        L, R = PLANS[k]["launch"] * pm, PLANS[k]["regular"] * pm
        eff = 1 - P["annual_share"] * PLANS[k]["disc"]
        fee = PLANS[k]["fee"] if P["fee_override"] is None else P["fee_override"]
        if P["strategy"] == "launch":
            R = L
        elif P["strategy"] == "regular":
            L = R
        tab[k] = dict(L=L, R=R, eff=eff, fee=fee)
    return tab


def b1_scn(P):
    s = copy.deepcopy(b1.SCEN[SC[P["sc"]]])
    # 距離計算の月回数は、プラン別の上限(30/100/200)の構成比平均で頭打ち（C1 設計）
    cap_avg = sum(P["mix"].get(k, 0) * PLANS[k]["maps"] for k in ("start", "std", "plus"))
    s["searches_per_co"] = min(s["searches_per_co"], cap_avg) * P["searches_mult"]
    s["daily_cap_per_co"] = 1000   # 日次上限は searches_per_co 側で制御
    if P["ins_year"] is not None:
        s["ins_year_jpy"] = P["ins_year"]
    if P["tax_month"] is not None:
        s["tax_month_jpy"] = P["tax_month"]
    s["ins_step"] = s["ins_step"]
    return s


# ---------------------------------------------------------------- 本体
def run(P):
    H = P["horizon"]
    sc = P["sc"]
    cap = P["cap"]
    plans = P["plans"]
    mix = {k: P["mix"].get(k, 0.0) for k in plans}
    zs = sum(mix.values()) or 1.0
    mix = {k: v / zs for k, v in mix.items()}
    runh = plan_run_hours(P)
    ob = P["ob"]
    pt = price_table(P)
    mch = 1 - (1 - P["churn_annual"]) ** (1 / 12.0)
    rem1, rem2 = P["H1"] * P["setup_mult"], P["H2"] * P["setup_mult"]
    n = {k: {"L": 0.0, "R": 0.0} for k in plans}
    tot = lambda k: n[k]["L"] + n[k]["R"]
    acc = {}              # 月 -> 受け入れた試用社数
    conv_due = {}         # 月 -> その月に転換する見込み社数
    held = 0.0
    acquired_L = 0.0
    trial_start = None
    billing_ready_m = None if rem2 > 0 else 0
    rows = []
    for m in range(1, H + 1):
        for k in n:
            for c in ("L", "R"):
                n[k][c] *= (1 - mch)
        launched = trial_start is not None and m >= trial_start
        paying = sum(tot(k) for k in n)
        pend_prev = acc.get(m - 1, 0.0)  # 前月に始めた試用（今月も試用中）
        n_act = paying + pend_prev + held
        if launched:
            ramp = min(1.0, max(0.2, n_act / RAMP_N))
            a_t = P["a_pre"] + (P["a_full"] - P["a_pre"]) * ramp
        else:
            a_t = P["a_pre"]
        avail = cap - a_t
        h_setup = h_onb = h_trial = 0.0
        rec = 0.0
        accepted = 0.0
        converts = 0.0
        if not launched:
            use = max(0.0, avail)
            p1 = min(rem1, use)
            rem1 -= p1
            h_setup += p1
            spill = use - p1
            if rem1 <= 1e-9:
                p2 = min(rem2, spill)
                rem2 -= p2
                h_setup += p2
                if P["sequence"] == "staged" or rem2 <= 1e-9:
                    trial_start = m + 1
                if rem2 <= 1e-9 and billing_ready_m is None:
                    billing_ready_m = m + 1
            rec = 0.0
            hours_over = max(0.0, -avail)
        else:
            rec = sum(tot(k) * runh[k] for k in n)
            avail2 = avail - rec
            hours_over = max(0.0, -avail2)
            # 転換
            held *= (1 - HOLD_LOSS)
            elig = conv_due.pop(m, 0.0)
            ready = billing_ready_m is not None and m >= billing_ready_m
            if ready:
                want = elig + held
                held = 0.0
            else:
                held += elig
                want = 0.0
            avg_ob = sum(mix[k] * ob[k] for k in plans)
            need = want * avg_ob
            fac = 1.0 if need <= 1e-12 else max(0.0, min(1.0, avail2 / need))
            converts = want * fac
            held += want - converts
            h_onb = converts * avg_ob
            avail3 = avail2 - h_onb
            # 整備(H2)
            if not ready and rem2 > 1e-9:
                p2 = min(rem2, max(0.0, avail3) * P["h2_share"])
                rem2 -= p2
                h_setup += p2
                avail3 -= p2
                if rem2 <= 1e-9:
                    billing_ready_m = m + 1
            # 試用の受入
            k_since = m - trial_start + 1
            dem = sum(s["fn"](k_since) for s in P["streams"]) * P["trial_mult"]
            if not ready:
                dem = min(dem, P["beta_cap"])
            accepted = min(dem, max(0.0, avail3) / P["trial_h"]) if P["trial_h"] > 0 else dem
            h_trial = accepted * P["trial_h"]
            acc[m] = accepted
            if dem > 0 and accepted > 0:
                sf = sum(s_["fn"](k_since) for s_ in P["streams"])
                wconv = sum(s_["fn"](k_since) * s_["conv"] for s_ in P["streams"]) / sf
                exp_conv = accepted * wconv * P["conv_mult"]
                conv_due[m + LAG] = conv_due.get(m + LAG, 0.0) + exp_conv
            # 新規の有料をプラン配分
            want_p = {k: converts * mix[k] for k in plans}
            if "plus" in want_p:
                room = max(0.0, PLUS_MAX - tot("plus"))
                if want_p["plus"] > room:
                    if "std" in want_p:
                        want_p["std"] += want_p["plus"] - room
                    want_p["plus"] = room
            for k in plans:
                add = want_p[k]
                if P["strategy"] in ("staged",):
                    roomL = max(0.0, P["slots"] - acquired_L)
                    addL = min(add, roomL)
                    acquired_L += addL
                    n[k]["L"] += addL
                    n[k]["R"] += add - addL
                else:
                    n[k]["R"] += add
        paying = sum(tot(k) for k in n)
        rev = sum(n[k][c] * pt[k][c] * pt[k]["eff"] for k in n for c in ("L", "R"))
        fee = sum(n[k][c] * pt[k][c] * pt[k]["eff"] * pt[k]["fee"] for k in n for c in ("L", "R"))
        hours = a_t + rec + h_onb + h_trial + h_setup
        pending_now = acc.get(m, 0.0) + acc.get(m - 1, 0.0)
        rows.append(dict(m=m, launched=launched, paying=paying, by_plan={k: tot(k) for k in n}, pend=pending_now, held=held,
                         rev=rev, fee=fee, converts=converts, accepted=accepted,
                         h_fixed=a_t, h_rec=rec, h_onb=h_onb, h_trial=h_trial, h_setup=h_setup, hours=hours,
                         h_over=hours_over, rem1=rem1, rem2=rem2))
    return rows, trial_start, billing_ready_m


# ---------------------------------------------------------------- 原価・損益
INFRA = ["Vercel Pro 基本料(席)", "Supabase Pro 基本料", "Supabase コンピュート差額", "Supabase PITR 7日"]
OTHER_FIX = ["ドメイン(月割)", "Apple Developer(月割)", "Google Play 登録(36か月割)", "問合せ用メールボックス",
             "天気API Open-Meteo 商用", "稼働・エラー監視", "ヘルプデスク道具", "外部バックアップ保管", "税理士・会計の増分"]
EXISTING = ["ドメイン(月割)", "Apple Developer(月割)", "Google Play 登録(36か月割)"]
INS = "保険(年額の月割)"
AI = ["サポートAI 運用(固定)", "サポートAI 問合せ分"]


def finance(P, rows, trial_start):
    b1.FX = P["fx"]
    s = b1_scn(P)
    prev_vuln = False
    legal_m = max(1, (trial_start or 10 ** 6) - 1)
    if P["paid_from"] == "now":
        paid_start = 1
    elif P["paid_from"] == "trial":
        paid_start = trial_start or 10 ** 6
    else:
        paid_start = max(1, (trial_start or 10 ** 6) - 1)
    out = []
    cum = 0.0
    cumexp = 0.0
    n_step = 0
    seen_paying = False
    for r in rows:
        m = r["m"]
        w = P["trial_weight"]
        N = int(round(r["paying"] + w * r["pend"] + r["held"])) if r["launched"] else 0
        N = max(1, N) if r["launched"] else 0
        n_step = max(n_step, N)   # 構成(Supabaseサイズ・PITR・監視・保険の上積み)は一度上げたら下げない
        ot = 0.0
        d = dict(var=0.0, infra=0.0, other=0.0, ins=0.0, ai=0.0)
        if P["cost_mode"] == "legacy":
            d["other"] = 1622.0   # ドメイン・Apple・Google Play（既存）
            if m >= paid_start:
                d["infra"] = 7101.0
            if r["launched"]:
                d["ins"] = 100000.0 / 12.0
                d["var"] = 129.0 * r["paying"]
            if m == legal_m:
                ot += P["onetime_legal"] if P["onetime_legal"] is not None else 100000.0
        else:
            base1 = b1.monthly(1, s)["lines"]
            if r["launched"]:
                res = b1.monthly(N, s)
                L = res["lines"]
                Ls = b1.monthly(n_step, s)["lines"]
                d["infra"] = sum(Ls[k] for k in INFRA)
                d["other"] = sum(Ls[k] for k in OTHER_FIX)
                d["ins"] = Ls[INS]
                d["ai"] = sum(L[k] for k in AI)
                d["var"] = res["var"] - L[AI[1]]
                if r["paying"] >= 0.5:
                    seen_paying = True
                if P["defer_until_paying"] and not seen_paying:
                    d["ins"] = 0.0
                    d["other"] -= Ls["税理士・会計の増分"]
            else:
                d["other"] = sum(base1[k] for k in EXISTING)
                if m >= paid_start:
                    d["infra"] = sum(base1[k] for k in INFRA[:3])
                    d["other"] += base1["外部バックアップ保管"]
            ot_cfg = s["onetime"]
            if m == legal_m:
                ot += (P["legal_total"] if P["legal_total"] is not None else ot_cfg["legal"] + ot_cfg["tm"])
            if (not prev_vuln) and ot_cfg["vuln_from"] is not None and N >= ot_cfg["vuln_from"]:
                ot += ot_cfg["vuln"]
                prev_vuln = True
        d["other"] += P["extra_monthly"]
        gross = r["rev"] - d["var"] - d["ai"] - r["fee"]
        op = gross - d["infra"] - d["other"] - d["ins"] - ot
        exp = d["var"] + d["ai"] + r["fee"] + d["infra"] + d["other"] + d["ins"] + ot
        cum += op
        cumexp += exp
        out.append(dict(r, N_cost=N, var_cost=d["var"], infra=d["infra"], other_fixed=d["other"], insurance=d["ins"],
                        ai_cost=d["ai"], one_time=ot, gross=gross, op=op, cum=cum, exp=exp, cumexp=cumexp))
    b1.FX = FX0
    return out


def ym(m):
    idx = 10 + m - 1
    return f"{2026 + idx // 12}-{idx % 12 + 1:02d}"


def summarize(P, rows, trial_start, billing_ready_m, H=REPORT):
    R = rows[:H]
    S = lambda a, b, key: sum(x[key] for x in rows[a:b])
    out = dict(trial_start=ym(trial_start) if trial_start and trial_start <= 60 else None,
               billing_ready=ym(billing_ready_m) if billing_ready_m and billing_ready_m > 0 else (None if billing_ready_m is None else "試用開始と同時"))
    out["paying"] = {f"m{k}": round(rows[k - 1]["paying"], 1) for k in (6, 12, 18, 24, 36)}
    out["by_plan_m24"] = {k: round(v, 1) for k, v in rows[23]["by_plan"].items()}
    out["mrr_m24"] = round(rows[23]["rev"])
    for lab, (a, b) in dict(y1=(0, 12), y2=(12, 24), y3=(24, 36)).items():
        d = dict(rev=S(a, b, "rev"), var=S(a, b, "var_cost"), infra=S(a, b, "infra"), other=S(a, b, "other_fixed"),
                 ins=S(a, b, "insurance"), ai=S(a, b, "ai_cost"), fee=S(a, b, "fee"), one=S(a, b, "one_time"),
                 gross=S(a, b, "gross"), op=S(a, b, "op"), hours=S(a, b, "hours"), exp=S(a, b, "exp"))
        d["labor"] = {lab2: d["op"] - d["hours"] * w for lab2, w in WAGES.items()}
        d["op_per_hour"] = d["op"] / d["hours"] if d["hours"] else None
        out[lab] = {k: (round(v) if not isinstance(v, dict) and v is not None else v) for k, v in d.items()}
        out[lab]["labor"] = {k: round(v) for k, v in d["labor"].items()}
    out["cum24"] = round(rows[23]["cum"])
    out["cum12"] = round(rows[11]["cum"])
    out["cum36"] = round(rows[35]["cum"])
    cum24 = [x["cum"] for x in rows[:24]]
    trough = min(cum24)
    tm = cum24.index(trough) + 1
    out["trough"] = round(trough)
    out["trough_month"] = ym(tm)
    out["cumexp_at_trough"] = round(rows[tm - 1]["cumexp"])
    out["cumexp12"] = round(rows[11]["cumexp"])
    out["cumexp24"] = round(rows[23]["cumexp"])
    # 月次黒字: 最初の黒字月と、以後ずっと黒字になる最初の月（36か月内で判定）
    first = next((x["m"] for x in rows if x["op"] > 0 and x["launched"]), None)
    sustained = None
    for i in range(len(rows)):
        if rows[i]["launched"] and all(y["op"] > 0 for y in rows[i:]):
            sustained = rows[i]["m"]
            break
    out["first_positive"] = ym(first) if first else None
    out["sustained_positive"] = ym(sustained) if sustained else None
    out["sustained_positive_m"] = sustained
    cb = next((x["m"] for x in rows if x["m"] > tm and x["cum"] >= 0), None)
    out["cum_breakeven"] = ym(cb) if cb else None
    out["op_m24"] = round(rows[23]["op"])
    out["op_m36"] = round(rows[35]["op"])
    out["hours_m24"] = round(rows[23]["hours"], 1)
    out["util_m24"] = round(rows[23]["hours"] / P["cap"], 3)
    out["over_months"] = sum(1 for x in rows[:24] if x["h_over"] > 0.01)
    return out


def _sim_core(P):
    rows, ts, br = run(P)
    rows = finance(P, rows, ts)
    return rows, ts, br, summarize(P, rows, ts, br)


def compact_rows(rows, H=36):
    keep = ["m", "paying", "pend", "rev", "var_cost", "infra", "other_fixed", "insurance", "ai_cost", "fee", "one_time", "gross", "op", "cum",
            "h_fixed", "h_rec", "h_onb", "h_trial", "h_setup", "hours", "N_cost"]
    out = []
    for x in rows[:H]:
        d = {k: (round(x[k], 1) if isinstance(x[k], float) else x[k]) for k in keep}
        d["ym"] = ym(x["m"])
        d["launched"] = x["launched"]
        d["by_plan"] = {k: round(v, 2) for k, v in x["by_plan"].items()}
        out.append(d)
    return out


# ---------------------------------------------------------------- 定常状態: N社のときの月次損益
def steady(N, scn, price="launch", plan_mix=None):
    sc = SC.index(scn)
    P = default_params(sc, 40)
    mix = plan_mix or MIX[scn]
    s = b1_scn(P)
    pt = price_table(dict(P, strategy="launch" if price == "launch" else "regular"))
    if price == "staged":
        nL = min(N, SLOTS)
        nR = N - nL
    elif price == "launch":
        nL, nR = N, 0
    else:
        nL, nR = 0, N
    pt2 = price_table(P)    # 段階(L,R 別)
    rev = fee = 0.0
    for k in ("start", "std", "plus"):
        rev += mix[k] * (nL * pt2[k]["L"] + nR * pt2[k]["R"]) * pt2[k]["eff"]
        fee += mix[k] * (nL * pt2[k]["L"] + nR * pt2[k]["R"]) * pt2[k]["eff"] * pt2[k]["fee"]
    b1.FX = FX0
    res = b1.monthly(N, s)
    cost = res["fixed"] + res["var"]
    op = rev - fee - cost
    runh = plan_run_hours(P)
    ch = 1 - (1 - FUNNEL[scn]["churn"]) ** (1 / 12.0)
    avg_ob = sum(mix[k] * P["ob"][k] for k in mix)
    hrs = P["a_full"] + N * sum(mix[k] * runh[k] for k in mix) + N * ch * (avg_ob + P["trial_h"] / FUNNEL[scn]["rate"])
    return dict(N=N, rev=rev, fee=fee, cost=cost, op=op, hours=hrs, one_time_month=res["one_time_month"],
                size=res["size"], pitr=res["pitr"])


def breakeven_N(scn, price):
    for N in range(1, 400):
        if steady(N, scn, price)["op"] >= 0:
            return N
    return None


def ceiling_N(scn, cap):
    last = 0
    for N in range(1, 400):
        if steady(N, scn, "regular")["hours"] <= cap:
            last = N
        else:
            break
    return last


# ---------------------------------------------------------------- 前回(11-03)条件の再現と段階的な置換
def legacy_params(cap=20.0):
    legacy_streams = [
        dict(fn=(lambda k: {1: 2.0, 2: 2.0, 3: 2.0}.get(k, 0.0)), conv=0.20),   # 声かけ6社(知人20%)を3か月に分けて
        dict(fn=(lambda k: 0.5), conv=0.10),                                     # 継続の供給 月0.5社(一般10%)
    ]
    P = default_params(1, cap, plans=["std"], mix={"std": 1.0}, strategy="flat", cost_mode="legacy", paid_from="trial",
                       H1=54.0, H2=0.0, a_pre=6.0, a_full=12.0, churn_annual=0.03, streams=legacy_streams, beta_cap=99.0,
                       run={"std": 1.0}, trial_h=5.0, ob={"std": 0.0}, annual_share=0.0, fee_override=0.0, onetime_legal=100000.0)
    # 4,980円一律（先行/通常の区別なし）
    return P


def bridge():
    steps = []
    # S1 前回前提の再現（flat 4,980円）
    P = legacy_params(20.0)
    P["label"] = "S1 前回(11-03)の前提を本モデルで再現（月20h・4,980円一律・整備54h・追加費用のみの旧原価・需要=声かけ6社+月0.5社）"
    steps.append(P)
    # S2 原価をB1(全コスト)に
    P2 = copy.deepcopy(P)
    P2.update(cost_mode="b1", label="S2 + 原価を B1 に置換（Vercel/Supabase有料・保険・税理士・天気API・監視・AI運用・PITR等の全コスト、決済手数料）", fee_override=PLANS["std"]["fee"], paid_from="launch1", onetime_legal=None)
    steps.append(P2)
    # S3 時間 20→40h（人間時間の式は旧のまま）
    P3 = copy.deepcopy(P2)
    P3.update(cap=40.0, label="S3 + 本人の時間を月20h→平日のみ月40h")
    steps.append(P3)
    # S4 AIサポート前提（B3の人間時間）
    P4 = copy.deepcopy(P3)
    d = default_params(1, 40.0, plans=["std"], mix={"std": 1.0})
    P4.update(a_pre=d["a_pre"], a_full=d["a_full"], run=None, trial_h=d["trial_h"], ob=d["ob"],
              label="S4 + 人間時間をB3（AIサポート前提）に置換（固定業務12h→25.3h、1社のサポート1.0h→約0.4h）")
    steps.append(P4)
    # S5 整備 54h → 164h
    P5 = copy.deepcopy(P4)
    P5.update(H1=H1_BASE, H2=H2_BASE, label="S5 + 整備を54h→164h（AIサポート・有料化・自己登録・課金を足す）", onetime_legal=None)
    steps.append(P5)
    # S6 需要 = A4 の漏斗
    P6 = copy.deepcopy(P5)
    f = FUNNEL["基本"]
    P6.update(streams=[dict(fn=(lambda k, r=f["trial"]: r * (0.5 if k <= 6 else 1.0)), conv=f["rate"])], churn_annual=f["churn"],
              label="S6 + 需要を A4 の漏斗に（試用開始 月8社・転換20%・年間解約12%）")
    steps.append(P6)
    # S7 段階プラン
    P7 = default_params(1, 40.0)
    P7["label"] = "S7 + 段階プラン（スタート/標準/プラス・先行10社→通常・年払い30%）= 今回の基本"
    steps.append(P7)
    res = []
    for i, p in enumerate(steps):
        rows, ts, br, sm = sim(p)
        res.append(dict(label=p["label"], summary=sm))
    return res


# flat 戦略: 標準のみ・先行/通常とも 4,980円（PLANS を一時的に差し替える）
_orig_std = dict(PLANS["std"])


_sim_inner = _sim_core


def sim(P):  # noqa: F811  flat のときは価格を一時差し替えて計算
    if P["strategy"] == "flat":
        PLANS["std"]["launch"] = 4980
        PLANS["std"]["regular"] = 4980
        try:
            return _sim_inner(P)
        finally:
            PLANS["std"].update(_orig_std)
    return _sim_inner(P)


# ---------------------------------------------------------------- 税（概算）
def tax_view(sm, eff_low=0.21, eff_high=0.33):
    """税引前の年次(y1,y2)から概算税。単独=繰越欠損金で相殺／通算=本業と通算（損失も節税）。実効税率は前回報告と同じ仮定"""
    y1, y2 = sm["y1"]["op"], sm["y2"]["op"]
    lcf = max(0.0, -y1)
    taxable2 = max(0.0, y2 - lcf)
    br = lambda x: min(x, 8_000_000) * eff_low + max(0.0, x - 8_000_000) * eff_high   # 800万円以下は低率・超は高率（実効）
    solo = dict(y1_tax=br(max(0.0, y1)), y2_tax=br(taxable2))
    solo["y1_after"] = y1 - solo["y1_tax"]
    solo["y2_after"] = y2 - solo["y2_tax"]
    cons = dict(y1_tax=(br(y1) if y1 >= 0 else y1 * eff_low), y2_tax=(br(y2) if y2 >= 0 else y2 * eff_low))
    cons["y1_after"] = y1 - cons["y1_tax"]
    cons["y2_after"] = y2 - cons["y2_tax"]
    return dict(solo=solo, consolidated=cons, eff_low=eff_low, eff_high=eff_high)


def consumption_tax(sm):
    """消費税（概算・課税事業者・インボイス登録前提）。売上は税別。課税仕入=費用のうち保険料(非課税)を除く全て。
       本則=10%×(売上-課税仕入)、簡易課税=10%×売上×(1-みなし仕入率)。純額は預り・仮払いの差で、損益には入れない"""
    out = {}
    for y in ("y1", "y2"):
        d = sm[y]
        taxable_purchase = d["var"] + d["infra"] + d["other"] + d["ai"] + d["fee"] + d["one"]
        out[y] = dict(honsoku=0.10 * (d["rev"] - taxable_purchase), kani5=0.10 * d["rev"] * 0.5, kani4=0.10 * d["rev"] * 0.4,
                      taxable_purchase=taxable_purchase)
        out[y] = {k: round(v) for k, v in out[y].items()}
    return out


# ---------------------------------------------------------------- 感度・トルネード
def metric(P):
    rows, ts, br, sm = sim(P)
    return dict(y2_op=sm["y2"]["op"], y1_op=sm["y1"]["op"], cum24=sm["cum24"], trough=sm["trough"],
                paying24=sm["paying"]["m24"], sustained=sm["sustained_positive"], y2_op_per_hour=sm["y2"]["op_per_hour"])


def _mk(cap, kw):
    kw = dict(kw)
    c = kw.pop("cap", cap)
    return default_params(1, c, **kw)


def tornado(cap=40.0):
    base = default_params(1, cap)
    mb = metric(base)
    specs = [
        ("試用→有料の転換率（10% / 30%）", dict(conv_mult=0.5), dict(conv_mult=1.5)),
        ("試用の獲得数（月4社 / 月12社）", dict(trial_mult=0.5), dict(trial_mult=1.5)),
        ("価格（全プラン ×0.8 / ×1.2）", dict(price_mult=0.8), dict(price_mult=1.2)),
        ("年間解約率（24% / 6%）", dict(churn_annual=0.24), dict(churn_annual=0.06)),
        ("AI完結率（-15pt / +15pt）", dict(ai_delta=-0.15), dict(ai_delta=0.15)),
        ("本人の時間（月30h / 月50h）", dict(cap=30.0), dict(cap=50.0)),
        ("整備の工数（×1.5 / ×0.7）", dict(setup_mult=1.5), dict(setup_mult=0.7)),
        ("保険（年30万円 / 年5万円）", dict(ins_year=300000), dict(ins_year=50000)),
        ("税理士の増分（月2万円 / 月3千円）", dict(tax_month=20000), dict(tax_month=3000)),
        ("距離計算の利用（×3 / ×0.3）", dict(searches_mult=3.0), dict(searches_mult=0.3)),
        ("為替（+10% / -10%）", dict(fx=FX0 * 1.1), dict(fx=FX0 * 0.9)),
        ("1社あたりのサポート時間（×1.5 / ×0.5）", dict(support_mult=1.5), dict(support_mult=0.5)),
        ("決済（全社アプリ内課金15% / 現状）", dict(fee_override=0.15), None),
        ("価格戦略（先行価格のみ / 通常価格のみ）", dict(strategy="launch"), dict(strategy="regular")),
        ("Vercel/Supabase を整備期（2026-11）から有料 / 試用の前月から", dict(paid_from="now"), None),
        ("未計上の開発・運用AI契約料（月3万円 / 月1万円。実額は不明）", dict(extra_monthly=30000.0), dict(extra_monthly=10000.0)),
        ("試用の開始方式（H1だけ終えて先行開始 / 整備を全部終えてから=基本）", dict(sequence="staged"), None),
    ]
    rows = []
    for name, lo, hi in specs:
        ml = metric(_mk(cap, lo)) if lo else mb
        mh = metric(_mk(cap, hi)) if hi else mb
        rows.append(dict(name=name, lo=ml, hi=mh, swing_y2=abs(mh["y2_op"] - ml["y2_op"]), swing_trough=abs(mh["trough"] - ml["trough"])))
    rows.sort(key=lambda x: -x["swing_y2"])
    return dict(base=mb, rows=rows)


def grid_conv_price(cap=40.0):
    convs = [0.05, 0.10, 0.15, 0.20, 0.25, 0.30]
    pms = [0.8, 1.0, 1.2, 1.5]
    g = {}
    for c in convs:
        for pm in pms:
            P = default_params(1, cap, conv_mult=c / FUNNEL["基本"]["rate"], price_mult=pm)
            m = metric(P)
            g[f"{c}|{pm}"] = dict(y2_op=m["y2_op"], paying24=m["paying24"])
    return dict(convs=convs, pms=pms, cells=g)


def one_dim(cap=40.0):
    tabs = {}
    tabs["転換率"] = {f"{int(c * 100)}%": metric(default_params(1, cap, conv_mult=c / 0.20)) for c in (0.05, 0.10, 0.15, 0.20, 0.25, 0.30)}
    tabs["価格倍率"] = {f"x{p}": metric(default_params(1, cap, price_mult=p)) for p in (0.7, 0.8, 0.9, 1.0, 1.2, 1.5)}
    tabs["AI完結率の増減(pt)"] = {f"{int(d * 100):+d}pt": metric(default_params(1, cap, ai_delta=d)) for d in (-0.30, -0.15, 0.0, 0.15, 0.30)}
    tabs["年間解約率"] = {f"{int(c * 100)}%": metric(default_params(1, cap, churn_annual=c)) for c in (0.04, 0.06, 0.12, 0.18, 0.24, 0.36)}
    return tabs


def measures(cap=40.0):
    """持ち出しを30万円に収める対策案（基本）"""
    out = {}
    cases = {
        "基本（そのまま）": {},
        "保険と税理士増分を最初の有料まで見送る": dict(defer_until_paying=True),
        "法務+商標を6万円に圧縮（規約と同意書のみ）": dict(legal_total=60000.0),
        "上の2つ＋価格は通常価格のみ": dict(defer_until_paying=True, legal_total=60000.0, strategy="regular"),
        "上の3つ＋試用の獲得を1.5倍": dict(defer_until_paying=True, legal_total=60000.0, strategy="regular", trial_mult=1.5),
    }
    for nm, kw in cases.items():
        rows, ts, br, sm = sim(default_params(1, cap, **kw))
        out[nm] = dict(trough=sm["trough"], trough_month=sm["trough_month"], cumexp_at_trough=sm["cumexp_at_trough"], y2_op=sm["y2"]["op"],
                       cum24=sm["cum24"], paying24=sm["paying"]["m24"], sustained=sm["sustained_positive"])
    return out


def required_supply(cap=40.0):
    """基本の転換率20%・年間解約12%で、条件を満たす最小の試用獲得（月あたり、7か月目以降の定常値）"""
    res = {}
    def f(r, key):
        P = default_params(1, cap, streams=[dict(fn=(lambda k, r=r: r * (0.5 if k <= 6 else 1.0)), conv=0.20)])
        rows, ts, br, sm = sim(P)
        return sm["y2"]["op"] if key == "y2" else (sm["cum24"] if key == "cum24" else sm["trough"])
    for key, target in (("y2", 0.0), ("cum24", 0.0), ("trough", -300000.0)):
        lo, hi = 0.0, 30.0
        if f(hi, key) < target:
            res[key] = None
            continue
        for _ in range(40):
            mid = (lo + hi) / 2
            if f(mid, key) >= target:
                hi = mid
            else:
                lo = mid
        res[key] = round(hi, 2)
    return res


def price_elasticity(cap=40.0):
    """通常価格のみにした場合、転換率が何%まで落ちても「先行10社→通常」と同じ2年目営業利益になるか（基本）"""
    ref = metric(default_params(1, cap))["y2_op"]
    lo, hi = 0.0, 1.0
    for _ in range(40):
        mid = (lo + hi) / 2
        v = metric(default_params(1, cap, strategy="regular", conv_mult=mid))["y2_op"]
        if v >= ref:
            hi = mid
        else:
            lo = mid
    return dict(ref_y2=ref, conv_mult=round(hi, 3), conv_rate=round(hi * 0.20, 3))


# ---------------------------------------------------------------- 実行
def main():
    out = dict(meta=dict(date="2026-11-04", fx=FX0, horizon_report=REPORT, horizon_calc=HORIZON, start_month="2026-11",
                         note="単価=A2(公式,2026-11-04確認)。使用量・時間・需要・整備工数は全て仮定または推計。A1(使用API棚卸し)は未作成のためB1の仮定を引継ぎ。"))
    out["assumptions"] = dict(
        setup_items=SETUP_ITEMS, H1_base=H1_BASE, H2_base=H2_BASE, setup_mult=dict(zip(SC, SETUP_MULT)),
        a_pre=dict(zip(SC, A_PRE)), a_full=dict(zip(SC, b3["fixed_a_total"])), beta_cap=BETA_CAP, h2_share=H2_SHARE, sequence="full", trial_weight=TRIAL_WEIGHT, hold_loss=HOLD_LOSS,
        lag_months=LAG, ramp_N=RAMP_N, slots=SLOTS, annual_share=ANNUAL_SHARE, funnel=FUNNEL, mix=MIX,
        plans={k: {kk: vv for kk, vv in v.items() if kk in ("name", "launch", "regular", "fee", "disc", "maps", "users")} for k, v in PLANS.items()},
        run_hours={SC[i]: {k: round(c1.human_h(k, i)["support"] + c1.human_h(k, i)["b"] + c1.human_h(k, i)["extra"], 3) for k in PLANS} for i in range(3)},
        onboarding_h={SC[i]: {"start": 0.75 * MULT_T[i], "std": 1.5 * MULT_T[i], "plus": 3.0 * MULT_T[i]} for i in range(3)},
        trial_h={SC[i]: 1.0 * MULT_T[i] for i in range(3)},
        support_h_ai_delta={d: {SC[i]: round(support_h(i, d), 3) for i in range(3)} for d in (-0.15, 0.0, 0.15)},
        tax=dict(corp_national="中小法人: 年800万円以下15%・超23.2%（国税庁 No.5759, 令和8年4月1日現在, 2026-11-04確認）",
                 eff_low=0.21, eff_high=0.33, eff_note="地方税等を含む実効税率は前回報告と同じ仮定(根拠弱)",
                 kani="簡易課税 第5種50%/第4種60%（国税庁 No.6505, 2026-11-04確認）。SaaSの区分は不確実",
                 invoice="課税事業者・適格請求書発行事業者の登録済みを前提(未確認)"),
        wages=WAGES)
    out["scenarios"] = {}
    for sc in range(3):
        for cap in (40.0, 60.0):
            P = default_params(sc, cap)
            rows, ts, br, sm = sim(P)
            key = f"{SC[sc]}|{int(cap)}"
            out["scenarios"][key] = dict(summary=sm, rows=compact_rows(rows), tax=tax_view(sm), consumption=consumption_tax(sm),
                                         setup=dict(H1=P["H1"], H2=P["H2"], a_pre=P["a_pre"],
                                                    trial_start=sm["trial_start"], billing_ready=sm["billing_ready"]))
    # 価格戦略（基本・40h/60h）
    out["strategies"] = {}
    for cap in (40.0, 60.0):
        for st in ("staged", "launch", "regular", "flat"):
            if st == "flat":
                P = default_params(1, cap, plans=["std"], mix={"std": 1.0}, strategy="flat")
            else:
                P = default_params(1, cap, strategy=st)
            rows, ts, br, sm = sim(P)
            out["strategies"][f"{st}|{int(cap)}"] = sm
    # 定常状態
    out["steady"] = {}
    for scn in SC:
        out["steady"][scn] = {str(N): {pr: {k: (round(v, 1) if isinstance(v, float) else v) for k, v in steady(N, scn, pr).items()}
                                       for pr in ("launch", "regular")} for N in (1, 3, 5, 8, 10, 12, 16, 20, 25, 30, 40, 50)}
        out["steady"][scn]["breakeven"] = {pr: breakeven_N(scn, pr) for pr in ("launch", "regular")}
        out["steady"][scn]["ceiling"] = {str(c): ceiling_N(scn, c) for c in (40, 60)}
    # 感度
    out["tornado"] = {str(int(c)): tornado(c) for c in (40.0, 60.0)}
    out["grid"] = {str(int(c)): grid_conv_price(c) for c in (40.0, 60.0)}
    out["one_dim"] = {str(int(c)): one_dim(c) for c in (40.0, 60.0)}
    out["staged_alt"] = {}
    for cap in (40.0, 60.0):
        rows, ts, br, sm = sim(default_params(1, cap, sequence="staged"))
        out["staged_alt"][str(int(cap))] = dict(summary=sm, first_rev=next((ym(r["m"]) for r in rows if r["rev"] > 0), None))
    out["measures"] = {str(int(c)): measures(c) for c in (40.0, 60.0)}
    out["price_elasticity"] = {str(int(c)): price_elasticity(c) for c in (40.0, 60.0)}
    out["required_supply"] = {str(int(c)): required_supply(c) for c in (40.0, 60.0)}
    # 前回との差
    out["bridge"] = bridge()
    out["previous_reported"] = dict(
        source="2026-11-03_予算計画の見直し_黒字化と売りの設計.md（前回）",
        price="月4,980円一律（標準のみ）", time="月20時間", ceiling="約8社（固定12h・サポート1.0h/社）", setup="54時間", trial_start="2027-03",
        paying_m24=1.4, monthly_breakeven_companies="追加分のみ Y 3.2社→4社 / X 1.7→2社、事業全体3.5→4社",
        cum24_total_business="-342,986円（Y・保険10万円・人件費なし）", gross_spend24="Y 463,190円 / X 314,069円",
        outlay_limit=300000, full_recovery="基本は48か月内になし（Y）")
    json.dump(out, open(os.path.join(HERE, "D1_result.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1, default=str)
    return out


def _y(x):
    return f"{x:,.0f}"


if __name__ == "__main__":
    o = main()
    print("=== 整備と試用開始 ===")
    for k, v in o["scenarios"].items():
        s = v["summary"]
        print(f"{k:8s} 試用開始={s['trial_start']} 請求準備完了={s['billing_ready']} 有料(m12/24/36)={s['paying']['m12']}/{s['paying']['m24']}/{s['paying']['m36']}"
              f" Y1営業利益={_y(s['y1']['op'])} Y2={_y(s['y2']['op'])} 累計24={_y(s['cum24'])} 底={_y(s['trough'])}({s['trough_month']})"
              f" 初黒字={s['first_positive']} 常時黒字={s['sustained_positive']} 時間超過月={s['over_months']}")
    print("=== 前回との橋渡し ===")
    for b in o["bridge"]:
        s = b["summary"]
        print(b["label"][:60], "| 試用", s["trial_start"], "請求", s["billing_ready"], "| 有料m24", s["paying"]["m24"], "| Y2", _y(s["y2"]["op"]), "| 累計24", _y(s["cum24"]), "| 底", _y(s["trough"]), "| 黒字", s["sustained_positive"])
