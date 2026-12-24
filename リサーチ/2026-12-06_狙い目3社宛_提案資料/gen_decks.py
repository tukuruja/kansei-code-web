#!/usr/bin/env python3
"""3 社宛の提案資料の生成 r1（2026-12-06）
- 共通部分は前回の提案資料 A（14 枚）を土台に、本人の決定（2026-12-06「推奨どおり」）を反映：
  権利の持ち主＝会社（株式会社相模建設ツクルンジャー）／監視役 月 15 時間・10 万円／非独占。
- 数字は V1 r4（前回の計算）から読み込む。会社ごとの部分は companies.py の COMPANIES。
実行: python3 gen_decks.py  → build/<key>_提案資料.html を出力（PDF 化は render.sh）
"""
import importlib.util, pathlib, html

D = pathlib.Path(__file__).parent
OLD = D.parent / "2026-12-06_大手協業と取り分_プレゼン_素材"
spec = importlib.util.spec_from_file_location("v1", OLD / "V1_取り分と価値の計算.py")
v1 = importlib.util.module_from_spec(spec); spec.loader.exec_module(v1)
spec2 = importlib.util.spec_from_file_location("companies", D / "companies.py")
cm = importlib.util.module_from_spec(spec2); spec2.loader.exec_module(cm)

ME = "株式会社相模建設ツクルンジャー"
FEE = v1.P["per_co_fee"]
C = v1.MODELS[2]


def esc(s):
    return html.escape(s, quote=False)


def footer(left, n):
    return f'<div class="footer"><span>{left}</span><span>{n}</span></div>'


# ---------- 会社ごとのページ ----------
def s_cover(c, n):
    return f'''<section class="slide cover">
  <div class="stamp">ご検討用資料</div>
  <div class="kicker">{c["name"]}{("　" + c["dept"]) if c["dept"] else ""}　御中</div>
  <h1>{c["cover_title"]}</h1>
  <p>{c["cover_sub"]}</p>
  <div class="meta">{ME}　代表 秋元 航（土木・外構の施工会社。建設の実務 18 年）<br>2026 年 12 月　／　数字は 2026-12-06 時点。実績・試算・ご提案を分けて書いています。御社に関する記述は公開情報から当社が理解した内容です。</div>
</section>'''


def s_summary(c, n):
    cards = "".join(f'<div class="card {cls}"><h3>{t}</h3><p class="small">{b}</p></div>' for cls, t, b in c["summary"])
    return f'''<section class="slide">
  <div class="kicker">ご提案の要旨</div>
  <h1>{c["summary_title"]}</h1>
  <div class="grid2" style="gap:18px">{cards}</div>
  <div style="height:22px"></div>
  <div class="flow">
    <div class="step"><b>① 秘密保持契約</b><span class="small">安全確認の範囲と、お取扱いの審査の流れを決める</span></div><div class="arrow">→</div>
    <div class="step"><b>② 90 日の実証</b><span class="small">御社のお客様 5 社。ライセンス料はいただかない</span></div><div class="arrow">→</div>
    <div class="step"><b>③ 本契約</b><span class="small">数字を見て、売価・人数帯の額・期間を確定</span></div><div class="arrow">→</div>
    <div class="step"><b>④ 2 年目以降</b><span class="small">買取のご協議も可能（目安は契約①のページ）</span></div>
  </div>
  {footer(c["summary_foot"], n)}
</section>'''


def s_why(c, n):
    cards = "".join(f'<div class="card"><h3>{t}</h3><p class="small">{b}</p><p class="tiny" style="margin-top:6px">{src}</p></div>' for t, b, src in c["why"])
    return f'''<section class="slide">
  <div class="kicker">なぜ御社にご相談するのか</div>
  <h1>{c["why_title"]}</h1>
  <div class="grid3">{cards}</div>
  <div style="height:16px"></div>
  <div class="note">{c["why_note"]}</div>
  {footer("御社に関する記述は公開情報（各カードの下に出典・日付）から当社が理解した内容です。誤りがあればご指摘ください。", n)}
</section>'''


