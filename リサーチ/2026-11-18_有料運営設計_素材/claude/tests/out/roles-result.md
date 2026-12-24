# 役割・状態の横断試験（2026-11-19T19:42:55.797Z・run mwnyja7l）
```
{"allow_with_empty_data":9,"side_effects_on_deny":0,"rpcs":23,"callers":12,"calls":276,"with_expectation":276,"matched":276,"mismatches":0}
```

| RPC | 根拠 | owner_verified | owner_unverified | office_verified_wages | foreman | worker | subcontractor | client_viewer | inactive_member | non_member | owner_verified_readonly_tenant | owner_verified_suspended_tenant | foreman_session_deleted |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| is_member | is_member | ○ | × false | ○ | ○ | ○ | ○ | ○ | × false | × false | ○ | × false | × false |
| can_view_business | can_view_business | ○ | × false | ○ | ○ | × false | × false | × false | × false | × false | ○ | × false | × false |
| can_write_business | can_write_business | ○ | × false | ○ | ○ | × false | × false | × false | × false | × false | × false | × false | × false |
| can_view_money | can_view_money | ○ | × false | ○ | × false | × false | × false | × false | × false | × false | ○ | × false | × false |
| can_view_wages | can_view_wages | ○ | × false | ○ | × false | × false | × false | × false | × false | × false | ○ | × false | × false |
| site_library_can_read | site_library_can_read | ○ | × false | ○ | ○ | ○ | × false | × false | × false | × false | ○ | × false | × false |
| schedule_list | site_library_can_read | ○ | × forbidden | ○ | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| schedule_save | can_write_business | ○ | × forbidden | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden |
| report_save | can_write_business | ○ | × forbidden | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden |
| master_list | can_view_business | ○ | × forbidden | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| master_save | can_write_business | ○ | × forbidden | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden |
| estimate_list | can_view_money | ○ | × forbidden | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| cost_sheet_list | can_view_money | ○ | × forbidden | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| members_list | admin_role | ○ | × forbidden | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden |
| member_workers | admin_role | ○ | × forbidden | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden |
| site_span_list | can_view_business | ○ | × forbidden | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| pipeline_list | can_view_business | ○ | × forbidden | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| report_list | can_view_business | ○ | × forbidden | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| trade_master_list | can_view_business | ○ | × forbidden | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| schedule_sync_state | site_library_can_read | ○ | × forbidden | ○ | ○ | ○ | × forbidden | × forbidden | × forbidden | × forbidden | ○ | × forbidden | × forbidden |
| receipt_list | can_write_business | ○ | × forbidden(forbidden) | ○ | ○ | × forbidden(forbidden) | × forbidden(forbidden) | × forbidden(forbidden) | × forbidden(forbidden) | × forbidden(forbidden) | × forbidden(forbidden) | × forbidden(forbidden) | × forbidden(forbidden) |
| site_library_rpc | site_library_can_read | ○ | × | ○ | ○ | ○ | × | × | × | × | ○ | × | × |
| site_library_rpc_list | site_library_list | ○ | × | ○ | ○ | ○ | × | × | × | × | ○ | × | × |

## 期待と違ったもの（要確認）
- なし