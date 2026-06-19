-- 製品修正候補 #3 r7＋#3b（2026-11-21・Codex X-19 の 2 群を反映）
-- X-19 の反映: (1) pipeline_save: 現場名の検索の待ち後は該当行が無くても無条件に再判定、パイプライン行の INSERT/UPDATE の直後にも RAISE 再判定（現場なし・担当者の外部キー待ちも覆う）
--              (2) member_set_role / member_reactivate / member_set_name: 書込後の再判定を操作固有の条件（owner 限定・office 対象は owner だけ・他人の名前変更の条件）まで広げる
-- 応答の訂正: 書込前の拒否は従来どおり 200/forbidden、書込後に失効を検出した経路だけ 403/42501（API 応答の意図した変更）。鍵順序: member_reactivate は名簿行を所属更新より先に取る（原本と順序が違う）。
-- （r6 までの内容）
-- X-18 の反映: (1) pipeline_save の「現場名から現場 ID を補う」分岐も書込前に FOR UPDATE＋再判定 (2) member_reactivate の名簿待ち後に owner_only も再評価
--              (3) 書込の後（トリガの同期 rev 待ち・セッション失効の後）にもう一度判定し、失効していれば RAISE で全部を取り消す（schedules・site_pipeline・sites・tenant_memberships・workers・invites の各書込の直後。この経路だけ応答が 200/forbidden でなく 403/42501）
--              (4) 資料庫: 会社鍵 813 の後に cfg を再読（confirm_upload と同じ） (5) 資料庫: 文書行の後の再検査は admin 限定だけにし、削除済み文書の扱いは各操作の原条件に任せる（restore を壊さない）
-- （r5 までの内容）: ロック待ちの後の再認可。手元の候補のみ・本番未適用・承認要。
-- X-17 の反映: (1) 資料庫: 文書行・ファイル行の待ちの後に、取り直した役割で文書の visibility='admin'・削除済みを再検査（降格した worker に管理者限定文書を返さない）
--              (2) pipeline_save: 関連現場 sites の行ロックを「パイプライン行を書く前」（現場の存在確認）で取り、そこで再判定（r4 では UPDATE 直前に取っていて、拒否を返しても先行のパイプライン書込が残った＝競合試験 r3 で検出）
--              (3) member_reactivate: workers の UPDATE の前に名簿行を FOR UPDATE で取り、再判定してから更新
-- 変更の型（r5 時点の説明。r6 以降は書込後の RAISE で応答が 403/42501 になる経路と、現場行・名簿行の先行ロックを足したため、応答と鍵の順序は原本と同一ではない＝冒頭の「応答の訂正」・Codex X-19／X-20 を参照。2026-12-05 説明のみ訂正・関数本文は不変）:
--   ・schedule_save: 記録済み結果の返却前／予定の鍵の後／行ロックの後（資材行・同期 rev は同じ予定の鍵で直列化されるので対象外＝根拠: schedule_apply_resources は schedule_lock の中で動く）
--   ・schedule_delete: 同上
--   ・pipeline_save: 会社の鍵の後／行ロックの後／関連現場 sites の行ロックを書込前に取って再判定
--   ・pipeline_delete: 会社の鍵の後／行ロックの後
--   ・member_set_role: 相手行の行ロック後に役割を取り直す
--   ・member_reactivate: 相手行の行ロック後／名簿行の行ロックを取ってから再判定して更新
--   ・member_set_name: 相手行の行ロック後に会員であることを取り直す
--   ・invite_revoke: 招待行の行ロック後に役割を取り直す
--   ・site_library_rpc: 会社の鍵の後／文書行の行ロック後／ファイル行の行ロック後（2 箇所）に役割・閲覧権・会社状態を取り直し、**取り直した役割で文書の admin 限定と削除済みを再検査**（cfg.enabled は会社の鍵 813 の中で設定変更側も直列化される前提＝要確認）
-- 戻し方: 各関数の直前 DDL（適用時に採取）を同じ順で CREATE OR REPLACE。原本 md5: evidence_20261119/local_apply/08_9rpcs_md5_prod_original.txt。
begin;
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
  if prior is not null then
    -- 修正候補 #3: 受付番号の鍵を待った後に所属が変わっていれば、記録済みの結果も返さない
    if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
    return prior;
  end if;
  -- 予定ID単位の排他（まだ行が無い新規でも効く）。順番は「受付番号 → 予定ID」に固定（デッドロックを作らない）。
  -- 別の予定IDどうしは別の鍵なので並行のまま。独立PG試験の指摘（別の受付番号で同じ新規IDを同時に作ると主キー重複の例外）への修正
  perform public.schedule_lock(p_tenant, p_schedule_id);
  -- 修正候補 #3 (予定の鍵の後): 鍵の待ちの後で所属・会社・セッションの状態をもう一度判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;

  -- 先に行をロックしてから検査する（検査に使う今の日付・資材行が、ロックの後で変わらない）
  select * into cur from public.schedules where tenant_id = p_tenant and id = p_schedule_id for update;
  -- 修正候補 #3 (行ロックの後): 鍵の待ちの後で所属・会社・セッションの状態をもう一度判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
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
      -- 修正候補 #3 r6: 書込の後（トリガの同期 rev 待ちの後）にもう一度判定し、失効していれば例外で全部を取り消す
      if not public.can_write_business(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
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
    -- 修正候補 #3 r6: 書込の後（トリガの同期 rev 待ちの後）にもう一度判定し、失効していれば例外で全部を取り消す
    if not public.can_write_business(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
  end if;
  perform public.schedule_apply_resources(p_tenant, p_schedule_id, p_payload);
  return public.schedule_request_record(p_tenant, p_request, 'save', p_schedule_id, h,
    jsonb_build_object('result', 'saved', 'schedule', public.schedule_json(p_tenant, p_schedule_id)));
end $function$;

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
  if prior is not null then
    if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if; -- 修正候補 #3b
    return prior;
  end if;
  perform public.schedule_lock(p_tenant, p_schedule_id); -- 保存と同じ順番（受付番号 → 予定ID）
  -- 修正候補 #3 (予定の鍵の後): 鍵の待ちの後で所属・会社・セッションの状態をもう一度判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  select * into cur from public.schedules where tenant_id = p_tenant and id = p_schedule_id for update;
  -- 修正候補 #3 (行ロックの後): 鍵の待ちの後で所属・会社・セッションの状態をもう一度判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if cur.id is null or cur.deleted_at is not null then
    return public.schedule_request_record(p_tenant, p_request, 'delete', p_schedule_id, h, jsonb_build_object('result', 'not_found'));
  end if;
  if not public.schedule_is_converted(cur.tenant_id, cur.id, cur.legacy_source) then return jsonb_build_object('result', 'invalid', 'reason', 'legacy_unconverted'); end if;
  if cur.version <> p_base_version then
    return public.schedule_request_record(p_tenant, p_request, 'delete', p_schedule_id, h,
      jsonb_build_object('result', 'conflict', 'current', public.schedule_json(p_tenant, p_schedule_id)));
  end if;
  update public.schedules set deleted_at = now(), version = cur.version + 1 where tenant_id = p_tenant and id = p_schedule_id;
  -- 修正候補 #3 r6: 書込の後（トリガの同期 rev 待ちの後）にもう一度判定し、失効していれば例外で全部を取り消す
  if not public.can_write_business(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
  return public.schedule_request_record(p_tenant, p_request, 'delete', p_schedule_id, h,
    jsonb_build_object('result', 'deleted', 'schedule', public.schedule_json(p_tenant, p_schedule_id)));
end $function$;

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
  -- 修正候補 #3 (会社の鍵の後): 鍵の待ちの後で所属・会社・セッションの状態をもう一度判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  select * into prior from public.site_pipeline_requests where tenant_id = p_tenant and request_id = p_request;
  if prior.request_id is not null then
    if prior.body_hash <> h or prior.user_id <> auth.uid() then return jsonb_build_object('result', 'request_reused'); end if;
    return prior.result || jsonb_build_object('items', public.site_pipeline_items(p_tenant), 'replayed', true);
  end if;
  select * into cur from public.site_pipeline where tenant_id = p_tenant and id = p_item_id for update;
  -- 修正候補 #3 (行ロックの後): 鍵の待ちの後で所属・会社・セッションの状態をもう一度判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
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
    select * into s_row from public.sites where tenant_id = p_tenant and id = v_site and deleted_at is null for update; -- 修正候補 #3b r5: 関連現場の行ロックを書込より前に取る（後の UPDATE で待たない）
    -- 修正候補 #3b r5: 行ロックの待ちの後でもう一度判定（まだ何も書いていないので forbidden を返して終われる）
    if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
    if s_row.id is null then return jsonb_build_object('result', 'invalid', 'reason', 'site'); end if;
    if v_site_name = '' then v_site_name := s_row.name; end if;
    if v_client = '' then select coalesce(bp.name, bp.short_name, '') into v_client from public.business_partners bp where bp.tenant_id = p_tenant and bp.id = s_row.client_id; end if;
  elsif v_site_name <> '' then
    select * into s_row from public.sites where tenant_id = p_tenant and deleted_at is null and public.site_pipeline_text_key(name) = public.site_pipeline_text_key(v_site_name) order by created_at limit 1 for update; -- 修正候補 #3b r6: 現場名で補う分岐も書込前に行ロック
    if s_row.id is not null then v_site := s_row.id;
      if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if; -- 修正候補 #3b r6
      if v_client = '' then select coalesce(bp.name, bp.short_name, '') into v_client from public.business_partners bp where bp.tenant_id = p_tenant and bp.id = s_row.client_id; end if;
    end if;
  end if;
  if coalesce(v_site_name, '') = '' then return jsonb_build_object('result', 'invalid', 'reason', 'site_name_required'); end if;
  -- 修正候補 #3b r7: 現場名の検索（行ロックで待ち得る）の後は、該当行が無くても無条件に再判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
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
    -- 修正候補 #3 r7: 書込の後（外部キー・同期 rev の待ちの後）にもう一度判定し、失効していれば例外で全部を取り消す
    if not public.can_write_business(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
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
    -- 修正候補 #3 r7: 書込の後（外部キー・同期 rev の待ちの後）にもう一度判定し、失効していれば例外で全部を取り消す
    if not public.can_write_business(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
  end if;
  -- 結び付いた現場の状態を合わせる（同じトランザクション）
  if v_site is not null then
    update public.sites set status = public.site_pipeline_site_status(v_stage) where tenant_id = p_tenant and id = v_site and status is distinct from public.site_pipeline_site_status(v_stage);
    -- 修正候補 #3 r6: 書込の後（トリガの同期 rev 待ちの後）にもう一度判定し、失効していれば例外で全部を取り消す
    if not public.can_write_business(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
  end if;
  res := jsonb_build_object('result', 'saved', 'item', public.site_pipeline_row_json(nxt), 'auto_assigned', auto);
  insert into public.site_pipeline_requests values (p_tenant, p_request, auth.uid(), 'save', h, res);
  return res || jsonb_build_object('items', public.site_pipeline_items(p_tenant));
end $function$;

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
  -- 修正候補 #3 (会社の鍵の後): 鍵の待ちの後で所属・会社・セッションの状態をもう一度判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  select * into prior from public.site_pipeline_requests where tenant_id = p_tenant and request_id = p_request;
  if prior.request_id is not null then
    if prior.body_hash <> h or prior.user_id <> auth.uid() then return jsonb_build_object('result', 'request_reused'); end if;
    return prior.result || jsonb_build_object('items', public.site_pipeline_items(p_tenant), 'replayed', true);
  end if;
  select * into cur from public.site_pipeline where tenant_id = p_tenant and id = p_item_id for update;
  -- 修正候補 #3 (行ロックの後): 鍵の待ちの後で所属・会社・セッションの状態をもう一度判定する
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;
  if cur.id is null or cur.deleted_at is not null then res := jsonb_build_object('result', 'not_found');
  elsif cur.version <> p_base_version then res := jsonb_build_object('result', 'conflict', 'current', public.site_pipeline_row_json(cur));
  else
    update public.site_pipeline set deleted_at = now(), version = cur.version + 1, updated_by = auth.uid() where tenant_id = p_tenant and id = p_item_id;
    -- 修正候補 #3 r6: 書込の後（トリガの同期 rev 待ちの後）にもう一度判定し、失効していれば例外で全部を取り消す
    if not public.can_write_business(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
    res := jsonb_build_object('result', 'deleted');
  end if;
  insert into public.site_pipeline_requests values (p_tenant, p_request, auth.uid(), 'delete', h, res);
  return res || jsonb_build_object('items', public.site_pipeline_items(p_tenant));
end $function$;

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
  -- 修正候補 #3b: 行ロックの待ちの後で呼出者の役割を取り直す
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then return jsonb_build_object('result', 'forbidden'); end if;
  if target.user_id is null then return jsonb_build_object('result', 'not_found'); end if;
  if target.role = 'owner' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner'); end if;
  if me <> 'owner' and (target.role = 'office' or p_kind = 'admin') then return jsonb_build_object('result', 'forbidden', 'reason', 'owner_only'); end if;
  newrole := case when p_kind = 'admin' then 'office'::public.member_role else 'foreman'::public.member_role end;
  if target.role <> newrole then
    update public.tenant_memberships set role = newrole where tenant_id = p_tenant and user_id = p_user;
    -- 修正候補 #3b r7: 書込の後（同期 rev 待ちの後）に役割を取り直し、操作固有の条件（owner 限定）まで再評価。失効・降格なら例外で全部を取り消す
    me := public.member_caller_role(p_tenant);
    if me is null or me not in ('owner','office') or (me <> 'owner' and (target.role = 'office' or p_kind = 'admin')) then raise exception 'forbidden' using errcode='42501'; end if;
  end if;
  return jsonb_build_object('result', 'ok', 'role', newrole, 'kind', public.member_role_label(newrole));
end $function$;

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
  -- 修正候補 #3b: 行ロックの待ちの後で呼出者の役割を取り直す
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then return jsonb_build_object('result', 'forbidden'); end if;
  if target.user_id is null then return jsonb_build_object('result', 'not_found'); end if;
  if target.role = 'owner' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner'); end if;
  if target.role = 'office' and me <> 'owner' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner_only'); end if;
  if target.status = 'active' then
    -- r2（Codex 点検 SE05）: 所属は戻っているがログインの停止を解けなかった時のやり直し。DB は変えず、Edge が停止の解除だけをもう一度行う
    return jsonb_build_object('result', 'ok', 'already_active', true, 'role', target.role, 'kind', public.member_role_label(target.role));
  end if;
  if target.status <> 'inactive' then return jsonb_build_object('result', 'invalid', 'reason', 'not_inactive'); end if;
  -- 修正候補 #3b r4: 相手の名簿行（待ち得る点）を先に取り、もう一度役割を取り直してから更新する
  perform 1 from public.workers w where w.tenant_id = p_tenant and w.user_id = p_user for update;
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then return jsonb_build_object('result', 'forbidden'); end if;
  if target.role = 'office' and me <> 'owner' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner_only'); end if; -- 修正候補 #3b r6: 待ち後に owner_only も再評価
  update public.tenant_memberships set status = 'active', deactivated_at = null where tenant_id = p_tenant and user_id = p_user;
  update public.workers set status = 'active' where tenant_id = p_tenant and user_id = p_user and status = 'inactive' and deleted_at is null;
  -- 修正候補 #3b r7: 書込の後（同期 rev 待ちの後）に役割を取り直し、office 対象は owner だけ、まで再評価。失効・降格なら例外で全部を取り消す
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') or (target.role = 'office' and me <> 'owner') then raise exception 'forbidden' using errcode='42501'; end if;
  return jsonb_build_object('result', 'ok', 'role', target.role, 'kind', public.member_role_label(target.role));
end $function$;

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
  -- 修正候補 #3b: 行ロックの待ちの後で呼出者の役割を取り直す
  me := public.member_caller_role(p_tenant);
  if me is null then return jsonb_build_object('result', 'forbidden'); end if;
  if target.user_id is null then return jsonb_build_object('result', 'not_found'); end if;
  if p_user <> auth.uid() and not (me = 'owner' or (me = 'office' and target.role not in ('owner','office'))) then return jsonb_build_object('result', 'forbidden'); end if;
  update public.tenant_memberships set display_name = n where tenant_id = p_tenant and user_id = p_user;
  -- 修正候補 #3b r7: 書込の後に役割を取り直し、他人の名前を変える条件まで再評価。失効・降格なら例外で取り消す
  me := public.member_caller_role(p_tenant);
  if me is null or (p_user <> auth.uid() and not (me = 'owner' or (me = 'office' and target.role not in ('owner','office')))) then raise exception 'forbidden' using errcode='42501'; end if;
  return jsonb_build_object('result', 'ok');
end $function$;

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
  -- 修正候補 #3b: 行ロックの待ちの後で呼出者の役割を取り直す
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then return jsonb_build_object('result', 'forbidden'); end if;
  if inv.id is null or inv.used_at is not null then return jsonb_build_object('result', 'not_found'); end if;
  if me <> 'owner' and inv.role = 'office' then return jsonb_build_object('result', 'forbidden', 'reason', 'owner_only'); end if;
  update public.invites set revoked_at = coalesce(revoked_at, now()) where id = p_invite;
  -- 修正候補 #3b r6: 書込の後（同期 rev 待ちの後）にもう一度役割を取り直し、失効していれば例外で全部を取り消す
  me := public.member_caller_role(p_tenant);
  if me is null or me not in ('owner','office') then raise exception 'forbidden' using errcode='42501'; end if;
  return jsonb_build_object('result', 'ok');
end $function$;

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
  -- 修正候補 #3b r6: 会社鍵の待ちの後に設定を再読（待ち中の無効化を見逃さない。confirm_upload と同じ）
  cfg := public.site_library_config(p_tenant);
  if not cfg.enabled then raise exception 'library_disabled' using errcode='42501'; end if;
  -- 修正候補 #3b: 鍵の待ちの後で役割・閲覧権・会社状態を取り直す（会社 active の条件は原仕様どおり context/list/authorize_download 以外にだけ）
  select m.role::text into r from public.tenant_memberships m where m.tenant_id=p_tenant and m.user_id=u and m.status='active';
  if r is null or r not in ('owner','office','foreman','worker') then raise exception 'forbidden' using errcode='42501'; end if;
  if not public.site_library_can_read(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
  if p_action not in ('context','list','authorize_download') and not exists(select 1 from public.tenants where id=p_tenant and status='active') then raise exception 'read_only' using errcode='42501'; end if;
  adm := r in ('owner','office');
  select * into d from public.site_documents where id=did and tenant_id=p_tenant and site_id=sid for update;
  -- 修正候補 #3b: 鍵の待ちの後で役割・閲覧権・会社状態を取り直す（会社 active の条件は原仕様どおり context/list/authorize_download 以外にだけ）
  select m.role::text into r from public.tenant_memberships m where m.tenant_id=p_tenant and m.user_id=u and m.status='active';
  if r is null or r not in ('owner','office','foreman','worker') then raise exception 'forbidden' using errcode='42501'; end if;
  if not public.site_library_can_read(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
  if p_action not in ('context','list','authorize_download') and not exists(select 1 from public.tenants where id=p_tenant and status='active') then raise exception 'read_only' using errcode='42501'; end if;
  adm := r in ('owner','office');
  -- 修正候補 #3b r6: 取り直した役割で文書の公開範囲（admin 限定）を再検査する（削除済みの扱いは各操作の原条件＝restore は owner/office が可）
  if d.id is not null and d.visibility='admin' and not adm then raise exception 'forbidden' using errcode='42501'; end if;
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
    -- 修正候補 #3b: 鍵の待ちの後で役割・閲覧権・会社状態を取り直す（会社 active の条件は原仕様どおり context/list/authorize_download 以外にだけ）
    select m.role::text into r from public.tenant_memberships m where m.tenant_id=p_tenant and m.user_id=u and m.status='active';
    if r is null or r not in ('owner','office','foreman','worker') then raise exception 'forbidden' using errcode='42501'; end if;
    if not public.site_library_can_read(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
    if p_action not in ('context','list','authorize_download') and not exists(select 1 from public.tenants where id=p_tenant and status='active') then raise exception 'read_only' using errcode='42501'; end if;
    adm := r in ('owner','office');
    -- 修正候補 #3b r4: 取り直した役割で文書の公開範囲（admin 限定）と削除済みを再検査する
    if d.id is not null and (d.deleted_at is not null or (d.visibility='admin' and not adm)) then raise exception 'forbidden' using errcode='42501'; end if;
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
    -- 修正候補 #3b: 鍵の待ちの後で役割・閲覧権・会社状態を取り直す（会社 active の条件は原仕様どおり context/list/authorize_download 以外にだけ）
    select m.role::text into r from public.tenant_memberships m where m.tenant_id=p_tenant and m.user_id=u and m.status='active';
    if r is null or r not in ('owner','office','foreman','worker') then raise exception 'forbidden' using errcode='42501'; end if;
    if not public.site_library_can_read(p_tenant) then raise exception 'forbidden' using errcode='42501'; end if;
    if p_action not in ('context','list','authorize_download') and not exists(select 1 from public.tenants where id=p_tenant and status='active') then raise exception 'read_only' using errcode='42501'; end if;
    adm := r in ('owner','office');
    -- 修正候補 #3b r4: 取り直した役割で文書の公開範囲（admin 限定）と削除済みを再検査する
    if d.id is not null and (d.deleted_at is not null or (d.visibility='admin' and not adm)) then raise exception 'forbidden' using errcode='42501'; end if;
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
end $function$;
commit;
