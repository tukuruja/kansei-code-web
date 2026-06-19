select p.oid::regprocedure::text as fn, p.proowner::regrole::text as owner, p.prosecdef as secdef, p.proconfig::text as proconfig, p.proacl::text as proacl, md5(pg_get_functiondef(p.oid)) as md5
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where (n.nspname='public' and p.proname in ('app_receipt_expire','app_receipt_expire_one','app_receipt_lock_ctx','app_receipt_hold_member','is_member','app_receipt_gate','app_receipt_gate_base','can_write_business','session_alive','session_verified','app_session_within_life','app_session_life_policy','app_session_life_ms','company_share_known_doc','receipt_list','receipt_reserve','receipt_upload_target','receipt_withdraw'))
   or (n.nspname='auth' and p.proname in ('uid','jwt')) order by 1;
