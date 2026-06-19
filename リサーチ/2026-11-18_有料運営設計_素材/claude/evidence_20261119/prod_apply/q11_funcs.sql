select p.proname||'('||pg_get_function_identity_arguments(p.oid)||') secdef='||p.prosecdef as sig, pg_get_functiondef(p.oid) as def
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' and (p.proname in ('app_session_within_life','app_session_life_policy','app_session_life_policy_ms','app_join_allowed','schedule_notes_json_as','app_report_strip_money_v','master_log','forbid_tenant_change','touch_updated_at','schedule_sync_touch','schedule_sync_touch_tenant','schedule_append_only','app_session_life_pilot_guard','schedule_legacy_repair_append_only','schedule_migration_log_check') or p.proname like '%\_request\_record')
order by 1;
