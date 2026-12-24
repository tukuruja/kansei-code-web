begin;
CREATE OR REPLACE FUNCTION public.app_receipt_expire(p_tenant uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.app_receipts set status = 'failed', fail_reason = 'upload_expired', updated_at = clock_timestamp()
   where tenant_id = p_tenant and status = 'pending_upload' and expires_at <= clock_timestamp()
     and public.is_member(p_tenant);  -- 追加: 呼出者が p_tenant の会員（session_alive ∧ active 所属 ∧ 会社 active/read_only ∧ owner/office は検証済み）の時だけ
$function$;
CREATE OR REPLACE FUNCTION public.app_receipt_expire_one(p_tenant uuid, p_receipt uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.app_receipts set status = 'failed', fail_reason = 'upload_expired', updated_at = clock_timestamp()
   where tenant_id = p_tenant and id = p_receipt and status = 'pending_upload' and expires_at <= clock_timestamp()
     and public.is_member(p_tenant);  -- 追加: 同上
$function$;
commit;
