#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
G3_goal_model_v2.py  月純利益50万円 目標の成立条件モデル 第2版（2026-11-04）
再現: python3 -I G3_goal_model_v2.py   標準ライブラリのみ・乱数なし・外部通信なし
出力: 同じフォルダの G3_result.json と標準出力（第1版 G1 は残す。Codex 第1ラウンドと R1〜R5 の検証を反映したのが本版）

第1版からの主な変更
  1. 整備の順番を R3 の段階（第0 56.5h / 第1前半 26h / 第1後半 31h / 第2 47.5h / 第3 53h）に。第3は有料20社の門つき。
  2. 本人の枠を R4 のカレンダーに（12月30h・2〜3月20h・4〜6月50h・他40h。毎日は1.5倍）。85%で計画。繁忙期は新規受付を止める。
  3. 固定業務も R4 の月別（12月16.75h・2〜3月11.75h・4〜5月+9h・11月+4h）。第2段階の後は20/25.25に減る（R3）。
  4. 需要を R1 の値に（知り合い紹介 0.1/0.5/1.5社/月、提携 0.03/0.3/1.5社/月、広告は逓減表）。知り合いは候補の総数で頭打ち。
  5. 広告は「有料10社・公開6か月・第2段階完了」の条件を満たしてから（Codex 指摘・R1 §3）。
  6. 価格は階段（先行4,980円5社→6,980円→8,980円）を基本に（R3/R5）。既存客は新価格にしない。先行は12か月固定後に6,980円。
  7. 担当パートは R4 の式（時給1,700円×1.05＋ツール3,000円、最低20h、1.3倍、監督3h+0.03h/社、固定7hと比例70%を移管）。
  8. 代替要員 月1.5万円を有料開始から計上（R4 必須）。AI契約料 月1万円は計画開始から計上（実額は本人回答待ち）。
  9. 紹介謝礼は3回入金確認後に1万円（R2）。提携の一時金も1万円（R1）。広告には付かない。
 10. 導入費は別表示（op_recurring=導入費を除く損益）。1社あたり+3hの作業を計上。
 11. 判定は「計画起点」（2026-12を1か月目）と「有料起点」（最初の有料月を1か月目）の両方で出す。
 12. 逆算: 需要を何倍にすれば目標に届くか（demand_mult）を解く。体制の天井で届かないものは「時間で不可」と出す。

