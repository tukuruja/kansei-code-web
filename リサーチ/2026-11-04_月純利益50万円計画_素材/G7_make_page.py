#!/usr/bin/env python3
# 最終報告の Markdown を、グラフつきの1枚のページへ変換する（外部通信なし）
import html
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
REPORT = os.path.join(os.path.dirname(HERE), '2026-11-04_月純利益50万円計画_最終報告.md')
OUT = os.path.join(HERE, 'G7_page.html')
chart = json.load(open(os.path.join(HERE, 'G5_tables.json'), encoding='utf-8'))['chart']


def inline(s):
    s = html.escape(s, quote=False)
    s = re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', s)
    s = re.sub(r'`([^`]+)`', r'<code>\1</code>', s)
    s = re.sub(r'\[([^\]]+)\]\((https?://[^)]+)\)', r'<a href="\2">\1</a>', s)
    return s


def md_to_html(md):
    lines = md.split('\n')
    out = []
    i = 0
    toc = []
    in_ul = in_ol = False

    def close():
        nonlocal in_ul, in_ol
        if in_ul:
            out.append('</ul>')
            in_ul = False
        if in_ol:
            out.append('</ol>')
            in_ol = False

    while i < len(lines):
        ln = lines[i]
        if not ln.strip():
            close()
            i += 1
            continue
        if ln.strip() == '---':
            close()
            i += 1
            continue
        m = re.match(r'^(#{1,4})\s+(.*)$', ln)
        if m:
            close()
            lvl = len(m.group(1))
            txt = m.group(2)
            if lvl == 1:
                i += 1
                continue
            hid = f's{len(toc)}'
            if lvl == 2:
                toc.append((hid, txt))
                out.append(f'<h2 id="{hid}">{inline(txt)}</h2>')
            else:
                out.append(f'<h{lvl}>{inline(txt)}</h{lvl}>')
            i += 1
            continue
        if ln.startswith('|'):
            close()
            rows = []
            while i < len(lines) and lines[i].startswith('|'):
                rows.append(lines[i])
                i += 1
            cells = [[c.strip() for c in re.split(r'(?<!\\)\|', r.strip().strip('|'))] for r in rows]
            head = cells[0]
            body = cells[2:] if len(cells) > 1 and set(''.join(cells[1])) <= set('-: ') else cells[1:]
            numeric = len(body) and all(any(ch.isdigit() for ch in row[-1]) or row[-1] in ('届かない', '') for row in body)
            cls = 'tbl'
            out.append(f'<div class="tblwrap"><table class="{cls}"><thead><tr>' + ''.join(f'<th>{inline(c)}</th>' for c in head) + '</tr></thead><tbody>')
            for row in body:
                out.append('<tr>' + ''.join(f'<td>{inline(c)}</td>' for c in row) + '</tr>')
            out.append('</tbody></table></div>')
            continue
        m = re.match(r'^- (.*)$', ln)
        if m:
            if in_ol:
                out.append('</ol>')
                in_ol = False
            if not in_ul:
                out.append('<ul>')
                in_ul = True
            out.append(f'<li>{inline(m.group(1))}</li>')
            i += 1
            continue
        m = re.match(r'^\d+\.\s+(.*)$', ln)
        if m:
            if in_ul:
                out.append('</ul>')
                in_ul = False
            if not in_ol:
                num = int(re.match(r'^(\d+)', ln).group(1))
                out.append(f'<ol start="{num}">')
                in_ol = True
            out.append(f'<li>{inline(m.group(1))}</li>')
            i += 1
            continue
        close()
        out.append(f'<p>{inline(ln)}</p>')
        i += 1
    close()
    return '\n'.join(out), toc


def smooth(v, w=3):
    out = []
    for i in range(len(v)):
        a = max(0, i - w + 1)
        out.append(sum(v[a:i + 1]) / (i + 1 - a))
    return out


