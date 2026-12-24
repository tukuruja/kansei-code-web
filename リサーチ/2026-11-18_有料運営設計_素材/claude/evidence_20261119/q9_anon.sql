select 'anon_exec_public' as kind, coalesce(string_agg(p.proname||'('||pg_get_function_identity_arguments(p.oid)||')', ' ; ' order by p.proname),'(none)') as val
from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and has_function_privilege('anon', p.oid, 'EXECUTE')
union all select 'storage_objects_rls', (select relrowsecurity::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='storage' and c.relname='objects')
union all select 'public_exec_public_funcs', coalesce((select string_agg(p.proname, ',') from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and has_function_privilege('public', p.oid, 'EXECUTE')),'(none)')
union all select 'extensions_installed', (select string_agg(extname||' '||extversion, ', ') from pg_extension)
union all select 'auth_exec_count', (select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and has_function_privilege('authenticated', p.oid, 'EXECUTE'));
