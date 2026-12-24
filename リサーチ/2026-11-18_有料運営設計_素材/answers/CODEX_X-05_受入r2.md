**不合格（X-05：静的点検にも未解決事項があり、実施順6の受入条件未達）**

| # | X-04の指摘 | 対応状況 | 再点検結果 |
|---|---|---|---|
| 1 | 本数・実効権限 | 一部 | 88本への訂正とEXECUTE／HTTP公開の区別は反映。schema USAGE・戻り型・トリガ登録先の証拠は不足。 |
| 2 | 入口の限定・網羅性 | 一部 | 未調査入口・TRUNCATEを追記。ただしRLS有効フラグ等の裏付けが不足し、旧「20表」も残る。 |
| 3 | 認可補助関数 | 一部 | 未提示だった認可6関数は確認できた。「基本8本でほぼ全部を覆う」という依存関係の証明は未完了。 |
| 4 | 対象ID・payloadの会社照合 | 一部 | site・worker・見積等の照合を確認。資源参照、日報doc、master関連ID、pipelineの見積参照は残る。 |
| 5 | 戻りJSON・再送・認可前副作用 | 一部 | 親行と主要な子行・再送受付の照合は進展。再委譲先と領収書の期限更新本文が不足。 |
| 6 | 成功対照・実在fixture | 一部 | 対照呼出しとA側fixtureを追加。検証済みセッション・6役割・状態別試験・実在参照の保証は不足。 |
| 7 | 会社引数と対象IDの独立組合せ | 一部 | 2組合せを追加。有効payload、関連行、使用済みrequest ID、本人向けRPCの期待値は不足。 |
| 8 | 内容・前後状態・失敗終了 | 一部 | 5xx・CHECK・B側変更を失敗扱いへ変更。入力不正、対照不成立、比較取得失敗が通過し得る。 |
| 9 | 保存国等の未確認断定 | 対応済み | 「東京保存」「制度把握済み」の断定を除去。契約・設定確認と公表版の完成は未了。 |
| 10 | 事故報告の条件・担当 | 一部 | 対象・例外要件・担当を追記。ただし弁護士回答を3〜5日まで待つように読める分岐が残る。 |
| 11 | バックアップ削除・秘密保持 | 一部 | 秘密保持例外と削除条項を追加。保持期間の計算と再削除時点に不整合。 |
| 12 | 隔離復元の合格条件 | 対応済み | Storage実体・閲覧・ハッシュ・権限・外向き処理遮断を追加。実訓練の証拠は未提出。 |

YOTEI-OPS-20261118／X-05。指定資料、RPC88本・補助36本の本文を点検しました。製品コード・本番は変更していません。試験スクリプトは構文検査のみ合格し、**実行試験は未実施**です。#9・#12の「対応済み」は、前回要求した文案・合格条件の追加を指します。

集計は、関数216本、SECURITY DEFINER174本、authenticatedのEXECUTE記載95本、そのうちSECURITY DEFINER88本、SELECT policy19本で一致しました。

補助36本の確認結果は次のとおりです。行番号は [rpc_helpers_prod_20261118.sql](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/rpc_helpers_prod_20261118.sql) です。

○＝本文または提示済み委譲先に照合条件を確認、×＝その関数では確認できない、―＝対象外。**×だけで脆弱性成立を意味しません。** 内部補助関数では呼出元の認可と合わせて判断します。activeは会員の`status='active'`です。

