# Claude Code 調査班 R3 — 規約・法令・セキュリティの最小セット（確認日 2026-11-18・実回答の保存）

## 結論
無料→会社単位の有料化に最小限必要なのは次の5点。(1) 民法548条の4に沿った規約改定（「有料化があり得る旨」を先に規約へ入れ、効力発生日を定めて事前周知。無料→有料は不利益変更なので、実務上は**改定ではなく新プランへの明示的な申込み（同意取り直し）**で処理する方が安全）。(2) 特商法は「営業のために契約する者」には適用除外（26条1項1号）だが、個人事業主の零細事業者は適用される余地があるため、**特商法表記と最終確認画面（12条の6）は作っておく**。(3) 個人情報保護法は、利用者会社が委託元・運営者が委託先（25条）の構図。Supabase/Vercel 等は「契約でデータを取り扱わない」クラウドなら28条の「提供」に当たらない（Q&A 7-53/12-3）が、**外的環境の把握（通則GL 10-7）と所在国の明示は要る**。(4) SLAは努力義務＋障害告知＋賠償上限（例: 1か月分）で足りる実例あり。(5) セキュリティは RLS全テーブル→Supabase/GitHubアカウントMFA→新APIキーへ移行→Pro＋日次バックアップ（PITRは4GB超で）→security.txt の順。

## 1. 利用規約の改定
- 【確認】民法548条の4 第1項: ①相手方の一般の利益に適合、または②目的に反せず「変更の必要性、変更後の内容の相当性、変更条項の有無・内容その他」に照らし合理的なとき、個別合意なく変更可。第2項: 効力発生時期を定め、変更する旨・内容・時期をインターネット等で周知。第3項: ②型は効力発生時期までに周知しないと効力を生じない。 https://ja.wikibooks.org/wiki/民法第548条の4
- 【確認】548条の2 第2項: 信義則に反し一方的に害する条項は「合意しなかったものとみなす」。B2Bにも適用。
- 【推計】無料→有料は②型。包括的な「いつでも変更できる」条項だけでは不十分との実務解説。 https://www.businesslawyers.jp/articles/941
- 【確認・実例】サイボウズ規約28条: 一般の利益に合わない変更は「変更日の1ヶ月以上前」に通知、効力発生前の解約可。 https://www.cybozu.com/jp/terms/
- 【未確認】経産省「電子商取引及び情報財取引等に関する準則」令和7年2月版 I-2-2 は本文取得できず。
- 【確認】消費者契約法2条: 事業のために契約する個人は事業者＝個人事業主が業務用に契約すれば消費者契約法は及ばない。 https://laws.e-gov.go.jp/api/1/lawdata/412AC0000000061

## 2. 特商法表記・最終確認画面
- 【確認】適用除外: 26条1項1号。ただし通達は「相手方が事業者・法人なら一律除外ではない」「事業実態がほとんどない零細事業者は適用の可能性が高い」。 https://www.caa.go.jp/policies/policy/consumer_transaction/specified_commercial_transactions/assets/consumer_transaction_cms101_2401119_01.pdf
- 【確認】11条の表示事項（価格、支払時期・方法、提供時期、解除、事業者名・住所・電話、代表者名、動作環境、継続契約の条件 等）。 https://www.no-trouble.caa.go.jp/what/mailorder/
- 【確認】12条の6（2022-06-01施行）最終確認画面の6事項: 分量、価格、支払時期・方法、提供時期、申込期間、撤回・解除。サブスクは提供期間・自動更新・無償期間後の移行時期と金額を事前表示。 https://www.caa.go.jp/policies/policy/consumer_transaction/specified_commercial_transactions/assets/consumer_transaction_cms101_2401119_03.pdf
- 【未確認】2027年通常国会での特商法改正が検討中。 https://www.businesslawyers.jp/articles/1586
- 【確認】Apple 3.1.3(c): 組織に直接販売するアプリは従業員が購入済サブスクへアクセス可。Google Play も課金システム必須で企業向け例外の明記なし。 https://developer.apple.com/app-store/review/guidelines/ , https://support.google.com/googleplay/android-developer/answer/9858738

## 3. 個人情報保護法・委託
- 【確認】通則GL（令和8年6月一部改正版）3-4-4 委託先の監督: 選定・契約・取扱状況の把握。3-5-3 漏えい報告: 要配慮／財産的被害／不正目的／1,000人超の4類型。速報3〜5日、確報30日（不正目的60日）、本人通知。 https://www.ppc.go.jp/personalinfo/legal/guidelines_tsusoku/
- 【確認】中小規模事業者＝従業員100人以下。ただし「委託を受けて個人データを取り扱う者」は除外→本サービス運営者は緩和手法を使えない可能性が高い。
- 【確認】Q&A 7-53: クラウド事業者が契約上データを取り扱わなければ「提供」でなく25条の監督義務も生じない。Q12-3: 外国サーバでも同様だが所在国の制度把握と安全管理措置、本人が知り得る状態。 https://www.ppc.go.jp/personalinfo/faq/APPI_QA/
- 【確認】Supabase: 東京リージョンあり。サブプロセッサ（2026-10-12）: AWS, Cloudflare, Google, Vercel（米国）ほか。 https://supabase.com/docs/guides/platform/regions , https://supabase.com/legal/subprocessor-list/October-12-2026.pdf
- 【確認】Vercel DPA は Pro/Enterprise 対象（2026-03-31発効）。 https://vercel.com/legal/dpa
- 【未確認】Apple/Google/LINE の処理地・サブプロセッサ一覧。

