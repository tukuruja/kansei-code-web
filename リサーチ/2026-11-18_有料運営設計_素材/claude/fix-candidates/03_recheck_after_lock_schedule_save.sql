-- 製品修正候補 #3（2026-11-20・再送試験 r4 ケース 9 で実行確認）
-- 状態: 手元の候補のみ。本番・手元 DB どちらにも未適用。適用には本人の承認＋Codex 検証が要る。
-- 問題: schedule_save は can_write_business を 1 回（ロック前）しか判定しない。別の保存が同じ予定の鍵を持っている間に
--       所属を inactive にされた（または会社停止・セッション失効）利用者の保存が、鍵が空いた後に通る（手元で 200/saved と行の変化を確認）。
--       report_save・master_save・estimate_save・receipt_* は鍵の後にもう一度判定している。
-- 方針: schedule_lock の直後に can_write_business を再判定する 1 行を足す（他の判定順・応答は変えない）。
-- 同型の抜け（静的走査 LOCK_RECHECK_SCAN_20261120.md・ロック後に再認可が無く書込がある RPC 9 本）: schedule_save のほか
--   invite_revoke / member_reactivate / member_set_name / member_set_role / pipeline_delete / pipeline_save / schedule_delete / site_library_rpc。
--   これらは本候補の対象外（Codex の検証後に同じ 1 行を足す候補 #3b として別に扱う）。
-- 試験（適用後・手元）: tests/replay-check.cjs ケース 9 が forbidden・行不変になること、全体試験 r11 の判定が変わらないこと。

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
  -- 修正候補 #3: ロック待ちの間に所属・会社・セッションの状態が変わっていないか、鍵の後でもう一度判定する（report_save・master_save と同じ流儀）
  if not public.can_write_business(p_tenant) then return jsonb_build_object('result', 'forbidden'); end if;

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
end $function$;
