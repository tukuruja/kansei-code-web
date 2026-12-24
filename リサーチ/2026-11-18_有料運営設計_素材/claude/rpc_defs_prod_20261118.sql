-- app_report_session_fresh()
CREATE OR REPLACE FUNCTION public.app_report_session_fresh()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_now timestamptz := clock_timestamp();                                   -- ロック待機後も「今」で判定（STABLE にしない）
  v_now_ms bigint := floor(extract(epoch from v_now) * 1000)::bigint;
  v_claims jsonb; v_uid uuid; v_sid_text text; v_sid uuid;
  v_created_at timestamptz; v_not_after timestamptz; v_deleted_at timestamptz; v_banned_until timestamptz;
  v_created_ms bigint; v_expires_ms bigint; v_policy text;
begin
  begin
    v_claims := auth.jwt();
    v_uid := auth.uid();
  exception when others then
    return false;
  end;
  if v_uid is null or jsonb_typeof(v_claims -> 'session_id') is distinct from 'string' then return false; end if;
  v_sid_text := v_claims ->> 'session_id';
  if v_sid_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return false; end if;
  v_sid := v_sid_text::uuid;
  select s.created_at, s.not_after, u.deleted_at, u.banned_until
    into v_created_at, v_not_after, v_deleted_at, v_banned_until
    from auth.sessions as s
    join auth.users as u on u.id = s.user_id
   where s.id = v_sid and s.user_id = v_uid;
  if not found then return false; end if;                                   -- JWTだけでは通さない（実セッション行が要る）
  if v_deleted_at is not null or (v_banned_until is not null and v_banned_until > v_now) then return false; end if;
  if v_created_at is null or not isfinite(v_created_at) then return false; end if;
  v_created_ms := floor(extract(epoch from v_created_at) * 1000)::bigint;
  if v_created_ms < 0 or v_created_ms > v_now_ms
     or v_created_ms > 9007199254740991::bigint - 2592000000::bigint then
    return false;
  end if;
  v_policy := public.app_session_life_policy(v_uid, v_sid, v_created_at);   -- pilot-1day: サーバー管理の組だけ pilot24
  v_expires_ms := v_created_ms + public.app_session_life_ms(v_policy);       -- 固定30日（試験の組は固定24時間・延長なし）
  if v_now_ms >= v_expires_ms then return false; end if;                    -- 30日経過 → 再ログイン
  if v_not_after is not null and v_not_after <= v_now then return false; end if;
  return true;
end $function$


-- can_view_business(t uuid)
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


