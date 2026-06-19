#!/usr/bin/env python3
# テンプレートへ G5 の表と広告感度を差し込み、最終報告を作る（外部通信なし）
import json, os
HERE = os.path.dirname(os.path.abspath(__file__))
t = open(os.path.join(HERE, 'G6_最終報告_テンプレート.md'), encoding='utf-8').read()
T = json.load(open(os.path.join(HERE, 'G5_tables.json'), encoding='utf-8'))['tables']
A = json.load(open(os.path.join(HERE, 'G3_広告の有無.json'), encoding='utf-8'))
for k, v in T.items():
    t = t.replace('{{' + k + '}}', v)
man = lambda v: f"{v/10000:+.0f}万円"
def row(m):
    cols = []
    for lab in ('広告なし', '月3万円まで', '増やす'):
        x = A[f'{m}|{lab}']
        cols.append(f"3年 {man(x['cum36'])}／5年 {man(x['cum60'])}")
    return ' | '.join(cols)
t = t.replace('{{ad_2}}', row(2)).replace('{{ad_3}}', row(3)).replace('{{ad_67}}', row(6.7))
t = t.replace('{{debate}}', open(os.path.join(HERE, 'G6_激論の記録.md'), encoding='utf-8').read().strip())
assert '{{' not in t, t[t.find('{{'):t.find('{{') + 40]
out = os.path.join(os.path.dirname(HERE), '2026-11-04_月純利益50万円計画_最終報告.md')
open(out, 'w', encoding='utf-8').write(t)
print('written', out, len(t))