def s_link(c, n):
    steps = '<div class="arrow">→</div>'.join(f'<div class="step"><b>{t}</b><span class="small">{b}</span></div>' for t, b in c["link_flow"])
    items = "".join(f"<li>{x}</li>" for x in c["link_points"])
    gaps = "".join(f"<li>{x}</li>" for x in c["link_gaps"])
    return f'''<section class="slide">
  <div class="kicker">御社の製品・販売網とのつなぎ方（案）</div>
  <h1>{c["link_title"]}</h1>
  <div class="flow">{steps}</div>
  <div style="height:18px"></div>
  <div class="grid2">
    <div class="card ok"><h3>御社のお客様にとって</h3><ul class="small">{items}</ul></div>
    <div class="card warn"><h3>まだ確かめていないこと</h3><ul class="small">{gaps}</ul></div>
  </div>
  {footer(c["link_foot"], n)}
</section>'''


def s_poc(c, n):
    rows = "".join(f"<tr><td>{a}</td><td>{b}</td></tr>" for a, b in c["poc_rows"])
    return f'''<section class="slide">
  <div class="kicker">進め方</div>
  <h1>90 日の実証で、数字を見てから本契約</h1>
  <div class="grid2" style="grid-template-columns: 1fr 1fr">
    <div class="card">
      <h3>実証の条件（ご提案）</h3>
      <ul class="small">
        <li>期間 3 か月。ライセンス料はいただかない</li>
        <li>監視役の報酬 月 10 万円 × 3 か月</li>
        <li>引継ぎ一式 100 万円（構成図・構築手順・復旧訓練・試験結果と引き換え、作業は 40 時間まで）</li>
        <li>秘密保持契約を先に結び、ソースの開示は段階的に</li>
        <li>実データを入れる前に第三者診断（費用は御社）</li>
      </ul></div>
    <div class="card accent">
      <h3>本契約に進む基準（例）</h3>
      <ul class="small">
        <li>実証の 5 社のうち 3 社以上が有料へ移る</li>
        <li>職長が 4 週間、毎日日報を出した会社が 3 社以上</li>
        <li>立ち上げ後の窓口対応が 1 社月 0.3 時間以下</li>
        <li>重大な事故 0 件</li>
        <li>御社の技術者だけで復旧訓練に合格</li>
      </ul></div>
  </div>
  <div style="height:14px"></div>
  <table>
    <tr><th style="width:18%">期間</th><th>内容</th></tr>
    {rows}
  </table>
  {footer(c["poc_foot"], n)}
</section>'''


def s_close(c, n):
    asks = "".join(f"<li>{x}</li>" for x in c["asks"])
    return f'''<section class="slide">
  <div class="kicker">まとめ</div>
  <h1>{c["close_title"]}</h1>
  <div class="grid3">
    <div class="card accent"><h3>製品</h3><p class="small">現場 18 年の代表が作った、段取り表と日報から始まる業務アプリ。スマホと時計まで公開済み。定着の 6 つの型つき。</p></div>
    <div class="card accent"><h3>役割</h3><p class="small">販売・契約・窓口・技術の修理は御社。当社は本番データに触れずに、稼働と品質と現場への合い方を確かめる監視役。</p></div>
    <div class="card accent"><h3>条件</h3><p class="small">ライセンス料 1 社月 {FEE:,} 円（税別）＋監視役 月 10 万円。非独占。売価は御社。実証中の当社へのお支払いは報酬と引継ぎ一式で、基盤・診断などの費用は別途。</p></div>
  </div>
  <div style="height:22px"></div>
  <div class="note"><b>お願いしたいこと</b><ol class="small" style="padding-left:1.3em;margin-top:4px">{asks}</ol></div>
  <div class="spacer"></div>
  <p class="tiny">本資料の「試算」は過去の作業記録と公開情報からの計算で、保証ではありません。市場・料率・御社に関する出典は各ページの下に記載しています。</p>
  {footer(ME, n)}
</section>'''


