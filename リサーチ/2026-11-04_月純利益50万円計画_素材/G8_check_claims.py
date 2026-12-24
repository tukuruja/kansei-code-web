#!/usr/bin/env python3
# 最終報告の文章に書いた主な数字をモデルから再計算して照合する（外部通信なし）
import importlib.util as u, json, os
HERE = os.path.dirname(os.path.abspath(__file__))
s = u.spec_from_file_location('g', os.path.join(HERE, 'G3_goal_model_v2.py')); g = u.module_from_spec(s); s.loader.exec_module(g)
L, K, GP, F, J = 'L_推奨_製品のみ_毎日', 'K_推奨_毎日', 'G_サービス先行_毎日', 'F_事業化_平日', 'J_推奨_平日'
ok = bad = 0
def chk(name, val, lo, hi):
    global ok, bad
    flag = lo <= val <= hi
    ok += flag; bad += (not flag)
    print(('OK ' if flag else 'NG '), name, val, f'[{lo}, {hi}]')
def row(path, ym_, mult=1, lv=1, **o):
    return next(x for x in g.simulate(path, lv, mult, **o)['rows'] if x['ym'] == ym_)
def ymi(v):
    return int(v.replace('-', '')) if v else 0
T = g.goal_tests()
chk('有料開始 2027-06', g.simulate(L, 1)['first_paid'], 7, 7)
chk('平日も有料開始 2027-06', g.simulate(F, 1)['first_paid'], 7, 7)
chk('2027-02 赤字4.4万(毎日)', row(L, '2027-02')['op'], -45000, -43000)
chk('相談2社 2027-02 +3.6万', row(GP, '2027-02', svc_level=2)['op'], 35000, 37000)
chk('2027-08 6.7倍 +0.1万', row(L, '2027-08', 6.7)['op'], 500, 1500)
chk('2027-08 6.7倍 約9社', row(L, '2027-08', 6.7)['N'], 8.5, 9.5)
chk('L 有料3か月 6.7倍', g.first_mult(L, 1, T['有料から3か月で黒字']), 6.7, 6.7)
chk('黒字 6980円 12社', g.required_companies(0, 6980)['N'], 12, 12)
chk('K 有料3か月 2.5倍', g.first_mult(K, 1, T['有料から3か月で黒字']), 2.5, 2.5)
chk('K+ 有料3か月 1.0倍', g.first_mult(K, 1, T['有料から3か月で黒字'], svc_level=2), 1.0, 1.0)
chk('2027-05 相談3代行3 約17万', row(GP, '2027-05', svc_level=2)['op'], 160000, 175000)
chk('2027-05 相談3', row(GP, '2027-05', svc_level=2)['consult'], 3, 3)
chk('2027-05 代行3', row(GP, '2027-05', svc_level=2)['closing'], 3, 3)
chk('20万 6980円 47社', g.required_companies(200000, 6980)['N'], 47, 47)
chk('月約8社', g.speed_table()['6980']['6か月で月20万円']['per_month'], 7.8, 8.6)
chk('G+ 2027-11 約23万', row(GP, '2027-11', svc_level=2)['op'], 220000, 235000)
chk('G+ 2027-11 相談3', row(GP, '2027-11', svc_level=2)['consult'], 3, 3)
chk('G+ 2027-11 代行5', row(GP, '2027-11', svc_level=2)['closing'], 5, 5)
chk('G+ 2027-11 約3社', row(GP, '2027-11', svc_level=2)['N'], 2.6, 3.5)
chk('L 2027-11まで無し', 0 if g.first_mult(L, 1, T['2027-11までに月50万円']) is None else 1, 0, 0)
chk('L 2028-11 約21倍', g.first_mult(L, 1, T['2028-11までに月50万円']), 20.5, 21.4)
chk('47社 パート込み57社', g.required_companies(200000, 6980, part=True)['N'], 57, 57)
chk('F 平日 2031-11まで無し', 0 if g.first_mult(F, 1, T['2031-11までに月50万円']) is None else 1, 0, 0)
chk('L 2029-11 6.7倍', g.first_mult(L, 1, T['2029-11までに月50万円']), 6.7, 6.7)
chk('L 2031-11 4.1倍', g.first_mult(L, 1, T['2031-11までに月50万円']), 4.1, 4.1)
chk('6.7倍 2029-11 約117社', row(L, '2029-11', 6.7)['N'], 116, 118.5)
chk('6.7倍 2029-11 月約62万', row(L, '2029-11', 6.7)['op'], 610000, 630000)
chk('4.1倍 2031-11 約107社', row(L, '2031-11', 4.1)['N'], 105, 108)
r = g.simulate(L, 1, 6.7); rr = r['rows']; fp = r['first_paid']
chk('6.7倍 新規1年目2.7', sum(x['new'] for x in rr[fp-1:fp+11]) / 12, 2.5, 2.9); chk('6.7倍 新規2年目5', sum(x['new'] for x in rr[fp+11:fp+23]) / 12, 4.8, 5.4)
chk('税引後 8980 104社', g.required_companies(500000 / 0.7, 8980)['N'], 104, 104)
chk('net 6.7倍 2030-05', ymi(g.summary(g.simulate(L, 1, 6.7))['net500']), 203005, 203005)
chk('基本 2031-11 約18社', row(L, '2031-11')['N'], 17, 18.5)
chk('基本 製品 月約2万', row(L, '2031-11')['op'], 15000, 25000)
chk('基本 別売り 月約20万', row(K, '2031-11')['op'], 185000, 205000)
chk('楽観 K 2029-09', ymi(g.summary(g.simulate(K, 2))['m500']), 202909, 202909)
chk('楽観 L 2030-07', ymi(g.summary(g.simulate(L, 2))['m500']), 203007, 203007)
chk('6.7倍 紹介 月2.8', g.FRIEND[1] * 6.7 * .82, 2.7, 2.85)
chk('6.7倍 候補80', g.FRIEND_POOL[1] * 6.7, 78, 82)
chk('6.7倍 既存客 年0.7', g.K_REF[1] * 6.7 * .82 * 12, .62, .72)
chk('6.7倍 提携 1.7', g.ALLIANCE[1] * 6.7 * .82, 1.6, 1.75)
chk('6.7倍 広告 1.5', g.ads_yield(1, 30000) * 6.7 * .82, 1.45, 1.6)
chk('K 2028-11 月約16万', row(K, '2028-11')['op'], 155000, 170000)
chk('K 2028-11 51時間', row(K, '2028-11')['hours'], 50, 52)
chk('L 2028-11 -0.4万', row(L, '2028-11')['op'], -4500, -3000)
# 上限
chk('F 2027-05 累計 約29万', -row(F, '2027-05')['cum'], 285000, 300000)
chk('F 2027-11 累計 約59万', -row(F, '2027-11')['cum'], 575000, 595000)
chk('F 2027-06 累計 30万超', -row(F, '2027-06')['cum'], 300001, 360000)
chk('F 2027-05 累計 30万未満', -row(F, '2027-05')['cum'], 0, 299999)
chk('F 最大持ち出し 約103万', g.summary(g.simulate(F, 1))['max_outlay'], 1020000, 1040000)
chk('K 最大持ち出し 約35万', g.summary(g.simulate(K, 1))['max_outlay'], 340000, 360000)
chk('F 12〜3月 月1.2万', -row(F, '2027-02')['op'], 11000, 12500)
chk('F 2027-05 月4.4万', -row(F, '2027-05')['op'], 43000, 45000)
chk('有料開始後 月5.9万', g.b1.monthly(1, g.cost_scn(1))['recurring'] + 25000, 58000, 60000)
chk('紹介なし時の一回費15.9万', row(F, '2027-04')['one'], 159200, 159200)
# 3倍の線
chk('3倍 2027-11 9社', row(L, '2027-11', 3)['N'], 8.5, 9.5)
chk('F vs L 2029-11 差2社', row(L, '2029-11')['N'] - row(F, '2029-11')['N'], 1.3, 2.4)
chk('率だけ6.7倍 12社', row(L, '2031-11', 6.7, friend_pool=12/6.7, k_ref=0.01/6.7, ads=[], alliance=0.3/6.7)['N'], 11.5, 13)
chk('率だけ6.7倍 月約1万', row(L, '2031-11', 6.7, friend_pool=12/6.7, k_ref=0.01/6.7, ads=[], alliance=0.3/6.7)['op'], 7000, 14000)
# 謝礼
def rew(p, m):
    q = g.simulate(p, 1, m)['rows']; return [sum(x['reward'] for x in q[a:a + 12]) for a in (0, 12, 24)]
