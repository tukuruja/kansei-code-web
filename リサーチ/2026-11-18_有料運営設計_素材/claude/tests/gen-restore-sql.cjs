#!/usr/bin/env node
/* 候補 #2(A) の復旧 SQL を「適用直前の表 ACL」から生成する（grantor・grant option を含む）。
 * 使い方: node gen-restore-sql.cjs <relacl.txt> <out.sql>   relacl.txt は 1 行 "schema.table {acl,...}" または "table {acl}"（pg_class.relacl::text）。
 * 対象: 19 表 × authenticated の INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER（a w d D x t）。元に無い権限は付けない。grant option（*）は WITH GRANT OPTION。 */
const fs = require('fs'); const [inPath, outPath] = process.argv.slice(2); if (!inPath || !outPath) { console.error('usage'); process.exit(2); }
const TABLES = ['business_partners','catalog_items','cost_plan_lines','daily_report_lines','daily_reports','estimate_lines','estimates','invites','migration_issues','partner_contacts','schedule_resources','schedules','site_contract_items','site_pipeline','sites','tenant_memberships','tenants','worker_private','workers'];
const MAP = { a: 'insert', w: 'update', d: 'delete', D: 'truncate', x: 'references', t: 'trigger' };
const lines = fs.readFileSync(inPath, 'utf8').split('\n').filter(Boolean); const out = ['-- 候補 #2(A) の復旧 SQL（' + inPath + ' から生成・' + new Date().toISOString() + '）', '-- 元の ACL にあった authenticated の書込系権限だけを戻す。SELECT は触らない。', 'begin;'];
let n = 0; for (const l of lines) { const m = l.match(/^(?:public\.)?(\w+)\s+\{(.*)\}\s*$/); if (!m) continue; const [_, t, acl] = m; if (!TABLES.includes(t)) continue;
  for (const ent of acl.split(',')) { const mm = ent.match(/^(\w*)=([a-zA-Z*]*)\/(\w+)$/); if (!mm) continue; const [__, role, privs, grantor] = mm; if (role !== 'authenticated') continue; if (grantor !== 'postgres') { console.error('ABORT: grantor is not postgres for ' + t + ': ' + ent); process.exit(3); }
    const plain = [], withGo = []; for (let i = 0; i < privs.length; i++) { const ch = privs[i]; if (!MAP[ch]) continue; const go = privs[i + 1] === '*'; (go ? withGo : plain).push(MAP[ch]); }
    if (plain.length) { out.push(`grant ${plain.join(', ')} on table public.${t} to authenticated; -- grantor ${grantor}`); n++; } if (withGo.length) { out.push(`grant ${withGo.join(', ')} on table public.${t} to authenticated with grant option; -- grantor ${grantor}`); n++; } } }
out.push('commit;', `-- ${n} 文。適用後に relacl を再採取して元と一致することを確認する。`); fs.writeFileSync(outPath, out.join('\n')); console.log('written', outPath, n, 'statements');
