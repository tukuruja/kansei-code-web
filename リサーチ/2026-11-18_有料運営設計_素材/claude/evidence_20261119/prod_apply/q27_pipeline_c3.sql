select json_build_object(
 'test_cards', (select json_agg(to_jsonb(p) - 'note' - 'memo') from public.site_pipeline p where p.created_at > now() - interval '30 minutes'),
 'others_n', (select count(*) from public.site_pipeline p where p.created_at <= now() - interval '30 minutes'),
 'others_hash', (select md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id, x.id),'')) from public.site_pipeline x where x.created_at <= now() - interval '30 minutes'),
 'requests', (select count(*) from public.site_pipeline_requests));
