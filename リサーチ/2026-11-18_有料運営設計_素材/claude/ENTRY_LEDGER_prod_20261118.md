# 実施順 1 — 入口台帳（本番・読み取りだけ・2026-11-18）
元データ: ENTRY_LEDGER_prod_20261118.tsv（同フォルダ。関数 216・表 grant 19・policy 19・view 0・bucket 2）。秘密なし。

## 結論
- **public schema の PostgREST 経路では、書き込みの入口は RPC だけ。正確には「旧世代 19 表に authenticated の INSERT/UPDATE/DELETE 権限は残っているが、書込 policy 0 本＋RLS 有効（67 表）で拒否される」状態＝守りは RLS 1 枚。**（11-19 追記: view/matview 0・Realtime 0 表・pg_graphql 未導入・storage policy 0 かつ bucket 非公開・anon は表権限 0・トリガ 82 本の登録先を取得 → EVIDENCE_X05_20261119.md。未調査で残るのは PostgREST 公開 schema 設定＝本人がダッシュボードで確認、Edge 15 本の service_role 使用箇所。19 表に TRUNCATE grant あり＝RLS 対象外。REVOKE と default ACL の見直しを強化候補＝承認要。X-04 #2・X-05 #1） public の policy 19 本はすべて SELECT（authenticated 向け 16・public 向け 3: tenants / tenant_memberships / migration_issues）。INSERT/UPDATE/DELETE の policy が 1 本も無いので、表 grant に INSERT 等があっても RLS で拒否される（RLS 有効のため）。
- 関数 216 本のうち security definer 174 本。authenticated が EXECUTE できる関数は 95 本、**うち security definer は 88 本**（下の一覧。残り 7 本は invoker）＝これが課金の「利用権」確認を足す対象。PUBLIC/anon に EXECUTE があるのはトリガ関数らしき 3 本（forbid_tenant_change・touch_updated_at ほか）。EXECUTE 権限と HTTP の RPC から呼べることは別（X-04 #1）。
- Storage bucket は receipt-images・site-library の 2 つ（どちらも非公開）。view は無し。
- Edge 関数 15 本（SCHEMA_SUMMARY 参照）は別入口。
- 読み取りの入口は SELECT policy 19 本。policy 本文（qual）は TSV の detail 列に先頭 160 文字を保存。

## authenticated が実行できる security definer RPC（88 本・機能別）
- **予定（9）**: schedule_catalog_search schedule_delete schedule_legacy_repair schedule_legacy_repair_list schedule_list schedule_review_list schedule_save schedule_save_imported schedule_sync_state
- **会員・権限・参加（23）**: can_view_business can_view_money can_view_wages can_write_business deactivate_member has_role invite_revoke is_member join_code_check join_code_issue join_code_revoke join_request_cancel join_request_create join_request_decide join_request_list join_request_mine member_link_worker member_reactivate member_set_name member_set_role member_unlink_worker member_workers members_list
- **会社共有・セッション（6）**: company_share_accept company_share_status company_share_status_v2 kotae_session_retention_status session_alive session_verified
- **日報（12）**: app_report_session_fresh report_approval_list report_approve report_delete report_link_receipt report_list report_receipt_list report_reopen report_save report_submit report_unapprove report_unlink_receipt
- **現場・マスター（17）**: master_delete master_hide master_list master_same_names master_save master_usage_counts pipeline_delete pipeline_list pipeline_save site_library_can_read site_library_confirm_upload site_library_rpc site_span_list trade_master_hide trade_master_list trade_master_save ukerunja_import_dupes
- **見積・原価・台帳（11）**: cost_sheet_list cost_sheet_save estimate_delete estimate_list estimate_save ledger_bank_get ledger_bank_save ledger_list ledger_save ledger_settings_get ledger_settings_save
- **領収書（10）**: receipt_cancel receipt_commit receipt_consent_accept receipt_consent_status receipt_list receipt_ocr_gate receipt_reserve receipt_upload_target receipt_view_target receipt_withdraw

## 読み取り policy（19）
business_partners / catalog_items / cost_plan_lines / daily_report_lines / daily_reports / estimate_lines / estimates / invites / migration_issues(public) / partner_contacts / schedule_resources / schedules / site_contract_items / site_pipeline / sites / tenant_memberships(public) / tenants(public) / worker_private / workers — いずれも SELECT のみ。

## 次（実施順 2 で確かめること）
1. 88 本の RPC それぞれが「本人×所属×役割×対象レコードの会社」を関数内で確認しているか（別会社 ID を渡した時に拒否されるか）。
2. SELECT policy 19 本の qual が所属会社に限定されているか（public 向け 3 本は特に）。
3. Edge 15 本の service_role 使用箇所。
