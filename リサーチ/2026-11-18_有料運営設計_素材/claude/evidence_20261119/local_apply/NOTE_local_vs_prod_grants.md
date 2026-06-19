# 注意: 手元 dev-schema と本番の表権限の差（2026-11-20）
- 本番（q3_table_grants.json）: authenticated の表権限は旧世代 19 表だけ（SELECT 17・INSERT/DELETE 18・UPDATE 17・TRUNCATE/REFERENCES/TRIGGER 19）。app_* など 48 表には authenticated の権限なし。anon は 0。
- 手元（02_relacl_before.txt）: **85 表すべてに authenticated=arwdDxtm（全権）**、anon にも同様。dev-schema を流した時の既定権限（default ACL）がそのまま残っているため。
- したがって手元では、候補 #2(A) の REVOKE 後も 19 表以外（app_* 等 66 表）に authenticated の書込権限が残り、PostgREST 直接書込はそれらの表では RLS（policy 0 本）だけで止まっている。本番ではそれらの表に権限そのものが無い。
- 影響: 全体試験 r4 の「PostgREST 直接 PATCH/DELETE」は sites・schedules・workers・app_reports の 4 表だけを対象にしており、本番で権限が無い表の挙動（権限拒否 42501）は手元では再現しない。RPC 198 呼出の判定には影響しない（RPC は SECURITY DEFINER）。
- 本番適用の判断材料としては、手元の「退行なし」は RPC 経由の挙動についてのみ有効。権限面の退行なしは本番の読み取り（適用後の has_table_privilege）で確認する。
