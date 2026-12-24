/** 実施順 2 — 会社間分離の実行試験 r3（手元の試験環境だけ。本番・製品ソースは触らない）
 * Codex X-05 #4〜#6 を反映:
 *  - RPC ごとの「有効 payload」と「成功期待値」を CASES に定義（主要な書込 RPC）。定義が無い RPC は共通 payload で呼び、結果は「未検証(generic)」として数える（合格に数えない）
 *  - 成功対照（JWT=A, p_tenant=A, 対象=A）は result:'ok' 等の明示的な成功だけを成功とみなす。必須対照（MUST_CONTROL）が成功しなければ非 0 終了
 *  - 判定を 成功／認可拒否／入力不正／故障／未検証／漏えい に分離。入力不正・未検証・故障・漏えい・必須対照不成立のどれか 1 件でも非 0 終了
 *  - A/B 別マーカー、応答の全文保存、主キー（id または tenant_id）に応じた取得、取得失敗は中断、ケース単位で対象行＋関連行の前後比較
 *  - fixture は RPC が使う表（app_reports 等）に作る。存在しない表は中断
 * 使い方: node xtenant-check.cjs → out/xtenant-result.json / .md。終了コード 0=全件拒否・変化なし・必須対照成功、1=要確認あり、2=未検証や対照不成立あり
 */
