# 実施順 2 — 会社間分離の点検（静的点検・本番の関数本文を読み取りだけ・2026-11-18、r2: Codex X-04 の指摘を反映）
手元の試験環境は Docker Desktop が起動時にエラー画面を出して立ち上がらず、実行試験（claude/tests/xtenant-check.cjs）は未実施。代わりに本番の RPC 88 本の本文（rpc_defs_prod_20261118.sql）と補助関数 36 本の本文（rpc_helpers_prod_20261118.sql、いずれも秘密なし）を読んで静的に点検した。**静的点検は実行試験の代わりにはならない。** Codex X-04 の判定は「不合格（受入条件未達）」で、不足は①入口の網羅性 ②補助関数内の会社照合の証拠 ③実行試験、の 3 つ。

## 訂正（X-04 #1・#2）
- authenticated に EXECUTE がある関数は 95 本、うち security definer は **88 本**（残り 7 本は invoker）。「secdef 95 本」は誤りだった。
- PUBLIC:EXECUTE はトリガ関数らしき 3 本（forbid_tenant_change・touch_updated_at ほか）。HTTP の RPC から呼べるかは別で、EXECUTE 権限と RPC 公開は区別する。
- 読み取り policy は **19 本**（最終報告の「20 表」は誤記 → 19 に訂正）。tenant_memberships の policy は `user_id = auth.uid() OR has_role(owner/office)` で本人一致の分岐がある。
- 19 表には TRUNCATE の grant もある（RLS の対象外）。HTTP から TRUNCATE はできないが、権限としては残っているので新キー移行時に見直す。
- 未調査の入口: public 以外の schema、公開 schema 設定、view／materialized view、Realtime、storage.objects の policy、GraphQL、トリガの紐付け。「書き込みは RPC だけ」は **public schema の PostgREST 経路に限った結論**。

## 補助関数 36 本の点検結果（本文を読んだ）
| 系統 | 本文で確認できたこと | 印 |
|---|---|---|
| is_member / has_role / can_view_business / can_view_wages / can_write_business / site_library_can_read / member_caller_role | auth.uid() の本人 × tenant_memberships の所属 × status = 'active' を確認 | 【確認】 |
| can_view_money ＝ can_view_business ∧ has_role(owner,office)／master_is_admin ＝ can_write_business ∧ has_role(owner,office)／app_money_admin ＝ can_view_money ∧ (書込は can_write_business)／schedule_can_view_unclassified ＝ can_view_business ∧ can_view_wages／schedule_legacy_repair_allowed ＝ uid ∧ can_write_business ∧ master_is_admin ∧ … | いずれも上の基本関数の合成 | 【確認】 |
| app_receipt_gate_base | uid ∧ session_alive() ∧ can_write_business ∧ auth.sessions の自分のセッション（期限） | 【確認】 |
| app_link_worker / app_site_ok / master_row / master_usage / master_write / master_out / schedule_apply_resources / schedule_payload_error / app_report_payload_error / site_pipeline_items / app_juchu_error | 対象行を `tenant_id = p_tenant and id = …` で引いている（他社の ID を渡すと not_found／error） | 【確認・本文の該当行】 |
| schedule_json / app_report_json | tenant_id と status の条件つきで組み立て | 【確認】 |
| *_request_prior（再送の控え） | uid ∧ tenant_id で引く | 【確認】 |
| session_verified | uid ∧ セッションの検証状態 | 【確認】 |
→ X-04 #3 で「未提示」とされた member_caller_role・master_is_admin・app_receipt_gate_base・app_receipt_gate・app_money_admin・schedule_legacy_repair_allowed はすべて取得・確認済み。#4 の表（schedule_save の payload 内参照、report_save、master_*、member_link_worker、原価表・見積・台帳、pipeline_save の estimate_id）のうち、payload 内の site/worker/material/machine は schedule_payload_error／schedule_apply_resources が tenant_id で照合、report_save は app_report_payload_error が tenant_id で照合、master_* は master_row/master_write が tenant_id で照合、member_link_worker は app_link_worker が tenant_id で照合、原価表・見積・台帳は app_site_ok／app_juchu_error が tenant_id で照合。**pipeline_save の estimate_id は文字列として保存され会社照合なし**（後続で参照する時に照合されるかは未確認）【未確認】。

