select json_agg(j) from (select to_jsonb(s) - 'note' - 'memo' as j from public.schedules s where s.created_at > now() - interval '30 minutes') x;