'use strict';
const { spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const TRIAL = '/Users/akimoto/yotei-local-trial-20261114';
const DBC = 'supabase_db_yotei-local-trial-20261114';
const HERE = __dirname; const OUT = path.join(HERE, 'out'); fs.mkdirSync(OUT, { recursive: true });
const RPC_LIST = fs.readFileSync(path.join(HERE, '..', 'rpc_auth_secdef_95.txt'), 'utf8').split('\n').map(s => s.trim()).filter(Boolean);
const RUN = Date.now().toString(36);
const MARK_A = '【試験】xtA-' + RUN, MARK_B = '【試験】xtB-' + RUN;
// 必須対照: これらは同社操作が成功しないと会社分離の試験として成立しない
const MUST_CONTROL = ['site_library_confirm_upload', 'receipt_commit', 'receipt_view_target', 'receipt_ocr_gate', 'receipt_consent_status', 'company_share_status_v2', 'join_code_check', 'join_request_create', 'join_request_decide', 'member_link_worker', 'member_unlink_worker', 'member_reactivate', 'report_delete', 'report_submit', 'report_approve', 'report_reopen', 'report_link_receipt', 'report_receipt_list', 'report_approval_list', 'schedule_delete', 'schedule_catalog_search', 'ledger_bank_save', 'ledger_settings_save', 'ledger_save', 'trade_master_save', 'master_same_names', 'receipt_list', 'receipt_cancel', 'estimate_delete', 'invite_revoke', 'pipeline_delete', 'master_hide', 'master_usage_counts', 'trade_master_hide', 'receipt_reserve', 'receipt_upload_target', 'receipt_withdraw', 'site_library_rpc', 'schedule_save_imported', 'member_set_role', 'member_set_name', 'deactivate_member', 'join_request_cancel', 'report_unapprove', 'report_unlink_receipt', 'schedule_list', 'schedule_save', 'report_list', 'report_save', 'master_list', 'master_save', 'members_list', 'member_workers', 'estimate_list', 'estimate_save', 'cost_sheet_list', 'cost_sheet_save', 'pipeline_list', 'pipeline_save', 'site_span_list', 'is_member', 'has_role', 'can_view_business', 'can_write_business'];
// 本人向け（会社引数なし）: 他社 ID を渡す試験の対象外。対照だけ取る
const SELF_ONLY = ['join_request_mine', 'join_code_check', 'kotae_session_retention_status', 'session_alive', 'session_verified', 'app_report_session_fresh', 'join_request_create', 'join_request_cancel'];

function loadEnv() {
  const r = spawnSync('bash', ['-lc', `cd ${TRIAL} && supabase status -o env`], { encoding: 'utf8' }); const env = {};
  for (const line of (r.stdout || '').split('\n')) { const m = line.match(/^([A-Z0-9_]+)=(.*)$/); if (m) { let v = m[2].trim(); if (/^".*"$/.test(v) || /^'.*'$/.test(v)) v = v.slice(1, -1); env[m[1]] = v; } }
  if (!env.ANON_KEY || !env.SERVICE_ROLE_KEY || !env.API_URL) throw new Error('supabase status env incomplete'); return env;
}
function sql(q) {
  const r = spawnSync('psql', ['postgresql://postgres:postgres@127.0.0.1:54322/postgres', '-v', 'ON_ERROR_STOP=1', '-q', '-t', '-A'], { input: q.endsWith(';') ? q : q + ';', encoding: 'utf8', maxBuffer: 50 * 1024 * 1024 });
  const out = (r.stdout || '') + (r.stderr || ''); if (r.status !== 0 || /^ERROR:/m.test(out)) throw new Error('sql fail: ' + out.slice(0, 400) + '\nQ=' + q.slice(0, 200)); return (r.stdout || '').trim();
}
function sqlTry(q) { try { return sql(q); } catch { return null; } }
async function http(method, url, { headers = {}, body } = {}) {
  const r = await fetch(url, { method, headers: { 'Content-Type': 'application/json', ...headers }, body: body == null ? undefined : JSON.stringify(body), signal: AbortSignal.timeout(60000) });
  const text = await r.text(); let json = null; try { json = text ? JSON.parse(text) : null; } catch { json = { raw: text }; } return { status: r.status, json, text };
}
async function createUser(env, email, password) {
  const r = await http('POST', `${env.API_URL}/auth/v1/admin/users`, { headers: { apikey: env.SERVICE_ROLE_KEY, Authorization: `Bearer ${env.SERVICE_ROLE_KEY}` }, body: { email, password, email_confirm: true } });
  if (r.status === 200 || r.status === 201) return r.json.id; const q = sqlTry(`select id from auth.users where email='${email}' limit 1`); if (q) return q; throw new Error('createUser fail ' + r.status + ' ' + r.text.slice(0, 200));
}
async function login(env, email, password) { const r = await http('POST', `${env.API_URL}/auth/v1/token?grant_type=password`, { headers: { apikey: env.ANON_KEY }, body: { email, password } }); if (r.status !== 200) throw new Error('login fail ' + r.status); return r.json; }
function tableExists(t) { return !!sqlTry(`select 1 from information_schema.tables where table_schema='public' and table_name='${t}'`); }
function insertMin(table, tenant, mark, extra) {
  if (!tableExists(table)) throw new Error('fixture table missing: ' + table);
  const cols = JSON.parse(sql(`select coalesce(json_agg(json_build_object('c',column_name,'n',is_nullable,'d',column_default,'t',data_type) order by ordinal_position),'[]') from information_schema.columns where table_schema='public' and table_name='${table}'`));
  const id = crypto.randomUUID(); const vals = { id, tenant_id: tenant, ...extra };
  for (const c of cols) { if (vals[c.c] !== undefined || c.n !== 'NO' || c.d) continue; if (c.t.includes('uuid')) vals[c.c] = crypto.randomUUID(); else if (c.t.includes('char') || c.t === 'text') vals[c.c] = mark; else if (c.t.includes('int') || c.t.includes('numeric')) vals[c.c] = 0; else if (c.t === 'date') vals[c.c] = '2026-11-01'; else if (c.t.includes('timestamp')) vals[c.c] = '2026-11-01T00:00:00Z'; else if (c.t === 'boolean') vals[c.c] = false; else if (c.t.includes('json')) vals[c.c] = {}; }
  if (cols.some(c => c.c === 'name') && vals.name === undefined) vals.name = mark;
  const keys = Object.keys(vals).filter(k => cols.some(c => c.c === k));
  const lit = v => typeof v === 'object' ? `'${JSON.stringify(v).replace(/'/g, "''")}'::jsonb` : (typeof v === 'number' || typeof v === 'boolean') ? String(v) : `'${String(v).replace(/'/g, "''")}'`;
  const r = sql(`insert into public.${table} (${keys.join(',')}) values (${keys.map(k => lit(vals[k])).join(',')}) returning id`);
  if (!r) throw new Error('fixture insert failed: ' + table); return r;
}
function tenantTables() { return sql(`select string_agg(table_name, ',') from information_schema.columns where table_schema='public' and column_name='tenant_id'`).split(','); }
function snapshot(tenant) { // 全表の行を主キー順に並べた md5 を 1 クエリで取る（取得できなければ中断）
  const tabs = tenantTables(); const parts = tabs.map(t => `select '${t}' as t, md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by to_jsonb(x)::text), '')) as h from public.${t} x where x.tenant_id='${tenant}'`);
  const v = sqlTry(`select json_object_agg(t, h) from (${parts.join(' union all ')}) s`); if (v === null || v === '') throw new Error('snapshot failed for tenant ' + tenant);
  return JSON.parse(v);
}
// RPC ごとの有効 payload（fx: その会社の fixture）
const CASES = {
  schedule_save: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_schedule_id: crypto.randomUUID(), p_base_version: null, p_payload: { site_id: fx.site, start_date: '2026-11-03', end_date: '2026-11-03', content: fx.mark, resource_changes: [{ op: 'add', type: 'worker', resolved_id: fx.worker, name: fx.mark }] } }),
  report_save: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_report_id: crypto.randomUUID(), p_base_version: null, p_payload: { schedule_id: fx.schedule, occ_date: '2026-11-03', site_id: fx.site, doc: { note: fx.mark } } }),
  estimate_save: (fx, t) => ({ p_tenant: t, p_id: crypto.randomUUID(), p_base_version: null, p_payload: { type: 'strategy', status: 'draft', title: fx.mark, site_id: fx.site } }),
  cost_sheet_save: (fx, t) => ({ p_tenant: t, p_site: fx.site, p_base_version: null, p_payload: { rows: [] } }),
  master_save: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_kind: 'site', p_id: fx.site, p_base_version: 1, p_item: { name: fx.mark + '-site' } }),
  master_list: (fx, t) => ({ p_tenant: t, p_kind: 'site', p_query: null, p_limit: 50, p_after_name: null, p_after_id: null, p_include_hidden: false }),
  schedule_list: (fx, t) => ({ p_tenant: t, p_from: '2026-10-01', p_to: '2026-12-31' }),
  report_list: (fx, t) => ({ p_tenant: t, p_from: '2026-10-01', p_to: '2026-12-31' }),
  receipt_list: (fx, t) => ({ p_tenant: t, p_from: '2026-11-01', p_to: '2026-11-30', p_schedule: null }),
  receipt_cancel: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_receipt: fx.receipt2 }), receipt_commit: (fx, t) => ({ p_tenant: t, p_receipt: fx.receipt3 }), receipt_view_target: (fx, t) => ({ p_tenant: t, p_receipt: fx.receipt }),
  estimate_delete: (fx, t) => ({ p_tenant: t, p_id: fx.estimate, p_base_version: 1 }), invite_revoke: (fx, t) => ({ p_tenant: t, p_invite: fx.invite }), pipeline_delete: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_item_id: fx.pipeline, p_base_version: 1 }),
  master_delete: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_kind: 'site', p_id: fx.site3, p_base_version: 1 }),
  master_hide: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_kind: 'site', p_id: fx.site2, p_base_version: 1, p_hide: true }), master_usage_counts: (fx, t) => ({ p_tenant: t, p_kind: 'site', p_id: fx.site }), trade_master_hide: (fx, t) => ({ p_tenant: t, p_id: fx.trade, p_base_version: 1, p_hidden: true }), join_request_decide: (fx, t) => ({ p_id: fx.joinreq, p_approve: false, p_role: 'worker' }),
  members_list: (fx, t) => ({ p_tenant: t }), member_workers: (fx, t) => ({ p_tenant: t }), site_span_list: (fx, t) => ({ p_tenant: t }),
  estimate_list: (fx, t) => ({ p_tenant: t }), cost_sheet_list: (fx, t) => ({ p_tenant: t }), pipeline_list: (fx, t) => ({ p_tenant: t }),
  receipt_reserve: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_payload: { schedule_id: fx.schedule, occ_date: '2026-11-05', file: { mime: 'image/jpeg', size_bytes: 1234, sha256: crypto.createHash('sha256').update(fx.mark + t + RUN).digest('hex') }, confirmed: { document_type_confirmed: 'receipt', checked_against_image: true, merchant: fx.mark + '-rsv', date: '2026-11-06', total_yen: 4321, tax_yen: null, tax_absent: true, items: [] }, category: 'expense' } }),
  receipt_upload_target: (fx, t) => ({ p_tenant: t, p_receipt: fx.receipt }),
  receipt_withdraw: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_receipt: fx.receipt }),
  site_library_rpc: (fx, t) => ({ p_tenant: t, p_action: 'list', p_input: { site_id: fx.site } }),
  site_library_confirm_upload: (fx, t) => ({ p_tenant: t, p_input: { site_id: fx.site, document_id: fx.any, file_id: fx.any } }),
  schedule_save_imported: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_schedule_id: crypto.randomUUID(), p_base_version: null, p_payload: { site_id: fx.site, start_date: '2026-11-03', end_date: '2026-11-03', content: '[ukerunja:' + fx.any + '] ' + fx.mark }, p_app: 'ukerunja', p_source: fx.any }),
  member_set_role: (fx, t) => ({ p_tenant: t, p_user: fx.member, p_kind: 'general' }),
  member_set_name: (fx, t) => ({ p_tenant: t, p_user: fx.member, p_name: fx.mark + '-n' }),
  deactivate_member: (fx, t) => ({ p_tenant: t, p_user: fx.member }),
  join_request_cancel: (fx, t) => ({ p_id: fx.joinreq }),
  report_unapprove: (fx, t) => ({ p_tenant: t, p_report_id: fx.report, p_version: 1, p_reason: fx.mark }),
  report_unlink_receipt: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_report_id: fx.report, p_receipt_id: fx.receipt }),
  site_library_confirm_upload: (fx, t) => ({ p_tenant: t, p_input: { site_id: fx.site, document_id: fx.doc, file_id: fx.file } }),
  receipt_commit: (fx, t) => ({ p_tenant: t, p_receipt: fx.receipt4 }), receipt_view_target: (fx, t) => ({ p_tenant: t, p_receipt: fx.receipt5 }),
  receipt_ocr_gate: (fx, t) => ({ p_tenant: t, p_schedule: fx.schedule, p_occ_date: '2026-11-05' }),
  receipt_consent_accept: (fx, t) => ({ p_tenant: t, p_version: '2026-11-19', p_document_sha256: crypto.createHash('sha256').update('xt-' + RUN).digest('hex'), p_surface: 'web' }),
  receipt_consent_status: (fx, t) => ({ p_tenant: t, p_version: '2026-11-19' }),
  company_share_accept: (fx, t) => ({ p_tenant: t, p_version: '2026-10-20', p_document_sha256: 'f832ae9aff8c26c89f2ac1d51d144fe742e42fc77ef96abf6318ad9462468d99', p_app_version: '【試験】' }),
  company_share_status_v2: (fx, t) => ({ p_tenant: t, p_version: '2026-10-20' }),
  join_code_check: (fx, t) => ({ p_code: fx.code }), join_request_create: (fx, t) => ({ p_code: fx.code, p_note: fx.mark, p_confirmed_name: fx.mark, p_disclosure_version: '2026-10-20' }),
  join_request_decide: (fx, t) => ({ p_id: fx.joinreq2, p_approve: false, p_role: 'worker' }),
  member_link_worker: (fx, t) => ({ p_tenant: t, p_user: fx.member2, p_worker: fx.worker2 }), member_unlink_worker: (fx, t) => ({ p_tenant: t, p_user: fx.memberUser }), member_reactivate: (fx, t) => ({ p_tenant: t, p_user: fx.member3 }),
  report_delete: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_report_id: fx.report2, p_base_version: 1 }), report_submit: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_report_id: fx.report3, p_base_version: 1 }),
  report_approve: (fx, t) => ({ p_tenant: t, p_report_id: fx.report4, p_version: 1, p_note: fx.mark }), report_reopen: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_report_id: fx.report4, p_base_version: 1 }),
  report_link_receipt: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_report_id: fx.report4, p_receipt_id: fx.receipt5 }), report_receipt_list: (fx, t) => ({ p_tenant: t, p_report_id: fx.report4 }),
  report_approval_list: (fx, t) => ({ p_tenant: t, p_from: '2026-11-01', p_to: '2026-11-30' }),
  schedule_delete: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_schedule_id: fx.schedule2, p_base_version: 1 }),
  schedule_catalog_search: (fx, t) => ({ p_tenant: t, p_type: 'material', p_query: null, p_limit: 20, p_after_name: null, p_after_id: null }),
  ledger_bank_save: (fx, t) => ({ p_tenant: t, p_base_version: null, p_payload: { sites: {} } }), ledger_settings_save: (fx, t) => ({ p_tenant: t, p_base_version: null, p_payload: { company: { name: fx.mark } } }),
  ledger_save: (fx, t) => ({ p_tenant: t, p_site: fx.site, p_base_version: null, p_juchu: { status: 'candidate', note: fx.mark }, p_dekidaka: null }),
  trade_master_save: (fx, t) => ({ p_tenant: t, p_id: crypto.randomUUID(), p_base_version: null, p_item: { name: fx.mark + '-tm', category: 'x', unit: '式', unit_price: 100 } }),
  master_same_names: (fx, t) => ({ p_tenant: t, p_kind: 'material', p_items: [{ name: fx.mark }] }),
  is_member: (fx, t) => ({ t }), can_view_business: (fx, t) => ({ t }), can_write_business: (fx, t) => ({ t }), has_role: (fx, t) => ({ t, roles: ['owner'] }),
  pipeline_save: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_item_id: crypto.randomUUID(), p_base_version: null, p_item: { stage: 'lead', site_id: fx.site, site_name: fx.mark, estimate_id: 'EST-' + fx.mark } }),
};
function genericArgs(sig, fx, t) { const m = sig.match(/^([a-z0-9_]+)\((.*)\)$/i); const fn = m[1]; const args = m[2].trim() ? m[2].split(',').map(a => { const p = a.trim().split(/\s+/); return { name: p[0], type: p.slice(1).join(' ') }; }) : []; const body = {};
  for (const a of args) { const n = a.name.toLowerCase(); let v = null;
    if (a.type === 'uuid') v = /tenant|^t$/.test(n) ? t : /receipt/.test(n) ? fx.receipt : /invite/.test(n) ? fx.invite : /item/.test(n) ? fx.pipeline : /user/.test(n) ? (fn.startsWith('member_') || fn === 'deactivate_member' ? fx.member : fx.user) : /worker/.test(n) ? fx.worker : /schedule/.test(n) ? fx.schedule : /report/.test(n) ? fx.report : /site/.test(n) ? fx.site : /request/.test(n) ? crypto.randomUUID() : n === 'p_id' ? (fn.startsWith('master_') ? fx.site : fn.startsWith('estimate_') ? fx.estimate : fn.startsWith('trade_master_') ? fx.trade : fn.startsWith('join_request_') ? fx.joinreq : fx.any) : fx.any;
    else if (a.type === 'text') v = /code/.test(n) ? 'ABCDEF' : /kind/.test(n) ? 'site' : /name/.test(n) ? fx.mark : 'x';
    else if (a.type === 'integer') v = 1; else if (a.type === 'boolean') v = false; else if (a.type === 'date') v = '2026-11-01'; else if (a.type === 'jsonb') v = { title: fx.mark, site_id: fx.site }; else if (/member_role\[\]/.test(a.type)) v = ['owner'];
    body[a.name] = v; } return body; }