定義: op=税引前の営業利益（本人の人件費0円）。net=黒字月に実効30%【仮定】を掛けた概算。税別。全ての置きは【仮定】で実測0件。
"""
import copy
import importlib.util
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PRIOR = os.path.join(os.path.dirname(HERE), "2026-11-04_コスト価格収益_素材")


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


b1 = _load("b1", os.path.join(PRIOR, "B1_コストモデル.py"))
LV = ["悲観", "基本", "楽観"]
HORIZON = 60
TAX = 0.30

# ------------------------------------------------------------ 時間【仮定。B3/R3/R4】
CAP_40 = {12: 30, 1: 40, 2: 20, 3: 20, 4: 50, 5: 50, 6: 50, 7: 40, 8: 40, 9: 40, 10: 40, 11: 40}  # R4 §2-5
RULE = 0.85                         # 計画は枠の85%まで（R4）
FIXED_FULL = (37.88, 25.25, 15.15)  # 固定業務 h/月（B3）
FIXED_MONTH = {12: 16.75 / 25.25, 2: 11.75 / 25.25, 3: 11.75 / 25.25, 4: 34.25 / 25.25, 5: 34.25 / 25.25, 11: 29.25 / 25.25}  # R4 §2-3
PRE_H = (12.0, 8.0, 5.0)            # 公開前の保守 h/月（D1）
RAMP_N = 5.0
SUPPORT_H = (0.489 * 3.94, 0.489, 0.489 * 0.233)  # 標準(9人)のサポート h/社/月（B3の0.326×9/6、悲観・楽観は B3 の比）
B_H = (0.33, 0.22, 0.132)           # 社数比例の固定業務（B3）
SUPPORT_F = {"S2": 0.20 / 0.33, "S3": 0.15 / 0.33}  # 段階後のサポート倍率（R3 §4）
B_AFTER_S1B = 0.13 / 0.22           # カード課金後（R3）
FIXED_AFTER_S2 = 20.0 / 25.25       # 第2段階後の固定業務（R3）
STAGES = [("S0", 56.5), ("S1a", 26.0), ("S1b", 31.0), ("S2", 47.5), ("S3", 53.0)]  # R3 §2-1
STAGE_MULT = (1.4, 1.0, 0.7)
NEW_H = {"before": 6.5, "S1b": 5.0, "S2": 2.5}  # 新規1社の本人時間（R3。CSV後5h、自己登録後2.5h）
START_CREDIT = {40: 0.0, 60: 0.0}  # 2026-11 の残りは数えない（Codex 第2ラウンドの指摘。実施の証拠がないため）
DEV_AFTER = 5.0                      # 整備が尽きた後の新機能の検収 h/月【仮定。R3検証は10hで大きく効くと指摘】
SALES_OPS_H = 3.0                    # 広告を動かす月の運用 h（R1）
ALLI_OPS_H = 2.0                     # 提携を動かす月の窓口 h（R1）
ALLI_NEW_H = 6.0                     # 提携経由の新規1社 h【仮定】
STAGE_SHARE = 0.5                    # 有料開始後、空き時間のうち整備へ回す割合（D1）
PAID_OPEN = 7                        # 有料開始の最短 = 2027-06。4月に先行導入→4週の確認→5月の判定（批評の指摘）

# ------------------------------------------------------------ 需要【仮定・実測0件。4,980円基準。R1 §2-1, §4】
FRIEND = (0.1, 0.5, 1.5)       # 知り合いの紹介で有料になる社数/月（R1）
FRIEND_POOL = (4, 12, 30)      # 知り合い経由の総数の頭打ち（R1検証 H: 24か月で12社=試用30社分。候補数は未確認）
K_REF = (0.002, 0.01, 0.03)    # 既存の有料1社が月に連れてくる有料社数【仮定】
ALLIANCE = (0.03, 0.3, 1.5)    # 建材店・レンタル提携（R1）。有料開始6か月後から
ADS_TABLE = {                  # 広告費→有料社数/月（R1 §2-2 A）
    0: ((0, 0), (10000, 0.01), (30000, 0.03), (50000, 0.04), (100000, 0.09), (200000, 0.17)),
    1: ((0, 0), (10000, 0.09), (30000, 0.28), (50000, 0.38), (100000, 0.52), (200000, 0.80)),
    2: ((0, 0), (10000, 0.63), (30000, 1.9), (50000, 3.0), (100000, 4.5), (200000, 7.5)),
}
CHURN = (0.04, 0.02, 0.01)     # 月次解約【仮定】。R1 公開値は小規模で3〜7%（米国中心）、SPIDER+ 0.9〜1.1%（人手あり）
PRICE_DEMAND = [(4_980, 1.00), (6_980, 0.82), (7_980, 0.75), (8_980, 0.67), (9_800, 0.60), (14_800, 0.40), (19_800, 0.28)]  # 価格と需要【仮定】
HOLD_LOSS = 0.10
TRIAL_WEIGHT = 0.5

# ------------------------------------------------------------ 費用
AI_CONTRACT = 10_000           # 開発・運用AIの契約料の按分【仮定。本人回答待ち】
BACKUP = 15_000                # 代替要員（R4）。有料開始から
FEE = 0.0367                   # 決済手数料（R5）
ANNUAL_DISC = 0.02             # 年払いは1か月分引き×2割の社【仮定。R5 は主力にしない】
REWARD = 10_000                # 紹介謝礼（依頼者指定）
REWARD_LAG = 3                 # 3回入金確認後（R2）
LEGAL_ONCE = 129_200 + 30_000  # 法務+商標（B1）+紹介規約の専門家確認【仮定】
PART = dict(rate=1700 * 1.05, tools=3000, min_h=20.0, speed=1.3, sup_h=3.0, sup_per=0.03, fixed_move=7.0, share=0.7, train_yen=35_700, train_owner_h=20.0)  # R4 §7-2
TECH = dict(yen=16 * 5000, owner_save=15.0, min_n=42)  # 技術担当（R4 §7-5）。42社から毎月
MANAGER_RATE = 2500                                 # 運営責任者（R4 §7-5）


def cap_for(month, base):
    return CAP_40[month] * (base / 40.0)


def cal_month(m):
    return (12 + m - 1 - 1) % 12 + 1    # m=1 → 12月


def ym(m):
    idx = 11 + m - 1
    return f"{2026 + idx // 12}-{idx % 12 + 1:02d}"


def price_factor(p):
    pts = PRICE_DEMAND
    if p <= pts[0][0]:
        return pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if p <= x1:
            return y0 + (y1 - y0) * (p - x0) / (x1 - x0)
    return pts[-1][1]


def ads_yield(level, spend):
    tab = ADS_TABLE[level]
    if spend <= 0:
        return 0.0
    for (x0, y0), (x1, y1) in zip(tab, tab[1:]):
        if spend <= x1:
            return y0 + (y1 - y0) * (spend - x0) / (x1 - x0)
    x0, y0 = tab[-2]
    x1, y1 = tab[-1]
    return y1 + (y1 - y0) / (x1 - x0) * (spend - x1)


# ------------------------------------------------------------ 道（シナリオ）
def ladder(n_acq, s):
    """新規の価格。先行枠→通常→写真・実績の後"""
    if n_acq < s["slots"]:
        return s["p_launch"]
    if s["S3_done"] and s["N"] >= s.get("p3_min_n", 20):
        return s["p3"]
    if s["S1b_done"]:
        return s["p2"]
    return s["p1"]


PATHS = {
    "A_現行案": dict(desc="標準4,980円中心・先行10社・本人のみ・平日", cap=40, slots=10, p_launch=4_180, p1=5_580, p2=5_580, p3=5_580, hire=False, ads=[(0, 25_000)], setup_fee=0, setup_share=0.0),
    "B_階段_平日": dict(desc="階段 4,980(先行5)→6,980→8,980＋導入費。本人のみ・平日", cap=40, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=False, ads=[(0, 25_000)], setup_fee=29_800, setup_share=0.4),
    "C_階段_毎日": dict(desc="Bと同じ。本人のみ・毎日2時間", cap=60, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=False, ads=[(0, 30_000)], setup_fee=29_800, setup_share=0.4),
    "D_階段別売_毎日": dict(desc="Cに月次締め代行(3万円・5社まで)と相談(4万円・3社まで)を別売り", cap=60, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=False, ads=[(0, 30_000)], setup_fee=29_800, setup_share=0.4, services=True),
    "E_階段パート_毎日": dict(desc="Dに有料9社からパート。広告は条件を満たした後に段階的に", cap=60, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=True, ads=[(0, 30_000), (20, 100_000), (40, 200_000)], setup_fee=29_800, setup_share=0.4, services=True),
    "F_事業化_平日": dict(desc="段階案・製品だけ・本人は平日。人を入れて広げる（パート→技術→責任者）。広告は月3万円まで", cap=40, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=True, ads=[(0, 30_000)], setup_fee=29_800, setup_share=0.4, tech=True),
    "G_サービス先行_毎日": dict(desc="相談と月次締め代行を先に売り、製品の有料化を遅らせる", cap=60, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=False, ads=[(0, 30_000)], setup_fee=29_800, setup_share=0.4, services=True, services_first=True),
    "H_最初から9800_毎日": dict(desc="最初から9,800円（先行7,800円5社）。本人のみ・毎日", cap=60, slots=5, p_launch=7_800, p1=9_800, p2=9_800, p3=9_800, hire=False, ads=[(0, 30_000)], setup_fee=29_800, setup_share=0.4),
    "J_推奨_平日": dict(desc="4月に無料の先行導入、有料は2027-06開始。階段価格＋導入費＋別売り。本人は平日", cap=40, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=True, ads=[(0, 25_000)], setup_fee=29_800, setup_share=0.4, services=True, tech=True),
    "K_推奨_毎日": dict(desc="Jと同じ。本人は毎日2時間", cap=60, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=True, ads=[(0, 30_000)], setup_fee=29_800, setup_share=0.4, services=True, tech=True),
    "L_推奨_製品のみ_毎日": dict(desc="Kから別売りサービスを外す（本人の時間を売らない）", cap=60, slots=5, p_launch=4_980, p1=6_980, p2=6_980, p3=8_980, hire=True, ads=[(0, 30_000)], setup_fee=29_800, setup_share=0.4, tech=True),
    "I_薄利多売_毎日": dict(desc="全社4,980円・導入費なし。自己登録の後に広告を厚く", cap=60, slots=0, p_launch=4_980, p1=4_980, p2=4_980, p3=4_980, hire=False, ads=[(0, 100_000), (20, 200_000)], setup_fee=0, setup_share=0.0),
}

# サービスの売れ方【仮定・実測0件】: 月 → 件数（計画起点）。services_first は早く売りに行く
CONSULT = {
    False: ((), ((6, 1), (14, 2)), ((5, 1), (9, 2), (13, 3))),
    True: ((), ((4, 1), (10, 2)), ((2, 1), (3, 2), (5, 3))),
}
CLOSING = {
    False: ((), ((10, 1), (16, 2), (24, 3)), ((8, 1), (10, 2), (12, 3), (15, 4), (18, 5))),
    True: ((), ((6, 1), (10, 2), (14, 3)), ((4, 1), (5, 2), (6, 3), (9, 4), (12, 5))),
}
CONSULT_YEN, CONSULT_H, CLOSING_YEN, CLOSING_H, SERVICE_SELL_H = 40_000, 2.5, 30_000, 2.0, 4.0


def steps(table, m):
    v = 0
    for mm, n in table:
        if m >= mm:
            v = n
    return v


def cost_scn(level):
    s = copy.deepcopy(b1.SCEN[LV[level]])
    s["searches_per_co"] = min(s["searches_per_co"], 100.0)
    s["daily_cap_per_co"] = 1000
    return s


def simulate(path, level, demand_mult=1.0, **over):
    P = dict(PATHS[path])
    P.update(over)
    cap_base = P["cap"]
    churn = P.get("churn", CHURN[level])
    ai_contract = P.get("ai_contract", AI_CONTRACT)
    respect_busy = P.get("respect_busy", True)
    rule = P.get("rule", RULE)
    pool = P.get("friend_pool", FRIEND_POOL[level]) * demand_mult
    friend_rate = P.get("friend", FRIEND[level]) * demand_mult
    k_rate = P.get("k_ref", K_REF[level]) * demand_mult
    alli_rate = P.get("alliance", ALLIANCE[level]) * demand_mult
    pd_fixed = P.get("price_demand")
    s_cost = cost_scn(level)
    support = SUPPORT_H[level]
    b_h = B_H[level]
    fixed_full = FIXED_FULL[level]
    pre = PRE_H[level]
    stages = [[n, h * STAGE_MULT[level]] for n, h in STAGES]
    credit = START_CREDIT.get(cap_base, 22.0) * 1.0
    # 11月の残りを第0段階へ（既に動いている会社別設定を含む）
    stages[0][1] = max(0.0, stages[0][1] - credit)
    done = {}
    cohorts = []                 # [count, price, start_m, fixed_until]
    conv_due = {}
    held = 0.0
    friend_used = 0.0
    n_acq = 0.0
    first_paid = None
    ref_due = {}
    rows = []
    cum = 0.0
    n_step = 0
    legal_paid = False
    part_on = False
    part_trained = False
    tech_on = False
    unmet = []
    services_first = P.get("services_first", False)
    for m in range(1, HORIZON + 1):
        mon = cal_month(m)
        cap = cap_for(mon, cap_base)
        usable = cap * rule
        for c in cohorts:
            c[0] *= (1 - churn)
        for c in cohorts:
            if c[3] is not None and m >= c[3] and c[1] < P["p1"]:
                c[1] = P["p1"]
                c[3] = None
        N = sum(c[0] for c in cohorts)
        s0 = "S0" in done
        s1a = "S1a" in done
        s1b = "S1b" in done
        s2 = "S2" in done
        s3 = "S3" in done
        paid_ok = s1a and m > done["S1a"] and m >= P.get("paid_open", PAID_OPEN)
        launched = s0 and m > done["S0"]
        # 時間パラメータ
        sup_h = support * (SUPPORT_F["S3"] if s3 else SUPPORT_F["S2"] if s2 else 1.0)
        bb = b_h * (B_AFTER_S1B if s1b else 1.0)
        run_h = sup_h + bb
        ramp = min(1.0, max(0.2, N / RAMP_N)) if launched else 0.0
        fx = fixed_full * FIXED_MONTH.get(mon, 1.0) * (FIXED_AFTER_S2 if s2 else 1.0)
        h_fixed = pre + max(0.0, fx - pre) * ramp if launched else pre
        n_new_h = NEW_H["S2"] if s2 else NEW_H["S1b"] if s1b else NEW_H["before"]
        if P["setup_fee"]:
            n_new_h += P["setup_share"] * 3.0   # 有料の導入作業（Codex 第2ラウンド: 受入の計算に入れる）
        # サービス
        svc_tab = services_first
        svc_lv = P.get("svc_level", level)
        n_consult = steps(CONSULT[svc_tab][svc_lv], m) if P.get("services") else 0
        n_closing = steps(CLOSING[svc_tab][svc_lv], m) if P.get("services") else 0
        h_svc = n_consult * CONSULT_H + n_closing * CLOSING_H
        prev_c = rows[-1]["consult"] if rows else 0
        prev_cl = rows[-1]["closing"] if rows else 0
        h_svc += max(0, n_consult - prev_c + n_closing - prev_cl) * SERVICE_SELL_H
        # 担当
        h_owner_fixed = h_fixed
        h_owner_run = N * run_h
        part_cost = tech_cost = mgr_cost = 0.0
        part_h = 0.0
        once_train = 0.0
        # 雇う条件（R4 §7-1）: 9社以上で追加13社分の受けきれない需要が見える（直近6か月）、または22社
        if P.get("hire") and ((N >= 9 and sum(unmet[-6:]) >= 13) or N >= 22):
            part_on = True
        if part_on:
            part_h = max(PART["min_h"], (PART["fixed_move"] + N * run_h * PART["share"]) * PART["speed"])
            ins = 1.15 if part_h / 4.33 >= 20 else 1.0
            part_cost = part_h * PART["rate"] * ins + PART["tools"]
            h_owner_fixed = max(0.0, h_fixed - PART["fixed_move"]) + PART["sup_h"] + N * PART["sup_per"]
            h_owner_run = N * run_h * (1 - PART["share"])
            if not part_trained:
                once_train = PART["train_yen"]
                h_owner_fixed += PART["train_owner_h"]
                part_trained = True
        if P.get("tech") and part_on and N >= TECH["min_n"]:
            tech_on = True
        if tech_on:
            tech_cost = TECH["yen"]   # 一度入れたら毎月かかる（批評の指摘）
            h_owner_fixed = max(0.0, h_owner_fixed - TECH["owner_save"])
        over_usable = h_owner_fixed + h_owner_run + h_svc - usable
        if tech_on and over_usable > 0:
            mgr_cost = over_usable * MANAGER_RATE
            h_owner_fixed -= over_usable
            over_usable = 0.0
        avail = usable - h_owner_fixed - h_owner_run - h_svc
        h_over = max(0.0, -avail)
        avail = max(0.0, avail)
        # 整備
        h_stage = 0.0
        stage_now = None
        for st in stages:
            if st[1] > 1e-9:
                stage_now = st
                break
        gate_s3 = stage_now is not None and stage_now[0] == "S3" and (N < 20 or P.get("no_s3"))
        share = 1.0 if not paid_ok else STAGE_SHARE
        if services_first and not paid_ok and h_svc > 0:
            share = 1.0
        if stage_now is not None and not gate_s3:
            spend = min(stage_now[1], avail * share)
            stage_now[1] -= spend
            avail -= spend
            h_stage = spend
            if stage_now[1] <= 1e-9:
                done[stage_now[0]] = m
        if stage_now is None or gate_s3:
            d = min(avail, P.get("dev_after", DEV_AFTER))
            avail -= d
            h_stage = d
        s_state = dict(P, S1b_done="S1b" in done, S3_done="S3" in done, N=N)
        price_now = ladder(n_acq, s_state)
        pf = pd_fixed if pd_fixed is not None else price_factor(price_now)
        # 広告の条件
        k_paid = (m - first_paid + 1) if first_paid else 0
        ad_gate = s2 and N >= 10 and k_paid >= 6
        ad_want = 0.0
        for nn, y in P["ads"]:
            if N >= nn:
                ad_want = y
        ad_want = ad_want if ad_gate else 0.0
        # 需要
        accept_f = 1.0
        if respect_busy:
            accept_f = {12: 0.5, 1: 0.5, 2: 0.0, 3: 0.0}.get(mon, 1.0)
        d_friend = 0.0
        if launched:
            left = max(0.0, pool - friend_used)
            d_friend = min(left, friend_rate * pf) * accept_f
        d_ref = k_rate * pf * N * accept_f
        alli_on = first_paid is not None and k_paid >= 6
        d_alli = alli_rate * pf * accept_f if alli_on else 0.0
        d_ads = ads_yield(level, ad_want) * demand_mult * pf * accept_f
        h_ops = (SALES_OPS_H if ad_want > 0 else 0.0) + (ALLI_OPS_H if alli_on else 0.0)
        new_ad_h = n_new_h
        need = d_friend * n_new_h + d_ref * n_new_h + d_alli * ALLI_NEW_H + d_ads * new_ad_h + h_ops
        if not paid_ok:
            # 無料の先行導入中は月2社まで
            cap_f = min(2.0, d_friend)
            d_friend = cap_f
            need = d_friend * n_new_h
        moved_share = PART["share"] * 0.5 if (P.get("hire") and part_on) else 0.0
        need_all = need
        need *= (1 - moved_share)   # 新規の手間の一部を担当へ。本人に残るのは残り
        fac = 1.0 if need <= 1e-12 else min(1.0, avail / need)
        new_f, new_r, new_al, new_ad = d_friend * fac, d_ref * fac, d_alli * fac, d_ads * fac
        unmet.append((d_friend + d_ref + d_alli + d_ads) * (1 - fac))
        h_new = need * fac
        if moved_share > 0:
            moved_h = need_all * fac * moved_share * PART["speed"]
            part_h += moved_h
            part_cost += moved_h * PART["rate"]
        ad = ad_want * fac * accept_f
        friend_used += new_f
        lag = 1
        conv_due[m + lag] = conv_due.get(m + lag, 0.0) + new_f + new_r + new_al
        conv_due[m + lag + 1] = conv_due.get(m + lag + 1, 0.0) + new_ad
        rew_units = new_f + new_r + new_al
        ref_key = m + lag + REWARD_LAG
        # 転換（有料化）
        due = conv_due.pop(m, 0.0)
        converted = 0.0
        held *= (1 - HOLD_LOSS)
        if paid_ok:
            converted = due + held
            held = 0.0
            if converted > 0 and first_paid is None:
                first_paid = m
        else:
            held += due
        if converted > 0:
            remaining = converted
            room = max(0.0, P["slots"] - n_acq)
            take = min(remaining, room)
            if take > 0:
                cohorts.append([take, P["p_launch"], m, m + 12])
                remaining -= take
            if remaining > 0:
                pr = ladder(P["slots"] + 1, dict(s_state))
                cohorts.append([remaining, pr, m, None])
            n_acq += converted
        if rew_units > 0:
            ref_due[ref_key] = ref_due.get(ref_key, 0.0) + rew_units * (1 - churn) ** REWARD_LAG
        N_after = sum(c[0] for c in cohorts)
        rev_m = sum(c[0] * c[1] for c in cohorts) * (1 - ANNUAL_DISC)
        rev_setup = converted * P["setup_share"] * P["setup_fee"]
        rev_svc = n_consult * CONSULT_YEN + n_closing * CLOSING_YEN
        rev = rev_m + rev_setup + rev_svc
        fee = (rev_m + rev_setup) * FEE
        # 費用
        pend = (new_f + new_r + new_al) + (new_ad)
        if launched:
            Ni = max(1, int(math.ceil(N_after + TRIAL_WEIGHT * pend - 1e-9)))
            n_step = max(n_step, Ni)
            c_var = b1.monthly(Ni, s_cost)["var"]
            c_fix = b1.monthly(n_step, s_cost)["fixed"]
        else:
            base = b1.monthly(1, s_cost)["lines"]
            c_fix = base["ドメイン(月割)"] + base["Apple Developer(月割)"] + base["Google Play 登録(36か月割)"]
            c_var = 0.0
        backup = BACKUP if first_paid else 0.0
        one = once_train
        if not legal_paid and "S1a" in done and m >= done["S1a"]:
            one += LEGAL_ONCE
            legal_paid = True
        reward = ref_due.pop(m, 0.0) * REWARD
        people = part_cost + tech_cost + mgr_cost
        exp = fee + c_fix + c_var + ai_contract + backup + one + reward + ad + people
        op = rev - exp
        op_rec = op - rev_setup * (1 - FEE) + one
        cum += op
        hours = h_owner_fixed + h_owner_run + h_svc + h_stage + h_new
        rows.append(dict(m=m, ym=ym(m), mon=mon, usable=round(usable, 1), N=round(N_after, 2), new=round(converted, 2), rev=round(rev), rev_m=round(rev_m), rev_setup=round(rev_setup), rev_svc=round(rev_svc),
                         consult=n_consult, closing=n_closing, fee=round(fee), fixed=round(c_fix + c_var), ai=ai_contract, backup=backup, one=round(one), reward=round(reward), ad=round(ad), people=round(people),
                         op=round(op), op_rec=round(op_rec), net=round(op * (1 - TAX) if op > 0 else op), cum=round(cum), hours=round(hours, 1), h_stage=round(h_stage, 1), h_new=round(h_new, 1), h_over=round(h_over, 1), price=round(price_now), fac=round(fac, 2), new_f=round(new_f, 3), new_r=round(new_r, 3), new_al=round(new_al, 3), new_ad=round(new_ad, 3), tech=round(tech_cost), mgr=round(mgr_cost), part=round(part_cost)))
    return dict(rows=rows, done={k: ym(v) for k, v in done.items()}, done_m=done, first_paid=first_paid)


def sustained(rows, thr, field="op", span=3):
    for i in range(len(rows) - span + 1):
        if all(rows[i + j][field] >= thr for j in range(span)):
            return rows[i]["m"]
    return None


def stable_from(rows, thr, field="op"):
    """60か月の中で、以後ずっと thr を割らなくなる最初の月。最後の月が thr 未満なら None"""
    last_bad = 0
    for r in rows:
        if r[field] < thr:
            last_bad = r["m"]
    return last_bad + 1 if last_bad < len(rows) else None


def t12_avg(rows, thr):
    for i in range(11, len(rows)):
        if sum(r["op"] for r in rows[i - 11:i + 1]) / 12.0 >= thr:
            return rows[i]["m"]
    return None


def summary(res):
    rows = res["rows"]
    fp = res["first_paid"]
    get = lambda m: rows[m - 1] if 1 <= m <= len(rows) else None
    be, a20, a50 = sustained(rows, 0), sustained(rows, 200_000), sustained(rows, 500_000)
    n50 = sustained(rows, 500_000, "net")
    st0, st20, st50 = stable_from(rows, 0), stable_from(rows, 200_000), stable_from(rows, 500_000)
    out = dict(stages=res["done"], first_paid=ym(fp) if fp else None,
               stable0=ym(st0) if st0 else None, stable200=ym(st20) if st20 else None, stable500=ym(st50) if st50 else None,
               breakeven=ym(be) if be else None, m200=ym(a20) if a20 else None, m500=ym(a50) if a50 else None, net500=ym(n50) if n50 else None,
               avg500=ym(t12_avg(rows, 500_000)) if t12_avg(rows, 500_000) else None,
               breakeven_since_paid=(be - fp + 1) if be and fp else None, m200_since_paid=(a20 - fp + 1) if a20 and fp else None, m500_since_paid=(a50 - fp + 1) if a50 and fp else None,
               max_outlay=-min(r["cum"] for r in rows), max_outlay_24=-min(r["cum"] for r in rows[:24]),
               peak_hours=max(r["hours"] for r in rows), over_months=sum(1 for r in rows if r["h_over"] > 0.05))
    for mm in (3, 6, 12, 24, 36, 60):
        r = get(mm)
        out[f"m{mm}"] = dict(ym=r["ym"], N=r["N"], op=r["op"], hours=r["hours"], cum=r["cum"])
    if fp:
        for k in (3, 6, 12, 24, 36):
            r = get(fp + k - 1)
            if r:
                out[f"p{k}"] = dict(ym=r["ym"], N=r["N"], op=r["op"], hours=r["hours"])
    y = lambda a, b: rows[a:b]
    for name, a, b in (("y1", 0, 12), ("y2", 12, 24), ("y3", 24, 36)):
        rr = y(a, b)
        out[name] = dict(op=sum(r["op"] for r in rr), reward=sum(r["reward"] for r in rr), ad=sum(r["ad"] for r in rr), people=sum(r["people"] for r in rr), rev=sum(r["rev"] for r in rr), new=round(sum(r["new"] for r in rr), 1))
    return out


# ------------------------------------------------------------ 逆算: 定常で必要な社数（第1版と同じ考え方を費用更新して）
def required_companies(target, price, level=1, churn=None, part=False, include_reward=True):
    s = cost_scn(level)
    churn = CHURN[level] if churn is None else churn
    for N in range(1, 5000):
        c = b1.monthly(N, s)
        rev = N * price * (1 - ANNUAL_DISC)
        fee = rev * FEE
        rep = N * churn
        rew = rep * REWARD if include_reward else 0.0
        people = 0.0
        run_h = SUPPORT_H[level] * SUPPORT_F["S3"] + B_H[level] * B_AFTER_S1B
        if part and N >= 9:
            ph = max(PART["min_h"], (PART["fixed_move"] + N * run_h * PART["share"]) * PART["speed"])
            people = ph * PART["rate"] * (1.15 if ph / 4.33 >= 20 else 1.0) + PART["tools"]
        op = rev - fee - c["recurring"] - AI_CONTRACT - BACKUP - rew - people
        if op >= target:
            hours_now = FIXED_FULL[level] + N * (SUPPORT_H[level] + B_H[level]) + rep * NEW_H["before"]
            hours_goal = FIXED_FULL[level] * FIXED_AFTER_S2 + N * run_h + rep * NEW_H["S2"]
            return dict(price=price, N=N, rev=round(rev), hours_now=round(hours_now, 1), hours_after=round(hours_goal, 1), replace=round(rep, 2), reward=round(rew), people=round(people))
    return None


def reverse_table():
    out = {}
    for name, t in (("黒字", 0), ("月20万円", 200_000), ("月50万円(税引前)", 500_000), ("月50万円(税引後)", 500_000 / (1 - TAX))):
        out[name] = [required_companies(t, p) for p in (4_980, 6_980, 8_980, 9_800, 14_800, 19_800)]
    out["月50万円(税引前・パート込み)"] = [required_companies(500_000, p, part=True) for p in (4_980, 6_980, 8_980, 9_800, 14_800, 19_800)]
    return out


def speed_table():
    """単位: 有料開始から k か月で N 社に届くのに必要な新規/月（解約2%）"""
    out = {}
    for price in (4_980, 6_980, 8_980, 9_800):
        row = {}
        for tgt, k, label in ((0, 3, "3か月で黒字"), (200_000, 6, "6か月で月20万円"), (500_000, 12, "12か月で月50万円"), (500_000, 24, "24か月で月50万円"), (500_000, 36, "36か月で月50万円")):
            N = required_companies(tgt, price)["N"]
            a = N * CHURN[1] / (1 - (1 - CHURN[1]) ** k)
            row[label] = dict(N=N, per_month=round(a, 2), base_ratio=round(a / (FRIEND[1] + ALLIANCE[1] + 0.35), 1))
        out[str(price)] = row
    return out


GRID = [round(1 + 0.1 * i, 1) for i in range(0, 391)]   # 1.0〜40.0倍を0.1刻み（Codex 第3ラウンド）


def solve_mult(path, level, test, **over):
    """単調性を仮定せず走査する（Codex 第2ラウンド）。返り値は「これより上は全部達成」の最小倍率。無ければ None"""
    ok = [(m, bool(test(simulate(path, level, m, **over)))) for m in GRID]
    best = None
    for m, flag in reversed(ok):
        if flag:
            best = m
        else:
            break
    return best


def first_mult(path, level, test, **over):
    for m in GRID:
        if test(simulate(path, level, m, **over)):
            return m
    return None


def goal_tests():
    """どれも指定の月から3か月続けて達成（1か月だけの山を数えない）"""
    def hold(rows, start_m, thr):
        return start_m >= 1 and start_m + 2 <= len(rows) and all(rows[start_m - 1 + j]["op"] >= thr for j in range(3))

    def at_plan(mm, thr):
        return lambda r: hold(r["rows"], mm, thr)

    def at_paid(k, thr):
        return lambda r: r["first_paid"] is not None and hold(r["rows"], r["first_paid"] + k - 1, thr)

    def by_month(mm, thr):
        return lambda r: any(hold(r["rows"], s, thr) for s in range(1, mm - 1))

    return {
        "今から3か月で黒字(2027-02〜)": at_plan(3, 0),
        "今から6か月で月20万円(2027-05〜)": at_plan(6, 200_000),
        "有料から3か月で黒字": at_paid(3, 0),
        "有料から6か月で月20万円": at_paid(6, 200_000),
        "2027-11までに月50万円": by_month(12, 500_000),
        "2028-11までに月50万円": by_month(24, 500_000),
        "2029-11までに月50万円": by_month(36, 500_000),
        "2031-11までに月50万円": by_month(60, 500_000),
    }


def sens(path="K_推奨_毎日", level=1):
    def met(**o):
        r = simulate(path, level, **o)
        s = summary(r)
        return dict(N24=s["m24"]["N"], op24=s["m24"]["op"], N36=s["m36"]["N"], op36=s["m36"]["op"], cum36=s["m36"]["cum"], m200=s["m200"], m500=s["m500"], outlay=s["max_outlay"], peak_h=s["peak_hours"])
    items = {
        "基準": {},
        "知り合い 月0.1社(候補4社)": dict(friend=0.1, friend_pool=4),
        "知り合い 月1.5社(候補30社)": dict(friend=1.5, friend_pool=30),
        "既存客の紹介 月0.2%": dict(k_ref=0.002),
        "既存客の紹介 月3%": dict(k_ref=0.03),
        "提携なし": dict(alliance=0.0),
        "提携 月1.5社": dict(alliance=1.5),
        "解約 月1%": dict(churn=0.01),
        "解約 月3%": dict(churn=0.03),
        "解約 月5%": dict(churn=0.05),
        "AI契約 月3万円": dict(ai_contract=30_000),
        "値上げで需要が減らない": dict(price_demand=1.0),
        "繁忙期も受ける": dict(respect_busy=False),
        "85%規則なし": dict(rule=1.0),
    }
    return {k: met(**v) for k, v in items.items()}


def reward_block():
    out = {}
    for name in PATHS:
        for lv in range(3):
            rr = simulate(name, lv)["rows"]
            out[f"{name}|{LV[lv]}"] = dict(y1=sum(r["reward"] for r in rr[:12]), y2=sum(r["reward"] for r in rr[12:24]), y3=sum(r["reward"] for r in rr[24:36]),
                                           ad_y1=sum(r["ad"] for r in rr[:12]), ad_y2=sum(r["ad"] for r in rr[12:24]), ad_y3=sum(r["ad"] for r in rr[24:36]))
    pay = {}
    for price in (4_980, 6_980, 8_980, 9_800):
        net = price * (1 - ANNUAL_DISC) * (1 - FEE)
        hi, lo = net - 400, net - 1_981   # 1社増えた時の原価: 400円（変動費のみ）〜1,981円（5→10社の帯。R2 §4-A）
        pay[str(price)] = dict(margin=round(hi), margin_low=round(lo), payback_months=round(REWARD / hi, 1), payback_months_low=round(REWARD / lo, 1), share_of_year=round(REWARD / (price * 12) * 100, 1))
    return dict(by_path=out, payback=pay)


def main():
    res = dict(meta=dict(date="2026-11-04", plan_start="2026-12", tax=TAX, friend=FRIEND, pool=FRIEND_POOL, k=K_REF, alliance=ALLIANCE, churn=CHURN, price_demand=PRICE_DEMAND, stages=STAGES, ai=AI_CONTRACT, backup=BACKUP))
    res["reverse"] = reverse_table()
    res["speed"] = speed_table()
    res["paths"] = {}
    tests = goal_tests()
    for name, p in PATHS.items():
        res["paths"][name] = dict(desc=p["desc"], cap=p["cap"])
        for lv in range(3):
            r = simulate(name, lv)
            res["paths"][name][LV[lv]] = summary(r)
        res["paths"][name]["monthly_基本"] = simulate(name, 1)["rows"][:36]
        res["paths"][name]["monthly_楽観"] = simulate(name, 2)["rows"][:36]
        res["paths"][name]["demand_mult"] = {k: solve_mult(name, 1, t) for k, t in tests.items()}
    stretch = {}
    for name in ("K_推奨_毎日", "L_推奨_製品のみ_毎日", "G_サービス先行_毎日"):
        for label, mult in res["paths"][name]["demand_mult"].items():
            if mult:
                rr = simulate(name, 1, mult)
                stretch[f"{name}|{label}"] = dict(mult=mult, first_paid=ym(rr["first_paid"]) if rr["first_paid"] else None, done=rr["done"], rows=[{k: x[k] for k in ("ym", "N", "new", "rev", "rev_svc", "reward", "ad", "people", "op", "cum", "hours", "fac")} for x in rr["rows"][:36]])
    res["stretch"] = stretch
    res["sens"] = sens()
    res["sens_L"] = sens("L_推奨_製品のみ_毎日")
    res["reward"] = reward_block()
    json.dump(res, open(os.path.join(HERE, "G3_result.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("== 定常で必要な有料社数 (税別・人件費0) ==")
    for k, rows in res["reverse"].items():
        print(k, [(r["price"], r["N"], r["hours_now"], r["hours_after"]) for r in rows])
    print("== 必要な新規/月 ==")
    for p, row in res["speed"].items():
        print(p, {k: (v["N"], v["per_month"], v["base_ratio"]) for k, v in row.items()})
    print("== 道ごと ==")
    for name in PATHS:
        for lv in LV:
            s = res["paths"][name][lv]
            print(name, lv, "有料", s["first_paid"], "黒字", s["breakeven"], "20万", s["m200"], "50万", s["m500"], "平均50万", s["avg500"], "|m3", s["m3"]["op"], "m6", s["m6"]["op"], "m24N", s["m24"]["N"], "op", s["m24"]["op"], "m36N", s["m36"]["N"], "op", s["m36"]["op"], "m60N", s["m60"]["N"], "op", s["m60"]["op"], "|持出24", s["max_outlay_24"], "最大h", s["peak_hours"], "超過", s["over_months"])
        print("  需要倍率", res["paths"][name]["demand_mult"])
    print("== 感度 K ==")
    for k, v in res["sens"].items():
        print(k, v)
    print("== 感度 L ==")
    for k, v in res["sens_L"].items():
        print(k, v)
    print("== 謝礼回収 ==", res["reward"]["payback"])


if __name__ == "__main__":
    main()
