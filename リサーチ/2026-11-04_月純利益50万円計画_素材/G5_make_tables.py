#!/usr/bin/env python3
# 最終報告の表を G3 モデルから直接作る（転記ミス防止。外部通信なし）。出力: G5_tables.json（名前→Markdown表）
import importlib.util as u, json, os
HERE = os.path.dirname(os.path.abspath(__file__))
s = u.spec_from_file_location('g', os.path.join(HERE, 'G3_goal_model_v2.py')); g = u.module_from_spec(s); s.loader.exec_module(g)
K, L, J, GP, F = 'K_推奨_毎日', 'L_推奨_製品のみ_毎日', 'J_推奨_平日', 'G_サービス先行_毎日', 'F_事業化_平日'
T = {}
man = lambda v: f"{v/10000:+.1f}万円"
man0 = lambda v: f"{v/10000:.1f}"
nz = lambda v: '届かない' if v is None else v
def rows(p, m=1, lv=1, **o):
    return g.simulate(p, lv, m, **o)
def at(r, ym_):
    return next(x for x in r['rows'] if x['ym'] == ym_)
cell = lambda x: f"{x['N']:.0f}社／{man(x['op'])}"

# 1. 必要社数
rev = g.reverse_table()
prices = [p['price'] for p in rev['黒字']]
lines = ['| 月額（税別） | ' + ' | '.join(f'{p:,}円' for p in prices) + ' |', '|---|' + '---|' * len(prices)]
names = {'黒字': '黒字が続く', '月20万円': '月20万円', '月50万円(税引前)': '月50万円（税引前）', '月50万円(税引後)': '月50万円（税引後）', '月50万円(税引前・パート込み)': '月50万円（税引前・パート代込み）'}
for k, r in rev.items():
    lines.append(f'| {names[k]} | ' + ' | '.join(f"{x['N']}社" for x in r) + ' |')
lines.append('| 月50万円の本人時間（今の設計） | ' + ' | '.join(f"{x['hours_now']:.0f}時間" for x in rev['月50万円(税引前)']) + ' |')
lines.append('| 月50万円の本人時間（機能が揃った後） | ' + ' | '.join(f"{x['hours_after']:.0f}時間" for x in rev['月50万円(税引前)']) + ' |')
T['need'] = '\n'.join(lines)

# 2. 需要の倍率ごとの結果
def demand_row(path, mult):
    r = rows(path, mult); rr = r['rows']; fp = r['first_paid']; sm = g.summary(r)
    new1 = sum(x['new'] for x in rr[fp-1:fp+11]) / 12; new2 = sum(x['new'] for x in rr[fp+11:fp+23]) / 12
    return f"| {mult}倍 | {new1:.1f}社 | {new2:.1f}社 | {cell(at(r,'2027-11'))} | {cell(at(r,'2028-11'))} | {cell(at(r,'2029-11'))} | {cell(at(r,'2031-11'))} | {nz(sm['m500'])} | {nz(sm['stable500'])} | {man0(sm['max_outlay'])}万円 |"
head = '| 基本の需要の | 1年目の新規/月 | 2年目の新規/月 | 2027-11 | 2028-11 | 2029-11 | 2031-11 | 月50万円が初めて3か月続く | 以後50万円を割らない | 最大の持ち出し |\n|---|---|---|---|---|---|---|---|---|---|'
T['demand_L'] = head + '\n' + '\n'.join(demand_row(L, m) for m in (1, 2, 3, 4.1, 6.7, 8))
T['demand_K'] = head + '\n' + '\n'.join(demand_row(K, m) for m in (1, 2, 3, 4.1, 6.7, 8))

# 3. 新しい目標（線）
lines = ['| 時期 | 基本の線（製品だけ・平日） | 3倍の線（製品だけ・毎日） | 挑戦の線 6.7倍（製品だけ・毎日＋人） |', '|---|---|---|---|']
rF, r3, r67 = rows(F), rows(L, 3), rows(L, 6.7)
for ymx in ('2027-11', '2028-11', '2029-11', '2031-11'):
    lines.append(f"| {ymx} | {cell(at(rF, ymx))} | {cell(at(r3, ymx))} | {cell(at(r67, ymx))} |")
T['ladder'] = '\n'.join(lines)