| 関数・根拠行 | 本人／所属／active | 対象行tenant | 確認範囲・限定 |
|---|:---:|:---:|---|
| `app_juchu_error`：24 | ×／×／× | ○ | 見積の会社・現場・未削除を照合 |
| `app_link_worker`：40 | ×／×／× | ○ | worker不在を拒否。本人認可は呼出元 |
| `app_money_admin`：58 | ○／○／○ | ― | 基本認可関数の合成 |
| `app_receipt_gate`：71 | ○／○／○ | ○ | base経由＋本人・同社の同意 |
| `app_receipt_gate_base`：89 | ○／○／○ | ― | 書込権限＋本人セッション・期限 |
| `app_receipt_hold_member`：106 | ○／○／× | ○ | 所属行のロックのみ。認可判定ではない |
| `app_report_hold_member`：118 | ○／○／× | ○ | 同上 |
| `app_report_json`：132 | ×／×／× | ○※ | author名の会社条件。入力行・doc加工は別確認 |
| `app_report_payload_error`：166 | ×／×／× | ○※ | schedule・siteを照合。doc委譲先は未提示 |
| `app_report_request_prior`：185 | ○／○／○ | ○ | 会社・本人・hash・現在権限、現在行から再構築 |
| `app_site_ok`：212 | ×／×／× | ○ | 同社・未削除site |
| `can_view_business`：223 | ○／○／○ | ― | 会社active／read_only |
| `can_view_money`：239 | ○／○／○ | ― | 提示済み認可関数の合成 |
| `can_view_wages`：250 | ○／○／○ | ― | 会社active／read_only＋役割 |
| `can_write_business`：266 | ○／○／○ | ― | 会社active限定 |
| `forbid_tenant_change`：282 | ―／―／― | ― | tenant変更阻止。登録先は未確認 |
| `has_role`：296 | ○／○／○ | ― | 本人・所属・役割 |
| `is_member`：312 | ○／○／○ | ― | 本人・所属 |
| `master_hold_member`：328 | ○／○／× | ○ | 所属行のロックのみ |
| `master_is_admin`：339 | ○／○／○ | ― | 書込権限＋owner／office |
| `master_out`：360 | ×／×／× | ○※ | worker_privateを照合。入力行・権限フラグは呼出元 |
| `master_request_prior`：382 | ○／○／○ | ○ | 会社・本人・hash・現在認可で再構築 |
| `master_row`：408 | ×／×／× | ○ | 動的SQLもtenant・idを束縛 |
| `master_usage`：424 | ×／×／× | ○ | 各対象照会に会社条件 |
| `master_write`：487 | ×／×／× | ○※ | 更新本体は照合。client_id／vendor_id参照先は未確認 |
| `member_caller_role`：590 | ○／○／○ | ― | 会社もactive限定 |
| `schedule_apply_resources`：607 | ×／×／× | ○※ | 子行は会社・予定一致。資源参照先の検査は別 |
| `schedule_can_view_unclassified`：638 | ○／○／○ | ― | 基本認可関数の合成 |
| `schedule_json`：653 | ×／×／× | ○※ | 本体・site・resources一致。legacy_notesは未確認 |
| `schedule_legacy_repair_allowed`：669 | ○／○／○ | ― | 書込・管理者・閲覧権限の合成 |
| `schedule_payload_error`：690 | ×／×／× | ○※ | site・既存子行を照合。資源検査の委譲先は未提示 |
| `schedule_request_prior`：754 | ○／×／× | ○※ | 会社・本人・hash。現在認可は入口依存、再構築先未提示 |
| `session_verified`：769 | ×／―／― | ― | AMRまたは本人login_codes。単独の本人・所属認可ではない |
| `site_library_can_read`：787 | ○／○／○ | ― | 基本認可＋active worker |
| `site_pipeline_items`：802 | ×／×／× | ○※ | 親行の会社条件。row_jsonは未提示 |
| `touch_updated_at`：812 | ―／―／― | ― | 日時更新のみ。登録先は未確認 |

※は表に記載した範囲だけの確認です。次の不足が残ります。

- **#4**：`schedule_resource_value_error`、`app_report_doc_error`、`master_payload_error`が未提示です。資源worker／material／machine、日報doc、masterのclient／vendor参照まで照合済みとは判断できません。
- **#5**：`schedule_notes_json`、`schedule_request_reproject`、`site_pipeline_row_json`、`app_report_strip_money`と、原価・見積・銀行台帳・台帳設定・領収書・承認・工種のJSON関数が未提示です。
- **#5**：`app_receipt_expire`／`app_receipt_expire_one`／`app_receipt_lock_ctx`も未提示です。認可前の呼出しがあるため、拒否応答で先行更新がないことは未確認です。
- `schedule_json`・`app_report_json`自身には会員activeの判定がありません。静的点検文書の「tenant_idとstatusの条件つきで組み立て」は修正が必要です。

**`pipeline_save.estimate_id`は、未確認事項として残す記録は妥当ですが、#4完了にはできません。** 保存時に会社照合がないことは確定しており、不確実なのは後続用途です。「DB参照しない外部ラベル」という設計・全利用箇所の証拠、または参照時の会社照合が必要です。根拠：[RPC本文：1467行](/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/rpc_defs_prod_20261118.sql:1467)。

