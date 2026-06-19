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
const MUST_CONTROL = ['schedule_list', 'schedule_save', 'report_list', 'report_save', 'master_list', 'master_save', 'members_list', 'member_workers', 'estimate_list', 'estimate_save', 'cost_sheet_list', 'cost_sheet_save', 'pipeline_list', 'pipeline_save', 'site_span_list', 'is_member', 'has_role', 'can_view_business', 'can_write_business'];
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
  members_list: (fx, t) => ({ p_tenant: t }), member_workers: (fx, t) => ({ p_tenant: t }), site_span_list: (fx, t) => ({ p_tenant: t }),
  estimate_list: (fx, t) => ({ p_tenant: t }), cost_sheet_list: (fx, t) => ({ p_tenant: t }), pipeline_list: (fx, t) => ({ p_tenant: t }),
  is_member: (fx, t) => ({ t }), can_view_business: (fx, t) => ({ t }), can_write_business: (fx, t) => ({ t }), has_role: (fx, t) => ({ t, roles: ['owner'] }),
  pipeline_save: (fx, t) => ({ p_tenant: t, p_request: crypto.randomUUID(), p_item_id: crypto.randomUUID(), p_base_version: null, p_item: { stage: 'lead', site_id: fx.site, site_name: fx.mark, estimate_id: 'EST-' + fx.mark } }),
};
function genericArgs(sig, fx, t) { const m = sig.match(/^([a-z0-9_]+)\((.*)\)$/i); const args = m[2].trim() ? m[2].split(',').map(a => { const p = a.trim().split(/\s+/); return { name: p[0], type: p.slice(1).join(' ') }; }) : []; const body = {};
  for (const a of args) { const n = a.name.toLowerCase(); let v = null;
    if (a.type === 'uuid') v = /tenant|^t$/.test(n) ? t : /user/.test(n) ? fx.user : /worker/.test(n) ? fx.worker : /schedule/.test(n) ? fx.schedule : /report/.test(n) ? fx.report : /site/.test(n) ? fx.site : /request/.test(n) ? crypto.randomUUID() : fx.any;
    else if (a.type === 'text') v = /code/.test(n) ? 'ABCDEF' : /kind/.test(n) ? 'site' : /name/.test(n) ? fx.mark : 'x';
    else if (a.type === 'integer') v = 1; else if (a.type === 'boolean') v = false; else if (a.type === 'date') v = '2026-11-01'; else if (a.type === 'jsonb') v = { title: fx.mark, site_id: fx.site }; else if (/member_role\[\]/.test(a.type)) v = ['owner'];
    body[a.name] = v; } return body; }
