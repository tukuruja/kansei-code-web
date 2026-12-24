select n.nspname||'.'||c.relname as target, t.tgname, p.proname as func, t.tgenabled,
  case when t.tgtype & 2 >0 then 'BEFORE' when t.tgtype & 64>0 then 'INSTEAD' else 'AFTER' end as timing,
  concat_ws(',', case when t.tgtype&4>0 then 'INSERT' end, case when t.tgtype&8>0 then 'DELETE' end, case when t.tgtype&16>0 then 'UPDATE' end) as events
from pg_trigger t join pg_class c on c.oid=t.tgrelid join pg_namespace n on n.oid=c.relnamespace join pg_proc p on p.oid=t.tgfoid
where not t.tgisinternal and n.nspname in ('public','storage','auth') order by 1,2;
