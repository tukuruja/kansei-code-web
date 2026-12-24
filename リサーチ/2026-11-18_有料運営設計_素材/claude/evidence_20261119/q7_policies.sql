select schemaname||'.'||tablename as tbl, policyname, cmd, array_to_string(roles,'/') as roles, permissive, qual, with_check
from pg_policies where schemaname in ('public','storage') order by 1,2;