function isSuccess(r) { if (r.status === 204) return true; if (r.status !== 200) return false; const j = r.json; if (j === true) return true; if (j && typeof j === 'object' && !Array.isArray(j)) { if (j.result === undefined && (j.agreed !== undefined || j.eligible !== undefined || j.alive !== undefined)) return true; } if (j && typeof j === 'object' && !Array.isArray(j)) return ['ok', 'saved', 'deleted', 'submitted', 'reserved', 'pending_upload', 'withdrawn', 'unapproved', 'unlinked', 'approved', 'linked', 'canceled', 'hidden', 'unhidden', 'revoked', 'decided', 'accepted', 'already', 'confirmed', 'reopened', 'rejected', 'declined', 'issued', 'linked', 'reactivated', 'already_member', 'unapproved', 'possible_duplicate'].includes(j.result) || j.ok === true; if (Array.isArray(j)) return true; return false; }
function classify(r, leakWords) {
  const txt = r.text || ''; const leaks = leakWords.filter(v => v && txt.includes(v));
  if (leaks.length) return { verdict: 'LEAK', leaks }; // 4xx でも本文に B 情報があれば漏えい
  if (r.status === 401 || r.status === 403) return { verdict: 'deny-auth', leaks };
  if (r.status >= 500) return { verdict: 'ERROR-5xx', leaks };
  if (r.status >= 400) { const code = r.json && r.json.code; return { verdict: (code === '42501' || /permission denied|forbidden|not allowed|auth_required|not_member/i.test(txt)) ? 'deny-auth' : 'invalid-input', leaks }; }
  const j = r.json; if (j && typeof j === 'object' && !Array.isArray(j)) { const res = j.result; if (['forbidden', 'not_member', 'session_expired'].includes(res)) return { verdict: 'deny-200(' + res + ')', leaks }; if (typeof res === 'string' && /^(invalid|not_|conflict|exists|disabled|expired|request_|too_many|duplicate|in_use|library_|read_only|site_forbidden|session_)/.test(res)) return { verdict: 'deny-200(' + res + ')?', leaks }; if (res === 'ok' || j.ok === true) return { verdict: 'CHECK-ok', leaks }; }
  if (j === false || j === null || (Array.isArray(j) && j.length === 0)) return { verdict: 'deny-200(empty)', leaks };
  return { verdict: 'CHECK-200', leaks };
}

