select p.proname||'('||pg_get_function_identity_arguments(p.oid)||') secdef='||p.prosecdef as sig, pg_get_functiondef(p.oid) as def
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and (p.proname in ('schedule_is_converted','company_share_known_doc','master_fields','master_kind_ok','master_norm_text','master_num','master_table','master_txt','master_type_sql','schedule_is_uuid','member_role_label','app_receipt_norm','app_receipt_confirmed_error','app_ledger_date_ok','app_report_depth_ok','app_report_is_money_key','master_is_money_key','app_session_life_ms','schedule_sync_bump','schedule_request_strip','app_receipt_hold_member') or p.proname like 'schedule\_legacy\_%')
order by 1;