# ---------- 共通のページ（前回の A を土台に「当社」へ） ----------
def s_market(c, n):
    return f'''<section class="slide">
  <div class="kicker">市場</div>
  <h1>小さな建設会社ほど、IT が根づいていない</h1>
  <div class="grid3">
    <div class="card"><div class="big">48.4<span class="unit">万業者</span></div><p class="small">建設業許可業者（2026 年 3 月末）。98.9% が個人か資本金 1 億円未満。<br><span class="tiny">国土交通省 2026-05-15</span></p></div>
    <div class="card"><div class="big">94.9<span class="unit">%</span></div><p class="small">建設業の企業 42.5 万のうち、従業者 20 人以下（役員を含む）の小規模企業の割合（40.3 万）。<br><span class="tiny">中小企業庁（2021 年 経済センサス再集計）</span></p></div>
    <div class="card"><div class="big">1 割<span class="unit">未満</span></div><p class="small">小規模企業での施工管理アプリの導入。不満は「定着しない 29%」「機能が多すぎる 26%」「操作しにくい 21%」。<br><span class="tiny">現場TECH 2026-05-11（調査全体 n=426。小規模の定義と回答数は未確認・参考値）</span></p></div>
  </div>
  <div style="height:22px"></div>
  <div class="grid2">
    <div class="card warn"><h3>人が足りない</h3><p class="small">人手不足で仕事を断ることがある 68%（社員 5〜100 名、クラフトバンク総研 2025-10）。2025 年の人手不足倒産のうち建設業は 113 件で過去最多（帝国データバンク 2026-01）。2024 年 4 月から時間外労働の上限規制。</p></div>
    <div class="card blue"><h3>要るのは「多機能」より「定着」</h3><p class="small">よくある失敗の形は「職長が入力しない → 事務だけが使う → Excel に戻る」（想定）。全国建設業協会は施工管理アプリの活用を 2029 年度に 90% へ引き上げる目標です。</p></div>
  </div>
  {footer("狙いの 5〜30 人の会社数は公的資料で未測定（実証の前に経済センサスの規模別表で確認します）。", n)}
</section>'''


def s_app(c, n):
    return f'''<section class="slide">
  <div class="kicker">アプリ</div>
  <h1>最初は「段取り表」と「日報」の 2 つだけ。慣れたら先へ</h1>
  <div class="grid2" style="grid-template-columns: 1fr 1.25fr; gap: 22px">
    <div class="card accent">
      <h3>最初に使うのは 2 つ</h3>
      <p class="small"><b>予定表</b>：現場×人×機械の板。長押しで移動。前日に職長が明日の段取りを決める。</p>
      <p class="small"><b>日報</b>：予定から 1 回の操作で作る。機械・資材・外注は単価つきで写る。</p>
      <p class="small" style="margin-top:6px">職長の操作は 1 日 1 回を目標にした作り。</p>
    </div>
    <div>
      <h2>慣れてから開く（事務所・社長向け）</h2>
      <div class="flow">
        <div class="step"><b>見積</b><span class="small">詳細積算、freee 用の見積 CSV</span></div><div class="arrow">→</div>
        <div class="step"><b>原価・分析</b><span class="small">人工・機械・資材・外注の割合</span></div><div class="arrow">→</div>
        <div class="step"><b>書類</b><span class="small">受注工事明細・出来高・Excel/PDF（銀行様式）</span></div>
      </div>
      <div style="height:14px"></div>
      <div class="grid2">
        <div class="card"><h3>スマホと時計</h3><p class="small">iOS・Android は両ストアで公開中。Apple Watch は 1 タップで録音、当日の予定の控え、通知。</p></div>
        <div class="card"><h3>現場の会社が作った</h3><p class="small">当社の施工業務で毎日使いながら直している。1 社増えるごとの原価は月数百円の試算。</p></div>
      </div>
    </div>
  </div>
  {footer("機能は 2026-12 時点の本番（Web r45・アプリ 1.4.8）。原価は過去の試算で、実測ではありません。", n)}
</section>'''