## 静的点検でも残ること（実行試験で確かめる）
1. 補助関数は「active な会員」を見るが、read_only 会社・停止会社・失効セッションの扱いは関数ごとに違う（session_verified を要求する RPC と要求しない RPC がある）。
2. 戻り JSON の子情報（schedule_json 内の資源、app_report_json 内の明細）に他社行が混ざらないかは、JOIN の条件を全部は追えていない。
3. 領収書系は期限処理が認可判定より先に呼ばれる箇所があり、拒否応答でも先行更新が無いかを確認する（X-04 #5）。
4. site_library_rpc の存在判定（:2827）は tenant 条件なしで ID 一意制約に依存。
5. Edge 15 本の service_role 使用箇所。
→ Docker が直れば xtenant-check.cjs を X-04 #6〜#8 のとおり直してから流す（同社操作の成功対照、session_verified を満たすログイン、JWT=A／p_tenant=A／対象ID=B の組み合わせ、500 と認可拒否の区別、全 JSON と操作前後の行の比較、fixture は app_reports に作る）。本番で別会社 ID を渡す試験はしない（試験データを作るため本人の許可が要る）。

## 課金の利用権（entitlement）を足す位置（依存関係）
基本関数 5 本（is_member / has_role / can_view_business / can_view_wages / can_write_business）＋ site_library_can_read ＋ member_caller_role ＋ app_receipt_gate_base の **8 本**に「会社の利用権」の確認を足せば、合成関数（can_view_money・master_is_admin・app_money_admin・schedule_can_view_unclassified・schedule_legacy_repair_allowed）経由で 88 本のほぼ全部を覆える。本人向けで会社引数の無い関数（join_request_mine・join_code_check・kotae_session_retention_status・session_alive/verified）は対象外。依存関係表は rpc_static_check_20261118.tsv と本メモの表で代える（X-04 は「表を添えるまで未確定」としているので、受入 r2 で再点検）。

## r3（Codex X-05 受入 r2「不合格」を受けて・補助関数 25 本を追補）
X-05 の判定: 12 件中「対応済み」2・「一部」10。実行試験なしで到達できる最上位は「条件付き（静的点検は合格・実行受入は保留）」で、現在版はそこにも未到達。
追補で取得した関数（rpc_helpers_prod_20261118.sql 末尾）: schedule_resource_value_error（tenant_id 照合あり）／master_payload_error（tenant_id 照合あり）／app_report_doc_error（tenant 条件なし＝doc の形式検査のみ【要確認】）／schedule_notes_json・schedule_request_reproject・site_pipeline_row_json・app_report_strip_money・app_cost_sheet_json・app_estimate_json・app_ledger_*_json（いずれも「渡された行を JSON にする」関数で会社条件は呼出元の行取得に依存）／app_receipt_expire・app_receipt_expire_one（**UPDATE を伴う。tenant_id で束縛されているが、認可判定より前に呼ばれる経路では「拒否応答でも他社ではなく自社の期限切れ処理が走る」設計。他社の行には触れない**【本文で確認】）／app_receipt_lock_ctx（advisory lock のみ）／session_alive（uid）。
訂正: schedule_json・app_report_json 自身には会員 active の判定が無い（呼出元の can_view_* で判定）。r2 の「tenant_id と status の条件つき」は「tenant_id の条件つき。status は呼出元」に訂正。
確定: pipeline_save の estimate_id は保存時に会社照合が無い（rpc_defs:1467）。後続で参照するかは未確認 → **製品側で「保存時に app_juchu_error 相当の照合を足す」修正候補**として実施順 7 以降の台帳へ。
残る不足（X-05 #2・#3）: 88 入口→末端までの依存表（ロック／認可／対象照合／JSON 生成の区別）、site_library_rpc:2827 の ID 一意制約の証拠、RLS フラグ・schema 権限・トリガ登録先の証拠添付。これらは Docker 復旧後の実行試験と一緒に揃える。

