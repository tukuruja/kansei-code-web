select tenant_id, id, status, md5(to_jsonb(r)::text) as row_hash from public.app_receipts r order by 1,2;
