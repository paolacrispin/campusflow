-- #59 · Verificación de la revisión de servidor, los parches, el estado, la
-- eliminación lógica, las lecturas activas, las RPCs de #26/#28 con tarea
-- eliminada y el aislamiento entre dos usuarios.
-- Ejecutar COMPLETO contra una base de DESARROLLO o desechable con las
-- migraciones hasta 202612090002. Todo ocurre en una transacción que termina
-- en ROLLBACK. Si una comprobación falla, se aborta con "HU59 FAIL: ...".
-- El corte de permisos se verifica en hu59_tasks_cutover.sql y la
-- concurrencia real en test/task_revision_repository_rls_test.dart.

begin;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-4000-a000-00000000059a', 'hu59-a@example.invalid', 'authenticated', 'authenticated'),
       ('00000000-0000-4000-a000-00000000059b', 'hu59-b@example.invalid', 'authenticated', 'authenticated');

-- ---------- Usuario A ----------
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000059a","role":"authenticated"}';

insert into public.subjects (id, user_id, course_code, group_code, name)
values ('00000000-0000-4000-a000-0000000059c1', '00000000-0000-4000-a000-00000000059a', 'HU59', 'A', 'HU59 materia');

-- El alta no puede fijar revisión ni marca de eliminación.
insert into public.tasks (id, user_id, title, due_at, estimated_minutes, remaining_minutes, revision, deleted_at)
values ('00000000-0000-4000-a000-0000000059a1', '00000000-0000-4000-a000-00000000059a', 'HU59 sintética 1', '2099-03-10', 60, 45, 99, now());

do $$
declare
  t1 constant uuid := '00000000-0000-4000-a000-0000000059a1';
  r public.tasks%rowtype;
