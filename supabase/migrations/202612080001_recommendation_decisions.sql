-- HU-10 / #26 · Persistencia de decisiones sobre recomendaciones.
-- DESARROLLO: revisar y aplicar de forma consciente (requiere revisión de la líder).
-- Contrato: docs/11_STUDY_INTERACTIONS.md (HU-10) y docs/handoff/issue-26.md.
--
-- Qué hace:
--   1. Audita duplicados de identidad en recommendation_feedback. Si los hay,
--      se detiene: no adivina qué fila conservar (ver docs/11, punto 1).
--   2. Unicidad por (user_id, task_id, suggested_start_at, suggested_minutes)
--      y clave (id, task_id, user_id) como destino de la FK de sesiones (#12).
--   3. Registro privado de recibos private.interaction_receipts, con clave
--      (usuario, tipo, operación). Tipo 'decision' (#26) y 'feedback' (#28).
--   4. RPC public.record_recommendation_decision: el usuario sale de
--      la sesión (private.request_user_id(), copia de auth.uid()); recibo previo → mismo resultado o operationConflict;
--      operación nueva → bloquea la tarea propia (FOR SHARE, el mismo bloqueo
--      que chocará con la edición/eliminación de #59) y hace upsert que solo
--      cambia `decision`. Recibo y efecto en la misma transacción.
--   5. Rol dedicado campusflow_interactions (NOLOGIN, sin BYPASSRLS, sin
--      propiedad de tablas) como dueño de la RPC, con permisos mínimos.
--   6. Retira todos los privilegios directos de anon y authenticated sobre
--      recommendation_feedback (incluido TRUNCATE); queda la lectura por RLS.
--
-- Errores de la RPC (SQLSTATE propio, sin datos internos):
--   CFA01 sin sesión · CFA02 ID inválido · CFA03 minutos inválidos
--   CFA04 tarea inexistente o ajena · CFA05 clave usada con otra carga
--   CFA06 valor de decisión inválido
--
-- Pendiente en #59: añadir la condición de tarea activa (no eliminada) en el
-- SELECT ... FOR SHARE marcado abajo y en la lectura por RLS.

begin;

-- 1 · Auditoría de duplicados ------------------------------------------------
do $$
declare
  v_groups integer;
begin
  select count(*) into v_groups
    from (select 1
            from public.recommendation_feedback
           group by user_id, task_id, suggested_start_at, suggested_minutes
          having count(*) > 1) d;
  if v_groups > 0 then
    raise exception
      'HU10: % recomendaciones tienen filas duplicadas. Acordar con la líder qué fila conservar antes de migrar.',
      v_groups;
  end if;
end $$;

-- 2 · Restricciones de identidad ----------------------------------------------
alter table public.recommendation_feedback
  add constraint recommendation_feedback_identity_key
    unique (user_id, task_id, suggested_start_at, suggested_minutes),
  add constraint recommendation_feedback_id_task_user_key
    unique (id, task_id, user_id);

-- 3 · Rol dedicado y registro privado de recibos --------------------------------
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'campusflow_interactions') then
    create role campusflow_interactions nologin nosuperuser nocreatedb
      nocreaterole noinherit nobypassrls;
  end if;
end $$;
-- Necesario para poder asignarle la propiedad de la función (PostgreSQL 16+
-- exige SET; sin INHERIT el usuario actual no adquiere sus permisos).
grant campusflow_interactions to current_user with set true, inherit false;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table if not exists private.interaction_receipts (
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('decision', 'feedback')),
  operation_id uuid not null,
  decision_id uuid not null,
  task_id uuid not null,
  -- Carga normalizada de 'decision'.
  suggested_start_at timestamptz,
  suggested_minutes integer,
  decision text check (decision in ('accepted', 'rejected')),
  -- Carga de 'feedback' (#28).
  useful boolean,
  created_at timestamptz not null default now(),
  primary key (user_id, kind, operation_id),
  foreign key (decision_id, task_id, user_id)
    references public.recommendation_feedback(id, task_id, user_id),
  check (
    (kind = 'decision' and suggested_start_at is not null
      and suggested_minutes > 0 and decision is not null and useful is null)
    or (kind = 'feedback' and useful is not null and suggested_start_at is null
      and suggested_minutes is null and decision is null)
  )
);
create index if not exists interaction_receipts_decision_idx
  on private.interaction_receipts (decision_id, task_id, user_id);
alter table private.interaction_receipts enable row level security;
revoke all on private.interaction_receipts from public, anon, authenticated;

-- Usuario de la sesión. Copia exacta de auth.uid() de Supabase: el rol
-- dedicado no puede recibir USAGE sobre el esquema `auth` (lo administra
-- supabase_admin). La equivalencia se comprueba al final de la migración.
create or replace function private.request_user_id()
returns uuid
language sql
stable
set search_path = ''
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
  )::uuid
$$;
revoke all on function private.request_user_id() from public, anon, authenticated;

-- 4 · Permisos mínimos del rol dedicado -----------------------------------------
grant usage on schema public, private to campusflow_interactions;
grant execute on function private.request_user_id() to campusflow_interactions;
-- FOR SHARE exige privilegio UPDATE en al menos una columna; la función no
-- actualiza tareas, solo las bloquea.
grant select, update (updated_at) on public.tasks to campusflow_interactions;
grant select, insert (user_id, task_id, suggested_start_at, suggested_minutes, decision),
      update (decision)
  on public.recommendation_feedback to campusflow_interactions;
grant select, insert on private.interaction_receipts to campusflow_interactions;

create policy tasks_interactions_select on public.tasks
  for select to campusflow_interactions
  using ((select private.request_user_id()) = user_id);
create policy tasks_interactions_lock on public.tasks
  for update to campusflow_interactions
  using ((select private.request_user_id()) = user_id) with check (false);
create policy recommendation_feedback_interactions on public.recommendation_feedback
  for all to campusflow_interactions
  using ((select private.request_user_id()) = user_id) with check ((select private.request_user_id()) = user_id);
create policy interaction_receipts_own on private.interaction_receipts
  for all to campusflow_interactions
  using ((select private.request_user_id()) = user_id) with check ((select private.request_user_id()) = user_id);

-- 5 · RPC de decisión -----------------------------------------------------------
create or replace function public.record_recommendation_decision(
  p_operation_id uuid,
  p_task_id uuid,
  p_suggested_start_at timestamptz,
  p_suggested_minutes integer,
  p_decision text
)
returns table (
  id uuid,
  task_id uuid,
  suggested_start_at timestamptz,
  suggested_minutes integer,
  decision text
)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user uuid := private.request_user_id();
  v_receipt private.interaction_receipts%rowtype;
  v_id uuid;
begin
  if v_user is null then
    raise exception 'unauthenticated' using errcode = 'CFA01';
  end if;
  if p_operation_id is null or p_task_id is null then
    raise exception 'invalid id' using errcode = 'CFA02';
  end if;
  if p_suggested_start_at is null or p_suggested_minutes is null
     or p_suggested_minutes <= 0 then
    raise exception 'invalid minutes' using errcode = 'CFA03';
  end if;
  if p_decision is null or p_decision not in ('accepted', 'rejected') then
    raise exception 'invalid decision' using errcode = 'CFA06';
  end if;

  -- Serializa reintentos simultáneos de la misma clave.
  perform pg_advisory_xact_lock(
    hashtextextended(v_user::text || ':decision:' || p_operation_id::text, 0));

  -- Recibo primero: un reintento devuelve el resultado histórico aunque la
  -- decisión haya cambiado después (o la tarea ya no esté activa, #59).
  select r.* into v_receipt
    from private.interaction_receipts r
   where r.user_id = v_user and r.kind = 'decision'
     and r.operation_id = p_operation_id;
  if found then
    if v_receipt.task_id = p_task_id
       and v_receipt.suggested_start_at = p_suggested_start_at
       and v_receipt.suggested_minutes = p_suggested_minutes
       and v_receipt.decision = p_decision then
      return query select v_receipt.decision_id, v_receipt.task_id,
        v_receipt.suggested_start_at, v_receipt.suggested_minutes,
        v_receipt.decision;
      return;
    end if;
    raise exception 'operation conflict' using errcode = 'CFA05';
  end if;

  -- Orden de bloqueos: tarea → decisión (igual que #12).
  -- #59: añadir aquí la condición de tarea activa.
  perform 1 from public.tasks t
   where t.id = p_task_id and t.user_id = v_user
     for share;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;

  insert into public.recommendation_feedback as f
    (user_id, task_id, suggested_start_at, suggested_minutes, decision)
  values (v_user, p_task_id, p_suggested_start_at, p_suggested_minutes, p_decision)
  on conflict on constraint recommendation_feedback_identity_key
    do update set decision = excluded.decision
  returning f.id into v_id;

  insert into private.interaction_receipts
    (user_id, kind, operation_id, decision_id, task_id,
     suggested_start_at, suggested_minutes, decision)
  values (v_user, 'decision', p_operation_id, v_id, p_task_id,
          p_suggested_start_at, p_suggested_minutes, p_decision);

  return query select v_id, p_task_id, p_suggested_start_at,
    p_suggested_minutes, p_decision;
end;
$$;

-- Permisos ANTES de cambiar el dueño: un REVOKE solo retira concesiones del
-- mismo otorgante, y Supabase concede EXECUTE a anon por defecto.
revoke all on function public.record_recommendation_decision(uuid, uuid, timestamptz, integer, text)
  from public, anon, authenticated;
grant execute on function public.record_recommendation_decision(uuid, uuid, timestamptz, integer, text)
  to authenticated;
-- Cambiar el dueño exige que el nuevo dueño tenga CREATE en el esquema; se
-- concede solo para este paso y se retira enseguida.
grant create on schema public to campusflow_interactions;
alter function public.record_recommendation_decision(uuid, uuid, timestamptz, integer, text)
  owner to campusflow_interactions;
revoke create on schema public from campusflow_interactions;

-- 6 · Sin DML directo sobre decisiones ------------------------------------------
-- Supabase concede por defecto todos los privilegios (incluido TRUNCATE, que
-- ignora RLS); se dejan solo las lecturas, que siguen filtradas por RLS.
revoke all on public.recommendation_feedback from anon, authenticated;
grant select on public.recommendation_feedback to authenticated;

-- 7 · Comprobaciones de permisos efectivos (abortan la migración si fallan) ------
do $$
begin
  -- private.request_user_id() equivale a auth.uid() en todos los formatos.
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);
  if private.request_user_id() is not null or auth.uid() is not null then
    raise exception 'HU10: sin claims el usuario debe ser null';
  end if;
  perform set_config('request.jwt.claims',
    '{"sub":"00000000-0000-4000-a000-0000000000aa","role":"authenticated"}', true);
  if private.request_user_id() is distinct from auth.uid()
     or private.request_user_id() <> '00000000-0000-4000-a000-0000000000aa' then
    raise exception 'HU10: request_user_id() difiere de auth.uid() (claims)';
  end if;
  perform set_config('request.jwt.claim.sub', '00000000-0000-4000-a000-0000000000bb', true);
  if private.request_user_id() is distinct from auth.uid() then
    raise exception 'HU10: request_user_id() difiere de auth.uid() (claim.sub)';
  end if;
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);

  if not has_function_privilege('campusflow_interactions', 'private.request_user_id()', 'execute') then
    raise exception 'HU10: campusflow_interactions no puede leer el usuario de la sesión';
  end if;
  if has_function_privilege('authenticated', 'private.request_user_id()', 'execute') then
    raise exception 'HU10: authenticated puede ejecutar private.request_user_id()';
  end if;
  if has_table_privilege('authenticated', 'public.recommendation_feedback',
       'insert, update, delete, truncate, references, trigger') then
    raise exception 'HU10: authenticated conserva escrituras directas sobre recommendation_feedback';
  end if;
  if not has_table_privilege('authenticated', 'public.recommendation_feedback', 'select') then
    raise exception 'HU10: authenticated perdió la lectura de recommendation_feedback';
  end if;
  if has_function_privilege('anon',
       'public.record_recommendation_decision(uuid, uuid, timestamptz, integer, text)',
       'execute') then
    raise exception 'HU10: anon puede ejecutar la RPC';
  end if;
  if not has_function_privilege('authenticated',
       'public.record_recommendation_decision(uuid, uuid, timestamptz, integer, text)',
       'execute') then
    raise exception 'HU10: authenticated no puede ejecutar la RPC';
  end if;
  if has_schema_privilege('campusflow_interactions', 'public', 'create') then
    raise exception 'HU10: el rol dedicado conserva CREATE en public';
  end if;
  if exists (select 1 from pg_roles where rolname = 'campusflow_interactions'
              and (rolbypassrls or rolsuper or rolcanlogin)) then
    raise exception 'HU10: el rol dedicado tiene atributos privilegiados';
  end if;
end $$;

commit;
