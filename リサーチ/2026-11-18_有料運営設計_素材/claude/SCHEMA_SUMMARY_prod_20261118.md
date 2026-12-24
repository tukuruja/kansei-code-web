# 本番 DB の現状（読み取りだけ・2026-11-18・秘密なし）— Codex X-01 の問い 1 への回答材料
- public の表 67 本すべて RLS 有効。ポリシーが 1 本以上ある表は 19 本（business_partners, catalog_items, cost_plan_lines, daily_report_lines, daily_reports, estimate_lines, estimates, invites, migration_issues, partner_contacts, schedule_resources, schedules, site_contract_items, site_pipeline, sites, tenant_memberships, tenants, worker_private, workers）。残り 48 本（app_* 系・schedule_legacy_* 系・login_codes 等）はポリシー 0 ＝ anon/authenticated からは一切読めず、service_role の Edge 関数か security definer 関数経由だけ。
- 役割 enum member_role: owner, office, foreman, worker, subcontractor, client_viewer（6 種。ブリーフの 3 種は簡略で Codex の指摘どおり）。
- public の関数は 216 本（security definer 174 本）。authenticated から実行できる security definer の RPC は 88 本（app_report_*, app_receipt_*, app_ledger_*, app_join_* など）。課金の利用権（entitlements）確認はこの security definer 関数群と Edge 関数の双方へ入れる必要がある。
- Edge 関数（本番に存在する名前、2026-11-14 時点の控え）: accept-invite, create-invite, deactivate-member, email-login, geo-route, join-invite, kotae-chat, kotae-telemetry, line-daily, login-code, reactivate-member, receipt, receipt-cleanup, site-library, voice-minutes（15 本）。
- Supabase Auth: MFA の factor_type に totp/webauthn/phone/recovery_code（基盤は対応）。利用はしていない。
- 課金・購読・監査ログに当たる表は無い（subscriptions/plans/invoices/entitlements/audit_events のいずれも不在）。
- 書き込み経路: Web/アプリ → PostgREST（RLS 表 20 本）／RPC（security definer）／Edge 関数。Watch は iOS 本体経由。契約停止時はこの 3 経路すべてで利用権を確認する設計が必要。