a = rew(F, 1); chk('謝礼 基本 1年目 約1万', a[0], 8000, 16000); chk('謝礼 基本 2年目 約6万', a[1], 55000, 65000); chk('謝礼 基本 3年目 約6万', a[2], 52000, 65000)
a = rew(L, 3); chk('謝礼 3倍 2年目 約17万', a[1], 165000, 180000); chk('謝礼 3倍 3年目 約19万', a[2], 185000, 195000)
a = rew(L, 6.7); chk('謝礼 6.7倍 2年目 約33万', a[1], 325000, 340000); chk('謝礼 6.7倍 3年目 約54万', a[2], 530000, 545000)
# 回収
rw = g.reward_block()['payback']
chk('回収 4980 下', rw['4980']['payback_months'], 2.3, 2.3); chk('回収 4980 上', rw['4980']['payback_months_low'], 3.7, 3.7); chk('回収 9800 下', rw['9800']['payback_months'], 1.1, 1.1)
chk('6980 3回入金で回収', rw['6980']['payback_months_low'], 0, 3.0)
# 別売りと製品の比較
chk('K 6.7倍 2029-11 87社', row(K, '2029-11', 6.7)['N'], 86, 88.5)
chk('K 6.7倍 2029-11 月約59万', row(K, '2029-11', 6.7)['op'], 575000, 595000)
chk('平日 別売り 有料4社前後', row(J, '2029-11')['N'], 3.3, 4.7)
for pr, n in ((4980, 148), (8980, 76)):
    chk(f'50万 {pr} {n}社', g.required_companies(500000, pr)['N'], n, n)
chk('4980 改善後80h', g.required_companies(500000, 4980)['hours_after'], 79, 81)
chk('8980 改善後51h', g.required_companies(500000, 8980)['hours_after'], 50, 52)
# 感度
chk('感度 上限 9倍', g.first_mult(L, 1, T['2029-11までに月50万円'], paid_open=12), 9, 9)
chk('感度 検収10h 6.9倍', g.first_mult(L, 1, T['2029-11までに月50万円'], dev_after=10.0), 6.9, 6.9)
print('合計', ok, 'OK', bad, 'NG')
