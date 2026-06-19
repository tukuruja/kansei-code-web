select string_agg(pg_get_functiondef(p.oid)||';', E'\n\n' order by p.proname) as ddl
from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('schedule_save','schedule_delete','pipeline_save','pipeline_delete','member_set_role','member_set_name','member_reactivate','invite_revoke','site_library_rpc');
