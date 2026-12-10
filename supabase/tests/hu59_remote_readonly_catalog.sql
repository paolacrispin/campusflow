-- Diagnóstico de solo lectura de #59. Ejecutar con db query --read-only o
-- dentro de BEGIN READ ONLY en SQL Editor. Solo consulta el catálogo.
-- Confirmar los esquemas en Integrations > Data API y ajustar audit_schemas.
-- Consultar las versiones del historial en una sentencia aparte si existe
-- supabase_migrations.schema_migrations y hay permiso SELECT.

with
  audit_schemas(schema_name) as (values ('public'), ('graphql_public')),
  expected_relations(qualified_name) as (
    values ('public.tasks'), ('public.subjects'), ('public.recommendation_feedback'),
           ('public.study_sessions'), ('private.interaction_receipts'), ('public.profiles'),
           ('public.schedule_blocks'), ('public.personal_blocks'), ('public.user_preferences')
  ),
  relations as (
    select r.*, to_regclass(qualified_name) as relation_id from expected_relations r
  ),
  expected_functions(signature) as (
    values ('public.apply_confirmed_import(date,date,jsonb,jsonb)'),
           ('public.patch_task(uuid,integer,jsonb)'),
           ('public.set_task_status(uuid,integer,text)'),
           ('public.soft_delete_task(uuid,integer)'),
           ('public.record_recommendation_decision(uuid,uuid,timestamptz,integer,text)'),
           ('public.rate_recommendation(uuid,uuid,boolean)'),
           ('public.record_study_session(uuid,uuid,timestamptz,timestamptz,integer,uuid)'),
           ('auth.uid()'), ('private.request_user_id()'), ('private.tasks_before_write()')
  ),
  functions as (
    select f.*, to_regprocedure(signature) as function_id from expected_functions f
  ),
  monitored_roles as (
    select oid, rolname, rolcanlogin, rolinherit, rolsuper, rolbypassrls,
           rolreplication, rolcreaterole, rolcreatedb
      from pg_roles
     where rolname in ('anon', 'authenticated', 'authenticator', 'service_role',
                       'campusflow_interactions')
  ),
  reachability as (
    select m.oid as source_id, m.rolname as source_role, r.oid as target_id,
           r.rolname as target_role, pg_has_role(m.oid, r.oid, 'USAGE') as inherited,
           (case when current_setting('server_version_num')::integer >= 160000
                 then pg_has_role(m.oid, r.oid, 'SET')
                 else pg_has_role(m.oid, r.oid, 'MEMBER') end) as can_set
      from monitored_roles m
      join pg_roles r on r.oid <> m.oid and pg_has_role(m.oid, r.oid, 'MEMBER')
  ),
  effective_roles as (
    select oid, rolname from monitored_roles
    union
    select target_id, target_role from reachability where inherited or can_set
  ),
  object_acls as (
    select 'table' as kind, r.qualified_name as object_name,
           coalesce(c.relacl, acldefault('r', c.relowner)) as acl
      from relations r join pg_class c on c.oid = r.relation_id
    union all
    select 'column', r.qualified_name || '.' || a.attname, a.attacl
      from relations r join pg_attribute a on a.attrelid = r.relation_id
     where a.attnum > 0 and not a.attisdropped and a.attacl is not null
    union all
    select 'function', f.signature, coalesce(p.proacl, acldefault('f', p.proowner))
      from functions f join pg_proc p on p.oid = f.function_id
    union all
    select 'schema', n.nspname, coalesce(n.nspacl, acldefault('n', n.nspowner))
      from pg_namespace n where n.nspname in ('public', 'private')
  ),
  grants as (
    select o.kind, o.object_name, pg_get_userbyid(a.grantor) as grantor,
           case when a.grantee = 0 then 'PUBLIC' else pg_get_userbyid(a.grantee) end as grantee,
           a.privilege_type, a.is_grantable
      from object_acls o cross join lateral aclexplode(o.acl) a
  ),
  table_rights as (
    select er.rolname, r.qualified_name,
      array(select privilege from unnest(array[
        'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'
      ] || case when current_setting('server_version_num')::integer >= 170000
                then array['MAINTAIN'] else array[]::text[] end) as privilege
       where has_table_privilege(er.oid, r.relation_id, privilege)) as table_privileges,
      array(select privilege from unnest(array[
        'SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER'
      ]) as privilege
       where has_table_privilege(er.oid, r.relation_id, privilege || ' WITH GRANT OPTION')) as grant_options,
      array(select attname from pg_attribute
        where attrelid = r.relation_id and attnum > 0 and not attisdropped
          and has_column_privilege(er.oid, attrelid, attnum, 'SELECT') order by attnum) as select_columns,
      array(select attname from pg_attribute
        where attrelid = r.relation_id and attnum > 0 and not attisdropped
          and has_column_privilege(er.oid, attrelid, attnum, 'INSERT') order by attnum) as insert_columns,
      array(select attname from pg_attribute
        where attrelid = r.relation_id and attnum > 0 and not attisdropped
          and has_column_privilege(er.oid, attrelid, attnum, 'UPDATE') order by attnum) as update_columns,
      array(select attname from pg_attribute
        where attrelid = r.relation_id and attnum > 0 and not attisdropped
          and has_column_privilege(er.oid, attrelid, attnum, 'REFERENCES') order by attnum) as references_columns,
      array(select attname from pg_attribute
        where attrelid = r.relation_id and attnum > 0 and not attisdropped
          and has_column_privilege(er.oid, attrelid, attnum,
            'SELECT WITH GRANT OPTION, INSERT WITH GRANT OPTION, UPDATE WITH GRANT OPTION, REFERENCES WITH GRANT OPTION')
        order by attnum) as columns_with_grant_option
      from relations r cross join effective_roles er
     where r.relation_id is not null
  ),
  schema_rights as (
    select n.nspname, er.rolname,
           has_schema_privilege(er.oid, n.oid, 'USAGE') as can_use,
           has_schema_privilege(er.oid, n.oid, 'CREATE') as can_create
      from pg_namespace n cross join effective_roles er
     where n.nspname in (select schema_name from audit_schemas)
        or n.nspname in ('auth', 'private')
  ),
  callable_functions as (
    select n.nspname, p.oid::regprocedure::text as signature,
           pg_get_userbyid(p.proowner) as owner, p.prosecdef as security_definer,
           p.proconfig as configuration, p.prorettype::regtype::text as return_type,
           p.prorettype in ('trigger'::regtype, 'event_trigger'::regtype) as trigger_only,
           array(select er.rolname from effective_roles er
             where has_schema_privilege(er.oid, n.oid, 'USAGE')
               and has_function_privilege(er.oid, p.oid, 'EXECUTE')
             order by er.rolname) as effective_execute_roles
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname in (select schema_name from audit_schemas)
       and p.prokind = 'f'
       and exists (
         select from effective_roles er where er.rolname in ('anon','authenticated')
           and has_schema_privilege(er.oid, n.oid, 'USAGE')
           and has_function_privilege(er.oid, p.oid, 'EXECUTE')
       )
  ),
  identity_definitions as (
    select f.signature, regexp_replace(p.prosrc, '[[:space:]]+', '', 'g') as body_without_spaces
      from functions f join pg_proc p on p.oid = f.function_id
     where f.signature in ('auth.uid()', 'private.request_user_id()')
  )
