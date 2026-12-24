select conrelid::regclass as table_name, conname, contype, pg_get_constraintdef(oid) as def
from pg_constraint where connamespace='public'::regnamespace and contype in ('p','u')
  and conrelid::regclass::text in ('sites','site_documents','site_file_versions','app_reports','schedules','workers','tenants','tenant_memberships','estimates','pipeline_items','cost_sheets')
order by 1,2;
