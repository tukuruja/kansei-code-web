select 'defacl' as kind, d.defaclrole::regrole::text||' | '||coalesce(n.nspname,'GLOBAL')||' | '||d.defaclobjtype::text||' | '||d.defaclacl::text as val
from pg_default_acl d left join pg_namespace n on n.oid=d.defaclnamespace where d.defaclnamespace=0 or n.nspname='public'
union all select 'owner_secdef', p.proowner::regrole::text||' x'||count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.prosecdef group by p.proowner
union all select 'owner_tables', c.relowner::regrole::text||' x'||count(*)::text from pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r' group by c.relowner
union all select 'missing_fn', pg_get_functiondef(p.oid) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('site_pipeline_site_status','site_pipeline_text_key')
union all select 'deferred_triggers', count(*)::text from pg_trigger t join pg_class c on c.oid=t.tgrelid where not t.tgisinternal and c.relnamespace='public'::regnamespace and t.tgdeferrable
union all select 'public_exec_new_fn_global', coalesce((select string_agg(d.defaclacl::text, ';') from pg_default_acl d where d.defaclnamespace=0 and d.defaclobjtype='f'),'(none)')
union all select 'auth_uid_def', pg_get_functiondef('auth.uid()'::regprocedure)
union all select 'auth_jwt_def', pg_get_functiondef('auth.jwt()'::regprocedure);
