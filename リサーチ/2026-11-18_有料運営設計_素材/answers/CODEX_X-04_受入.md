**不合格（実施順6の受入条件未達）**

YOTEI-OPS-20261118／X-04。指定資料とRPC **88本すべての本文**を読み、作者とは別担当で点検しました。製品コードの編集、本番操作、試験スクリプトの実行はしていません。

**漏えいが成立したという判定ではありません。** 入口の網羅性、補助関数内の会社照合、実行試験の証拠が不足しています。文書7本は案として概ね整合していますが、公開前の修正が必要です。

確認できた集計は、関数216本、SECURITY DEFINER 174本、authenticatedのEXECUTE記載あり95本、そのうちSECURITY DEFINER **88本**です。policy **19本すべてがSELECT**という点はTSVで裏付きます。文書7本には、置き字以外の個人名・個人メール・電話番号・APIキー・復旧コードの混入は見当たりませんでした。

受入前の修正点は次の12件です。

1. **`ENTRY_LEDGER_prod_20261118.md:6・11`／`rpc_auth_secdef_95.txt` → 本数と実行可能性を訂正する。**  
   「SECURITY DEFINER 95本」を**88本**へ修正。残る7本はSECURITY INVOKERです。また、PUBLIC:EXECUTEはトリガ関数らしき3本にあり、「anonは2本だけ」は実効権限の再確認が必要です。schema USAGE・戻り型・トリガ登録先を添え、EXECUTE権限とHTTP RPCからの呼出しを区別してください。