# 4. 判定表
def judge(m, label, action):
    r = rows(L, m)
    return f"| {at(r,'2027-11')['N']:.0f}社前後 | {g.FRIEND_POOL[1]*m:.0f}社 | {g.K_REF[1]*m*0.82*12:.1f}社 | {label} | {man(at(r,'2029-11')['op'])} | {man(at(r,'2031-11')['op'])} | {action} |"
T['judge_rows'] = '\n'.join([
    judge(1, '基本', '有料化をやめて自社利用に戻すか、別売りで補うかを決めます'),
    judge(2, '2倍', '製品を続けます。広告は月3万円までです'),
    judge(3, '3倍', '毎日にするかパートを入れるかを決めます'),
    judge(4.1, '4.1倍', '広告テストの結果を見て、人を雇う別事業にするかを決めます'),
    judge(6.7, '6.7倍', '広告テストの結果を見て、人を入れます。分社を専門家に相談します')])

# 5. 月別
sims = [('基本・製品だけ・平日', rF['rows']), ('基本・別売りあり・毎日', rows(K)['rows']), ('3倍・製品だけ・毎日', r3['rows']), ('6.7倍・製品だけ・毎日', r67['rows'])]
goal = {'2027-02': '3か月で黒字（今から）', '2027-05': '6か月で月20万円（今から）', '2027-06': '有料開始', '2027-08': '3か月で黒字（有料から）', '2027-11': '6か月で月20万円（有料から）'}
lines = ['| 月 | 枠（毎日／平日。85%） | ' + ' | '.join(f'{n} 社数／月利益' for n, _ in sims) + ' | 目標 |', '|---|---|' + '---|' * (len(sims) + 1)]
for i in range(36):
    if i >= 24 and i % 3 != 2:
        continue
    x = sims[0][1][i]
    cap60 = g.cap_for(x['mon'], 60) * g.RULE; cap40 = g.cap_for(x['mon'], 40) * g.RULE
    lines.append(f"| {x['ym']} | {cap60:.0f}／{cap40:.0f}時間 | " + ' | '.join(f"{rr[i]['N']:.1f}社／{man(rr[i]['op'])}" for _, rr in sims) + f" | {goal.get(x['ym'], '')} |")
T['monthly'] = '\n'.join(lines)

# 6. 年別の予算（万円）
def budget(path, mult, name):
    rr = rows(path, mult)['rows']
    out = []
    for lab, a, b in (('1年目', 0, 12), ('2年目', 12, 24), ('3年目', 24, 36)):
        q = rr[a:b]; f = lambda k: sum(x[k] for x in q)
        cost = f('fixed') + f('ai') + f('backup') + f('fee')
        out.append(f"| {name} | {lab} | {man0(f('rev_m'))} | {man0(f('rev_setup'))} | {man0(f('rev_svc'))} | {man0(cost)} | {man0(f('one'))} | {man0(f('reward'))} | {man0(f('ad'))} | {man0(f('people'))} | {f('op')/10000:+.1f} |")
    return out
lines = ['| 案 | 期間 | 月額売上 | 導入費 | 別売り | 固定費など | 一回費 | **紹介謝礼** | 広告 | 人件費 | 利益（税引前） |', '|---|---|---|---|---|---|---|---|---|---|---|']
for p, m, n in ((F, 1, '**基本・製品だけ・平日（勧める案の始め方）**'), (K, 1, '基本・別売りあり・毎日'), (L, 3, '3倍・製品だけ・毎日'), (L, 6.7, '6.7倍・製品だけ・毎日')):
    lines += budget(p, m, n)
T['budget'] = '\n'.join(lines)

# 7. 固定費の内訳
sc = g.cost_scn(1)
grp = {'サーバーとデータベース（Vercel・Supabase）': ['Vercel Pro 基本料(席)', 'Supabase Pro 基本料', 'Supabase コンピュート差額', 'Supabase PITR 7日'],
       '保険（年額の月割。賠償の範囲は見積前）': ['保険(年額の月割)'], '税理士・会計の増分': ['税理士・会計の増分'], '天気API（商用）': ['天気API Open-Meteo 商用'],
       '監視・問い合わせ管理': ['稼働・エラー監視', 'ヘルプデスク道具'], 'ストア・ドメイン・メール・バックアップ': ['ドメイン(月割)', 'Apple Developer(月割)', 'Google Play 登録(36か月割)', '問合せ用メールボックス', '外部バックアップ保管'],
       'サポートAI': ['サポートAI 運用(固定)', 'サポートAI 問合せ分'], '地図など従量': ['Google Maps Routes', 'Google Maps Geocoding', 'メール送信 Resend', 'Supabase DB超過', 'Supabase Storage超過', 'Supabase 通信量超過', 'Supabase Edge超過', 'Supabase MAU超過', 'Vercel 従量(クレジット超過)']}
