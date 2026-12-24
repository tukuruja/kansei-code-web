select n.nspname, n.nspacl::text as schema_acl,
  (select string_agg(d.defaclobjtype::text||':'||d.defaclacl::text, ' | ') from pg_default_acl d where d.defaclnamespace=n.oid) as default_acl
from pg_namespace n where n.nspname not like 'pg_%' and n.nspname<>'information_schema' order by 1;
