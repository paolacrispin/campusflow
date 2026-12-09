-- #59 · Revisión de servidor y eliminación lógica de tareas (parte aditiva).
--
-- Depende de 202612080001 (#26) y 202612090001 (#28). No retira permisos del
-- cliente actual: el corte (sin UPDATE/DELETE directos) está en
-- 202612090003_tasks_cutover.sql y se aplica junto con el cliente de Tareas.
--
-- Qué hace:
--   1. Columnas `revision` (entero gestionado por el servidor) y `deleted_at`.
--   2. Trigger: el alta fija revisión 1, sin marca de eliminación y fechas del
--      servidor; toda actualización confirmada incrementa la revisión; una
--      tarea eliminada no se modifica; solo las RPCs pueden marcar
--      `deleted_at`.
--   3. Lecturas: las tareas eliminadas, y sus decisiones, valoraciones y
--      sesiones, dejan de ser visibles para `authenticated`, también por acceso
--      directo. No se pueden registrar sesiones nuevas sobre ellas.
--   4. RPCs patch_task, set_task_status y soft_delete_task: bloquean la tarea
--      (FOR UPDATE) y comparan la revisión vista por el usuario.
--   5. Las RPCs de #26 y #28 exigen tarea activa para operaciones nuevas; un
--      reintento idéntico sigue devolviendo su recibo.
--
-- Errores (SQLSTATE propio, sin datos internos):
--   CFA01 sin sesión · CFA02 ID inválido · CFA03 minutos inválidos
--   CFA04 tarea inexistente, ajena o eliminada · CFA06 valor inválido
--   CFA07 revisión obsoleta · CFA08 el estimado queda bajo el saldo sin ajuste
--
-- Pendiente de decisión: plazo de retención y purga definitiva (docs/11).

begin;

-- 1 · Columnas -------------------------------------------------------------------
alter table public.tasks
  add column revision integer not null default 1 check (revision >= 1),
  add column deleted_at timestamptz;

-- 2 · Escrituras controladas por el servidor -------------------------------------
create or replace function private.tasks_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.revision := 1;
    new.deleted_at := null;
    new.created_at := now();
    new.updated_at := now();
    return new;
  end if;

  if old.deleted_at is not null then
    raise exception 'not found' using errcode = 'CFA04';
  end if;
  -- Solo las RPCs (dueño campusflow_interactions) eliminan lógicamente.
  if current_user <> 'campusflow_interactions' then
    new.deleted_at := old.deleted_at;
  end if;
  new.id := old.id;
  new.user_id := old.user_id;
  new.created_at := old.created_at;
  new.revision := old.revision + 1;
  new.updated_at := now();
  return new;
end;
$$;
revoke all on function private.tasks_before_write() from public, anon, authenticated;

create trigger tasks_before_write
  before insert or update on public.tasks
  for each row execute function private.tasks_before_write();

-- 3 · Lecturas sin tareas eliminadas ----------------------------------------------
drop policy tasks_own on public.tasks;
create policy tasks_select_active on public.tasks
  for select to authenticated
  using ((select auth.uid()) = user_id and deleted_at is null);
create policy tasks_insert_own on public.tasks
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
-- Rutas anteriores al corte: solo sobre tareas activas propias.
create policy tasks_update_active on public.tasks
  for update to authenticated
  using ((select auth.uid()) = user_id and deleted_at is null)
  with check ((select auth.uid()) = user_id);
create policy tasks_delete_active on public.tasks
  for delete to authenticated
  using ((select auth.uid()) = user_id and deleted_at is null);

-- Columnas calificadas: dentro de la subconsulta, `user_id` sería el de tasks.
drop policy recommendation_feedback_own on public.recommendation_feedback;
create policy recommendation_feedback_select_active on public.recommendation_feedback
  for select to authenticated
  using ((select auth.uid()) = user_id
         and exists (select 1 from public.tasks t
                      where t.id = recommendation_feedback.task_id
                        and t.user_id = recommendation_feedback.user_id
                        and t.deleted_at is null));

drop policy study_sessions_own on public.study_sessions;
create policy study_sessions_active on public.study_sessions
  for all to authenticated
  using ((select auth.uid()) = user_id
         and exists (select 1 from public.tasks t
                      where t.id = study_sessions.task_id
                        and t.user_id = study_sessions.user_id
                        and t.deleted_at is null))
  with check ((select auth.uid()) = user_id
              and exists (select 1 from public.tasks t
                           where t.id = study_sessions.task_id
                             and t.user_id = study_sessions.user_id
                             and t.deleted_at is null));

-- 4 · Permisos del rol dedicado ----------------------------------------------------
grant update (subject_id, title, due_at, priority, estimated_minutes,
              remaining_minutes, divisible, status, deleted_at)
  on public.tasks to campusflow_interactions;
-- #26 solo bloqueaba; ahora el rol también actualiza tareas propias.
drop policy tasks_interactions_lock on public.tasks;
create policy tasks_interactions_update on public.tasks
  for update to campusflow_interactions
  using ((select private.request_user_id()) = user_id)
  with check ((select private.request_user_id()) = user_id);

-- 5 · RPCs de Tareas ---------------------------------------------------------------
-- Edición parcial. Claves admitidas en p_patch: title, subject_id (null
-- desvincula), due_at, priority, estimated_minutes, divisible y
-- remaining_minutes (ajuste explícito del saldo).
create or replace function public.patch_task(
  p_task_id uuid,
  p_expected_revision integer,
  p_patch jsonb
)
returns setof public.tasks
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := private.request_user_id();
  v_task public.tasks%rowtype;
  v_estimated integer;
  v_remaining integer;
  v_title text;
  v_priority integer;
begin
  if v_user is null then
    raise exception 'unauthenticated' using errcode = 'CFA01';
  end if;
  if p_task_id is null then
    raise exception 'invalid id' using errcode = 'CFA02';
  end if;
  if p_expected_revision is null or p_expected_revision < 1
     or p_patch is null or jsonb_typeof(p_patch) <> 'object'
     or p_patch = '{}'::jsonb
     or exists (select 1 from jsonb_object_keys(p_patch) k
                 where k not in ('title', 'subject_id', 'due_at', 'priority',
                                 'estimated_minutes', 'divisible',
                                 'remaining_minutes'))
     -- Solo subject_id admite null (desvincular la materia).
     or exists (select 1 from jsonb_each(p_patch) e
                 where e.value = 'null'::jsonb and e.key <> 'subject_id') then
    raise exception 'invalid value' using errcode = 'CFA06';
  end if;

  select t.* into v_task from public.tasks t
   where t.id = p_task_id and t.user_id = v_user and t.deleted_at is null
     for update;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;
  if v_task.revision <> p_expected_revision then
    raise exception 'stale revision' using errcode = 'CFA07';
  end if;

  begin
    v_estimated := coalesce((p_patch ->> 'estimated_minutes')::integer,
                            v_task.estimated_minutes);
    v_remaining := (p_patch ->> 'remaining_minutes')::integer;
    v_title := case when p_patch ? 'title' then btrim(p_patch ->> 'title')
                    else v_task.title end;
    v_priority := coalesce((p_patch ->> 'priority')::integer, v_task.priority);
    if p_patch ? 'due_at' then
      v_task.due_at := (p_patch ->> 'due_at')::timestamptz;
    end if;
    if p_patch ? 'divisible' then
      v_task.divisible := (p_patch ->> 'divisible')::boolean;
    end if;
    if p_patch ? 'subject_id' then
      v_task.subject_id := (p_patch ->> 'subject_id')::uuid;
    end if;
  exception when invalid_text_representation or invalid_datetime_format
           or datetime_field_overflow or numeric_value_out_of_range then
    raise exception 'invalid value' using errcode = 'CFA06';
  end;

  if v_title is null or v_title = '' or v_priority not between 1 and 3
     or (p_patch ? 'due_at' and v_task.due_at is null)
     or (p_patch ? 'divisible' and v_task.divisible is null) then
    raise exception 'invalid value' using errcode = 'CFA06';
  end if;
  if v_estimated is null or v_estimated <= 0
     or (p_patch ? 'remaining_minutes'
         and (v_remaining is null or v_remaining < 0 or v_remaining > v_estimated)) then
    raise exception 'invalid minutes' using errcode = 'CFA03';
  end if;
  -- Sin ajuste explícito, el saldo vigente se conserva y debe caber.
  if not p_patch ? 'remaining_minutes' then
    if v_estimated < v_task.remaining_minutes then
      raise exception 'remaining adjustment required' using errcode = 'CFA08';
    end if;
    v_remaining := v_task.remaining_minutes;
  end if;

  begin
    return query
    update public.tasks t
       set title = v_title,
           subject_id = v_task.subject_id,
           due_at = v_task.due_at,
           priority = v_priority,
           estimated_minutes = v_estimated,
           remaining_minutes = v_remaining,
           divisible = v_task.divisible
     where t.id = p_task_id and t.user_id = v_user
    returning t.*;
  exception when foreign_key_violation then
    -- Materia inexistente o ajena.
    raise exception 'invalid value' using errcode = 'CFA06';
  end;
end;
$$;

-- Completar ('done') o reabrir ('pending'). No cambia el saldo.
create or replace function public.set_task_status(
  p_task_id uuid,
  p_expected_revision integer,
  p_status text
)
returns setof public.tasks
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := private.request_user_id();
  v_revision integer;
begin
  if v_user is null then
    raise exception 'unauthenticated' using errcode = 'CFA01';
  end if;
  if p_task_id is null then
    raise exception 'invalid id' using errcode = 'CFA02';
  end if;
  if p_expected_revision is null or p_expected_revision < 1
     or p_status is null or p_status not in ('pending', 'done') then
    raise exception 'invalid value' using errcode = 'CFA06';
  end if;

  select t.revision into v_revision from public.tasks t
   where t.id = p_task_id and t.user_id = v_user and t.deleted_at is null
     for update;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;
  if v_revision <> p_expected_revision then
    raise exception 'stale revision' using errcode = 'CFA07';
  end if;

  return query
  update public.tasks t set status = p_status
   where t.id = p_task_id and t.user_id = v_user
  returning t.*;
end;
$$;

-- Eliminación lógica, tras la confirmación de HU-05 en la UI.
create or replace function public.soft_delete_task(
  p_task_id uuid,
  p_expected_revision integer
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := private.request_user_id();
  v_revision integer;
begin
  if v_user is null then
    raise exception 'unauthenticated' using errcode = 'CFA01';
  end if;
  if p_task_id is null then
    raise exception 'invalid id' using errcode = 'CFA02';
  end if;
  if p_expected_revision is null or p_expected_revision < 1 then
    raise exception 'invalid value' using errcode = 'CFA06';
  end if;

  select t.revision into v_revision from public.tasks t
   where t.id = p_task_id and t.user_id = v_user and t.deleted_at is null
     for update;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;
  if v_revision <> p_expected_revision then
    raise exception 'stale revision' using errcode = 'CFA07';
  end if;

  update public.tasks t set deleted_at = now()
   where t.id = p_task_id and t.user_id = v_user;
end;
$$;

-- 6 · #26 y #28: tarea activa para operaciones nuevas --------------------------------
-- Mismo cuerpo que en 202612080001 y 202612090001, con la condición
-- `deleted_at is null` en el bloqueo de la tarea. CREATE OR REPLACE conserva
-- dueño y permisos, pero exige actuar como el dueño: el usuario de la
-- migración tiene SET (sin INHERIT) sobre el rol dedicado, que necesita CREATE
-- en el esquema solo durante este paso.
grant create on schema public to campusflow_interactions;
set local role campusflow_interactions;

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

  perform pg_advisory_xact_lock(
    hashtextextended(v_user::text || ':decision:' || p_operation_id::text, 0));

  -- Recibo primero: un reintento funciona aunque la tarea esté eliminada.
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

  -- Orden de bloqueos: tarea → decisión. Tarea activa (#59), bajo el mismo
  -- bloqueo que usa la eliminación.
  perform 1 from public.tasks t
   where t.id = p_task_id and t.user_id = v_user and t.deleted_at is null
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

create or replace function public.rate_recommendation(
  p_operation_id uuid,
  p_decision_id uuid,
  p_useful boolean
)
returns table (
  decision_id uuid,
  useful boolean
)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_user uuid := private.request_user_id();
  v_receipt private.interaction_receipts%rowtype;
  v_task_id uuid;
begin
  if v_user is null then
    raise exception 'unauthenticated' using errcode = 'CFA01';
  end if;
  if p_operation_id is null or p_decision_id is null then
    raise exception 'invalid id' using errcode = 'CFA02';
  end if;
  if p_useful is null then
    raise exception 'invalid useful' using errcode = 'CFA06';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended(v_user::text || ':feedback:' || p_operation_id::text, 0));

  -- Recibo primero: un reintento funciona aunque la tarea esté eliminada.
  select r.* into v_receipt
    from private.interaction_receipts r
   where r.user_id = v_user and r.kind = 'feedback'
     and r.operation_id = p_operation_id;
  if found then
    if v_receipt.decision_id = p_decision_id
       and v_receipt.useful = p_useful then
      return query select v_receipt.decision_id, v_receipt.useful;
      return;
    end if;
    raise exception 'operation conflict' using errcode = 'CFA05';
  end if;

  select f.task_id into v_task_id
    from public.recommendation_feedback f
   where f.id = p_decision_id and f.user_id = v_user;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;

  -- Orden de bloqueos: tarea → decisión. Tarea activa (#59).
  perform 1 from public.tasks t
   where t.id = v_task_id and t.user_id = v_user and t.deleted_at is null
     for share;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;

  update public.recommendation_feedback f
     set useful = p_useful
   where f.id = p_decision_id and f.user_id = v_user;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;

  insert into private.interaction_receipts
    (user_id, kind, operation_id, decision_id, task_id, useful)
  values (v_user, 'feedback', p_operation_id, p_decision_id, v_task_id, p_useful);

  return query select p_decision_id, p_useful;
end;
$$;

reset role;
revoke create on schema public from campusflow_interactions;

-- 7 · Permisos y dueño de las RPCs nuevas -----------------------------------------
-- Permisos ANTES de cambiar el dueño (un REVOKE solo retira concesiones del
-- mismo otorgante).
revoke all on function public.patch_task(uuid, integer, jsonb) from public, anon, authenticated;
revoke all on function public.set_task_status(uuid, integer, text) from public, anon, authenticated;
revoke all on function public.soft_delete_task(uuid, integer) from public, anon, authenticated;
grant execute on function public.patch_task(uuid, integer, jsonb) to authenticated;
grant execute on function public.set_task_status(uuid, integer, text) to authenticated;
grant execute on function public.soft_delete_task(uuid, integer) to authenticated;
grant create on schema public to campusflow_interactions;
alter function public.patch_task(uuid, integer, jsonb) owner to campusflow_interactions;
alter function public.set_task_status(uuid, integer, text) owner to campusflow_interactions;
alter function public.soft_delete_task(uuid, integer) owner to campusflow_interactions;
revoke create on schema public from campusflow_interactions;

-- 8 · Comprobaciones de permisos efectivos (abortan la migración si fallan) --------
do $$
declare
  f text;
begin
  foreach f in array array[
    'public.patch_task(uuid, integer, jsonb)',
    'public.set_task_status(uuid, integer, text)',
    'public.soft_delete_task(uuid, integer)',
    'public.record_recommendation_decision(uuid, uuid, timestamptz, integer, text)',
    'public.rate_recommendation(uuid, uuid, boolean)'
  ] loop
    if has_function_privilege('anon', f, 'execute') then
      raise exception '#59: anon puede ejecutar %', f;
    end if;
    if not has_function_privilege('authenticated', f, 'execute') then
      raise exception '#59: authenticated no puede ejecutar %', f;
    end if;
    if (select p.proowner::regrole::text from pg_proc p
         where p.oid = f::regprocedure) <> 'campusflow_interactions' then
      raise exception '#59: % no pertenece al rol dedicado', f;
    end if;
  end loop;
  if has_function_privilege('authenticated', 'private.tasks_before_write()', 'execute') then
    raise exception '#59: authenticated puede ejecutar el trigger directamente';
  end if;
  if has_column_privilege('campusflow_interactions', 'public.tasks', 'revision', 'update')
     or has_column_privilege('campusflow_interactions', 'public.tasks', 'user_id', 'update') then
    raise exception '#59: el rol dedicado puede cambiar revisión o dueño';
  end if;
  if has_table_privilege('anon', 'public.tasks', 'select, insert, update, delete') then
    raise exception '#59: anon tiene acceso a tasks';
  end if;
  if has_schema_privilege('campusflow_interactions', 'public', 'create') then
    raise exception '#59: el rol dedicado conserva CREATE en public';
  end if;
  if exists (select 1 from pg_roles where rolname = 'campusflow_interactions'
              and (rolbypassrls or rolsuper or rolcanlogin)) then
    raise exception '#59: el rol dedicado tiene atributos privilegiados';
  end if;
end $$;

commit;
