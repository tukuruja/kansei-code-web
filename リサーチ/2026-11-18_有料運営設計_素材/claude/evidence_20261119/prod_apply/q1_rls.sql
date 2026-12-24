select c.relname as table_name, c.relrowsecurity as rls_on, c.relforcerowsecurity as rls_forced, c.relkind
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind in ('r','p','v','m','f')
order by c.relkind, c.relname;