Ns = (1, 10, 20, 50, 100)
lines = ['| 項目（月額） | ' + ' | '.join(f'{n}社' for n in Ns) + ' |', '|---|' + '---|' * len(Ns)]
tot = {n: 0 for n in Ns}
for lab, keys in grp.items():
    vals = []
    for n in Ns:
        L0 = g.b1.monthly(n, sc)['lines']; v = sum(L0.get(k, 0) for k in keys); tot[n] += v; vals.append(v)
    lines.append(f'| {lab} | ' + ' | '.join(f'{v/10000:.1f}万円' for v in vals) + ' |')
lines.append('| 開発・運用AIの契約料（仮置き。実額待ち） | ' + ' | '.join('1.0万円' for _ in Ns) + ' |')
lines.append('| 代替要員（仮置き。有料開始から） | ' + ' | '.join('1.5万円' for _ in Ns) + ' |')
lines.append('| **合計** | ' + ' | '.join(f'**{(tot[n]+25000)/10000:.1f}万円**' for n in Ns) + ' |')
T['fixed'] = '\n'.join(lines)

# 8. 謝礼の回収
rw = g.reward_block()['payback']
lines = ['| 新規の月額 | 1社の月の粗利（増える原価で幅） | 1万円の回収 | 年の売上に占める割合 |', '|---|---|---|---|']
for k, v in rw.items():
    lines.append(f"| {int(k):,}円 | {v['margin_low']:,}〜{v['margin']:,}円 | {v['payback_months']}〜{v['payback_months_low']}か月 | {v['share_of_year']}% |")
T['reward_pay'] = '\n'.join(lines)

# 9. 110社の取り方（6.7倍・2029-11まで）
rr67 = r67['rows']; upto = [x for x in rr67 if x['m'] <= 36]; mths = 30
ch = [('知り合いの紹介', 'new_f', '1万円', '候補80社から。1人年5件の上限なら16人以上の紹介者が要ります'), ('既存客の紹介', 'new_r', '1万円', '有料1社が年0.7社を連れてくる計算です。基本は年0.1社です'), ('建材店・レンタルの提携', 'new_al', '1万円前後', '取引のない店に限ります。実例も料率も不明です'), ('検索広告（月3万円まで）', 'new_ad', None, '基本の予想は1社約10.7万円です')]
ad_total = sum(x['ad'] for x in upto); ad_n = sum(x['new_ad'] for x in upto)
lines = ['| 経路 | 2029-11までの新規 | 月あたり | 1社の現金 | メモ |', '|---|---|---|---|---|']
gross = 0
for nm, key, cash, note in ch:
    n = sum(x[key] for x in upto); gross += n
    c = cash if cash else f'約{ad_total/ad_n/10000:.1f}万円'
    lines.append(f'| {nm} | {n:.0f}社 | {n/mths:.1f}社 | {c} | {note} |')
lines.append(f"| **計（解約を引くと有料約{at(r67,'2029-11')['N']:.0f}社）** | **{gross:.0f}社** | **{gross/mths:.1f}社** | | 謝礼 計{sum(x['reward'] for x in upto)/10000:.0f}万円、広告 計{ad_total/10000:.0f}万円、人件費 計{sum(x['people'] for x in upto)/10000:.0f}万円（3年間） |")
T['channels'] = '\n'.join(lines)

# 10. 成立条件の感度
tests = g.goal_tests()
var = [('基準（8,980円まで上げる・解約月2%・導入費込み）', {}), ('導入費が取れない', dict(setup_fee=0, setup_share=0.0)), ('解約が月3%', dict(churn=.03)), ('解約が月5%', dict(churn=.05)), ('提携が取れない', dict(alliance=0.0)), ('新機能の検収が月10時間', dict(dev_after=10.0)), ('6,980円のまま上げられない', dict(p3=6980)), ('写真台帳を作る条件が開かない', dict(no_s3=True)), ('有料開始が2027-11にずれる', dict(paid_open=12))]
lines = ['| 条件を変えると | 2029-11までに月50万円 | 2031-11までに月50万円 |', '|---|---|---|']
for nm, ov in var:
    a = g.first_mult(L, 1, tests['2029-11までに月50万円'], **ov); b = g.first_mult(L, 1, tests['2031-11までに月50万円'], **ov)
    lines.append(f"| {nm} | {nz(a) if a is None else str(a)+'倍'} | {nz(b) if b is None else str(b)+'倍'} |")
