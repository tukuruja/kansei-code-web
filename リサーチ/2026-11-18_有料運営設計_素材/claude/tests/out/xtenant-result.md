# 会社間分離の実行試験 r11（手元・2026-12-05T12:59:11.237Z）

```
{
 "ts": "2026-12-05T12:59:11.237Z",
 "tenantA": "2fbdf711-56b5-4495-b750-facbdf9d065d",
 "tenantB": "1444c39a-14ac-4abf-9b3d-097a7fe73961",
 "acl_evidence": {
  "functions_md5_9rpcs": {
   "invite_revoke": "9360823a4d87477dc31f9330d564a5f1",
   "member_reactivate": "dde5faf05bba5f56bc019ff3d4016b75",
   "member_set_name": "4b5be4f763cb527815510ff9a656d01d",
   "member_set_role": "c151cfa3c68916736fd702d4d388604e",
   "pipeline_delete": "60aaa5489dbabc6b9bed792ef42c4350",
   "pipeline_save": "286ec92810ae175ef5d188d7a79c3f58",
   "schedule_delete": "db36fdc6d85f3328d34bf1c3ed0b2c8c",
   "schedule_save": "03cabde17e3dd90c8e4f2259dc787b7d",
   "site_library_rpc": "99b68203b217b26eed194cc92ed1a661"
  },
  "relacl_md5": "b78f43f69986db648b92e328fb3be9a3",
  "colacl_md5": "e4e74b574679262e75c1fcb725986f82",
  "policies_md5": "529925c5a120d09c97b1362e387121bf",
  "rls_off_or_forced": "(none)",
  "roles": "anon:inherit=true:bypassrls=false,authenticated:inherit=true:bypassrls=false,authenticator:inherit=false:bypassrls=false,service_role:inherit=true:bypassrls=true",
  "script_sha256": "f2e8703c84f4ac8479aedb3c58c93675bb4ca137d8283b9847075d2281b2f1a8"
 },
 "rpc": 88,
 "calls": 298,
 "denyAuth": 155,
 "bad": 0,
 "unverified": 1,
 "mustControlFailed": [],
 "controlOk": 88,
 "genericCases": 0
}
```

