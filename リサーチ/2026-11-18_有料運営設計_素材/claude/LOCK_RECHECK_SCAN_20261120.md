# ロック後の再認可の静的走査（2026-11-20・rpc_defs_prod_20261118.sql）
判定: 本文中で「最初のロック（*_lock / advisory / for update / hold_member）」より後に認可関数の呼出しが無く、かつロック後に書込がある RPC。

| RPC | ロック行 | 最後の認可行 | 最初の書込行 | ロック後の再認可 |
|---|---|---|---|---|
| cost_sheet_save | 29 | 32 | 36 | あり |
| estimate_delete | 12 | 15 | 21 | あり |
| estimate_save | 20 | 23 | 31 | あり |
| invite_revoke | 12 | 10 | 15 | **なし** |
| join_code_check | 11 | 13 | 19 | あり |
| join_code_issue | 12 | 14 | 16 | あり |
| join_code_revoke | 11 | 13 | 14 | あり |
| join_request_cancel | 11 | 13 | 14 | あり |
| join_request_create | 13 | 26 | 20 | あり |
| join_request_decide | 14 | 33 | 24 | あり |
| ledger_bank_save | 72 | 75 | 79 | あり |
| ledger_save | 15 | 18 | 28 | あり |
| ledger_settings_save | 56 | 59 | 63 | あり |
| master_delete | 15 | 18 | 28 | あり |
| master_hide | 15 | 18 | 23 | あり |
| member_reactivate | 13 | 10 | 22 | **なし** |
| member_set_name | 12 | 10 | 15 | **なし** |
| member_set_role | 13 | 10 | 19 | **なし** |
| member_unlink_worker | 10 | 11 | 13 | あり |
| pipeline_delete | 12 | 10 | 22 | **なし** |
| pipeline_save | 21 | 15 | 31 | **なし** |
| receipt_cancel | 10 | 15 | 27 | あり |
| receipt_commit | 11 | 19 | 34 | あり |
| receipt_reserve | 12 | 82 | 71 | あり |
| receipt_withdraw | 10 | 16 | 30 | あり |
| report_approve | 12 | 15 | 25 | あり |
| report_delete | 18 | 22 | 29 | あり |
| report_link_receipt | 12 | 21 | 42 | あり |
| report_reopen | 18 | 23 | 28 | あり |
| report_save | 20 | 25 | 34 | あり |
| report_submit | 18 | 23 | 31 | あり |
| report_unapprove | 13 | 16 | 20 | あり |
| report_unlink_receipt | 12 | 19 | 31 | あり |
| schedule_delete | 14 | 10 | 24 | **なし** |
| schedule_legacy_repair | 34 | 115 | 119 | あり |
| schedule_save | 18 | 11 | 30 | **なし** |
| site_library_confirm_upload | 24 | 40 | 78 | あり |
| site_library_rpc | 61 | 18 | 73 | **なし** |
| trade_master_hide | 12 | 15 | 19 | あり |
| trade_master_save | 20 | 24 | 31 | あり |

（行番号は各 RPC ブロック内の相対。認可関数の一覧: can_write_business / can_view_business / can_view_money / app_money_admin / master_is_admin / app_receipt_gate / site_library_can_read / member_caller_role / is_member / has_role / schedule_legacy_repair_allowed / app_report_session_fresh）
