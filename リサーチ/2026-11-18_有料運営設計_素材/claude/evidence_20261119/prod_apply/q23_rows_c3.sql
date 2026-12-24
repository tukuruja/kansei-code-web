select json_object_agg(t, j) from (
 select 'schedules' t, json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id, x.id),''))) j from public.schedules x
 union all select 'schedule_requests', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by to_jsonb(x)::text),''))) from public.schedule_requests x
 union all select 'schedule_sync_rev', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id),''))) from public.schedule_sync_rev x
 union all select 'site_pipeline', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id, x.id),''))) from public.site_pipeline x
 union all select 'site_pipeline_requests', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by to_jsonb(x)::text),''))) from public.site_pipeline_requests x
 union all select 'tenant_memberships', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id, x.user_id),''))) from public.tenant_memberships x
 union all select 'workers', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id, x.id),''))) from public.workers x
 union all select 'invites', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.id),''))) from public.invites x
 union all select 'site_documents', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by to_jsonb(x)::text),''))) from public.site_documents x
 union all select 'site_file_versions', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.id),''))) from public.site_file_versions x
 union all select 'site_library_settings', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id),''))) from public.site_library_settings x
 union all select 'sites', json_build_object('n', count(*), 'h', md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id, x.id),''))) from public.sites x
) s;