T['sens'] = '\n'.join(lines)

# 11. 道の比較
lines = ['| 道 | 需要 | 最初の有料 | 黒字が初めて3か月続く | 以後黒字 | 月20万円が初めて3か月続く | 月50万円が初めて3か月続く | 2029-11 | 24か月の最大持ち出し |', '|---|---|---|---|---|---|---|---|---|']
disp = [('現行案（4,980円中心・平日）', 'A_現行案'), ('薄利多売（全社4,980円・広告厚め）', 'I_薄利多売_毎日'), ('最初から9,800円・毎日', 'H_最初から9800_毎日'), ('**段階案・製品だけ・平日（勧める案の始め方）**', F), ('段階案・製品だけ・毎日', L), ('段階案・別売りあり・平日', J), ('段階案・別売りあり・毎日', K)]
for nm, p in disp:
    for lv in (1, 2):
        sm = g.summary(rows(p, 1, lv))
        lines.append(f"| {nm} | {g.LV[lv]} | {nz(sm['first_paid'])} | {nz(sm['breakeven'])} | {nz(sm['stable0'])} | {nz(sm['m200'])} | {nz(sm['m500'])} | {sm['m36']['N']:.0f}社／{man(sm['m36']['op'])} | {man0(sm['max_outlay_24'])}万円 |")
T['paths'] = '\n'.join(lines)

# 12. 倍率
rows_m = [('現行案（4,980円中心・平日）', 'A_現行案', {}), ('最初から9,800円・毎日', 'H_最初から9800_毎日', {}), ('段階案・製品だけ・平日', F, {}), ('段階案・製品だけ・毎日', L, {}), ('段階案・別売りは基本の売れ方・毎日', K, {}), ('段階案・別売りがよく売れる・毎日', K, {'svc_level': 2}), ('別売りを先に売る・よく売れる・毎日', GP, {'svc_level': 2})]
lines = ['| 道 | ' + ' | '.join(tests.keys()) + ' |', '|---|' + '---|' * len(tests)]
raw = {}
for nm, p, ov in rows_m:
    vals = [g.first_mult(p, 1, t, **ov) for t in tests.values()]
    raw[nm] = dict(zip(tests.keys(), vals))
    lines.append(f'| {nm} | ' + ' | '.join('届かない' if v is None else f'{v}倍' for v in vals) + ' |')
T['mult'] = '\n'.join(lines)
json.dump(raw, open(os.path.join(HERE, 'G5_mult.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=0)

# 13. 広告の感度
adres = {}
for mult in (2, 3, 6.7):
    for label, ads in (('広告なし', []), ('月3万円まで', [(0, 30000)]), ('増やす', [(0, 30000), (20, 100000), (40, 200000)])):
        r = rows(L, mult, ads=ads)['rows']
        adres[f'{mult}|{label}'] = dict(cum36=r[35]['cum'], cum60=r[59]['cum'], ad3y=sum(x['ad'] for x in r[:36]))
json.dump(adres, open(os.path.join(HERE, 'G3_広告の有無.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=0)

# 14. グラフ
chart = {}
for n, p, m, lv in (('基本・製品だけ・平日', F, 1, 1), ('基本・別売りあり・毎日', K, 1, 1), ('3倍・製品だけ・毎日', L, 3, 1), ('6.7倍・製品だけ・毎日', L, 6.7, 1), ('全部うまくいく楽観・製品だけ', L, 1, 2)):
    rr = rows(p, m, lv)['rows'][:48]
    chart[n] = dict(ym=[x['ym'] for x in rr], op=[x['op'] for x in rr], N=[x['N'] for x in rr], cum=[x['cum'] for x in rr])
json.dump(dict(tables=T, chart=chart), open(os.path.join(HERE, 'G5_tables.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
for k in ('ladder', 'judge_rows', 'budget', 'fixed', 'channels', 'sens', 'paths', 'mult'):
    print('##', k); print(T[k])
print(json.dumps(adres, ensure_ascii=False))
