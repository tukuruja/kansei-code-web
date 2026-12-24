# Claude Code 調査班 R4 — 他社の運営・売上・保守（11-08 以降の差分、確認日 2026-11-18・実回答の保存）

## 1. 結論（1 人運営が真似できる点／できない点）
**真似できる点【確認】**
1. 料金改定は「告知→適用まで 30〜40 日」が実例の線。ルクレは 2026-06-01 告知→07-01 適用（30 日）、売切り版は 05-22 告知→07-01 適用（40 日）、利用規約は 2026-07-21 発効。改定理由は「機能拡張」「継続的な技術開発の維持」と短く書く。
2. サポート窓口は「電話＋フォーム、平日 9〜17/18 時」が標準。SPIDER+ 平日 9:00〜17:00、現場ポケット 9:00〜18:00、gamba! 9:00〜17:00、サクミル 平日 9〜18 時、ミライ工事 9〜12/13〜17 時。当社の「メール・平日 8〜18 時」は時間幅では見劣りしない。SPIDER+ は月 1 回「第 4 水曜 12〜13 時休業」を 2 週間前に告知。
3. 障害告知は「お知らせページに時系列で追記」で足りる。SPIDERPLUS は 2026-10-22〜23（約 33 時間）の予防的停止を初報→中間報→復旧報→調査結果（10-30）の 4 段で出し、補償・SLA の記載なし。ANDPAD は Atlassian Statuspage（andpadstatus.jp）。
4. リリースノートは「月 1 回まとめ」で十分。KANNA は毎月公開。
5. SLA 非公表が多数派。公表を確認できたのは Photoruction のみ（おすすめプラン以上限定）。
6. 解約率の目安。ルクレ 月 0.22%（企業単位、2026/9 期）、SPIDERPLUS 月 1.1%、サクミル 継続率 98.2%（定義不明）。当社計画の月 2% は保守的側。

**真似できない点【確認/推計】**
- 人手による導入支援。ANDPAD は説明会 年 1 万回超・専任担当、ダンドリワークは説明会・フォロー年 1,700 回超、Photoruction は操作説明会 10 万円/回。サクミルは「専属担当・サポート永年無料」。
- 認証。ISO27001: ANDPAD（＋ISO27017）、KANNA、ルクレ、SPIDERPLUS、Photoruction（＋JIS Q 15001）、現場ポケット。1 人運営で取得・維持は非現実的→「方針＋委託先の認証を明記」で代替【推計】。
- 資金とスケール。KANNA は 2026-09-02 にシリーズ B 20 億円（累計約 51.3 億円）。SPIDERPLUS は従業員 260 人で ARR 55.2 億円。ルクレは 46 人で売上 35.3 億円・営業利益 7.3 億円。
- 「価格体系の見直し」を伸びしろとして使えるのは既存客が多数いる会社だけ。SPIDERPLUS は 2026-07 改定で ARPA 18.8 万→19.8 万円。ルクレは 3 ライセンスパックを 46,800→64,800 円（+38%）。

## 2. 会社別の表（2025-11 以降の差分中心）
| 会社/製品 | 料金・改定 | 保守・サポート | 売上・利益・規模 | 認証 |
|---|---|---|---|---|
| SPIDERPLUS（上場）【確認】 | 2026-07 価格改定。段階的見直しを継続方針 | 電話 平日 9〜17 時・メール・フォーム。2026-10-22〜23 予防停止 約 33 時間、補償記載なし。新モバイルアプリ 2026-11-17 | 26/12 期 Q3 累計 売上 40.7 億円（+13.2%）、営業利益 1.83 億円。通期予想 売上 55.3 億円・営業利益 1.51 億円（2026-11-12 修正）。ARR 55.2 億円、契約 2,313 社、ARPA 19.8 万円（中小 8.8 万円）、月次解約 1.1%、従業員 260 人 | ISO27001 |
| ルクレ／蔵衛門（上場、2026-10-15）【確認】 | 2026-06-01 告知→07-01 適用: 3 パック 年 46,800→64,800 円、6 パック 86,400→108,000 円、10 パック 132,000→144,000 円。規約改定 07-21 発効 | メール窓口＋ヘルプセンター、プレミアムは専用窓口。2026-02 サーバー移行は約 3 週間の猶予つき告知 | 26/9 期 売上 35.3 億円（+20.8%）、営業利益 7.26 億円（+120%）。契約 12,728 社、ID 131,622、解約率 月 0.22%、就業人員 46 人（臨時含め 113 人）。27/9 期予想 営業利益 12.1 億円 | ISO27001、P マーク |
| ANDPAD【確認】 | 料金非公開。改定告知は見つからず【未確認】 | 電話 平日 10〜19 時、職人向けチャット。専任担当の 4 ステップ導入、説明会 年 1 万回超。Statuspage 運用 | 利用社数 27.9 万社・81.8 万人。損益非公表 | ISO27001＋ISO27017 |
| KANNA【確認】 | 3 プラン価格は見積り、初期 0 円 | 電話 平日 10〜18 時、専任担当。月次リリースノート | シリーズ B 20 億円（2026-09-02）。利用 10 万社（無料含む） | ISO27001 |
| 現場Plus【確認】 | 60ID 月 1 万円。改定なし | 電話・FAX・フォーム。メンテナンス情報ページは 2022-12 で更新停止 | 利用 6 万社以上。ダイテック従業員 409 名 | 記載なし |
| サクミル【確認】 | 月 9,800 円〜（20 アカウント）、初期 0 円、2 か月無料 | 電話 平日 9〜18 時、専属担当、サポート永年無料 | 契約 4,000 社、月 200 社新規、継続率 98.2% | 記載なし |
| ダンドリワーク【未確認】 | 第三者掲載で初期 20 万円〜・月 15,000 円〜。公式サイトに接続不可 | 研修 36 万円〜/人。説明会・フォロー年 1,700 回超 | 非公表 | 記載なし |
| ミライ工事【確認】 | 法人 1 人 2,750 円（税込）5 人〜、個人 990/2,178 円 | 電話 9〜12/13〜17 時、メール、チャット。有料プランのみサポート | 累計プロジェクト 202 万件 | J-COMSIA、NETIS |
| 現場ポケット【確認】 | 年契約 月 13,500 円（税抜） | 電話 9〜18 時、初期設定同席・操作説明会 | 非公表 | ISO27001 |
| gamba!【確認】 | 月 1,078 円/人（年契約 898 円）、5 人〜 | 電話 9〜17 時、フォーム | 第三者で 1.5 万社 | 記載なし |
| Buildee【確認】 | 基本 3 万円/月・支店＋現場ごと 9,800 円 | サポート無料、現場説明会 5 万円/回 | 元請 1,061 社・累計 42,190 現場 | 記載なし |
| Photoruction【確認】 | 初期 0 円、人数課金・見積り、1 年契約 | 電話・メール 平日 10〜19 時。操作説明会 10 万円/回。SLA はおすすめ以上 | 40 万現場超 | ISO27001・JIS Q 15001・NETIS |

