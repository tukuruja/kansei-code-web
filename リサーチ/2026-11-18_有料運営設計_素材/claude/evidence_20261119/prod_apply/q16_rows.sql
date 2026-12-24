select 'receipts' as t, count(*) as n, coalesce(md5(string_agg(md5(to_jsonb(r)::text), '' order by r.tenant_id, r.id)), '') as h from public.app_receipts r
union all select 'requests', count(*), coalesce(md5(string_agg(md5(to_jsonb(q)::text), '' order by q.tenant_id, q.request_id)), '') from public.app_receipt_requests q;