def s_arch(c, n):
    return f'''<section class="slide">
  <div class="kicker">仕組み</div>
  <h1>会社ごとにデータを分け、役割ごとに権限を分ける</h1>
  <svg viewBox="0 0 1136 330" width="1136" height="330" font-family="Hiragino Sans, sans-serif">
    <defs><marker id="ar" markerWidth="10" markerHeight="10" refX="8" refY="5" orient="auto"><path d="M0,0 L10,5 L0,10 z" fill="#e07a1f"/></marker></defs>
    <rect x="0" y="10" width="300" height="130" rx="12" fill="#f4f6f9"/>
    <text x="150" y="45" text-anchor="middle" font-size="19" font-weight="700" fill="#1d3557">現場（スマホ・時計）</text>
    <text x="150" y="78" text-anchor="middle" font-size="14" fill="#4a5568">iPhone / Android / Apple Watch</text>
    <text x="150" y="102" text-anchor="middle" font-size="14" fill="#4a5568">アプリは Web 画面を包む作り</text>
    <text x="150" y="124" text-anchor="middle" font-size="14" fill="#4a5568">（Capacitor）</text>
    <rect x="0" y="180" width="300" height="130" rx="12" fill="#f4f6f9"/>
    <text x="150" y="220" text-anchor="middle" font-size="19" font-weight="700" fill="#1d3557">事務所（パソコン）</text>
    <text x="150" y="254" text-anchor="middle" font-size="14" fill="#4a5568">ブラウザで同じ画面</text>
    <text x="150" y="278" text-anchor="middle" font-size="14" fill="#4a5568">帳票・Excel・PDF を出す</text>
    <line x1="300" y1="75" x2="408" y2="150" stroke="#e07a1f" stroke-width="3" marker-end="url(#ar)"/>
    <line x1="300" y1="245" x2="408" y2="175" stroke="#e07a1f" stroke-width="3" marker-end="url(#ar)"/>
    <rect x="410" y="100" width="290" height="130" rx="12" fill="#e8eef7"/>
    <text x="555" y="140" text-anchor="middle" font-size="19" font-weight="700" fill="#1d3557">画面と API</text>
    <text x="555" y="172" text-anchor="middle" font-size="14" fill="#4a5568">Vercel</text>
    <text x="555" y="196" text-anchor="middle" font-size="14" fill="#4a5568">（Web の配信・サーバー処理）</text>
    <line x1="700" y1="165" x2="808" y2="165" stroke="#e07a1f" stroke-width="3" marker-end="url(#ar)"/>
    <rect x="810" y="20" width="326" height="290" rx="12" fill="#1d3557"/>
    <text x="973" y="58" text-anchor="middle" font-size="19" font-weight="700" fill="#fff">データと認証</text>
    <text x="973" y="84" text-anchor="middle" font-size="14" fill="#c3d0e2">Supabase（PostgreSQL）</text>
    <text x="840" y="124" font-size="14.5" fill="#fff">・表 67（全表で行ごとの権限 RLS）</text>
    <text x="840" y="152" font-size="14.5" fill="#fff">・会員が呼べる関数 88</text>
    <text x="840" y="180" font-size="14.5" fill="#fff">・サーバー関数 15</text>
    <text x="840" y="208" font-size="14.5" fill="#fff">・役割 6 種：社長／事務／職長／</text>
    <text x="840" y="232" font-size="14.5" fill="#fff">　作業員／協力会社／施主の閲覧</text>
    <text x="840" y="266" font-size="14.5" fill="#ffc58f">・他社のデータは見えない・書けない設計</text>
    <text x="840" y="290" font-size="12.5" fill="#c3d0e2">　（当社の試験で漏れ0件・未検証1件）</text>
  </svg>
  <div style="height:12px"></div>
  <div class="note">正直に書くこと：第三者の脆弱性診断はまだ受けていません。会社間の分離は当社側の試験まで（会員が呼べる 88 の関数を複数の会社で呼ぶ試験、最大 294 件で漏れ 0・未検証 1、2026-11 の記録）で、本番でも権限の弱点を 2 件見つけて直しています（2026-11・12）。<b>お客様の実データを入れる前に、御社の基準で第三者診断を受けること</b>を協業の最初の条件にします。</div>
  {footer("構成の数字は 2026-11-18 の本番の読み取り。分離の試験は手元の本番相当環境で実施。", n)}
</section>'''


