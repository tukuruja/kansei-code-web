CREATE OR REPLACE FUNCTION public.app_receipt_expire_one(p_tenant uuid, p_receipt uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.app_receipts set status = 'failed', fail_reason = 'upload_expired', updated_at = clock_timestamp()
   where tenant_id = p_tenant and id = p_receipt and status = 'pending_upload' and expires_at <= clock_timestamp();
$function$
;
CREATE OR REPLACE FUNCTION public.app_receipt_expire(p_tenant uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.app_receipts set status = 'failed', fail_reason = 'upload_expired', updated_at = clock_timestamp()
   where tenant_id = p_tenant and status = 'pending_upload' and expires_at <= clock_timestamp();  -- 処理の開始時刻（now）ではなく今の時刻で判定
$function$
;