begin
  select * into r from public.tasks where id = t1;
  if not found or r.revision <> 1 or r.deleted_at is not null then
    raise exception 'HU59 FAIL: el alta debe fijar revisión 1 y tarea activa';
  end if;

  -- Parche de título: conserva el saldo e incrementa la revisión.
  select * into r from public.patch_task(t1, 1, '{"title":"  HU59 editada  "}');
  if r.title <> 'HU59 editada' or r.remaining_minutes <> 45 or r.estimated_minutes <> 60
     or r.revision <> 2 then
    raise exception 'HU59 FAIL: parche de título (rev %, saldo %)', r.revision, r.remaining_minutes;
  end if;

  -- Revisión obsoleta.
  begin
    perform public.patch_task(t1, 1, '{"title":"vieja"}');
    raise exception 'HU59 FAIL: revisión obsoleta aceptada';
  exception when sqlstate 'CFA07' then null;
  end;

  -- Estimado menor que el saldo sin ajuste explícito.
  begin
    perform public.patch_task(t1, 2, '{"estimated_minutes":30}');
    raise exception 'HU59 FAIL: estimado bajo el saldo sin ajuste';
  exception when sqlstate 'CFA08' then null;
  end;
  -- Con ajuste explícito en la misma operación.
  select * into r from public.patch_task(t1, 2, '{"estimated_minutes":30,"remaining_minutes":25}');
  if r.estimated_minutes <> 30 or r.remaining_minutes <> 25 or r.revision <> 3 then
    raise exception 'HU59 FAIL: ajuste explícito del saldo';
  end if;
  -- Estimado mayor no toca el saldo.
  select * into r from public.patch_task(t1, 3, '{"estimated_minutes":90}');
  if r.remaining_minutes <> 25 or r.revision <> 4 then
    raise exception 'HU59 FAIL: subir el estimado cambió el saldo';
  end if;

  -- Minutos inválidos.
  begin
    perform public.patch_task(t1, 4, '{"remaining_minutes":91}');
    raise exception 'HU59 FAIL: saldo mayor que el estimado';
  exception when sqlstate 'CFA03' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"estimated_minutes":0}');
    raise exception 'HU59 FAIL: estimado 0';
  exception when sqlstate 'CFA03' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"remaining_minutes":-1}');
    raise exception 'HU59 FAIL: saldo negativo';
  exception when sqlstate 'CFA03' then null;
  end;

  -- Valores inválidos.
  begin
    perform public.patch_task(t1, 4, '{}');
    raise exception 'HU59 FAIL: parche vacío';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"status":"done"}');
    raise exception 'HU59 FAIL: clave no admitida';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"revision":10}');
    raise exception 'HU59 FAIL: el parche cambió la revisión';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"title":"   "}');
    raise exception 'HU59 FAIL: título vacío';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"title":null}');
    raise exception 'HU59 FAIL: título nulo';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"priority":5}');
    raise exception 'HU59 FAIL: prioridad fuera de rango';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"due_at":"no es fecha"}');
    raise exception 'HU59 FAIL: fecha inválida';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.patch_task(t1, 4, '{"subject_id":"00000000-0000-4000-a000-0000000059ff"}');
    raise exception 'HU59 FAIL: materia inexistente';
  exception when sqlstate 'CFA06' then null;
  end;
  if (select revision from public.tasks where id = t1) <> 4 then
    raise exception 'HU59 FAIL: un parche rechazado cambió la revisión';
  end if;

  -- Materia propia, otros campos y desvincular.
  select * into r from public.patch_task(t1, 4,
    '{"subject_id":"00000000-0000-4000-a000-0000000059c1","priority":3,"divisible":false,"due_at":"2099-04-01T12:00:00Z"}');
  if r.subject_id is null or r.priority <> 3 or r.divisible or r.revision <> 5
     or r.due_at <> '2099-04-01T12:00:00Z' then
    raise exception 'HU59 FAIL: parche de materia, prioridad, divisible y fecha';
  end if;
  select * into r from public.patch_task(t1, 5, '{"subject_id":null}');
  if r.subject_id is not null or r.priority <> 3 or r.revision <> 6 then
    raise exception 'HU59 FAIL: desvincular la materia';
  end if;

  -- Estado: completar y reabrir sin tocar el saldo.
  select * into r from public.set_task_status(t1, 6, 'done');
  if r.status <> 'done' or r.remaining_minutes <> 25 or r.revision <> 7 then
    raise exception 'HU59 FAIL: completar';
  end if;
  begin
    perform public.set_task_status(t1, 6, 'pending');
    raise exception 'HU59 FAIL: reabrir con revisión obsoleta';
  exception when sqlstate 'CFA07' then null;
  end;
  begin
    perform public.set_task_status(t1, 7, 'archived');
    raise exception 'HU59 FAIL: estado inválido';
  exception when sqlstate 'CFA06' then null;
  end;
  select * into r from public.set_task_status(t1, 7, 'pending');
  if r.status <> 'pending' or r.revision <> 8 then
    raise exception 'HU59 FAIL: reabrir';
  end if;

  -- Ruta anterior al corte: también incrementa la revisión y no puede
  -- eliminar ni fijar la revisión.
  update public.tasks set title = 'HU59 directa', revision = 1, deleted_at = now()
   where id = t1;
  select * into r from public.tasks where id = t1;
  if r.title <> 'HU59 directa' or r.revision <> 9 or r.deleted_at is not null then
    raise exception 'HU59 FAIL: la ruta directa debe incrementar la revisión (rev %)', r.revision;
  end if;

  -- IDs nulos y sesión de estudio sobre tarea activa (permitida antes de #12).
  begin
    perform public.patch_task(null, 9, '{"title":"x"}');
    raise exception 'HU59 FAIL: tarea nula';
  exception when sqlstate 'CFA02' then null;
  end;
  begin
    perform public.patch_task('00000000-0000-4000-a000-0000000059ff', 1, '{"title":"x"}');
    raise exception 'HU59 FAIL: tarea inexistente';
  exception when sqlstate 'CFA04' then null;
  end;
end $$;

-- Sesión histórica, insertada como dueño: no cambia la revisión y funciona
-- antes y después de #12 (que retira el INSERT directo).
reset role;
insert into public.study_sessions (user_id, task_id, started_at, minutes_worked)
values ('00000000-0000-4000-a000-00000000059a', '00000000-0000-4000-a000-0000000059a1',
        '2030-03-04T14:00:00Z', 10);
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000059a","role":"authenticated"}';

-- Decisión y valoración sobre la tarea activa (#26 y #28).
do $$
declare
  t1 constant uuid := '00000000-0000-4000-a000-0000000059a1';
  d uuid;
begin
  select id into d from public.record_recommendation_decision(
    '00000000-0000-4000-e000-000000000001', t1, '2030-03-04T14:00:00Z', 20, 'accepted');
  perform public.rate_recommendation('00000000-0000-4000-e000-000000000002', d, true);
  perform set_config('hu59.d', d::text, true);
end $$;

-- ---------- Usuario B: aislamiento ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000059b","role":"authenticated"}';
do $$
declare
  t1 constant uuid := '00000000-0000-4000-a000-0000000059a1';
  n integer;
begin
  begin
    perform public.patch_task(t1, 9, '{"title":"de B"}');
    raise exception 'HU59 FAIL: B editó la tarea de A';
  exception when sqlstate 'CFA04' then null;
  end;
  begin
    perform public.set_task_status(t1, 9, 'done');
    raise exception 'HU59 FAIL: B completó la tarea de A';
  exception when sqlstate 'CFA04' then null;
  end;
  begin
    perform public.soft_delete_task(t1, 9);
    raise exception 'HU59 FAIL: B eliminó la tarea de A';
  exception when sqlstate 'CFA04' then null;
  end;
  update public.tasks set title = 'de B' where id = t1;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU59 FAIL: B actualizó directamente la tarea de A'; end if;
end $$;

-- ---------- Eliminación lógica (A) ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000059a","role":"authenticated"}';
do $$
declare
  t1 constant uuid := '00000000-0000-4000-a000-0000000059a1';
  d constant uuid := current_setting('hu59.d')::uuid;
  r record;
  n integer;
begin
  begin
    perform public.soft_delete_task(t1, 8);
    raise exception 'HU59 FAIL: eliminar con revisión obsoleta';
  exception when sqlstate 'CFA07' then null;
  end;
  perform public.soft_delete_task(t1, 9);

  -- Lecturas operativas: ni la tarea ni sus interacciones.
  if exists (select 1 from public.tasks where id = t1) then
    raise exception 'HU59 FAIL: la tarea eliminada sigue visible';
  end if;
  if exists (select 1 from public.recommendation_feedback where id = d) then
    raise exception 'HU59 FAIL: la decisión de una tarea eliminada sigue visible';
  end if;
  if exists (select 1 from public.study_sessions where task_id = t1) then
    raise exception 'HU59 FAIL: la sesión de una tarea eliminada sigue visible';
  end if;

  -- Escrituras nuevas rechazadas.
  begin
    perform public.patch_task(t1, 10, '{"title":"x"}');
    raise exception 'HU59 FAIL: editar una tarea eliminada';
  exception when sqlstate 'CFA04' then null;
  end;
  begin
    perform public.set_task_status(t1, 10, 'done');
    raise exception 'HU59 FAIL: completar una tarea eliminada';
  exception when sqlstate 'CFA04' then null;
  end;
  begin
    perform public.soft_delete_task(t1, 10);
    raise exception 'HU59 FAIL: eliminar dos veces';
  exception when sqlstate 'CFA04' then null;
  end;
  update public.tasks set title = 'x' where id = t1;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU59 FAIL: UPDATE directo sobre tarea eliminada'; end if;
  delete from public.tasks where id = t1;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU59 FAIL: DELETE directo sobre tarea eliminada'; end if;
  -- Sesión nueva: con #12 por RPC (notFound); antes, INSERT directo (RLS).
  begin
    if to_regprocedure('public.record_study_session(uuid, uuid, timestamptz, timestamptz, integer, uuid)') is not null then
      perform public.record_study_session('00000000-0000-4000-e000-000000000010', t1,
        '2030-03-05T14:00:00Z', '2030-03-05T14:10:00Z', 10, null);
    else
      insert into public.study_sessions (user_id, task_id, started_at, minutes_worked)
      values ('00000000-0000-4000-a000-00000000059a', t1, '2030-03-05T14:00:00Z', 10);
    end if;
    raise exception 'HU59 FAIL: sesión nueva sobre tarea eliminada';
  exception when insufficient_privilege or sqlstate 'CFA04' then null;
  end;
  begin
    perform public.record_recommendation_decision(
      '00000000-0000-4000-e000-000000000003', t1, '2030-03-04T14:00:00Z', 20, 'rejected');
    raise exception 'HU59 FAIL: decisión nueva sobre tarea eliminada';
  exception when sqlstate 'CFA04' then null;
  end;
  begin
    perform public.rate_recommendation('00000000-0000-4000-e000-000000000004', d, false);
    raise exception 'HU59 FAIL: valoración nueva sobre tarea eliminada';
  exception when sqlstate 'CFA04' then null;
  end;

  -- Reintentos idénticos: recuperan el recibo sin reactivar la tarea.
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-e000-000000000001', t1, '2030-03-04T14:00:00Z', 20, 'accepted');
  if r.id <> d or r.decision <> 'accepted' then
    raise exception 'HU59 FAIL: el recibo de decisión no se recuperó';
  end if;
  select * into r from public.rate_recommendation('00000000-0000-4000-e000-000000000002', d, true);
  if r.decision_id <> d or r.useful is not true then
    raise exception 'HU59 FAIL: el recibo de valoración no se recuperó';
  end if;
  -- La misma clave con otra carga sigue siendo conflicto.
  begin
    perform public.rate_recommendation('00000000-0000-4000-e000-000000000002', d, false);
    raise exception 'HU59 FAIL: clave reutilizada con otra carga';
  exception when sqlstate 'CFA05' then null;
  end;
  if exists (select 1 from public.tasks where id = t1) then
    raise exception 'HU59 FAIL: un reintento reactivó la tarea';
  end if;
end $$;

-- ---------- Sin sesión y anon ----------
set local request.jwt.claims = '{"role":"authenticated"}';
do $$
begin
  perform public.patch_task('00000000-0000-4000-a000-0000000059a1', 1, '{"title":"x"}');
  raise exception 'HU59 FAIL: sin sesión debía fallar';
exception when sqlstate 'CFA01' then null;
end $$;

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
do $$
begin
  perform public.soft_delete_task('00000000-0000-4000-a000-0000000059a1', 1);
  raise exception 'HU59 FAIL: anon pudo ejecutar la RPC';
exception when insufficient_privilege then null;
end $$;

-- ---------- Historia conservada (como dueño) ----------
reset role;
do $$
declare
  t1 constant uuid := '00000000-0000-4000-a000-0000000059a1';
begin
  if not exists (select 1 from public.tasks where id = t1 and deleted_at is not null
                   and revision = 10 and remaining_minutes = 25) then
    raise exception 'HU59 FAIL: la tarea eliminada debe conservarse con revisión 10';
  end if;
  if (select count(*) from public.recommendation_feedback where task_id = t1 and useful is true) <> 1
     or (select count(*) from public.study_sessions where task_id = t1) <> 1
     or (select count(*) from private.interaction_receipts where task_id = t1) <> 2 then
    raise exception 'HU59 FAIL: se perdió historia de la tarea eliminada';
  end if;
  raise notice 'HU59 OK: todas las comprobaciones pasaron';
end $$;

rollback;