def s_status(c, n):
    return f'''<section class="slide">
  <div class="kicker">現状（実績と、まだのこと）</div>
  <h1>できていること・まだのこと</h1>
  <div class="grid2">
    <div class="card ok"><h3>できていること（実績）</h3>
      <ul class="small">
        <li>iOS・Android の両ストアで公開中（1.4.8）、Web も本番稼働</li>
        <li>当社（約 4 人）の施工業務で毎日運用</li>
        <li>会社ごとのデータ分離と 6 つの役割。分離の試験で漏れ 0 件（未検証 1 件）</li>
        <li>見つけた権限の弱点は本番で修正済み（2026-11〜12）</li>
        <li>使い勝手を、AI（ChatGPT・Gemini）による年配・外国人など 15 種類の利用者像で採点して改善中</li>
      </ul></div>
    <div class="card warn"><h3>まだのこと（正直に）</h3>
      <ul class="small">
        <li><b>有料のお客様は 0 社</b>。外部の会社の利用もまだ</li>
        <li>課金の仕組み、お客様が自分で会社を登録する入口</li>
        <li>第三者の安全診断、問い合わせ窓口と SLA</li>
        <li>写真台帳・電子納品・CCUS 連携は未対応</li>
        <li>開発は代表 1 人で、代わりの技術者がいない</li>
      </ul></div>
  </div>
  <div style="height:18px"></div>
  <div class="note">だからこそ、売る力・窓口・安全の基準を持つ御社と組みたい、というご提案です。まず御社の既存のお客様で<b>90 日の実証</b>を行い、数字で判断していただきます。</div>
  {footer("「まだのこと」は協業の前提条件として扱います。最初に狙うのは、写真・電子納品が必須でない民間外構・小規模土木の会社です。", n)}
</section>'''


def s_adopt(c, n):
    return f'''<section class="slide">
  <div class="kicker">定着のさせ方</div>
  <h1>「入れたけど誰も使わない」を防ぐ 6 つの型</h1>
  <div class="grid3">
    <div class="card"><h3>① 初期設定は代行</h3><p class="small">社員・現場・機械・単価を代わりに登録してから渡す。お客様の最初の手間をなくす。</p></div>
    <div class="card"><h3>② 自社の来週で見せる</h3><p class="small">架空の見本ではなく、そのお客様の来週の段取りを入れた画面で説明する。</p></div>
    <div class="card"><h3>③ 朝礼 5 分の立会い</h3><p class="small">職長向けに 1 回だけ。2 週間は紙の日報と並行してよいと伝える。</p></div>
    <div class="card"><h3>④ 4〜8 週の試用</h3><p class="small">原価の効果は 1 現場が終わるまで見えないので、評価は段取りと日報で。</p></div>
    <div class="card"><h3>⑤ やめやすくする</h3><p class="small">自動の課金なし。終了時は Excel で全データを返す。値上げの条件は最初の紙に書く。</p></div>
    <div class="card"><h3>⑥ 使い方は作り手が答える</h3><p class="small">御社の窓口が受けた質問のうち、現場の使い方に関するものは当社が翌営業日までに回答（本番データは見ない）。</p></div>
  </div>
  <div style="height:18px"></div>
  <div class="note">成功の物差しは「有料にした社数」の前に、<b>職長が 4 週間、毎日日報を出した会社の数</b>。同時に導入するのは 3 社までにして、1 社ずつ確実に定着させます。</div>
  {footer("⑥は監視役の月 15 時間の中で行い、超える分の扱いは事前に合意します。", n)}
</section>'''


