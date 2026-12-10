-- #59 · Corte de permisos de Tareas. Candidato para revisión.
-- Mantener en pending/. Solo después de la autorización, trasladar a
-- migrations/ con un identificador posterior a 202612090004_study_sessions.sql
-- y a cualquier migración que ya esté aplicada en el entorno de destino.

begin;

revoke all on public.tasks from public, anon, authenticated;

-- Los grants de columna subsisten a un REVOKE de tabla. Limpiar todas las
-- columnas existentes, incluidas las anteriores a esta migración.
do $$
declare
  v_columns text;
begin
  select string_agg(format('%I', attname), ', ' order by attnum)
    into v_columns
    from pg_attribute
   where attrelid = 'public.tasks'::regclass and attnum > 0 and not attisdropped;

  execute format(
    'revoke all privileges (%s) on public.tasks from public, anon, authenticated',
    v_columns
  );
end $$;

grant select on public.tasks to authenticated;
grant insert (user_id, subject_id, title, due_at, priority, estimated_minutes,
              remaining_minutes, divisible, status)
  on public.tasks to authenticated;

drop policy if exists tasks_update_active on public.tasks;
drop policy if exists tasks_delete_active on public.tasks;

do $$
declare
  v_client name;
  v_relation regclass;
  v_column name;
  v_rpc regprocedure;
  v_dedicated constant oid := 'campusflow_interactions'::regrole;
  v_authenticated_insert constant text[] := array[
    'user_id', 'subject_id', 'title', 'due_at', 'priority', 'estimated_minutes',
    'remaining_minutes', 'divisible', 'status'
  ];
  v_dedicated_tasks_update constant text[] :=
    v_authenticated_insert[2:9] || array['updated_at', 'deleted_at'];
  v_feedback_insert constant text[] := array[
    'user_id', 'task_id', 'suggested_start_at', 'suggested_minutes', 'decision'
  ];
  v_sessions_insert constant text[] := array[
    'user_id', 'task_id', 'started_at', 'ended_at', 'minutes_worked',
    'operation_id', 'recommendation_decision_id', 'remaining_minutes_after'
  ];
  v_receipts constant regclass := 'private.interaction_receipts'::regclass;
  v_previous_sub constant text := coalesce(current_setting('request.jwt.claim.sub', true), '');
  v_previous_claims constant text := coalesce(current_setting('request.jwt.claims', true), '');
