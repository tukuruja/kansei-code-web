-- 製品修正候補 #1（2026-11-19・Codex X-06 の最優先指摘）
-- 状態: 手元の候補のみ。本番・手元 DB どちらにも未適用。適用には本人の承認＋別担当（Codex）の検証が要る。
-- 問題: receipt_list / receipt_reserve / receipt_upload_target / receipt_withdraw が
--       app_receipt_lock_ctx(p_tenant) → app_receipt_expire(p_tenant) → app_receipt_gate(p_tenant) の順で動き、
--       expire の UPDATE は tenant_id = p_tenant（呼出者が指定した会社）だけで束縛される。
--       → JWT=A の利用者が p_tenant=B を渡すと、B の期限切れ pending_upload 行を failed に更新できる（本文で確認。実行試験は未）。
-- 方針: 呼出順は変えず、expire 自身に public.is_member(p_tenant) を足す。会員でなければ 0 行更新で終わり、その後の gate が forbidden を返す（応答は今と同じ）。
-- is_member の実定義（rpc_helpers_prod_20261118.sql:305・Codex X-07 で訂正）: session_alive() ∧ 本人の active 所属 ∧ 会社が active/read_only ∧ (owner/office なら session_verified)。
-- 影響（X-07 の表）: gate を通過できる正常な自社呼出しは不変（can_write_business=true なら is_member=true）。
--   変わるのは「従来は拒否応答なのに先行更新が走っていた自社呼出し」の一部: 所属停止・会社停止・owner/office 未検証・auth.sessions 行なし → 更新しなくなる。
--   残る先行更新: read_only 会社・30 日/not_after 超過（session 行は残存）・同意未済 → 従来どおり自社の期限切れ行が failed になる（他社には触れない）。
--   「全拒否応答で更新ゼロ」を保証する修正ではない。同社の他人の期限切れ行を更新してから本人条件で not_found になる既存挙動も残る。
-- 代替案（X-07）: 各 RPC で lock_ctx → gate → expire → gate 再確認 の順にする。gate/gate_base は app_receipts を参照しないので順序変更は可能。
--   ただし 4 本の編集で拒否時の挙動が広く変わる。今回は helper 1 箇所に防御を集中する本案を採り、順序変更は後の変更枠の候補にとどめる。
-- 適用前の証拠（X-07）: 2 関数＋is_member/gate/gate_base/session_alive/session_verified/app_session_within_life と auth.uid()/auth.jwt() の定義・所有者・ACL を採取し、app_receipts/app_receipt_requests の行を前後で比較する。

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

-- 試験（適用後・手元で）: JWT=A, p_tenant=B で receipt_list を呼ぶ → B の pending_upload（expires_at 過去）の行が変わらないこと。
--                      JWT=B で同じ呼出し → B の行が failed に変わること（従来どおり）。
-- 注意: is_member の定義（rpc_helpers_prod_20261118.sql）が将来「利用権（entitlement）」を含むようになっても、この関数はそのまま効く。
