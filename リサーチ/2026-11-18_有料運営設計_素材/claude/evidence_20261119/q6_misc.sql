select 'realtime_pub' as kind, string_agg(schemaname||'.'||tablename, ',') as val from pg_publication_tables where pubname='supabase_realtime'
union all select 'storage_policies', string_agg(policyname||'['||cmd||'|'||array_to_string(roles,'/')||']', ' ; ') from pg_policies where schemaname='storage'
union all select 'storage_buckets', string_agg(id||'(public='||public||')', ',') from storage.buckets
union all select 'public_views', string_agg(table_name, ',') from information_schema.views where table_schema='public'
union all select 'public_matviews', string_agg(matviewname, ',') from pg_matviews where schemaname='public'
union all select 'pgrst_db_schemas', current_setting('pgrst.db_schemas', true)
union all select 'graphql_ext', string_agg(extname||' '||extversion, ',') from pg_extension where extname in ('pg_graphql','pg_net','pgsodium','vault','pg_cron')
union all select 'public_sequences_grants', string_agg(distinct grantee||':'||privilege_type, ',') from information_schema.role_usage_grants where object_schema='public' and object_type='SEQUENCE'
union all select 'invoker_rpc_exec_auth', string_agg(p.proname, ',') from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and not p.prosecdef and has_function_privilege('authenticated', p.oid, 'EXECUTE');