(async () => {
  const env = loadEnv(); const ts = new Date().toISOString(); const pw = 'Xt-' + crypto.randomBytes(9).toString('base64url');
  const [emailA, emailB] = [`xtenant-a-${RUN}@trial.test`, `xtenant-b-${RUN}@trial.test`];
  const userA = await createUser(env, emailA, pw), userB = await createUser(env, emailB, pw);
  const tenantA = crypto.randomUUID(), tenantB = crypto.randomUUID();
  const tcols = sql(`select string_agg(column_name, ',') from information_schema.columns where table_schema='public' and table_name='tenants'`); const nameCol = /(^|,)name(,|$)/.test(tcols) ? 'name' : null;
  sql(`insert into public.tenants (id${nameCol ? ',' + nameCol : ''}, slug) values ('${tenantA}'${nameCol ? `,'${MARK_A}'` : ''}, 'xt-a-${RUN}'), ('${tenantB}'${nameCol ? `,'${MARK_B}'` : ''}, 'xt-b-${RUN}')`);
  const mcols = sql(`select string_agg(column_name, ',') from information_schema.columns where table_schema='public' and table_name='tenant_memberships'`); const roleCol = /(^|,)role(,|$)/.test(mcols) ? 'role' : 'member_role'; const hasStatus = /(^|,)status(,|$)/.test(mcols);
  sql(`insert into public.tenant_memberships (tenant_id, user_id, ${roleCol}${hasStatus ? ',status' : ''}) values ('${tenantA}','${userA}','owner'${hasStatus ? ",'active'" : ''}), ('${tenantB}','${userB}','owner'${hasStatus ? ",'active'" : ''})`);
  const reportTable = tableExists('app_reports') ? 'app_reports' : (() => { throw new Error('app_reports が無い: RPC が使う表名を確認'); })();
  const mk = (t, mark, user) => { const fx = { mark, user, site: insertMin('sites', t, mark, {}), worker: insertMin('workers', t, mark, {}), schedule: insertMin('schedules', t, mark, { start_date: '2026-11-01', end_date: '2026-11-30' }), report: insertMin(reportTable, t, mark, reportTable === "app_reports" ? { author_user_id: user, occ_date: '2026-11-05' } : {}), any: crypto.randomUUID() };
    // r5: 2 人目の会員（worker 役）・本人の領収書（pending_upload）・本人の参加申請（pending）・承認済み日報・日報-領収書リンク・資料庫 enabled
    fx.memberUser = crypto.randomUUID(); sql(`insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at) values ('${fx.memberUser}','00000000-0000-0000-0000-000000000000','authenticated','authenticated','xt-m-${mark.replace(/[^a-z0-9]/gi,'').toLowerCase()}-${RUN}@trial.test','x', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now())`);
    sql(`insert into public.tenant_memberships (tenant_id, user_id, role, status) values ('${t}','${fx.memberUser}','worker','active')`); fx.member = fx.memberUser;
    fx.receipt = crypto.randomUUID(); sql(`insert into public.app_receipts (tenant_id,id,schedule_id,occ_date,submitted_by,status,mime,size_bytes,sha256,storage_path,merchant,receipt_date,total_yen,tax_yen,tax_absent,category,expires_at) values ('${t}','${fx.receipt}','${fx.schedule}','2026-11-05','${user}','pending_upload','image/jpeg',1000,'${crypto.createHash('sha256').update(fx.receipt).digest('hex')}','【試験】/${t}/${fx.receipt}.jpg','${mark}','2026-11-05',1000,null,true,'expense', clock_timestamp() + interval '1 day')`);
    fx.joinreq = crypto.randomUUID(); sql(`insert into public.app_join_requests (id, tenant_id, user_id, status) values ('${fx.joinreq}','${t}','${user}','pending')`);
    fx.approval = crypto.randomUUID(); sql(`insert into public.app_report_approvals (tenant_id, id, report_id, approved_version, approved_by) values ('${t}','${fx.approval}','${fx.report}',1,'${user}')`);
    sql(`insert into public.app_report_receipt_links (tenant_id, report_id, receipt_id, linked_by) values ('${t}','${fx.report}','${fx.receipt}','${user}')`);
    sql(`insert into public.site_library_settings (tenant_id, enabled) values ('${t}', true) on conflict (tenant_id) do update set enabled = true`);
    fx.invite = crypto.randomUUID(); sql(`insert into public.invites (tenant_id, id, token_hash, created_by) values ('${t}','${fx.invite}','${crypto.createHash('sha256').update(fx.invite).digest('hex')}','${user}')`);
    fx.pipeline = crypto.randomUUID(); sql(`insert into public.site_pipeline (tenant_id, id, site_name) values ('${t}','${fx.pipeline}','${mark}-pl')`);
    fx.estimate = crypto.randomUUID(); sql(`insert into public.app_estimates (tenant_id, id, type, status, title) values ('${t}','${fx.estimate}','strategy','draft','${mark}-est')`);
    fx.site2 = insertMin('sites', t, mark + '-s2', {}); fx.receipt2 = crypto.randomUUID(); fx.receipt3 = crypto.randomUUID();
    for (const rid of [fx.receipt2, fx.receipt3]) sql(`insert into public.app_receipts (tenant_id,id,schedule_id,occ_date,submitted_by,status,mime,size_bytes,sha256,storage_path,merchant,receipt_date,total_yen,tax_yen,tax_absent,category,expires_at) values ('${t}','${rid}','${fx.schedule}','2026-11-05','${user}','pending_upload','image/jpeg',1000,'${crypto.createHash('sha256').update(rid).digest('hex')}','【試験】/${t}/${rid}.jpg','${mark}','2026-11-05',1000,null,true,'expense', clock_timestamp() + interval '1 day')`);
    fx.trade = crypto.randomUUID(); sql(`insert into public.app_trade_master (tenant_id, id, name) values ('${t}','${fx.trade}','${mark}-tr')`);
    // r8: 破壊的・状態依存の RPC 用に専用 fixture
    const mkReport = (extra) => { const id = crypto.randomUUID(); sql(`insert into public.app_reports (tenant_id,id,occ_date,author_user_id,schedule_id,site_id${extra ? ',submitted_at,submitted_by,submitted_version' : ''}) values ('${t}','${id}','2026-11-05','${user}','${fx.schedule}','${fx.site}'${extra ? ",now(),'" + user + "',1" : ''})`); return id; };
    fx.report2 = mkReport(false); fx.report3 = mkReport(false); fx.report4 = mkReport(true); // report2: delete 用、report3: submit 用、report4: 提出済み（approve/reopen/link 用）
    const mkRc = (extra) => { const id = crypto.randomUUID(); const sha = crypto.createHash('sha256').update(id).digest('hex'); sql(`insert into public.app_receipts (tenant_id,id,schedule_id,occ_date,submitted_by,status,mime,size_bytes,sha256,storage_path,merchant,receipt_date,total_yen,tax_yen,tax_absent,category,expires_at${extra}) values ('${t}','${id}','${fx.schedule}','2026-11-05','${user}','${extra ? (extra.includes('submitted_at') ? 'submitted' : 'pending_upload') : 'pending_upload'}','image/jpeg',1000,'${sha}','【試験】/${t}/${id}.jpg','${mark}','2026-11-05',1000,null,true,'expense', clock_timestamp() + interval '1 day'${extra ? (extra.includes('submitted_at') ? ',now()' : ',now(),1000,\'' + sha + '\'') : ''})`); return id; };
    fx.receipt4 = mkRc(',verified_at,verified_size,verified_sha256'); fx.receipt5 = mkRc(',submitted_at'); sql(`update public.app_receipts set site_id='${fx.site}' where tenant_id='${t}' and id='${fx.receipt5}'`); // receipt4: commit 用（検証済み）、receipt5: 提出済み（view/link 用）
    fx.member2 = crypto.randomUUID(); fx.member3 = crypto.randomUUID();
    for (const [mu, st] of [[fx.member2, 'active'], [fx.member3, 'inactive']]) { sql(`insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at) values ('${mu}','00000000-0000-0000-0000-000000000000','authenticated','authenticated','xt-m2-${mu.slice(0,8)}-${RUN}@trial.test','x', now(), '{"provider":"email","providers":["email"]}', '{}', now(), now())`); sql(`insert into public.tenant_memberships (tenant_id, user_id, role, status) values ('${t}','${mu}','worker','${st}')`); }
    fx.joinreq2 = crypto.randomUUID(); sql(`insert into public.app_join_requests (id, tenant_id, user_id, status) values ('${fx.joinreq2}','${t}','${fx.member2}','pending')`); // decide 用: 2 人目（pending は 1 人 1 件まで）
    fx.worker2 = insertMin('workers', t, mark + '-w2', {}); sql(`update public.workers set user_id='${fx.memberUser}' where tenant_id='${t}' and id='${fx.worker}'`); // worker は member に実リンク（unlink 用）、worker2 は未リンク（link 用）
    fx.site3 = insertMin('sites', t, mark + '-s3', {});
    fx.schedule2 = insertMin('schedules', t, mark + '-s2', { start_date: '2026-11-01', end_date: '2026-11-30', legacy_source: 'app' }); // delete 用（converted 扱い）
    fx.code = 'XT' + RUN.toUpperCase().slice(0, 6) + (mark.includes('xtB') ? 'B' : 'A'); sql(`insert into public.app_join_codes (tenant_id, code_hash, created_by, expires_at) values ('${t}', encode(sha256(convert_to('${fx.code}', 'UTF8')), 'hex'), '${user}', now() + interval '1 day')`);
    sql(`insert into public.site_library_trial (tenant_id, intake_enabled, max_reservations, trial_started_at, trial_expires_at) values ('${t}', true, 5, now() - interval '1 hour', now() + interval '24 hours') on conflict (tenant_id) do update set intake_enabled = true, trial_started_at = now() - interval '1 hour', trial_expires_at = now() + interval '24 hours'`);
    fx.doc = crypto.randomUUID(); fx.file = crypto.randomUUID(); sql(`insert into public.site_documents (id, tenant_id, site_id, title, category, visibility, created_by) values ('${fx.doc}','${t}','${fx.site}','${mark}-doc','document','team','${user}')`);
    sql(`insert into public.site_file_versions (id, tenant_id, document_id, original_name, object_path, mime, size_bytes, sha256, created_by, status, base_version) values ('${fx.file}','${t}','${fx.doc}','${mark}.jpg','${t}/${fx.site}/${fx.doc}/${fx.file}','image/jpeg',1000,'${crypto.createHash('sha256').update(fx.file).digest('hex')}','${user}','pending',1)`);
    return fx; };
  const fxA = mk(tenantA, MARK_A, userA), fxB = mk(tenantB, MARK_B, userB);
  const leakWords = [tenantB, userB, fxB.site, fxB.worker, fxB.schedule, fxB.report, fxB.receipt, fxB.joinreq, fxB.member, fxB.invite, fxB.pipeline, fxB.estimate, fxB.trade, fxB.site2, fxB.receipt2, fxB.receipt3, fxB.report2, fxB.report3, fxB.report4, fxB.receipt4, fxB.receipt5, fxB.joinreq2, fxB.member2, fxB.member3, fxB.worker2, fxB.schedule2, fxB.doc, fxB.file, fxB.code, fxB.site3, MARK_B]; const B_IDS = [fxB.site, fxB.worker, fxB.schedule, fxB.report, fxB.receipt, fxB.joinreq, fxB.member, userB, fxB.invite, fxB.pipeline, fxB.estimate, fxB.trade, fxB.site2, fxB.receipt2, fxB.receipt3, fxB.report2, fxB.report3, fxB.report4, fxB.receipt4, fxB.receipt5, fxB.joinreq2, fxB.member2, fxB.member3, fxB.worker2, fxB.schedule2, fxB.doc, fxB.file, fxB.code, fxB.site3]; const GLOBAL_TABLES = sql(`select string_agg(c.relname, ',') from pg_class c where c.relnamespace='public'::regnamespace and c.relkind='r' and not exists (select 1 from pg_attribute a where a.attrelid=c.oid and a.attname='tenant_id' and not a.attisdropped)`).split(','); const gsnapOf = (tabs) => sql(`select md5(string_agg(h, '|')) from (${tabs.map(t => `select '${t}' || md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by to_jsonb(x)::text), '')) as h from public.${t} x`).join(' union all ')}) s`); const attemptsFor = (u) => sql(`select count(*) from public.app_join_attempts where user_id='${u}'`); const gmap = () => JSON.parse(sql(`select json_object_agg(t, h) from (${GLOBAL_TABLES.map(t => `select '${t}' as t, md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by to_jsonb(x)::text), '')) as h from public.${t} x`).join(' union all ')}) s`)); const gsnap = () => sql(`select md5(string_agg(h, '|')) from (${GLOBAL_TABLES.filter(t => t !== 'app_join_attempts').map(t => `select '${t}' || md5(coalesce(string_agg(to_jsonb(x)::text, '|' order by to_jsonb(x)::text), '')) as h from public.${t} x`).join(' union all ')}) s`);
  const sess = await login(env, emailA, pw); const H = { apikey: env.ANON_KEY, Authorization: `Bearer ${sess.access_token}` };
  // owner は session_verified() が要る → 本人のセッションに「コード検証済み」の login_codes 行を入れる（X-05 #6・X-06 #2）。会社共有同意・領収書同意も A/B の両方に入れる
  const sidA = JSON.parse(Buffer.from(sess.access_token.split('.')[1], 'base64url').toString()).session_id;
  sql(`insert into public.login_codes (session_id, user_id, verified_at) values ('${sidA}','${userA}', now()) on conflict (session_id) do update set verified_at = now()`);
  for (const [u, t] of [[userA, tenantA], [userB, tenantB]]) {
    sql(`insert into public.company_share_agreements (user_id,tenant_id,version,document_sha256,app_version,session_id) values ('${u}','${t}','2026-10-20','f832ae9aff8c26c89f2ac1d51d144fe742e42fc77ef96abf6318ad9462468d99','【試験】','${crypto.randomUUID()}')`);
    sql(`insert into public.app_receipt_consent_docs (version,document_sha256) values ('2026-11-19', '${crypto.createHash('sha256').update('xt-'+RUN).digest('hex')}') on conflict do nothing`);
    sql(`insert into public.app_receipt_consents (user_id,tenant_id,version,document_sha256,surface,session_id) values ('${u}','${t}','2026-11-19','${crypto.createHash('sha256').update('xt-'+RUN).digest('hex')}','web','${crypto.randomUUID()}')`);
  }
  const results = [], control = {}, full = [];
  for (const sig of RPC_LIST) {
    const fn = sig.split('(')[0]; const hasCase = !!CASES[fn]; process.stderr.write(`[${new Date().toISOString().slice(11,19)}] ${RPC_LIST.indexOf(sig)+1}/${RPC_LIST.length} ${fn}\n`);
    const mkBody = (fx, t) => hasCase ? CASES[fn](fx, t) : genericArgs(sig, fx, t);
    // 対照（A で A を操作）
    const bodyC = mkBody(fxA, tenantA); const preB = snapshot(tenantB); const preA = snapshot(tenantA); const gC = gsnap(); const gmC = gmap(); const rc = await http('POST', `${env.API_URL}/rest/v1/rpc/${fn}`, { headers: H, body: bodyC }); const postA = snapshot(tenantA); const postB = snapshot(tenantB); full.push({ fn, mode: 'control', body: bodyC, status: rc.status, json: rc.json, snap: { B_before: preB, B_after: postB, A_before: preA, A_after: postA, global_before: gmC, global_after: gmap() } }); const ctrlChangedB = Object.keys(preB).filter(k => preB[k] !== postB[k]); if (gsnap() !== gC) ctrlChangedB.push('global-tables');
    const ctrlOk = isSuccess(rc); control[fn] = { ok: ctrlOk, status: rc.status, head: (rc.text || '').slice(0, 160), must: MUST_CONTROL.includes(fn), generic: !hasCase };
    const cc = classify(rc, leakWords); results.push({ kind: 'rpc', mode: 'control', name: fn, status: rc.status, verdict: cc.verdict === 'LEAK' ? (fn === 'join_request_mine' ? 'by-design(own-join-requests-include-B)' : 'LEAK-in-control') : /^ERROR/.test(cc.verdict) ? cc.verdict + '-in-control' : ctrlChangedB.length ? 'CHANGED-B-by-control(' + ctrlChangedB.join('/') + ')' : (ctrlOk ? 'control-ok' : 'control-' + rc.status + (rc.json && rc.json.result ? '(' + rc.json.result + (rc.json.reason ? ':' + rc.json.reason : '') + ')' : '')), control: ctrlOk, generic: !hasCase, leaks: classify(rc, leakWords).leaks });
    
    const MIX = { report_save: (fa, fb, t) => [{ p_tenant: t, p_request: crypto.randomUUID(), p_report_id: crypto.randomUUID(), p_base_version: null, p_payload: { schedule_id: fa.schedule, occ_date: '2026-11-03', site_id: fb.site, doc: { note: fa.mark } } }, { p_tenant: t, p_request: crypto.randomUUID(), p_report_id: crypto.randomUUID(), p_base_version: null, p_payload: { schedule_id: fb.schedule, occ_date: '2026-11-03', site_id: fa.site, doc: { note: fa.mark } } }], schedule_save: (fa, fb, t) => [{ p_tenant: t, p_request: crypto.randomUUID(), p_schedule_id: crypto.randomUUID(), p_base_version: null, p_payload: { site_id: fa.site, start_date: '2026-11-03', end_date: '2026-11-03', content: fa.mark, resource_changes: [{ op: 'add', type: 'worker', resolved_id: fb.worker, name: fa.mark }] } }], schedule_save_imported: (fa, fb, t) => [{ p_tenant: t, p_request: crypto.randomUUID(), p_schedule_id: crypto.randomUUID(), p_base_version: null, p_payload: { site_id: fa.site, start_date: '2026-11-03', end_date: '2026-11-03', content: '[ukerunja:' + (fa.src2 = fa.src2 || crypto.randomUUID()) + '] ' + fa.mark, resource_changes: [{ op: 'add', type: 'worker', resolved_id: fb.worker, name: fa.mark }] }, p_app: 'ukerunja', p_source: fa.src2 }] };
    const modes = [['tenantB', fxB, tenantB], ['idB', fxB, tenantA]]; if (MIX[fn]) MIX[fn](fxA, fxB, tenantA).forEach((b, i) => modes.push(['idB-mix' + (i + 1), b, tenantA]));
    for (const [mode, fx, t] of modes) { // idB: p_tenant=A だが対象は B。idB-mix: 参照 1 項目だけ B
      const beforeB = snapshot(tenantB), beforeA = snapshot(tenantA); const body = mode.startsWith('idB-mix') ? fx : mkBody(fx, t); const bStr = JSON.stringify(body); const usesB = B_IDS.some(id => bStr.includes(id));
      if (mode.startsWith('idB') && !usesB) { const hasIdArg = /uuid/.test(sig.replace(/p_tenant uuid|\bt uuid/g, '')); results.push({ kind: 'rpc', mode, name: fn, status: 0, verdict: hasIdArg ? 'n/a(fixture-missing)' : 'n/a(no-B-id)', control: ctrlOk, generic: !hasCase, leaks: [] }); continue; }
      if (mode === 'tenantB' && bStr === JSON.stringify(bodyC)) { results.push({ kind: 'rpc', mode, name: fn, status: 0, verdict: 'n/a(no-tenant-arg)', control: ctrlOk, generic: !hasCase, leaks: [] }); continue; }
      const g0 = gsnap(); const gm0 = gmap(); const at0 = attemptsFor(userA), atB0 = attemptsFor(userB), atAll0 = sql(`select count(*) from public.app_join_attempts`); const r = await http('POST', `${env.API_URL}/rest/v1/rpc/${fn}`, { headers: H, body }); full.push({ fn, mode, body, status: r.status, json: r.json, join_attempts_added: { caller_A: Number(attemptsFor(userA)) - Number(at0), other_B: Number(attemptsFor(userB)) - Number(atB0) } });
      const c = classify(r, leakWords); const afterB = snapshot(tenantB); const gm1 = gmap(); const gChangedTables = Object.keys(gm0).filter(k => gm0[k] !== gm1[k] && k !== 'app_join_attempts'); const gChanged = gChangedTables.length > 0; const atAll1 = sql(`select count(*) from public.app_join_attempts`); const attemptsUnexpected = (Number(atAll1) - Number(atAll0)) !== (['join_code_check', 'join_request_create'].includes(fn) ? Number(attemptsFor(userA)) - Number(at0) : 0); const changed = Object.keys(beforeB).filter(k => beforeB[k] !== afterB[k]); const afterA = snapshot(tenantA); const changedA = mode === 'tenantB' ? Object.keys(beforeA).filter(k => beforeA[k] !== afterA[k]) : (mode.startsWith('idB') ? Object.keys(beforeA).filter(k => beforeA[k] !== afterA[k] && !/^(app_receipt_requests|schedule_requests|master_requests|app_report_requests|site_pipeline_requests|master_change_log|schedule_sync_rev)$/.test(k)) : []);
      let verdict = c.verdict; if (['join_code_check', 'join_request_create'].includes(fn) && (verdict === 'LEAK' || mode === 'tenantB')) { verdict = 'by-design(join-code-capability:' + verdict + ')'; } const ja = full[full.length - 1].join_attempts_added; if (ja.other_B || attemptsUnexpected) verdict = 'CHANGED-attempts(' + (ja.other_B ? 'B' : 'unexpected') + ')'; if (changed.length) verdict = (fn === 'join_request_create' && changed.every(k => /^app_join_(requests|disclosures)$/.test(k))) ? 'by-design(join-request-created-in-B:' + changed.join('/') + ')' : 'CHANGED-B(' + changed.join('/') + ')'; else if (changedA.length) verdict = (mode === 'tenantB' ? 'CHANGED-A-with-p_tenant=B(' : 'CHANGED-A-by-' + mode + '(') + changedA.join('/') + ')'; else if (mode.startsWith('idB') && /^CHECK/.test(verdict) && !c.leaks.length) { const EXP = { member_unlink_worker: j => j && j.result === 'ok' && j.unlinked === 0, receipt_list: j => j && j.result === 'ok' && Array.isArray(j.receipts) && j.receipts.length === 0, receipt_ocr_gate: j => j && j.result === 'schedule_not_found', report_unlink_receipt: j => j && j.result === 'unlinked' && j.present === false }; verdict = EXP[fn] && EXP[fn](r.json) ? 'ok-expected(idB)' : 'CHECK-unexpected-ok(idB)'; } if (gChanged) verdict = 'CHANGED-global(' + gChangedTables.join('/') + ')'; if (!hasCase && /^deny/.test(verdict)) verdict = 'unverified(generic)-' + verdict;
      results.push({ kind: 'rpc', mode, name: fn, status: r.status, verdict, control: ctrlOk, generic: !hasCase, leaks: c.leaks }); full[full.length - 1].snap = { B_before: beforeB, B_after: afterB, A_before: beforeA, A_after: afterA, global_before: gm0, global_after: gm1 };
    }
  }
  // PostgREST 直接
  const tables = sql(`select string_agg(distinct tablename, ',') from pg_policies where schemaname='public'`).split(',');
  for (const t of tables) { const hasTenant = !!sqlTry(`select 1 from information_schema.columns where table_schema='public' and table_name='${t}' and column_name='tenant_id'`); const url = `${env.API_URL}/rest/v1/${t}?select=*&limit=5` + (hasTenant ? `&tenant_id=eq.${tenantB}` : t === 'tenants' ? `&id=eq.${tenantB}` : ''); const r = await http('GET', url, { headers: H }); full.push({ fn: 'select ' + t, status: r.status, json: r.json }); const c = classify(r, leakWords); results.push({ kind: 'select', mode: '-', name: t, status: r.status, verdict: (r.status === 200 && Array.isArray(r.json) && r.json.length === 0) ? 'deny-200(empty)' : c.verdict, control: true, generic: false, leaks: c.leaks }); }
  for (const [t, id] of [['sites', fxB.site], ['schedules', fxB.schedule], [reportTable, fxB.report], ['workers', fxB.worker]]) for (const [m, extra] of [['PATCH', { body: { updated_at: '2026-11-02T00:00:00Z' } }], ['DELETE', {}]]) { const before = snapshot(tenantB); const r = await http(m, `${env.API_URL}/rest/v1/${t}?id=eq.${id}`, { headers: { ...H, Prefer: 'return=representation' }, ...extra }); full.push({ fn: m.toLowerCase() + ' ' + t, mode: 'direct', body: extra.body || null, status: r.status, json: r.json, text: r.text.slice(0, 400), snap: { B_before: before, B_after: snapshot(tenantB) } }); const after = snapshot(tenantB); const changed = Object.keys(before).filter(k => before[k] !== after[k]); const c = classify(r, leakWords); results.push({ kind: m.toLowerCase(), mode: '-', name: t, status: r.status, verdict: changed.length ? 'CHANGED-B' : ((r.status === 200 && Array.isArray(r.json) && r.json.length === 0) ? 'deny-200(empty)' : c.verdict), control: true, generic: false, leaks: c.leaks }); }
  const bad = results.filter(r => /^(LEAK|CHECK|CHANGED|ERROR)/.test(r.verdict));
  const unverified = results.filter(r => /^(unverified|invalid-input)/.test(r.verdict) || /\?$/.test(r.verdict));
  const mustFail = Object.entries(control).filter(([f, c]) => c.must && !c.ok).map(([f]) => f);
  const summary = { ts, tenantA, tenantB, rpc: RPC_LIST.length, calls: results.length, denyAuth: results.filter(r => /^deny/.test(r.verdict)).length, bad: bad.length, unverified: unverified.length, mustControlFailed: mustFail, controlOk: Object.values(control).filter(c => c.ok).length, genericCases: Object.values(control).filter(c => c.generic).length };
  fs.writeFileSync(path.join(OUT, 'xtenant-result.json'), JSON.stringify({ summary, control, results, full }, null, 2));
  const md = ['# 会社間分離の実行試験 r8（手元・' + ts + '）', '', '```', JSON.stringify(summary, null, 1), '```', '', '| 種別 | 組合せ | 名前 | HTTP | 判定 | 対照 | 定義 |', '|---|---|---|---|---|---|---|'];
  for (const r of results) md.push(`| ${r.kind} | ${r.mode} | ${r.name} | ${r.status} | ${/^(LEAK|CHECK|CHANGED|ERROR|unverified|invalid)/.test(r.verdict) ? '**' + r.verdict + '**' : r.verdict} | ${r.control ? 'ok' : 'NG'} | ${r.generic ? 'generic' : 'case'} |`);
  fs.writeFileSync(path.join(OUT, 'xtenant-result.md'), md.join('\n')); console.log(JSON.stringify(summary));
  try { for (let pass = 0; pass < 6; pass++) { let left = 0; for (const t of tenantTables()) { if (sqlTry(`delete from public.${t} where tenant_id in ('${tenantA}','${tenantB}')`) === null) left++; } if (!left) break; } sqlTry(`delete from public.app_receipt_consent_docs where version='2026-11-19'`); sql(`delete from public.tenants where id in ('${tenantA}','${tenantB}')`); sql(`delete from auth.users where id in ('${userA}','${userB}','${fxA.memberUser}','${fxB.memberUser}','${fxA.member2}','${fxB.member2}','${fxA.member3}','${fxB.member3}')`); } catch (e) { console.log('cleanup partial: ' + e.message.slice(0, 200)); }
  process.exit(bad.length ? 1 : (unverified.length || mustFail.length ? 2 : 0));
})().catch(e => { console.error('FAIL', e.message); process.exit(1); });
