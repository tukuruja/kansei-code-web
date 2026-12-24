-- app_juchu_error(p_tenant uuid, p_site uuid, j jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.app_juchu_error(p_tenant uuid, p_site uuid, j jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ -- 期限の確かめ（今の時刻）を呼ぶため volatile
declare k text;
begin
  if j is null or jsonb_typeof(j) <> 'object' then return 'juchu'; end if;
  for k in select jsonb_object_keys(j) loop
    if k not in ('status', 'excluded', 'estimate_id', 'contract_amount', 'paid_amount', 'note', 'confirmed_at') then return 'juchu_key:' || k; end if;
  end loop;
  if coalesce(j ->> 'status', 'candidate') not in ('candidate', 'confirmed') then return 'juchu_status'; end if;
  if j ? 'excluded' and jsonb_typeof(j -> 'excluded') <> 'boolean' then return 'juchu_excluded'; end if;
  if j ? 'contract_amount' and jsonb_typeof(j -> 'contract_amount') not in ('number', 'null') then return 'contract_amount'; end if;
  if j ? 'paid_amount' and jsonb_typeof(j -> 'paid_amount') not in ('number', 'null') then return 'paid_amount'; end if;
  if jsonb_typeof(j -> 'contract_amount') = 'number' and ((j ->> 'contract_amount')::numeric < 0 or (j ->> 'contract_amount')::numeric <> trunc((j ->> 'contract_amount')::numeric)) then return 'contract_amount'; end if;
  if jsonb_typeof(j -> 'paid_amount') = 'number' and ((j ->> 'paid_amount')::numeric < 0 or (j ->> 'paid_amount')::numeric <> trunc((j ->> 'paid_amount')::numeric)) then return 'paid_amount'; end if;
  if char_length(coalesce(j ->> 'note', '')) > 500 then return 'note'; end if;
  if nullif(j ->> 'estimate_id', '') is not null then
    if (j ->> 'estimate_id') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return 'estimate_id'; end if;
    -- Codex Q08: 同じ会社の、同じ現場の、消していない見積だけ（別の現場の見積を受注へ結ばない）
    if not exists (select 1 from public.app_estimates e where e.tenant_id = p_tenant and e.id = (j ->> 'estimate_id')::uuid and e.deleted_at is null and e.site_id = p_site) then return 'estimate_id'; end if;
  end if;
  if j ->> 'status' = 'confirmed' and jsonb_typeof(j -> 'contract_amount') is distinct from 'number' and nullif(j ->> 'estimate_id', '') is null then return 'confirm_without_amount'; end if;
  return null;
end $function$


-- app_link_worker(p_tenant uuid, p_user uuid, p_worker uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_link_worker(p_tenant uuid, p_user uuid, p_worker uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare w public.workers;
begin
  select * into w from public.workers where tenant_id = p_tenant and id = p_worker for update;
  if w.id is null then return 'not_found'; end if;
  if w.deleted_at is not null then return 'deleted'; end if;
  if w.user_id = p_user then return 'already'; end if;
  if w.user_id is not null then return 'taken'; end if; -- 他の人の作業員は上書きしない
  if exists (select 1 from public.workers x where x.tenant_id = p_tenant and x.user_id = p_user and x.id <> p_worker) then return 'user_has_other'; end if;
  update public.workers set user_id = p_user, status = 'active', updated_at = now() where tenant_id = p_tenant and id = p_worker;
  return 'linked';
end $function$


-- app_money_admin(p_tenant uuid, p_write boolean) secdef=true
CREATE OR REPLACE FUNCTION public.app_money_admin(p_tenant uuid, p_write boolean)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.can_view_money(p_tenant) and (not p_write or public.can_write_business(p_tenant));
$function$


-- app_receipt_gate(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_receipt_gate(p_tenant uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g text;
begin
  g := public.app_receipt_gate_base(p_tenant); if g is not null then return g; end if;
  if not exists (select 1 from public.company_share_agreements a where a.user_id = auth.uid() and a.tenant_id = p_tenant
                  and coalesce(public.company_share_known_doc(a.version, a.document_sha256), false)) then return 'company_share_required'; end if;
  if not exists (select 1 from public.app_receipt_consents c join public.app_receipt_consent_docs d on d.version = c.version and d.document_sha256 = c.document_sha256
                  where c.user_id = auth.uid() and c.tenant_id = p_tenant) then return 'consent_required'; end if;
  return null;
end $function$


-- app_receipt_gate_base(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_receipt_gate_base(p_tenant uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare sid uuid; c timestamptz; na timestamptz;
begin
  if auth.uid() is null or not coalesce(public.session_alive(), false) or not coalesce(public.can_write_business(p_tenant), false) then return 'forbidden'; end if;
  begin sid := nullif(auth.jwt() ->> 'session_id', '')::uuid; exception when others then return 'forbidden'; end;
  select s.created_at, s.not_after into c, na from auth.sessions s where s.id = sid and s.user_id = auth.uid();
  if c is null or not isfinite(c) then return 'session_expired'; end if;
  if clock_timestamp() >= c + interval '2592000 seconds' or (na is not null and na <= clock_timestamp()) then return 'session_expired'; end if;
  return null;
end $function$


-- app_receipt_hold_member(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_receipt_hold_member(p_tenant uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform 1 from public.tenant_memberships m where m.tenant_id = p_tenant and m.user_id = auth.uid() for share;
end $function$


-- app_report_hold_member(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_report_hold_member(p_tenant uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform 1 from public.tenant_memberships m where m.tenant_id = p_tenant and m.user_id = auth.uid() for share;
end $function$


-- app_report_json(r app_reports, p_admin boolean) secdef=true
CREATE OR REPLACE FUNCTION public.app_report_json(r app_reports, p_admin boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'id', r.id, 'schedule_id', r.schedule_id, 'occ_date', r.occ_date, 'site_id', r.site_id, 'version', r.version,
    'author_user_id', r.author_user_id,
    'author_name', (select coalesce(m.display_name, (select w.name from public.workers w where w.tenant_id = r.tenant_id and w.user_id = r.author_user_id and w.deleted_at is null order by w.created_at limit 1))
                      from public.tenant_memberships m where m.tenant_id = r.tenant_id and m.user_id = r.author_user_id),
    'updated_by', r.updated_by, 'created_at', r.created_at, 'updated_at', r.updated_at,
    'mine', r.author_user_id = auth.uid(),
    'doc', public.app_report_strip_money(r.doc),
    'expenses', case when p_admin then r.expenses
                     else coalesce((select jsonb_agg(e order by o) from jsonb_array_elements(r.expenses) with ordinality as x(e, o) where e ->> 'by' = auth.uid()::text), '[]'::jsonb) end,
    'money_visible', p_admin,
    'submitted', (r.submitted_at is not null),
    'submitted_at', r.submitted_at,
    'submitted_version', r.submitted_version,
    'submitted_after_edit', (r.submitted_at is not null and r.submitted_version is not null and r.version > r.submitted_version))
  || case when p_admin then jsonb_build_object('money', r.money) else '{}'::jsonb end;
$function$


-- app_report_payload_error(p_tenant uuid, p jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.app_report_payload_error(p_tenant uuid, p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p is null or jsonb_typeof(p) <> 'object' then return 'payload'; end if;
  if exists (select 1 from jsonb_object_keys(p) k where k not in ('schedule_id','occ_date','site_id','doc','money','expenses')) then return 'payload_keys'; end if;
  if coalesce(p ->> 'occ_date', '') !~ '^\d{4}-\d{2}-\d{2}$' then return 'occ_date'; end if;
  begin perform (p ->> 'occ_date')::date; exception when others then return 'occ_date'; end;
  if coalesce(jsonb_typeof(p -> 'doc'), '') <> 'object' or length((p -> 'doc')::text) > 65536 then return 'doc'; end if;
  if jsonb_typeof(p -> 'doc' -> 'photos') = 'array' and jsonb_array_length(p -> 'doc' -> 'photos') > 0 then return 'photos_not_supported'; end if;
  if public.app_report_doc_error(p -> 'doc') is not null then return public.app_report_doc_error(p -> 'doc'); end if; -- r2（Codex SQL02）: 欄の形を決める
  if p ? 'money' and (coalesce(jsonb_typeof(p -> 'money'), '') <> 'object' or length((p -> 'money')::text) > 16384 or not public.app_report_depth_ok(p -> 'money', 4)) then return 'money'; end if;
  if p ? 'schedule_id' and jsonb_typeof(p -> 'schedule_id') <> 'null' then
    if coalesce(p ->> 'schedule_id', '') !~ '^[0-9a-fA-F-]{36}$' then return 'schedule_id'; end if;
    if not exists (select 1 from public.schedules s where s.tenant_id = p_tenant and s.id = (p ->> 'schedule_id')::uuid) then return 'schedule_not_found'; end if;
  end if;
  if p ? 'site_id' and jsonb_typeof(p -> 'site_id') <> 'null' then
    if coalesce(p ->> 'site_id', '') !~ '^[0-9a-fA-F-]{36}$' then return 'site_id'; end if;
    if not exists (select 1 from public.sites s where s.tenant_id = p_tenant and s.id = (p ->> 'site_id')::uuid and s.deleted_at is null) then return 'site_not_found'; end if;
  end if;
  return public.app_report_expense_error(p -> 'expenses');
end $function$


-- app_report_request_prior(p_tenant uuid, p_request uuid, p_hash text, p_need_money boolean) secdef=true
CREATE OR REPLACE FUNCTION public.app_report_request_prior(p_tenant uuid, p_request uuid, p_hash text, p_need_money boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare q public.app_report_requests; r public.app_reports; admin boolean;
begin
  perform pg_advisory_xact_lock(hashtext('app_report_request:' || p_tenant::text || ':' || p_request::text));
  select * into q from public.app_report_requests where tenant_id = p_tenant and request_id = p_request;
  if q.request_id is null then
    -- 前の記録が無い＝この後に日報の鍵を待つ。ここでは所属を押さえない（待つ間の停止・降格を止めない）。待ち終わった後に呼び出し元が押さえて確かめる
    if not public.can_write_business(p_tenant) or (p_need_money and not public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
    return null;
  end if;
  -- 前の記録がある＝この先は待たずに返すだけ。所属を押さえてから、今の権限で作り直す
  perform public.app_report_hold_member(p_tenant);
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  admin := public.can_view_money(p_tenant);
  if p_need_money and not admin then return jsonb_build_object('result', 'forbidden'); end if;
  if q.payload_hash <> p_hash or q.user_id <> auth.uid() then return jsonb_build_object('result', 'request_reused'); end if;
  select * into r from public.app_reports where tenant_id = p_tenant and id = q.report_id;
  return jsonb_build_object('result', q.result_kind, 'duplicate', true,
    case when q.result_kind in ('conflict', 'exists') then 'current' else 'report' end,
    case when r.id is not null and r.deleted_at is null then public.app_report_json(r, admin) else null end);
end $function$


-- app_site_ok(p_tenant uuid, p_site uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_site_ok(p_tenant uuid, p_site uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.sites s where s.tenant_id = p_tenant and s.id = p_site and s.deleted_at is null);
$function$


-- can_view_business(t uuid) secdef=true
CREATE OR REPLACE FUNCTION public.can_view_business(t uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.session_alive() and exists (select 1 from public.tenant_memberships m
                 join public.tenants tn on tn.id = m.tenant_id
                 where m.tenant_id = t and m.user_id = auth.uid() and m.status = 'active'
                   and tn.status in ('active','read_only')
                   and m.role in ('owner','office','foreman')
                   and (m.role not in ('owner','office') or public.session_verified()));
$function$


-- can_view_money(t uuid) secdef=true
CREATE OR REPLACE FUNCTION public.can_view_money(t uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.can_view_business(t) and public.has_role(t, array['owner','office']::public.member_role[]);
$function$


-- can_view_wages(t uuid) secdef=true
CREATE OR REPLACE FUNCTION public.can_view_wages(t uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.session_alive() and exists (select 1 from public.tenant_memberships m
                 join public.tenants tn on tn.id = m.tenant_id
                 where m.tenant_id = t and m.user_id = auth.uid() and m.status = 'active'
                   and tn.status in ('active','read_only')
                   and (m.role = 'owner' or (m.role = 'office' and m.can_view_wages))
                   and public.session_verified());
$function$


-- can_write_business(t uuid) secdef=true
CREATE OR REPLACE FUNCTION public.can_write_business(t uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.session_alive() and exists (select 1 from public.tenant_memberships m
                 join public.tenants tn on tn.id = m.tenant_id
                 where m.tenant_id = t and m.user_id = auth.uid() and m.status = 'active'
                   and tn.status = 'active'
                   and m.role in ('owner','office','foreman')
                   and (m.role not in ('owner','office') or public.session_verified()));
$function$


-- forbid_tenant_change() secdef=false
CREATE OR REPLACE FUNCTION public.forbid_tenant_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if new.tenant_id is distinct from old.tenant_id then
    raise exception 'tenant_id は変更できません（表 %）', tg_table_name using errcode = '42501';
  end if;
  return new;
end $function$


-- has_role(t uuid, roles member_role[]) secdef=true
CREATE OR REPLACE FUNCTION public.has_role(t uuid, roles member_role[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.session_alive() and exists (select 1 from public.tenant_memberships m
                 join public.tenants tn on tn.id = m.tenant_id
                 where m.tenant_id = t and m.user_id = auth.uid() and m.status = 'active'
                   and tn.status in ('active','read_only')
                   and m.role = any(roles)
                   and (m.role not in ('owner','office') or public.session_verified()));
$function$


-- is_member(t uuid) secdef=true
CREATE OR REPLACE FUNCTION public.is_member(t uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.session_alive() and exists (select 1 from public.tenant_memberships m
                 join public.tenants tn on tn.id = m.tenant_id
                 where m.tenant_id = t and m.user_id = auth.uid() and m.status = 'active'
                   and tn.status in ('active','read_only')
                   and (m.role not in ('owner','office') or public.session_verified()));
$function$


-- master_hold_member(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.master_hold_member(p_tenant uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform 1 from public.tenant_memberships m where m.tenant_id = p_tenant and m.user_id = auth.uid() for share;
end $function$


-- master_is_admin(t uuid) secdef=true
CREATE OR REPLACE FUNCTION public.master_is_admin(t uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.can_write_business(t) and public.has_role(t, array['owner','office']::public.member_role[]);
$function$


-- master_out(p_tenant uuid, p_kind text, r jsonb, p_money boolean, p_wages boolean) secdef=true
CREATE OR REPLACE FUNCTION public.master_out(p_tenant uuid, p_kind text, r jsonb, p_money boolean, p_wages boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o jsonb; k text;
begin
  if r is null then return null; end if;
  o := jsonb_build_object('id', r -> 'id', 'kind', p_kind, 'version', r -> 'version', 'updated_at', r -> 'updated_at',
                          'hidden', (r ->> 'deleted_at') is not null, 'from_old_web', (r ->> 'legacy_source') is not null);
  foreach k in array public.master_fields(p_kind, false) loop
    if not public.master_is_money_key(k) or p_money then o := o || jsonb_build_object(k, r -> k); end if;
  end loop;
  if p_kind = 'worker' then
    if p_wages then
      o := o || jsonb_build_object('daily_rate', (select to_jsonb(wp.daily_rate) from public.worker_private wp where wp.tenant_id = p_tenant and wp.worker_id = (r ->> 'id')::uuid));
    end if;
    o := o || jsonb_build_object('money_visible', p_wages);
  else
    if p_money then
      foreach k in array public.master_fields(p_kind, true) loop o := o || jsonb_build_object(k, r -> k); end loop;
    end if;
    o := o || jsonb_build_object('money_visible', p_money);
  end if;
  return o;
end $function$


-- master_request_prior(p_tenant uuid, p_request uuid, p_hash text, p_kind text, p_need_admin boolean) secdef=true
CREATE OR REPLACE FUNCTION public.master_request_prior(p_tenant uuid, p_request uuid, p_hash text, p_kind text, p_need_admin boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare q public.master_requests; adm boolean; wages boolean;
begin
  perform pg_advisory_xact_lock(hashtext('master_request:' || p_tenant::text || ':' || p_request::text));
  select * into q from public.master_requests where tenant_id = p_tenant and request_id = p_request;
  if q.request_id is null then
    if not public.can_write_business(p_tenant) or (p_need_admin and not public.master_is_admin(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
    return null;
  end if;
  perform public.master_hold_member(p_tenant);
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  adm := public.can_view_money(p_tenant); wages := public.can_view_wages(p_tenant);
  if p_need_admin and not public.master_is_admin(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if q.payload_hash <> p_hash or q.user_id <> auth.uid() then return jsonb_build_object('result', 'request_reused'); end if;
  return jsonb_build_object('result', q.result_kind, 'duplicate', true,
    'item', public.master_out(p_tenant, q.kind, public.master_row(p_tenant, q.kind, q.target_id, false), adm, wages));
end $function$


-- master_row(p_tenant uuid, p_kind text, p_id uuid, p_lock boolean) secdef=true
CREATE OR REPLACE FUNCTION public.master_row(p_tenant uuid, p_kind text, p_id uuid, p_lock boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r jsonb;
begin
  if not public.master_kind_ok(p_kind) or p_id is null then return null; end if;
  execute format('select to_jsonb(t) from public.%I t where t.tenant_id = $1 and t.id = $2%s%s',
                 public.master_table(p_kind), public.master_type_sql(p_kind), case when p_lock then ' for update' else '' end)
    into r using p_tenant, p_id;
  return r;
end $function$


-- master_usage(p_tenant uuid, p_kind text, p_id uuid) secdef=true
CREATE OR REPLACE FUNCTION public.master_usage(p_tenant uuid, p_kind text, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u jsonb := '{}'::jsonb; idt text := p_id::text; leg text; n bigint; r jsonb;
begin
  r := public.master_row(p_tenant, p_kind, p_id, false);
  leg := nullif(r ->> 'legacy_id', '');
  if leg is not null and char_length(leg) < 6 then leg := null; end if; -- 短い旧 ID は json の文字検索で誤って当たるので、列の一致だけに使う（下で別に数える）
  if p_kind = 'site' then
    select count(*) into n from public.schedules x where x.tenant_id = p_tenant and x.site_id = p_id; u := u || jsonb_build_object('schedules', n);
    select count(*) into n from public.daily_reports x where x.tenant_id = p_tenant and x.site_id = p_id; u := u || jsonb_build_object('daily_reports', n);
    select count(*) into n from public.estimates x where x.tenant_id = p_tenant and x.site_id = p_id; u := u || jsonb_build_object('estimates', n);
    select count(*) into n from public.cost_plan_lines x where x.tenant_id = p_tenant and x.site_id = p_id; u := u || jsonb_build_object('cost_plan_lines', n);
    select count(*) into n from public.site_contract_items x where x.tenant_id = p_tenant and x.site_id = p_id; u := u || jsonb_build_object('site_contract_items', n);
    select count(*) into n from public.site_pipeline x where x.tenant_id = p_tenant and x.site_id = p_id; u := u || jsonb_build_object('site_pipeline', n);
    if to_regclass('public.site_documents') is not null then
      execute 'select count(*) from public.site_documents x where x.tenant_id = $1 and x.site_id = $2' into n using p_tenant, p_id; u := u || jsonb_build_object('site_documents', n);
    end if;
    if to_regclass('public.app_reports') is not null then
      execute 'select count(*) from public.app_reports x where x.tenant_id = $1 and x.site_id = $2' into n using p_tenant, p_id; u := u || jsonb_build_object('app_reports', n);
    end if;
  elsif p_kind = 'worker' then
    select count(*) into n from public.schedule_resources x where x.tenant_id = p_tenant and (x.resolved_id = p_id or x.resource_id = idt or (r ->> 'legacy_id' is not null and x.resource_id = r ->> 'legacy_id')); u := u || jsonb_build_object('schedule_resources', n);
    select count(*) into n from public.site_pipeline x where x.tenant_id = p_tenant and x.owner_worker_id = p_id; u := u || jsonb_build_object('site_pipeline', n);
    -- r2: 名前だけで残っている予定の行（旧データで ID が無い行）も、使われているとして数える
    select count(*) into n from public.schedule_resources x where x.tenant_id = p_tenant and x.resolved_id is null and coalesce(x.resource_id, '') not in (idt, coalesce(r ->> 'legacy_id', '')) and x.name_snapshot = r ->> 'name' and x.resource_type = 'worker'; u := u || jsonb_build_object('schedule_resources_name', n);
    select count(*) into n from public.invites x where x.tenant_id = p_tenant and x.worker_id = p_id; u := u || jsonb_build_object('invites', n);
    u := u || jsonb_build_object('linked_login', case when (r ->> 'user_id') is not null then 1 else 0 end);
    select count(*) into n from public.daily_reports x where x.tenant_id = p_tenant and (x.raw_json::text like '%' || idt || '%' or (leg is not null and x.raw_json::text like '%' || leg || '%')); u := u || jsonb_build_object('daily_reports_json', n);
    if to_regclass('public.app_reports') is not null then
      execute 'select count(*) from public.app_reports x where x.tenant_id = $1 and (x.doc::text like ''%'' || $2 || ''%'' or ($3::text is not null and x.doc::text like ''%'' || $3 || ''%''))' into n using p_tenant, idt, leg; u := u || jsonb_build_object('app_reports_json', n);
    end if;
  elsif p_kind in ('client','vendor') then
    select count(*) into n from public.sites x where x.tenant_id = p_tenant and x.client_id = p_id; u := u || jsonb_build_object('sites', n);
    select count(*) into n from public.estimates x where x.tenant_id = p_tenant and x.client_id = p_id; u := u || jsonb_build_object('estimates', n);
    select count(*) into n from public.daily_reports x where x.tenant_id = p_tenant and x.client_id = p_id; u := u || jsonb_build_object('daily_reports', n);
    select count(*) into n from public.cost_plan_lines x where x.tenant_id = p_tenant and x.client_id = p_id; u := u || jsonb_build_object('cost_plan_lines', n);
    select count(*) into n from public.catalog_items x where x.tenant_id = p_tenant and x.vendor_id = p_id; u := u || jsonb_build_object('catalog_items', n);
    select count(*) into n from public.partner_contacts x where x.tenant_id = p_tenant and x.partner_id = p_id; u := u || jsonb_build_object('partner_contacts', n);
  elsif p_kind in ('material','machine','subcontract') then
    select count(*) into n from public.schedule_resources x where x.tenant_id = p_tenant and (x.resource_id = idt or x.resolved_id = p_id or (r ->> 'legacy_id' is not null and x.resource_id = r ->> 'legacy_id')); u := u || jsonb_build_object('schedule_resources', n);
    select count(*) into n from public.schedule_resources x where x.tenant_id = p_tenant and x.resolved_id is null and coalesce(x.resource_id, '') not in (idt, coalesce(r ->> 'legacy_id', '')) and x.name_snapshot = r ->> 'name' and x.resource_type = p_kind; u := u || jsonb_build_object('schedule_resources_name', n);
    select count(*) into n from public.estimate_lines x where x.tenant_id = p_tenant and (concat_ws('|', x.machines_json::text, x.materials_json::text, x.outsourcing_json::text, x.structure_json::text) like '%' || idt || '%'
                                                                                         or (leg is not null and concat_ws('|', x.machines_json::text, x.materials_json::text, x.outsourcing_json::text, x.structure_json::text) like '%' || leg || '%')); u := u || jsonb_build_object('estimate_lines_json', n);
    select count(*) into n from public.cost_plan_lines x where x.tenant_id = p_tenant and (concat_ws('|', x.materials_json::text, x.machines_json::text) like '%' || idt || '%'
                                                                                          or (leg is not null and concat_ws('|', x.materials_json::text, x.machines_json::text) like '%' || leg || '%')); u := u || jsonb_build_object('cost_plan_lines_json', n);
    select count(*) into n from public.daily_reports x where x.tenant_id = p_tenant and (x.raw_json::text like '%' || idt || '%' or (leg is not null and x.raw_json::text like '%' || leg || '%')); u := u || jsonb_build_object('daily_reports_json', n);
    if to_regclass('public.app_reports') is not null then
      execute 'select count(*) from public.app_reports x where x.tenant_id = $1 and (x.doc::text like ''%'' || $2 || ''%'' or ($3::text is not null and x.doc::text like ''%'' || $3 || ''%''))' into n using p_tenant, idt, leg; u := u || jsonb_build_object('app_reports_json', n);
    end if;
  elsif p_kind = 'vehicle' then
    select count(*) into n from public.daily_reports x where x.tenant_id = p_tenant and (x.raw_json::text like '%' || idt || '%' or (leg is not null and x.raw_json::text like '%' || leg || '%')); u := u || jsonb_build_object('daily_reports_json', n);
    if to_regclass('public.app_reports') is not null then
      execute 'select count(*) from public.app_reports x where x.tenant_id = $1 and (x.doc::text like ''%'' || $2 || ''%'' or ($3::text is not null and x.doc::text like ''%'' || $3 || ''%''))' into n using p_tenant, idt, leg; u := u || jsonb_build_object('app_reports_json', n);
    end if;
  end if;
  return u || jsonb_build_object('total', (select coalesce(sum(value::text::bigint), 0) from jsonb_each(u)));
end $function$


-- master_write(p_tenant uuid, p_kind text, p_id uuid, p jsonb, p_new boolean, p_admin boolean, p_wages boolean, p_isadm boolean) secdef=true
CREATE OR REPLACE FUNCTION public.master_write(p_tenant uuid, p_kind text, p_id uuid, p jsonb, p_new boolean, p_admin boolean, p_wages boolean, p_isadm boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_kind = 'site' then
    if p_new then
      insert into public.sites (tenant_id, id, name, short_name, address, contract_type, status, client_id, contract_amount, target_margin_rate, shown_expense_rate, welfare_rate, version, created_at, updated_at)
      values (p_tenant, p_id, btrim(p ->> 'name'), public.master_txt(p, 'short_name'), public.master_txt(p, 'address'), public.master_txt(p, 'contract_type'),
              case when p_isadm then coalesce(public.master_txt(p, 'status'), 'active') else 'unconfirmed' end,
              nullif(p ->> 'client_id', '')::uuid,
              case when p_admin then public.master_num(p, 'contract_amount') end, case when p_admin then public.master_num(p, 'target_margin_rate') end,
              case when p_admin then public.master_num(p, 'shown_expense_rate') end, case when p_admin then public.master_num(p, 'welfare_rate') end, 1, now(), now());
    else
      update public.sites set
        name = case when p ? 'name' then btrim(p ->> 'name') else name end,
        short_name = case when p ? 'short_name' then public.master_txt(p, 'short_name') else short_name end,
        address = case when p ? 'address' then public.master_txt(p, 'address') else address end,
        contract_type = case when p ? 'contract_type' then public.master_txt(p, 'contract_type') else contract_type end,
        status = case when p_isadm and p ? 'status' then p ->> 'status' else status end,
        client_id = case when p ? 'client_id' then nullif(p ->> 'client_id', '')::uuid else client_id end,
        contract_amount = case when p_admin and p ? 'contract_amount' then public.master_num(p, 'contract_amount') else contract_amount end,
        target_margin_rate = case when p_admin and p ? 'target_margin_rate' then public.master_num(p, 'target_margin_rate') else target_margin_rate end,
        shown_expense_rate = case when p_admin and p ? 'shown_expense_rate' then public.master_num(p, 'shown_expense_rate') else shown_expense_rate end,
        welfare_rate = case when p_admin and p ? 'welfare_rate' then public.master_num(p, 'welfare_rate') else welfare_rate end,
        version = version + 1, updated_at = now()
      where tenant_id = p_tenant and id = p_id;
    end if;
  elsif p_kind = 'worker' then
    if p_new then
      insert into public.workers (tenant_id, id, name, schedule_short, gc_short, worker_type, color, status, version, created_at, updated_at)
      values (p_tenant, p_id, btrim(p ->> 'name'), public.master_txt(p, 'schedule_short'), public.master_txt(p, 'gc_short'), public.master_txt(p, 'worker_type'),
              public.master_txt(p, 'color'), coalesce(public.master_txt(p, 'status'), 'active'), 1, now(), now());
    else
      update public.workers set
        name = case when p ? 'name' then btrim(p ->> 'name') else name end,
        schedule_short = case when p ? 'schedule_short' then public.master_txt(p, 'schedule_short') else schedule_short end,
        gc_short = case when p ? 'gc_short' then public.master_txt(p, 'gc_short') else gc_short end,
        worker_type = case when p ? 'worker_type' then public.master_txt(p, 'worker_type') else worker_type end,
        color = case when p ? 'color' then public.master_txt(p, 'color') else color end,
        status = case when p ? 'status' then p ->> 'status' else status end,
        version = version + 1, updated_at = now()
      where tenant_id = p_tenant and id = p_id;
    end if;
    if p_wages and p ? 'daily_rate' then
      insert into public.worker_private (tenant_id, worker_id, daily_rate, updated_at) values (p_tenant, p_id, public.master_num(p, 'daily_rate'), now())
      on conflict (tenant_id, worker_id) do update set daily_rate = excluded.daily_rate, updated_at = now();
    end if;
  elsif p_kind in ('client','vendor') then
    if p_new then
      insert into public.business_partners (tenant_id, id, name, short_name, partner_type, color, text_color, address, active, version, created_at, updated_at)
      values (p_tenant, p_id, btrim(p ->> 'name'), public.master_txt(p, 'short_name'), p_kind, public.master_txt(p, 'color'), public.master_txt(p, 'text_color'),
              public.master_txt(p, 'address'), coalesce((p ->> 'active')::boolean, true), 1, now(), now());
    else
      update public.business_partners set
        name = case when p ? 'name' then btrim(p ->> 'name') else name end,
        short_name = case when p ? 'short_name' then public.master_txt(p, 'short_name') else short_name end,
        color = case when p ? 'color' then public.master_txt(p, 'color') else color end,
        text_color = case when p ? 'text_color' then public.master_txt(p, 'text_color') else text_color end,
        address = case when p ? 'address' then public.master_txt(p, 'address') else address end,
        active = case when p ? 'active' then (p ->> 'active')::boolean else active end,
        version = version + 1, updated_at = now()
      where tenant_id = p_tenant and id = p_id and partner_type = p_kind;
    end if;
  elsif p_kind in ('material','machine','subcontract') then
    if p_new then
      insert into public.catalog_items (tenant_id, id, item_type, name, spec, category, unit, unit_price, vendor_name, vendor_id, note, version, created_at, updated_at)
      values (p_tenant, p_id, p_kind, btrim(p ->> 'name'), public.master_txt(p, 'spec'), public.master_txt(p, 'category'), public.master_txt(p, 'unit'),
              case when p_admin then public.master_num(p, 'unit_price') end, public.master_txt(p, 'vendor_name'), nullif(p ->> 'vendor_id', '')::uuid, public.master_txt(p, 'note'), 1, now(), now());
    else
      update public.catalog_items set
        name = case when p ? 'name' then btrim(p ->> 'name') else name end,
        spec = case when p ? 'spec' then public.master_txt(p, 'spec') else spec end,
        category = case when p ? 'category' then public.master_txt(p, 'category') else category end,
        unit = case when p ? 'unit' then public.master_txt(p, 'unit') else unit end,
        unit_price = case when p_admin and p ? 'unit_price' then public.master_num(p, 'unit_price') else unit_price end,
        vendor_name = case when p ? 'vendor_name' then public.master_txt(p, 'vendor_name') else vendor_name end,
        vendor_id = case when p ? 'vendor_id' then nullif(p ->> 'vendor_id', '')::uuid else vendor_id end,
        note = case when p ? 'note' then public.master_txt(p, 'note') else note end,
        version = version + 1, updated_at = now()
      where tenant_id = p_tenant and id = p_id and item_type = p_kind;
    end if;
  elsif p_kind = 'vehicle' then
    if p_new then
      insert into public.vehicles (tenant_id, id, name, plate, fuel_efficiency, fuel_price, note, version, created_at, updated_at)
      values (p_tenant, p_id, btrim(p ->> 'name'), public.master_txt(p, 'plate'), public.master_num(p, 'fuel_efficiency'),
              case when p_admin then public.master_num(p, 'fuel_price') end, public.master_txt(p, 'note'), 1, now(), now());
    else
      update public.vehicles set
        name = case when p ? 'name' then btrim(p ->> 'name') else name end,
        plate = case when p ? 'plate' then public.master_txt(p, 'plate') else plate end,
        fuel_efficiency = case when p ? 'fuel_efficiency' then public.master_num(p, 'fuel_efficiency') else fuel_efficiency end,
        fuel_price = case when p_admin and p ? 'fuel_price' then public.master_num(p, 'fuel_price') else fuel_price end,
        note = case when p ? 'note' then public.master_txt(p, 'note') else note end,
        version = version + 1, updated_at = now()
      where tenant_id = p_tenant and id = p_id;
    end if;
  end if;
end $function$


-- member_caller_role(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.member_caller_role(p_tenant uuid)
 RETURNS member_role
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select m.role from public.tenant_memberships m join public.tenants t on t.id = m.tenant_id
   where m.tenant_id = p_tenant and m.user_id = auth.uid() and m.status = 'active' and t.status = 'active'
     and public.session_alive() and (m.role not in ('owner','office') or public.session_verified())
   limit 1;
$function$


-- schedule_apply_resources(p_tenant uuid, p_sid uuid, p jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_apply_resources(p_tenant uuid, p_sid uuid, p jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r jsonb; nxt integer;
begin
  if not p ? 'resource_changes' then return; end if;
  select coalesce(max(sort_order), 0) into nxt from public.schedule_resources where tenant_id = p_tenant and schedule_id = p_sid;
  for r in select value from jsonb_array_elements(p -> 'resource_changes') loop
    if r ->> 'op' = 'delete' then
      delete from public.schedule_resources where tenant_id = p_tenant and schedule_id = p_sid and id = (r ->> 'id')::uuid;
    elsif r ->> 'op' = 'update' then
      update public.schedule_resources set
        resource_id = case when r ? 'resource_id' then nullif(r ->> 'resource_id', '') else resource_id end,
        resolved_id = case when r ? 'resolved_id' then (r ->> 'resolved_id')::uuid else resolved_id end,
        name_snapshot = case when r ? 'name' then nullif(r ->> 'name', '') else name_snapshot end,
        qty = case when r ? 'qty' then (r ->> 'qty')::numeric else qty end,
        unit = case when r ? 'unit' then nullif(r ->> 'unit', '') else unit end
      where tenant_id = p_tenant and schedule_id = p_sid and id = (r ->> 'id')::uuid;
    else
      nxt := nxt + 1;
      insert into public.schedule_resources (tenant_id, schedule_id, resource_type, resource_id, resolved_id, name_snapshot, qty, unit, sort_order)
      values (p_tenant, p_sid, r ->> 'type', nullif(r ->> 'resource_id', ''),
              case when public.schedule_jt(r -> 'resolved_id') = 'string' then (r ->> 'resolved_id')::uuid else null end,
              nullif(r ->> 'name', ''), case when public.schedule_jt(r -> 'qty') = 'number' then (r ->> 'qty')::numeric else null end,
              nullif(r ->> 'unit', ''), nxt);
    end if;
  end loop;
end $function$


-- schedule_can_view_unclassified(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_can_view_unclassified(p_tenant uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.can_view_business(p_tenant) and public.can_view_wages(p_tenant);
$function$


-- schedule_json(p_tenant uuid, p_id uuid) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_json(p_tenant uuid, p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'id', s.id, 'site_id', s.site_id, 'site_name', st.name, 'start_date', s.start_date, 'end_date', s.end_date,
    'content', s.content, 'status', s.status, 'version', s.version, 'updated_at', s.updated_at, 'deleted', s.deleted_at is not null,
    'source', coalesce(s.legacy_source, ''), 'legacy_id', s.legacy_id, -- 旧データの行を追える（現場が未確認の予定など）
    'resources', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'type', r.resource_type, 'resource_id', r.resource_id, 'resolved_id', r.resolved_id,
        'name', r.name_snapshot, 'qty', r.qty, 'unit', r.unit) order by r.sort_order nulls last, r.created_at, r.id)
      from public.schedule_resources r where r.tenant_id = s.tenant_id and r.schedule_id = s.id), '[]'::jsonb),
    'legacy_notes', public.schedule_notes_json(s.tenant_id, s.id)) -- 呼んだ人の今の権限で作る
  from public.schedules s left join public.sites st on st.tenant_id = s.tenant_id and st.id = s.site_id
  where s.tenant_id = p_tenant and s.id = p_id;
$function$


-- schedule_legacy_repair_allowed(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair_allowed(p_tenant uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select auth.uid() is not null and public.can_write_business(p_tenant) and public.master_is_admin(p_tenant) and public.schedule_can_view_unclassified(p_tenant);
$function$


-- schedule_payload_error(p_tenant uuid, p_sid uuid, p_create boolean, p jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_payload_error(p_tenant uuid, p_sid uuid, p_create boolean, p jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r jsonb; s date; e date; t text; op text; ids uuid[] := '{}'; rid uuid; cur_s date; cur_e date; err text;
begin
  if p is null or public.schedule_jt(p) <> 'object' then return 'payload'; end if;
  if exists (select 1 from jsonb_object_keys(p) k where k not in ('site_id', 'start_date', 'end_date', 'content', 'status', 'resource_changes')) then return 'payload_keys'; end if;
  if not p_create and not exists (select 1 from jsonb_object_keys(p)) then return 'empty'; end if;
  -- 日付: 新規は両方必須。更新は送った方だけ変え、残りは今の値で前後を確かめる
  if p_create and (not p ? 'start_date' or not p ? 'end_date') then return 'dates'; end if;
  if p ? 'start_date' and (public.schedule_jt(p -> 'start_date') <> 'string' or (p ->> 'start_date') !~ '^\d{4}-\d{2}-\d{2}$') then return 'dates'; end if;
  if p ? 'end_date' and (public.schedule_jt(p -> 'end_date') <> 'string' or (p ->> 'end_date') !~ '^\d{4}-\d{2}-\d{2}$') then return 'dates'; end if;
  if not p_create then select sc.start_date, sc.end_date into cur_s, cur_e from public.schedules sc where sc.tenant_id = p_tenant and sc.id = p_sid; end if;
  begin
    s := case when p ? 'start_date' then (p ->> 'start_date')::date else cur_s end;
    e := case when p ? 'end_date' then (p ->> 'end_date')::date else cur_e end;
  exception when others then return 'dates'; end;
  if p ? 'start_date' and to_char(s, 'YYYY-MM-DD') <> p ->> 'start_date' then return 'dates'; end if;
  if p ? 'end_date' and to_char(e, 'YYYY-MM-DD') <> p ->> 'end_date' then return 'dates'; end if;
  if s is null or e is null then return 'dates'; end if;
  if e < s or e - s > 366 or s < date '2000-01-01' or e > date '2100-12-31' then return 'date_range'; end if;
  -- 現場: 新規は必須。送るなら、この会社の消していない現場（外すことはできない）
  if p_create and not p ? 'site_id' then return 'site'; end if;
  if p ? 'site_id' then
    if not public.schedule_is_uuid(p -> 'site_id') then return 'site'; end if;
    if not exists (select 1 from public.sites st where st.tenant_id = p_tenant and st.id = (p ->> 'site_id')::uuid and st.deleted_at is null) then return 'site'; end if;
  end if;
  if p ? 'content' and public.schedule_jt(p -> 'content') not in ('string', 'null') then return 'content'; end if;
  if char_length(coalesce(p ->> 'content', '')) > 1000 then return 'content'; end if;
  if p ? 'status' and (public.schedule_jt(p -> 'status') <> 'string' or (p ->> 'status') !~ '^[A-Za-z_]{1,20}$') then return 'status'; end if;
  if p ? 'resource_changes' then
    if public.schedule_jt(p -> 'resource_changes') <> 'array' then return 'resources'; end if;
    if jsonb_array_length(p -> 'resource_changes') > 100 then return 'resources'; end if;
    for r in select value from jsonb_array_elements(p -> 'resource_changes') loop
      if public.schedule_jt(r) <> 'object' or public.schedule_jt(r -> 'op') <> 'string' then return 'resource_op'; end if;
      op := r ->> 'op';
      if op = 'add' then
        if exists (select 1 from jsonb_object_keys(r) k where k not in ('op', 'type', 'resource_id', 'resolved_id', 'name', 'qty', 'unit')) then return 'resource_keys'; end if;
        t := r ->> 'type';
        if public.schedule_jt(r -> 'type') <> 'string' or t not in ('worker', 'machine', 'material', 'subcontract', 'work') then return 'resource_type'; end if;
        err := public.schedule_resource_value_error(p_tenant, t, r);
        if err is not null then return err; end if;
      elsif op in ('update', 'delete') then
        if p_create then return 'resource_op'; end if;
        if op = 'update' and exists (select 1 from jsonb_object_keys(r) k where k not in ('op', 'id', 'resource_id', 'resolved_id', 'name', 'qty', 'unit')) then return 'resource_keys'; end if;
        if op = 'delete' and exists (select 1 from jsonb_object_keys(r) k where k not in ('op', 'id')) then return 'resource_keys'; end if;
        if not public.schedule_is_uuid(r -> 'id') then return 'resource_row'; end if;
        rid := (r ->> 'id')::uuid;
        if rid = any(ids) then return 'resource_row'; end if; -- 同じ行への操作は1回だけ
        ids := ids || rid;
        select sr.resource_type into t from public.schedule_resources sr where sr.tenant_id = p_tenant and sr.schedule_id = p_sid and sr.id = rid;
        if t is null then return 'resource_row'; end if; -- この予定の行ではない（他の予定・他社・消えた行）
        if op = 'update' then
          if not exists (select 1 from jsonb_object_keys(r) k where k <> 'op' and k <> 'id') then return 'resource_keys'; end if;
          err := public.schedule_resource_value_error(p_tenant, t, r);
          if err is not null then return err; end if;
        end if;
      else
        return 'resource_op';
      end if;
    end loop;
  end if;
  return null;
end $function$


-- schedule_request_prior(p_tenant uuid, p_request uuid, p_hash text) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_request_prior(p_tenant uuid, p_request uuid, p_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare q public.schedule_requests;
begin
  perform pg_advisory_xact_lock(hashtext('schedule_request:' || p_tenant::text || ':' || p_request::text));
  select * into q from public.schedule_requests where tenant_id = p_tenant and request_id = p_request;
  if q.request_id is null then return null; end if;
  if q.payload_hash <> p_hash or q.user_id <> auth.uid() then return jsonb_build_object('result', 'request_reused'); end if;
  -- 結果（保存した・競合した等）と版は前のまま返す（冪等）。ただし旧データの文章は、記録した時ではなく**今の権限**で作り直す
  return public.schedule_request_reproject(p_tenant, q.result) || jsonb_build_object('duplicate', true);
end $function$


-- session_verified() secdef=true
CREATE OR REPLACE FUNCTION public.session_verified()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select bool_or(a ->> 'method' in ('otp','magiclink'))
                   from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) a), false)
      or exists (select 1 from public.login_codes c
                 where c.session_id = nullif(auth.jwt() ->> 'session_id', '')::uuid
                   and c.user_id = auth.uid()
                   and c.verified_at is not null);
$function$


-- site_library_can_read(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.site_library_can_read(p_tenant uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  -- Preserve the existing owner/office verification requirements. Only worker
  -- schedule/file reads are added; this does not relax privileged sign-in.
  select public.can_view_business(p_tenant) or (public.session_alive() and exists(select 1 from public.tenant_memberships m
    join public.tenants t on t.id=m.tenant_id where m.tenant_id=p_tenant and m.user_id=auth.uid()
    and m.status='active' and t.status in ('active','read_only') and m.role::text='worker'));
$function$


-- site_pipeline_items(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.site_pipeline_items(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(public.site_pipeline_row_json(p) order by
    array_position(array['lead','contracted','active','additional','corrective','inspection','done','lost'], p.stage), p.updated_at desc, p.site_name), '[]'::jsonb)
  from public.site_pipeline p where p.tenant_id = p_tenant and p.deleted_at is null;
$function$


-- touch_updated_at() secdef=false
CREATE OR REPLACE FUNCTION public.touch_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin new.updated_at := now(); return new; end $function$



-- ===== 追補 (X-05 #2) =====
-- app_approval_json(a app_report_approvals) secdef=true
CREATE OR REPLACE FUNCTION public.app_approval_json(a app_report_approvals)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('report_id', a.report_id, 'approved_version', a.approved_version, 'approved_at', a.approved_at, 'note', a.note,
    'mine', a.approved_by = auth.uid(), 'revoked', a.revoked_at is not null, 'revoked_at', a.revoked_at, 'revoke_reason', a.revoke_reason);
$function$


-- app_cost_sheet_json(c app_cost_sheets) secdef=true
CREATE OR REPLACE FUNCTION public.app_cost_sheet_json(c app_cost_sheets)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('site_id', c.site_id, 'estimate_id', c.estimate_id, 'rows', c.rows, 'version', c.version, 'updated_at', c.updated_at);
$function$


-- app_dekidaka_frozen_error(p_old jsonb, p_new jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.app_dekidaka_frozen_error(p_old jsonb, p_new jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare op jsonb; np jsonb; i integer; j integer; n integer; oh integer; nh jsonb; last jsonb;

  seen_draft boolean := false; ids text[] := '{}'; oid text; lastf integer := -1; frozen_now boolean := false;
begin
  if p_new is not null and (jsonb_typeof(p_new -> 'periods') is distinct from 'array') then return 'periods'; end if;
  -- Codex Q07: 回の形。ID は必須・64 字まで・重複なし。status は画面と同じ 4 つ。確定した回は先頭から続く（下書きの後に確定の回を置かない）
  n := jsonb_array_length(coalesce(p_new -> 'periods', '[]'::jsonb));
  for j in 0 .. n - 1 loop
    np := p_new -> 'periods' -> j;
    if jsonb_typeof(np) is distinct from 'object' or jsonb_typeof(np -> 'id') is distinct from 'string' or coalesce(char_length(np ->> 'id'), 0) not between 1 and 64 then return 'period_id'; end if;
    if (np ->> 'id') = any (ids) then return 'period_duplicate'; end if;
    ids := ids || (np ->> 'id');
    if coalesce(np ->> 'status', 'draft') not in ('draft', 'applied', 'assessed', 'billed') then return 'period_status'; end if;
    if coalesce(np ->> 'status', 'draft') = 'draft' then seen_draft := true; else frozen_now := true; if seen_draft then return 'frozen_order'; end if; end if;
  end loop;
  if p_old is null or jsonb_typeof(p_old -> 'periods') is distinct from 'array' then return null; end if;
  -- Codex Q06: 前の保存で最後に確定していた回までは、回の並び（ID の順）をそのまま（並べ替え・抜き取り・前への差し込みをしない）
  for i in 0 .. jsonb_array_length(p_old -> 'periods') - 1 loop
    if coalesce(p_old -> 'periods' -> i ->> 'status', 'draft') <> 'draft' then lastf := i; end if;
  end loop;
  for i in 0 .. lastf loop
    if i >= n or (p_new -> 'periods' -> i ->> 'id') is distinct from (p_old -> 'periods' -> i ->> 'id') then return 'frozen_order'; end if;
  end loop;
  -- Codex Q11: 確定した回が 1 つでもあれば、契約の明細・値引・税率は変えない（画面の anyFrozen と同じ。正式に解除してから直す）
  if lastf >= 0 and ((p_new -> 'contract') is distinct from (p_old -> 'contract') or (p_new -> 'header' -> 'taxRate') is distinct from (p_old -> 'header' -> 'taxRate')) then return 'contract_frozen'; end if;
  for i in 0 .. jsonb_array_length(p_old -> 'periods') - 1 loop
    op := p_old -> 'periods' -> i;
    if coalesce(op ->> 'status', 'draft') = 'draft' then continue; end if;
    np := null;
    for j in 0 .. n - 1 loop if (p_new -> 'periods' -> j ->> 'id') = (op ->> 'id') then np := p_new -> 'periods' -> j; exit; end if; end loop;
    if np is null then return 'frozen_removed'; end if;
    if np = op then continue; end if; -- そのまま
    -- 解除: draft に戻し、frozen を外し、history を 1 つ足し、その最後が 確定解除＋理由。前の history は変えない。後ろの回は全部 draft
    oh := coalesce(jsonb_array_length(op -> 'history'), 0); nh := np -> 'history';
    if coalesce(np ->> 'status', '') <> 'draft' or np ? 'frozen' or jsonb_typeof(nh) is distinct from 'array' or jsonb_array_length(nh) <> oh + 1 then return 'frozen_changed'; end if;
    for j in 0 .. oh - 1 loop if (nh -> j) <> (op -> 'history' -> j) then return 'frozen_changed'; end if; end loop;
    last := nh -> oh;
    if last ->> 'action' <> '確定解除' or char_length(btrim(coalesce(last ->> 'note', ''))) = 0 then return 'unlock_reason'; end if;
    for j in 0 .. n - 1 loop
      if j > (select k from generate_series(0, n - 1) k where (p_new -> 'periods' -> k ->> 'id') = (op ->> 'id')) and coalesce(p_new -> 'periods' -> j ->> 'status', 'draft') <> 'draft' then return 'later_frozen'; end if;
    end loop;
  end loop;
  return null;
end $function$


-- app_estimate_json(e app_estimates) secdef=true
CREATE OR REPLACE FUNCTION public.app_estimate_json(e app_estimates)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('id', e.id, 'site_id', e.site_id, 'type', e.type, 'status', e.status, 'title', e.title, 'doc', e.doc, 'version', e.version, 'updated_at', e.updated_at);
$function$


-- app_ledger_bank_json(c app_ledger_bank) secdef=true
CREATE OR REPLACE FUNCTION public.app_ledger_bank_json(c app_ledger_bank)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('doc', case when c.doc ? 'sites' then jsonb_set(c.doc, '{sites}', coalesce((select jsonb_object_agg(e.key, e.value) from jsonb_each(c.doc -> 'sites') e where public.app_site_ok(c.tenant_id, e.key::uuid)), '{}'::jsonb)) else c.doc end, 'version', c.version, 'updated_at', c.updated_at);
$function$


-- app_ledger_monthly_error(m jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.app_ledger_monthly_error(m jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare k text; x text; n integer := 0;
begin
  if jsonb_typeof(m) <> 'object' then return 'monthly'; end if;
  for k in select jsonb_object_keys(m) loop
    n := n + 1; if n > 60 then return 'monthly_count'; end if;
    if k <> 'before' and k !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then return 'monthly_key'; end if;
    if jsonb_typeof(m -> k) <> 'object' then return 'monthly_cell'; end if;
    for x in select jsonb_object_keys(m -> k) loop
      if x not in ('t', 'g') or jsonb_typeof(m -> k -> x) <> 'number' or (m -> k ->> x) !~ '^[0-9]{1,13}$' then return 'monthly_value'; end if;
    end loop;
  end loop;
  return null;
end $function$


-- app_ledger_settings_json(c app_ledger_settings) secdef=true
CREATE OR REPLACE FUNCTION public.app_ledger_settings_json(c app_ledger_settings)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('doc', c.doc, 'version', c.version, 'updated_at', c.updated_at);
$function$


-- app_pilot_bind_session(p_user uuid, p_session uuid, p_note text) secdef=true
CREATE OR REPLACE FUNCTION public.app_pilot_bind_session(p_user uuid, p_session uuid, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id bigint;
begin
  if auth.uid() is not null then raise exception 'forbidden'; end if;
  if p_user is null or p_session is null then raise exception 'invalid'; end if;
  if not exists (select 1 from auth.sessions s where s.id = p_session and s.user_id = p_user) then return jsonb_build_object('result', 'not_found'); end if;
  insert into public.app_session_life_pilot (user_id, session_id, note) values (p_user, p_session, p_note) on conflict (session_id) where session_id is not null do nothing returning id into v_id;
  return jsonb_build_object('result', 'ok', 'bound', v_id is not null);
end $function$


-- app_receipt_expire(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_receipt_expire(p_tenant uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.app_receipts set status = 'failed', fail_reason = 'upload_expired', updated_at = clock_timestamp()
   where tenant_id = p_tenant and status = 'pending_upload' and expires_at <= clock_timestamp();  -- 処理の開始時刻（now）ではなく今の時刻で判定
$function$


-- app_receipt_expire_one(p_tenant uuid, p_receipt uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_receipt_expire_one(p_tenant uuid, p_receipt uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.app_receipts set status = 'failed', fail_reason = 'upload_expired', updated_at = clock_timestamp()
   where tenant_id = p_tenant and id = p_receipt and status = 'pending_upload' and expires_at <= clock_timestamp();
$function$


-- app_receipt_json(r app_receipts, p_admin boolean) secdef=true
CREATE OR REPLACE FUNCTION public.app_receipt_json(r app_receipts, p_admin boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'id', r.id, 'schedule_id', r.schedule_id, 'occ_date', r.occ_date, 'site_id', r.site_id,
    'site_name', (select s.name from public.sites s where s.tenant_id = r.tenant_id and s.id = r.site_id),
    'submitted_by', r.submitted_by,
    'submitted_by_name', (select coalesce(m.display_name, (select w.name from public.workers w where w.tenant_id = r.tenant_id and w.user_id = r.submitted_by and w.deleted_at is null order by w.created_at limit 1))
                            from public.tenant_memberships m where m.tenant_id = r.tenant_id and m.user_id = r.submitted_by),
    'mine', r.submitted_by = auth.uid(),
    'status', r.status, 'mime', r.mime, 'size_bytes', r.size_bytes,
    'merchant', r.merchant, 'receipt_date', r.receipt_date, 'total_yen', r.total_yen, 'tax_yen', r.tax_yen, 'tax_absent', r.tax_absent,
    'category', r.category, 'note', r.note, 'items', r.items, 'ack_possible_duplicate', r.ack_possible_duplicate,
    'fail_reason', r.fail_reason, 'created_at', r.created_at, 'submitted_at', r.submitted_at, 'expires_at', r.expires_at,
    'report_reflected', false,              -- 日報には反映しない（別の操作）
    'admin_view', p_admin);
$function$


-- app_receipt_lock_ctx(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_receipt_lock_ctx(p_tenant uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.app_receipt_hold_member(p_tenant);
  perform 1 from public.tenants tn where tn.id = p_tenant for share;
end $function$


-- app_report_doc_error(d jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.app_report_doc_error(d jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare k text;
begin
  if d is null or jsonb_typeof(d) <> 'object' then return 'doc'; end if;
  if not public.app_report_depth_ok(d, 6) then return 'doc_shape'; end if;
  foreach k in array array['labor','trades','materials','machines','subcontractors','photos'] loop
    if d ? k and jsonb_typeof(d -> k) <> 'null' then
      if jsonb_typeof(d -> k) <> 'array' or jsonb_array_length(d -> k) > 200 then return 'doc_shape'; end if;
      if exists (select 1 from jsonb_array_elements(d -> k) e where jsonb_typeof(e) <> 'object') then return 'doc_shape'; end if;
    end if;
  end loop;
  return null;
end $function$


-- app_report_expense_error(a jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.app_report_expense_error(a jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare e jsonb;
begin
  if a is null then return null; end if; -- 送らない＝今のまま（JSON の null は下で断る）
  if jsonb_typeof(a) <> 'array' or jsonb_array_length(a) > 50 then return 'expenses'; end if;
  for e in select * from jsonb_array_elements(a) loop
    -- r2（Codex SQL03）: null でも通らないように、型は coalesce で必ず判定する。金額は必須（欠けを0円にしない）
    if coalesce(jsonb_typeof(e), '') <> 'object' or coalesce(jsonb_typeof(e -> 'id'), '') <> 'string' or (e ->> 'id') !~ '^[A-Za-z0-9_-]{1,40}$' then return 'expense_id'; end if;
    if coalesce(jsonb_typeof(e -> 'amount'), '') <> 'number' or (e ->> 'amount')::numeric < 0 or (e ->> 'amount')::numeric > 100000000 then return 'expense_amount'; end if;
    if e ? 'note' and (coalesce(jsonb_typeof(e -> 'note'), '') <> 'string' or char_length(e ->> 'note') > 1000) then return 'expense_note'; end if;
  end loop;
  -- r2（Codex SQL01）: 同じ送信の中で同じ経費 ID を2回使えない
  if (select count(*) from jsonb_array_elements(a)) <> (select count(distinct x ->> 'id') from jsonb_array_elements(a) x) then return 'expense_id_duplicate'; end if;
  return null;
end $function$


-- app_report_expense_owner_error(p_old jsonb, p_new jsonb, p_admin boolean) secdef=false
CREATE OR REPLACE FUNCTION public.app_report_expense_owner_error(p_old jsonb, p_new jsonb, p_admin boolean)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case when p_new is null or p_admin then null
    when exists (select 1 from jsonb_array_elements(p_new) n join jsonb_array_elements(coalesce(p_old, '[]'::jsonb)) o on o ->> 'id' = n ->> 'id'
                 where coalesce(o ->> 'by', '') <> auth.uid()::text) then 'expense_id_taken'
    else null end;
$function$


-- app_report_link_current(p_tenant uuid, p_report_id uuid, p_receipt_id uuid, p_admin boolean) secdef=true
CREATE OR REPLACE FUNCTION public.app_report_link_current(p_tenant uuid, p_report_id uuid, p_receipt_id uuid, p_admin boolean)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1
      from public.app_report_receipt_links l
      join public.app_reports  r  on r.tenant_id  = l.tenant_id and r.id  = l.report_id
      join public.app_receipts rc on rc.tenant_id = l.tenant_id and rc.id = l.receipt_id
     where l.tenant_id = p_tenant and l.report_id = p_report_id and l.receipt_id = p_receipt_id
       and r.deleted_at is null
       and rc.status = 'submitted' and (rc.submitted_by = auth.uid() or p_admin)
       and rc.schedule_id is not distinct from r.schedule_id
       and rc.occ_date   is not distinct from r.occ_date
       and rc.site_id    is not distinct from r.site_id
  );
$function$


-- app_report_lock(p_tenant uuid, p_id uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_report_lock(p_tenant uuid, p_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select pg_advisory_xact_lock(hashtext('app_report_tenant:' || p_tenant::text), hashtext('app_report_id:' || p_id::text));
$function$


-- app_report_merge_expenses(p_old jsonb, p_new jsonb, p_admin boolean) secdef=false
CREATE OR REPLACE FUNCTION public.app_report_merge_expenses(p_old jsonb, p_new jsonb, p_admin boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare uid text := auth.uid()::text; out jsonb := '[]'::jsonb; e jsonb; prev jsonb;
begin
  if p_new is null then return coalesce(p_old, '[]'::jsonb); end if;
  if not p_admin then
    select coalesce(jsonb_agg(x order by o), '[]'::jsonb) into out from jsonb_array_elements(coalesce(p_old, '[]'::jsonb)) with ordinality as t(x, o) where coalesce(x ->> 'by', '') <> uid;
    for e in select * from jsonb_array_elements(p_new) loop
      out := out || jsonb_build_array(jsonb_build_object('id', e ->> 'id', 'by', uid, 'amount', e -> 'amount', 'note', coalesce(e ->> 'note', '')));
    end loop;
    return out;
  end if;
  for e in select * from jsonb_array_elements(p_new) loop
    select x into prev from jsonb_array_elements(coalesce(p_old, '[]'::jsonb)) as t(x) where x ->> 'id' = e ->> 'id' limit 1;
    out := out || jsonb_build_array(jsonb_build_object('id', e ->> 'id', 'by', coalesce(prev ->> 'by', uid), 'amount', e -> 'amount', 'note', coalesce(e ->> 'note', '')));
  end loop;
  return out;
end $function$


-- app_report_strip_money(d jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.app_report_strip_money(d jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
begin
  if d is null then return '{}'::jsonb; end if;
  if jsonb_typeof(d) = 'object' then
    return coalesce((select jsonb_object_agg(k, public.app_report_strip_money_v(v)) from jsonb_each(d) as x(k, v) where not public.app_report_is_money_key(k)), '{}'::jsonb);
  end if;
  return '{}'::jsonb;
end $function$


-- master_payload_error(p_tenant uuid, p_kind text, p jsonb, p_new boolean, p_money boolean, p_wages boolean, p_admin boolean) secdef=true
CREATE OR REPLACE FUNCTION public.master_payload_error(p_tenant uuid, p_kind text, p jsonb, p_new boolean, p_money boolean, p_wages boolean, p_admin boolean)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare k text; v jsonb; normal text[] := public.master_fields(p_kind, false); money text[] := public.master_fields(p_kind, true);
begin
  if p is null or jsonb_typeof(p) <> 'object' then return 'payload'; end if;
  if length(p::text) > 20000 then return 'payload_size'; end if;
  for k in select jsonb_object_keys(p) loop
    if not (k = any (normal) or k = any (money)) then return 'payload_keys'; end if;
    if k = any (money) or public.master_is_money_key(k) then
      if p_kind = 'worker' and not p_wages then return 'forbidden:wage_field'; end if;
      if p_kind <> 'worker' and not p_money then return 'forbidden:money_field'; end if;
    end if;
  end loop;
  if p_kind = 'site' and p ? 'status' and not p_admin then return 'forbidden:status_admin_only'; end if;
  if p_new and coalesce(jsonb_typeof(p -> 'name'), '') <> 'string' then return 'name'; end if;
  if p ? 'name' and (coalesce(jsonb_typeof(p -> 'name'), '') <> 'string' or char_length(btrim(p ->> 'name')) not between 1 and 200) then return 'name'; end if;
  for k, v in select * from jsonb_each(p) loop
    if k in ('short_name','address','contract_type','schedule_short','gc_short','worker_type','color','text_color','spec','category','unit','vendor_name','note','plate','status') then
      if jsonb_typeof(v) not in ('string','null') then return k; end if;
      if jsonb_typeof(v) = 'string' and char_length(v #>> '{}') > (case when k = 'note' then 1000 else 500 end) then return k; end if;
    elsif k in ('client_id','vendor_id') then
      if jsonb_typeof(v) not in ('string','null') then return k; end if;
      if jsonb_typeof(v) = 'string' then
        if (v #>> '{}') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then return k; end if;
        if not exists (select 1 from public.business_partners b where b.tenant_id = p_tenant and b.id = (v #>> '{}')::uuid and b.deleted_at is null
                         and b.partner_type = case when k = 'client_id' then 'client' else 'vendor' end) then return k || '_not_found'; end if;
      end if;
    elsif k = 'active' then
      if jsonb_typeof(v) <> 'boolean' then return k; end if;
    elsif k in ('contract_amount','unit_price','daily_rate','fuel_price','fuel_efficiency','target_margin_rate','shown_expense_rate','welfare_rate') then
      if jsonb_typeof(v) not in ('number','null') then return k; end if;
      if jsonb_typeof(v) = 'number' and ((v #>> '{}')::numeric < 0 or (v #>> '{}')::numeric > (case when k in ('target_margin_rate','shown_expense_rate','welfare_rate','fuel_efficiency') then 100 when k = 'fuel_price' then 10000 else 10000000000 end)) then return k; end if;
    end if;
  end loop;
  if p_kind = 'site' and p ? 'status' and coalesce(p ->> 'status', '') not in ('active','unconfirmed') then return 'status'; end if;
  if p_kind = 'site' and p ? 'contract_type' and jsonb_typeof(p -> 'contract_type') = 'string' and (p ->> 'contract_type') not in ('contract','daily','unknown') then return 'contract_type'; end if;
  if p_kind = 'worker' and p ? 'status' and coalesce(p ->> 'status', '') not in ('invited','active','inactive') then return 'status'; end if;
  return null;
end $function$


-- schedule_notes_json(p_tenant uuid, p_id uuid) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_notes_json(p_tenant uuid, p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.schedule_notes_json_as(p_tenant, p_id, public.schedule_can_view_unclassified(p_tenant));
$function$


-- schedule_request_reproject(p_tenant uuid, r jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_request_reproject(p_tenant uuid, r jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare k text; out jsonb := public.schedule_request_strip(r);
  ok boolean := coalesce((r ->> '_notes_allowed')::boolean, false) and public.schedule_can_view_unclassified(p_tenant);
begin
  foreach k in array array['schedule', 'current'] loop
    if jsonb_typeof(out -> k) = 'object' and (out -> k ->> 'id') ~ '^[0-9a-fA-F-]{36}$' then
      out := jsonb_set(out, array[k, 'legacy_notes'], public.schedule_notes_json_as(p_tenant, (out -> k ->> 'id')::uuid, ok), true);
    end if;
  end loop;
  return out;
end $function$


-- schedule_resource_value_error(p_tenant uuid, p_type text, r jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_resource_value_error(p_tenant uuid, p_type text, r jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if r ? 'resource_id' and public.schedule_jt(r -> 'resource_id') not in ('string', 'null') then return 'resource_id'; end if;
  if r ? 'name' and public.schedule_jt(r -> 'name') not in ('string', 'null') then return 'resource_text'; end if;
  if r ? 'unit' and public.schedule_jt(r -> 'unit') not in ('string', 'null') then return 'resource_text'; end if;
  if char_length(coalesce(r ->> 'resource_id', '')) > 80 or char_length(coalesce(r ->> 'name', '')) > 200 or char_length(coalesce(r ->> 'unit', '')) > 20 then return 'resource_text'; end if;
  if r ? 'qty' and public.schedule_jt(r -> 'qty') not in ('number', 'null') then return 'resource_qty'; end if;
  if public.schedule_jt(r -> 'qty') = 'number' and ((r ->> 'qty')::numeric < 0 or (r ->> 'qty')::numeric > 100000) then return 'resource_qty'; end if;
  -- 作業員の結び付け（resolved_id）: 0002 の制約どおり種類 worker だけ・この会社の消していない作業員だけ
  if r ? 'resolved_id' and public.schedule_jt(r -> 'resolved_id') <> 'null' then
    if p_type <> 'worker' or not public.schedule_is_uuid(r -> 'resolved_id') then return 'resource_worker'; end if;
    if not exists (select 1 from public.workers w where w.tenant_id = p_tenant and w.id = (r ->> 'resolved_id')::uuid and w.deleted_at is null) then return 'resource_worker'; end if;
  end if;
  return null;
end $function$


-- session_alive() secdef=true
CREATE OR REPLACE FUNCTION public.session_alive()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from auth.sessions s
                 where s.id = nullif(auth.jwt() ->> 'session_id', '')::uuid
                   and s.user_id = auth.uid())
     and public.app_session_within_life(); -- pilot-1day: 試験の組だけ 24 時間で拒否（通常のセッションは従来どおり）
$function$


-- site_pipeline_row_json(r site_pipeline) secdef=false
CREATE OR REPLACE FUNCTION public.site_pipeline_row_json(r site_pipeline)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select jsonb_build_object('id', r.id, 'version', r.version, 'project_id', r.project_id, 'stage', r.stage,
    'site_id', r.site_id, 'site_name', r.site_name, 'client_name', r.client_name, 'owner_worker_id', r.owner_worker_id, 'owner_name', r.owner_name,
    'onboard_date', r.onboard_date, 'target_profit', r.target_profit, 'actual_profit', r.actual_profit, 'eval_boost', r.eval_boost,
    'note', r.note, 'estimate_id', r.estimate_id, 'project_name', r.project_name, 'estimate_name', r.estimate_name,
    'closed_date', r.closed_date, 'created_at', r.created_at, 'updated_at', r.updated_at);
$function$