def svg_chart():
    series = [
        ('基本・製品だけ・平日', 'c1'), ('基本・別売りあり・毎日', 'c2'), ('3倍・製品だけ・毎日', 'c3'), ('6.7倍・製品だけ・毎日', 'c4'), ('全部うまくいく楽観・製品だけ', 'c5'),
    ]
    W, H = 760, 400
    L, R, T, B = 62, 20, 16, 40
    ym = chart['基本・製品だけ・平日']['ym']
    n = len(ym)
    ymin, ymax = -100000, 900000
    X = lambda i: L + (W - L - R) * i / (n - 1)
    Y = lambda v: T + (H - T - B) * (ymax - min(max(v, ymin), ymax)) / (ymax - ymin)
    parts = [f'<svg viewBox="0 0 {W} {H}" role="img" aria-label="案ごとの月利益の推移。3か月の移動平均。目標の月20万円と月50万円の線つき" class="chart">']
    for g in (-100000, 0, 100000, 200000, 300000, 400000, 500000, 600000, 700000, 800000, 900000):
        y = Y(g)
        if g % 200000 == 0 or g == -100000 or g == 500000:
            cls = 'zero' if g == 0 else 'grid'
            parts.append(f'<line x1="{L}" x2="{W-R}" y1="{y:.1f}" y2="{y:.1f}" class="{cls}"/>')
            if g != 500000 or True:
                parts.append(f'<text x="{L-8}" y="{y+4:.1f}" text-anchor="end" class="axis">{int(g/10000)}万</text>')
    for tgt, label in ((200000, '目標 月20万円'), (500000, '目標 月50万円')):
        y = Y(tgt)
        parts.append(f'<line x1="{L}" x2="{W-R}" y1="{y:.1f}" y2="{y:.1f}" class="goal"/>')
        parts.append(f'<text x="{L+6}" y="{y-6:.1f}" class="goaltxt">{label}</text>')
    for i, m in enumerate(ym):
        if m.endswith('-12') or i == 0 or m.endswith('-06'):
            parts.append(f'<line x1="{X(i):.1f}" x2="{X(i):.1f}" y1="{H-B}" y2="{H-B+5}" class="tick"/>')
            parts.append(f'<text x="{X(i):.1f}" y="{H-B+20}" text-anchor="middle" class="axis">{m[2:]}</text>')
    for name, cls in series:
        vals = smooth(chart[name]['op'])
        # 軸の上限を超えたら線をそこで止める（頭打ちに見せない）
        keep = []
        for i, v in enumerate(vals):
            if v > ymax:
                break
            keep.append((i, v))
        pts = ' '.join(f'{X(i):.1f},{Y(v):.1f}' for i, v in keep)
        parts.append(f'<polyline points="{pts}" fill="none" class="line {cls}"/>')
    parts.append('</svg>')
    legend = ''.join(f'<span class="lg"><i class="sw {cls}"></i>{name}</span>' for name, cls in series)
    return '\n'.join(parts) + f'\n<div class="legend">{legend}</div>'