begin
  if exists (
    select 1 from pg_roles where oid = v_dedicated and
      (rolcanlogin or rolsuper or rolbypassrls or rolcreaterole or rolcreatedb or rolreplication)
  ) or exists (select 1 from pg_auth_members where member = v_dedicated)
    or has_schema_privilege(v_dedicated, 'public', 'create')
    or has_schema_privilege(v_dedicated, 'private', 'create') then
    raise exception '#59 corte: atributos, membresías o privilegios de esquema del rol dedicado';
  end if;

  -- has_*_privilege incluye las concesiones heredadas y las de PUBLIC.
  foreach v_relation in array array[
    'public.tasks'::regclass, 'public.recommendation_feedback'::regclass,
    'public.study_sessions'::regclass, v_receipts
  ] loop
    if not exists (
      select 1 from pg_class where oid = v_relation and relrowsecurity
        and relowner <> v_dedicated
    ) then
      raise exception '#59 corte: RLS o dueño inesperado en %', v_relation;
    end if;

    foreach v_client in array array['anon'::name, 'authenticated'::name] loop
      if exists (
        select 1 from pg_roles
         where oid <> v_client::regrole and pg_has_role(v_client, oid, 'SET')
           and (oid = v_dedicated or rolsuper or rolbypassrls
             or has_table_privilege(oid, v_relation, 'insert, update, delete, truncate, references, trigger, maintain')
             or has_any_column_privilege(oid, v_relation, 'insert, update, references'))
      ) or exists (
        select 1 from pg_class r join pg_roles p on p.rolname = v_client
         where r.oid = v_relation and (p.rolsuper or p.rolbypassrls
           or pg_has_role(p.oid, r.relowner, 'USAGE'))
      ) then
        raise exception '#59 corte: % puede asumir permisos incompatibles en %', v_client, v_relation;
      end if;

      if has_table_privilege(v_client, v_relation, 'insert, update, delete, truncate, references, trigger, maintain')
         or has_any_column_privilege(v_client, v_relation,
             'update, references, select with grant option, insert with grant option')
         or (has_table_privilege(v_client, v_relation, 'select') <>
             (v_client = 'authenticated' and v_relation <> v_receipts))
         or ((v_client = 'anon' or v_relation = v_receipts)
             and has_any_column_privilege(v_client, v_relation, 'select')) then
        raise exception '#59 corte: permisos efectivos inesperados de % en %', v_client, v_relation;
      end if;

      for v_column in
        select attname from pg_attribute
         where attrelid = v_relation and attnum > 0 and not attisdropped
      loop
        if has_column_privilege(v_client, v_relation, v_column, 'insert') <>
           (v_client = 'authenticated' and v_relation = 'public.tasks'::regclass
             and v_column = any(v_authenticated_insert)) then
          raise exception '#59 corte: INSERT inesperado de % en %.%', v_client, v_relation, v_column;
        end if;
      end loop;

      if has_schema_privilege(v_client, 'private', 'usage, create')
         or has_function_privilege(v_client, 'private.request_user_id()', 'execute')
         or has_function_privilege(v_client, 'private.tasks_before_write()', 'execute') then
        raise exception '#59 corte: % tiene acceso a objetos privados de interacciones', v_client;
      end if;
    end loop;

    if not has_table_privilege(v_dedicated, v_relation, 'select')
       or has_table_privilege(v_dedicated, v_relation, 'delete, update, truncate, references, trigger, maintain')
       or has_any_column_privilege(v_dedicated, v_relation, 'references')
       or (has_table_privilege(v_dedicated, v_relation, 'insert') <> (v_relation = v_receipts)) then
      raise exception '#59 corte: permisos de tabla inesperados del rol dedicado en %', v_relation;
    end if;

    for v_column in
      select attname from pg_attribute
       where attrelid = v_relation and attnum > 0 and not attisdropped
    loop
      if has_column_privilege(v_dedicated, v_relation, v_column, 'insert') <>
         (v_relation = v_receipts
           or (v_relation = 'public.recommendation_feedback'::regclass and v_column = any(v_feedback_insert))
           or (v_relation = 'public.study_sessions'::regclass and v_column = any(v_sessions_insert)))
         or has_column_privilege(v_dedicated, v_relation, v_column, 'update') <>
         ((v_relation = 'public.tasks'::regclass and v_column = any(v_dedicated_tasks_update))
           or (v_relation = 'public.recommendation_feedback'::regclass and v_column in ('decision', 'useful'))) then
        raise exception '#59 corte: permisos de columna inesperados del rol dedicado en %.%', v_relation, v_column;
      end if;
    end loop;
  end loop;

  foreach v_rpc in array array[
    'public.patch_task(uuid,integer,jsonb)'::regprocedure,
    'public.set_task_status(uuid,integer,text)'::regprocedure,
    'public.soft_delete_task(uuid,integer)'::regprocedure,
    'public.record_recommendation_decision(uuid,uuid,timestamptz,integer,text)'::regprocedure,
    'public.rate_recommendation(uuid,uuid,boolean)'::regprocedure,
    'public.record_study_session(uuid,uuid,timestamptz,timestamptz,integer,uuid)'::regprocedure
  ] loop
    if not exists (
      select 1 from pg_proc where oid = v_rpc and prosecdef and proowner = v_dedicated
        and proconfig @> array['search_path=""']
    ) or has_function_privilege('anon', v_rpc, 'execute')
      or not has_function_privilege('authenticated', v_rpc, 'execute') then
      raise exception '#59 corte: seguridad o concesiones inesperadas en %', v_rpc;
    end if;
  end loop;

  -- Contrastar las funciones instaladas en este entorno. No modificarlas.
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);
  if auth.uid() is not null or private.request_user_id() is not null then
    raise exception '#59 corte: identidad sin sesión inesperada';
  end if;
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-4000-a000-00000000059a","role":"authenticated"}', true);
  if auth.uid() is distinct from '00000000-0000-4000-a000-00000000059a'::uuid
     or auth.uid() is distinct from private.request_user_id() then
    raise exception '#59 corte: las funciones de identidad difieren con claims JSON';
  end if;
  perform set_config('request.jwt.claim.sub', '00000000-0000-4000-a000-00000000059b', true);
  if auth.uid() is distinct from '00000000-0000-4000-a000-00000000059b'::uuid
     or auth.uid() is distinct from private.request_user_id() then
    raise exception '#59 corte: las funciones de identidad difieren con claim.sub';
  end if;
  perform set_config('request.jwt.claim.sub', v_previous_sub, true);
  perform set_config('request.jwt.claims', v_previous_claims, true);
end $$;

commit;
