select n.nspname||'.'||c.relname as tbl, c.relrowsecurity as rls_on, c.relkind
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname in ('storage','auth','realtime','graphql_public') and c.relkind in ('r','v','m') order by 1;