## 4. SLA・免責
- 【確認・実例】サイボウズ: 21条 賠償上限「損害発生月の利用料1ヶ月分」、間接損害免責。20条 連続24時間超の停止で減額・延長・返金。15条 契約終了後、所定保管期間経過後にデータ削除。
- 【未確認】「12か月分」上限の国内公開例は見つからず。

## 5. セキュリティ
- 【確認】IPA 中小企業の情報セキュリティ対策ガイドライン第4.0版（2026-03-27）: 6か条（バックアップ追加）、付録7 クラウド安全利用、付録8 インシデント対応。 https://www.ipa.go.jp/security/keihatsu/sme/guideline/index.html
- 【確認】Supabase production checklist: 全テーブルRLS、SSL強制、ネットワーク制限、アカウントMFA、複数Owner、メール確認、OTP≤3600秒、カスタムSMTP。 https://supabase.com/docs/guides/security/production-checklist
- 【確認】バックアップ: Pro 日次7日、PITR はアドオン（7日≈$100/月、RPO 2分）。監査ログは Team 以上。新APIキー（sb_publishable/sb_secret）、legacy anon/service_role は2026年末廃止予定。 https://supabase.com/docs/guides/platform/backups , https://supabase.com/docs/guides/api/api-keys , https://supabase.com/docs/guides/auth/auth-mfa
- 【確認】RFC 9116 security.txt（Contact と Expires 必須）。IPA 脆弱性届出。 https://www.rfc-editor.org/rfc/rfc9116 , https://www.ipa.go.jp/security/todokede/vuln/uketsuke.html

## 6. 建設業特有
- 【確認】建設業法40条の3＋施行規則26条: 帳簿の記載事項に日報は含まれない。帳簿5年（住宅新築10年）、図書10年。電磁的記録可。
- 【推計】日報は法定帳簿ではないが打合せ記録の証跡になり得る。
- 【確認】電子帳簿保存法: 請求書等を電子で授受すれば保存義務（改ざん防止・見読性・検索）。 https://www.nta.go.jp/law/joho-zeikaishaku/sonota/jirei/tokusetsu/pdf/0024011-003_01.pdf
- 【確認】労基法109条 5年（当分の間3年）。安衛則 健康診断個人票5年、特別教育記録3年。

## 規約改定の章立て案
1条 定義（契約者＝会社、利用者＝従業員、無料版/有料プラン）／2条 定型約款である旨／3条 契約の成立: 有料プランは管理者が最終確認画面で申込み、同意を取り直す／4条 料金・支払・自動更新・無償期間後の移行／5条 無料版の扱い: バージョン1系の無料継続条件と終了予告（90日前告知など）／6条 データの取扱い: 契約者が委託元、当社が委託先、目的外利用禁止／7条 再委託先の明示: Supabase（東京）、Vercel、Apple、Google、LINE と所在国／8条 安全管理措置と外的環境の把握、漏えい時の通知／9条 契約者の義務: 従業員への利用目的通知、位置情報・写真の社内同意／10条 サービス水準: 努力義務、計画停止の事前告知、障害告知手段／11条 免責／12条 賠償上限: 直近○か月分（弁護士確認）／13条 データ保管・輸出・削除／14条 解約・停止・未払い／15条 規約変更（548条の4、不利益変更は○日前通知＋解約権）／16条 準拠法・管轄

## セキュリティ最小セット優先表
| 優先 | 項目 | 理由 | 工数目安【推計】 |
|---|---|---|---|
| 1 | 全テーブルRLS＋restrictive 点検 | 会社間分離の土台 | 1〜2日 |
| 2 | Supabase/GitHub/Vercel/Apple/Google アカウントMFA | 管理者奪取が致命的 | 半日 |
| 3 | 新APIキーへ移行、secret の排除 | legacy廃止予定 | 1日 |
| 4 | Pro＋日次バックアップ、月次オフサイト dump | 復旧が最重要 | 半日＋月次 |
| 5 | SSL強制・ネットワーク制限・OTP期限・カスタムSMTP | checklist 必須 | 半日 |
| 6 | security.txt＋通報窓口＋IPA届出手順 | 外部発見者の受け皿 | 2時間 |
| 7 | インシデント対応手順書（速報3〜5日） | 26条報告期限 | 1日 |
| 8 | PITR（DB 4GB超または有料50社超で） | RPO 2分、月$100 | 1時間 |
| 9 | 利用者向けMFA（管理者ロールのみ aal2） | 管理者保護 | 2〜3日 |
| 10 | 監査ログ（Team以上）または自前の操作ログ | 争いの証跡 | 2日 |

## 不確実な点（専門家確認）
- 【弁護士】「規約改定」ではなく「新契約」とする整理、告知期間（30/60/90日）、賠償上限の月数、個人事業主契約での特商法適用の線引き。
- 【弁護士】運営者が「委託を受けて個人データを取り扱う者」に当たるか、LINE 連携時の提供/委託の整理。
- 【税理士】請求書自社発行時の電帳法対応・インボイス・保存7年との整合。
- 【未確認】経産省準則 I-2-2 本文、Vercel/Apple/Google/LINE の完全なサブプロセッサ一覧、2027年特商法改正の内容。
