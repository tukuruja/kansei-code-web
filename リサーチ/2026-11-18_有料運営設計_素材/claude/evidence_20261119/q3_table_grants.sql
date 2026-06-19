select table_schema, grantee, privilege_type, count(*) as tables, string_agg(table_name, ',' order by table_name) as names
from information_schema.role_table_grants
where table_schema not in ('pg_catalog','information_schema') and grantee in ('anon','authenticated','PUBLIC','service_role')
group by 1,2,3 order by 1,2,3;