試験スクリプトr2に残る判定基準の抜けは、次の5件です。

- **成功対照が成功を証明しない**：126行は200で拒否語がなければ成功とし、`invalid`・`not_found`・null・falseも通過し得ます。passwordログインのみで、必須対照の不成立も一部なら終了コード0になり得ます。
- **入力不正を拒否成功に数える**：81行の共通payloadは予定・日報の仕様を満たしません。94行は`invalid`を拒否扱いとし、`invalid-input`も終了失敗に含めていません。
- **実在する参照別ケースが不足**：旧日報表へのfallback、未登録の汎用ID、毎回新規のrequest IDが残ります。関連子行・payload参照・再送と、本人向けRPCの個別期待値が必要です。
- **漏えい判定と証拠保存が不完全**：4xx本文にB情報があっても失敗になりません。保存応答は先頭部分だけで、A側fixtureにもBマーカーを使用します。
- **比較取得失敗が一致扱いになる**：`ORDER BY x.id`で取得できない表を`ERR`へ変換し、前後とも`ERR`なら通過します。全試験一括のB側比較だけでは、途中変更の相殺やA側への混入も検出できません。

実行試験なしで到達できる最上位は、**「条件付き＝静的点検は合格、実行による受入は保留」**です。現在版は静的な不足も残るため、そこには未到達です。条件は次のとおりです。

1. 入口・依存関数・参照用途の未確認を解消し、試験判定と文書の不整合を修正する。
2. Docker復旧後、検証済みセッション、複数会社、6役割、停止会員、read_only会社、失効セッションで試験する。必須対照不成立・入力不正・比較取得失敗を未検証として残さない。
3. 会社分離に加え、実施順6の**復元・退出・持出し**を独立検証し、完全応答・操作前後・復元結果の証拠を提出する。

条件付きでも実施順6の完了や社外テスターの実データ受入は認めません。

直すべき点は、以下の8件です。

| # | ファイル名：箇所 | 修正案 |
|---|---|---|
| 1 | `ENTRY_LEDGER`：5・6・24／`SCHEMA_SUMMARY`：8／最終報告：83・99／`docs/00`：27 | 88 DEFINER＋7 INVOKER、19表へ統一。入口の未調査範囲・本人一致OR例外・現在の対応状況を整理し、RLSフラグ・schema権限・戻り型・トリガ登録先の証拠を添付する。 |
| 2 | `rpc_helpers`／`XTENANT_STATIC_CHECK`：14〜32／`rpc_static_check.tsv` | 未提示の検査・JSON・期限処理関数を追補。88入口から末端までの依存表を作り、ロック・認可・対象照合・JSON生成を区別する。 |
| 3 | `rpc_defs`：1467・1474・2827 | estimate_idの用途・後続照合、site_libraryのID一意制約・複合FKを提示する。証明できなければ製品実装担当へ会社条件の修正を依頼する。 |
| 4 | `xtenant-check.cjs`：72〜83・111〜128 | RPC別の有効payload・実在fixture・成功期待値・役割／状態別ケースを定義し、B参照だけを独立して差し替える。 |
| 5 | 同：86〜96・125〜126・150〜160 | 成功・認可拒否・入力不正・故障・未検証を分離。必須対照不成立・未検証・漏えいは1件でも非0終了にする。 |
| 6 | 同：59・66〜70・117・131・148・153 | A/B別マーカー、完全応答保存、主キーに応じた取得、取得失敗時の中断、ケース単位の関連状態比較へ変更する。 |
| 7 | `docs/04`：34 | 弁護士照会と判明分の速やかな報告を並行させ、3〜5日を回答待ちの期限にしない。公式GLも、把握している内容を速やかに報告する整理です。[個人情報保護委員会・通則GL](https://www.ppc.go.jp/personalinfo/legal/guidelines_tsusoku/) |
| 8 | `docs/01`：37〜40／`docs/06`：41・49 | 保持期間は独立した各保存期限の最大値に統一し、「日次7日＋月次期限」との不一致を解消。復元後の再削除時点を統一し、外向き処理の遮断を復元前の必須条件にする。 |