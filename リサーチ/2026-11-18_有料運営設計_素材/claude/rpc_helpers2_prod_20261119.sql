-- app_join_allowed(p_tenant uuid, p_user uuid) secdef=true
CREATE OR REPLACE FUNCTION public.app_join_allowed(p_tenant uuid, p_user uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select s.enabled and (s.scope = 'all' or (p_user is not null and exists (select 1 from public.app_join_allow_users u where u.user_id = p_user)
                   and (p_tenant is null or exists (select 1 from public.app_join_allow_tenants t where t.tenant_id = p_tenant)))) from public.app_join_switch s where s.id), false) $function$


-- app_report_request_record(p_tenant uuid, p_request uuid, p_op text, p_id uuid, p_hash text, p_result jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.app_report_request_record(p_tenant uuid, p_request uuid, p_op text, p_id uuid, p_hash text, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_result ->> 'result' in ('saved', 'deleted', 'conflict', 'not_found', 'exists', 'submitted', 'reopened') then
    insert into public.app_report_requests (tenant_id, request_id, user_id, op, report_id, payload_hash, result_kind)
    values (p_tenant, p_request, auth.uid(), p_op, p_id, p_hash, p_result ->> 'result');
  end if;
  return p_result;
end $function$


-- app_report_strip_money_v(v jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.app_report_strip_money_v(v jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
begin
  if jsonb_typeof(v) = 'object' then
    return coalesce((select jsonb_object_agg(k, public.app_report_strip_money_v(x)) from jsonb_each(v) as t(k, x) where not public.app_report_is_money_key(k)), '{}'::jsonb);
  elsif jsonb_typeof(v) = 'array' then
    return coalesce((select jsonb_agg(public.app_report_strip_money_v(e) order by o) from jsonb_array_elements(v) with ordinality as t(e, o)), '[]'::jsonb);
  end if;
  return v;
end $function$


-- app_session_life_pilot_guard() secdef=false
CREATE OR REPLACE FUNCTION public.app_session_life_pilot_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  raise exception 'app_session_life_pilot は追記だけです（更新・削除すると期限切れの試験セッションが延命します）';
end $function$


-- app_session_life_policy(p_user uuid, p_session uuid, p_created timestamp with time zone) secdef=true
CREATE OR REPLACE FUNCTION public.app_session_life_policy(p_user uuid, p_session uuid, p_created timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when exists (select 1 from public.app_session_life_pilot p where p.user_id = p_user and p.session_id = p_session) then 'pilot24' else 'std30' end $function$


-- app_session_within_life() secdef=true
CREATE OR REPLACE FUNCTION public.app_session_within_life()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid; v_sid uuid; v_created timestamptz; v_pol text;
begin
  begin v_uid := auth.uid(); v_sid := nullif(auth.jwt() ->> 'session_id', '')::uuid; exception when others then return false; end;
  if v_uid is null or v_sid is null then return false; end if;
  if not exists (select 1 from public.app_session_life_pilot p where p.user_id = v_uid) then return true; end if; -- 試験の対象でない利用者: 何も変えない（速い経路）
  select s.created_at into v_created from auth.sessions s where s.id = v_sid and s.user_id = v_uid;
  if not found then return false; end if;
  v_pol := public.app_session_life_policy(v_uid, v_sid, v_created);
  if v_pol <> 'pilot24' then return true; end if;
  return clock_timestamp() < v_created + (public.app_session_life_ms(v_pol)::text || ' milliseconds')::interval;
end $function$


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


-- master_log(p_tenant uuid, p_op text, p_kind text, p_id uuid, p_before jsonb, p_after jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.master_log(p_tenant uuid, p_op text, p_kind text, p_id uuid, p_before jsonb, p_after jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.master_change_log (tenant_id, user_id, op, kind, target_id, before, after) values (p_tenant, auth.uid(), p_op, p_kind, p_id, p_before, p_after);
$function$


-- master_request_record(p_tenant uuid, p_request uuid, p_op text, p_kind text, p_id uuid, p_hash text, p_result jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.master_request_record(p_tenant uuid, p_request uuid, p_op text, p_kind text, p_id uuid, p_hash text, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_result ->> 'result' in ('saved', 'hidden', 'unhidden', 'deleted', 'conflict', 'not_found', 'exists', 'in_use') then
    insert into public.master_requests (tenant_id, request_id, user_id, op, kind, target_id, payload_hash, result_kind)
    values (p_tenant, p_request, auth.uid(), p_op, p_kind, p_id, p_hash, p_result ->> 'result');
  end if;
  return p_result;
end $function$


-- schedule_append_only() secdef=false
CREATE OR REPLACE FUNCTION public.schedule_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'UPDATE' and tg_table_name = 'schedule_legacy_notes' and (to_jsonb(new) - 'status') = (to_jsonb(old) - 'status') then return new; end if;
  raise exception '表 % は追記だけです（% はできません）', tg_table_name, tg_op using errcode = '42501';
end $function$


-- schedule_legacy_repair_append_only() secdef=false
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.tenants t where t.id = old.tenant_id) then return old; end if;
  raise exception 'append_only' using errcode = '42501';
end $function$


-- schedule_migration_log_check() secdef=false
CREATE OR REPLACE FUNCTION public.schedule_migration_log_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if new.resource_row_id is not null and not exists (select 1 from public.schedule_resources r where r.tenant_id = new.tenant_id and r.id = new.resource_row_id and r.schedule_id = new.schedule_id) then
    raise exception '移行の記録: 資源の行 % はこの会社のこの予定の行ではありません', new.resource_row_id using errcode = '23503';
  end if;
  return new;
end $function$


-- schedule_notes_json_as(p_tenant uuid, p_id uuid, p_ok boolean) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_notes_json_as(p_tenant uuid, p_id uuid, p_ok boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select jsonb_agg(jsonb_build_object('column', n.source_column, 'status', n.status,
      'note', case when n.status = 'confirmed' or coalesce(p_ok, false) then n.note else null end,
      'restricted', not (n.status = 'confirmed' or coalesce(p_ok, false))) order by n.source_column, n.created_at)
    from public.schedule_legacy_notes n where n.tenant_id = p_tenant and n.schedule_id = p_id), '[]'::jsonb);
$function$


-- schedule_request_record(p_tenant uuid, p_request uuid, p_op text, p_id uuid, p_hash text, p_result jsonb) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_request_record(p_tenant uuid, p_request uuid, p_op text, p_id uuid, p_hash text, p_result jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  -- 正しい入力でサーバーが判断した結果だけ記録する（forbidden・invalid は記録しない＝直して同じ受付番号で送り直せる）
  if p_result ->> 'result' in ('saved', 'deleted', 'conflict', 'not_found', 'exists') then
    insert into public.schedule_requests (tenant_id, request_id, user_id, op, schedule_id, payload_hash, result)
    values (p_tenant, p_request, auth.uid(), p_op, p_id, p_hash, public.schedule_request_strip(p_result) || jsonb_build_object('_notes_allowed', public.schedule_can_view_unclassified(p_tenant)));
  end if;
  return p_result;
end $function$


-- schedule_sync_touch() secdef=true
CREATE OR REPLACE FUNCTION public.schedule_sync_touch()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare ts uuid[];
begin
  if tg_op = 'DELETE' then select array_agg(distinct tenant_id) into ts from old_rows;
  else select array_agg(distinct tenant_id) into ts from new_rows; end if;
  if tg_op = 'UPDATE' then ts := ts || (select array_agg(distinct tenant_id) from old_rows); end if;
  if ts is not null then perform public.schedule_sync_bump(ts); end if;
  return null;
end $function$


-- schedule_sync_touch_tenant() secdef=true
CREATE OR REPLACE FUNCTION public.schedule_sync_touch_tenant()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare ts uuid[];
begin
  select array_agg(distinct id) into ts from new_rows;
  if ts is not null then perform public.schedule_sync_bump(ts); end if;
  return null;
end $function$


-- touch_updated_at() secdef=false
CREATE OR REPLACE FUNCTION public.touch_updated_at()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin new.updated_at := now(); return new; end $function$


-- app_ledger_date_ok(t text) secdef=false
CREATE OR REPLACE FUNCTION public.app_ledger_date_ok(t text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
begin return to_char(t::date, 'YYYY-MM-DD') = t; exception when others then return false; end $function$


-- app_receipt_confirmed_error(c jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.app_receipt_confirmed_error(c jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare it jsonb; d date; q numeric;
begin
  if c is null or jsonb_typeof(c) <> 'object' then return 'confirmed'; end if;
  if (select count(*) from jsonb_object_keys(c)) <> 8 or exists (select 1 from jsonb_object_keys(c) k
      where k not in ('document_type_confirmed', 'checked_against_image', 'merchant', 'date', 'total_yen', 'tax_yen', 'tax_absent', 'items')) then return 'confirmed_keys'; end if;
  if coalesce(jsonb_typeof(c -> 'document_type_confirmed'), '') <> 'string' or c ->> 'document_type_confirmed' <> 'receipt' then return 'document_type_not_confirmed'; end if;
  if coalesce(jsonb_typeof(c -> 'checked_against_image'), '') <> 'boolean' or (c ->> 'checked_against_image')::boolean is not true then return 'not_checked_against_image'; end if;
  if coalesce(jsonb_typeof(c -> 'merchant'), '') <> 'string' or public.app_receipt_clean(c ->> 'merchant') = '' or char_length(c ->> 'merchant') > 200 then return 'merchant_required'; end if;
  if coalesce(jsonb_typeof(c -> 'date'), '') <> 'string' or (c ->> 'date') !~ '^\d{4}-\d{2}-\d{2}$' then return 'date_invalid'; end if;
  begin d := (c ->> 'date')::date; exception when others then return 'date_invalid'; end;
  if to_char(d, 'YYYY-MM-DD') <> c ->> 'date' or extract(year from d) not between 2000 and 2100 then return 'date_invalid'; end if;
  if not public.app_receipt_yen_ok(c -> 'total_yen', false) then return 'total_invalid'; end if;
  if coalesce(jsonb_typeof(c -> 'tax_absent'), '') <> 'boolean' then return 'tax_absent_not_boolean'; end if;
  if (c ->> 'tax_absent')::boolean then
    if coalesce(jsonb_typeof(c -> 'tax_yen'), '') <> 'null' then return 'tax_absent_but_value'; end if;
  else
    if not public.app_receipt_yen_ok(c -> 'tax_yen', false) then return 'tax_invalid'; end if;
    if (c ->> 'tax_yen')::numeric > (c ->> 'total_yen')::numeric then return 'tax_exceeds_total'; end if;
  end if;
  if coalesce(jsonb_typeof(c -> 'items'), '') <> 'array' or jsonb_array_length(c -> 'items') > 200 then return 'items_invalid'; end if;
  for it in select * from jsonb_array_elements(c -> 'items') loop
    if jsonb_typeof(it) <> 'object' or (select count(*) from jsonb_object_keys(it)) <> 5 or exists (select 1 from jsonb_object_keys(it) k
        where k not in ('name', 'quantity', 'unit', 'unit_price_yen', 'amount_yen')) then return 'items_keys'; end if;
    if coalesce(jsonb_typeof(it -> 'name'), '') <> 'string' or public.app_receipt_clean(it ->> 'name') = '' or char_length(it ->> 'name') > 200 then return 'items_name'; end if;
    if jsonb_typeof(it -> 'quantity') <> 'null' then
      if jsonb_typeof(it -> 'quantity') <> 'number' then return 'items_quantity'; end if;
      q := (it ->> 'quantity')::numeric;
      if q <= 0 or q >= 1000000000 then return 'items_quantity'; end if;
    end if;
    if jsonb_typeof(it -> 'unit') not in ('null', 'string') or char_length(coalesce(it ->> 'unit', '')) > 20 then return 'items_unit'; end if;
    if jsonb_typeof(it -> 'unit_price_yen') <> 'null' and not public.app_receipt_yen_ok(it -> 'unit_price_yen', true) then return 'items_unit_price'; end if;
    if jsonb_typeof(it -> 'amount_yen') <> 'null' and not public.app_receipt_yen_ok(it -> 'amount_yen', true) then return 'items_amount'; end if;
  end loop;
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


-- app_receipt_norm(t text) secdef=false
CREATE OR REPLACE FUNCTION public.app_receipt_norm(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select lower(regexp_replace(normalize(coalesce(t, ''), NFKC), '[\s　]+', '', 'g')) $function$


-- app_report_depth_ok(v jsonb, n integer) secdef=false
CREATE OR REPLACE FUNCTION public.app_report_depth_ok(v jsonb, n integer)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
begin
  if jsonb_typeof(v) not in ('object', 'array') then return true; end if;
  if n <= 0 then return false; end if;
  if jsonb_typeof(v) = 'object' then return not exists (select 1 from jsonb_each(v) as t(k, x) where not public.app_report_depth_ok(x, n - 1)); end if;
  return not exists (select 1 from jsonb_array_elements(v) as t(x) where not public.app_report_depth_ok(x, n - 1));
end $function$


-- app_report_is_money_key(k text) secdef=false
CREATE OR REPLACE FUNCTION public.app_report_is_money_key(k text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select k ~* '(price|cost|amount|money|expense|fuel|profit|margin|total|rate|receipt)' or k = 'photos';
$function$


-- app_session_life_ms(p_policy text) secdef=false
CREATE OR REPLACE FUNCTION public.app_session_life_ms(p_policy text)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select case p_policy when 'std30' then 2592000000::bigint else 86400000::bigint end $function$


-- company_share_known_doc(p_version text, p_document_sha256 text) secdef=false
CREATE OR REPLACE FUNCTION public.company_share_known_doc(p_version text, p_document_sha256 text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select (p_version, p_document_sha256) in (
    ('2026-10-09', 'd57b45744c97f9988be31196694bbd50e5ed6b652da5c4856d653a5c067d5aef'),
    ('2026-10-13', '12a0428f62accd5bd1876505934b89d1ee4f4e5c83dc1a5418efc64e123600de'),
    ('2026-10-20', 'f832ae9aff8c26c89f2ac1d51d144fe742e42fc77ef96abf6318ad9462468d99'));
$function$


-- master_fields(p_kind text, p_money boolean) secdef=false
CREATE OR REPLACE FUNCTION public.master_fields(p_kind text, p_money boolean)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case
    when p_kind = 'site' then case when p_money then array['contract_amount','target_margin_rate','shown_expense_rate','welfare_rate'] else array['name','short_name','address','contract_type','status','client_id'] end
    when p_kind = 'worker' then case when p_money then array['daily_rate'] else array['name','schedule_short','gc_short','worker_type','color','status'] end
    when p_kind in ('client','vendor') then case when p_money then array[]::text[] else array['name','short_name','address','color','text_color','active'] end
    when p_kind in ('material','machine','subcontract') then case when p_money then array['unit_price'] else array['name','spec','category','unit','vendor_name','vendor_id','note'] end
    when p_kind = 'vehicle' then case when p_money then array['fuel_price'] else array['name','plate','fuel_efficiency','note'] end
    else array[]::text[] end;
$function$


-- master_is_money_key(k text) secdef=false
CREATE OR REPLACE FUNCTION public.master_is_money_key(k text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select k ~* '(price|cost|amount|money|profit|margin|rate|receipt|daily|wage|salary|pay)'; $function$


-- master_kind_ok(p_kind text) secdef=false
CREATE OR REPLACE FUNCTION public.master_kind_ok(p_kind text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select p_kind = any (array['site','worker','client','vendor','material','machine','subcontract','vehicle']);
$function$


-- master_norm_text(t text) secdef=false
CREATE OR REPLACE FUNCTION public.master_norm_text(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select lower(btrim(regexp_replace(normalize(coalesce(t, ''), NFKC), '[\t\n\u000B\f\r \u0085   ﻿]+', ' ', 'g'), ' ') collate "C")
$function$


-- master_num(p jsonb, k text) secdef=false
CREATE OR REPLACE FUNCTION public.master_num(p jsonb, k text)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select case when jsonb_typeof(p -> k) = 'number' then (p ->> k)::numeric else null end $function$


-- master_table(p_kind text) secdef=false
CREATE OR REPLACE FUNCTION public.master_table(p_kind text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p_kind = 'site' then 'sites' when p_kind = 'worker' then 'workers'
              when p_kind in ('client','vendor') then 'business_partners'
              when p_kind in ('material','machine','subcontract') then 'catalog_items'
              when p_kind = 'vehicle' then 'vehicles' end;
$function$


-- master_txt(p jsonb, k text) secdef=false
CREATE OR REPLACE FUNCTION public.master_txt(p jsonb, k text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select nullif(btrim(p ->> k), '') $function$


-- master_type_sql(p_kind text) secdef=false
CREATE OR REPLACE FUNCTION public.master_type_sql(p_kind text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p_kind in ('client','vendor') then format(' and t.partner_type = %L', p_kind)
              when p_kind in ('material','machine','subcontract') then format(' and t.item_type = %L', p_kind)
              else '' end;
$function$


-- member_role_label(r member_role) secdef=false
CREATE OR REPLACE FUNCTION public.member_role_label(r member_role)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select case when r in ('owner','office') then 'admin' else 'general' end; $function$


-- schedule_is_converted(p_tenant uuid, p_id uuid, p_legacy_source text) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_is_converted(p_tenant uuid, p_id uuid, p_legacy_source text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(p_legacy_source, '') = 'app'
      or exists (select 1 from public.schedule_legacy_origin o where o.tenant_id = p_tenant and o.schedule_id = p_id);
$function$


-- schedule_is_uuid(x jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.schedule_is_uuid(x jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select public.schedule_jt(x) = 'string' and (x #>> '{}') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
$function$


-- schedule_legacy_cell(p_cells jsonb, p_index integer) secdef=false
CREATE OR REPLACE FUNCTION public.schedule_legacy_cell(p_cells jsonb, p_index integer)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p_cells -> p_index is null or jsonb_typeof(p_cells -> p_index) = 'null' then ''
              when jsonb_typeof(p_cells -> p_index) = 'string' then p_cells ->> p_index
              else (p_cells -> p_index)::text end;
$function$


-- schedule_legacy_header_ok(p_header jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.schedule_legacy_header_ok(p_header jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select p_header = '["ID","開始日","終了日","現場ID","作業員","機械","資材","外注","工種","内容","カレンダーID","ステータス"]'::jsonb;
$function$


-- schedule_legacy_parse_resources(p_cells jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.schedule_legacy_parse_resources(p_cells jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  cols text[] := array['作業員', '機械', '資材', '外注', '工種']; types text[] := array['worker', 'machine', 'material', 'subcontract', 'work'];
  i int; t text; v jsonb; it jsonb; ord int; rows jsonb := '[]'; notes jsonb := '[]'; parts text[]; q jsonb; p jsonb; nm jsonb;
begin
  for i in 1 .. 5 loop
    t := btrim(public.schedule_legacy_cell(p_cells, 3 + i), E' \t\r\n');
    ord := 0;
    continue when t = '';
    if left(t, 1) in ('[', '{') then
      begin v := t::jsonb; exception when others then return jsonb_build_object('ok', false, 'why', 'resource_broken_json', 'column', cols[i]); end;
      if jsonb_typeof(v) <> 'array' then return jsonb_build_object('ok', false, 'why', 'resource_unknown', 'column', cols[i]); end if;
      for it in select x from jsonb_array_elements(v) x loop
        if jsonb_typeof(it) <> 'object' then return jsonb_build_object('ok', false, 'why', 'resource_unknown', 'column', cols[i]); end if;
        q := it -> 'qty'; p := it -> 'price';
        if (q is not null and jsonb_typeof(q) not in ('number', 'null') and not (jsonb_typeof(q) = 'string' and (q #>> '{}' = '' or (q #>> '{}') ~ '^\s*-?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?\s*$')))
           or (p is not null and jsonb_typeof(p) not in ('number', 'null') and not (jsonb_typeof(p) = 'string' and (p #>> '{}' = '' or (p #>> '{}') ~ '^\s*-?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?\s*$'))) then
          return jsonb_build_object('ok', false, 'why', 'resource_not_number', 'column', cols[i]);
        end if;
        nm := case when it ? 'name' then it -> 'name' else it -> 'item' end;
        ord := ord + 1;
        rows := rows || jsonb_build_array(jsonb_build_object('type', types[i], 'sort_order', ord,
          'resource_id', nullif(btrim(public.schedule_legacy_cell(jsonb_build_array(it -> 'id'), 0)), ''),
          'name', case when nm is null or jsonb_typeof(nm) = 'null' or public.schedule_legacy_cell(jsonb_build_array(nm), 0) = '' then null else public.schedule_legacy_cell(jsonb_build_array(nm), 0) end,
          'qty', case when q is null or jsonb_typeof(q) = 'null' or q #>> '{}' = '' then null else to_jsonb(btrim(q #>> '{}')::numeric) end,
          'unit', nullif(public.schedule_legacy_cell(jsonb_build_array(it -> 'unit'), 0), ''),
          'price', case when p is null or jsonb_typeof(p) = 'null' or p #>> '{}' = '' then null else to_jsonb(btrim(p #>> '{}')::numeric) end));
      end loop;
    else
      select array_agg(btrim(x)) into parts from unnest(string_to_array(t, ',')) x where btrim(x) <> '';
      if parts is not null and not exists (select 1 from unnest(parts) x where x !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') then
        foreach t in array parts loop
          ord := ord + 1;
          rows := rows || jsonb_build_array(jsonb_build_object('type', types[i], 'sort_order', ord, 'resource_id', t, 'name', null, 'qty', 1, 'unit', null, 'price', null, 'csv', true));
        end loop;
      else
        -- 文章は原文のまま（前後の空白も builder と同じく残す）
        notes := notes || jsonb_build_array(jsonb_build_object('column', cols[i], 'note', public.schedule_legacy_cell(p_cells, 3 + i)));
      end if;
    end if;
  end loop;
  return jsonb_build_object('ok', true, 'rows', rows, 'notes', notes);
end $function$


-- schedule_legacy_repair(p_tenant uuid, p_request uuid, p_item_key text, p_raw jsonb, p_expect jsonb, p_input jsonb) secdef=true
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


-- schedule_legacy_repair_allowed(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair_allowed(p_tenant uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select auth.uid() is not null and public.can_write_business(p_tenant) and public.master_is_admin(p_tenant) and public.schedule_can_view_unclassified(p_tenant);
$function$


-- schedule_legacy_repair_append_only() secdef=false
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.tenants t where t.id = old.tenant_id) then return old; end if;
  raise exception 'append_only' using errcode = '42501';
end $function$


-- schedule_legacy_repair_brief(p_tenant uuid, p_id uuid) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair_brief(p_tenant uuid, p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('id', s.id, 'version', s.version, 'start_date', s.start_date, 'end_date', s.end_date, 'site_id', s.site_id,
    'site_name', st.name, 'content', s.content, 'status', s.status, 'deleted', s.deleted_at is not null,
    'converted', public.schedule_is_converted(s.tenant_id, s.id, s.legacy_source),
    'resource_count', (select count(*) from public.schedule_resources r where r.tenant_id = s.tenant_id and r.schedule_id = s.id),
    'note_count', (select count(*) from public.schedule_legacy_notes n where n.tenant_id = s.tenant_id and n.schedule_id = s.id))
  from public.schedules s left join public.sites st on st.tenant_id = s.tenant_id and st.id = s.site_id
  where s.tenant_id = p_tenant and s.id = p_id;
$function$


-- schedule_legacy_repair_kind_for(p_reason text) secdef=false
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair_kind_for(p_reason text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case p_reason when 'date_end_before_start' then 'convert_existing' when 'sheet_only_no_valid_date' then 'create' when 'site_not_resolved' then 'set_site' else null end;
$function$


-- schedule_legacy_repair_list(p_tenant uuid) secdef=true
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


-- schedule_legacy_repair_state(p_tenant uuid, p_legacy_id text, p_src text) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_legacy_repair_state(p_tenant uuid, p_legacy_id text, p_src text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare o public.schedule_legacy_origin; live int; dead int; other int; sid uuid;
begin
  if p_src is null then return jsonb_build_object('kind', 'ambiguous', 'why', 'legacy_source_unknown'); end if;
  select * into o from public.schedule_legacy_origin where tenant_id = p_tenant and legacy_source = 'sheet' and legacy_id = p_legacy_id;
  select count(*) filter (where s.legacy_source = p_src and s.deleted_at is null), count(*) filter (where s.legacy_source = p_src and s.deleted_at is not null),
         count(*) filter (where s.legacy_source is distinct from p_src),
         (array_agg(s.id) filter (where s.legacy_source = p_src and s.deleted_at is null))[1]
    into live, dead, other, sid
    from public.schedules s where s.tenant_id = p_tenant and s.legacy_id = p_legacy_id;
  if other > 0 then return jsonb_build_object('kind', 'ambiguous', 'why', 'other_source_same_id'); end if;
  if o.schedule_id is not null then
    if live = 1 and dead = 0 and sid = o.schedule_id then return jsonb_build_object('kind', 'set_site', 'schedule_id', sid); end if;
    return jsonb_build_object('kind', 'ambiguous', 'why', 'origin_mismatch');
  end if;
  if exists (select 1 from public.schedule_legacy_origin o2 join public.schedules s2 on s2.tenant_id = o2.tenant_id and s2.id = o2.schedule_id
             where o2.tenant_id = p_tenant and s2.legacy_id = p_legacy_id) then return jsonb_build_object('kind', 'ambiguous', 'why', 'origin_other_source'); end if;
  if live = 0 and dead = 0 then return jsonb_build_object('kind', 'create'); end if;
  if live = 1 and dead = 0 then
    if exists (select 1 from public.schedules s where s.tenant_id = p_tenant and s.id = sid and not public.schedule_is_converted(s.tenant_id, s.id, s.legacy_source)) then
      return jsonb_build_object('kind', 'convert_existing', 'schedule_id', sid);
    end if;
    return jsonb_build_object('kind', 'ambiguous', 'why', 'converted_without_origin');
  end if;
  return jsonb_build_object('kind', 'ambiguous', 'why', case when dead > 0 then 'deleted_schedule' else 'multiple_schedules' end);
end $function$


-- schedule_legacy_review_sha(r schedule_legacy_review) secdef=false
CREATE OR REPLACE FUNCTION public.schedule_legacy_review_sha(r schedule_legacy_review)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select encode(sha256(convert_to(jsonb_build_object('source', r.source, 'row', r.row_number, 'legacy_id', r.legacy_id, 'reason', r.reason,
    'detail', r.detail, 'item_key', r.item_key, 'plan', r.plan_sha256)::text, 'UTF8')), 'hex');
$function$


-- schedule_legacy_sheet_source(p_tenant uuid) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_legacy_sheet_source(p_tenant uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when count(distinct s.legacy_source) = 1 then min(s.legacy_source) else null end
  from public.schedule_legacy_origin o join public.schedules s on s.tenant_id = o.tenant_id and s.id = o.schedule_id
  where o.tenant_id = p_tenant and o.legacy_source = 'sheet' and s.legacy_source is not null and s.legacy_source <> 'app';
$function$


-- schedule_request_strip(r jsonb) secdef=false
CREATE OR REPLACE FUNCTION public.schedule_request_strip(r jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select ((r #- '{schedule,legacy_notes}'::text[]) #- '{current,legacy_notes}'::text[]) - '_notes_allowed'::text;
$function$


-- schedule_sync_bump(p_tenants uuid[]) secdef=true
CREATE OR REPLACE FUNCTION public.schedule_sync_bump(p_tenants uuid[])
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.schedule_sync_rev as r (tenant_id, rev, changed_at)
  select t, 1, now() from (select distinct unnest(p_tenants) as t) x
  where t is not null and exists (select 1 from public.tenants tn where tn.id = x.t)
  on conflict (tenant_id) do update set rev = r.rev + 1, changed_at = now();
$function$


-- (X-07 で未取得だった invoker 2 本・11-19 追補)
CREATE OR REPLACE FUNCTION public.site_pipeline_site_status(p_stage text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case p_stage when 'lead' then 'lead' when 'contracted' then 'contracted' when 'active' then 'active'
    when 'additional' then 'post' when 'corrective' then 'post' when 'inspection' then 'post'
    when 'done' then 'done' when 'lost' then 'lost' else null end;
$function$


-- (X-07 で未取得だった invoker 2 本・11-19 追補)
CREATE OR REPLACE FUNCTION public.site_pipeline_text_key(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$ select lower(regexp_replace(btrim(coalesce(p, '')), '[[:space:]　]+', ' ', 'g')); $function$