select jsonb_build_object(
  'server_version', current_setting('server_version'),
  'query_role', current_user,
  'transaction_read_only', current_setting('transaction_read_only'),
  'migration_history_schema_exists', to_regnamespace('supabase_migrations') is not null,
  'migration_history_exists', to_regclass('supabase_migrations.schema_migrations') is not null,
  'migration_history_can_select', has_table_privilege(
    current_user, to_regclass('supabase_migrations.schema_migrations'), 'SELECT'),
  'postgrest_schemas_session_hint', current_setting('pgrst.db_schemas', true),
  'schemas_to_compare_with_data_api', (select jsonb_agg(schema_name) from audit_schemas),
  'additional_relations', (
    select coalesce(jsonb_agg(format('%I.%I', n.nspname, c.relname)
      order by n.nspname, c.relname), '[]'::jsonb)
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private') and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and not exists (select from relations r where r.relation_id = c.oid)
  ),
  'relations', (
    select jsonb_agg(jsonb_build_object(
      'name', r.qualified_name, 'exists', c.oid is not null, 'owner', pg_get_userbyid(c.relowner),
      'rls', c.relrowsecurity, 'force_rls', c.relforcerowsecurity,
      'columns', (select jsonb_agg(jsonb_build_object('name', a.attname,
        'type', format_type(a.atttypid, a.atttypmod), 'not_null', a.attnotnull,
        'default', pg_get_expr(d.adbin, d.adrelid)) order by a.attnum)
        from pg_attribute a
        left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
        where a.attrelid = r.relation_id and a.attnum > 0 and not a.attisdropped),
      'constraints', (select jsonb_agg(jsonb_build_object('name', x.conname,
        'validated', x.convalidated, 'definition', pg_get_constraintdef(x.oid)) order by x.conname)
        from pg_constraint x where x.conrelid = r.relation_id),
      'indexes', (select jsonb_agg(jsonb_build_object('name', c.relname,
        'valid', i.indisvalid, 'definition', pg_get_indexdef(c.oid)) order by c.relname)
        from pg_index i join pg_class c on c.oid = i.indexrelid where i.indrelid = r.relation_id),
      'triggers', (select jsonb_agg(jsonb_build_object('name', t.tgname,
        'enabled', t.tgenabled, 'definition', pg_get_triggerdef(t.oid)) order by t.tgname)
        from pg_trigger t where t.tgrelid = r.relation_id and not t.tgisinternal),
      'policies', (select jsonb_agg(to_jsonb(p) order by p.policyname) from pg_policies p
        where format('%I.%I', p.schemaname, p.tablename) = r.qualified_name)
    ) order by r.qualified_name)
    from relations r left join pg_class c on c.oid = r.relation_id
  ),
  'roles', (select jsonb_agg(to_jsonb(m) - 'oid' order by m.rolname) from monitored_roles m),
  'memberships', (select jsonb_agg(to_jsonb(r) - 'source_id' - 'target_id'
                                   order by r.source_role, r.target_role) from reachability r),
  'direct_memberships', (
    select jsonb_agg(jsonb_build_object(
      'role', parent.rolname, 'member', child.rolname, 'admin', m.admin_option,
      'inherit', to_jsonb(m)->'inherit_option', 'set_role', to_jsonb(m)->'set_option'
    ) order by parent.rolname, child.rolname, m.admin_option,
      to_jsonb(m)->'inherit_option', to_jsonb(m)->'set_option')
    from pg_auth_members m
    join pg_roles parent on parent.oid = m.roleid
    join pg_roles child on child.oid = m.member
    where parent.oid in (select oid from monitored_roles)
       or child.oid in (select oid from monitored_roles)
  ),
  'grants', (select jsonb_agg(to_jsonb(g)
    order by g.kind, g.object_name, g.grantee, g.grantor, g.privilege_type, g.is_grantable)
    from grants g),
  'table_rights', (select jsonb_agg(to_jsonb(r) order by r.qualified_name, r.rolname) from table_rights r),
  'schema_rights', (select jsonb_agg(to_jsonb(r) order by r.nspname, r.rolname) from schema_rights r),
  'api_function_candidates', (select jsonb_agg(to_jsonb(f) order by f.signature) from callable_functions f),
  'ddl_event_triggers_in_exposed_schemas', (
    select coalesce(jsonb_agg(jsonb_build_object(
      'trigger', e.evtname, 'function', p.oid::regprocedure::text,
      'event', e.evtevent, 'enabled', e.evtenabled, 'tags', e.evttags
    ) order by e.evtname), '[]'::jsonb)
    from pg_event_trigger e join pg_proc p on p.oid = e.evtfoid
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in (select schema_name from audit_schemas)
  ),
  'api_view_candidates', (
    select coalesce(jsonb_agg(jsonb_build_object('schema', n.nspname, 'view', c.relname,
      'options', c.reloptions,
      'effective_roles', array(select er.rolname from effective_roles er
        where er.rolname in ('anon','authenticated')
          and has_schema_privilege(er.oid, n.oid, 'USAGE')
          and (has_table_privilege(er.oid, c.oid, 'select, insert, update, delete')
            or has_any_column_privilege(er.oid, c.oid, 'select, insert, update'))))
      order by n.nspname, c.relname), '[]'::jsonb)
      from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname in (select schema_name from audit_schemas) and c.relkind in ('v', 'm')
  ),
  'expected_functions', (
    select jsonb_agg(jsonb_build_object(
      'signature', f.signature, 'exists', p.oid is not null,
      'owner', pg_get_userbyid(p.proowner), 'security_definer', p.prosecdef,
      'configuration', p.proconfig,
      'effective_execute_roles', array(select er.rolname from effective_roles er
        where has_function_privilege(er.oid, f.function_id, 'EXECUTE') order by er.rolname),
      'definition', pg_get_functiondef(p.oid)
    ) order by f.signature)
    from functions f left join pg_proc p on p.oid = f.function_id
  ),
  'identity_bodies_match_ignoring_whitespace', (
    select case when count(*) = 2 then count(distinct body_without_spaces) = 1 end
    from identity_definitions
  )
) as cutover_audit;