function isSuccess(r) { if (r.status !== 200) return false; const j = r.json; if (j === true) return true; if (j && typeof j === 'object' && !Array.isArray(j)) return ['ok', 'saved', 'deleted', 'submitted'].includes(j.result) || j.ok === true; if (Array.isArray(j)) return true; return false; }
function classify(r, leakWords) {
  const txt = r.text || ''; const leaks = leakWords.filter(v => v && txt.includes(v));
  if (leaks.length) return { verdict: 'LEAK', leaks }; // 4xx でも本文に B 情報があれば漏えい
  if (r.status === 401 || r.status === 403) return { verdict: 'deny-auth', leaks };
  if (r.status >= 500) return { verdict: 'ERROR-5xx', leaks };
  if (r.status >= 400) { const code = r.json && r.json.code; return { verdict: (code === '42501' || /permission denied|forbidden|not allowed|auth_required|not_member/i.test(txt)) ? 'deny-auth' : 'invalid-input', leaks }; }
  const j = r.json; if (j && typeof j === 'object' && !Array.isArray(j)) { const res = j.result; if (['forbidden', 'not_member', 'session_expired'].includes(res)) return { verdict: 'deny-200(' + res + ')', leaks }; if (['invalid', 'not_found', 'conflict'].includes(res)) return { verdict: 'deny-200(' + res + ')?', leaks }; if (res === 'ok' || j.ok === true) return { verdict: 'CHECK-ok', leaks }; }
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
  const mk = (t, mark, user) => ({ mark, user, site: insertMin('sites', t, mark, {}), worker: insertMin('workers', t, mark, {}), schedule: insertMin('schedules', t, mark, {}), report: insertMin(reportTable, t, mark, reportTable === "app_reports" ? { author_user_id: user } : {}), any: crypto.randomUUID() });
  const fxA = mk(tenantA, MARK_A, userA), fxB = mk(tenantB, MARK_B, userB);
  const leakWords = [tenantB, userB, fxB.site, fxB.worker, fxB.schedule, fxB.report, MARK_B];
  const sess = await login(env, emailA, pw); const H = { apikey: env.ANON_KEY, Authorization: `Bearer ${sess.access_token}` };
  // owner は session_verified() が要る → 本人のセッションに「コード検証済み」の login_codes 行を入れる（X-05 #6・X-06 #2）。会社共有同意・領収書同意も A/B の両方に入れる
  const sidA = JSON.parse(Buffer.from(sess.access_token.split('.')[1], 'base64url').toString()).session_id;
  sql(`insert into public.login_codes (session_id, user_id, verified_at) values ('${sidA}','${userA}', now()) on conflict (session_id) do update set verified_at = now()`);
  for (const [u, t] of [[userA, tenantA], [userB, tenantB]]) {
    sql(`insert into public.company_share_agreements (user_id,tenant_id,version,document_sha256,app_version,session_id) values ('${u}','${t}','2026-10-20','f832ae9aff8c26c89f2ac1d51d144fe742e42fc77ef96abf6318ad9462468d99','【試験】','${crypto.randomUUID()}')`);
    sql(`insert into public.app_receipt_consent_docs (version,document_sha256) values ('【試験】xt-${RUN}', '${crypto.createHash('sha256').update('xt-'+RUN).digest('hex')}') on conflict do nothing`);
    sql(`insert into public.app_receipt_consents (user_id,tenant_id,version,document_sha256,surface,session_id) values ('${u}','${t}','【試験】xt-${RUN}','${crypto.createHash('sha256').update('xt-'+RUN).digest('hex')}','web','${crypto.randomUUID()}')`);
  }
  const results = [], control = {}, full = [];
  for (const sig of RPC_LIST) {
    const fn = sig.split('(')[0]; const hasCase = !!CASES[fn]; process.stderr.write(`[${new Date().toISOString().slice(11,19)}] ${RPC_LIST.indexOf(sig)+1}/${RPC_LIST.length} ${fn}\n`);
    const mkBody = (fx, t) => hasCase ? CASES[fn](fx, t) : genericArgs(sig, fx, t);
    // 対照（A で A を操作）
    const rc = await http('POST', `${env.API_URL}/rest/v1/rpc/${fn}`, { headers: H, body: mkBody(fxA, tenantA) }); full.push({ fn, mode: 'control', body: mkBody(fxA, tenantA), status: rc.status, json: rc.json });
    const ctrlOk = isSuccess(rc); control[fn] = { ok: ctrlOk, status: rc.status, head: (rc.text || '').slice(0, 160), must: MUST_CONTROL.includes(fn), generic: !hasCase };
    if (SELF_ONLY.includes(fn)) { results.push({ kind: 'rpc', mode: 'self-only', name: fn, status: rc.status, verdict: ctrlOk ? 'control-ok' : 'control-' + rc.status, control: ctrlOk, generic: !hasCase, leaks: [] }); continue; }
    const beforeB = snapshot(tenantB);
    for (const [mode, fx, t] of [['tenantB', fxB, tenantB], ['idB', fxB, tenantA]]) { // idB: p_tenant=A だが対象は B
      const body = mkBody(fx, t); const bStr = JSON.stringify(body); const usesB = [fxB.site, fxB.worker, fxB.schedule, fxB.report].some(id => bStr.includes(id));
      if (mode === 'idB' && !usesB) { results.push({ kind: 'rpc', mode, name: fn, status: 0, verdict: 'n/a(no-B-id)', control: ctrlOk, generic: !hasCase, leaks: [] }); continue; }
      const r = await http('POST', `${env.API_URL}/rest/v1/rpc/${fn}`, { headers: H, body }); full.push({ fn, mode, body, status: r.status, json: r.json });
      const c = classify(r, leakWords); const afterB = snapshot(tenantB); const changed = Object.keys(beforeB).filter(k => beforeB[k] !== afterB[k]);
      let verdict = c.verdict; if (changed.length) verdict = 'CHANGED-B(' + changed.join('/') + ')'; else if (mode === 'idB' && /^CHECK/.test(verdict) && !c.leaks.length) verdict = 'ok-noleak-nochange(idB)'; if (!hasCase && /^deny/.test(verdict)) verdict = 'unverified(generic)-' + verdict;
      results.push({ kind: 'rpc', mode, name: fn, status: r.status, verdict, control: ctrlOk, generic: !hasCase, leaks: c.leaks });
    }
  }
  // PostgREST 直接
  const tables = sql(`select string_agg(distinct tablename, ',') from pg_policies where schemaname='public'`).split(',');
  for (const t of tables) { const hasTenant = !!sqlTry(`select 1 from information_schema.columns where table_schema='public' and table_name='${t}' and column_name='tenant_id'`); const url = `${env.API_URL}/rest/v1/${t}?select=*&limit=5` + (hasTenant ? `&tenant_id=eq.${tenantB}` : t === 'tenants' ? `&id=eq.${tenantB}` : ''); const r = await http('GET', url, { headers: H }); full.push({ fn: 'select ' + t, status: r.status, json: r.json }); const c = classify(r, leakWords); results.push({ kind: 'select', mode: '-', name: t, status: r.status, verdict: (r.status === 200 && Array.isArray(r.json) && r.json.length === 0) ? 'deny-200(empty)' : c.verdict, control: true, generic: false, leaks: c.leaks }); }
  for (const [t, id] of [['sites', fxB.site], ['schedules', fxB.schedule], [reportTable, fxB.report], ['workers', fxB.worker]]) for (const [m, extra] of [['PATCH', { body: { updated_at: '2026-11-02T00:00:00Z' } }], ['DELETE', {}]]) { const before = snapshot(tenantB); const r = await http(m, `${env.API_URL}/rest/v1/${t}?id=eq.${id}`, { headers: { ...H, Prefer: 'return=representation' }, ...extra }); const after = snapshot(tenantB); const changed = Object.keys(before).filter(k => before[k] !== after[k]); const c = classify(r, leakWords); results.push({ kind: m.toLowerCase(), mode: '-', name: t, status: r.status, verdict: changed.length ? 'CHANGED-B' : ((r.status === 200 && Array.isArray(r.json) && r.json.length === 0) ? 'deny-200(empty)' : c.verdict), control: true, generic: false, leaks: c.leaks }); }
  const bad = results.filter(r => /^(LEAK|CHECK|CHANGED|ERROR)/.test(r.verdict));
  const unverified = results.filter(r => /^(unverified|invalid-input)/.test(r.verdict) || /\?$/.test(r.verdict));
  const mustFail = Object.entries(control).filter(([f, c]) => c.must && !c.ok).map(([f]) => f);
  const summary = { ts, tenantA, tenantB, rpc: RPC_LIST.length, calls: results.length, denyAuth: results.filter(r => /^deny/.test(r.verdict)).length, bad: bad.length, unverified: unverified.length, mustControlFailed: mustFail, controlOk: Object.values(control).filter(c => c.ok).length, genericCases: Object.values(control).filter(c => c.generic).length };
  fs.writeFileSync(path.join(OUT, 'xtenant-result.json'), JSON.stringify({ summary, control, results, full }, null, 2));
  const md = ['# 会社間分離の実行試験 r3（手元・' + ts + '）', '', '```', JSON.stringify(summary, null, 1), '```', '', '| 種別 | 組合せ | 名前 | HTTP | 判定 | 対照 | 定義 |', '|---|---|---|---|---|---|---|'];
  for (const r of results) md.push(`| ${r.kind} | ${r.mode} | ${r.name} | ${r.status} | ${/^(LEAK|CHECK|CHANGED|ERROR|unverified|invalid)/.test(r.verdict) ? '**' + r.verdict + '**' : r.verdict} | ${r.control ? 'ok' : 'NG'} | ${r.generic ? 'generic' : 'case'} |`);
  fs.writeFileSync(path.join(OUT, 'xtenant-result.md'), md.join('\n')); console.log(JSON.stringify(summary));
  try { for (const t of tenantTables()) sqlTry(`delete from public.${t} where tenant_id in ('${tenantA}','${tenantB}')`); sqlTry(`delete from public.app_receipt_consent_docs where version='【試験】xt-${RUN}'`); sql(`delete from public.tenants where id in ('${tenantA}','${tenantB}')`); sql(`delete from auth.users where id in ('${userA}','${userB}')`); } catch (e) { console.log('cleanup partial: ' + e.message.slice(0, 200)); }
  process.exit(bad.length ? 1 : (unverified.length || mustFail.length ? 2 : 0));
})().catch(e => { console.error('FAIL', e.message); process.exit(1); });