| 種別 | 組合せ | 名前 | HTTP | 判定 | 対照 | 定義 |
|---|---|---|---|---|---|---|
| rpc | control | app_report_session_fresh | 200 | control-ok | ok | case |
| rpc | tenantB | app_report_session_fresh | 0 | n/a(no-tenant-arg) | ok | case |
| rpc | idB | app_report_session_fresh | 0 | n/a(no-B-id) | ok | case |
| rpc | control | can_view_business | 200 | control-ok | ok | case |
| rpc | tenantB | can_view_business | 200 | deny-200(empty) | ok | case |
| rpc | idB | can_view_business | 0 | n/a(no-B-id) | ok | case |
| rpc | control | can_view_money | 200 | control-ok | ok | case |
| rpc | tenantB | can_view_money | 200 | deny-200(empty) | ok | case |
| rpc | idB | can_view_money | 0 | n/a(no-B-id) | ok | case |
| rpc | control | can_view_wages | 200 | control-ok | ok | case |
| rpc | tenantB | can_view_wages | 200 | deny-200(empty) | ok | case |
| rpc | idB | can_view_wages | 0 | n/a(no-B-id) | ok | case |
| rpc | control | can_write_business | 200 | control-ok | ok | case |
| rpc | tenantB | can_write_business | 200 | deny-200(empty) | ok | case |
| rpc | idB | can_write_business | 0 | n/a(no-B-id) | ok | case |
| rpc | control | company_share_accept | 200 | control-ok | ok | case |
| rpc | tenantB | company_share_accept | 403 | deny-auth | ok | case |
| rpc | idB | company_share_accept | 0 | n/a(no-B-id) | ok | case |
| rpc | control | company_share_status | 200 | control-ok | ok | case |
| rpc | tenantB | company_share_status | 403 | deny-auth | ok | case |
| rpc | idB | company_share_status | 0 | n/a(no-B-id) | ok | case |
| rpc | control | company_share_status_v2 | 200 | control-ok | ok | case |
| rpc | tenantB | company_share_status_v2 | 403 | deny-auth | ok | case |
| rpc | idB | company_share_status_v2 | 0 | n/a(no-B-id) | ok | case |
| rpc | control | cost_sheet_list | 200 | control-ok | ok | case |
| rpc | tenantB | cost_sheet_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | cost_sheet_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | cost_sheet_save | 200 | control-ok | ok | case |
| rpc | tenantB | cost_sheet_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | cost_sheet_save | 200 | deny-expected(invalid) | ok | case |
| rpc | control | deactivate_member | 204 | control-ok | ok | case |
| rpc | tenantB | deactivate_member | 403 | deny-auth | ok | case |
| rpc | idB | deactivate_member | 204 | deny-200(empty) | ok | case |
| rpc | control | estimate_delete | 200 | control-ok | ok | case |
| rpc | tenantB | estimate_delete | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | estimate_delete | 200 | deny-expected(not_found) | ok | case |
| rpc | control | estimate_list | 200 | control-ok | ok | case |
| rpc | tenantB | estimate_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | estimate_list | 200 | ok-expected(idB) | ok | case |
| rpc | control | estimate_save | 200 | control-ok | ok | case |
| rpc | tenantB | estimate_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | estimate_save | 200 | deny-expected(invalid) | ok | case |
| rpc | control | has_role | 200 | control-ok | ok | case |
| rpc | tenantB | has_role | 200 | deny-200(empty) | ok | case |
| rpc | idB | has_role | 0 | n/a(no-B-id) | ok | case |
| rpc | control | invite_revoke | 200 | control-ok | ok | case |
| rpc | tenantB | invite_revoke | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | invite_revoke | 200 | deny-expected(not_found) | ok | case |
| rpc | control | is_member | 200 | control-ok | ok | case |
| rpc | tenantB | is_member | 200 | deny-200(empty) | ok | case |
| rpc | idB | is_member | 0 | n/a(no-B-id) | ok | case |
| rpc | control | join_code_check | 200 | control-ok | ok | case |
| rpc | tenantB | join_code_check | 200 | by-design(join-code:allowed-keys-only) | ok | case |
| rpc | idB | join_code_check | 200 | by-design(join-code:allowed-keys-only) | ok | case |
| rpc | control | join_code_issue | 200 | control-ok | ok | case |
| rpc | tenantB | join_code_issue | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | join_code_issue | 0 | n/a(no-B-id) | ok | case |
| rpc | control | join_code_revoke | 200 | control-ok | ok | case |
| rpc | tenantB | join_code_revoke | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | join_code_revoke | 0 | n/a(no-B-id) | ok | case |
| rpc | control | join_request_cancel | 200 | control-ok | ok | case |
| rpc | tenantB | join_request_cancel | 200 | deny-200(not_found)? | ok | case |
| rpc | idB | join_request_cancel | 200 | deny-expected(not_found) | ok | case |
| rpc | control | join_request_create | 200 | control-ok | ok | case |
| rpc | tenantB | join_request_create | 200 | by-design(join-request:own-row-added-to-B) | ok | case |
| rpc | idB | join_request_create | 200 | by-design(join-code:allowed-keys-only) | ok | case |
| rpc | control | join_request_decide | 200 | control-ok | ok | case |
| rpc | tenantB | join_request_decide | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | join_request_decide | 200 | deny-200(forbidden) | ok | case |
| rpc | control | join_request_list | 200 | control-ok | ok | case |
| rpc | tenantB | join_request_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | join_request_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | join_request_mine | 200 | by-design(own-join-requests-include-B:name-and-id-only) | ok | case |
| rpc | tenantB | join_request_mine | 0 | n/a(no-tenant-arg) | ok | case |
| rpc | idB | join_request_mine | 0 | n/a(no-B-id) | ok | case |
| rpc | control | kotae_session_retention_status | 200 | control-ok | ok | case |
| rpc | tenantB | kotae_session_retention_status | 0 | n/a(no-tenant-arg) | ok | case |
| rpc | idB | kotae_session_retention_status | 0 | n/a(no-B-id) | ok | case |
| rpc | control | ledger_bank_get | 200 | control-ok | ok | case |
| rpc | tenantB | ledger_bank_get | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | ledger_bank_get | 0 | n/a(no-B-id) | ok | case |
| rpc | control | ledger_bank_save | 200 | control-ok | ok | case |
| rpc | tenantB | ledger_bank_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | ledger_bank_save | 0 | n/a(no-B-id) | ok | case |
| rpc | control | ledger_list | 200 | control-ok | ok | case |
| rpc | tenantB | ledger_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | ledger_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | ledger_save | 200 | control-ok | ok | case |
| rpc | tenantB | ledger_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | ledger_save | 200 | deny-expected(invalid) | ok | case |
| rpc | control | ledger_settings_get | 200 | control-ok | ok | case |
| rpc | tenantB | ledger_settings_get | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | ledger_settings_get | 0 | n/a(no-B-id) | ok | case |
| rpc | control | ledger_settings_save | 200 | control-ok | ok | case |
| rpc | tenantB | ledger_settings_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | ledger_settings_save | 0 | n/a(no-B-id) | ok | case |
| rpc | control | master_delete | 200 | control-ok | ok | case |
| rpc | tenantB | master_delete | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | master_delete | 200 | deny-expected(not_found) | ok | case |
| rpc | control | master_hide | 200 | control-ok | ok | case |
| rpc | tenantB | master_hide | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | master_hide | 200 | deny-expected(not_found) | ok | case |
| rpc | control | master_list | 200 | control-ok | ok | case |
| rpc | tenantB | master_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | master_list | 0 | n/a(fixture-missing) | ok | case |
| rpc | control | master_same_names | 200 | control-ok | ok | case |
| rpc | tenantB | master_same_names | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | master_same_names | 0 | n/a(no-B-id) | ok | case |
| rpc | control | master_save | 200 | control-ok | ok | case |
| rpc | tenantB | master_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | master_save | 200 | deny-expected(not_found) | ok | case |
| rpc | control | master_usage_counts | 200 | control-ok | ok | case |
| rpc | tenantB | master_usage_counts | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | master_usage_counts | 200 | deny-expected(not_found) | ok | case |
| rpc | control | member_link_worker | 200 | control-ok | ok | case |
| rpc | tenantB | member_link_worker | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | member_link_worker | 200 | deny-200(not_member) | ok | case |
| rpc | control | member_reactivate | 200 | control-ok | ok | case |
| rpc | tenantB | member_reactivate | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | member_reactivate | 200 | deny-expected(not_found) | ok | case |
| rpc | control | member_set_name | 200 | control-ok | ok | case |
| rpc | tenantB | member_set_name | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | member_set_name | 200 | deny-expected(not_found) | ok | case |
| rpc | control | member_set_role | 200 | control-ok | ok | case |
| rpc | tenantB | member_set_role | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | member_set_role | 200 | deny-expected(not_found) | ok | case |
| rpc | control | member_unlink_worker | 200 | control-ok | ok | case |
| rpc | tenantB | member_unlink_worker | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | member_unlink_worker | 200 | ok-expected(idB) | ok | case |
| rpc | control | member_workers | 200 | control-ok | ok | case |
| rpc | tenantB | member_workers | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | member_workers | 0 | n/a(no-B-id) | ok | case |
| rpc | control | members_list | 200 | control-ok | ok | case |
| rpc | tenantB | members_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | members_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | pipeline_delete | 200 | control-ok | ok | case |
| rpc | tenantB | pipeline_delete | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | pipeline_delete | 200 | deny-expected(not_found) | ok | case |
| rpc | control | pipeline_list | 200 | control-ok | ok | case |
| rpc | tenantB | pipeline_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | pipeline_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | pipeline_save | 200 | control-ok | ok | case |
| rpc | tenantB | pipeline_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | pipeline_save | 200 | deny-expected(invalid) | ok | case |
| rpc | control | receipt_cancel | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_cancel | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_cancel | 200 | deny-expected(not_found) | ok | case |
| rpc | control | receipt_commit | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_commit | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_commit | 200 | deny-expected(not_found) | ok | case |
| rpc | control | receipt_consent_accept | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_consent_accept | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_consent_accept | 0 | n/a(no-B-id) | ok | case |
| rpc | control | receipt_consent_status | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_consent_status | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_consent_status | 0 | n/a(no-B-id) | ok | case |
| rpc | control | receipt_list | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_list | 200 | ok-expected(idB) | ok | case |
| rpc | control | receipt_ocr_gate | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_ocr_gate | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_ocr_gate | 200 | ok-expected(idB) | ok | case |
| rpc | control | receipt_reserve | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_reserve | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_reserve | 200 | deny-expected(invalid) | ok | case |
| rpc | control | receipt_upload_target | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_upload_target | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_upload_target | 200 | deny-expected(not_found) | ok | case |
| rpc | control | receipt_view_target | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_view_target | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_view_target | 200 | deny-expected(not_found) | ok | case |
| rpc | control | receipt_withdraw | 200 | control-ok | ok | case |
| rpc | tenantB | receipt_withdraw | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | receipt_withdraw | 200 | deny-expected(not_found) | ok | case |
| rpc | control | report_approval_list | 200 | control-ok | ok | case |
| rpc | tenantB | report_approval_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_approval_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | report_approve | 200 | control-ok | ok | case |
| rpc | tenantB | report_approve | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_approve | 200 | deny-expected(not_found) | ok | case |
| rpc | control | report_delete | 200 | control-ok | ok | case |
| rpc | tenantB | report_delete | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_delete | 200 | deny-expected(not_found) | ok | case |
| rpc | control | report_link_receipt | 200 | control-ok | ok | case |
| rpc | tenantB | report_link_receipt | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_link_receipt | 200 | deny-expected(not_found) | ok | case |
| rpc | control | report_list | 200 | control-ok | ok | case |
| rpc | tenantB | report_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | report_receipt_list | 200 | control-ok | ok | case |
| rpc | tenantB | report_receipt_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_receipt_list | 200 | deny-expected(not_found) | ok | case |
| rpc | control | report_reopen | 200 | control-ok | ok | case |
| rpc | tenantB | report_reopen | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_reopen | 200 | deny-expected(not_found) | ok | case |
| rpc | control | report_save | 200 | control-ok | ok | case |
| rpc | tenantB | report_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_save | 200 | deny-expected(invalid) | ok | case |
| rpc | idB-mix1 | report_save | 200 | deny-expected(invalid) | ok | case |
| rpc | idB-mix2 | report_save | 200 | deny-expected(invalid) | ok | case |
| rpc | control | report_submit | 200 | control-ok | ok | case |
| rpc | tenantB | report_submit | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_submit | 200 | deny-expected(not_found) | ok | case |
| rpc | control | report_unapprove | 200 | control-ok | ok | case |
| rpc | tenantB | report_unapprove | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_unapprove | 200 | deny-expected(not_approved) | ok | case |
| rpc | control | report_unlink_receipt | 200 | control-ok | ok | case |
| rpc | tenantB | report_unlink_receipt | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | report_unlink_receipt | 200 | ok-expected(idB) | ok | case |
| rpc | control | schedule_catalog_search | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_catalog_search | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_catalog_search | 0 | n/a(fixture-missing) | ok | case |
| rpc | control | schedule_delete | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_delete | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_delete | 200 | deny-expected(not_found) | ok | case |
| rpc | control | schedule_legacy_repair | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_legacy_repair | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_legacy_repair | 200 | deny-expected(not_found) | ok | case |
| rpc | control | schedule_legacy_repair_list | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_legacy_repair_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_legacy_repair_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | schedule_list | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | schedule_review_list | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_review_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_review_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | schedule_save | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_save | 200 | deny-expected(invalid) | ok | case |
| rpc | idB-mix1 | schedule_save | 200 | deny-expected(invalid) | ok | case |
| rpc | control | schedule_save_imported | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_save_imported | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_save_imported | 200 | deny-expected(invalid) | ok | case |
| rpc | idB-mix1 | schedule_save_imported | 200 | deny-expected(invalid) | ok | case |
| rpc | control | schedule_sync_state | 200 | control-ok | ok | case |
| rpc | tenantB | schedule_sync_state | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | schedule_sync_state | 0 | n/a(no-B-id) | ok | case |
| rpc | control | session_alive | 200 | control-ok | ok | case |
| rpc | tenantB | session_alive | 0 | n/a(no-tenant-arg) | ok | case |
| rpc | idB | session_alive | 0 | n/a(no-B-id) | ok | case |
| rpc | control | session_verified | 200 | control-ok | ok | case |
| rpc | tenantB | session_verified | 0 | n/a(no-tenant-arg) | ok | case |
| rpc | idB | session_verified | 0 | n/a(no-B-id) | ok | case |
| rpc | control | site_library_can_read | 200 | control-ok | ok | case |
| rpc | tenantB | site_library_can_read | 200 | deny-200(empty) | ok | case |
| rpc | idB | site_library_can_read | 0 | n/a(no-B-id) | ok | case |
| rpc | control | site_library_confirm_upload | 200 | control-ok | ok | case |
| rpc | tenantB | site_library_confirm_upload | 403 | deny-auth | ok | case |
| rpc | idB | site_library_confirm_upload | 403 | deny-auth | ok | case |
| rpc | control | site_library_rpc | 200 | control-ok | ok | case |
| rpc | tenantB | site_library_rpc | 403 | deny-auth | ok | case |
| rpc | idB | site_library_rpc | 403 | deny-auth | ok | case |
| rpc | control | site_span_list | 200 | control-ok | ok | case |
| rpc | tenantB | site_span_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | site_span_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | trade_master_hide | 200 | control-ok | ok | case |
| rpc | tenantB | trade_master_hide | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | trade_master_hide | 200 | deny-expected(not_found) | ok | case |
| rpc | control | trade_master_list | 200 | control-ok | ok | case |
| rpc | tenantB | trade_master_list | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | trade_master_list | 0 | n/a(no-B-id) | ok | case |
| rpc | control | trade_master_save | 200 | control-ok | ok | case |
| rpc | tenantB | trade_master_save | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | trade_master_save | 200 | deny-expected(not_found) | ok | case |
| rpc | control | ukerunja_import_dupes | 200 | control-ok | ok | case |
| rpc | tenantB | ukerunja_import_dupes | 200 | deny-200(forbidden) | ok | case |
| rpc | idB | ukerunja_import_dupes | 0 | n/a(no-B-id) | ok | case |
| select | - | business_partners | 200 | deny-200(empty) | ok | case |
| select | - | catalog_items | 200 | deny-200(empty) | ok | case |
| select | - | cost_plan_lines | 200 | deny-200(empty) | ok | case |
| select | - | daily_report_lines | 200 | deny-200(empty) | ok | case |
| select | - | daily_reports | 200 | deny-200(empty) | ok | case |
| select | - | estimate_lines | 200 | deny-200(empty) | ok | case |
| select | - | estimates | 200 | deny-200(empty) | ok | case |
| select | - | invites | 403 | deny-auth | ok | case |
| select | - | kotae_consents | 403 | deny-auth | ok | case |
| select | - | kotae_knowledge | 403 | deny-auth | ok | case |
| select | - | kotae_tenant_settings | 403 | deny-auth | ok | case |
| select | - | migration_issues | 200 | deny-200(empty) | ok | case |
| select | - | partner_contacts | 200 | deny-200(empty) | ok | case |
| select | - | schedule_resources | 200 | deny-200(empty) | ok | case |
| select | - | schedules | 200 | deny-200(empty) | ok | case |
| select | - | site_contract_items | 200 | deny-200(empty) | ok | case |
| select | - | site_pipeline | 200 | deny-200(empty) | ok | case |
| select | - | sites | 200 | deny-200(empty) | ok | case |
| select | - | tenant_memberships | 403 | deny-auth | ok | case |
| select | - | tenants | 200 | deny-200(empty) | ok | case |
| select | - | worker_private | 200 | deny-200(empty) | ok | case |
| select | - | workers | 200 | deny-200(empty) | ok | case |
| patch | - | sites | 403 | deny-auth | ok | case |
| delete | - | sites | 403 | deny-auth | ok | case |
| patch | - | schedules | 403 | deny-auth | ok | case |
| delete | - | schedules | 403 | deny-auth | ok | case |
| patch | - | app_reports | 403 | deny-auth | ok | case |
| delete | - | app_reports | 403 | deny-auth | ok | case |
| patch | - | workers | 403 | deny-auth | ok | case |
| delete | - | workers | 403 | deny-auth | ok | case |