## 3. 小規模 SaaS の実例（有料運営を公表）
| 例 | 価格 | 顧客数・売上 | サポート・決済 |
|---|---|---|---|
| Plausible Analytics（10〜11 人、自己資金）【確認】 | 月額サブスクのみ | 有料 22,000 超、2022 年に ARR 100 万ドル超 | ドキュメント＋フォーム。外部資金なし |
| 暗記メーカー（1 人法人）【自己申告】 | 広告＋サブスク＋買切り | 累計 150 万 DL、MAU 10 万 | RevenueCat で課金。B2C |
| TypingMind【推計】 | 買切り＋サブスク | 2024-02 に累計 50 万ドル | 1 人開始 |
| Bannerbear【推計】 | API 従量＋月額 | 2023 年 ARR 63 万ドル | 1 人運営、Stripe |
| Zenn の個人開発者（16 本運営）【自己申告】 | 月 1,350〜4,350 円 | 全体で月数万円 | Stripe Checkout＋Webhook、Supabase RLS。Webhook 漏れ事故の記述あり |
建設業の 1 人運営・有料公表例は見つからず【未確認】。

## 4. 不確実な点
- ルクレの価格改定「告知日」はお知らせ掲出日を告知日とみなした【推計】。
- ANDPAD・ダンドリワーク・現場Plus の損益、KANNA の解約率は公表なし。ダンドリワーク公式は接続不可。
- SPIDERPLUS 2026-07 価格改定の告知文は見つからず。
- サクミル継続率 98.2% の期間定義不明。
- 個人 SaaS の数字は本人申告・第三者集計。

## 主な出典
- SPIDERPLUS: https://www2.jpx.co.jp/disc/41920/140120261111574195.pdf 、https://www.release.tdnet.info/inbs/140120261111573906.pdf 、https://spiderplus.co.jp/news/news-release/9839/ 、https://spiderplus.co.jp/news/news-release/9845/ 、https://spider-plus.com/news/261125/
- ルクレ: https://www.release.tdnet.info/inbs/140120261113580014.pdf 、https://www.release.tdnet.info/inbs/140120261113580226.pdf 、https://www.kuraemon.com/news/20260601license/ 、https://www.kuraemon.com/news/20260522goyo/ 、https://www.kuraemon.com/news/terms/20260528/ 、https://www.kuraemon.com/plan/
- ANDPAD: https://andpad.jp/help/support/ 、https://andpad.jp/help/security/ 、https://www.andpadstatus.jp/
- KANNA: https://lp.kanna4u.com/pricing/ 、https://thebridge.jp/2026/09/aldagram-raises-2b-yen-series-b-for-kanna
- 現場Plus: https://www.kensetsu-cloud.jp/genbaplus/maintenance/ ／ サクミル: https://sakumiru.jp/ ／ ミライ工事: https://www.miraikoji.com/plan/ ／ 現場ポケット: https://gempo.info/ ／ gamba!: https://www.getgamba.com/price/ ／ Buildee: https://service.buildee.jp/ ／ Photoruction: https://www.photoruction.com/pricing ／ ダンドリワーク: https://www.dandori-work.co.jp/service/
- 小規模 SaaS: https://plausible.io/about 、https://zenn.dev/ymdkit/articles/777ff29163037c 、https://zenn.dev/joemike/articles/indie-dev-subscription-design-patterns-2026 、https://superframeworks.com/blog/bannerbear 、https://starterstory.com/typingmind-breakdown
- 一次資料 PDF（一時領域）: scratchpad/pdf/（lecre_fy2026.pdf, lecre_pres.pdf, spiderplus_q3_2026.pdf, sp_pres.pdf, sp_rev.pdf, sp_qa.pdf）
