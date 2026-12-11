select json_agg(c.relname order by c.relname) from pg_class c where c.relnamespace='public'::regnamespace and c.relkind in ('r','p');