def s_roles(c, n):
    return f'''<section class="slide">
  <div class="kicker">役割分担</div>
  <h1>当社は「お客様のデータに触れない監視役」</h1>
  <table>
    <tr><th style="width:21%">項目</th><th style="width:36%"><span class="pill them">御社</span></th><th><span class="pill me">当社（システムの監視役・代表が担当）</span></th></tr>
    <tr><td>契約・請求・窓口</td><td>契約主体。請求・入金・一次窓口・導入支援</td><td>説明資料・動画の監修、現場の使い方の質問に回答（月 15 時間の範囲で翌営業日まで）</td></tr>
    <tr><td>本番のデータ</td><td>管理・保護・技術監視・修理・復旧</td><td><b>触れない</b>（当社は同業の施工会社のため）</td></tr>
    <tr><td>稼働の見張り</td><td>自動の監視と障害対応</td><td>匿名の稼働指標（エラー率・応答時間・失敗した処理の数）を営業日に 1 回確認し、異常を連絡</td></tr>
    <tr><td>更新の公開</td><td>公開の最終判断と責任、ストア対応</td><td>架空データの検証環境で受け入れ試験し、意見を出す。重大な誤計算は停止を要請（御社が 1 営業日以内に判断・記録）</td></tr>
    <tr><td>品質と改善</td><td>開発の体制・代わりの技術者 2 名</td><td>計算・帳票の確認試験（架空データ）、改善の優先順位の提案、月 1 回の報告</td></tr>
  </table>
  <div style="height:10px"></div>
  <p class="small">監視役の業務は準委任（結果を保証しない形）で月 15 時間まで、SLA なし・24 時間待機なし。超える場合は、費用・優先順位・回答の期限を事前に合意します。</p>
  {footer("分担の細部は実証の 90 日で実測し、本契約で確定します。", n)}
</section>'''


def s_terms(c, n):
    rows = "".join(f"<tr><td>{p:,} 円</td><td>約 {round(FEE / p * 100)}%</td></tr>" for p in (4980, 6980, 9800))
    return f'''<section class="slide">
  <div class="kicker">取り分のご提案</div>
  <h1>ライセンス料は 1 社あたり月 {FEE:,} 円、監視役は月 10 万円</h1>
  <div class="grid2" style="grid-template-columns: 1.05fr 1fr;">
    <div class="card accent">
      <h3>ご提案の条件</h3>
      <table>
        <tr><td style="width:40%">ライセンス料</td><td><b>有料 1 社あたり月 {FEE:,} 円（税別）</b><br><span class="small">売価・値引き・セット販売は御社が決める（卸値の考え方）</span></td></tr>
        <tr><td>監視役の報酬</td><td><b>月 10 万円</b>（15 時間まで）</td></tr>
        <tr><td>基盤の費用</td><td>御社のご負担（実費）</td></tr>
        <tr><td>知財</td><td>当社が保有・<b>非独占</b>で許諾</td></tr>
        <tr><td>始め方</td><td>90 日の実証 → 本契約</td></tr>
      </table>
      <p class="small" style="margin-top:8px">人数帯で調整する案：5 人以下 700 円、16〜30 人 2,500 円。</p>
    </div>
    <div>
      <h2>売価ごとの割合と、一般的な比率</h2>
      <table>
        <tr><th>御社の売価（6〜15 人）</th><th>{FEE:,} 円の割合</th></tr>
        {rows}
      </table>
      <div style="height:10px"></div>
      <table>
        <tr><th>形</th><th>開発側の取り分（一般）</th></tr>
        <tr><td>再販代理店</td><td>70〜80%（定価の 7〜8 掛けで卸す）</td></tr>
        <tr><td>ソフトの技術ライセンス</td><td>5〜17%（調査ごとの中央値 4.8〜17% を並べた参考幅）</td></tr>
      </table>
    </div>
  </div>
  {footer("出典：経産省ロイヤルティ料率調査（2025）、米国ソフト料率（LESI 2010）、代理店料率の実務記事（2026-12-06 確認）。人数帯の額は提案です。", n)}
</section>'''