-- can_view_money(t uuid)
CREATE OR REPLACE FUNCTION public.can_view_money(t uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.can_view_business(t) and public.has_role(t, array['owner','office']::public.member_role[]);
$function$


-- can_view_wages(t uuid)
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


-- can_write_business(t uuid)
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


-- company_share_accept(p_tenant uuid, p_version text, p_document_sha256 text, p_app_version text)
CREATE OR REPLACE FUNCTION public.company_share_accept(p_tenant uuid, p_version text, p_document_sha256 text, p_app_version text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare sid uuid;
begin
  if auth.uid() is null or not coalesce(public.session_alive(),false) or not coalesce(public.is_member(p_tenant),false) then
    raise exception 'company_share_forbidden' using errcode='42501';
  end if;
  if not coalesce(public.company_share_known_doc(p_version, p_document_sha256), false)
      or p_app_version is null or length(p_app_version) not between 1 and 80 or p_app_version !~ '^[A-Za-z0-9._+-]+$' then
    raise exception 'company_share_invalid' using errcode='22023';
  end if;
  sid := nullif(auth.jwt()->>'session_id','')::uuid;
  if sid is null then raise exception 'company_share_forbidden' using errcode='42501'; end if;
  insert into public.company_share_agreements(user_id,tenant_id,version,document_sha256,app_version,session_id)
    values(auth.uid(),p_tenant,p_version,p_document_sha256,p_app_version,sid)
    on conflict (user_id,tenant_id,version) do nothing;
  -- 古い版で同意した時は、古い版の答え（従来の形）を返す。新しい版は新しい版の答えを返す
  if p_version = '2026-10-09' then return public.company_share_status(p_tenant); end if;
  return public.company_share_status_v2(p_tenant, p_version);
end $function$


-- company_share_status(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.company_share_status(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.company_share_agreements;
begin
  if auth.uid() is null or not coalesce(public.session_alive(),false) or not coalesce(public.is_member(p_tenant),false) then
    raise exception 'company_share_forbidden' using errcode='42501';
  end if;
  select * into r from public.company_share_agreements
    where user_id=auth.uid() and tenant_id=p_tenant and version='2026-10-09'
      and document_sha256='d57b45744c97f9988be31196694bbd50e5ed6b652da5c4856d653a5c067d5aef';
  return jsonb_build_object('user_id',auth.uid(),'tenant_id',p_tenant,'version','2026-10-09',
    'document_sha256','d57b45744c97f9988be31196694bbd50e5ed6b652da5c4856d653a5c067d5aef','agreed',r.user_id is not null,
    'accepted_at',r.accepted_at,'app_version',r.app_version);
end $function$


-- company_share_status_v2(p_tenant uuid, p_version text)
CREATE OR REPLACE FUNCTION public.company_share_status_v2(p_tenant uuid, p_version text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.company_share_agreements; v_sha text;
begin
  if auth.uid() is null or not coalesce(public.session_alive(),false) or not coalesce(public.is_member(p_tenant),false) then
    raise exception 'company_share_forbidden' using errcode='42501';
  end if;
  v_sha := case p_version
    when '2026-10-09' then 'd57b45744c97f9988be31196694bbd50e5ed6b652da5c4856d653a5c067d5aef'
    when '2026-10-13' then '12a0428f62accd5bd1876505934b89d1ee4f4e5c83dc1a5418efc64e123600de'
    when '2026-10-20' then 'f832ae9aff8c26c89f2ac1d51d144fe742e42fc77ef96abf6318ad9462468d99'
    else null end;
  if v_sha is null then raise exception 'company_share_invalid' using errcode='22023'; end if;
  select * into r from public.company_share_agreements
    where user_id=auth.uid() and tenant_id=p_tenant and version=p_version and document_sha256=v_sha;
  return jsonb_build_object('user_id',auth.uid(),'tenant_id',p_tenant,'version',p_version,
    'document_sha256',v_sha,'agreed',r.user_id is not null,'accepted_at',r.accepted_at,'app_version',r.app_version);
end $function$


-- cost_sheet_list(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.cost_sheet_list(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_tenant is null or not public.app_money_admin(p_tenant, false) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  return jsonb_build_object('result', 'ok', 'sheets', coalesce((select jsonb_agg(public.app_cost_sheet_json(c) order by c.updated_at desc, c.site_id)
    from public.app_cost_sheets c where c.tenant_id = p_tenant), '[]'::jsonb));
end $function$


-- cost_sheet_save(p_tenant uuid, p_site uuid, p_base_version integer, p_payload jsonb)
CREATE OR REPLACE FUNCTION public.cost_sheet_save(p_tenant uuid, p_site uuid, p_base_version integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_cost_sheets; k text; v_est uuid; v_rows jsonb; i integer;
begin
  if p_tenant is null or p_site is null or p_payload is null or jsonb_typeof(p_payload) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  for k in select jsonb_object_keys(p_payload) loop
    if k not in ('estimate_id', 'rows') then return jsonb_build_object('result', 'invalid', 'reason', 'key:' || k); end if;
  end loop;
  v_rows := p_payload -> 'rows';
  if jsonb_typeof(v_rows) is distinct from 'array' or jsonb_array_length(v_rows) > 500 or pg_column_size(v_rows) > 524288 then return jsonb_build_object('result', 'invalid', 'reason', 'rows'); end if;
  for i in 0 .. jsonb_array_length(v_rows) - 1 loop
    if jsonb_typeof(v_rows -> i) is distinct from 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'row'); end if;
  end loop;
  if p_payload ? 'estimate_id' and jsonb_typeof(p_payload -> 'estimate_id') not in ('string', 'null') then return jsonb_build_object('result', 'invalid', 'reason', 'estimate_id'); end if;
  if nullif(p_payload ->> 'estimate_id', '') is not null then
    if (p_payload ->> 'estimate_id') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('result', 'invalid', 'reason', 'estimate_id'); end if;
    v_est := (p_payload ->> 'estimate_id')::uuid;
  end if;
  if not public.app_site_ok(p_tenant, p_site) then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
  if v_est is not null and not exists (select 1 from public.app_estimates e where e.tenant_id = p_tenant and e.id = v_est and e.deleted_at is null and e.site_id = p_site) then
    return jsonb_build_object('result', 'invalid', 'reason', 'estimate_id'); -- 同じ会社の、同じ現場の、消していない見積だけ
  end if;
  perform pg_advisory_xact_lock(hashtext('app_cost_sheet:' || p_tenant::text), hashtext(p_site::text));
  perform public.app_report_hold_member(p_tenant);
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  select * into cur from public.app_cost_sheets where tenant_id = p_tenant and site_id = p_site for update;
  if p_base_version is null then
    if cur.site_id is not null then return jsonb_build_object('result', 'exists', 'current', public.app_cost_sheet_json(cur)); end if;
    insert into public.app_cost_sheets (tenant_id, site_id, estimate_id, rows, updated_by) values (p_tenant, p_site, v_est, v_rows, auth.uid());
  else
    if cur.site_id is null then return jsonb_build_object('result', 'not_found'); end if;
    if cur.version <> p_base_version then return jsonb_build_object('result', 'conflict', 'current', public.app_cost_sheet_json(cur)); end if;
    update public.app_cost_sheets set estimate_id = v_est, rows = v_rows, version = cur.version + 1, updated_by = auth.uid(), updated_at = now() where tenant_id = p_tenant and site_id = p_site;
  end if;
  select * into cur from public.app_cost_sheets where tenant_id = p_tenant and site_id = p_site;
  return jsonb_build_object('result', 'saved', 'sheet', public.app_cost_sheet_json(cur));
end $function$


-- deactivate_member(p_tenant uuid, p_user uuid)
CREATE OR REPLACE FUNCTION public.deactivate_member(p_tenant uuid, p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role; target public.member_role;
begin
  if not public.has_role(p_tenant, array['owner','office']::public.member_role[]) then
    raise exception '権限がありません' using errcode = '42501';
  end if;
  select role into me from public.tenant_memberships where tenant_id = p_tenant and user_id = auth.uid() and status = 'active';
  select role into target from public.tenant_memberships where tenant_id = p_tenant and user_id = p_user;
  if target = 'owner' then
    raise exception '社長は無効にできません（運営側の手続きが必要）' using errcode = '42501';
  end if;
  if target = 'office' and me is distinct from 'owner' then
    raise exception '管理者を止められるのは代表だけです' using errcode = '42501';
  end if;
  update public.tenant_memberships set status = 'inactive', deactivated_at = now() where tenant_id = p_tenant and user_id = p_user;
  -- 使われていない招待を取り消す: 作業員に結び付いたもの（0003 のまま）＋ r2: その人のメールアドレス宛てのもの（Codex 点検 SE01）
  update public.invites i set revoked_at = now()
   where i.tenant_id = p_tenant and i.used_at is null and i.revoked_at is null
     and (i.worker_id in (select w.id from public.workers w where w.tenant_id = p_tenant and w.user_id = p_user)
          or (i.email is not null and i.email = (select lower(u.email) from auth.users u where u.id = p_user)));
  update public.workers set status = 'inactive' where tenant_id = p_tenant and user_id = p_user;
end $function$


-- estimate_delete(p_tenant uuid, p_id uuid, p_base_version integer)
CREATE OR REPLACE FUNCTION public.estimate_delete(p_tenant uuid, p_id uuid, p_base_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_estimates;
begin
  if p_tenant is null or p_id is null or p_base_version is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  perform pg_advisory_xact_lock(hashtext('app_estimate:' || p_tenant::text), hashtext(p_id::text));
  perform public.app_report_hold_member(p_tenant); -- 鍵の後: 本人の所属の行を保持（既存 report_submit と同じ）
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  select * into cur from public.app_estimates where tenant_id = p_tenant and id = p_id for update;
  if cur.id is null or cur.deleted_at is not null then return jsonb_build_object('result', 'not_found'); end if;
  if cur.version <> p_base_version then return jsonb_build_object('result', 'conflict', 'current', public.app_estimate_json(cur)); end if;
  -- 帳票（受注工事明細表）が使っている見積は消さない
  if exists (select 1 from public.app_ledger_sites l where l.tenant_id = p_tenant and l.juchu ->> 'estimate_id' = p_id::text) then return jsonb_build_object('result', 'in_use'); end if;
  update public.app_estimates set deleted_at = now(), version = cur.version + 1, updated_by = auth.uid(), updated_at = now() where tenant_id = p_tenant and id = p_id;
  return jsonb_build_object('result', 'deleted', 'id', p_id);
end $function$


-- estimate_list(p_tenant uuid, p_site uuid)
CREATE OR REPLACE FUNCTION public.estimate_list(p_tenant uuid, p_site uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ -- 期限の確かめ（今の時刻）を呼ぶため volatile
begin
  if p_tenant is null or not public.app_money_admin(p_tenant, false) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  return jsonb_build_object('result', 'ok', 'estimates', coalesce((select jsonb_agg(public.app_estimate_json(e) order by e.updated_at desc, e.id)
    from public.app_estimates e where e.tenant_id = p_tenant and e.deleted_at is null and (p_site is null or e.site_id = p_site)), '[]'::jsonb));
end $function$


-- estimate_save(p_tenant uuid, p_id uuid, p_base_version integer, p_payload jsonb)
CREATE OR REPLACE FUNCTION public.estimate_save(p_tenant uuid, p_id uuid, p_base_version integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_estimates; k text; v_site uuid;
begin
  if p_tenant is null or p_id is null or p_payload is null or jsonb_typeof(p_payload) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  for k in select jsonb_object_keys(p_payload) loop
    if k not in ('site_id', 'type', 'status', 'title', 'doc') then return jsonb_build_object('result', 'invalid', 'reason', 'key:' || k); end if;
  end loop;
  if coalesce(p_payload ->> 'type', '') not in ('strategy', 'package', 'legacy') or coalesce(p_payload ->> 'status', '') not in ('draft', 'submitted', 'accepted', 'lost')
     or jsonb_typeof(coalesce(p_payload -> 'doc', '{}'::jsonb)) <> 'object' or char_length(coalesce(p_payload ->> 'title', '')) > 200
     or pg_column_size(coalesce(p_payload -> 'doc', '{}'::jsonb)) > 1048576 then return jsonb_build_object('result', 'invalid', 'reason', 'shape'); end if;
  v_site := nullif(p_payload ->> 'site_id', '')::uuid;
  if v_site is not null and not public.app_site_ok(p_tenant, v_site) then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
  perform pg_advisory_xact_lock(hashtext('app_estimate:' || p_tenant::text), hashtext(p_id::text));
  perform public.app_report_hold_member(p_tenant); -- 鍵の後: 本人の所属の行を保持（既存 report_submit と同じ）
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  select * into cur from public.app_estimates where tenant_id = p_tenant and id = p_id for update;
  -- Codex Q08: 受注工事明細表が使っている見積の現場を変えない（帳票の参照を壊さない）
  if cur.id is not null and cur.site_id is distinct from v_site and exists (select 1 from public.app_ledger_sites l where l.tenant_id = p_tenant and l.juchu ->> 'estimate_id' = p_id::text) then
    return jsonb_build_object('result', 'in_use', 'reason', 'site_change');
  end if;
  if p_base_version is null then
    if cur.id is not null then return jsonb_build_object('result', 'exists', 'current', case when cur.deleted_at is null then public.app_estimate_json(cur) else null end); end if;
    insert into public.app_estimates (tenant_id, id, site_id, type, status, title, doc, updated_by)
    values (p_tenant, p_id, v_site, p_payload ->> 'type', p_payload ->> 'status', coalesce(p_payload ->> 'title', ''), coalesce(p_payload -> 'doc', '{}'::jsonb), auth.uid());
  else
    if cur.id is null or cur.deleted_at is not null then return jsonb_build_object('result', 'not_found'); end if;
    if cur.version <> p_base_version then return jsonb_build_object('result', 'conflict', 'current', public.app_estimate_json(cur)); end if;
    update public.app_estimates set site_id = v_site, type = p_payload ->> 'type', status = p_payload ->> 'status', title = coalesce(p_payload ->> 'title', ''),
      doc = coalesce(p_payload -> 'doc', '{}'::jsonb), version = cur.version + 1, updated_by = auth.uid(), updated_at = now() where tenant_id = p_tenant and id = p_id;
  end if;
  select * into cur from public.app_estimates where tenant_id = p_tenant and id = p_id;
  return jsonb_build_object('result', 'saved', 'estimate', public.app_estimate_json(cur));
end $function$


-- has_role(t uuid, roles member_role[])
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


-- invite_revoke(p_tenant uuid, p_invite uuid)
CREATE OR REPLACE FUNCTION public.invite_revoke(p_tenant uuid, p_invite uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role; inv public.invites;
begin
  if p_tenant is null or p_invite is null then return jsonb_build_object('result', 'invalid'); end if;
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then return jsonb_build_object('result', 'forbidden'); end if;
  select * into inv from public.invites where tenant_id = p_tenant and id = p_invite for update;
  if inv.id is null or inv.used_at is not null then return jsonb_build_object('result', 'not_found'); end if;
  if me <> 'owner' and inv.role = 'office' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner_only'); end if;
  update public.invites set revoked_at = coalesce(revoked_at, now()) where id = p_invite;
  return jsonb_build_object('result', 'ok');
end $function$


-- is_member(t uuid)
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


-- join_code_check(p_code text)
CREATE OR REPLACE FUNCTION public.join_code_check(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); v_hash text; v_c public.app_join_codes%rowtype; v_fail integer; v_all integer; v_mem text; v_name text; v_ver text;
begin
  if not public.app_join_allowed(null, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if v_uid is null or not public.session_alive() or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  perform pg_advisory_xact_lock(hashtext('join_user:' || v_uid::text)); -- ①
  if not public.app_join_allowed(null, v_uid) then return jsonb_build_object('result','disabled'); end if; -- ロック待機後の再確認
  if not public.session_alive() or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  select count(*) filter (where not ok), count(*) into v_fail, v_all from public.app_join_attempts where user_id = v_uid and at > clock_timestamp() - interval '1 hour';
  if v_fail >= 5 or v_all >= 30 then return jsonb_build_object('result','rate_limited'); end if;
  v_hash := encode(sha256(convert_to(upper(regexp_replace(coalesce(p_code,''), '[\s-]', '', 'g')), 'UTF8')), 'hex');
  select * into v_c from public.app_join_codes where code_hash = v_hash and revoked_at is null and expires_at > clock_timestamp();
  if not found or not exists (select 1 from public.tenants tn where tn.id = v_c.tenant_id and tn.status = 'active') or not public.app_join_allowed(v_c.tenant_id, v_uid) then
    insert into public.app_join_attempts (user_id, ok, kind) values (v_uid, false, 'check'); return jsonb_build_object('result','invalid_code'); end if;
  select status into v_mem from public.tenant_memberships where tenant_id = v_c.tenant_id and user_id = v_uid;
  if v_mem is not null and v_mem <> 'active' then insert into public.app_join_attempts (user_id, ok, kind) values (v_uid, false, 'check'); return jsonb_build_object('result','invalid_code'); end if;
  select disclosure_version into v_ver from public.app_join_switch where id;
  if v_ver is null then return jsonb_build_object('result','consent_unavailable'); end if; -- 開示・同意の版が未決の間は、会社名も返さない
  insert into public.app_join_attempts (user_id, ok, kind) values (v_uid, true, 'check');
  if v_mem = 'active' then return jsonb_build_object('result','already_member'); end if;
  select name into v_name from public.tenants where id = v_c.tenant_id;
  return jsonb_build_object('result','ok','tenant_name',v_name,'disclosure_version',v_ver,'discloses',jsonb_build_array('email','note'),'discloses_to','tenant_admins');
end $function$


-- join_code_issue(p_tenant uuid, p_days integer)
CREATE OR REPLACE FUNCTION public.join_code_issue(p_tenant uuid, p_days integer DEFAULT 7)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); v_code text; v_exp timestamptz;
begin
  if not public.app_join_allowed(p_tenant, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if v_uid is null or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  if p_days is null or p_days < 1 or p_days > 30 then return jsonb_build_object('result','invalid_days'); end if;
  perform pg_advisory_xact_lock(hashtext('join_tenant:' || p_tenant::text)); -- ②
  if not public.app_join_allowed(p_tenant, v_uid) then return jsonb_build_object('result','disabled'); end if; -- ロック待機後の再確認
  if not public.app_report_session_fresh() or not public.has_role(p_tenant, array['owner','office']::public.member_role[])
     or not exists (select 1 from public.tenants tn where tn.id = p_tenant and tn.status = 'active') then return jsonb_build_object('result','forbidden'); end if;
  update public.app_join_codes set revoked_at = clock_timestamp() where tenant_id = p_tenant and revoked_at is null;
  v_code := upper(substr(replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''), 1, 12));
  v_exp := clock_timestamp() + make_interval(days => p_days);
  insert into public.app_join_codes (tenant_id, code_hash, created_by, expires_at) values (p_tenant, encode(sha256(convert_to(v_code, 'UTF8')), 'hex'), v_uid, v_exp);
  return jsonb_build_object('result','ok','code',v_code,'expires_at',v_exp);
end $function$


-- join_code_revoke(p_tenant uuid, p_cancel_pending boolean)
CREATE OR REPLACE FUNCTION public.join_code_revoke(p_tenant uuid, p_cancel_pending boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); n integer; m integer := 0;
begin
  if not public.app_join_allowed(p_tenant, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if v_uid is null or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  perform pg_advisory_xact_lock(hashtext('join_tenant:' || p_tenant::text)); -- ②（申請の作成・承認と直列）
  if not public.app_join_allowed(p_tenant, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if not public.app_report_session_fresh() or not public.has_role(p_tenant, array['owner','office']::public.member_role[]) then return jsonb_build_object('result','forbidden'); end if;
  update public.app_join_codes set revoked_at = clock_timestamp() where tenant_id = p_tenant and revoked_at is null; get diagnostics n = row_count;
  if coalesce(p_cancel_pending, false) then update public.app_join_requests set status = 'canceled', decided_by = v_uid, decided_at = clock_timestamp() where tenant_id = p_tenant and status = 'pending'; get diagnostics m = row_count; end if;
  return jsonb_build_object('result','ok','revoked',n,'canceled_pending',m);
end $function$


-- join_request_cancel(p_id uuid)
CREATE OR REPLACE FUNCTION public.join_request_cancel(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); n integer;
begin
  if not public.app_join_allowed(null, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if v_uid is null or not public.session_alive() or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  perform pg_advisory_xact_lock(hashtext('join_request:' || p_id::text)); -- ③（承認と同じロック。②を取らない）
  if not public.app_join_allowed(null, v_uid) then return jsonb_build_object('result','disabled'); end if; -- ロック待機後の再確認
  if not public.session_alive() or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  update public.app_join_requests set status = 'canceled', decided_at = clock_timestamp() where id = p_id and user_id = v_uid and status = 'pending'; get diagnostics n = row_count;
  return jsonb_build_object('result', case when n = 1 then 'ok' else 'not_found' end);
end $function$


-- join_request_create(p_code text, p_note text, p_confirmed_name text, p_disclosure_version text)
CREATE OR REPLACE FUNCTION public.join_request_create(p_code text, p_note text DEFAULT NULL::text, p_confirmed_name text DEFAULT NULL::text, p_disclosure_version text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); v_hash text; v_c public.app_join_codes%rowtype; v_tid uuid; v_name text; v_mem text; v_id uuid; v_fail integer; v_all integer; v_ver text;
begin
  if not public.app_join_allowed(null, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if v_uid is null or not public.session_alive() or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  if p_note is not null and char_length(p_note) > 60 then return jsonb_build_object('result','note_too_long'); end if;
  if p_confirmed_name is null or p_disclosure_version is null then return jsonb_build_object('result','not_confirmed'); end if; -- 会社名と開示範囲を確認する前に申請は成立しない
  perform pg_advisory_xact_lock(hashtext('join_user:' || v_uid::text)); -- ①（①の後、②より前に申請の行を更新しない＝行ロックを先に握って②を待つ逆順を作らない）
  if not public.app_join_allowed(null, v_uid) then return jsonb_build_object('result','disabled'); end if; -- ロック待機後の再確認
  if not public.session_alive() or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  select count(*) filter (where not ok), count(*) into v_fail, v_all from public.app_join_attempts where user_id = v_uid and at > clock_timestamp() - interval '1 hour';
  if v_fail >= 5 or v_all >= 30 then return jsonb_build_object('result','rate_limited'); end if; -- 失敗 5 回/時・確認＋申請の合計 30 回/時（join_code_check と同じ）
  v_hash := encode(sha256(convert_to(upper(regexp_replace(coalesce(p_code,''), '[\s-]', '', 'g')), 'UTF8')), 'hex');
  select tenant_id into v_tid from public.app_join_codes where code_hash = v_hash;
  if v_tid is null then insert into public.app_join_attempts (user_id, ok, kind) values (v_uid, false, 'apply'); return jsonb_build_object('result','invalid_code'); end if;
  perform pg_advisory_xact_lock(hashtext('join_tenant:' || v_tid::text)); -- ②（コードの失効・再発行・承認と直列）
  -- ロック後の再読取（A）: コード・期限・失効・会社の状態・解放範囲・30 日
  select * into v_c from public.app_join_codes where code_hash = v_hash and tenant_id = v_tid and revoked_at is null and expires_at > clock_timestamp();
  if not found or not exists (select 1 from public.tenants tn where tn.id = v_tid and tn.status = 'active') or not public.app_join_allowed(v_tid, v_uid) then
    insert into public.app_join_attempts (user_id, ok, kind) values (v_uid, false, 'apply'); return jsonb_build_object('result','invalid_code'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  select disclosure_version into v_ver from public.app_join_switch where id;
  if v_ver is null then return jsonb_build_object('result','consent_unavailable'); end if;
  select name into v_name from public.tenants where id = v_tid;
  if p_confirmed_name is distinct from v_name or p_disclosure_version is distinct from v_ver then return jsonb_build_object('result','not_confirmed'); end if;
  select status into v_mem from public.tenant_memberships where tenant_id = v_tid and user_id = v_uid;
  if v_mem is not null and v_mem <> 'active' then insert into public.app_join_attempts (user_id, ok, kind) values (v_uid, false, 'apply'); return jsonb_build_object('result','invalid_code'); end if;
  insert into public.app_join_attempts (user_id, ok, kind) values (v_uid, true, 'apply');
  if v_mem = 'active' then return jsonb_build_object('result','already_member'); end if;
  update public.app_join_requests set status = 'expired' where tenant_id = v_tid and status = 'pending' and requested_at < clock_timestamp() - interval '14 days'; -- ②の中で期限切れを確定（B）。自分の古い保留もここで確定するので、再申請できる
  select id into v_id from public.app_join_requests where tenant_id = v_tid and user_id = v_uid and status = 'pending';
  if v_id is not null then return jsonb_build_object('result','pending','request_id',v_id,'tenant_name',v_name,'already',true); end if; -- 再送は枠を使わない
  if (select count(*) from public.app_join_requests where tenant_id = v_tid and status = 'pending') >= 50 then return jsonb_build_object('result','busy'); end if;
  insert into public.app_join_requests (tenant_id, user_id, code_id, note, disclosure_version) values (v_tid, v_uid, v_c.id, nullif(btrim(p_note),''), v_ver) returning id into v_id;
  insert into public.app_join_disclosures (user_id, tenant_id, request_id, version) values (v_uid, v_tid, v_id, v_ver);
  return jsonb_build_object('result','pending','request_id',v_id,'tenant_name',v_name);
end $function$


-- join_request_decide(p_id uuid, p_approve boolean, p_role text)
CREATE OR REPLACE FUNCTION public.join_request_decide(p_id uuid, p_approve boolean, p_role text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); v_t uuid; v_r public.app_join_requests%rowtype; v_mem text; v_n integer := 0;
begin
  if v_uid is null then return jsonb_build_object('result','forbidden'); end if;
  if p_approve is null then return jsonb_build_object('result','invalid_input'); end if;
  select tenant_id into v_t from public.app_join_requests where id = p_id; -- 会社を知るための読取（ロックなし。tenant_id は不変）
  if not found then return jsonb_build_object('result','forbidden'); end if;
  if not public.app_join_allowed(v_t, v_uid) then return jsonb_build_object('result','disabled'); end if;
  perform pg_advisory_xact_lock(hashtext('join_tenant:' || v_t::text)); -- ②（コード失効＋一括取消・申請の作成と直列）
  perform pg_advisory_xact_lock(hashtext('join_request:' || p_id::text)); -- ③（本人の取消と直列）
  -- ロック待機後の再確認（C）
  if not public.app_join_allowed(v_t, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  select * into v_r from public.app_join_requests where id = p_id for update; -- ④
  if not public.app_join_allowed(v_t, v_uid) then return jsonb_build_object('result','disabled'); end if; -- 行ロック待機後の再確認
  if not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  if not found or v_r.tenant_id <> v_t or not public.has_role(v_t, array['owner','office']::public.member_role[]) then return jsonb_build_object('result','forbidden'); end if;
  if v_r.status <> 'pending' then return jsonb_build_object('result','not_pending','status',v_r.status); end if;
  if v_r.requested_at < clock_timestamp() - interval '14 days' then update public.app_join_requests set status = 'expired' where id = p_id and status = 'pending'; return jsonb_build_object('result','expired'); end if;
  if not p_approve then
    update public.app_join_requests set status = 'denied', decided_by = v_uid, decided_at = clock_timestamp() where id = p_id and status = 'pending';
    return jsonb_build_object('result','ok','decision','denied');
  end if;
  if not exists (select 1 from public.tenants tn where tn.id = v_t and tn.status = 'active') then return jsonb_build_object('result','forbidden'); end if;
  if not public.app_join_allowed(v_t, v_r.user_id) then return jsonb_build_object('result','disabled'); end if;
  if p_role is null or p_role not in ('foreman','worker') then return jsonb_build_object('result','invalid_role'); end if;
  select status into v_mem from public.tenant_memberships where tenant_id = v_t and user_id = v_r.user_id for update;
  if not public.app_report_session_fresh() or not public.has_role(v_t, array['owner','office']::public.member_role[]) or not public.app_join_allowed(v_t, v_uid) then return jsonb_build_object('result','forbidden'); end if; -- 所属の行ロック待機後の再確認
  if v_mem is null then
    insert into public.tenant_memberships (tenant_id, user_id, role, status) values (v_t, v_r.user_id, p_role::public.member_role, 'active') on conflict (tenant_id, user_id) do nothing; get diagnostics v_n = row_count;
    if v_n = 0 then select status into v_mem from public.tenant_memberships where tenant_id = v_t and user_id = v_r.user_id; if v_mem is distinct from 'active' then return jsonb_build_object('result','membership_blocked'); end if; end if;
  elsif v_mem <> 'active' then return jsonb_build_object('result','membership_blocked'); end if;
  update public.app_join_requests set status = 'approved', decided_by = v_uid, decided_at = clock_timestamp(), decided_role = case when v_n = 1 then p_role else null end where id = p_id and status = 'pending';
  return jsonb_build_object('result','ok','decision','approved','role', case when v_n = 1 then p_role else null end);
end $function$


-- join_request_list(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.join_request_list(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid();
begin
  if not public.app_join_allowed(p_tenant, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if v_uid is null or not public.app_report_session_fresh() or not public.has_role(p_tenant, array['owner','office']::public.member_role[]) then return jsonb_build_object('result','forbidden'); end if;
  return jsonb_build_object('result','ok','requests', coalesce((select jsonb_agg(x order by x.requested_at) from (
    select r.id, u.email, r.note, r.requested_at from public.app_join_requests r join auth.users u on u.id = r.user_id
    where r.tenant_id = p_tenant and r.status = 'pending' and r.requested_at >= clock_timestamp() - interval '14 days' order by r.requested_at limit 100) x), '[]'::jsonb));
end $function$


-- join_request_mine()
CREATE OR REPLACE FUNCTION public.join_request_mine()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid();
begin
  if not public.app_join_allowed(null, v_uid) then return jsonb_build_object('result','disabled'); end if;
  if v_uid is null or not public.session_alive() or not public.app_report_session_fresh() then return jsonb_build_object('result','forbidden'); end if;
  return jsonb_build_object('result','ok','requests', coalesce((select jsonb_agg(x order by x.requested_at desc) from (
    select r.id, tn.name as tenant_name, case when r.status = 'pending' and r.requested_at < clock_timestamp() - interval '14 days' then 'expired' else r.status end as status, r.requested_at, r.decided_at
    from public.app_join_requests r join public.tenants tn on tn.id = r.tenant_id where r.user_id = v_uid order by r.requested_at desc limit 20) x), '[]'::jsonb));
end $function$


-- kotae_session_retention_status()
CREATE OR REPLACE FUNCTION public.kotae_session_retention_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_now timestamptz := statement_timestamp();
  v_now_ms bigint := floor(extract(epoch from v_now) * 1000)::bigint;
  v_uid uuid;
  v_sid uuid;
  v_claims jsonb;
  v_sid_text text;
  v_created_at timestamptz;
  v_not_after timestamptz;
  v_deleted_at timestamptz;
  v_banned_until timestamptz;
  v_created_ms bigint;
  v_expires_ms bigint;
  v_reason text;
  v_policy text;
  v_denied jsonb := jsonb_build_object(
    'eligible', false, 'session_id', null, 'user_id', null,
    'server_now_ms', v_now_ms, 'session_created_at_ms', null,
    'absolute_expires_at_ms', null);
begin
  -- No owner/session/date input arguments. Mutable user_metadata is never read.
  begin
    v_claims := auth.jwt();
    v_uid := auth.uid();
  exception when invalid_text_representation then
    return v_denied || jsonb_build_object('reason', 'invalid_claims');
  end;
  if v_uid is null or jsonb_typeof(v_claims -> 'session_id') is distinct from 'string' then
    return v_denied || jsonb_build_object('reason', 'invalid_claims');
  end if;
  v_sid_text := v_claims ->> 'session_id';
  if v_sid_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return v_denied || jsonb_build_object('reason', 'invalid_claims');
  end if;
  v_sid := v_sid_text::uuid;

  -- Privileged read is restricted to this JWT's exact session AND owner.
  -- Missing and other-owner rows have identical responses; no session enumeration.
  select s.created_at, s.not_after, u.deleted_at, u.banned_until
    into v_created_at, v_not_after, v_deleted_at, v_banned_until
    from auth.sessions as s
    join auth.users as u on u.id = s.user_id
   where s.id = v_sid and s.user_id = v_uid;
  if not found then
    return v_denied || jsonb_build_object('reason', 'revoked');
  end if;
  if v_deleted_at is not null or (v_banned_until is not null and v_banned_until > v_now) then
    return v_denied || jsonb_build_object('reason', 'user_disabled');
  end if;
  if v_created_at is null or not isfinite(v_created_at) then
    return v_denied || jsonb_build_object('reason', 'invalid_created_at');
  end if;
  -- Millisecond contract: floor the server source once, then add the exact duration.
  v_created_ms := floor(extract(epoch from v_created_at) * 1000)::bigint;
  if v_created_ms < 0 or v_created_ms > v_now_ms
     or v_created_ms > 9007199254740991::bigint - 2592000000::bigint then
    return v_denied || jsonb_build_object('reason', 'invalid_created_at');
  end if;
  v_policy := public.app_session_life_policy(v_uid, v_sid, v_created_at);   -- pilot-1day
  v_expires_ms := v_created_ms + public.app_session_life_ms(v_policy);
  if v_now_ms >= v_expires_ms then
    v_reason := 'expired';
  elsif v_not_after is not null and v_not_after <= v_now then
    v_reason := 'server_expired';
  end if;
  return jsonb_build_object(
    'eligible', v_reason is null, 'reason', v_reason,
    'session_id', v_sid, 'user_id', v_uid,
    'server_now_ms', v_now_ms, 'session_created_at_ms', v_created_ms,
    'absolute_expires_at_ms', v_expires_ms, 'life_policy', v_policy);
end;
$function$


-- ledger_bank_get(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.ledger_bank_get(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_ledger_bank;
begin
  if p_tenant is null or not public.app_money_admin(p_tenant, false) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  select * into cur from public.app_ledger_bank where tenant_id = p_tenant;
  return jsonb_build_object('result', 'ok', 'bank', case when cur.tenant_id is null then null else public.app_ledger_bank_json(cur) end);
end $function$


-- ledger_bank_save(p_tenant uuid, p_base_version integer, p_payload jsonb)
CREATE OR REPLACE FUNCTION public.ledger_bank_save(p_tenant uuid, p_base_version integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_ledger_bank; k text; v jsonb; r jsonb; e jsonb; v_sites jsonb := '{}'::jsonb; v_doc jsonb := '{}'::jsonb; n integer; err text; seen text[] := '{}';
  uuid_re constant text := '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
  int_re constant text := '^[0-9]{1,13}$'; date_re constant text := '^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$';
begin
  if p_tenant is null or p_payload is null or jsonb_typeof(p_payload) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'payload'); end if;
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  if pg_column_size(p_payload) > 1048576 then return jsonb_build_object('result', 'invalid', 'reason', 'size'); end if;
  for k in select jsonb_object_keys(p_payload) loop
    if k not in ('sites', 'manual') then return jsonb_build_object('result', 'invalid', 'reason', 'key:' || k); end if;
  end loop;
  -- 現場の行
  if p_payload ? 'sites' then
    v := p_payload -> 'sites';
    if jsonb_typeof(v) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'sites'); end if;
    n := 0;
    for k in select jsonb_object_keys(v) loop
      n := n + 1; if n > 1000 then return jsonb_build_object('result', 'invalid', 'reason', 'sites'); end if;
      if k !~ uuid_re or jsonb_typeof(v -> k) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'sites.' || left(k, 40)); end if;
      if not public.app_site_ok(p_tenant, k::uuid) then
        -- この会社の、消した現場の古い記録は黙って捨てる（残っていると以後の保存が全部通らなくなる）。この会社の現場でない id は invalid
        if exists (select 1 from public.sites s where s.tenant_id = p_tenant and s.id = k::uuid and s.deleted_at is not null) then continue; end if;
        return jsonb_build_object('result', 'invalid', 'reason', 'site');
      end if;
      for r in select to_jsonb(x) from jsonb_object_keys(v -> k) x loop
        if (r #>> '{}') not in ('sortNo', 'progressAmount', 'monthly') then return jsonb_build_object('result', 'invalid', 'reason', 'sites.key:' || left(r #>> '{}', 40)); end if;
      end loop;
      if (v -> k) ? 'sortNo' and (jsonb_typeof(v -> k -> 'sortNo') <> 'number' or (v -> k ->> 'sortNo') !~ '^[0-9]{1,9}$') then return jsonb_build_object('result', 'invalid', 'reason', 'sortNo'); end if;
      if (v -> k) ? 'progressAmount' and (jsonb_typeof(v -> k -> 'progressAmount') <> 'number' or (v -> k ->> 'progressAmount') !~ int_re) then return jsonb_build_object('result', 'invalid', 'reason', 'progressAmount'); end if;
      if (v -> k) ? 'monthly' then err := public.app_ledger_monthly_error(v -> k -> 'monthly'); if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if; end if;
      v_sites := v_sites || jsonb_build_object(k, v -> k);
    end loop;
    v_doc := v_doc || jsonb_build_object('sites', v_sites);
  end if;
  -- 手で足した行・取り込んだ行
  if p_payload ? 'manual' then
    v := p_payload -> 'manual';
    if jsonb_typeof(v) <> 'array' or jsonb_array_length(v) > 500 then return jsonb_build_object('result', 'invalid', 'reason', 'manual'); end if;
    for r in select value from jsonb_array_elements(v) loop
      if jsonb_typeof(r) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'manual_row'); end if;
      for k in select jsonb_object_keys(r) loop
        if k not in ('rowId', 'source', 'importTag', 'status', 'excluded', 'sortNo', 'clientName', 'projectName', 'location', 'startDate', 'endDate', 'contractAmount', 'progressAmount', 'paidAmount', 'marginPct', 'note', 'monthly') then return jsonb_build_object('result', 'invalid', 'reason', 'manual.key:' || left(k, 40)); end if;
      end loop;
      if jsonb_typeof(r -> 'rowId') is distinct from 'string' or (r ->> 'rowId') !~ '^[A-Za-z0-9_-]{1,40}$' or (r ->> 'rowId') = any (seen) then return jsonb_build_object('result', 'invalid', 'reason', 'rowId'); end if;
      seen := seen || (r ->> 'rowId');
      if coalesce(r ->> 'source', '') not in ('manual', 'excel') then return jsonb_build_object('result', 'invalid', 'reason', 'source'); end if;
      if r ? 'status' and coalesce(r ->> 'status', '') not in ('candidate', 'confirmed') then return jsonb_build_object('result', 'invalid', 'reason', 'status'); end if;
      if r ? 'excluded' and jsonb_typeof(r -> 'excluded') <> 'boolean' then return jsonb_build_object('result', 'invalid', 'reason', 'excluded'); end if;
      foreach k in array array['importTag', 'clientName', 'projectName', 'location', 'note'] loop
        if r ? k and (jsonb_typeof(r -> k) <> 'string' or length(r ->> k) > case k when 'note' then 500 when 'importTag' then 80 else 200 end or (r ->> k) ~ '[[:cntrl:]]') then return jsonb_build_object('result', 'invalid', 'reason', 'manual.' || k); end if;
      end loop;
      if coalesce(r ->> 'projectName', '') = '' then return jsonb_build_object('result', 'invalid', 'reason', 'projectName'); end if;
      foreach k in array array['startDate', 'endDate'] loop
        if r ? k and (jsonb_typeof(r -> k) <> 'string' or ((r ->> k) <> '' and ((r ->> k) !~ date_re or not public.app_ledger_date_ok(r ->> k)))) then return jsonb_build_object('result', 'invalid', 'reason', 'manual.' || k); end if;
      end loop;
      if coalesce(r ->> 'startDate', '') <> '' and coalesce(r ->> 'endDate', '') <> '' and (r ->> 'endDate') < (r ->> 'startDate') then return jsonb_build_object('result', 'invalid', 'reason', 'term'); end if;
      foreach k in array array['contractAmount', 'progressAmount', 'paidAmount'] loop
        if r ? k and jsonb_typeof(r -> k) <> 'null' and (jsonb_typeof(r -> k) <> 'number' or (r ->> k) !~ int_re) then return jsonb_build_object('result', 'invalid', 'reason', 'manual.' || k); end if;
      end loop;
      if r ? 'sortNo' and jsonb_typeof(r -> 'sortNo') <> 'null' and (jsonb_typeof(r -> 'sortNo') <> 'number' or (r ->> 'sortNo') !~ '^[0-9]{1,9}$') then return jsonb_build_object('result', 'invalid', 'reason', 'manual.sortNo'); end if;
      if r ? 'marginPct' and jsonb_typeof(r -> 'marginPct') <> 'null' and (jsonb_typeof(r -> 'marginPct') <> 'number' or abs((r ->> 'marginPct')::numeric) > 1000) then return jsonb_build_object('result', 'invalid', 'reason', 'manual.marginPct'); end if;
      if r ? 'monthly' then err := public.app_ledger_monthly_error(r -> 'monthly'); if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if; end if;
    end loop;
    v_doc := v_doc || jsonb_build_object('manual', v);
  end if;
  perform pg_advisory_xact_lock(hashtext('app_ledger_bank:' || p_tenant::text));
  perform public.app_report_hold_member(p_tenant);
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  select * into cur from public.app_ledger_bank where tenant_id = p_tenant for update;
  if p_base_version is null then
    if cur.tenant_id is not null then return jsonb_build_object('result', 'exists', 'current', public.app_ledger_bank_json(cur)); end if;
    insert into public.app_ledger_bank (tenant_id, doc, updated_by) values (p_tenant, v_doc, auth.uid());
  else
    if cur.tenant_id is null then return jsonb_build_object('result', 'not_found'); end if;
    if cur.version <> p_base_version then return jsonb_build_object('result', 'conflict', 'current', public.app_ledger_bank_json(cur)); end if;
    update public.app_ledger_bank set doc = v_doc, version = cur.version + 1, updated_by = auth.uid(), updated_at = now() where tenant_id = p_tenant;
  end if;
  select * into cur from public.app_ledger_bank where tenant_id = p_tenant;
  return jsonb_build_object('result', 'saved', 'bank', public.app_ledger_bank_json(cur));
end $function$


-- ledger_list(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.ledger_list(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ -- 期限の確かめ（今の時刻）を呼ぶため volatile
begin
  if p_tenant is null or not public.app_money_admin(p_tenant, false) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  return jsonb_build_object('result', 'ok', 'sites', coalesce((select jsonb_agg(jsonb_build_object('site_id', l.site_id, 'juchu', l.juchu, 'dekidaka', l.dekidaka, 'version', l.version, 'updated_at', l.updated_at) order by l.site_id)
    from public.app_ledger_sites l join public.sites s on s.tenant_id = l.tenant_id and s.id = l.site_id where l.tenant_id = p_tenant and s.deleted_at is null), '[]'::jsonb));
end $function$


-- ledger_save(p_tenant uuid, p_site uuid, p_base_version integer, p_juchu jsonb, p_dekidaka jsonb)
CREATE OR REPLACE FUNCTION public.ledger_save(p_tenant uuid, p_site uuid, p_base_version integer, p_juchu jsonb, p_dekidaka jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_ledger_sites; err text;
begin
  if p_tenant is null or p_site is null or (p_juchu is null and p_dekidaka is null) then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  if not public.app_site_ok(p_tenant, p_site) then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
  if p_juchu is not null then err := public.app_juchu_error(p_tenant, p_site, p_juchu); if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if; end if;
  if p_dekidaka is not null and (jsonb_typeof(p_dekidaka) <> 'object' or pg_column_size(p_dekidaka) > 1048576) then return jsonb_build_object('result', 'invalid', 'reason', 'dekidaka'); end if;
  perform pg_advisory_xact_lock(hashtext('app_ledger:' || p_tenant::text), hashtext(p_site::text));
  perform public.app_report_hold_member(p_tenant); -- 鍵の後: 本人の所属の行を保持（既存 report_submit と同じ）
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  select * into cur from public.app_ledger_sites where tenant_id = p_tenant and site_id = p_site for update;
  if p_base_version is null then
    if cur.site_id is not null then return jsonb_build_object('result', 'exists', 'current', jsonb_build_object('juchu', cur.juchu, 'dekidaka', cur.dekidaka, 'version', cur.version)); end if;
  else
    if cur.site_id is null then return jsonb_build_object('result', 'not_found'); end if;
    if cur.version <> p_base_version then return jsonb_build_object('result', 'conflict', 'current', jsonb_build_object('juchu', cur.juchu, 'dekidaka', cur.dekidaka, 'version', cur.version)); end if;
  end if;
  if p_dekidaka is not null then err := public.app_dekidaka_frozen_error(cur.dekidaka, p_dekidaka); if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if; end if;
  if cur.site_id is null then
    insert into public.app_ledger_sites (tenant_id, site_id, juchu, dekidaka, updated_by) values (p_tenant, p_site, coalesce(p_juchu, '{}'::jsonb), p_dekidaka, auth.uid());
  else
    update public.app_ledger_sites set juchu = coalesce(p_juchu, juchu), dekidaka = coalesce(p_dekidaka, dekidaka), version = cur.version + 1, updated_by = auth.uid(), updated_at = now()
     where tenant_id = p_tenant and site_id = p_site;
  end if;
  select * into cur from public.app_ledger_sites where tenant_id = p_tenant and site_id = p_site;
  return jsonb_build_object('result', 'saved', 'site', jsonb_build_object('site_id', cur.site_id, 'juchu', cur.juchu, 'dekidaka', cur.dekidaka, 'version', cur.version));
end $function$


-- ledger_settings_get(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.ledger_settings_get(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_ledger_settings;
begin
  if p_tenant is null or not public.app_money_admin(p_tenant, false) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  select * into cur from public.app_ledger_settings where tenant_id = p_tenant;
  return jsonb_build_object('result', 'ok', 'settings', case when cur.tenant_id is null then null else public.app_ledger_settings_json(cur) end);
end $function$


-- ledger_settings_save(p_tenant uuid, p_base_version integer, p_payload jsonb)
CREATE OR REPLACE FUNCTION public.ledger_settings_save(p_tenant uuid, p_base_version integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_ledger_settings; k text; v jsonb; v_doc jsonb := '{}'::jsonb; ck text; n integer; maxlen integer;
  uuid_re constant text := '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
begin
  if p_tenant is null or p_payload is null or jsonb_typeof(p_payload) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'payload'); end if;
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  if pg_column_size(p_payload) > 262144 then return jsonb_build_object('result', 'invalid', 'reason', 'size'); end if;
  for k in select jsonb_object_keys(p_payload) loop
    if k not in ('company', 'closeDays', 'partners') then return jsonb_build_object('result', 'invalid', 'reason', 'key:' || k); end if;
  end loop;
  -- 自社情報
  if p_payload ? 'company' then
    v := p_payload -> 'company';
    if jsonb_typeof(v) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'company'); end if;
    for k in select jsonb_object_keys(v) loop
      if k not in ('name', 'person', 'address', 'tel', 'regNo') or jsonb_typeof(v -> k) <> 'string' then return jsonb_build_object('result', 'invalid', 'reason', 'company.' || k); end if;
      maxlen := 100; if k = 'address' then maxlen := 200; end if;
      if length(v ->> k) > maxlen or (v ->> k) ~ '[[:cntrl:]]' then return jsonb_build_object('result', 'invalid', 'reason', 'company.' || k); end if;
    end loop;
    if coalesce(v ->> 'regNo', '') <> '' and (v ->> 'regNo') !~ '^T[0-9]{13}$' then return jsonb_build_object('result', 'invalid', 'reason', 'company.regNo'); end if;
    v_doc := v_doc || jsonb_build_object('company', v);
  end if;
  -- 締め日
  if p_payload ? 'closeDays' then
    v := p_payload -> 'closeDays';
    if jsonb_typeof(v) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'closeDays'); end if;
    n := 0;
    for k in select jsonb_object_keys(v) loop
      n := n + 1; if n > 1000 then return jsonb_build_object('result', 'invalid', 'reason', 'closeDays'); end if;
      if jsonb_typeof(v -> k) <> 'string' or (v ->> k) !~ '^(末|[1-9]|[12][0-9]|3[01])$' or k !~ ('^(client|site):' || substr(uuid_re, 2)) then return jsonb_build_object('result', 'invalid', 'reason', 'closeDays.' || left(k, 40)); end if;
      ck := substr(k, position(':' in k) + 1);
      if left(k, 4) = 'site' then
        if not public.app_site_ok(p_tenant, ck::uuid) then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
      elsif not exists (select 1 from public.business_partners b where b.tenant_id = p_tenant and b.id = ck::uuid and b.deleted_at is null) then return jsonb_build_object('result', 'invalid', 'reason', 'client'); end if;
    end loop;
    v_doc := v_doc || jsonb_build_object('closeDays', v);
  end if;
  -- freee の取引先名称（現場ごと）
  if p_payload ? 'partners' then
    v := p_payload -> 'partners';
    if jsonb_typeof(v) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'partners'); end if;
    n := 0;
    for k in select jsonb_object_keys(v) loop
      n := n + 1; if n > 1000 then return jsonb_build_object('result', 'invalid', 'reason', 'partners'); end if;
      if k !~ uuid_re or jsonb_typeof(v -> k) <> 'string' or length(v ->> k) > 100 or (v ->> k) ~ '[[:cntrl:]]' then return jsonb_build_object('result', 'invalid', 'reason', 'partners.' || left(k, 40)); end if;
      if not public.app_site_ok(p_tenant, k::uuid) then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
    end loop;
    v_doc := v_doc || jsonb_build_object('partners', v);
  end if;
  perform pg_advisory_xact_lock(hashtext('app_ledger_settings:' || p_tenant::text));
  perform public.app_report_hold_member(p_tenant);
  if not public.app_money_admin(p_tenant, true) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if;
  select * into cur from public.app_ledger_settings where tenant_id = p_tenant for update;
  if p_base_version is null then
    if cur.tenant_id is not null then return jsonb_build_object('result', 'exists', 'current', public.app_ledger_settings_json(cur)); end if;
    insert into public.app_ledger_settings (tenant_id, doc, updated_by) values (p_tenant, v_doc, auth.uid());
  else
    if cur.tenant_id is null then return jsonb_build_object('result', 'not_found'); end if;
    if cur.version <> p_base_version then return jsonb_build_object('result', 'conflict', 'current', public.app_ledger_settings_json(cur)); end if;
    update public.app_ledger_settings set doc = v_doc, version = cur.version + 1, updated_by = auth.uid(), updated_at = now() where tenant_id = p_tenant;
  end if;
  select * into cur from public.app_ledger_settings where tenant_id = p_tenant;
  return jsonb_build_object('result', 'saved', 'settings', public.app_ledger_settings_json(cur));
end $function$


-- master_delete(p_tenant uuid, p_request uuid, p_kind text, p_id uuid, p_base_version integer)
CREATE OR REPLACE FUNCTION public.master_delete(p_tenant uuid, p_request uuid, p_kind text, p_id uuid, p_base_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior jsonb; cur jsonb; u jsonb;
begin
  if p_tenant is null or p_request is null or p_id is null or p_base_version is null or p_base_version < 1 then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.master_kind_ok(p_kind) then return jsonb_build_object('result', 'invalid', 'reason', 'kind'); end if;
  if not public.master_is_admin(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  h := encode(sha256(convert_to('delete|' || p_kind || '|' || p_id::text || '|' || p_base_version::text, 'UTF8')), 'hex');
  prior := public.master_request_prior(p_tenant, p_request, h, p_kind, true);
  if prior is not null then return prior; end if;
  perform public.master_lock(p_tenant, p_kind, p_id);
  cur := public.master_row(p_tenant, p_kind, p_id, true);
  perform public.master_hold_member(p_tenant);
  if not public.master_is_admin(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if cur is null then return public.master_request_record(p_tenant, p_request, 'delete', p_kind, p_id, h, jsonb_build_object('result', 'not_found')); end if;
  if (cur ->> 'version')::integer <> p_base_version then
    return public.master_request_record(p_tenant, p_request, 'delete', p_kind, p_id, h, jsonb_build_object('result', 'conflict'));
  end if;
  u := public.master_usage(p_tenant, p_kind, p_id);
  if (u ->> 'total')::bigint > 0 then
    return public.master_request_record(p_tenant, p_request, 'delete', p_kind, p_id, h, jsonb_build_object('result', 'in_use', 'usage', u));
  end if;
  begin
    if p_kind = 'worker' then delete from public.worker_private where tenant_id = p_tenant and worker_id = p_id; end if;
    execute format('delete from public.%I t where t.tenant_id = $1 and t.id = $2%s', public.master_table(p_kind), public.master_type_sql(p_kind)) using p_tenant, p_id;
  exception when foreign_key_violation then
    -- 数え漏れがあっても、外部キーが止める（消さずに in_use）
    return public.master_request_record(p_tenant, p_request, 'delete', p_kind, p_id, h, jsonb_build_object('result', 'in_use', 'usage', u || jsonb_build_object('other_reference', 1)));
  end;
  perform public.master_log(p_tenant, 'delete', p_kind, p_id, cur, null);
  return public.master_request_record(p_tenant, p_request, 'delete', p_kind, p_id, h, jsonb_build_object('result', 'deleted', 'id', p_id));
end $function$


-- master_hide(p_tenant uuid, p_request uuid, p_kind text, p_id uuid, p_base_version integer, p_hide boolean)
CREATE OR REPLACE FUNCTION public.master_hide(p_tenant uuid, p_request uuid, p_kind text, p_id uuid, p_base_version integer, p_hide boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior jsonb; cur jsonb; aft jsonb; op text := case when p_hide then 'hide' else 'unhide' end;
begin
  if p_tenant is null or p_request is null or p_id is null or p_base_version is null or p_base_version < 1 or p_hide is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.master_kind_ok(p_kind) then return jsonb_build_object('result', 'invalid', 'reason', 'kind'); end if;
  if not public.master_is_admin(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  h := encode(sha256(convert_to(op || '|' || p_kind || '|' || p_id::text || '|' || p_base_version::text, 'UTF8')), 'hex');
  prior := public.master_request_prior(p_tenant, p_request, h, p_kind, true);
  if prior is not null then return prior; end if;
  perform public.master_lock(p_tenant, p_kind, p_id);
  cur := public.master_row(p_tenant, p_kind, p_id, true);
  perform public.master_hold_member(p_tenant);
  if not public.master_is_admin(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if cur is null then return public.master_request_record(p_tenant, p_request, op, p_kind, p_id, h, jsonb_build_object('result', 'not_found')); end if;
  if (cur ->> 'version')::integer <> p_base_version then
    return public.master_request_record(p_tenant, p_request, op, p_kind, p_id, h, jsonb_build_object('result', 'conflict', 'current', public.master_out(p_tenant, p_kind, cur, true, public.can_view_wages(p_tenant))));
  end if;
  execute format('update public.%I t set deleted_at = case when $3 then now() else null end, version = version + 1, updated_at = now() where t.tenant_id = $1 and t.id = $2%s',
                 public.master_table(p_kind), public.master_type_sql(p_kind)) using p_tenant, p_id, p_hide;
  aft := public.master_row(p_tenant, p_kind, p_id, false);
  perform public.master_log(p_tenant, op, p_kind, p_id, cur, aft);
  return public.master_request_record(p_tenant, p_request, op, p_kind, p_id, h,
    jsonb_build_object('result', case when p_hide then 'hidden' else 'unhidden' end, 'item', public.master_out(p_tenant, p_kind, aft, true, public.can_view_wages(p_tenant))));
end $function$


-- master_list(p_tenant uuid, p_kind text, p_query text, p_limit integer, p_after_name text, p_after_id uuid, p_include_hidden boolean)
CREATE OR REPLACE FUNCTION public.master_list(p_tenant uuid, p_kind text, p_query text, p_limit integer, p_after_name text, p_after_id uuid, p_include_hidden boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare adm boolean; wages boolean; lim integer; q text; rows jsonb; incl boolean;
begin
  if not public.master_kind_ok(p_kind) then return jsonb_build_object('result', 'invalid', 'reason', 'kind'); end if;
  if not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  adm := public.can_view_money(p_tenant); wages := public.can_view_wages(p_tenant);
  incl := coalesce(p_include_hidden, false) and public.master_is_admin(p_tenant);
  lim := greatest(1, least(coalesce(p_limit, 50), 200));
  q := nullif(btrim(coalesce(p_query, '')), '');
  if q is not null and char_length(q) > 100 then return jsonb_build_object('result', 'invalid', 'reason', 'query'); end if;
  if q is not null then q := '%' || replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_') || '%'; end if;
  execute format(
    'select coalesce(jsonb_agg(to_jsonb(t) order by t.name, t.id), ''[]''::jsonb) from (select * from public.%I t where t.tenant_id = $1%s and ($2 or t.deleted_at is null)
       and ($3::text is null or t.name ilike $3 or coalesce(t.%s, '''') ilike $3)
       and ($4::text is null or (t.name, t.id) > ($4, coalesce($5, ''00000000-0000-0000-0000-000000000000''::uuid)))
       order by t.name, t.id limit $6) t',
    public.master_table(p_kind), public.master_type_sql(p_kind),
    case when p_kind in ('material','machine','subcontract') then 'spec' when p_kind = 'vehicle' then 'plate' when p_kind = 'worker' then 'schedule_short' else 'short_name' end)
    into rows using p_tenant, incl, q, p_after_name, p_after_id, lim;
  return jsonb_build_object('result', 'ok', 'kind', p_kind, 'money_visible', case when p_kind = 'worker' then wages else adm end, 'can_hide', public.master_is_admin(p_tenant),
    'items', coalesce((select jsonb_agg(public.master_out(p_tenant, p_kind, x, adm, wages) order by o) from jsonb_array_elements(rows) with ordinality as e(x, o)), '[]'::jsonb),
    'next', case when jsonb_array_length(rows) = lim then jsonb_build_object('after_name', rows -> (lim - 1) ->> 'name', 'after_id', rows -> (lim - 1) ->> 'id') else null end);
end $function$


-- master_same_names(p_tenant uuid, p_kind text, p_items jsonb)
CREATE OR REPLACE FUNCTION public.master_same_names(p_tenant uuid, p_kind text, p_items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare res jsonb; x jsonb; n int;
begin
  -- r3: p_kind が NULL だと三値論理で次の条件が真にならず通ってしまうので、先に断る
  if p_kind is null or not public.master_kind_ok(p_kind) or p_kind not in ('material','machine','subcontract') then return jsonb_build_object('result', 'invalid', 'reason', 'kind'); end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then return jsonb_build_object('result', 'invalid', 'reason', 'items'); end if;
  n := jsonb_array_length(p_items);
  if n < 1 or n > 300 or length(p_items::text) > 400000 then return jsonb_build_object('result', 'invalid', 'reason', 'items_size'); end if;
  for x in select e from jsonb_array_elements(p_items) e loop
    if jsonb_typeof(x) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'item'); end if;
    if exists (select 1 from jsonb_object_keys(x) k where k not in ('name', 'spec')) then return jsonb_build_object('result', 'invalid', 'reason', 'item_keys'); end if;
    if coalesce(jsonb_typeof(x -> 'name'), '') <> 'string' or char_length(btrim(x ->> 'name')) not between 1 and 200 then return jsonb_build_object('result', 'invalid', 'reason', 'name'); end if;
    if x ? 'spec' and jsonb_typeof(x -> 'spec') not in ('string', 'null') then return jsonb_build_object('result', 'invalid', 'reason', 'spec'); end if;
    if jsonb_typeof(x -> 'spec') = 'string' and char_length(x ->> 'spec') > 500 then return jsonb_build_object('result', 'invalid', 'reason', 'spec'); end if;
  end loop;
  -- r3: 会社が NULL・権限の関数が NULL を返す時も断る（三値論理で通さない）
  if p_tenant is null or not coalesce(public.can_view_business(p_tenant), false) then return jsonb_build_object('result', 'forbidden'); end if;
  select coalesce(jsonb_agg(distinct jsonb_build_array(q.n, q.s)), '[]'::jsonb) into res
  from (select public.master_norm_text(e ->> 'name') n, public.master_norm_text(e ->> 'spec') s from jsonb_array_elements(p_items) e) q
  where exists (select 1 from public.catalog_items c
                where c.tenant_id = p_tenant and c.item_type = p_kind
                  and (c.deleted_at is null or public.master_is_admin(p_tenant))
                  and public.master_norm_text(c.name) = q.n and public.master_norm_text(c.spec) = q.s);
  return jsonb_build_object('result', 'ok', 'same', res);
end $function$


-- master_save(p_tenant uuid, p_request uuid, p_kind text, p_id uuid, p_base_version integer, p_item jsonb)
CREATE OR REPLACE FUNCTION public.master_save(p_tenant uuid, p_request uuid, p_kind text, p_id uuid, p_base_version integer, p_item jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior jsonb; err text; cur jsonb; adm boolean; wages boolean; aft jsonb; isadm boolean;
begin
  if p_tenant is null or p_request is null or p_id is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.master_kind_ok(p_kind) then return jsonb_build_object('result', 'invalid', 'reason', 'kind'); end if;
  if p_base_version is not null and p_base_version < 1 then return jsonb_build_object('result', 'invalid', 'reason', 'version'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  h := encode(sha256(convert_to('save|' || p_kind || '|' || p_id::text || '|' || coalesce(p_base_version::text, 'new') || '|' || coalesce(p_item::text, ''), 'UTF8')), 'hex');
  prior := public.master_request_prior(p_tenant, p_request, h, p_kind, false);
  if prior is not null then return prior; end if;
  perform public.master_lock(p_tenant, p_kind, p_id);
  cur := public.master_row(p_tenant, p_kind, p_id, true);
  perform public.master_hold_member(p_tenant);
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  adm := public.can_view_money(p_tenant); wages := public.can_view_wages(p_tenant); isadm := public.master_is_admin(p_tenant);
  err := public.master_payload_error(p_tenant, p_kind, p_item, p_base_version is null, adm, wages, isadm);
  if err like 'forbidden:%' then return jsonb_build_object('result', 'forbidden', 'reason', substr(err, 11)); end if;
  if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if;
  if p_base_version is null then
    if cur is not null then
      return public.master_request_record(p_tenant, p_request, 'save', p_kind, p_id, h,
        jsonb_build_object('result', 'exists', 'current', case when (cur ->> 'deleted_at') is null or isadm then public.master_out(p_tenant, p_kind, cur, adm, wages) end));
    end if;
    -- 同じ ID が別の種類として既にある（取引先・品目は1つの表）＝作れない
    if public.master_table(p_kind) in ('business_partners','catalog_items') and
       (exists (select 1 from public.business_partners b where p_kind in ('client','vendor') and b.tenant_id = p_tenant and b.id = p_id)
        or exists (select 1 from public.catalog_items c where p_kind in ('material','machine','subcontract') and c.tenant_id = p_tenant and c.id = p_id)) then
      return jsonb_build_object('result', 'invalid', 'reason', 'id_taken');
    end if;
    perform public.master_write(p_tenant, p_kind, p_id, p_item, true, adm, wages, isadm);
  else
    if cur is null or ((cur ->> 'deleted_at') is not null and not isadm) then
      return public.master_request_record(p_tenant, p_request, 'save', p_kind, p_id, h, jsonb_build_object('result', 'not_found'));
    end if;
    if (cur ->> 'version')::integer <> p_base_version then
      return public.master_request_record(p_tenant, p_request, 'save', p_kind, p_id, h, jsonb_build_object('result', 'conflict', 'current', public.master_out(p_tenant, p_kind, cur, adm, wages)));
    end if;
    perform public.master_write(p_tenant, p_kind, p_id, p_item, false, adm, wages, isadm);
  end if;
  aft := public.master_row(p_tenant, p_kind, p_id, false);
  perform public.master_log(p_tenant, case when p_base_version is null then 'insert' else 'update' end, p_kind, p_id, cur, aft);
  return public.master_request_record(p_tenant, p_request, 'save', p_kind, p_id, h, jsonb_build_object('result', 'saved', 'item', public.master_out(p_tenant, p_kind, aft, adm, wages)));
end $function$


-- master_usage_counts(p_tenant uuid, p_kind text, p_id uuid)
CREATE OR REPLACE FUNCTION public.master_usage_counts(p_tenant uuid, p_kind text, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.master_kind_ok(p_kind) or p_id is null then return jsonb_build_object('result', 'invalid'); end if;
  if not public.master_is_admin(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if public.master_row(p_tenant, p_kind, p_id, false) is null then return jsonb_build_object('result', 'not_found'); end if;
  return jsonb_build_object('result', 'ok', 'usage', public.master_usage(p_tenant, p_kind, p_id));
end $function$


-- member_link_worker(p_tenant uuid, p_user uuid, p_worker uuid)
CREATE OR REPLACE FUNCTION public.member_link_worker(p_tenant uuid, p_user uuid, p_worker uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role; m public.tenant_memberships; r text;
begin
  perform 1 from public.tenant_memberships x where x.tenant_id = p_tenant and x.user_id = auth.uid() for share; -- 呼んだ人の所属
  select * into m from public.tenant_memberships where tenant_id = p_tenant and user_id = p_user for update;       -- 相手の所属
  me := public.member_caller_role(p_tenant); -- 固めた後で確かめる（停止・降格を拾う）
  if me is null or me not in ('owner', 'office') then return jsonb_build_object('result', 'forbidden'); end if;
  if m.user_id is null then return jsonb_build_object('result', 'not_member'); end if;
  if m.status <> 'active' then return jsonb_build_object('result', 'member_inactive'); end if;
  -- r2（F01）: 作業員の行を先に固めてから、未使用の招待を確かめる（招待の登録と順番に並ぶ）
  perform 1 from public.workers where tenant_id = p_tenant and id = p_worker for update;
  -- 未使用の招待が向いている作業員は、ここでは結び付けない（招待を取り消してから。招待と手作業の取り合いを作らない）
  if exists (select 1 from public.invites i where i.tenant_id = p_tenant and i.worker_id = p_worker and i.used_at is null and i.revoked_at is null and i.expires_at > now()) then
    return jsonb_build_object('result', 'pending_invite');
  end if;
  r := public.app_link_worker(p_tenant, p_user, p_worker);
  if r in ('linked', 'already') then return jsonb_build_object('result', 'ok', 'link', r); end if;
  return jsonb_build_object('result', r);
end $function$


-- member_reactivate(p_tenant uuid, p_user uuid)
CREATE OR REPLACE FUNCTION public.member_reactivate(p_tenant uuid, p_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role; target public.tenant_memberships;
begin
  if p_tenant is null or p_user is null then return jsonb_build_object('result', 'invalid'); end if;
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then return jsonb_build_object('result', 'forbidden'); end if;
  if p_user = auth.uid() then return jsonb_build_object('result', 'invalid', 'reason', 'self'); end if;
  select * into target from public.tenant_memberships where tenant_id = p_tenant and user_id = p_user for update;
  if target.user_id is null then return jsonb_build_object('result', 'not_found'); end if;
  if target.role = 'owner' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner'); end if;
  if target.role = 'office' and me <> 'owner' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner_only'); end if;
  if target.status = 'active' then
    -- r2（Codex 点検 SE05）: 所属は戻っているがログインの停止を解けなかった時のやり直し。DB は変えず、Edge が停止の解除だけをもう一度行う
    return jsonb_build_object('result', 'ok', 'already_active', true, 'role', target.role, 'kind', public.member_role_label(target.role));
  end if;
  if target.status <> 'inactive' then return jsonb_build_object('result', 'invalid', 'reason', 'not_inactive'); end if;
  update public.tenant_memberships set status = 'active', deactivated_at = null where tenant_id = p_tenant and user_id = p_user;
  update public.workers set status = 'active' where tenant_id = p_tenant and user_id = p_user and status = 'inactive' and deleted_at is null;
  return jsonb_build_object('result', 'ok', 'role', target.role, 'kind', public.member_role_label(target.role));
end $function$


-- member_set_name(p_tenant uuid, p_user uuid, p_name text)
CREATE OR REPLACE FUNCTION public.member_set_name(p_tenant uuid, p_user uuid, p_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role; target public.tenant_memberships; n text := btrim(coalesce(p_name, ''));
begin
  if p_tenant is null or p_user is null or length(n) < 1 or length(n) > 60 then return jsonb_build_object('result', 'invalid'); end if;
  me := public.member_caller_role(p_tenant);
  if me is null then return jsonb_build_object('result', 'forbidden'); end if;
  select * into target from public.tenant_memberships where tenant_id = p_tenant and user_id = p_user for update;
  if target.user_id is null then return jsonb_build_object('result', 'not_found'); end if;
  if p_user <> auth.uid() and not (me = 'owner' or (me = 'office' and target.role not in ('owner','office'))) then return jsonb_build_object('result', 'forbidden'); end if;
  update public.tenant_memberships set display_name = n where tenant_id = p_tenant and user_id = p_user;
  return jsonb_build_object('result', 'ok');
end $function$


-- member_set_role(p_tenant uuid, p_user uuid, p_kind text)
CREATE OR REPLACE FUNCTION public.member_set_role(p_tenant uuid, p_user uuid, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role; target public.tenant_memberships; newrole public.member_role;
begin
  if p_tenant is null or p_user is null or p_kind not in ('admin','general') then return jsonb_build_object('result', 'invalid'); end if;
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then return jsonb_build_object('result', 'forbidden'); end if;
  if p_user = auth.uid() then return jsonb_build_object('result', 'invalid', 'reason', 'self'); end if;
  select * into target from public.tenant_memberships where tenant_id = p_tenant and user_id = p_user for update;
  if target.user_id is null then return jsonb_build_object('result', 'not_found'); end if;
  if target.role = 'owner' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner'); end if;
  if me <> 'owner' and (target.role = 'office' or p_kind = 'admin') then return jsonb_build_object('result', 'forbidden', 'reason', 'owner_only'); end if;
  newrole := case when p_kind = 'admin' then 'office'::public.member_role else 'foreman'::public.member_role end;
  if target.role <> newrole then
    update public.tenant_memberships set role = newrole where tenant_id = p_tenant and user_id = p_user;
  end if;
  return jsonb_build_object('result', 'ok', 'role', newrole, 'kind', public.member_role_label(newrole));
end $function$


-- member_unlink_worker(p_tenant uuid, p_user uuid)
CREATE OR REPLACE FUNCTION public.member_unlink_worker(p_tenant uuid, p_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role; n int;
begin
  perform 1 from public.tenant_memberships x where x.tenant_id = p_tenant and x.user_id = auth.uid() for share;
  perform 1 from public.workers w where w.tenant_id = p_tenant and w.user_id = p_user for update;
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner', 'office') then return jsonb_build_object('result', 'forbidden'); end if;
  update public.workers set user_id = null, updated_at = now() where tenant_id = p_tenant and user_id = p_user;
  get diagnostics n = row_count;
  return jsonb_build_object('result', 'ok', 'unlinked', n);
end $function$


-- member_workers(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.member_workers(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role;
begin
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner', 'office') then return jsonb_build_object('result', 'forbidden'); end if;
  return jsonb_build_object('result', 'ok', 'workers', coalesce((
    select jsonb_agg(jsonb_build_object(
      'worker_id', w.id, 'name', w.name, 'short', w.schedule_short, 'status', w.status,
      'linked', w.user_id is not null,
      'linked_name', case when w.user_id is null then null else coalesce(m.display_name, '（名前なし）') end,
      'pending_invite', exists (select 1 from public.invites i where i.tenant_id = w.tenant_id and i.worker_id = w.id
                                and i.used_at is null and i.revoked_at is null and i.expires_at > now()))
      order by w.name, w.id)
    from public.workers w
    left join public.tenant_memberships m on m.tenant_id = w.tenant_id and m.user_id = w.user_id
    where w.tenant_id = p_tenant and w.deleted_at is null), '[]'::jsonb));
end $function$


-- members_list(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.members_list(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me public.member_role;
begin
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then return jsonb_build_object('result', 'forbidden'); end if;
  return jsonb_build_object('result', 'ok', 'caller_role', me, 'members', coalesce((
    select jsonb_agg(jsonb_build_object(
      'user_id', m.user_id,
      'email', case when u.email ilike '%.invalid' then null else u.email end,
      'display_name', coalesce(m.display_name, w.name),
      'role', m.role, 'kind', public.member_role_label(m.role), 'status', m.status,
      'created_at', m.created_at, 'last_sign_in_at', u.last_sign_in_at,
      'worker_id', w.id, 'worker_name', w.name, 'is_self', m.user_id = auth.uid(),
      'can_change', (m.user_id <> auth.uid() and m.role <> 'owner' and (me = 'owner' or m.role not in ('owner','office'))))
      order by case m.role when 'owner' then 0 when 'office' then 1 else 2 end, m.status, coalesce(m.display_name, w.name, u.email))
    from public.tenant_memberships m
    join auth.users u on u.id = m.user_id
    left join public.workers w on w.tenant_id = m.tenant_id and w.user_id = m.user_id and w.deleted_at is null
    where m.tenant_id = p_tenant), '[]'::jsonb),
    'invites', coalesce((
    select jsonb_agg(jsonb_build_object('id', i.id, 'email', i.email, 'display_name', coalesce(i.display_name, i.label), 'role', i.role, 'kind', public.member_role_label(i.role),
      'channel', i.channel, 'created_at', i.created_at, 'expires_at', i.expires_at) order by i.created_at desc)
    from public.invites i where i.tenant_id = p_tenant and i.used_at is null and i.revoked_at is null and i.expires_at > now()), '[]'::jsonb));
end $function$


-- pipeline_delete(p_tenant uuid, p_request uuid, p_item_id uuid, p_base_version integer)
CREATE OR REPLACE FUNCTION public.pipeline_delete(p_tenant uuid, p_request uuid, p_item_id uuid, p_base_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior public.site_pipeline_requests; cur public.site_pipeline; res jsonb;
begin
  if p_tenant is null or p_request is null or p_item_id is null or p_base_version is null or p_base_version < 1 then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  h := encode(sha256(convert_to('delete|' || p_item_id::text || '|' || p_base_version::text, 'UTF8')), 'hex');
  perform pg_advisory_xact_lock(hashtextextended('site_pipeline|' || p_tenant::text, 0));
  select * into prior from public.site_pipeline_requests where tenant_id = p_tenant and request_id = p_request;
  if prior.request_id is not null then
    if prior.body_hash <> h or prior.user_id <> auth.uid() then return jsonb_build_object('result', 'request_reused'); end if;
    return prior.result || jsonb_build_object('items', public.site_pipeline_items(p_tenant), 'replayed', true);
  end if;
  select * into cur from public.site_pipeline where tenant_id = p_tenant and id = p_item_id for update;
  if cur.id is null or cur.deleted_at is not null then res := jsonb_build_object('result', 'not_found');
  elsif cur.version <> p_base_version then res := jsonb_build_object('result', 'conflict', 'current', public.site_pipeline_row_json(cur));
  else
    update public.site_pipeline set deleted_at = now(), version = cur.version + 1, updated_by = auth.uid() where tenant_id = p_tenant and id = p_item_id;
    res := jsonb_build_object('result', 'deleted');
  end if;
  insert into public.site_pipeline_requests values (p_tenant, p_request, auth.uid(), 'delete', h, res);
  return res || jsonb_build_object('items', public.site_pipeline_items(p_tenant));
end $function$


-- pipeline_list(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.pipeline_list(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_tenant is null or not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  return jsonb_build_object('result', 'ok', 'items', public.site_pipeline_items(p_tenant));
end $function$


-- pipeline_save(p_tenant uuid, p_request uuid, p_item_id uuid, p_base_version integer, p_item jsonb)
CREATE OR REPLACE FUNCTION public.pipeline_save(p_tenant uuid, p_request uuid, p_item_id uuid, p_base_version integer, p_item jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  h text; prior public.site_pipeline_requests; cur public.site_pipeline; nxt public.site_pipeline; res jsonb;
  k text; allowed text[] := array['stage','site_id','site_name','client_name','owner_worker_id','owner_name','onboard_date','target_profit','actual_profit','eval_boost','note','project_name','estimate_name','estimate_id'];
  v_stage text; v_site uuid; v_site_name text; v_client text; v_owner uuid; v_owner_name text; v_note text;
  v_tp numeric; v_ap numeric; v_eb integer; v_onboard date; v_pid text; auto boolean := false; prefix text; seq integer;
  s_row public.sites; w_row public.workers; today date := (now() at time zone 'Asia/Tokyo')::date;
begin
  if p_tenant is null or p_request is null or p_item_id is null or p_item is null or jsonb_typeof(p_item) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if p_base_version is not null and p_base_version < 1 then return jsonb_build_object('result', 'invalid', 'reason', 'version'); end if;
  for k in select jsonb_object_keys(p_item) loop
    if not (k = any(allowed)) then return jsonb_build_object('result', 'invalid', 'reason', 'key:' || k); end if;
  end loop;
  h := encode(sha256(convert_to('save|' || p_item_id::text || '|' || coalesce(p_base_version::text, 'new') || '|' || p_item::text, 'UTF8')), 'hex');
  perform pg_advisory_xact_lock(hashtextextended('site_pipeline|' || p_tenant::text, 0));
  select * into prior from public.site_pipeline_requests where tenant_id = p_tenant and request_id = p_request;
  if prior.request_id is not null then
    if prior.body_hash <> h or prior.user_id <> auth.uid() then return jsonb_build_object('result', 'request_reused'); end if;
    return prior.result || jsonb_build_object('items', public.site_pipeline_items(p_tenant), 'replayed', true);
  end if;
  select * into cur from public.site_pipeline where tenant_id = p_tenant and id = p_item_id for update;
  if p_base_version is null and cur.id is not null then return jsonb_build_object('result', 'exists', 'current', public.site_pipeline_row_json(cur)); end if;
  if p_base_version is not null then
    if cur.id is null or cur.deleted_at is not null then res := jsonb_build_object('result', 'not_found');
      insert into public.site_pipeline_requests values (p_tenant, p_request, auth.uid(), 'save', h, res); return res || jsonb_build_object('items', public.site_pipeline_items(p_tenant)); end if;
    if cur.version <> p_base_version then res := jsonb_build_object('result', 'conflict', 'current', public.site_pipeline_row_json(cur));
      insert into public.site_pipeline_requests values (p_tenant, p_request, auth.uid(), 'save', h, res); return res || jsonb_build_object('items', public.site_pipeline_items(p_tenant)); end if;
  end if;

  -- 値の取り出しと型の確認（型が違えば invalid。黙って 0 や空にしない）
  begin
    v_stage := case when p_item ? 'stage' then p_item ->> 'stage' else coalesce(cur.stage, 'lead') end;
    if v_stage not in ('lead','contracted','active','additional','corrective','inspection','done','lost') then return jsonb_build_object('result', 'invalid', 'reason', 'stage'); end if;
    v_site := case when p_item ? 'site_id' then nullif(p_item ->> 'site_id', '')::uuid else cur.site_id end;
    v_site_name := btrim(coalesce(case when p_item ? 'site_name' then p_item ->> 'site_name' else cur.site_name end, ''));
    v_client := btrim(coalesce(case when p_item ? 'client_name' then p_item ->> 'client_name' else cur.client_name end, ''));
    v_owner := case when p_item ? 'owner_worker_id' then nullif(p_item ->> 'owner_worker_id', '')::uuid else cur.owner_worker_id end;
    v_owner_name := btrim(coalesce(case when p_item ? 'owner_name' then p_item ->> 'owner_name' else cur.owner_name end, ''));
    v_onboard := case when p_item ? 'onboard_date' then nullif(p_item ->> 'onboard_date', '')::date else cur.onboard_date end;
    if p_item ? 'target_profit' and jsonb_typeof(p_item -> 'target_profit') <> 'number' then return jsonb_build_object('result', 'invalid', 'reason', 'target_profit'); end if;
    if p_item ? 'actual_profit' and jsonb_typeof(p_item -> 'actual_profit') <> 'number' then return jsonb_build_object('result', 'invalid', 'reason', 'actual_profit'); end if;
    if p_item ? 'eval_boost' and jsonb_typeof(p_item -> 'eval_boost') <> 'number' then return jsonb_build_object('result', 'invalid', 'reason', 'eval_boost'); end if;
    v_tp := case when p_item ? 'target_profit' then round((p_item ->> 'target_profit')::numeric) else coalesce(cur.target_profit, 0) end;
    v_ap := case when p_item ? 'actual_profit' then round((p_item ->> 'actual_profit')::numeric) else coalesce(cur.actual_profit, 0) end;
    v_eb := case when p_item ? 'eval_boost' then round((p_item ->> 'eval_boost')::numeric)::integer else coalesce(cur.eval_boost, 0) end;
    v_note := btrim(coalesce(case when p_item ? 'note' then p_item ->> 'note' else cur.note end, ''));
  exception when invalid_text_representation or datetime_field_overflow or numeric_value_out_of_range or invalid_datetime_format then
    return jsonb_build_object('result', 'invalid', 'reason', 'type');
  end;
  if v_tp not between -999999999999 and 999999999999 or v_ap not between -999999999999 and 999999999999 then return jsonb_build_object('result', 'invalid', 'reason', 'profit'); end if;
  if v_eb < 0 or v_eb > 100000 then return jsonb_build_object('result', 'invalid', 'reason', 'eval_boost'); end if;
  if length(v_note) > 2000 or length(v_client) > 300 or length(v_owner_name) > 100 or length(v_site_name) > 300 then return jsonb_build_object('result', 'invalid', 'reason', 'length'); end if;

  -- 現場・元請・担当者の名前を補う（元の api_saveSitePipelineEntry と同じ順）
  if v_site is not null then
    select * into s_row from public.sites where tenant_id = p_tenant and id = v_site and deleted_at is null;
    if s_row.id is null then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
    if v_site_name = '' then v_site_name := s_row.name; end if;
    if v_client = '' then select coalesce(bp.name, bp.short_name, '') into v_client from public.business_partners bp where bp.tenant_id = p_tenant and bp.id = s_row.client_id; end if;
  elsif v_site_name <> '' then
    select * into s_row from public.sites where tenant_id = p_tenant and deleted_at is null and public.site_pipeline_text_key(name) = public.site_pipeline_text_key(v_site_name) order by created_at limit 1;
    if s_row.id is not null then v_site := s_row.id;
      if v_client = '' then select coalesce(bp.name, bp.short_name, '') into v_client from public.business_partners bp where bp.tenant_id = p_tenant and bp.id = s_row.client_id; end if;
    end if;
  end if;
  if coalesce(v_site_name, '') = '' then return jsonb_build_object('result', 'invalid', 'reason', 'site_name_required'); end if;
  if v_owner is not null then
    select * into w_row from public.workers where tenant_id = p_tenant and id = v_owner and deleted_at is null;
    if w_row.id is null then return jsonb_build_object('result', 'invalid', 'reason', 'owner'); end if;
    if v_owner_name = '' then v_owner_name := w_row.name; end if;
  elsif v_owner_name <> '' then
    select * into w_row from public.workers where tenant_id = p_tenant and deleted_at is null and (public.site_pipeline_text_key(name) = public.site_pipeline_text_key(v_owner_name) or public.site_pipeline_text_key(schedule_short) = public.site_pipeline_text_key(v_owner_name)) order by created_at limit 1;
    if w_row.id is not null then v_owner := w_row.id; v_owner_name := w_row.name; end if;
  end if;

  -- 見積段階以外に進めた時、案件 ID が無ければ採番（PJ-日本時間の年月日-連番。消した札の番号も再利用しない）
  v_pid := cur.project_id;
  if v_stage <> 'lead' and v_pid is null then
    prefix := 'PJ-' || to_char(today, 'YYYYMMDD') || '-';
    select coalesce(max(substring(project_id from length(prefix) + 1)::integer), 0) + 1 into seq
      from public.site_pipeline where tenant_id = p_tenant and project_id like prefix || '%' and substring(project_id from length(prefix) + 1) ~ '^[0-9]+$';
    v_pid := prefix || lpad(seq::text, 3, '0'); auto := true;
  end if;

  if cur.id is null then
    insert into public.site_pipeline (tenant_id, id, project_id, stage, site_id, site_name, client_name, owner_worker_id, owner_name, onboard_date,
      target_profit, actual_profit, eval_boost, note, estimate_id, project_name, estimate_name, closed_date, version, created_by, updated_by)
    values (p_tenant, p_item_id, v_pid, v_stage, v_site, v_site_name, nullif(v_client, ''), v_owner, nullif(v_owner_name, ''), v_onboard,
      v_tp, v_ap, v_eb, nullif(v_note, ''), nullif(p_item ->> 'estimate_id', ''), nullif(p_item ->> 'project_name', ''), nullif(p_item ->> 'estimate_name', ''),
      case when v_stage = 'done' then today else null end, 1, auth.uid(), auth.uid())
    returning * into nxt;
  else
    update public.site_pipeline set project_id = v_pid, stage = v_stage, site_id = v_site, site_name = v_site_name, client_name = nullif(v_client, ''),
      owner_worker_id = v_owner, owner_name = nullif(v_owner_name, ''), onboard_date = v_onboard, target_profit = v_tp, actual_profit = v_ap, eval_boost = v_eb,
      note = nullif(v_note, ''),
      estimate_id = case when p_item ? 'estimate_id' then nullif(p_item ->> 'estimate_id', '') else estimate_id end,
      project_name = case when p_item ? 'project_name' then nullif(p_item ->> 'project_name', '') else project_name end,
      estimate_name = case when p_item ? 'estimate_name' then nullif(p_item ->> 'estimate_name', '') else estimate_name end,
      closed_date = case when v_stage = 'done' then coalesce(closed_date, today) else closed_date end,
      version = cur.version + 1, updated_by = auth.uid()
     where tenant_id = p_tenant and id = p_item_id returning * into nxt;
  end if;
  -- 結び付いた現場の状態を合わせる（同じトランザクション）
  if v_site is not null then
    update public.sites set status = public.site_pipeline_site_status(v_stage) where tenant_id = p_tenant and id = v_site and status is distinct from public.site_pipeline_site_status(v_stage);
  end if;
  res := jsonb_build_object('result', 'saved', 'item', public.site_pipeline_row_json(nxt), 'auto_assigned', auto);
  insert into public.site_pipeline_requests values (p_tenant, p_request, auth.uid(), 'save', h, res);
  return res || jsonb_build_object('items', public.site_pipeline_items(p_tenant));
end $function$


-- receipt_cancel(p_tenant uuid, p_request uuid, p_receipt uuid)
CREATE OR REPLACE FUNCTION public.receipt_cancel(p_tenant uuid, p_request uuid, p_receipt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.app_receipts; admin boolean; q public.app_receipt_requests; h text; kind text; g text;
begin
  h := encode(public.extensions_digest(jsonb_build_object('op', 'cancel', 'receipt', p_receipt)), 'hex');
  perform pg_advisory_xact_lock(hashtext('app_receipt_request:' || p_tenant::text || ':' || p_request::text)); -- ①
  select * into q from public.app_receipt_requests where tenant_id = p_tenant and request_id = p_request;
  perform 1 from public.app_receipts where tenant_id = p_tenant and id = coalesce(q.receipt_id, p_receipt) for update; -- ② 再送でも同じ行
  perform public.app_receipt_lock_ctx(p_tenant);                                                                       -- ④⑤
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if; -- r3: 待ちを全部通った後（待っている間のログアウト・30 日・not_after・停止・降格で、提出済みを消さない）
  admin := public.can_view_money(p_tenant);
  if q.request_id is not null then
    if q.user_id <> auth.uid() or q.payload_hash <> h then return jsonb_build_object('result', 'request_reused'); end if;
    -- 再送: 画像がまだ清掃されていなければ、消す場所をもう一度返す（前回の削除が失敗していても再試行できる）
    select * into r from public.app_receipts where tenant_id = p_tenant and id = q.receipt_id;
    return jsonb_build_object('result', q.result_kind, 'duplicate', true,
      'remove_path', case when r.id is not null and r.status in ('canceled', 'deleted') and r.object_swept_at is null then r.storage_path else null end);
  end if;
  select * into r from public.app_receipts where tenant_id = p_tenant and id = p_receipt; -- 行は ② で固めてある
  if r.id is null or r.status in ('deleted', 'canceled') or (r.submitted_by <> auth.uid() and not admin) then return jsonb_build_object('result', 'not_found'); end if;
  if r.status = 'submitted' then
    if not admin then return jsonb_build_object('result', 'forbidden', 'reason', 'admin_only'); end if;
    update public.app_receipts set status = 'deleted', deleted_at = clock_timestamp(), deleted_by = auth.uid(), updated_at = clock_timestamp() where tenant_id = p_tenant and id = p_receipt returning * into r;
    kind := 'deleted';
  else
    update public.app_receipts set status = 'canceled', updated_at = clock_timestamp() where tenant_id = p_tenant and id = p_receipt returning * into r;
    kind := 'canceled';
  end if;
  insert into public.app_receipt_requests (tenant_id, request_id, user_id, op, receipt_id, payload_hash, result_kind)
  values (p_tenant, p_request, auth.uid(), 'cancel', r.id, h, kind);
  return jsonb_build_object('result', kind, 'receipt', public.app_receipt_json(r, admin), 'remove_path', r.storage_path);
end $function$


-- receipt_commit(p_tenant uuid, p_receipt uuid)
CREATE OR REPLACE FUNCTION public.receipt_commit(p_tenant uuid, p_receipt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.app_receipts; sc public.schedules; admin boolean; why text; g text;
begin
  -- 先に必要なロックを全部取る（提出の行 → 予定の行 → 本人の所属 → 会社）。待っている間の変化は、
  -- この後の判定（READ COMMITTED なので文ごとに今の状態を読む）で拾う。認可は必ずロックの後
  select * into r from public.app_receipts where tenant_id = p_tenant and id = p_receipt and submitted_by = auth.uid() for update;
  if r.id is not null then
    select * into sc from public.schedules where tenant_id = p_tenant and id = r.schedule_id for share;
  end if;
  perform public.app_receipt_hold_member(p_tenant);
  perform 1 from public.tenants tn where tn.id = p_tenant for share;
  -- 全部待った後で、今のログイン・書ける人を取り直す（行待ちの間にログアウト・停止・降格されたらここで止まる）
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if;
  admin := public.can_view_money(p_tenant);
  if r.id is null then return jsonb_build_object('result', 'not_found'); end if;
  select * into r from public.app_receipts where tenant_id = p_tenant and id = p_receipt; -- ロック後の今の行
  if r.status = 'submitted' then return jsonb_build_object('result', 'submitted', 'duplicate', true, 'receipt', public.app_receipt_json(r, admin)); end if;
  if r.status <> 'pending_upload' then return jsonb_build_object('result', r.status, 'reason', r.fail_reason, 'receipt', public.app_receipt_json(r, admin)); end if;
  if r.verified_at is null then return jsonb_build_object('result', 'not_verified'); end if;  -- 画像の実物確認が済んでいない＝提出済みにしない
  select * into sc from public.schedules where tenant_id = p_tenant and id = r.schedule_id;
  if r.expires_at <= clock_timestamp() then why := 'upload_expired';
  elsif r.verified_size is distinct from r.size_bytes or r.verified_sha256 is distinct from r.sha256 then why := 'verify_mismatch';
  elsif sc.id is null or sc.deleted_at is not null then why := 'schedule_deleted';
  -- 予約の後で予定の日付・現場が変わったら、黙って別の日・別の現場の提出にしない（選び直してもらう）
  elsif r.occ_date < sc.start_date or r.occ_date > sc.end_date then why := 'schedule_date_changed';
  elsif sc.site_id is distinct from r.site_id then why := 'schedule_site_changed';
  end if;
  if why is not null then
    update public.app_receipts set status = 'failed', fail_reason = why, updated_at = clock_timestamp() where tenant_id = p_tenant and id = p_receipt returning * into r;
    return jsonb_build_object('result', 'failed', 'reason', why, 'receipt', public.app_receipt_json(r, admin));
  end if;
  update public.app_receipts set status = 'submitted', submitted_at = clock_timestamp(), fail_reason = null, updated_at = clock_timestamp()
   where tenant_id = p_tenant and id = p_receipt returning * into r;
  return jsonb_build_object('result', 'submitted', 'receipt', public.app_receipt_json(r, admin));
end $function$


-- receipt_consent_accept(p_tenant uuid, p_version text, p_document_sha256 text, p_surface text)
CREATE OR REPLACE FUNCTION public.receipt_consent_accept(p_tenant uuid, p_version text, p_document_sha256 text, p_surface text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g text; d public.app_receipt_consent_docs; sid uuid;
begin
  perform public.app_receipt_lock_ctx(p_tenant);
  g := public.app_receipt_gate_base(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if;
  if p_surface is null or p_surface not in ('web', 'ios', 'android') then return jsonb_build_object('result', 'invalid', 'reason', 'surface'); end if;
  select * into d from public.app_receipt_consent_docs where version = p_version;
  if d.version is null or p_document_sha256 is distinct from d.document_sha256 then return jsonb_build_object('result', 'invalid', 'reason', 'unknown_document'); end if;
  sid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
  insert into public.app_receipt_consents (user_id, tenant_id, version, document_sha256, surface, session_id)
  values (auth.uid(), p_tenant, d.version, d.document_sha256, p_surface, sid) on conflict (user_id, tenant_id, version) do nothing;
  return public.receipt_consent_status(p_tenant, p_version);
end $function$


-- receipt_consent_status(p_tenant uuid, p_version text)
CREATE OR REPLACE FUNCTION public.receipt_consent_status(p_tenant uuid, p_version text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g text; d public.app_receipt_consent_docs; c public.app_receipt_consents;
begin
  perform public.app_receipt_lock_ctx(p_tenant);
  g := public.app_receipt_gate_base(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if;
  if p_version is null or p_version !~ '^[0-9A-Za-z._-]{1,40}$' then return jsonb_build_object('result', 'invalid', 'reason', 'version'); end if;
  select * into d from public.app_receipt_consent_docs where version = p_version;
  select * into c from public.app_receipt_consents where user_id = auth.uid() and tenant_id = p_tenant and version = p_version;
  return jsonb_build_object('result', 'ok', 'version', p_version, 'known', d.version is not null, 'document_sha256', d.document_sha256,
    'agreed', c.user_id is not null and d.version is not null and c.document_sha256 = d.document_sha256, 'accepted_at', c.accepted_at);
end $function$


-- receipt_list(p_tenant uuid, p_from date, p_to date, p_schedule uuid)
CREATE OR REPLACE FUNCTION public.receipt_list(p_tenant uuid, p_from date, p_to date, p_schedule uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare admin boolean; g text;
begin
  perform public.app_receipt_lock_ctx(p_tenant);
  perform public.app_receipt_expire(p_tenant);
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if; -- r3: 待ちを全部通った後
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 186 then return jsonb_build_object('result', 'invalid', 'reason', 'range'); end if;
  admin := public.can_view_money(p_tenant);
  return jsonb_build_object('result', 'ok', 'admin_view', admin, 'fetched_at', now(),
    'receipts', coalesce((select jsonb_agg(public.app_receipt_json(r, admin) order by r.occ_date, r.created_at)
      from public.app_receipts r
      where r.tenant_id = p_tenant and r.occ_date between p_from and p_to and r.status <> 'deleted'
        and (p_schedule is null or r.schedule_id = p_schedule)
        and (r.submitted_by = auth.uid() or (admin and r.status = 'submitted'))), '[]'::jsonb));
end $function$


-- receipt_ocr_gate(p_tenant uuid, p_schedule uuid, p_occ_date date)
CREATE OR REPLACE FUNCTION public.receipt_ocr_gate(p_tenant uuid, p_schedule uuid, p_occ_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare sc record; g text;
begin
  if p_tenant is null or p_schedule is null or p_occ_date is null then return jsonb_build_object('result', 'invalid'); end if;
  g := public.app_receipt_gate(p_tenant);
  if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', case when g = 'session_expired' then 'expired' else g end); end if;
  perform public.app_receipt_lock_ctx(p_tenant);
  g := public.app_receipt_gate(p_tenant); -- 鍵の後にもう一度（今の時刻で期限・所属・同意）
  if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', case when g = 'session_expired' then 'expired' else g end); end if;
  select s.start_date, s.end_date into sc from public.schedules s where s.tenant_id = p_tenant and s.id = p_schedule and s.deleted_at is null;
  if not found then return jsonb_build_object('result', 'schedule_not_found'); end if;
  if p_occ_date < sc.start_date or p_occ_date > sc.end_date then return jsonb_build_object('result', 'occ_date_outside_schedule'); end if;
  return jsonb_build_object('result', 'ok');
end $function$


-- receipt_reserve(p_tenant uuid, p_request uuid, p_payload jsonb)
CREATE OR REPLACE FUNCTION public.receipt_reserve(p_tenant uuid, p_request uuid, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p jsonb := p_payload; h text; q public.app_receipt_requests; r public.app_receipts; s public.schedules; admin boolean; g text;
  f jsonb; c jsonb; err text; new_id uuid; ext text; occ date; dup public.app_receipts; n int; out jsonb;
begin
  if p_tenant is null or p_request is null then return jsonb_build_object('result', 'invalid', 'reason', 'request'); end if;
  h := encode(public.extensions_digest(p), 'hex');
  perform pg_advisory_xact_lock(hashtext('app_receipt_request:' || p_tenant::text || ':' || p_request::text));
  perform pg_advisory_xact_lock(hashtext('app_receipt_tenant:' || p_tenant::text)); -- 同じ会社の同時の予約を 1 本ずつ（重複判定を確実にする）
  perform public.app_receipt_lock_ctx(p_tenant);
  perform public.app_receipt_expire(p_tenant); -- 期限切れの予約を「使える予約」として返さない・同じ画像を出し直せるように
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if; -- r3: 待ちを全部通った後
  admin := public.can_view_money(p_tenant);
  select * into q from public.app_receipt_requests where tenant_id = p_tenant and request_id = p_request;
  if q.request_id is not null then
    if q.user_id <> auth.uid() or q.payload_hash <> h then return jsonb_build_object('result', 'request_reused'); end if;
    select * into r from public.app_receipts where tenant_id = p_tenant and id = q.receipt_id;
    if r.id is null then return jsonb_build_object('result', q.result_kind, 'duplicate', true); end if;
    if r.status = 'pending_upload' then
      return jsonb_build_object('result', 'reserved', 'duplicate', true, 'receipt', public.app_receipt_json(r, admin), 'storage_path', r.storage_path);
    end if;
    -- もう待ちではない（期限切れ・失敗・取消・提出済み）。画像の置き場所は返さない。出し直しは新しい受付番号で
    return jsonb_build_object('result', 'request_closed', 'duplicate', true, 'status', r.status, 'reason', r.fail_reason, 'receipt', public.app_receipt_json(r, admin));
  end if;

  if p is null or jsonb_typeof(p) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'payload'); end if;
  if exists (select 1 from jsonb_object_keys(p) k where k not in ('schedule_id', 'occ_date', 'file', 'confirmed', 'category', 'note', 'ack_possible_duplicate')) then
    return jsonb_build_object('result', 'invalid', 'reason', 'payload_keys'); end if;
  if coalesce(jsonb_typeof(p -> 'schedule_id'), '') <> 'string' or coalesce(p ->> 'schedule_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then return jsonb_build_object('result', 'invalid', 'reason', 'schedule_id'); end if;
  if coalesce(jsonb_typeof(p -> 'occ_date'), '') <> 'string' or coalesce(p ->> 'occ_date', '') !~ '^\d{4}-\d{2}-\d{2}$' then return jsonb_build_object('result', 'invalid', 'reason', 'occ_date'); end if;
  begin occ := (p ->> 'occ_date')::date; exception when others then return jsonb_build_object('result', 'invalid', 'reason', 'occ_date'); end;
  select * into s from public.schedules where tenant_id = p_tenant and id = (p ->> 'schedule_id')::uuid and deleted_at is null;
  if s.id is null then return jsonb_build_object('result', 'invalid', 'reason', 'schedule_not_found'); end if;
  if occ < s.start_date or occ > s.end_date then return jsonb_build_object('result', 'invalid', 'reason', 'occ_date_outside_schedule'); end if;
  f := p -> 'file';
  if f is null or jsonb_typeof(f) <> 'object' or (select count(*) from jsonb_object_keys(f)) <> 3
     or exists (select 1 from jsonb_object_keys(f) k where k not in ('mime', 'size_bytes', 'sha256')) then return jsonb_build_object('result', 'invalid', 'reason', 'file'); end if;
  if coalesce(jsonb_typeof(f -> 'mime'), '') <> 'string' or f ->> 'mime' not in ('image/jpeg', 'image/png', 'image/webp') then return jsonb_build_object('result', 'invalid', 'reason', 'file_type'); end if;
  if coalesce(jsonb_typeof(f -> 'size_bytes'), '') <> 'number' or (f ->> 'size_bytes')::numeric <> trunc((f ->> 'size_bytes')::numeric)
     or (f ->> 'size_bytes')::numeric < 1 or (f ->> 'size_bytes')::numeric > 1572864 then return jsonb_build_object('result', 'invalid', 'reason', 'file_size'); end if;
  if coalesce(jsonb_typeof(f -> 'sha256'), '') <> 'string' or coalesce(f ->> 'sha256', '') !~ '^[0-9a-f]{64}$' then return jsonb_build_object('result', 'invalid', 'reason', 'file_hash'); end if;
  c := p -> 'confirmed';
  err := public.app_receipt_confirmed_error(c);
  if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if;
  if coalesce(jsonb_typeof(p -> 'category'), '') <> 'string' or coalesce(p ->> 'category', '') not in ('material', 'outsourcing', 'expense') then return jsonb_build_object('result', 'invalid', 'reason', 'category'); end if;
  if p ? 'note' and (coalesce(jsonb_typeof(p -> 'note'), '') <> 'string' or char_length(p ->> 'note') > 1000) then return jsonb_build_object('result', 'invalid', 'reason', 'note'); end if;
  if p ? 'ack_possible_duplicate' and coalesce(jsonb_typeof(p -> 'ack_possible_duplicate'), '') <> 'boolean' then return jsonb_build_object('result', 'invalid', 'reason', 'ack'); end if;

  select count(*) into n from public.app_receipts where tenant_id = p_tenant and submitted_by = auth.uid() and status = 'pending_upload';
  if n >= 5 then return jsonb_build_object('result', 'too_many_pending'); end if;
  -- 同じ画像: 見てよい人（本人・管理者）にだけ、どの予定かを返す。ほかの人には存在だけ（会社の外には何も返さない）
  select * into dup from public.app_receipts where tenant_id = p_tenant and sha256 = f ->> 'sha256' and status in ('pending_upload', 'submitted') limit 1;
  if dup.id is not null then
    return jsonb_build_object('result', 'duplicate_image', 'existing', case when admin or dup.submitted_by = auth.uid() then public.app_receipt_json(dup, admin) else null end);
  end if;
  -- 同じ紙かも（購入先・印字日・合計が同じ）: 人が確認して ack を付けた時だけ進む
  if coalesce((p ->> 'ack_possible_duplicate')::boolean, false) is not true then
    select * into dup from public.app_receipts where tenant_id = p_tenant and status = 'submitted'
       and public.app_receipt_norm(merchant) = public.app_receipt_norm(c ->> 'merchant') and receipt_date = (c ->> 'date')::date and total_yen = (c ->> 'total_yen')::bigint
       and (admin or submitted_by = auth.uid()) limit 1;
    if dup.id is not null then return jsonb_build_object('result', 'possible_duplicate', 'existing', public.app_receipt_json(dup, admin)); end if;
  end if;

  begin
    new_id := gen_random_uuid();
    ext := case f ->> 'mime' when 'image/png' then 'png' when 'image/webp' then 'webp' else 'jpg' end;
    insert into public.app_receipts (tenant_id, id, schedule_id, occ_date, site_id, submitted_by, status, mime, size_bytes, sha256, storage_path,
        merchant, receipt_date, total_yen, tax_yen, tax_absent, category, note, items, ack_possible_duplicate, expires_at)
    values (p_tenant, new_id, s.id, occ, s.site_id, auth.uid(), 'pending_upload', f ->> 'mime', (f ->> 'size_bytes')::int, f ->> 'sha256',
        p_tenant::text || '/' || to_char(occ, 'YYYY-MM') || '/' || new_id::text || '.' || ext,
        btrim(c ->> 'merchant'), (c ->> 'date')::date, (c ->> 'total_yen')::bigint,
        case when (c ->> 'tax_absent')::boolean then null else (c ->> 'tax_yen')::bigint end, (c ->> 'tax_absent')::boolean,
        p ->> 'category', coalesce(p ->> 'note', ''), c -> 'items', coalesce((p ->> 'ack_possible_duplicate')::boolean, false), clock_timestamp() + interval '30 minutes')
    returning * into r;
    insert into public.app_receipt_requests (tenant_id, request_id, user_id, op, receipt_id, payload_hash, result_kind)
    values (p_tenant, p_request, auth.uid(), 'reserve', r.id, h, 'reserved');
    -- 一意の索引の確かめで別の処理を待つことがある → 書いた後にもう一度確かめ、だめなら書いた分を戻す（この block だけ）
    g := public.app_receipt_gate(p_tenant);
    if g is not null then raise exception using errcode = 'P0R01', message = 'receipt_gate'; end if;
  exception when sqlstate 'P0R01' then
    return jsonb_build_object('result', 'forbidden', 'reason', g);
  end;
  return jsonb_build_object('result', 'reserved', 'receipt', public.app_receipt_json(r, admin), 'storage_path', r.storage_path);
end $function$


-- receipt_upload_target(p_tenant uuid, p_receipt uuid)
CREATE OR REPLACE FUNCTION public.receipt_upload_target(p_tenant uuid, p_receipt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.app_receipts; admin boolean; g text;
begin
  perform 1 from public.app_receipts where tenant_id = p_tenant and id = p_receipt and submitted_by = auth.uid() for update; -- ② 領収書の行
  perform public.app_receipt_lock_ctx(p_tenant);                                                                            -- ④⑤
  perform public.app_receipt_expire_one(p_tenant, p_receipt);
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if; -- r3: 待ちを全部通った後
  admin := public.can_view_money(p_tenant);
  select * into r from public.app_receipts where tenant_id = p_tenant and id = p_receipt and submitted_by = auth.uid();
  if r.id is null then return jsonb_build_object('result', 'not_found'); end if;
  if r.status = 'submitted' then return jsonb_build_object('result', 'submitted', 'receipt', public.app_receipt_json(r, admin)); end if;
  if r.status <> 'pending_upload' then return jsonb_build_object('result', r.status, 'receipt', public.app_receipt_json(r, admin)); end if;
  return jsonb_build_object('result', 'pending_upload', 'storage_path', r.storage_path, 'size_bytes', r.size_bytes, 'sha256', r.sha256, 'mime', r.mime, 'receipt', public.app_receipt_json(r, admin));
end $function$


-- receipt_view_target(p_tenant uuid, p_receipt uuid)
CREATE OR REPLACE FUNCTION public.receipt_view_target(p_tenant uuid, p_receipt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.app_receipts; admin boolean; g text;
begin
  perform public.app_receipt_lock_ctx(p_tenant); -- r3: 所属・会社を固めてから確かめる（URL を作る前と返す直前の 2 回、Edge から呼ばれる）
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if;
  admin := public.can_view_money(p_tenant);
  select * into r from public.app_receipts where tenant_id = p_tenant and id = p_receipt and status = 'submitted'
     and (submitted_by = auth.uid() or admin);
  if r.id is null then return jsonb_build_object('result', 'not_found'); end if;
  return jsonb_build_object('result', 'ok', 'storage_path', r.storage_path, 'mime', r.mime);
end $function$


-- receipt_withdraw(p_tenant uuid, p_request uuid, p_receipt uuid)
CREATE OR REPLACE FUNCTION public.receipt_withdraw(p_tenant uuid, p_request uuid, p_receipt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.app_receipts; admin boolean; q public.app_receipt_requests; h text; g text;
begin
  h := encode(public.extensions_digest(jsonb_build_object('op', 'withdraw', 'receipt', p_receipt)), 'hex');
  perform pg_advisory_xact_lock(hashtext('app_receipt_request:' || p_tenant::text || ':' || p_request::text)); -- ①
  select * into q from public.app_receipt_requests where tenant_id = p_tenant and request_id = p_request;
  perform 1 from public.app_receipts where tenant_id = p_tenant and id = coalesce(q.receipt_id, p_receipt) for update; -- ②
  perform public.app_receipt_lock_ctx(p_tenant);                                                                       -- ④⑤
  perform public.app_receipt_expire_one(p_tenant, coalesce(q.receipt_id, p_receipt));
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if; -- r3: 待ちを全部通った後
  admin := public.can_view_money(p_tenant);
  if q.request_id is not null then
    if q.user_id <> auth.uid() or q.payload_hash <> h then return jsonb_build_object('result', 'request_reused'); end if;
    select * into r from public.app_receipts where tenant_id = p_tenant and id = q.receipt_id;
    return jsonb_build_object('result', q.result_kind, 'duplicate', true, 'receipt', case when r.id is null then null else public.app_receipt_json(r, admin) end,
      'remove_path', case when r.id is not null and r.status = 'canceled' and r.object_swept_at is null then r.storage_path else null end);
  end if;
  -- 本人の分だけ（管理者でも他人の予約は取り下げない）。行を固めてから今の状態で決める
  select * into r from public.app_receipts where tenant_id = p_tenant and id = p_receipt and submitted_by = auth.uid(); -- 行は ② で固めてある
  if r.id is null then return jsonb_build_object('result', 'not_found'); end if;
  if r.status = 'submitted' then
    return jsonb_build_object('result', 'submitted', 'receipt', public.app_receipt_json(r, admin)); -- 記録しない（後で直した内容を出せるのは提出済みでない時だけ）
  end if;
  if r.status in ('canceled', 'deleted') then return jsonb_build_object('result', 'already_closed', 'receipt', public.app_receipt_json(r, admin)); end if;
  update public.app_receipts set status = 'canceled', updated_at = clock_timestamp() where tenant_id = p_tenant and id = p_receipt returning * into r;
  insert into public.app_receipt_requests (tenant_id, request_id, user_id, op, receipt_id, payload_hash, result_kind)
  values (p_tenant, p_request, auth.uid(), 'withdraw', r.id, h, 'withdrawn');
  return jsonb_build_object('result', 'withdrawn', 'receipt', public.app_receipt_json(r, admin), 'remove_path', r.storage_path);
end $function$


-- report_approval_list(p_tenant uuid, p_from date, p_to date)
CREATE OR REPLACE FUNCTION public.report_approval_list(p_tenant uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ -- 期限の確かめ（今の時刻）を呼ぶため volatile
begin
  if p_tenant is null or not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 186 then return jsonb_build_object('result', 'invalid', 'reason', 'range'); end if;
  return jsonb_build_object('result', 'ok', 'can_approve', public.can_write_business(p_tenant) and public.can_view_money(p_tenant), 'approvals', coalesce((
    select jsonb_agg(public.app_approval_json(a) || jsonb_build_object('current_version', r.version, 'changed_after_approval', r.version <> a.approved_version) order by r.occ_date desc, a.report_id)
      from public.app_report_approvals a join public.app_reports r on r.tenant_id = a.tenant_id and r.id = a.report_id
     where a.tenant_id = p_tenant and a.revoked_at is null and r.deleted_at is null and r.occ_date between p_from and p_to), '[]'::jsonb));
end $function$


-- report_approve(p_tenant uuid, p_report_id uuid, p_version integer, p_note text)
CREATE OR REPLACE FUNCTION public.report_approve(p_tenant uuid, p_report_id uuid, p_version integer, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.app_reports; a public.app_report_approvals;
begin
  if p_tenant is null or p_report_id is null or p_version is null or p_version < 1 or char_length(coalesce(p_note, '')) > 500 then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not (public.can_write_business(p_tenant) and public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  perform public.app_report_lock(p_tenant, p_report_id); -- report_save・report_submit と同じ鍵（提出・直しと同時に承認しない）
  perform public.app_report_hold_member(p_tenant); -- 鍵の後: 本人の所属の行を保持（既存 report_submit と同じ）
  if not (public.can_write_business(p_tenant) and public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  select * into r from public.app_reports where tenant_id = p_tenant and id = p_report_id for update;
  if r.id is null or r.deleted_at is not null then return jsonb_build_object('result', 'not_found'); end if;
  if r.submitted_at is null or r.submitted_version is null then return jsonb_build_object('result', 'not_submitted'); end if;
  if r.version <> r.submitted_version then return jsonb_build_object('result', 'edited_after_submit', 'version', r.version, 'submitted_version', r.submitted_version); end if;
  if r.submitted_version <> p_version then return jsonb_build_object('result', 'conflict', 'submitted_version', r.submitted_version); end if;
  select * into a from public.app_report_approvals where tenant_id = p_tenant and report_id = p_report_id and revoked_at is null;
  if a.id is not null then
    if a.approved_version = p_version then return jsonb_build_object('result', 'approved', 'duplicate', true, 'approval', public.app_approval_json(a)); end if;
    -- 前の版への承認が生きている（再提出された）→ 前の承認は「版が変わった」として取り消し、新しい版を承認
    update public.app_report_approvals set revoked_at = now(), revoked_by = auth.uid(), revoke_reason = '再提出（版 ' || p_version || '）を承認したため' where tenant_id = p_tenant and id = a.id;
  end if;
  insert into public.app_report_approvals (tenant_id, report_id, approved_version, approved_by, note) values (p_tenant, p_report_id, p_version, auth.uid(), coalesce(p_note, ''))
  returning * into a;
  return jsonb_build_object('result', 'approved', 'approval', public.app_approval_json(a));
end $function$


-- report_delete(p_tenant uuid, p_request uuid, p_report_id uuid, p_base_version integer)
CREATE OR REPLACE FUNCTION public.report_delete(p_tenant uuid, p_request uuid, p_report_id uuid, p_base_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior jsonb; cur public.app_reports;
begin
  if p_tenant is null or p_request is null or p_report_id is null or p_base_version is null or p_base_version < 1 then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.can_write_business(p_tenant) or not public.can_view_money(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] entry
  h := encode(sha256(convert_to('delete|' || p_report_id::text || '|' || p_base_version::text, 'UTF8')), 'hex');
  prior := public.app_report_request_prior(p_tenant, p_request, h, true);
  if prior is not null then
    if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] prior 再送でも迂回不可
    return prior;
  end if;
  perform public.app_report_lock(p_tenant, p_report_id);
  select * into cur from public.app_reports where tenant_id = p_tenant and id = p_report_id for update;
  perform public.app_report_hold_member(p_tenant);
  if not public.can_write_business(p_tenant) or not public.can_view_money(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] post-lock
  if cur.id is null or cur.deleted_at is not null then
    return public.app_report_request_record(p_tenant, p_request, 'delete', p_report_id, h, jsonb_build_object('result', 'not_found'));
  end if;
  if cur.version <> p_base_version then
    return public.app_report_request_record(p_tenant, p_request, 'delete', p_report_id, h, jsonb_build_object('result', 'conflict', 'current', public.app_report_json(cur, true)));
  end if;
  update public.app_reports set deleted_at = now(), updated_by = auth.uid(), updated_at = now(), version = cur.version + 1 where tenant_id = p_tenant and id = p_report_id;
  return public.app_report_request_record(p_tenant, p_request, 'delete', p_report_id, h, jsonb_build_object('result', 'deleted', 'id', p_report_id));
end $function$


-- report_link_receipt(p_tenant uuid, p_request uuid, p_report_id uuid, p_receipt_id uuid)
CREATE OR REPLACE FUNCTION public.report_link_receipt(p_tenant uuid, p_request uuid, p_report_id uuid, p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g text; h text; q public.app_report_link_requests; cur public.app_reports; rc public.app_receipts; admin boolean; row_exists boolean; report_ok boolean; receipt_ok boolean;
begin
  if p_tenant is null or p_request is null or p_report_id is null or p_receipt_id is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] entry（ロック取得前に失効なら即return）
  h := encode(sha256(convert_to('link|' || p_report_id::text || '|' || p_receipt_id::text, 'UTF8')), 'hex');
  perform pg_advisory_xact_lock(hashtext('app_report_link_request:' || p_tenant::text || ':' || p_request::text)); -- ① 受付番号
  perform public.app_report_lock(p_tenant, p_report_id);                                                          -- ② 日報（advisory）
  select * into cur from public.app_reports where tenant_id = p_tenant and id = p_report_id for update;           -- ② 日報行
  perform 1 from public.app_receipts where tenant_id = p_tenant and id = p_receipt_id for update;                 -- ③ 領収書行
  perform public.app_report_hold_member(p_tenant);                                                                -- ④ 所属
  perform 1 from public.tenants tn where tn.id = p_tenant for share;                                              -- ⑤ 会社
  -- [IG03/IG04] 全ロックの後に現行 gate（同意・30日・停止・降格）を取り直す
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] post-lock（replay 分岐より前。待機中失効を clock で捕捉）
  admin := public.can_view_money(p_tenant);
  select * into rc from public.app_receipts where tenant_id = p_tenant and id = p_receipt_id;
  report_ok := (cur.id is not null and cur.deleted_at is null);
  receipt_ok := (rc.id is not null and rc.status = 'submitted' and (rc.submitted_by = auth.uid() or admin));
  select exists (select 1 from public.app_report_receipt_links l where l.tenant_id = p_tenant and l.report_id = p_report_id and l.receipt_id = p_receipt_id) into row_exists;
  select * into q from public.app_report_link_requests where tenant_id = p_tenant and request_id = p_request;
  if q.request_id is not null then
    if q.user_id <> auth.uid() or q.payload_hash <> h then return jsonb_build_object('result', 'request_reused'); end if;
    if not report_ok then return jsonb_build_object('result', 'not_found', 'reason', 'report', 'duplicate', true, 'present', false); end if;
    if not receipt_ok then return jsonb_build_object('result', 'not_found', 'reason', 'receipt', 'duplicate', true, 'present', false); end if;
    if row_exists and (rc.schedule_id is distinct from cur.schedule_id or rc.occ_date is distinct from cur.occ_date or rc.site_id is distinct from cur.site_id) then
      return jsonb_build_object('result', 'mismatch', 'reason', 'schedule_occ_site', 'duplicate', true, 'present', false);
    end if;
    return jsonb_build_object('result', case when row_exists then 'linked' else 'unlinked' end, 'duplicate', true, 'linked_receipt_id', p_receipt_id, 'present', row_exists);
  end if;
  if not report_ok then return jsonb_build_object('result', 'not_found', 'reason', 'report'); end if;
  if not receipt_ok then return jsonb_build_object('result', 'not_found', 'reason', 'receipt'); end if;
  if rc.schedule_id is distinct from cur.schedule_id or rc.occ_date is distinct from cur.occ_date or rc.site_id is distinct from cur.site_id then
    return jsonb_build_object('result', 'mismatch', 'reason', 'schedule_occ_site');
  end if;
  if not row_exists then
    insert into public.app_report_receipt_links (tenant_id, report_id, receipt_id, linked_by)
      values (p_tenant, p_report_id, p_receipt_id, auth.uid()) on conflict (tenant_id, report_id, receipt_id) do nothing;
  end if;
  insert into public.app_report_link_requests (tenant_id, request_id, user_id, op, report_id, receipt_id, payload_hash, result_kind)
    values (p_tenant, p_request, auth.uid(), 'link', p_report_id, p_receipt_id, h, 'linked');
  return jsonb_build_object('result', case when row_exists then 'already_linked' else 'linked' end, 'linked_receipt_id', p_receipt_id);
end $function$


-- report_list(p_tenant uuid, p_from date, p_to date)
CREATE OR REPLACE FUNCTION public.report_list(p_tenant uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare admin boolean;
begin
  if not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140]
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 186 then return jsonb_build_object('result', 'invalid', 'reason', 'range'); end if;
  admin := public.can_view_money(p_tenant);
  return jsonb_build_object('result', 'ok', 'from', p_from, 'to', p_to, 'fetched_at', now(), 'money_visible', admin, 'can_delete', admin and public.can_write_business(p_tenant),
    'reports', coalesce((select jsonb_agg(public.app_report_json(r, admin) order by r.occ_date desc, r.updated_at desc, r.id)
      from public.app_reports r where r.tenant_id = p_tenant and r.deleted_at is null and r.occ_date between p_from and p_to), '[]'::jsonb));
end $function$


-- report_receipt_list(p_tenant uuid, p_report_id uuid)
CREATE OR REPLACE FUNCTION public.report_receipt_list(p_tenant uuid, p_report_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g text; admin boolean;
begin
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] entry
  if not exists (select 1 from public.app_reports r where r.tenant_id = p_tenant and r.id = p_report_id and r.deleted_at is null) then return jsonb_build_object('result', 'not_found'); end if;
  admin := public.can_view_money(p_tenant);
  return jsonb_build_object('result', 'ok', 'receipt_ids', coalesce((select jsonb_agg(l.receipt_id order by l.created_at)
    from public.app_report_receipt_links l
    where l.tenant_id = p_tenant and l.report_id = p_report_id
      and public.app_report_link_current(p_tenant, p_report_id, l.receipt_id, admin)), '[]'::jsonb));
end $function$


-- report_reopen(p_tenant uuid, p_request uuid, p_report_id uuid, p_base_version integer)
CREATE OR REPLACE FUNCTION public.report_reopen(p_tenant uuid, p_request uuid, p_report_id uuid, p_base_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior jsonb; cur public.app_reports; admin boolean;
begin
  if p_tenant is null or p_request is null or p_report_id is null or p_base_version is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] entry
  h := encode(sha256(convert_to('reopen|' || p_report_id::text || '|' || p_base_version::text, 'UTF8')), 'hex');
  prior := public.app_report_request_prior(p_tenant, p_request, h, false);
  if prior is not null then
    if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] prior 再送でも迂回不可
    return prior;
  end if;
  perform public.app_report_lock(p_tenant, p_report_id);
  select * into cur from public.app_reports where tenant_id = p_tenant and id = p_report_id for update;
  perform public.app_report_hold_member(p_tenant);
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] post-lock
  admin := public.can_view_money(p_tenant);
  if cur.id is null or cur.deleted_at is not null then return public.app_report_request_record(p_tenant, p_request, 'reopen', p_report_id, h, jsonb_build_object('result', 'not_found')); end if;
  if not (admin or cur.author_user_id = auth.uid()) then return jsonb_build_object('result', 'forbidden'); end if;
  if cur.version <> p_base_version then return public.app_report_request_record(p_tenant, p_request, 'reopen', p_report_id, h, jsonb_build_object('result', 'conflict', 'current', public.app_report_json(cur, admin))); end if;
  if cur.submitted_at is not null then
    update public.app_reports set submitted_at = null, submitted_by = null, submitted_version = null, updated_by = auth.uid(), updated_at = now(), version = cur.version + 1 where tenant_id = p_tenant and id = p_report_id;
  end if;
  select * into cur from public.app_reports where tenant_id = p_tenant and id = p_report_id;
  return public.app_report_request_record(p_tenant, p_request, 'reopen', p_report_id, h, jsonb_build_object('result', 'reopened', 'report', public.app_report_json(cur, admin)));
end $function$


-- report_save(p_tenant uuid, p_request uuid, p_report_id uuid, p_base_version integer, p_payload jsonb)
CREATE OR REPLACE FUNCTION public.report_save(p_tenant uuid, p_request uuid, p_report_id uuid, p_base_version integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior jsonb; err text; cur public.app_reports; admin boolean; v_doc jsonb; uid uuid := auth.uid();
begin
  if p_tenant is null or p_request is null or p_report_id is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] entry
  if p_base_version is not null and (p_base_version < 1) then return jsonb_build_object('result', 'invalid', 'reason', 'version'); end if;
  admin := public.can_view_money(p_tenant);
  h := encode(sha256(convert_to('save|' || p_report_id::text || '|' || coalesce(p_base_version::text, 'new') || '|' || coalesce(p_payload::text, ''), 'UTF8')), 'hex');
  prior := public.app_report_request_prior(p_tenant, p_request, h, false);
  if prior is not null then
    if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] prior 再送でも迂回不可（受付ロック待ち後の clock で再確認）
    return prior;
  end if;
  perform public.app_report_lock(p_tenant, p_report_id);
  select * into cur from public.app_reports where tenant_id = p_tenant and id = p_report_id for update;
  perform public.app_report_hold_member(p_tenant);
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] post-lock（行ロック待ち中の失効を clock で捕捉）
  admin := public.can_view_money(p_tenant);
  err := public.app_report_payload_error(p_tenant, p_payload);
  if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if;
  v_doc := public.app_report_strip_money(p_payload -> 'doc');
  if p_base_version is null then
    if cur.id is not null then
      return public.app_report_request_record(p_tenant, p_request, 'save', p_report_id, h,
        jsonb_build_object('result', 'exists', 'current', case when cur.deleted_at is null then public.app_report_json(cur, admin) else null end));
    end if;
    insert into public.app_reports (tenant_id, id, schedule_id, occ_date, site_id, author_user_id, updated_by, version, doc, money, expenses)
    values (p_tenant, p_report_id, nullif(p_payload ->> 'schedule_id', '')::uuid, (p_payload ->> 'occ_date')::date, nullif(p_payload ->> 'site_id', '')::uuid,
            uid, uid, 1, v_doc, case when admin then coalesce(p_payload -> 'money', '{}'::jsonb) else '{}'::jsonb end,
            public.app_report_merge_expenses('[]'::jsonb, coalesce(p_payload -> 'expenses', '[]'::jsonb), admin));
  else
    if cur.id is null or cur.deleted_at is not null then
      return public.app_report_request_record(p_tenant, p_request, 'save', p_report_id, h, jsonb_build_object('result', 'not_found'));
    end if;
    if cur.version <> p_base_version then
      return public.app_report_request_record(p_tenant, p_request, 'save', p_report_id, h, jsonb_build_object('result', 'conflict', 'current', public.app_report_json(cur, admin)));
    end if;
    err := public.app_report_expense_owner_error(cur.expenses, p_payload -> 'expenses', admin);
    if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if;
    update public.app_reports
       set schedule_id = case when p_payload ? 'schedule_id' then nullif(p_payload ->> 'schedule_id', '')::uuid else schedule_id end,
           occ_date = (p_payload ->> 'occ_date')::date,
           site_id = case when p_payload ? 'site_id' then nullif(p_payload ->> 'site_id', '')::uuid else site_id end,
           doc = v_doc,
           money = case when admin and p_payload ? 'money' then p_payload -> 'money' else money end,
           expenses = public.app_report_merge_expenses(expenses, p_payload -> 'expenses', admin),
           updated_by = uid, updated_at = now(), version = cur.version + 1
     where tenant_id = p_tenant and id = p_report_id;
  end if;
  select * into cur from public.app_reports where tenant_id = p_tenant and id = p_report_id;
  return public.app_report_request_record(p_tenant, p_request, 'save', p_report_id, h, jsonb_build_object('result', 'saved', 'report', public.app_report_json(cur, admin)));
end $function$


-- report_submit(p_tenant uuid, p_request uuid, p_report_id uuid, p_base_version integer)
CREATE OR REPLACE FUNCTION public.report_submit(p_tenant uuid, p_request uuid, p_report_id uuid, p_base_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior jsonb; cur public.app_reports; admin boolean;
begin
  if p_tenant is null or p_request is null or p_report_id is null or p_base_version is null or p_base_version < 1 then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] entry
  h := encode(sha256(convert_to('submit|' || p_report_id::text || '|' || p_base_version::text, 'UTF8')), 'hex');
  prior := public.app_report_request_prior(p_tenant, p_request, h, false);
  if prior is not null then
    if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] prior 再送でも迂回不可
    return prior;
  end if;
  perform public.app_report_lock(p_tenant, p_report_id);
  select * into cur from public.app_reports where tenant_id = p_tenant and id = p_report_id for update;
  perform public.app_report_hold_member(p_tenant);
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] post-lock
  admin := public.can_view_money(p_tenant);
  if cur.id is null or cur.deleted_at is not null then
    return public.app_report_request_record(p_tenant, p_request, 'submit', p_report_id, h, jsonb_build_object('result', 'not_found'));
  end if;
  if cur.version <> p_base_version then
    return public.app_report_request_record(p_tenant, p_request, 'submit', p_report_id, h, jsonb_build_object('result', 'conflict', 'current', public.app_report_json(cur, admin)));
  end if;
  if cur.submitted_at is null then
    update public.app_reports set submitted_at = now(), submitted_by = auth.uid(), submitted_version = cur.version + 1,
           updated_by = auth.uid(), updated_at = now(), version = cur.version + 1
     where tenant_id = p_tenant and id = p_report_id;
  elsif cur.submitted_version is null or cur.version > cur.submitted_version then
    update public.app_reports set submitted_at = now(), submitted_by = auth.uid(), submitted_version = cur.version,
           updated_by = auth.uid(), updated_at = now()
     where tenant_id = p_tenant and id = p_report_id;
  end if;
  select * into cur from public.app_reports where tenant_id = p_tenant and id = p_report_id;
  return public.app_report_request_record(p_tenant, p_request, 'submit', p_report_id, h, jsonb_build_object('result', 'submitted', 'report', public.app_report_json(cur, admin)));
end $function$


-- report_unapprove(p_tenant uuid, p_report_id uuid, p_version integer, p_reason text)
CREATE OR REPLACE FUNCTION public.report_unapprove(p_tenant uuid, p_report_id uuid, p_version integer, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a public.app_report_approvals;
begin
  if p_tenant is null or p_report_id is null or p_version is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if p_reason is null or char_length(btrim(p_reason)) not between 1 and 500 then return jsonb_build_object('result', 'invalid', 'reason', 'reason_required'); end if;
  if not (public.can_write_business(p_tenant) and public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  perform public.app_report_lock(p_tenant, p_report_id);
  perform public.app_report_hold_member(p_tenant); -- 鍵の後: 本人の所属の行を保持（既存 report_submit と同じ）
  if not (public.can_write_business(p_tenant) and public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  select * into a from public.app_report_approvals where tenant_id = p_tenant and report_id = p_report_id and revoked_at is null for update;
  if a.id is null then return jsonb_build_object('result', 'not_approved'); end if;
  if a.approved_version <> p_version then return jsonb_build_object('result', 'conflict', 'approval', public.app_approval_json(a)); end if;
  update public.app_report_approvals set revoked_at = now(), revoked_by = auth.uid(), revoke_reason = btrim(p_reason) where tenant_id = p_tenant and id = a.id returning * into a;
  return jsonb_build_object('result', 'unapproved', 'approval', public.app_approval_json(a));
end $function$


-- report_unlink_receipt(p_tenant uuid, p_request uuid, p_report_id uuid, p_receipt_id uuid)
CREATE OR REPLACE FUNCTION public.report_unlink_receipt(p_tenant uuid, p_request uuid, p_report_id uuid, p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare g text; h text; q public.app_report_link_requests; v_by uuid; admin boolean;
begin
  if p_tenant is null or p_request is null or p_report_id is null or p_receipt_id is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] entry
  h := encode(sha256(convert_to('unlink|' || p_report_id::text || '|' || p_receipt_id::text, 'UTF8')), 'hex');
  perform pg_advisory_xact_lock(hashtext('app_report_link_request:' || p_tenant::text || ':' || p_request::text));
  perform public.app_report_lock(p_tenant, p_report_id);
  perform 1 from public.app_reports where tenant_id = p_tenant and id = p_report_id for update;
  perform public.app_report_hold_member(p_tenant);
  perform 1 from public.tenants tn where tn.id = p_tenant for share;
  g := public.app_receipt_gate(p_tenant); if g is not null then return jsonb_build_object('result', 'forbidden', 'reason', g); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- [EXPIRY 140] post-lock（replay 分岐より前）
  admin := public.can_view_money(p_tenant);
  select * into q from public.app_report_link_requests where tenant_id = p_tenant and request_id = p_request;
  if q.request_id is not null then
    if q.user_id <> auth.uid() or q.payload_hash <> h then return jsonb_build_object('result', 'request_reused'); end if;
    if public.app_report_link_current(p_tenant, p_report_id, p_receipt_id, admin) then
      return jsonb_build_object('result', 'linked', 'duplicate', true, 'present', true, 'linked_receipt_id', p_receipt_id);
    end if;
    return jsonb_build_object('result', 'unlinked', 'duplicate', true, 'present', false);
  end if;
  select linked_by into v_by from public.app_report_receipt_links where tenant_id = p_tenant and report_id = p_report_id and receipt_id = p_receipt_id;
  if v_by is null then return jsonb_build_object('result', 'unlinked', 'present', false, 'already', true); end if;
  if not (admin or v_by = auth.uid()) then return jsonb_build_object('result', 'forbidden', 'reason', 'not_linker'); end if;
  delete from public.app_report_receipt_links where tenant_id = p_tenant and report_id = p_report_id and receipt_id = p_receipt_id;
  insert into public.app_report_link_requests (tenant_id, request_id, user_id, op, report_id, receipt_id, payload_hash, result_kind)
    values (p_tenant, p_request, auth.uid(), 'unlink', p_report_id, p_receipt_id, h, 'unlinked');
  return jsonb_build_object('result', 'unlinked', 'present', false);
end $function$


-- schedule_catalog_search(p_tenant uuid, p_type text, p_query text, p_limit integer, p_after_name text, p_after_id uuid)
CREATE OR REPLACE FUNCTION public.schedule_catalog_search(p_tenant uuid, p_type text, p_query text, p_limit integer, p_after_name text, p_after_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare lim integer; q text; rows jsonb; n integer;
begin
  if not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if p_type is null or p_type not in ('machine', 'material', 'subcontract') then return jsonb_build_object('result', 'invalid', 'reason', 'catalog_type'); end if;
  if char_length(coalesce(p_query, '')) > 50 then return jsonb_build_object('result', 'invalid', 'reason', 'catalog_query'); end if;
  if (p_after_name is null) <> (p_after_id is null) then return jsonb_build_object('result', 'invalid', 'reason', 'catalog_cursor'); end if;
  lim := least(greatest(coalesce(p_limit, 50), 1), 50);
  -- LIKE の特殊文字は文字として扱う
  q := '%' || replace(replace(replace(coalesce(p_query, ''), '\', '\\'), '%', '\%'), '_', '\_') || '%';
  select coalesce(jsonb_agg(x.j order by x.name, x.id), '[]'::jsonb), count(*) into rows, n from (
    select jsonb_build_object('id', c.id, 'type', c.item_type, 'name', c.name, 'unit', c.unit, 'legacy_id', c.legacy_id) as j, c.name, c.id
    from public.catalog_items c
    where c.tenant_id = p_tenant and c.deleted_at is null and c.item_type = p_type and c.name ilike q escape '\'
      and (p_after_name is null or (c.name, c.id) > (p_after_name, p_after_id))
    order by c.name, c.id
    limit lim + 1) x;
  if n > lim then
    rows := rows - lim; -- 1 件多く読んで「続きがあるか」を知る。多い分は返さない
    return jsonb_build_object('result', 'ok', 'items', rows, 'more', true,
      'next', jsonb_build_object('name', rows -> (lim - 1) ->> 'name', 'id', rows -> (lim - 1) ->> 'id'));
  end if;
  return jsonb_build_object('result', 'ok', 'items', rows, 'more', false, 'next', null);
end $function$


-- schedule_delete(p_tenant uuid, p_request uuid, p_schedule_id uuid, p_base_version integer)
CREATE OR REPLACE FUNCTION public.schedule_delete(p_tenant uuid, p_request uuid, p_schedule_id uuid, p_base_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h text; prior jsonb; cur public.schedules;
begin
  if p_tenant is null or p_request is null or p_schedule_id is null or p_base_version is null or p_base_version < 1 then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  h := encode(sha256(convert_to('delete|' || p_schedule_id::text || '|' || p_base_version::text, 'UTF8')), 'hex');
  prior := public.schedule_request_prior(p_tenant, p_request, h);
  if prior is not null then return prior; end if;
  perform public.schedule_lock(p_tenant, p_schedule_id); -- 保存と同じ順番（受付番号 → 予定ID）
  select * into cur from public.schedules where tenant_id = p_tenant and id = p_schedule_id for update;
  if cur.id is null or cur.deleted_at is not null then
    return public.schedule_request_record(p_tenant, p_request, 'delete', p_schedule_id, h, jsonb_build_object('result', 'not_found'));
  end if;
  if not public.schedule_is_converted(cur.tenant_id, cur.id, cur.legacy_source) then return jsonb_build_object('result', 'invalid', 'reason', 'legacy_unconverted'); end if;
  if cur.version <> p_base_version then
    return public.schedule_request_record(p_tenant, p_request, 'delete', p_schedule_id, h,
      jsonb_build_object('result', 'conflict', 'current', public.schedule_json(p_tenant, p_schedule_id)));
  end if;
  update public.schedules set deleted_at = now(), version = cur.version + 1 where tenant_id = p_tenant and id = p_schedule_id;
  return public.schedule_request_record(p_tenant, p_request, 'delete', p_schedule_id, h,
    jsonb_build_object('result', 'deleted', 'schedule', public.schedule_json(p_tenant, p_schedule_id)));
end $function$


-- schedule_legacy_repair(p_tenant uuid, p_request uuid, p_item_key text, p_raw jsonb, p_expect jsonb, p_input jsonb)
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair(p_tenant uuid, p_request uuid, p_item_key text, p_raw jsonb, p_expect jsonb, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  h text; q public.schedule_legacy_repairs; rv public.schedule_legacy_review; rw public.schedule_legacy_raw; cur public.schedules;
  st jsonb; st2 jsonb; kind text; sid uuid; src text; s_start date; s_end date; s_site uuid; v_note text; parsed jsonb; e jsonb;
  before_j jsonb; after_j jsonb; res jsonb; allowed text[]; copied jsonb := '{}'; unresolved int := 0; v_read_at timestamptz; v_row int;
begin
  -- 1. 形（権限より前に、DB に触らない検査だけ）
  if p_tenant is null or p_request is null or p_item_key is null or char_length(p_item_key) not between 1 and 300 then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if jsonb_typeof(p_raw) is distinct from 'object' or jsonb_typeof(p_expect) is distinct from 'object' or jsonb_typeof(p_input) is distinct from 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'payload'); end if;
  if exists (select 1 from jsonb_object_keys(p_raw) k where k not in ('read_at', 'row_number', 'row_sha256'))
     or exists (select 1 from jsonb_object_keys(p_expect) k where k not in ('kind', 'schedule_id', 'base_version', 'review_sha256')) then return jsonb_build_object('result', 'invalid', 'reason', 'payload_keys'); end if;
  if coalesce(p_raw ->> 'row_sha256', '') !~ '^[0-9a-f]{64}$' or coalesce(p_expect ->> 'review_sha256', '') !~ '^[0-9a-f]{64}$'
     or public.schedule_jt(p_raw -> 'row_number') <> 'number' or (p_raw -> 'row_number')::text !~ '^[1-9][0-9]{0,8}$'
     or public.schedule_jt(p_raw -> 'read_at') <> 'string'
     or coalesce(p_expect ->> 'kind', '') not in ('convert_existing', 'create', 'set_site') or not public.schedule_is_uuid(p_expect -> 'schedule_id') then
    return jsonb_build_object('result', 'invalid', 'reason', 'payload');
  end if;
  -- 版は 1〜2147483647 の整数だけ（1.4・1e3・巨大な数は invalid。丸めて一致させない）
  if public.schedule_jt(p_expect -> 'base_version') not in ('missing', 'null') and (public.schedule_jt(p_expect -> 'base_version') <> 'number'
     or (p_expect -> 'base_version')::text !~ '^[1-9][0-9]{0,9}$' or (p_expect ->> 'base_version')::bigint > 2147483647) then
    return jsonb_build_object('result', 'invalid', 'reason', 'version');
  end if;
  begin v_read_at := (p_raw ->> 'read_at')::timestamptz; exception when others then return jsonb_build_object('result', 'invalid', 'reason', 'raw_key'); end;
  v_row := (p_raw ->> 'row_number')::integer;
  if pg_column_size(p_input) > 8192 then return jsonb_build_object('result', 'invalid', 'reason', 'payload'); end if;
  h := encode(sha256(convert_to('legacy_repair|' || p_item_key || '|' || p_raw::text || '|' || p_expect::text || '|' || p_input::text, 'UTF8')), 'hex');

  -- 2. 受付番号の鍵 → 会社・所属の行を押さえる → 権限を確かめる（降格・停止を待った後の値で判断）
  perform pg_advisory_xact_lock(hashtext('legacy_repair_request:' || p_tenant::text || ':' || p_request::text));
  perform 1 from public.tenants t where t.id = p_tenant for share;
  perform public.master_hold_member(p_tenant);
  if not public.schedule_legacy_repair_allowed(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;

  -- 3. 同じ受付番号の再送（今の権限を確かめた後でだけ前の結果を返す。原文は記録していない）
  select * into q from public.schedule_legacy_repairs where tenant_id = p_tenant and request_id = p_request;
  if q.request_id is not null then
    if q.user_id <> auth.uid() or q.payload_hash <> h then return jsonb_build_object('result', 'request_reused'); end if;
    return q.result || jsonb_build_object('duplicate', true);
  end if;

  -- 4. 確認待ちの行（item ごとの鍵 → 行のロック）。旧 ID ごとの鍵（同じ旧 ID を指す別の確認待ちと直列にする）
  perform pg_advisory_xact_lock(hashtext('legacy_repair_tenant:' || p_tenant::text), hashtext('legacy_repair_item:' || p_item_key));
  select * into rv from public.schedule_legacy_review where tenant_id = p_tenant and item_key = p_item_key for update;
  if rv.item_key is null then return jsonb_build_object('result', 'not_found'); end if;
  if rv.resolved_at is not null then return jsonb_build_object('result', 'already_resolved'); end if;
  if public.schedule_legacy_repair_kind_for(rv.reason) is null or rv.source <> 'T_Schedule' then return jsonb_build_object('result', 'invalid', 'reason', 'reason'); end if;
  if rv.legacy_id is null or rv.row_number is null then return jsonb_build_object('result', 'ambiguous', 'why', 'review_incomplete'); end if;
  if public.schedule_legacy_review_sha(rv) <> (p_expect ->> 'review_sha256') then return jsonb_build_object('result', 'state_changed', 'why', 'review_changed'); end if;
  perform pg_advisory_xact_lock(hashtext('legacy_repair_tenant:' || p_tenant::text), hashtext('legacy_repair_legacy:' || rv.legacy_id));

  -- 5. 原文（主キーで 1 件・行を押さえる。旧 ID・行番号・source・hash・見出しがすべて一致）
  select * into rw from public.schedule_legacy_raw where tenant_id = p_tenant and source = rv.source and read_at = v_read_at and row_number = v_row for share;
  if rw.row_number is null or rw.row_number <> rv.row_number or rw.legacy_id <> rv.legacy_id or rw.row_sha256 <> (p_raw ->> 'row_sha256') then
    return jsonb_build_object('result', 'raw_mismatch');
  end if;
  if not public.schedule_legacy_header_ok(rw.header) then return jsonb_build_object('result', 'raw_unreadable', 'why', 'header'); end if;
  if public.schedule_legacy_cell(rw.cells, 0) <> rv.legacy_id then return jsonb_build_object('result', 'raw_mismatch'); end if;

  -- 6. 今の状態（出どころ・理由と種類の対応・画面で見た種類）。予定の鍵を取った後にもう一度確かめる
  src := public.schedule_legacy_sheet_source(p_tenant);
  st := public.schedule_legacy_repair_state(p_tenant, rv.legacy_id, src);
  kind := st ->> 'kind';
  if kind = 'ambiguous' then return jsonb_build_object('result', 'ambiguous', 'why', st ->> 'why'); end if;
  if kind <> public.schedule_legacy_repair_kind_for(rv.reason) or kind <> (p_expect ->> 'kind') then return jsonb_build_object('result', 'state_changed'); end if;
  sid := case when kind = 'create' then (p_expect ->> 'schedule_id')::uuid else (st ->> 'schedule_id')::uuid end;
  if kind <> 'create' and sid <> (p_expect ->> 'schedule_id')::uuid then return jsonb_build_object('result', 'state_changed'); end if;
  perform public.schedule_lock(p_tenant, sid);
  select * into cur from public.schedules where tenant_id = p_tenant and id = sid for update;
  st2 := public.schedule_legacy_repair_state(p_tenant, rv.legacy_id, public.schedule_legacy_sheet_source(p_tenant));
  if st2 is distinct from st then return jsonb_build_object('result', 'state_changed'); end if;

  -- 7. 入力（本人が入れた値だけ。足りない・余計な項目・範囲外は invalid＝何も変えない）
  allowed := case kind when 'set_site' then array['site_id', 'note'] else array['start_date', 'end_date', 'site_id', 'note'] end;
  if exists (select 1 from jsonb_object_keys(p_input) k where k <> all (allowed)) then return jsonb_build_object('result', 'invalid', 'reason', 'payload_keys'); end if;
  if p_input ? 'note' then
    if public.schedule_jt(p_input -> 'note') <> 'string' or char_length(p_input ->> 'note') > 500 then return jsonb_build_object('result', 'invalid', 'reason', 'note'); end if;
    v_note := nullif(btrim(p_input ->> 'note'), '');
  end if;
  if kind in ('convert_existing', 'create') then
    if public.schedule_jt(p_input -> 'start_date') <> 'string' or public.schedule_jt(p_input -> 'end_date') <> 'string'
       or (p_input ->> 'start_date') !~ '^\d{4}-\d{2}-\d{2}$' or (p_input ->> 'end_date') !~ '^\d{4}-\d{2}-\d{2}$' then return jsonb_build_object('result', 'invalid', 'reason', 'dates'); end if;
    begin s_start := (p_input ->> 'start_date')::date; s_end := (p_input ->> 'end_date')::date;
    exception when others then return jsonb_build_object('result', 'invalid', 'reason', 'dates'); end;
    if to_char(s_start, 'YYYY-MM-DD') <> (p_input ->> 'start_date') or to_char(s_end, 'YYYY-MM-DD') <> (p_input ->> 'end_date') then return jsonb_build_object('result', 'invalid', 'reason', 'dates'); end if;
    if s_start < date '2000-01-01' or s_end > date '2100-12-31' or s_end < s_start or s_end - s_start > 366 then return jsonb_build_object('result', 'invalid', 'reason', 'date_range'); end if;
  end if;
  if kind in ('create', 'set_site') or p_input ? 'site_id' then
    if not public.schedule_is_uuid(p_input -> 'site_id') then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
    s_site := (p_input ->> 'site_id')::uuid;
    -- 現場の行を押さえる（確かめた後に消されて、消した現場へ確定しない）
    perform 1 from public.sites st0 where st0.tenant_id = p_tenant and st0.id = s_site and st0.deleted_at is null for share;
    if not found then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
  end if;

  -- 8. 版・存在（画面で見た予定と同じ時だけ）。create は原文の資源を読めることを先に確かめる（読めなければ作らない・解決しない）
  if kind = 'create' then
    if cur.id is not null then return jsonb_build_object('result', 'exists'); end if;
    if public.schedule_jt(p_expect -> 'base_version') not in ('missing', 'null') then return jsonb_build_object('result', 'invalid', 'reason', 'version'); end if;
    parsed := public.schedule_legacy_parse_resources(rw.cells);
    if not (parsed ->> 'ok')::boolean then return jsonb_build_object('result', 'raw_unreadable', 'why', parsed ->> 'why', 'column', parsed ->> 'column'); end if;
  else
    if cur.id is null or cur.deleted_at is not null then return jsonb_build_object('result', 'not_found'); end if;
    if public.schedule_jt(p_expect -> 'base_version') <> 'number' or cur.version <> (p_expect ->> 'base_version')::integer then
      return jsonb_build_object('result', 'conflict', 'current', public.schedule_legacy_repair_brief(p_tenant, sid));
    end if;
    before_j := public.schedule_legacy_repair_brief(p_tenant, sid);
  end if;

  -- 9. 全部の鍵を取った後・書く直前に、もう一度権限を確かめる（待っている間の会社の停止・本人の失効・降格。A02）
  if not public.schedule_legacy_repair_allowed(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;

  -- 10. 反映（予定 → 資源・文章 → 変換の印 → 確認待ちの解決 → 記録。どこかで例外なら全部戻る）
  if kind = 'set_site' then
    update public.schedules set site_id = s_site, version = cur.version + 1 where tenant_id = p_tenant and id = sid;
  elsif kind = 'convert_existing' then
    update public.schedules set start_date = s_start, end_date = s_end, site_id = case when p_input ? 'site_id' then s_site else site_id end, version = cur.version + 1
     where tenant_id = p_tenant and id = sid;
  else
    insert into public.schedules (tenant_id, id, site_id, start_date, end_date, content, status, calendar_event_id, version, legacy_source, legacy_id, legacy_hash)
    values (p_tenant, sid, s_site, s_start, s_end, nullif(public.schedule_legacy_cell(rw.cells, 9), ''), nullif(public.schedule_legacy_cell(rw.cells, 11), ''),
            nullif(public.schedule_legacy_cell(rw.cells, 10), ''), 1, src, rv.legacy_id, rw.row_sha256);
    for e in select x from jsonb_array_elements(parsed -> 'rows') x loop
      insert into public.schedule_resources (tenant_id, id, schedule_id, resource_type, resource_id, resolved_id, name_snapshot, qty, unit, price, sort_order)
      values (p_tenant, gen_random_uuid(), sid, e ->> 'type', e ->> 'resource_id',
              case when e ->> 'type' = 'worker' and coalesce(e ->> 'resource_id', '') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                     and exists (select 1 from public.workers w where w.tenant_id = p_tenant and w.id = (e ->> 'resource_id')::uuid and w.deleted_at is null)
                   then (e ->> 'resource_id')::uuid else null end,
              e ->> 'name', (e ->> 'qty')::numeric, e ->> 'unit', (e ->> 'price')::numeric, (e ->> 'sort_order')::integer);
      if e ->> 'type' = 'worker' and coalesce(e ->> 'resource_id', '') <> '__EXT__' and not exists (select 1 from public.schedule_resources r2
           where r2.tenant_id = p_tenant and r2.schedule_id = sid and r2.resource_type = 'worker' and r2.sort_order = (e ->> 'sort_order')::integer and r2.resolved_id is not null) then
        unresolved := unresolved + 1;
      end if;
    end loop;
    insert into public.schedule_legacy_notes (tenant_id, schedule_id, source_column, note, note_sha256)
    select p_tenant, sid, n ->> 'column', n ->> 'note', encode(sha256(convert_to(n ->> 'note', 'UTF8')), 'hex') from jsonb_array_elements(parsed -> 'notes') n
    on conflict do nothing;
    copied := jsonb_build_object('resources', (select coalesce(jsonb_object_agg(k.t, k.n), '{}') from (select e2 ->> 'type' t, count(*) n from jsonb_array_elements(parsed -> 'rows') e2 group by 1) k),
      'csv_qty_default', (select count(*) from jsonb_array_elements(parsed -> 'rows') e3 where (e3 ->> 'csv')::boolean),
      'notes', jsonb_array_length(parsed -> 'notes'), 'workers_not_in_master', unresolved, 'content', public.schedule_legacy_cell(rw.cells, 9) <> '');
  end if;
  if kind in ('convert_existing', 'create') then
    insert into public.schedule_legacy_origin (tenant_id, schedule_id, legacy_source, legacy_id, raw_start, raw_end, raw_row_sha256, rule, converted_start, converted_end)
    values (p_tenant, sid, 'sheet', rv.legacy_id, public.schedule_legacy_cell(rw.cells, 1), public.schedule_legacy_cell(rw.cells, 2), rw.row_sha256, 'manual-repair-v1', s_start, s_end);
  end if;
  update public.schedule_legacy_review set resolved_at = now() where tenant_id = p_tenant and item_key = p_item_key and resolved_at is null;
  after_j := public.schedule_legacy_repair_brief(p_tenant, sid);
  res := jsonb_build_object('result', 'repaired', 'kind', kind, 'item_key', p_item_key, 'schedule', after_j, 'copied', copied);
  insert into public.schedule_legacy_repairs (tenant_id, request_id, user_id, item_key, reason, kind, schedule_id, legacy_id, raw_source, raw_read_at, raw_row_number, raw_row_sha256,
                                              review_sha256, payload_hash, before, after, input, copied, result)
  values (p_tenant, p_request, auth.uid(), p_item_key, rv.reason, kind, sid, rv.legacy_id, rw.source, rw.read_at, rw.row_number, rw.row_sha256,
          public.schedule_legacy_review_sha(rv), h, before_j, after_j, p_input, copied, res);
  return res;
end $function$


-- schedule_legacy_repair_list(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair_list(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare src text;
begin
  if p_tenant is null or not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.schedule_legacy_repair_allowed(p_tenant) then return jsonb_build_object('result', 'not_allowed'); end if;
  src := public.schedule_legacy_sheet_source(p_tenant);
  return jsonb_build_object('result', 'ok',
    'total', (select count(*) from public.schedule_legacy_review r where r.tenant_id = p_tenant and r.resolved_at is null
                and r.reason in ('date_end_before_start', 'sheet_only_no_valid_date', 'site_not_resolved')),
    'items', coalesce((select jsonb_agg(x.j order by x.reason, x.row_number nulls last, x.item_key) from (
      select r.reason, r.row_number, r.item_key, st.j as st,
        jsonb_build_object('item_key', r.item_key, 'source', r.source, 'row', r.row_number, 'legacy_id', r.legacy_id, 'reason', r.reason, 'detail', r.detail,
          'review_sha256', public.schedule_legacy_review_sha(r),
          'expected_kind', public.schedule_legacy_repair_kind_for(r.reason),
          'state', st.j,
          'schedule', case when st.j ? 'schedule_id' then public.schedule_legacy_repair_brief(p_tenant, (st.j ->> 'schedule_id')::uuid) else null end,
          'raws', coalesce((select jsonb_agg(jsonb_build_object('read_at', w.read_at, 'row_number', w.row_number, 'row_sha256', w.row_sha256, 'read_range', w.read_range,
                     'header', w.header, 'cells', w.cells, 'header_ok', public.schedule_legacy_header_ok(w.header),
                     'resources', (select jsonb_build_object('ok', pr -> 'ok', 'why', pr -> 'why', 'column', pr -> 'column',
                         'counts', (select coalesce(jsonb_object_agg(k.t, k.n), '{}') from (select e ->> 'type' t, count(*) n from jsonb_array_elements(coalesce(pr -> 'rows', '[]')) e group by 1) k),
                         'notes', jsonb_array_length(coalesce(pr -> 'notes', '[]')))
                       from (select public.schedule_legacy_parse_resources(w.cells) pr) z)) order by w.read_at desc)
                   from (select * from public.schedule_legacy_raw w0 where w0.tenant_id = p_tenant and w0.source = r.source and w0.row_number = r.row_number
                           and w0.legacy_id = r.legacy_id order by w0.read_at desc limit 5) w), '[]'::jsonb)) as j
      from public.schedule_legacy_review r
      cross join lateral (select case when r.source <> 'T_Schedule' then jsonb_build_object('kind', 'ambiguous', 'why', 'source')
                                       when r.legacy_id is null or r.row_number is null then jsonb_build_object('kind', 'ambiguous', 'why', 'review_incomplete')
                                       else public.schedule_legacy_repair_state(p_tenant, r.legacy_id, src) end as j) st
      where r.tenant_id = p_tenant and r.resolved_at is null and r.reason in ('date_end_before_start', 'sheet_only_no_valid_date', 'site_not_resolved')
      order by r.reason, r.row_number nulls last, r.item_key limit 200) x), '[]'::jsonb),
    'sites', coalesce((select jsonb_agg(jsonb_build_object('id', st.id, 'name', st.name) order by st.name, st.id)
      from public.sites st where st.tenant_id = p_tenant and st.deleted_at is null), '[]'::jsonb));
end $function$


-- schedule_list(p_tenant uuid, p_from date, p_to date)
CREATE OR REPLACE FUNCTION public.schedule_list(p_tenant uuid, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.site_library_can_read(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 186 then return jsonb_build_object('result', 'invalid', 'reason', 'range'); end if;
  return jsonb_build_object('result', 'ok', 'from', p_from, 'to', p_to, 'fetched_at', now(),
    'schedules', coalesce((select jsonb_agg(public.schedule_json(p_tenant, s.id) order by s.start_date, s.id)
      from public.schedules s where s.tenant_id = p_tenant and s.deleted_at is null and s.start_date <= p_to and s.end_date >= p_from
        and public.schedule_is_converted(s.tenant_id, s.id, s.legacy_source)), '[]'::jsonb),
    -- 現場: 名前・元請・状態（状態は入っている値をそのまま。画面は分からない値を「状態未確認」と出す）。金額・率は返さない
    'sites', coalesce((select jsonb_agg(jsonb_build_object('id', st.id, 'name', st.name, 'client_id', st.client_id, 'status', st.status) order by st.name, st.id)
      from public.sites st where st.tenant_id = p_tenant and st.deleted_at is null), '[]'::jsonb),
    -- 元請（名前・略称・色だけ）
    'clients', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'short_name', c.short_name, 'color', c.color, 'text_color', c.text_color) order by c.name, c.id)
      from public.business_partners c where c.tenant_id = p_tenant and c.deleted_at is null and c.partner_type = 'client'), '[]'::jsonb),
    'review_count', (select count(*) from public.schedule_legacy_review r where r.tenant_id = p_tenant and r.resolved_at is null),
    'review_allowed', public.schedule_can_view_unclassified(p_tenant), -- 一覧を開けるか（件数は全員に、中身は許された人だけ）
    'workers', coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'name', w.name) order by w.name, w.id)
      from public.workers w where w.tenant_id = p_tenant and w.deleted_at is null), '[]'::jsonb),
    -- 旧データの移行の状態（終了日の変換が済んでいない旧の予定は出さない。数だけ返す＝黙って欠けたことにしない）
    'migration', jsonb_build_object(
      'completed', exists (select 1 from public.schedule_migration_state m where m.tenant_id = p_tenant and m.completed_at is not null),
      'has_source', (exists (select 1 from public.schedule_migration_state m where m.tenant_id = p_tenant)
          or exists (select 1 from public.schedule_legacy_raw r where r.tenant_id = p_tenant)
          or exists (select 1 from public.schedule_legacy_origin o where o.tenant_id = p_tenant)
          or exists (select 1 from public.schedules s where s.tenant_id = p_tenant and s.legacy_source is not null and s.legacy_source <> 'app')),
      'unconverted_in_range', (select count(*) from public.schedules s where s.tenant_id = p_tenant and s.deleted_at is null
          and s.start_date <= p_to and s.end_date >= p_from and not public.schedule_is_converted(s.tenant_id, s.id, s.legacy_source))));
end $function$


-- schedule_review_list(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.schedule_review_list(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  -- 会社の予定そのものを見られない（ログイン切れ・所属外など）→ forbidden（画面は会社の予定を閉じる）
  if not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  -- 予定は見られるが、確認一覧（旧データの原文入り）は社長・給与を見られる事務だけ → not_allowed（画面は閉じずに説明だけ）
  if not public.schedule_can_view_unclassified(p_tenant) then return jsonb_build_object('result', 'not_allowed'); end if;
  return jsonb_build_object('result', 'ok',
    'total', (select count(*) from public.schedule_legacy_review r where r.tenant_id = p_tenant and r.resolved_at is null),
    'items', coalesce((select jsonb_agg(jsonb_build_object('source', x.source, 'row', x.row_number, 'legacy_id', x.legacy_id, 'reason', x.reason, 'detail', x.detail)
        order by x.reason, x.source, x.row_number nulls last, x.item_key)
      from (select * from public.schedule_legacy_review r where r.tenant_id = p_tenant and r.resolved_at is null
            order by r.reason, r.source, r.row_number nulls last, r.item_key limit 1000) x), '[]'::jsonb));
end $function$


-- schedule_save(p_tenant uuid, p_request uuid, p_schedule_id uuid, p_base_version integer, p_payload jsonb)
CREATE OR REPLACE FUNCTION public.schedule_save(p_tenant uuid, p_request uuid, p_schedule_id uuid, p_base_version integer, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  h text; prior jsonb; err text; cur public.schedules;
begin
  if p_tenant is null or p_request is null or p_schedule_id is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if p_base_version is not null and p_base_version < 1 then return jsonb_build_object('result', 'invalid', 'reason', 'version'); end if;
  h := encode(sha256(convert_to('save|' || p_schedule_id::text || '|' || coalesce(p_base_version::text, 'new') || '|' || coalesce(p_payload::text, ''), 'UTF8')), 'hex');
  prior := public.schedule_request_prior(p_tenant, p_request, h);
  if prior is not null then return prior; end if;
  -- 予定ID単位の排他（まだ行が無い新規でも効く）。順番は「受付番号 → 予定ID」に固定（デッドロックを作らない）。
  -- 別の予定IDどうしは別の鍵なので並行のまま。独立PG試験の指摘（別の受付番号で同じ新規IDを同時に作ると主キー重複の例外）への修正
  perform public.schedule_lock(p_tenant, p_schedule_id);

  -- 先に行をロックしてから検査する（検査に使う今の日付・資材行が、ロックの後で変わらない）
  select * into cur from public.schedules where tenant_id = p_tenant and id = p_schedule_id for update;
  if p_base_version is null then
    if cur.id is not null then
      return public.schedule_request_record(p_tenant, p_request, 'save', p_schedule_id, h,
        jsonb_build_object('result', 'exists', 'current', case when cur.deleted_at is null and public.schedule_is_converted(cur.tenant_id, cur.id, cur.legacy_source) then public.schedule_json(p_tenant, p_schedule_id) else null end));
    end if;
    err := public.schedule_payload_error(p_tenant, p_schedule_id, true, p_payload);
    if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if;
    begin
      insert into public.schedules (tenant_id, id, site_id, start_date, end_date, content, status, version, legacy_source)
      values (p_tenant, p_schedule_id, (p_payload ->> 'site_id')::uuid, (p_payload ->> 'start_date')::date, (p_payload ->> 'end_date')::date,
              nullif(p_payload ->> 'content', ''), coalesce(p_payload ->> 'status', 'Active'), 1, 'app');
    exception when unique_violation then
      -- 予備の安全網（上の鍵で通常は起きない。鍵を取らない別の書込が同じIDを入れた場合）: 例外にせず exists として記録する
      return public.schedule_request_record(p_tenant, p_request, 'save', p_schedule_id, h, jsonb_build_object('result', 'exists', 'current', null));
    end;
  else
    if cur.id is null or cur.deleted_at is not null then
      return public.schedule_request_record(p_tenant, p_request, 'save', p_schedule_id, h, jsonb_build_object('result', 'not_found'));
    end if;
    -- 移行の印が無い旧の予定は、終了日の意味が確かでないので変えない（記録しない＝移行後に同じ受付番号で送り直せる）
    if not public.schedule_is_converted(cur.tenant_id, cur.id, cur.legacy_source) then return jsonb_build_object('result', 'invalid', 'reason', 'legacy_unconverted'); end if;
    if cur.version <> p_base_version then
      return public.schedule_request_record(p_tenant, p_request, 'save', p_schedule_id, h,
        jsonb_build_object('result', 'conflict', 'current', public.schedule_json(p_tenant, p_schedule_id)));
    end if;
    err := public.schedule_payload_error(p_tenant, p_schedule_id, false, p_payload);
    if err is not null then return jsonb_build_object('result', 'invalid', 'reason', err); end if;
    update public.schedules
       set site_id = case when p_payload ? 'site_id' then (p_payload ->> 'site_id')::uuid else site_id end,
           start_date = case when p_payload ? 'start_date' then (p_payload ->> 'start_date')::date else start_date end,
           end_date = case when p_payload ? 'end_date' then (p_payload ->> 'end_date')::date else end_date end,
           content = case when p_payload ? 'content' then nullif(p_payload ->> 'content', '') else content end,
           status = case when p_payload ? 'status' then p_payload ->> 'status' else status end,
           version = cur.version + 1
     where tenant_id = p_tenant and id = p_schedule_id;
  end if;
  perform public.schedule_apply_resources(p_tenant, p_schedule_id, p_payload);
  return public.schedule_request_record(p_tenant, p_request, 'save', p_schedule_id, h,
    jsonb_build_object('result', 'saved', 'schedule', public.schedule_json(p_tenant, p_schedule_id)));
end $function$


-- schedule_save_imported(p_tenant uuid, p_request uuid, p_schedule_id uuid, p_base_version integer, p_payload jsonb, p_app text, p_source uuid)
CREATE OR REPLACE FUNCTION public.schedule_save_imported(p_tenant uuid, p_request uuid, p_schedule_id uuid, p_base_version integer, p_payload jsonb, p_app text, p_source uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := auth.uid(); marker text; v jsonb := null; c public.schedule_import_claims; n_exist integer;
begin
  if uid is null then return jsonb_build_object('result', 'forbidden'); end if;
  if p_tenant is null or p_request is null or p_schedule_id is null or p_source is null or p_app is distinct from 'ukerunja' or p_base_version is not null
     or p_payload is null or jsonb_typeof(p_payload) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'args'); end if;
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  marker := '[ukerunja:' || lower(p_source::text) || ']';
  if position(marker in lower(coalesce(p_payload->>'content', ''))) = 0 then return jsonb_build_object('result', 'invalid', 'reason', 'marker'); end if;
  -- 予約先の予定が削除済み／存在しない予約は外して、取り込み直せるようにする（同時実行では、行の再評価で生きた予定に付け替わった予約は消えない）
  delete from public.schedule_import_claims k
   where k.tenant_id = p_tenant and k.app = p_app and k.source_id = p_source and k.schedule_id <> p_schedule_id
     and not exists (select 1 from public.schedules s where s.tenant_id = k.tenant_id and s.id = k.schedule_id and s.deleted_at is null);
  -- 予約を持たない既存の生きた予定（別の予定ID）に同じ成立の印がある: 1 件を 2 件にしない。2 件以上なら既存の重複として人が確かめる（削除はしない）
  select count(*) into n_exist from public.schedules s
   where s.tenant_id = p_tenant and s.deleted_at is null and s.id <> p_schedule_id and position(marker in lower(coalesce(s.content, ''))) > 0;
  if n_exist > 0 then return jsonb_build_object('result', 'duplicate', 'existing', n_exist, 'existing_duplicates', n_exist > 1); end if;
  begin
    insert into public.schedule_import_claims (tenant_id, app, source_id, schedule_id, request_id, user_id) values (p_tenant, p_app, p_source, p_schedule_id, p_request, uid);
    v := public.schedule_save(p_tenant, p_request, p_schedule_id, p_base_version, p_payload);
    if coalesce(v->>'result', '') not in ('saved', 'exists') then raise exception 'save_not_ok' using errcode = 'P0001'; end if;
    return v;
  exception
    when unique_violation then
      select * into c from public.schedule_import_claims where tenant_id = p_tenant and app = p_app and source_id = p_source;
      if found and c.schedule_id = p_schedule_id then return public.schedule_save(p_tenant, p_request, p_schedule_id, p_base_version, p_payload); end if; -- 同じ予定の再送（結果不明からの再試行）: 保存側が冪等
      if found then return jsonb_build_object('result', 'duplicate', 'schedule_id', c.schedule_id); end if;
      raise;
    when others then
      if sqlerrm = 'save_not_ok' then return v; end if; -- 保存が受け付けなかった: 予約はこの subtransaction ごと戻っている
      raise;
  end;
end $function$


-- schedule_sync_state(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.schedule_sync_state(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_tenant is null or not public.site_library_can_read(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  return jsonb_build_object('result', 'ok',
    'rev', coalesce((select r.rev from public.schedule_sync_rev r where r.tenant_id = p_tenant), 0)::text,
    'notes_ok', public.schedule_can_view_unclassified(p_tenant),
    'at', now());
end $function$


-- session_alive()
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


-- session_verified()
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


-- site_library_can_read(p_tenant uuid)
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


-- site_library_confirm_upload(p_tenant uuid, p_input jsonb)
CREATE OR REPLACE FUNCTION public.site_library_confirm_upload(p_tenant uuid, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  u uuid := auth.uid(); r text;
  d public.site_documents%rowtype; f public.site_file_versions%rowtype;
  sid uuid; did uuid; fid uuid; tr public.site_library_trial%rowtype;
  cfg public.site_library_settings; issued integer; expected text;
  wall timestamptz;   -- real wall clock captured AFTER all required locks (now() freezes at tx start)
begin
  if u is null then raise exception 'auth_required' using errcode='42501'; end if;
  sid := (p_input->>'site_id')::uuid; did := (p_input->>'document_id')::uuid; fid := (p_input->>'file_id')::uuid;
  if sid is null or did is null or fid is null then raise exception 'document_required'; end if;
  -- ACQUIRE EVERY REQUIRED LOCK FIRST, in the SAME order as site_library_rpc
  -- (tenant advisory xact lock -> trial row -> document row -> file-version row), and only THEN read
  -- and check the gates. The earlier version checked member/session/tenant/library BEFORE blocking on
  -- the trial/document/file row locks, so an auth/config/tenant revocation that committed while this
  -- call was blocked waiting for those locks was never observed — the stale up-front gate decided the
  -- outcome and the issue still succeeded. Taking all locks up front, then re-reading each gate under
  -- READ COMMITTED, guarantees a revocation that commits while we are blocked is seen at the final read.
  perform pg_advisory_xact_lock(hashtextextended(p_tenant::text, 813));
  -- Trial row LOCKED so a concurrent intake-disable / window edit serializes against this issuance.
  select * into tr from public.site_library_trial where tenant_id = p_tenant for update;
  -- Document + file rows LOCKED next (unconditionally; existence/visibility are judged after the lock).
  select * into d from public.site_documents where id = did and tenant_id = p_tenant and site_id = sid for update;
  select * into f from public.site_file_versions where id = fid and tenant_id = p_tenant and document_id = did for update;
  -- Wall clock sampled AFTER all locks: PostgreSQL now()/CURRENT_TIMESTAMP freeze at transaction start,
  -- so a window that expired (or a trial/token that lapsed) while we waited on the advisory/row locks
  -- would otherwise be judged against the stale start-of-tx instant. clock_timestamp() advances, so the
  -- window decision and the issued deadline below both reflect the moment all locks are actually held.
  wall := clock_timestamp();
  -- Re-read EVERY gate now, under the locks. Do NOT reuse any value read before a blocking lock.
  -- (Re)check member role, valid session (can_read), tenant active.
  select m.role::text into r from public.tenant_memberships m
    where m.tenant_id = p_tenant and m.user_id = u and m.status = 'active';
  if r is null or r not in ('owner','office','foreman','worker') then raise exception 'forbidden' using errcode='42501'; end if;
  if not public.site_library_can_read(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
  if not exists(select 1 from public.tenants where id = p_tenant and status = 'active') then raise exception 'read_only' using errcode='42501'; end if;
  -- R6 company gate (library enabled), re-applied under the lock.
  cfg := public.site_library_config(p_tenant);
  if not cfg.enabled then raise exception 'library_disabled' using errcode='42501'; end if;
  -- Trial intake gate (disabled by default).
  if tr.tenant_id is null or not tr.intake_enabled then raise exception 'intake_closed' using errcode='42501'; end if;
  -- Genuine trial window — FAIL CLOSED. BOTH trial_started_at and trial_expires_at must be present and
  -- the real wall clock must satisfy start <= wall < end. A missing bound is NOT an unlimited trial: an
  -- absent/null window, a not-yet-reached start, or a reached/passed end all stop NEW issuance here.
  -- The table CHECK still bounds a present window to >start and <=start+72h. Cleanup + ready reads keep
  -- running regardless; the cron is NOT stopped to end intake.
  if tr.trial_started_at is null or tr.trial_expires_at is null
     or wall < tr.trial_started_at or wall >= tr.trial_expires_at then
    raise exception 'intake_closed' using errcode='42501';
  end if;
  if not exists(select 1 from public.sites s where s.tenant_id = p_tenant and s.id = sid and s.deleted_at is null) then raise exception 'site_forbidden' using errcode='42501'; end if;
  -- Document visibility / deletion, judged against the freshly re-read role.
  if d.id is null or d.deleted_at is not null then raise exception 'forbidden' using errcode='42501'; end if;
  if d.visibility = 'admin' and r not in ('owner','office') then raise exception 'forbidden' using errcode='42501'; end if;
  if f.id is null then raise exception 'forbidden' using errcode='42501'; end if;
  -- Re-check exact same owner + server-derived path under the lock. No client path/owner/timestamp.
  expected := p_tenant::text || '/' || sid::text || '/' || did::text || '/' || fid::text;
  if f.created_by <> u or f.object_path <> expected then raise exception 'forbidden' using errcode='42501'; end if;
  if f.status in ('canceled','reaping') then raise exception 'reservation_canceled' using errcode='40001'; end if;
  if f.status <> 'pending' then raise exception 'reservation_unavailable' using errcode='40001'; end if;
  -- Trial cap: LIFETIME DISTINCT ISSUANCE, counted from the immutable first_issued_at ledger (NOT
  -- signed_until, which R6 commit nulls — that let >cap sequential uploads evade the cap). Re-confirming
  -- the SAME already-issued file (first_issued_at already set) neither adds to the count nor fails at a
  -- full cap while the trial is open; only a genuinely NEW issuance is capped.
  select count(*) into issued from public.site_file_versions
    where tenant_id = p_tenant and first_issued_at is not null and id <> f.id;
  if f.first_issued_at is null and issued >= tr.max_reservations then raise exception 'trial_full' using errcode='42501'; end if;
  -- Stamp the issuance ledger ONCE (coalesce => never overwritten, never cleared later by cancel/
  -- cleanup/commit) and record the deadline off the post-lock WALL clock: wall + 2h (token lifetime)
  -- + 5min trial grace, never shortening an existing one. Guarded on status='pending' so a concurrent
  -- reaper claim is not lost. Using wall (not now()) keeps the deadline from being based on a stale
  -- start-of-tx instant when locks were contended.
  update public.site_file_versions
     set first_issued_at = coalesce(first_issued_at, wall),
         signed_until    = greatest(coalesce(signed_until, wall), wall + interval '2 hours 5 minutes')
   where id = f.id and created_by = u and status = 'pending';
  if not found then raise exception 'reservation_unavailable' using errcode='40001'; end if;
  return jsonb_build_object('result','ok','file_id', f.id);
end $function$


-- site_library_rpc(p_tenant uuid, p_action text, p_input jsonb)
CREATE OR REPLACE FUNCTION public.site_library_rpc(p_tenant uuid, p_action text, p_input jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  u uuid := auth.uid(); r text; adm boolean; d public.site_documents%rowtype;
  f public.site_file_versions%rowtype; sid uuid; did uuid; fid uuid;
  result jsonb; ext text; bytes bigint; digest text; nm text; v integer;
  cfg public.site_library_settings; reason text; live_pending integer; used bigint;
begin
  if u is null then raise exception 'auth_required' using errcode='42501'; end if;
  select m.role::text into r from public.tenant_memberships m
    where m.tenant_id=p_tenant and m.user_id=u and m.status='active';
  if r is null or r not in ('owner','office','foreman','worker') then
    raise exception 'forbidden' using errcode='42501'; end if;
  if not public.site_library_can_read(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
  if p_action not in ('context','list','authorize_download') and not exists(select 1 from public.tenants where id=p_tenant and status='active') then raise exception 'read_only' using errcode='42501'; end if;
  adm := r in ('owner','office');
  cfg := public.site_library_config(p_tenant);
  -- context (person, site addresses, settings) is always available: maps and the own-schedule
  -- filter do not depend on the document store being enabled.
  if p_action='context' then
    return jsonb_build_object('result','ok','user_id',u,'tenant_id',p_tenant,'admin',adm,
      'library_enabled',cfg.enabled,
      'worker_ids',coalesce((select jsonb_agg(w.id) from public.workers w
        where w.tenant_id=p_tenant and w.user_id=u and w.deleted_at is null and w.status='active'),'[]'::jsonb),
      'sites',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'address',s.address))
        from public.sites s where s.tenant_id=p_tenant and s.deleted_at is null),'[]'::jsonb));
  end if;
  -- Everything below (list/store/fetch/edit) is withheld until the company is enabled.
  if not cfg.enabled then raise exception 'library_disabled' using errcode='42501'; end if;
  sid := (p_input->>'site_id')::uuid;
  if sid is null or not exists(select 1 from public.sites s where s.tenant_id=p_tenant and s.id=sid and s.deleted_at is null) then
    raise exception 'site_forbidden' using errcode='42501'; end if;
  if p_action='list' then
    v := coalesce((p_input->>'offset')::integer,0);
    if v<0 then raise exception 'invalid_offset'; end if;
    select coalesce(jsonb_agg(x),'[]'::jsonb) into result from (
      select dd.*,coalesce((select jsonb_agg(jsonb_build_object('id',ff.id,'original_name',ff.original_name,
        'size_bytes',ff.size_bytes,'sha256',ff.sha256,'mime',ff.mime,'created_at',ff.created_at,
        'captured_on',ff.captured_on) order by ff.created_at desc,ff.id)
        from public.site_file_versions ff where ff.document_id=dd.id and ff.tenant_id=p_tenant and ff.status='ready'),'[]'::jsonb) versions
      from public.site_documents dd where dd.tenant_id=p_tenant and dd.site_id=sid
        and (dd.visibility='team' or adm) and ((p_input->>'trash')::boolean is true)=(dd.deleted_at is not null)
        and exists(select 1 from public.site_file_versions ff where ff.document_id=dd.id and ff.status='ready')
      order by dd.updated_at desc,dd.id limit 100 offset v
    ) x;
    return jsonb_build_object('result','ok','documents',result,'admin',adm,'limit',100,'offset',v);
  end if;
  did := (p_input->>'document_id')::uuid;
  if did is null then raise exception 'document_required'; end if;
  -- Lock order for every file/document-mutating action, applied consistently so the reaper and the
  -- RPC cannot invert: (1) per-tenant advisory xact lock, then (2) the document row (FOR UPDATE),
  -- then (3) the specific file-version row (FOR UPDATE, taken at each read of `f` below). The cleanup
  -- reaper (site_library_claim_reapable) takes ONLY file-version row locks, with FOR UPDATE SKIP
  -- LOCKED, and never waits on a lock; therefore it can never sit in a wait cycle with this RPC, so
  -- this ordering introduces no lock inversion / deadlock between finalize and cleanup.
  -- Serializes quota reservation / state transitions across one company's documents.
  perform pg_advisory_xact_lock(hashtextextended(p_tenant::text,813));
  select * into d from public.site_documents where id=did and tenant_id=p_tenant and site_id=sid for update;
  if p_action='prepare' then
    fid := (p_input->>'file_id')::uuid; nm := btrim(p_input->>'name');
    bytes := (p_input->>'size_bytes')::bigint; digest := p_input->>'sha256';
    ext := lower(substring(nm from '\.([^.]+)$'));
    if fid is null or nm is null or length(nm) not between 1 and 240 or bytes is null or bytes not between 1 and 26214400
      or digest is null or digest !~ '^[0-9a-f]{64}$' or ext is null or ext not in ('pdf','jpg','jpeg','png','heic','heif','xlsx','docx','xls','doc','dwg','dxf') then
      raise exception 'invalid_file'; end if;
    if d.id is null then
      if p_input->>'category' not in ('drawing','photo','document') or p_input->>'visibility' not in ('team','admin') then raise exception 'invalid_metadata'; end if;
      if not adm and p_input->>'visibility'='admin' then raise exception 'forbidden' using errcode='42501'; end if;
      insert into public.site_documents(id,tenant_id,site_id,title,category,visibility,created_by)
        values(did,p_tenant,sid,nm,p_input->>'category',p_input->>'visibility',u) returning * into d;
    end if;
    if d.deleted_at is not null or (d.visibility='admin' and not adm) then raise exception 'forbidden' using errcode='42501'; end if;
    -- Lock the existing row (if any) so the resend/idempotency check sees its current status, not a
    -- stale copy a concurrent reaper may already be tombstoning.
    select * into f from public.site_file_versions where id=fid for update;
    if f.id is not null then
      -- Same receipt resend (same owner/company/document/content). A canceled/reaping receipt is
      -- not reusable; the client must take a new file_id.
      if f.tenant_id<>p_tenant or f.document_id<>did or f.created_by<>u or f.sha256<>digest or f.size_bytes<>bytes or f.original_name<>nm then raise exception 'request_conflict'; end if;
      if f.status in ('canceled','reaping') then raise exception 'reservation_canceled'; end if;
      return jsonb_build_object('result','ok','file',to_jsonb(f));
    end if;
    -- Cap the owner's live (pending/canceled) reservations so a few interruptions cannot occupy
    -- the whole company quota.
    select count(*) into live_pending from public.site_file_versions
      where tenant_id=p_tenant and created_by=u and status in ('pending','canceled');
    if live_pending>=cfg.max_pending_per_user then raise exception 'too_many_pending'; end if;
    -- Quota counts PHYSICAL presence: ready at real size, every not-yet-deleted reservation at the
    -- bucket ceiling. Time does not free quota; only the verified reap (which deletes the Storage
    -- object first) removes a reservation from this sum.
    select coalesce(sum(case when status='ready' then size_bytes else 26214400 end),0) into used
      from public.site_file_versions where tenant_id=p_tenant and status in ('ready','pending','canceled','reaping');
    if used+26214400>cfg.company_quota_bytes then raise exception 'quota_exceeded'; end if;
    insert into public.site_file_versions(id,tenant_id,document_id,original_name,object_path,mime,size_bytes,sha256,created_by,captured_on,base_version,reserved_until)
      values(fid,p_tenant,did,nm,p_tenant||'/'||sid||'/'||did||'/'||fid,'application/octet-stream',bytes,digest,u,
        nullif(p_input->>'captured_on','')::date,d.version,now()+cfg.reservation_ttl) returning * into f;
    return jsonb_build_object('result','ok','file',to_jsonb(f));
  end if;
  if d.id is null or (d.visibility='admin' and not adm) then raise exception 'forbidden' using errcode='42501'; end if;
  if p_action in ('authorize_upload','authorize_download','commit','cancel') then
    fid := (p_input->>'file_id')::uuid;
    -- Take the file-version row lock BEFORE examining status. Under READ COMMITTED a FOR UPDATE that
    -- blocks on a concurrent cleanup claim re-reads the latest committed row once that claim commits,
    -- so every eligibility test below runs on the current locked state (a committed 'reaping' claim is
    -- seen as 'reaping'), closing the read-status-then-blind-update-by-id race with the reaper.
    select * into f from public.site_file_versions where id=fid and tenant_id=p_tenant and document_id=d.id for update;
    if f.id is null or d.deleted_at is not null then raise exception 'forbidden' using errcode='42501'; end if;
    if p_action='authorize_download' and f.status='ready' then return jsonb_build_object('result','ok','file',to_jsonb(f)); end if;
    -- Re-sign: only a still-pending reservation owned by the caller (status just read under the row
    -- lock above, so a claimed 'reaping' row cannot be re-signed). Record the new URL deadline; the
    -- reaper uses it only as scheduling input. NOTE: this is a DB-side deadline, not a revocation of
    -- the token nor a guarantee against an in-flight PUT at Storage (open external blocker, see below).
    -- The status='pending' guard on the update keeps it indivisible with the locked check.
    if p_action='authorize_upload' and f.created_by=u and f.status='pending' then
      update public.site_file_versions set signed_until=greatest(coalesce(signed_until,now()),now()+interval '2 hours')
        where id=f.id and status='pending' returning * into f;
      if not found then raise exception 'reservation_unavailable' using errcode='40001'; end if;
      return jsonb_build_object('result','ok','file',to_jsonb(f));
    end if;
    -- Owner cancel: tombstone to 'canceled'. Quota is NOT returned yet (an issued URL may still
    -- write); the reaper returns it after confirmed Storage deletion.
    if p_action='cancel' and f.created_by=u then
      if f.status='ready' then return jsonb_build_object('result','ok','status','ready'); end if;
      -- Guarded pending->canceled on the locked row; if a concurrent reaper already claimed it the
      -- guard matches nothing and we refuse rather than resurrecting the tombstone.
      if f.status='pending' then
        update public.site_file_versions set status='canceled',canceled_at=now() where id=f.id and status='pending';
        if not found then raise exception 'reservation_unavailable' using errcode='40001'; end if;
      end if;
      return jsonb_build_object('result','ok','status','canceled');
    end if;
    -- Only a server-verified, still-pending original can be finalized, under the caller's live session.
    if p_action='commit' and f.verified_at is not null and f.created_by=u and f.status in ('pending','ready') then
      if f.status='ready' then
        return jsonb_build_object('result','ok','current',d.current_file_id=f.id,
          'reason',case when d.current_file_id=f.id then 'adopted' else 'superseded' end);
      end if;
      -- Guarded pending->ready on the row we hold locked. The status='pending' predicate makes the
      -- transition indivisible with the check at line above: if a cleanup claim committed 'reaping'
      -- while we waited for the lock, this matches 0 rows and we fail visibly instead of overwriting
      -- the tombstone (the reproduced S-04 race). The document is NOT adopted in that case.
      update public.site_file_versions set status='ready',reserved_until=null,signed_until=null
        where id=f.id and status='pending';
      if not found then raise exception 'reservation_unavailable' using errcode='40001'; end if;
      if d.current_file_id is null or (adm and d.version=f.base_version) then
        update public.site_documents set current_file_id=f.id,version=version+1,updated_at=now() where id=d.id;
        return jsonb_build_object('result','ok','current',true,'reason','adopted');
      end if;
      -- current:false reasons kept distinct: an admin saving onto a stale base_version is
      -- 'superseded' (a newer adopted version already exists); a worker's new version is
      -- 'pending_admin'. The saved original is never lost (kept 'ready' in history).
      reason := case when adm then 'superseded' else 'pending_admin' end;
      update public.site_documents set version=version+1,updated_at=now() where id=d.id;
      return jsonb_build_object('result','ok','current',false,'reason',reason);
    end if;
    raise exception 'forbidden' using errcode='42501';
  end if;
  if not adm and (d.created_by<>u or p_action not in ('rename','trash')) then raise exception 'forbidden' using errcode='42501'; end if;
  if (p_input->>'version')::integer is distinct from d.version then return jsonb_build_object('result','conflict'); end if;
  if p_action='rename' then
    nm:=btrim(p_input->>'title'); if nm is null or length(nm) not between 1 and 240 then raise exception 'invalid_title'; end if;
    update public.site_documents set title=nm,version=version+1,updated_at=now() where id=d.id;
  elsif p_action='trash' then
    update public.site_documents set deleted_at=now(),version=version+1,updated_at=now() where id=d.id;
  elsif p_action='restore' then
    update public.site_documents set deleted_at=null,version=version+1,updated_at=now() where id=d.id;
  elsif p_action='current' and d.deleted_at is null then
    fid := (p_input->>'file_id')::uuid;
    if not exists(select 1 from public.site_file_versions where id=fid and document_id=d.id and tenant_id=p_tenant and status='ready') then raise exception 'invalid_version'; end if;
    update public.site_documents set current_file_id=fid,version=version+1,updated_at=now() where id=d.id;
  else raise exception 'invalid_action'; end if;
  return jsonb_build_object('result','ok');
end $function$


-- site_span_list(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.site_span_list(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ -- 期限の確かめ（今の時刻）を呼ぶため volatile
begin
  if p_tenant is null or not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  return jsonb_build_object('result', 'ok', 'fetched_at', now(), 'spans', coalesce((select jsonb_agg(jsonb_build_object('site_id', x.site_id, 'start', x.s, 'end', x.e, 'count', x.n) order by x.site_id)
    from (select sc.site_id, min(sc.start_date) s, max(sc.end_date) e, count(*) n from public.schedules sc where sc.tenant_id = p_tenant and sc.deleted_at is null and sc.site_id is not null group by sc.site_id) x), '[]'::jsonb));
end $function$


-- trade_master_hide(p_tenant uuid, p_id uuid, p_base_version integer, p_hidden boolean)
CREATE OR REPLACE FUNCTION public.trade_master_hide(p_tenant uuid, p_id uuid, p_base_version integer, p_hidden boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_trade_master;
begin
  if p_tenant is null or p_id is null or p_base_version is null or p_hidden is null then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not (public.can_write_business(p_tenant) and public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  perform pg_advisory_xact_lock(hashtext('app_trade_id:' || p_tenant::text), hashtext(p_id::text));
  perform public.app_report_hold_member(p_tenant); -- 鍵の後: 本人の所属の行を保持（既存 report_submit と同じ）
  if not (public.can_write_business(p_tenant) and public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  select * into cur from public.app_trade_master where tenant_id = p_tenant and id = p_id for update;
  if cur.id is null then return jsonb_build_object('result', 'not_found'); end if;
  if cur.version <> p_base_version then return jsonb_build_object('result', 'conflict', 'current', public.app_trade_json(cur, true)); end if;
  update public.app_trade_master set hidden = p_hidden, version = cur.version + 1, updated_by = auth.uid(), updated_at = now() where tenant_id = p_tenant and id = p_id;
  select * into cur from public.app_trade_master where tenant_id = p_tenant and id = p_id;
  return jsonb_build_object('result', 'saved', 'item', public.app_trade_json(cur, true));
end $function$


-- trade_master_list(p_tenant uuid, p_include_hidden boolean)
CREATE OR REPLACE FUNCTION public.trade_master_list(p_tenant uuid, p_include_hidden boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ -- 期限の確かめ（今の時刻）を呼ぶため volatile
declare money boolean;
begin
  if p_tenant is null or not public.can_view_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  money := public.can_view_money(p_tenant);
  return jsonb_build_object('result', 'ok', 'money_visible', money, 'items', coalesce((
    select jsonb_agg(public.app_trade_json(t, money) order by t.category, t.name, t.id) from public.app_trade_master t
     where t.tenant_id = p_tenant and (not t.hidden or (coalesce(p_include_hidden, false) and money and public.can_write_business(p_tenant)))), '[]'::jsonb));
end $function$


-- trade_master_save(p_tenant uuid, p_id uuid, p_base_version integer, p_item jsonb)
CREATE OR REPLACE FUNCTION public.trade_master_save(p_tenant uuid, p_id uuid, p_base_version integer, p_item jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare cur public.app_trade_master; v_name text; v_cat text; v_unit text; v_price numeric; k text;
begin
  if p_tenant is null or p_id is null or p_item is null or jsonb_typeof(p_item) <> 'object' then return jsonb_build_object('result', 'invalid', 'reason', 'ids'); end if;
  if not (public.can_write_business(p_tenant) and public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if;
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  for k in select jsonb_object_keys(p_item) loop
    if k not in ('category', 'name', 'unit', 'unit_price') then return jsonb_build_object('result', 'invalid', 'reason', 'key:' || k); end if;
  end loop;
  v_name := btrim(coalesce(p_item ->> 'name', '')); v_cat := btrim(coalesce(p_item ->> 'category', '')); v_unit := btrim(coalesce(p_item ->> 'unit', ''));
  if char_length(v_name) not between 1 and 100 or char_length(v_cat) > 60 or char_length(v_unit) > 20 then return jsonb_build_object('result', 'invalid', 'reason', 'text'); end if;
  if p_item ? 'unit_price' and jsonb_typeof(p_item -> 'unit_price') not in ('number', 'null') then return jsonb_build_object('result', 'invalid', 'reason', 'unit_price'); end if;
  v_price := case when jsonb_typeof(p_item -> 'unit_price') = 'number' then (p_item ->> 'unit_price')::numeric else null end;
  if v_price is not null and (v_price < 0 or v_price >= 1e12 or v_price <> round(v_price, 2)) then return jsonb_build_object('result', 'invalid', 'reason', 'unit_price'); end if;
  perform pg_advisory_xact_lock(hashtext('app_trade:' || p_tenant::text), hashtext(lower(v_cat) || '|' || lower(v_name)));
  perform pg_advisory_xact_lock(hashtext('app_trade_id:' || p_tenant::text), hashtext(p_id::text));
  perform public.app_report_hold_member(p_tenant); -- 鍵の後: 本人の所属の行を保持（既存 report_submit と同じ）
  if not (public.can_write_business(p_tenant) and public.can_view_money(p_tenant)) then return jsonb_build_object('result', 'forbidden'); end if; -- 鍵の後にもう一度
  if not public.app_report_session_fresh() then return jsonb_build_object('result', 'forbidden', 'reason', 'expired'); end if; -- 30 日の期限（既存 report_submit と同じ）
  select * into cur from public.app_trade_master where tenant_id = p_tenant and id = p_id for update;
  if exists (select 1 from public.app_trade_master t where t.tenant_id = p_tenant and t.id <> p_id and t.category = v_cat and lower(btrim(t.name)) = lower(v_name)) then
    return jsonb_build_object('result', 'duplicate');
  end if;
  if p_base_version is null then
    if cur.id is not null then return jsonb_build_object('result', 'exists', 'current', public.app_trade_json(cur, true)); end if;
    insert into public.app_trade_master (tenant_id, id, category, name, unit, unit_price, updated_by) values (p_tenant, p_id, v_cat, v_name, v_unit, v_price, auth.uid());
  else
    if cur.id is null then return jsonb_build_object('result', 'not_found'); end if;
    if cur.version <> p_base_version then return jsonb_build_object('result', 'conflict', 'current', public.app_trade_json(cur, true)); end if;
    update public.app_trade_master set category = v_cat, name = v_name, unit = v_unit,
      unit_price = case when p_item ? 'unit_price' then v_price else unit_price end, -- 送らなかった単価は元のまま
      version = cur.version + 1, updated_by = auth.uid(), updated_at = now() where tenant_id = p_tenant and id = p_id;
  end if;
  select * into cur from public.app_trade_master where tenant_id = p_tenant and id = p_id;
  return jsonb_build_object('result', 'saved', 'item', public.app_trade_json(cur, true));
end $function$


-- ukerunja_import_dupes(p_tenant uuid)
CREATE OR REPLACE FUNCTION public.ukerunja_import_dupes(p_tenant uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if auth.uid() is null or not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  return jsonb_build_object('result', 'ok', 'dupes', coalesce((
    select jsonb_agg(jsonb_build_object('source_id', m.sid, 'count', m.n) order by m.sid)
    from (select lower((regexp_match(s.content, '\[ukerunja:([0-9a-fA-F-]{36})\]'))[1]) as sid, count(*) as n
          from public.schedules s where s.tenant_id = p_tenant and s.deleted_at is null and s.content ~ '\[ukerunja:[0-9a-fA-F-]{36}\]'
          group by 1 having count(*) > 1) m), '[]'::jsonb));
end $function$