## r6（2026-11-19）Codex X-06 受入 r3「不合格」（対応済み 4・一部 8）→ answers/CODEX_X-06_受入r3.md
**撤回**: r3 の「app_receipt_expire は認可判定より前に呼ばれるが他社の行には触れない」は誤り。receipt_list（rpc_defs:1622）・receipt_reserve（1672）・receipt_upload_target（1759）・receipt_withdraw（1803）は `lock_ctx(p_tenant) → expire(p_tenant) → gate(p_tenant)` の順で、expire（helpers:965〜975）の UPDATE は `tenant_id = p_tenant` だけで束縛され、p_tenant は**呼出者が指定した会社**。lock_ctx の会員ロック（hold_member）も所属が無くても止めない。→ JWT=A・p_tenant=B で **B の期限切れ pending_upload 行を failed に更新する静的経路がある**（本文で確認）。影響は「既に期限切れの行を、本来 B 側が次に呼んだ時に起きる更新を他社が先に起こせる」程度で、内容の読み出し・改ざんではないが、会社間分離の原則違反。**製品修正候補 #1（優先度 高）** → claude/fix-candidates/01_receipt_expire_guard.sql（手元の候補のみ・本番未適用・承認要）。
その他の X-06 指摘: 依存表の「基本 8 本経由 84」集計が表と不一致（8 本を通らない入口 8 本・session_alive だけの入口を含む）→ 集計訂正要／未取得関数（app_session_within_life・app_session_life_policy・app_join_allowed・schedule_notes_json_as・app_report_strip_money_v・*_request_record・master_log・トリガ本文）／資材・機械の resource_id と日報 doc 内項目は文字列検査のみ＝「会社照合済み」とは書けない／estimate_id は「取得済み SQL では DB 参照先に使っていない。全利用箇所の独立確認は未完」に表現を戻す／試験スクリプト r3 の判定抜け 5 件（RPC 別の正しい引数・session_verified を満たす準備・idB モードの期待値分け・SELF_ONLY の判定迂回・前後比較の網羅）／docs/01・06 の「直ちに」と「5 営業日以内」の統一。
戻り型: 88 本＝jsonb 77・boolean 10・void 1（Codex 集計）。EVIDENCE の「依存表に戻り型の列」は誤記。

## r5（2026-11-19）X-05 #1・#3 の証拠を本番読み取りで添付 → EVIDENCE_X05_20261119.md
- RLS: public 67 表すべて有効（force 0・view 0）。storage.objects も有効で policy 0・bucket 2 とも非公開。Realtime publication 0 表。pg_graphql 未導入。anon は public の表に権限 0・関数はトリガ 3 本のみ。
- **訂正**: 旧世代 19 表には authenticated の INSERT／UPDATE／DELETE 権限が残っている（守っているのは「書込 policy 0 本＋RLS 有効」）。「書込は RPC だけ」はこの意味。REVOKE と default ACL の見直しを強化候補（承認要）に登録。
- site_library 2827: site_file_versions は複合 FK (tenant_id, document_id)→site_documents(tenant_id, id) で束縛。【未確認】→【確認】。
- pipeline_save.estimate_id: text・FK なし・サーバ側で読み出して参照する箇所なし・クライアントは自社データ内だけで find → 「DB 参照しない外部ラベル」で確定。本番修正不要、形式検査は強化候補。

## r4（2026-11-19）依存表を作成（X-05 #2）
RPC_DEPENDENCY_88_20261119.md / rpc_dependency_88_20261118.tsv: 88 本すべてが認可の補助関数（84 本）か auth.uid() 直接（本人向け 4 本）を通る。認可なし 0 本。対象照合・JSON 生成・ロック・認可前書込を列で区別。未取得の呼出先（整形・検査・記録用）は【未確認】のまま列挙。