def s_econ(c, n):
    rows = []
    for price in (4980, 6980, 9800):
        d = v1.fullcost_breakeven(price, False); r = v1.fullcost_breakeven(price, True)
        hl = ' class="hl"' if price == c.get("hl_price", 9800) else ""
        rows.append(f'<tr{hl}><td>{price:,}</td><td>{d[0]:,.0f} 円</td><td>{d[2]:,} 社</td><td>{r[0]:,.0f} 円</td><td>{r[2]:,} 社</td></tr>')
    s05 = v1.fullcost_breakeven(4980, True, 0.5)[2]; s05b = v1.fullcost_breakeven(9800, True, 0.5)[2]
    r100 = v1.m(v1.author(C, 100)[1]); r300 = v1.m(v1.author(C, 300)[1])
    return f'''<section class="slide">
  <div class="kicker">御社の採算（試算）</div>
  <h1>御社の採算を大きく動かすのは、売価と 1 社の窓口の手間</h1>
  <p class="small">挙げた月次費用での試算（税別・全社月払い）：当社へ 1 社 {FEE:,} 円＋月 10 万円、基盤 1 社 220 円＋月 8,284 円、一次窓口 1 社月 0.3 時間×4,000 円、代わりの技術者 2 名×各 0.25 人分 月 40 万円、販売店経由は売価の 25% を販売店へ。初期投資（診断・課金開発・法務・引継ぎ）の回収と営業獲得費は含みません。【試算・仮定】</p>
  <div style="height:8px"></div>
  <table>
    <tr><th>売価（円/社月）</th><th>直販：1 社の貢献</th><th>直販：黒字になる社数</th><th>販売店経由：1 社の貢献</th><th>販売店経由：黒字になる社数</th></tr>
    {"".join(rows)}
  </table>
  <div style="height:14px"></div>
  <div class="grid2">
    <div class="card"><h3>{c["econ_card_title"]}</h3><p class="small">{c["econ_card"]}</p></div>
    <div class="card"><h3>窓口の手間に弱い</h3><p class="small">1 社の窓口が月 0.5 時間に増えると、4,980 円・販売店経由は {s05:,} 社、9,800 円なら {s05b:,} 社。当社への支払いは 100 社で月 {r100} 万円（税別）、300 社で {r300} 万円で、売価を上げても変わりません。</p></div>
  </div>
  {footer("黒字になる社数は切り上げ。一次窓口の時間・代わりの技術者の費用は仮定で、実証で測って置き換えます。", n)}
</section>'''