2. **`ENTRY_LEDGER_prod_20261118.md:5〜9`／TSV全体 → 「書き込みはRPCだけ」を限定し、未調査入口を明記する。**  
   TSVには、public以外のschema、公開schema設定、各表のRLSフラグ、view／materialized viewの検索範囲、Realtime、`storage.objects`のpolicy、GraphQL、トリガ紐付けの証拠がありません。Edge別入口との記述も整理が必要です。19表にはTRUNCATE grantもあり、これはRLSの対象外です。HTTPから実行可能と確認したわけではありません。[PostgreSQL公式仕様](https://www.postgresql.org/docs/current/ddl-rowsecurity.html)  
   また、最終報告の「policyあり20表」と今回の19表を再照合してください。`tenant_memberships`には本人一致のOR分岐があり、「全件tenant_idに束縛」という説明にも例外があります。

3. **`XTENANT_STATIC_CHECK_20261118.md:6・11・18` → 確認済みと未提示を分ける。**  
   `can_view_business`・`can_view_wages`・`can_write_business`・`site_library_can_read`は、本文で**呼出本人・所属会社・会員status=active**を確認しています。`can_view_money`も提示済み関数を経由します。  
   一方、**`member_caller_role`・`master_is_admin`・`app_receipt_gate_base`は未提示**です。`app_receipt_gate`・`app_money_admin`も未提示。`schedule_legacy_repair`の認可は、ロック用と思われる`master_hold_member`だけで説明せず、未提示の` schedule_legacy_repair_allowed`を確認してください。「5系統への追加で大半を覆える」は依存関係表を添えるまで未確定です。

4. **`rpc_defs_prod_20261118.sql`の対象ID検査 → 次の疑いを補助関数本文で解消する。**  
   **いずれも他社操作成立の断定ではなく、不確実な箇所です。**

   | 関数・箇所 | 未確認の対象と修正案 |
   |---|---|
   | `schedule_save`:2554・2574・2585 | payload内のsite／worker／material／machine等。`schedule_payload_error`・`schedule_apply_resources`を提示 |
   | `report_save`:2063・2072・2085 | schedule／site／doc内参照。`app_report_payload_error`を提示 |
   | `master_*`:968・1007・1104・1148 | `master_row`・`master_usage`・`master_write`内部の会社照合を提示 |
   | `member_link_worker`:1169・1174 | workerの会社付きロック後に存在確認せず補助関数へ進む。`app_link_worker`の拒否条件を提示 |
   | 原価表・見積・台帳保存:218・330・745・836・917・930 | `app_site_ok`、台帳の`app_juchu_error`を提示 |
   | `pipeline_save`:1467・1474 | `estimate_id`は会社照合せず文字列保存。識別子の用途と後続参照時の会社照合を確認 |

   予定・日報本体、masterの直接DELETE／UPDATE、pipelineのsite／workerには会社条件を確認できています。これらを一括して「無照合」と扱わないでください。

5. **`rpc_defs_prod_20261118.sql`の戻りJSON・認可前処理 → 子情報と副作用まで確認する。**  
   `schedule_json`、`app_report_json`、`master_out`／`master_usage`、`site_pipeline_items`、各`app_*_json`、`*_request_prior`が未提示です。内部JOINや保存済み応答に会社条件がなければ、一覧・`current`・再送JSONへ他社情報が混ざる余地があります。  
   `site_library_rpc:2827`の存在判定もtenant条件がなく、ID一意制約・複合FKの確認が必要です。ただし、返却するversions自体には会社条件があります。領収書の期限処理も認可判定より先に呼ばれるため、**拒否応答でも先行更新がないか**確認してください。

6. **`tests/xtenant-check.cjs:49〜52・98〜122` → 有効な成功対照と実在fixtureを用意する。**  
   ownerのpasswordログインだけでは`session_verified()`を満たさず、会社分離と無関係に全面拒否され得ます。同社操作の成功を先に確認し、6役割・停止会員・read_only会社・失効セッションを区分してください。`reportB`はRPCが使う`app_reports`ではなく`daily_reports`に作られ、invite等は未登録UUIDです。作成失敗をnullにして試験を飛ばす処理も修正が必要です。

7. **`tests/xtenant-check.cjs:55〜76・126〜136` → テナント引数と対象IDを独立して組み合わせる。**  
   現在は`JWT=A／p_tenant=B`が中心です。重要な**`JWT=A／p_tenant=A／対象ID=B`**を追加してください。schedule／report／worker／site／idだけでなく、payload内参照・関連行・再送request IDも対象です。会社引数のない本人向け関数まで「すべて拒否」とする期待値も見直してください。

8. **`tests/xtenant-check.cjs:133〜169` → HTTP判定を、内容・状態の検証へ変更する。**  
   `status >= 400`は500も拒否扱いにします。入力不正・RPC不存在・内部故障は認可拒否と分けてください。200のnull／false／空／errorも、変更なしの証拠にはなりません。  
   **200の`result:ok`は現在CHECKとなり、自動合格ではありません。** ただしCHECKでも成功終了し、他社データの内容照合もありません。全JSONと操作前後の対象・子行・受付記録を比較し、違反・未検証で失敗終了させてください。現在の残存件数だけでは不正更新を検出できません。

9. **`docs/05_委託先と所在国の一覧_案.md:7・27` → 未確認事項の断定を除く。**  
   本番リージョン未確認なのに、PP文案が「Supabase東京で保存」「各国制度を把握済み」と断定しています。契約・設定・調査記録と一致させてください。国を特定できない場合は、不明の旨・理由・参考情報を記載する整理が必要です。[個人情報保護委員会 Q10-25](https://www.ppc.go.jp/all_faq_index/faq1-q10-25/)

10. **`docs/04_事故対応手順_案.md:18〜26` → 法定条件と本件への当てはめを分ける。**  
    速報は「速やかに、目安として概ね3〜5日以内」とし、固定の猶予に見える表現を修正。対象には滅失・毀損・発生のおそれも含めます。委託先例外の法26条1項ただし書・規則9条と通知要件を記載し、**本件が例外に該当するか**を弁護士確認へ残してください。本人通知の担当も例外成立前後で整理が必要です。[個人情報保護委員会 通則GL](https://www.ppc.go.jp/personalinfo/legal/guidelines_tsusoku/)

11. **`docs/01_無料試用の約束書_案.md:35・39` → バックアップ削除と秘密保持の例外を定める。**  
    「終了30日後削除」が、06の独立dump・Storage同期の保存期間と連動していません。保存期限、期限後削除、復元時の削除再適用を明記してください。秘密保持には合意済み委託先、法令による開示、事故報告に必要な開示の扱いを加え、弁護士確認へ回します。

12. **`docs/06_運営アカウントの安全設定_手順.md:47〜52` → 隔離復元の合格条件を追加する。**  
    件数と写真メタ情報だけでは復元成功を証明できません。Storage実体の復元・閲覧・ハッシュ照合、会社間権限の再確認、本番向け通知・Webhook・定期処理の遮断を加えてください。Storage実体がDBバックアップに含まれない点は公式仕様と整合しています。[Supabase復元仕様](https://supabase.com/docs/guides/platform/clone-project)

本人確認待ちと弁護士確認要の区分は概ね妥当です。03のsecurity.txtはRFCの基本構成と整合しますが、窓口・URLは置き字、Policy本文と受付公開は未完了です。[RFC 9116](https://www.rfc-editor.org/rfc/rfc9116)

次は、補助関数・入口設定の証拠、修正版の隔離試験結果、修正文書を揃えた版を再受入する段階です。**社外テスターの実データ受入は、現時点では合格にできません。**