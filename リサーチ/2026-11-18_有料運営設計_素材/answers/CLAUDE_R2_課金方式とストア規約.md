# Claude Code 調査班 R2 — 課金方式の比較材料（確認日 2026-11-18・実回答の保存）

## 結論
**Web 契約を主（会社単位の月額を Stripe 等で Web 決済、アプリは契約済み会社のログイン専用）を勧める。IAP は置かない。** 条件は次の 4 つ。
1. アプリ内に購入ボタン・価格表示・「Web で買えます」等の誘導を一切置かない（Apple は米国以外で CTA 禁止、Google も「他の支払い方法へ誘導」禁止）【確認】
2. 販売対象を「組織（会社）」に限定する。Apple 3.1.3(c) は「単独ユーザー・消費者・家族向け販売は IAP 必須」と明記しているため、一人親方向けの個人プランをアプリで案内すると審査リスクが上がる【確認】
3. 契約・プラン変更・解約・領収書は全て Web（Stripe カスタマーポータル等）で完結させ、アプリは「ログインすると契約状態に応じて使える」だけにする
4. 課金開始前に、適格請求書発行事業者の登録要否と消費税の取り扱いを税理士に確認する（免税事業者なら登録で課税事業者になる）

IAP 主を選ぶ理由があるのは「個人・単独ユーザーにも売る」場合のみ。その場合も日本では IAP 併設が必須のため、Web 契約と二重運用になる。

## 1. Apple App Store Review Guidelines【確認】
- 3.1.1: 機能解放（サブスク含む）は IAP 必須。
- 3.1.3 冒頭: 「次に挙げるアプリでは、アプリ内購入以外の購入方法を利用することができます。…アプリ内購入以外の購入方法の利用をアプリ内でユーザーに促すことは許可されません。アプリ外では…コミュニケーションを送信することは認められます」
- 3.1.3(c) エンタープライズサービス（本案件の根拠条項）: 「従業員や学生向けに組織またはグループがデベロッパから直接購入するアプリの場合（たとえば業務用データベースや授業管理ツールなど）、エンタープライズユーザーが以前購入したコンテンツやサブスクリプションを利用できるようにすることは許可されています。一般の消費者、単独ユーザー、家族向けの販売の場合は、アプリ内購入を使用しなければなりません」
- 3.1.3(b) マルチプラットフォーム: IAP 併設が条件→本案件には不向き。
- 3.1.3(f) 無料スタンドアロン: VoIP・クラウドストレージ・メール・Web ホスティングに限定列挙。予定表・日報は該当しない【推計】。
- 出典: https://developer.apple.com/jp/app-store/review/guidelines/ 、英語版 https://developer.apple.com/app-store/review/guidelines/

**日本（スマホソフトウェア競争促進法）後の Apple**【確認】
- 法は 2025-12-18 全面施行。公取委が 2025-03-26 に Apple Inc.・iTunes 株式会社・Google LLC を指定（https://www.jftc.go.jp/msca/index.html）。
- iOS 26.2 以降、日本ストアで (a) 代替決済事業者による IAP、(b) 外部購入リンク、(c) 代替アプリマーケットが可能。ただし代替決済・外部リンクを置く場合は Apple IAP を同等の目立ち方で併設必須、開示シート必須、月次取引報告義務。
- 手数料（日本ストア）: App Store 手数料 21%（Small Business Program・2 年目以降のサブスクは 10%）+ Apple 決済処理 5%（IAP 利用時のみ）→ IAP 合計 26%／SBP なら 15%。外部リンク経由は Store Services fee 15%（SBP 等 10%、リンクタップ後 7 日以内の購入に課金）。
- 出典: https://developer.apple.com/jp/support/payment-options-on-the-app-store-in-japan/ 、https://developer.apple.com/jp/support/app-distribution-in-japan/ 、https://developer.apple.com/app-store/small-business-program/

## 2. Google Play 支払いポリシー【確認】
- デジタル商品・サブスク・業務生産性ソフトは Play 課金必須。ただし核心は第 4 条「アプリ内で Play 以外の支払い方法に誘導してはならない」（https://support.google.com/googleplay/android-developer/answer/9858738）。
- FAQ: 「Can I offer a consumption-only (reader) app on Google Play? — Yes.」（起動時にログインし、他所で購入したサービスを使う形を明示的に許容）。決済ページへの直リンクは不可（https://support.google.com/googleplay/android-developer/answer/10281818）。
- B2B/企業向けの明示的な例外条項は無い。消費専用アプリ扱いで足りる【推計】。
- 日本の外部決済プログラム: 手数料 10%（サブスク）・20%（その他）。2026-09-30 で新規受付終了、2027-03-31 で廃止、後継は billing choice program（https://support.google.com/googleplay/android-developer/answer/16787536）。
- 新料金（日本は 2026-09-30 適用）: サービス手数料 サブスク 10%／その他 20% + Play 課金利用時の課金手数料 5%。外部 Web リンク経由は課金手数料なし（https://support.google.com/googleplay/android-developer/answer/112622）。

