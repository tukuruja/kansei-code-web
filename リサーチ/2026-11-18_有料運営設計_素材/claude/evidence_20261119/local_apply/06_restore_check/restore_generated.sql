-- 候補 #2(A) の復旧 SQL（evidence_20261119/local_apply/06_restore_check/1_relacl_before_A.txt から生成・2026-11-19T18:21:40.833Z）
-- 元の ACL にあった authenticated の書込系権限だけを戻す。SELECT は触らない。
begin;
grant insert, update, delete, truncate, references, trigger on table public.business_partners to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.catalog_items to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.cost_plan_lines to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.daily_report_lines to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.daily_reports to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.estimate_lines to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.estimates to authenticated; -- grantor postgres
grant insert, delete, truncate, references, trigger on table public.invites to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.migration_issues to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.partner_contacts to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.schedule_resources to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.schedules to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.site_contract_items to authenticated; -- grantor postgres
grant truncate, references, trigger on table public.site_pipeline to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.sites to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.tenant_memberships to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.tenants to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.worker_private to authenticated; -- grantor postgres
grant insert, update, delete, truncate, references, trigger on table public.workers to authenticated; -- grantor postgres
commit;
-- 19 文。適用後に relacl を再採取して元と一致することを確認する。