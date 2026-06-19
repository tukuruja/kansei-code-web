【指示ID YOTEI-OPS-20261118 / X-07 / 製品修正候補 #1・#2 の静的検証 / 呼出スキル ai-coordinator 2026-10-13-v1】
あなたは Codex。本人が「手元で実装→Codex 検証まで」を承認した 2 本の修正候補 SQL を静的に検証する。製品コードは編集しない。本番・手元の DB にも接続しない。日本語。先頭に候補ごとの判定（合格／条件付き／不合格）。
## 読むもの（/Users/akimoto/Projects/kansei-code-web/リサーチ/2026-11-18_有料運営設計_素材/claude/ 配下）
- fix-candidates/01_receipt_expire_guard.sql（領収書 expire に is_member ガードを足す）
- fix-candidates/02_revoke_legacy_tables.sql（旧世代 19 表の authenticated 書込権限の REVOKE＋default ACL）
- rpc_defs_prod_20261118.sql（receipt_list 1622・receipt_reserve 1672・receipt_upload_target 1759・receipt_withdraw 1803 と、app_receipt_expire(_one) を呼ぶ全箇所）
- rpc_helpers_prod_20261118.sql（is_member・app_receipt_gate_base・app_receipt_gate・app_receipt_expire・app_receipt_expire_one・app_receipt_lock_ctx・app_receipt_hold_member）
- rpc_helpers2_prod_20261119.sql（追補 50 本）
- evidence_20261119/q3_table_grants.json・q7_policies.json・q2_schema_grants.json（REVOKE の根拠データ）
- answers/CODEX_X-06_受入r3.md（自分の前回指摘。領収書の先行 UPDATE が最優先）
## 点検
1. #1: is_member(p_tenant) を WHERE に足すだけで、X-06 で指摘した「JWT=A・p_tenant=B で B の期限切れ行が failed になる」経路が閉じるか。is_member の定義（本人 × 所属 × active）は expire の文脈（SECURITY DEFINER・search_path ''・auth.uid()）で正しく評価されるか。自社の呼出しで挙動が変わらないか（特に app_receipt_gate_base が「session_alive ∧ can_write_business ∧ セッション」を見るため、read_only 会員や失効セッションの自社呼出しで expire が従来どおり動くか／動かなくなるか）。expire_one の呼出元で p_receipt が他社 ID のケースはどうなるか。
2. #1 の代替（各 RPC で gate を expire の前へ移す）と比べた優劣。gate が pending 状態を参照している箇所があるか本文で確認。
3. #2: 19 表の列挙が q3 と一致するか。REVOKE 後に壊れる経路が無いか（RPC は definer なので無影響の想定。invoker 7 本・トリガ・PostgREST の SELECT policy・Realtime・storage への影響）。`alter default privileges for role postgres` の付与者が q2 の default_acl と合うか（supabase_admin 由来のものは残る、の記述は正しいか）。
4. 両候補の適用順・戻し方・適用前後に取るべき証拠（SQL）を各 5 行以内で。
5. 手元 DB（Docker 復旧後）で流す試験ケースを候補ごとに最大 6 件（JWT の会社・p_tenant・期待する結果・確認する行）。