def s_contract1(c, n):
    return f'''<section class="slide">
  <div class="kicker">契約の考え方（ご提案）①</div>
  <h1>料金の数え方・知財・買取を、先に決めておく</h1>
  <div class="grid2">
    <div class="card"><h3>「有料 1 社」の数え方</h3><ul class="small"><li>御社が有償で提供している会社 1 社につき月 {FEE:,} 円（税別）</li><li>本契約後の無料試用（1 社 8 週間・同時 10 社まで）は対象外。今回の実証の 5 社は 90 日間いただかない</li><li>セット販売・0 円の同梱・関係会社経由も 1 社と数える</li><li>月次の明細と、年 1 回の確認</li></ul></div>
    <div class="card"><h3>知財と改良</h3><ul class="small"><li>既存の製品・仕様・業務ルール・試験資産を、当社から非独占で許諾</li><li>御社が直した部分は御社のもの。当社は自社の施工業務での利用を無償・永続で続ける</li><li>作り直し・派生したものにもライセンス料が及ぶ</li></ul></div>
    <div class="card"><h3>買取の協議</h3><ul class="small"><li>2 年目から買取を協議できる（目安：直近 12 か月のライセンス料の 4 倍）</li><li>対象（全部の譲渡か、ライセンス料を終える永続許諾か）と、当社の永続利用・既存の許諾の扱いを事前に決める</li></ul></div>
    <div class="card"><h3>独占</h3><ul class="small"><li>原則は非独占</li><li>ご希望なら御社の販路に限り最長 24 か月。6 か月以内に有償販売を開始、2 年目から最低保証 年 120 万円、未達なら非独占に戻る</li></ul></div>
  </div>
  {footer("契約は弁護士の確認を経て確定します（本資料は法的助言ではありません）。権利が当社にあることを確かめる書面は、秘密保持契約の後にお示しします。", n)}
</section>'''


def s_contract2(c, n):
    return f'''<section class="slide">
  <div class="kicker">契約の考え方（ご提案）②</div>
  <h1>安全・責任・運用の移し方・終わり方</h1>
  <div class="grid2">
    <div class="card"><h3>安全と運用の移し方</h3><ul class="small"><li>実データの前に御社の費用で第三者診断、その後の安全対応は御社</li><li>ストア・基盤・管理者権限は御社の名義（または共同）にし、当社の本番権限は外す</li><li>御社の技術者が当社なしで構築・復旧・公開できることを確かめてから本番開始</li></ul></div>
    <div class="card"><h3>責任</h3><ul class="small"><li>当社の責任は、業務は直近 6 か月の報酬、ライセンスは直近 12 か月のライセンス料まで、かつ全体で固定の上限額（保険の限度額に合わせる）</li><li>個人情報は覚書で整理（当社は本番データ・資格情報・バックアップに触れない）</li></ul></div>
    <div class="card"><h3>監視役の時間の上限</h3><ul class="small"><li>月 15 時間は契約の上限で、社数が増えた時の処理量は実証で測る</li><li>超える時は優先順位を決め、事前合意の時間精算か御社の窓口で対応</li></ul></div>
    <div class="card"><h3>期間・終わり方・予算</h3><ul class="small"><li>本契約は実証の基準を満たした場合に結び、期間 2 年。届かない場合は見送り・再実証・1 年の試行のいずれかを協議。御社都合の途中解約は 180 日前通知・残り報酬の 50%、移行期間 6 か月</li><li>診断・課金の開発・法務・移管の予算は、実証の支払いとは別に御社でご用意（実証中に見積）</li></ul></div>
  </div>
  {footer("契約は弁護士の確認を経て確定します（本資料は法的助言ではありません）。", n)}
</section>'''


ORDER = [s_cover, s_summary, s_why, s_market, s_app, s_link, s_arch, s_status, s_adopt, s_roles, s_terms, s_econ, s_poc, s_contract1, s_contract2, s_close]


def build(c):
    pages = [f(c, i + 1) for i, f in enumerate(ORDER)]
    return f'''<!doctype html>
<html lang="ja"><head><meta charset="utf-8"><title>{c["name"]} 御中　協業のご提案</title><link rel="stylesheet" href="deck.css"></head>
<body>
{chr(10).join(pages)}
</body></html>
'''


if __name__ == "__main__":
    for c in cm.COMPANIES:
        out = D / "build" / f'{c["key"]}_提案資料.html'
        out.write_text(build(c), encoding="utf-8")
        print("wrote", out.name, len(ORDER), "pages")
