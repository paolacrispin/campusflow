-- HU-11 / #12 · Sesiones de estudio con descuento atómico del saldo.
--
-- Depende de 202612080001 (#26) y 202612090002 (#59): reutiliza el rol
-- dedicado campusflow_interactions, private.request_user_id(), la revisión de
-- servidor (el trigger de tasks la incrementa al descontar) y la eliminación
-- lógica.
--
-- Qué hace:
--   1. study_sessions: clave de operación única por usuario, vínculo opcional
--      con una decisión (FK compuesta a recommendation_feedback de #26), saldo
--      posterior confirmado e índice de historial.
--   2. RPC public.record_study_session: recibo previo → mismo resultado o
--      operationConflict, aunque la tarea esté completada o eliminada;
--      operación nueva → bloquea la tarea activa propia (FOR UPDATE) y luego la
--      decisión (FOR SHARE), valida, guarda la sesión y descuenta en la misma
--      transacción. Con saldo cero la tarea sigue pendiente.
--   3. Sin DML directo sobre study_sessions: solo lectura filtrada por RLS.
--
-- Errores de la RPC (SQLSTATE propio, sin datos internos):
--   CFA01 sin sesión · CFA02 ID inválido · CFA03 minutos inválidos
--   CFA04 tarea o decisión inexistente, ajena, eliminada o de otra tarea
--   CFA05 clave usada con otra carga · CFA09 tarea completada
--   CFA10 minutos mayores que el saldo · CFA11 decisión no aceptada
--   CFA12 intervalo inválido

begin;

-- 1 · Columnas, restricciones e índice --------------------------------------------
-- Filas anteriores (si las hay) quedan sin clave de operación: la unicidad
-- ignora los nulos y la RPC siempre la fija.
alter table public.study_sessions
  add column operation_id uuid,
  add column recommendation_decision_id uuid,
  add column remaining_minutes_after integer check (remaining_minutes_after >= 0),
  add constraint study_sessions_operation_key unique (user_id, operation_id),
  add constraint study_sessions_decision_fkey
    foreign key (recommendation_decision_id, task_id, user_id)
    references public.recommendation_feedback (id, task_id, user_id);
create index study_sessions_history_idx
  on public.study_sessions (user_id, task_id, started_at desc, id);

-- 2 · Permisos mínimos del rol dedicado ---------------------------------------------
grant select, insert (user_id, task_id, started_at, ended_at, minutes_worked,
                      operation_id, recommendation_decision_id,
                      remaining_minutes_after)
  on public.study_sessions to campusflow_interactions;
-- Ve también sesiones de tareas eliminadas: necesario para devolver recibos.
create policy study_sessions_interactions on public.study_sessions
  for all to campusflow_interactions
  using ((select private.request_user_id()) = user_id)
  with check ((select private.request_user_id()) = user_id);

-- 3 · RPC de sesión -------------------------------------------------------------------
create or replace function public.record_study_session(
  p_operation_id uuid,
  p_task_id uuid,
  p_started_at timestamptz,
  p_ended_at timestamptz,
  p_minutes_worked integer,
  p_recommendation_decision_id uuid
)
returns table (
  id uuid,
  task_id uuid,
  started_at timestamptz,
  ended_at timestamptz,
  minutes_worked integer,
  recommendation_decision_id uuid,
  remaining_minutes integer
)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user uuid := private.request_user_id();
  v_prev public.study_sessions%rowtype;
  v_remaining integer;
  v_status text;
  v_decision text;
  v_id uuid;
begin
  if v_user is null then
    raise exception 'unauthenticated' using errcode = 'CFA01';
  end if;
  if p_operation_id is null or p_task_id is null then
    raise exception 'invalid id' using errcode = 'CFA02';
  end if;
  if p_minutes_worked is null or p_minutes_worked <= 0 then
    raise exception 'invalid minutes' using errcode = 'CFA03';
  end if;
  if p_started_at is null or p_ended_at is null or p_ended_at <= p_started_at then
    raise exception 'invalid interval' using errcode = 'CFA12';
  end if;

  -- Serializa reintentos simultáneos de la misma clave.
  perform pg_advisory_xact_lock(
    hashtextextended(v_user::text || ':session:' || p_operation_id::text, 0));

  -- Recibo primero: no revalida saldo, estado ni aceptación, y funciona aunque
  -- la tarea esté completada o eliminada. No incrementa la revisión.
  select s.* into v_prev
    from public.study_sessions s
   where s.user_id = v_user and s.operation_id = p_operation_id;
  if found then
    if v_prev.task_id = p_task_id
       and v_prev.started_at = p_started_at
       and v_prev.ended_at = p_ended_at
       and v_prev.minutes_worked = p_minutes_worked
       and v_prev.recommendation_decision_id is not distinct from p_recommendation_decision_id then
      return query select v_prev.id, v_prev.task_id, v_prev.started_at,
        v_prev.ended_at, v_prev.minutes_worked,
        v_prev.recommendation_decision_id, v_prev.remaining_minutes_after;
      return;
    end if;
    raise exception 'operation conflict' using errcode = 'CFA05';
  end if;

  -- Orden de bloqueos: tarea → decisión (igual que #26, #28 y #59). FOR UPDATE
  -- serializa sesiones, ediciones, cierre y eliminación de la misma tarea.
  select t.remaining_minutes, t.status into v_remaining, v_status
    from public.tasks t
   where t.id = p_task_id and t.user_id = v_user and t.deleted_at is null
     for update;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;
  if v_status = 'done' then
    raise exception 'task completed' using errcode = 'CFA09';
  end if;

  if p_recommendation_decision_id is not null then
    -- FOR SHARE impide cambiar la decisión mientras se valida.
    select f.decision into v_decision
      from public.recommendation_feedback f
     where f.id = p_recommendation_decision_id and f.user_id = v_user
       and f.task_id = p_task_id
       for share;
    if not found then
      raise exception 'not found' using errcode = 'CFA04';
    end if;
    if v_decision <> 'accepted' then
      raise exception 'ineligible decision' using errcode = 'CFA11';
    end if;
  end if;

  if p_minutes_worked > v_remaining then
    raise exception 'insufficient remaining' using errcode = 'CFA10';
  end if;

  insert into public.study_sessions as s
    (user_id, task_id, started_at, ended_at, minutes_worked, operation_id,
     recommendation_decision_id, remaining_minutes_after)
  values (v_user, p_task_id, p_started_at, p_ended_at, p_minutes_worked,
          p_operation_id, p_recommendation_decision_id,
          v_remaining - p_minutes_worked)
  returning s.id into v_id;

  -- Solo el saldo: el estado sigue pendiente aunque llegue a cero. El trigger
  -- de #59 incrementa la revisión.
  update public.tasks t
     set remaining_minutes = v_remaining - p_minutes_worked
   where t.id = p_task_id and t.user_id = v_user;

  return query select v_id, p_task_id, p_started_at, p_ended_at,
    p_minutes_worked, p_recommendation_decision_id,
    v_remaining - p_minutes_worked;
end;
$$;

-- Permisos ANTES de cambiar el dueño (un REVOKE solo retira concesiones del
-- mismo otorgante).
revoke all on function public.record_study_session(uuid, uuid, timestamptz, timestamptz, integer, uuid)
  from public, anon, authenticated;
grant execute on function public.record_study_session(uuid, uuid, timestamptz, timestamptz, integer, uuid)
  to authenticated;
grant create on schema public to campusflow_interactions;
alter function public.record_study_session(uuid, uuid, timestamptz, timestamptz, integer, uuid)
  owner to campusflow_interactions;
revoke create on schema public from campusflow_interactions;

-- 4 · Sin DML directo sobre sesiones ------------------------------------------------
revoke all on public.study_sessions from anon, authenticated;
grant select on public.study_sessions to authenticated;
-- La política de #59 cubría todas las operaciones; ahora solo queda la lectura
-- de sesiones de tareas activas.
drop policy study_sessions_active on public.study_sessions;
create policy study_sessions_select_active on public.study_sessions
  for select to authenticated
  using ((select auth.uid()) = user_id
         and exists (select 1 from public.tasks t
                      where t.id = study_sessions.task_id
                        and t.user_id = study_sessions.user_id
                        and t.deleted_at is null));

-- 5 · Comprobaciones de permisos efectivos (abortan la migración si fallan) --------
do $$
declare
  f constant text :=
    'public.record_study_session(uuid, uuid, timestamptz, timestamptz, integer, uuid)';
begin
  if has_function_privilege('anon', f, 'execute') then
    raise exception 'HU11: anon puede ejecutar la RPC';
  end if;
  if not has_function_privilege('authenticated', f, 'execute') then
    raise exception 'HU11: authenticated no puede ejecutar la RPC';
  end if;
  if (select p.proowner::regrole::text from pg_proc p where p.oid = f::regprocedure)
     <> 'campusflow_interactions' then
    raise exception 'HU11: la RPC no pertenece al rol dedicado';
  end if;
  if has_table_privilege('authenticated', 'public.study_sessions',
       'insert, update, delete, truncate, references, trigger') then
    raise exception 'HU11: authenticated conserva escrituras directas sobre study_sessions';
  end if;
  if not has_table_privilege('authenticated', 'public.study_sessions', 'select') then
    raise exception 'HU11: authenticated perdió la lectura de study_sessions';
  end if;
  if has_table_privilege('campusflow_interactions', 'public.study_sessions',
       'update, delete, truncate') then
    raise exception 'HU11: el rol dedicado puede modificar o borrar sesiones';
  end if;
  if has_schema_privilege('campusflow_interactions', 'public', 'create') then
    raise exception 'HU11: el rol dedicado conserva CREATE en public';
  end if;
  if exists (select 1 from pg_roles where rolname = 'campusflow_interactions'
              and (rolbypassrls or rolsuper or rolcanlogin)) then
    raise exception 'HU11: el rol dedicado tiene atributos privilegiados';
  end if;
end $$;

commit;
