select json_build_object('test_row', (select to_jsonb(s) - 'note' - 'memo' from public.schedules s where s.id='52f66629-96a6-41b8-aefb-72deb714195d'),
 'others_hash', (select md5(coalesce(string_agg(md5(to_jsonb(x)::text), '' order by x.tenant_id, x.id),'')) from public.schedules x where x.id<>'52f66629-96a6-41b8-aefb-72deb714195d'),
 'others_n', (select count(*) from public.schedules x where x.id<>'52f66629-96a6-41b8-aefb-72deb714195d'),
 'others_hash_excl_test_and_recent', null);