## 3. 決済手数料【確認・各公式料金ページ】
| 手段 | 料率 | 備考 |
|---|---|---|
| Apple IAP（日本） | 26%（SBP 15%） | 返金・税・顧客対応は Apple |
| Apple 外部リンク | 15%（SBP 10%）+ 自社決済手数料 | IAP 併設・報告義務 |
| Google Play 課金（日本） | サブスク 15%（10%+5%） | 2026-09-30 以降 |
| Google 外部リンク | 10%（サブスク） | Play 課金併設 |
| Stripe カード | 3.6% | Billing +0.7%、Invoicing +0.4%/請求書、Tax +0.5% |
| Stripe 銀行振込 | 1.5% | 返金 ¥250。send_invoice のみ（顧客が毎回振込） |
| Stripe コンビニ | 3.6%（最低 ¥120） | 上限 ¥300,000、継続課金非対応 |
| PAY.JP スタンダード | 3.3%、月額 0 円 | 入金ごと振込 ¥250、定期課金込み |
| Square | オンライン/サブスク 3.6%、請求書 3.25% | 月額 0 円 |
| GMO-PG | 個別見積 | 継続課金・バーチャル口座対応 |
出典: https://stripe.com/jp/pricing 、https://docs.stripe.com/payments/bank-transfers 、https://docs.stripe.com/payments/konbini 、https://pay.jp/plan 、https://squareup.com/jp/ja/pricing 、https://www.gmo-pg.com/service/mulpay/

## 4. 消費税・インボイス【確認／税理士確認必須】
- 国内事業者が国内顧客へ有償で行う役務提供は課税対象（No.6105）。
- 基準期間の課税売上高 1,000 万円以下は免税。ただし適格請求書発行事業者の登録を受けると納税義務は免除されない（No.6501）。
- 適格請求書の記載 6 項目。発行できるのは登録事業者のみ。
- 2 割特例は「令和 8 年 9 月 30 日までの日の属する課税期間」で終了。買手側の経過措置は令和 8 年 10 月 1 日から 70%、令和 10 年 10 月 1 日から 50%、令和 12 年 10 月 1 日から 30%、令和 13 年 10 月 1 日から控除不可【確認】。
- 少額特例（税込 1 万円未満、買手の基準期間課税売上高 1 億円以下）は令和 11 年 9 月 30 日まで。月額数千円の SaaS は買手側でインボイス不要となる余地【推計】。
- Stripe Invoicing: 「JP TRN」を登録すれば請求書は適格請求書、領収書は適格簡易請求書として使える。税率ごとの表示・端数処理の設定が必要。
- IAP の場合、売上は Apple/Google 経由となり、顧客に自社の適格請求書を渡せない。B2B では致命的になりうる【推計】。
- 出典: https://www.nta.go.jp/taxes/shiraberu/taxanswer/shohi/6105.htm 、…/6501.htm 、…/6498.htm 、https://www.nta.go.jp/taxes/shiraberu/zeimokubetsu/shohi/keigenzeiritsu/pdf/0026004-066_02.pdf 、https://stripe.com/jp/guides/best-practices-for-setting-up-invoicies-in-japan

## 5. 「Web 契約＋アプリはログインのみ」の実例【確認】
1. freee 会計: 「法人プランの場合は、モバイルアプリからの新規購入、契約更新、プラン変更はできません」 https://support.freee.co.jp/hc/ja/articles/115000703043
2. kintone: 購入は Web ストア、モバイルアプリはログインのみ。 https://kintone.cybozu.co.jp/price/
3. Slack: プラン変更はデスクトップから。 https://slack.com/intl/ja-jp/help/articles/48764458651795
4. Basecamp: 請求はオーナーが Web の Adminland で。 https://5.basecamp-help.com/article/1136-owner-and-admin-actions
5. 弥生: プラン変更はマイポータル（Web）。 https://support.yayoi-kk.co.jp/faq_Subcontents.html?page_id=306

## 6. Supabase の購読状態パターン【確認】
- Edge Function での Stripe Webhook: 生ボディと Stripe-Signature を constructEventAsync で検証、失敗は 400。verify_jwt = false で配備。 https://supabase.com/docs/guides/functions/examples/stripe-webhooks
- Stripe Sync Engine（公式統合、2025-12-19）: stripe.customers / subscriptions / prices 等を Postgres に同期、Webhook と定期バックフィルを自動設定。 https://supabase.com/blog/stripe-sync-engine-integration
- RLS: 多テナントは security definer 関数で所属一覧を返し using (id in (select ...))。service_role は RLS を bypass するため Webhook 側の書込専用に。 https://supabase.com/docs/guides/database/postgres/row-level-security
- 本案件への写像【推計】: companies(stripe_customer_id)、company_members、subscriptions(company_id, status, current_period_end)。業務テーブルの RLS は「所属会社の subscriptions.status in ('active','trialing')」を security definer 関数で判定。

## 比較表
| 観点 | IAP 主 | Web 契約主（Stripe カード） | Web 契約主（請求書・振込） |
|---|---|---|---|
| 手数料 | 15〜26% | 約 4.3% | 1.5%〜0 |
| 工数 | StoreKit/Play Billing、2 ストア審査、日本は IAP 併設・報告義務 | Checkout/Portal/Webhook/RLS | 請求書発行・入金照合・督促 |
| 審査リスク | 低 | 中（3.1.3(c) 該当性、誘導ゼロの徹底） | 同左 |
| 返金主導権 | Apple/Google | 自社 | 自社 |
| 税務 | 顧客へ自社インボイス不可 | 自社が適格請求書発行 | 同左 |
| 向く対象 | 個人・単独ユーザー | 会社契約 | 会社契約で振込希望先 |

## 不確実な点
- Apple 日本の外部リンクに Core Technology Commission 5% が追加で掛かるか（2 ページで記載が異なる）。
- Google 日本の課金手数料 5%: 日本単独の注記は未確認。
- Apple 3.1.3(c) の運用実態（審査で「組織販売のみ」をどう証明するか）。
- IAP 売上の消費税区分。税理士確認事項。
- 一人親方向け個人プランを設ける場合は IAP 併設が必要になる可能性が高い【推計】。
