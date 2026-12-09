-- HU-12 / #28 · Persistencia de la utilidad de una recomendación.
--
-- Depende de 202612080001_recommendation_decisions.sql (#26): reutiliza el
-- registro privado de recibos (tipo 'feedback'), el rol dedicado
-- campusflow_interactions y private.request_user_id().
--
-- Qué hace:
--   1. Permite al rol dedicado actualizar SOLO la columna `useful`.
--   2. RPC public.rate_recommendation: el usuario sale de la sesión; recibo
--      previo → mismo resultado o operationConflict; operación nueva → busca
--      la decisión propia, bloquea la tarea (FOR SHARE) y luego la fila de la
--      decisión, y cambia solo `useful`. No inserta filas ni toca `decision`,
--      `reason_code`, tareas ni sesiones. Recibo y efecto en la misma
--      transacción.
--
-- Errores de la RPC (SQLSTATE propio, sin datos internos):
--   CFA01 sin sesión · CFA02 ID inválido · CFA04 decisión inexistente o ajena
--   CFA05 clave usada con otra carga · CFA06 valor de utilidad inválido
--
-- Pendiente en #59: añadir la condición de tarea activa (no eliminada) en el
-- SELECT ... FOR SHARE marcado abajo y en la lectura por RLS.

begin;

-- 1 · Permiso mínimo del rol dedicado -------------------------------------------
-- La política recommendation_feedback_interactions (#26) ya limita las filas
-- al usuario de la sesión.
grant update (useful) on public.recommendation_feedback to campusflow_interactions;

-- 2 · RPC de valoración ---------------------------------------------------------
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

  -- Serializa reintentos simultáneos de la misma clave. Espacio de claves
  -- distinto del de las decisiones.
  perform pg_advisory_xact_lock(
    hashtextextended(v_user::text || ':feedback:' || p_operation_id::text, 0));

  -- Recibo primero: un reintento devuelve el resultado histórico aunque el voto
  -- haya cambiado después (o la tarea ya no esté activa, #59).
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

  -- Decisión propia. Ajena e inexistente dan el mismo error.
  select f.task_id into v_task_id
    from public.recommendation_feedback f
   where f.id = p_decision_id and f.user_id = v_user;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;

  -- Orden de bloqueos: tarea → decisión (igual que #26 y #12).
  -- #59: añadir aquí la condición de tarea activa.
  perform 1 from public.tasks t
   where t.id = v_task_id and t.user_id = v_user
     for share;
  if not found then
    raise exception 'not found' using errcode = 'CFA04';
  end if;

  -- Solo `useful`: un cambio de decisión concurrente espera el bloqueo de la
  -- fila y conserva este voto, y viceversa.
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

-- Permisos ANTES de cambiar el dueño: un REVOKE solo retira concesiones del
-- mismo otorgante, y Supabase concede EXECUTE a anon por defecto.
revoke all on function public.rate_recommendation(uuid, uuid, boolean)
  from public, anon, authenticated;
grant execute on function public.rate_recommendation(uuid, uuid, boolean)
  to authenticated;
-- Cambiar el dueño exige CREATE en el esquema; se concede solo para este paso.
grant create on schema public to campusflow_interactions;
alter function public.rate_recommendation(uuid, uuid, boolean)
  owner to campusflow_interactions;
revoke create on schema public from campusflow_interactions;

-- 3 · Comprobaciones de permisos efectivos (abortan la migración si fallan) ------
do $$
begin
  if has_function_privilege('anon',
       'public.rate_recommendation(uuid, uuid, boolean)', 'execute') then
    raise exception 'HU12: anon puede ejecutar la RPC';
  end if;
  if not has_function_privilege('authenticated',
       'public.rate_recommendation(uuid, uuid, boolean)', 'execute') then
    raise exception 'HU12: authenticated no puede ejecutar la RPC';
  end if;
  if (select p.proowner::regrole::text from pg_proc p
       where p.oid = 'public.rate_recommendation(uuid, uuid, boolean)'::regprocedure)
     <> 'campusflow_interactions' then
    raise exception 'HU12: la RPC no pertenece al rol dedicado';
  end if;
  if has_table_privilege('authenticated', 'public.recommendation_feedback',
       'insert, update, delete, truncate, references, trigger') then
    raise exception 'HU12: authenticated conserva escrituras directas sobre recommendation_feedback';
  end if;
  if not has_column_privilege('campusflow_interactions',
       'public.recommendation_feedback', 'useful', 'update') then
    raise exception 'HU12: el rol dedicado no puede actualizar useful';
  end if;
  if has_column_privilege('campusflow_interactions',
       'public.recommendation_feedback', 'reason_code', 'update')
     or has_column_privilege('campusflow_interactions',
       'public.recommendation_feedback', 'task_id', 'update') then
    raise exception 'HU12: el rol dedicado puede actualizar columnas ajenas a la valoración';
  end if;
  if has_schema_privilege('campusflow_interactions', 'public', 'create') then
    raise exception 'HU12: el rol dedicado conserva CREATE en public';
  end if;
  if exists (select 1 from pg_roles where rolname = 'campusflow_interactions'
              and (rolbypassrls or rolsuper or rolcanlogin)) then
    raise exception 'HU12: el rol dedicado tiene atributos privilegiados';
  end if;
end $$;

commit;
