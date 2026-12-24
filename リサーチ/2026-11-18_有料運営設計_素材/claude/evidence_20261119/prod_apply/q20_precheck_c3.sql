-- 候補 #3 r7 の本番適用前の照合（読み取りだけ）。2026-12-05
select json_build_object(
 'nine', (select json_object_agg(p.proname, json_build_object('md5', md5(pg_get_functiondef(p.oid)), 'owner', p.proowner::regrole::text, 'secdef', p.prosecdef, 'config', p.proconfig, 'acl', p.proacl::text, 'args', pg_get_function_identity_arguments(p.oid)))
          from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('schedule_save','schedule_delete','pipeline_save','pipeline_delete','member_set_role','member_set_name','member_reactivate','invite_revoke','site_library_rpc')),
 'others', (select json_object_agg(p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)))
          from pg_proc p where p.pronamespace='public'::regnamespace and p.prokind='f' and p.proname not in ('schedule_save','schedule_delete','pipeline_save','pipeline_delete','member_set_role','member_set_name','member_reactivate','invite_revoke','site_library_rpc')),
 'triggers', (select json_object_agg(t.tgrelid::regclass::text||'.'||t.tgname, md5(pg_get_triggerdef(t.oid)))
          from pg_trigger t where not t.tgisinternal and t.tgrelid::regclass::text in ('schedules','schedule_requests','schedule_sync_rev','site_pipeline','site_pipeline_requests','tenant_memberships','workers','invites','site_documents','site_file_versions','site_library_settings','sites')),
 'lock813_users', (select json_agg(p.proname order by p.proname) from pg_proc p where p.pronamespace='public'::regnamespace and pg_get_functiondef(p.oid) like '%813)%'),
 'auth_uid_md5', (select md5(pg_get_functiondef('auth.uid()'::regprocedure))),
 'server_version', current_setting('server_version'),
 'now', now()
) as precheck;