def main():
    md = open(REPORT, encoding='utf-8').read()
    body, toc = md_to_html(md)
    # §0 の結論の直後（判定表の前）にグラフを置く
    marker = '<h2 id="s1">'
    fig = ('<figure class="fig"><figcaption>案ごとの月利益（税引前・3か月平均）。需要と時間は仮定です。目標は破線です。90万円を超えた線はそこで切っています。</figcaption>' + svg_chart() + '</figure>')
    assert marker in body
    body = body.replace(marker, fig + '\n' + marker, 1)
    body = body.replace('<p><strong>収益化より先に確認してほしいこと:', '<p class="alert"><strong>収益化より先に確認してほしいこと:', 1)
    nav = ''.join(f'<a href="#{h}">{inline(t)}</a>' for h, t in toc)
    page = f'''<title>月純利益50万円計画</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=BIZ+UDPGothic:wght@400;700&family=Zen+Kaku+Gothic+New:wght@700;900&display=swap">
<style>
/* 工程表を読む社長のための資料。方眼と計画線の世界観。結論を先に、表は横スクロールで崩さない */
:root {{
  --bg:#f5f7f8; --panel:#ffffff; --ink:#17212b; --muted:#566573; --line:#d5dde3; --accent:#0f5c8c; --goal:#b45f06;
  --c1:#7a8894; --c2:#0f5c8c; --c3:#2e8b57; --c4:#b1361e; --c5:#7b4fa3; --mark:#fff3d6;
  --display:"Zen Kaku Gothic New","Hiragino Kaku Gothic ProN","Yu Gothic",sans-serif; --body:"BIZ UDPGothic","Hiragino Sans","Yu Gothic",sans-serif;
}}
@media (prefers-color-scheme: dark) {{ :root:not([data-theme="light"]) {{
  --bg:#12181e; --panel:#1a222a; --ink:#e7edf1; --muted:#9fb0bd; --line:#2f3b46; --accent:#6bb7e6; --goal:#f0a848;
  --c1:#94a3af; --c2:#6bb7e6; --c3:#67c98f; --c4:#f08a70; --c5:#c09ae0; --mark:#3a3016; color-scheme:dark; }} }}
:root[data-theme="dark"] {{
  --bg:#12181e; --panel:#1a222a; --ink:#e7edf1; --muted:#9fb0bd; --line:#2f3b46; --accent:#6bb7e6; --goal:#f0a848;
  --c1:#94a3af; --c2:#6bb7e6; --c3:#67c98f; --c4:#f08a70; --c5:#c09ae0; --mark:#3a3016; color-scheme:dark; }}
body {{ background:var(--bg); color:var(--ink); font-family:var(--body); font-size:16px; line-height:1.75; }}
.wrap {{ max-width:980px; margin:0 auto; padding-block:28px 72px; padding-left:max(16px, env(safe-area-inset-left, 0px)); padding-right:max(16px, env(safe-area-inset-right, 0px)); }}
header h1 {{ font-family:var(--display); font-weight:900; font-size:clamp(28px,5vw,42px); line-height:1.25; margin:0 0 8px; text-wrap:balance; }}
header p {{ margin:0; color:var(--muted); }}
nav {{ display:flex; flex-wrap:wrap; gap:6px 14px; margin:18px 0 8px; padding:12px 0; border-top:1px solid var(--line); border-bottom:1px solid var(--line); font-size:13.5px; }}
nav a {{ color:var(--accent); text-decoration:none; }} nav a:hover {{ text-decoration:underline; }}
h2 {{ font-family:var(--display); font-weight:900; font-size:clamp(21px,3.2vw,27px); line-height:1.35; margin:44px 0 12px; text-wrap:balance; scroll-margin-top:12px; }}
h3 {{ font-family:var(--display); font-weight:700; font-size:18px; margin:26px 0 8px; }}
p {{ margin:10px 0; max-width:72ch; }} ul,ol {{ margin:10px 0; padding-left:1.4em; max-width:72ch; }} li {{ margin:5px 0; }}
strong {{ font-weight:700; }} a {{ color:var(--accent); }} code {{ font-size:.9em; word-break:break-all; }}
.tblwrap {{ overflow-x:auto; margin:12px 0 16px; border:1px solid var(--line); background:var(--panel); border-radius:4px; }}
table.tbl {{ border-collapse:collapse; width:100%; font-size:14px; line-height:1.55; font-variant-numeric:tabular-nums; }}
.tbl th {{ text-align:left; font-weight:700; background:color-mix(in srgb, var(--accent) 10%, var(--panel)); border-bottom:1px solid var(--line); padding:8px 10px; white-space:nowrap; }}
.tbl td {{ padding:8px 10px; border-bottom:1px solid var(--line); vertical-align:top; min-width:5.5em; }}
.tbl tr:last-child td {{ border-bottom:0; }}
.alert {{ max-width:none; padding:12px 14px; border:1px solid var(--goal); background:var(--mark); border-radius:4px; }}
.fig {{ margin:18px 0; padding:14px; background:var(--panel); border:1px solid var(--line); border-radius:4px; }}
.fig figcaption {{ font-size:13.5px; color:var(--muted); margin-bottom:8px; }}
.chart {{ width:100%; height:auto; display:block; }}
.chart .grid {{ stroke:var(--line); stroke-width:1; }} .chart .zero {{ stroke:var(--muted); stroke-width:1.2; }}
.chart .tick {{ stroke:var(--muted); }} .chart .axis {{ fill:var(--muted); font-size:12px; font-family:var(--body); }}
.chart .goal {{ stroke:var(--goal); stroke-width:1.4; stroke-dasharray:6 5; }} .chart .goaltxt {{ fill:var(--goal); font-size:12.5px; font-weight:700; font-family:var(--body); }}
.line {{ stroke-width:2.4; stroke-linejoin:round; stroke-linecap:round; }}
.line.c1 {{ stroke:var(--c1); }} .line.c2 {{ stroke:var(--c2); }} .line.c3 {{ stroke:var(--c3); }} .line.c4 {{ stroke:var(--c4); }} .line.c5 {{ stroke:var(--c5); }}
.legend {{ display:flex; flex-wrap:wrap; gap:6px 16px; margin-top:8px; font-size:13px; }} .lg {{ display:inline-flex; align-items:center; gap:6px; }}
.sw {{ width:18px; height:3px; display:inline-block; }} .sw.c1 {{ background:var(--c1); }} .sw.c2 {{ background:var(--c2); }} .sw.c3 {{ background:var(--c3); }} .sw.c4 {{ background:var(--c4); }} .sw.c5 {{ background:var(--c5); }}
@media (max-width:560px) {{ body {{ font-size:15px; }} .tbl {{ font-size:13px; }} }}
</style>
<div class="wrap">
<header><h1>月純利益50万円計画</h1><p>予定ツクルンジャーの成立条件・予算・機能・広告・運営（2026-11-04 時点。需要の実測は0件です）</p></header>
<nav aria-label="目次">{nav}</nav>
{body}
</div>
'''
    open(OUT, 'w', encoding='utf-8').write(page)
    print('written', OUT, len(page))


if __name__ == '__main__':
    main()
