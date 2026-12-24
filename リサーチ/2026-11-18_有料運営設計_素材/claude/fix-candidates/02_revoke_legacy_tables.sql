-- 強化候補 #2（2026-11-19・r2: Codex X-07「不合格」4 点を反映）
-- 状態: 手元の候補のみ。本番・手元 DB どちらにも未適用。適用には本人の承認＋Codex 検証が要る。
-- 目的: 旧世代 19 表に残る authenticated の直接書込権限を取り消し、守りを「RLS 1 枚」から「権限＋RLS」の 2 枚にする。
-- 根拠: evidence_20261119/q3_table_grants.json。19 表の列挙は q3 の 6 権限の和集合と一致（X-07 で確認）。
--       INSERT/DELETE は 18 表（site_pipeline に元から無い）、UPDATE は 17 表（invites・site_pipeline に元から無い）、TRUNCATE/REFERENCES/TRIGGER は 19 表。
-- 正確な言い方: INSERT/UPDATE/DELETE は「書込 policy 0 本＋RLS 有効」で拒否されているが、TRUNCATE/REFERENCES は RLS の対象外（PostgREST に経路が無いだけ）。
-- X-07 の分離指示: (A) 既存 19 表の REVOKE と (B) default ACL は別の変更として扱う。(B) は証拠補完（defaclrole・global 設定・PUBLIC EXECUTE）後に再検証。
-- 前提の未確認（適用前に採取）: definer RPC の所有者（proowner）が authenticated の権限に依存しない通常構成であること／invoker 7 本のうち
--   site_pipeline_site_status(text)・site_pipeline_text_key(text) の本文（X-07 時点で未取得 → rpc_helpers2 に追補予定）／遅延トリガの有無。

-- ===== (A) 既存 19 表の REVOKE（この候補の本体） =====
begin;

revoke insert, update, delete, truncate, references, trigger on table
  public.business_partners, public.catalog_items, public.cost_plan_lines, public.daily_report_lines, public.daily_reports,
  public.estimate_lines, public.estimates, public.invites, public.migration_issues, public.partner_contacts,
  public.schedule_resources, public.schedules, public.site_contract_items, public.site_pipeline, public.sites,
  public.tenant_memberships, public.tenants, public.worker_private, public.workers
from authenticated;
-- 元から無い権限への REVOKE は no-op（site_pipeline の INSERT/UPDATE/DELETE、invites の UPDATE）。

commit;

-- 適用前後の証拠（X-07 の SQL。raw ACL と実効権限で見る。role_table_grants は PUBLIC 経由と MAINTAIN を含まないので使わない）:
--   SELECT c.oid::regclass, c.relowner::regrole, c.relacl, c.relrowsecurity FROM pg_class c WHERE c.relnamespace='public'::regnamespace AND c.relkind IN ('r','p') ORDER BY 1;
--   SELECT c.oid::regclass, r.role, x.privilege_type, has_table_privilege(r.role, c.oid, x.privilege_type)
--     FROM pg_class c CROSS JOIN (VALUES ('anon'),('authenticated')) r(role)
--     CROSS JOIN LATERAL (SELECT DISTINCT privilege_type FROM aclexplode(acldefault('r', c.relowner))) x
--    WHERE c.relnamespace='public'::regnamespace AND c.relkind IN ('r','p') ORDER BY 1,2,3;
--   → authenticated の実効 true は 17 表の SELECT だけになること（列権限 has_any_column_privilege も false）。
-- 戻し方（過剰付与しない・元の表×権限だけ）:
--   grant insert, delete on table <19 表のうち site_pipeline 以外の 18 表> to authenticated;
--   grant update on table <19 表のうち invites・site_pipeline 以外の 17 表> to authenticated;
--   grant truncate, references, trigger on table <19 表> to authenticated;
--   正確には適用前に採取した relacl（grantor・grant option・列権限込み）から復元する。
-- 影響: RPC は SECURITY DEFINER（所有者権限）で動くので無影響の想定（所有者の採取で確認）。SELECT 権限と policy は触らない。
--       登録済みトリガ・FK は消えない。Realtime publication（0 表）・storage・service_role は触らない。

-- ===== (B) default ACL（分離・証拠補完後に別候補として再検証） =====
-- 現状（q2）: public の default ACL に supabase_admin 由来（anon/authenticated/service_role に表 arwdDxtm・関数 X・シーケンス rwU）と postgres 由来（authenticated/service_role に同様）の 2 系統。
-- 未取得（X-07 #1〜#3）: pg_default_acl.defaclrole（作成者ロール）・global（defaclnamespace=0）の設定・新規関数の PUBLIC EXECUTE。
--   schema 別の REVOKE では global の付与を打ち消せない。「supabase_admin 本人しか変えられない」は誤り（そのロールの権限を持つ実行者も変更できる）。
-- 採取 SQL: SELECT d.defaclrole::regrole, coalesce(n.nspname,'GLOBAL'), d.defaclobjtype, d.defaclacl FROM pg_default_acl d LEFT JOIN pg_namespace n ON n.oid=d.defaclnamespace WHERE d.defaclnamespace=0 OR n.nspname='public';
-- 案（証拠が揃ってから）: alter default privileges for role <作成者ロール> in schema public revoke all on tables/sequences from anon, authenticated; revoke execute on functions from anon, authenticated, public;
-- 運用で補う: 新規 DDL のたびに migration 内で明示 REVOKE（default ACL が変えられない系統があるため）。

-- ===== 11-19 追補（X-07 の未確認を本番読み取りで解消・evidence_20261119/q13_x07.json） =====
-- ・所有者: public の表 67 本・SECURITY DEFINER 関数 174 本とも所有者は postgres → definer RPC は authenticated の権限に依存しない（(A) で壊れない）。
-- ・invoker の未取得 2 本 site_pipeline_site_status(text)・site_pipeline_text_key(text) は IMMUTABLE の文字列整形で表に触れない → invoker 7 本すべて無影響が成立。
-- ・遅延（deferrable）トリガ: 0 本。
-- ・default ACL の作成者ロール: supabase_admin（anon/authenticated/service_role に表 arwdDxtm・シーケンス rwU・関数 X）と postgres（authenticated/service_role に同じ。anon は含まない）。global（全 schema）の既定権限は無し＝新規関数への PUBLIC EXECUTE の global 付与は無い。
--   → (B) の正しい文: alter default privileges for role postgres in schema public revoke all on tables from authenticated; … sequences … ; revoke execute on functions from authenticated;
--     supabase_admin 系統は supabase_admin（またはその権限を持つ実行者）で同じ文を for role supabase_admin として実行する必要があり、ダッシュボードの SQL エディタ（postgres 権限）では変えられない可能性 → 本人が Supabase サポートに確認するか、運用（migration 内で明示 REVOKE）で補う。
-- ・auth.uid()/auth.jwt() は Supabase 標準定義（request.jwt.claims の sub）→ 候補 #1 の is_member は SECURITY DEFINER 内でも呼出者本人で評価される。
