-- HU-12 / #28 · Verificación de la RPC rate_recommendation, los recibos de
-- valoración, la conservación de `decision`/`reason_code`, los permisos y el
-- aislamiento entre dos usuarios.
-- Ejecutar COMPLETO contra una base de DESARROLLO o desechable que tenga las
-- migraciones 202610300001, 202612080001 y 202612090001. Todo ocurre en una
-- transacción que termina en ROLLBACK: no deja usuarios ni filas.
-- Si una comprobación falla, se aborta con "HU12 FAIL: ...".
-- La concurrencia real (conexiones independientes) se prueba en
-- test/recommendation_feedback_repository_rls_test.dart.

begin;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-4000-a000-00000000012a', 'hu12-a@example.invalid', 'authenticated', 'authenticated'),
       ('00000000-0000-4000-a000-00000000012b', 'hu12-b@example.invalid', 'authenticated', 'authenticated');

-- IDs fijos para las aserciones. Solo el setup los inserta como dueño,
-- ya que el cliente nunca fija ID después del corte de Tareas.
insert into public.tasks (id, user_id, title, due_at, estimated_minutes, remaining_minutes)
values ('00000000-0000-4000-a000-0000000012a1', '00000000-0000-4000-a000-00000000012a', 'HU12 sintética 1', '2099-03-10', 60, 45);

insert into public.tasks (id, user_id, title, due_at, estimated_minutes, remaining_minutes)
values ('00000000-0000-4000-a000-0000000012b1', '00000000-0000-4000-a000-00000000012b', 'HU12 sintética B', '2099-03-10', 60, 60);

-- ---------- Usuario A ----------
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000012a","role":"authenticated"}';

select set_config('hu12.tasks_before',
  (select string_agg(format('%s|%s|%s|%s|%s', id, estimated_minutes, remaining_minutes, status, updated_at), ',' order by id)
     from public.tasks), true);

do $$
declare
  t1 constant uuid := '00000000-0000-4000-a000-0000000012a1';
  at14 constant timestamptz := '2030-03-04T14:00:00Z';
  r record;
  d1 uuid;
  d2 uuid;
  n integer;
begin
  -- Dos decisiones con la RPC de #26: una aceptada y una rechazada.
  select id into d1 from public.record_recommendation_decision(
    '00000000-0000-4000-c000-000000000001', t1, at14, 20, 'accepted');
  select id into d2 from public.record_recommendation_decision(
    '00000000-0000-4000-c000-000000000002', t1, at14, 30, 'rejected');
  perform set_config('hu12.d1', d1::text, true);
  perform set_config('hu12.d2', d2::text, true);

  -- getFeedback: pendiente de valorar = null.
  if (select useful from public.recommendation_feedback where id = d1) is not null then
    raise exception 'HU12 FAIL: una decisión nueva debe estar sin valorar';
  end if;

  -- Valorar una decisión aceptada: true.
  select * into r from public.rate_recommendation(
    '00000000-0000-4000-d000-000000000001', d1, true);
  if r.decision_id <> d1 or r.useful is not true then
    raise exception 'HU12 FAIL: resultado de valoración incorrecto';
  end if;
  if not exists (select 1 from public.recommendation_feedback
                  where id = d1 and useful is true and decision = 'accepted') then
    raise exception 'HU12 FAIL: la valoración no quedó guardada o cambió la decisión';
  end if;

  -- Reintento idéntico: mismo resultado, sin filas nuevas.
  select * into r from public.rate_recommendation(
    '00000000-0000-4000-d000-000000000001', d1, true);
  if r.decision_id <> d1 or r.useful is not true then
    raise exception 'HU12 FAIL: el reintento cambió el resultado';
  end if;
  select count(*) into n from public.recommendation_feedback;
  if n <> 2 then raise exception 'HU12 FAIL: valorar no debe insertar filas'; end if;

  -- Cambiar el voto con otra clave: false.
  select * into r from public.rate_recommendation(
    '00000000-0000-4000-d000-000000000002', d1, false);
  if r.useful is not false
     or (select useful from public.recommendation_feedback where id = d1) is not false then
    raise exception 'HU12 FAIL: no se pudo cambiar el voto';
  end if;

  -- Reintento antiguo después de un voto nuevo: devuelve el histórico y NO
  -- revierte el voto vigente.
  select * into r from public.rate_recommendation(
    '00000000-0000-4000-d000-000000000001', d1, true);
  if r.useful is not true then
    raise exception 'HU12 FAIL: el replay debe devolver el resultado histórico';
  end if;
  if (select useful from public.recommendation_feedback where id = d1) is not false then
    raise exception 'HU12 FAIL: un replay antiguo revirtió el voto vigente';
  end if;

  -- Misma clave con otra carga: operationConflict (CFA05).
  begin
    perform public.rate_recommendation('00000000-0000-4000-d000-000000000001', d1, false);
    raise exception 'HU12 FAIL: misma clave con otro voto debía fallar';
  exception when sqlstate 'CFA05' then null;
  end;
  begin
    perform public.rate_recommendation('00000000-0000-4000-d000-000000000001', d2, true);
    raise exception 'HU12 FAIL: misma clave con otra decisión debía fallar';
  exception when sqlstate 'CFA05' then null;
  end;

  -- La clave de valoración no choca con la de decisión: espacios separados.
  select * into r from public.rate_recommendation(
    '00000000-0000-4000-c000-000000000001', d2, true);
  -- Valorar una decisión rechazada también se permite.
  if not exists (select 1 from public.recommendation_feedback
                  where id = d2 and useful is true and decision = 'rejected') then
    raise exception 'HU12 FAIL: valorar una decisión rechazada';
  end if;

  -- Cambiar la decisión después de valorar conserva el voto.
  perform public.record_recommendation_decision(
    '00000000-0000-4000-c000-000000000003', t1, at14, 20, 'rejected');
  if not exists (select 1 from public.recommendation_feedback
                  where id = d1 and decision = 'rejected' and useful is false) then
    raise exception 'HU12 FAIL: cambiar la decisión sobrescribió el voto';
  end if;

  -- Validaciones de entrada.
  begin
    perform public.rate_recommendation('00000000-0000-4000-d000-000000000009', d1, null);
    raise exception 'HU12 FAIL: voto nulo debía fallar';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.rate_recommendation('00000000-0000-4000-d000-000000000009', null, true);
    raise exception 'HU12 FAIL: decisión nula debía fallar';
  exception when sqlstate 'CFA02' then null;
  end;
  begin
    perform public.rate_recommendation(null, d1, true);
    raise exception 'HU12 FAIL: clave nula debía fallar';
  exception when sqlstate 'CFA02' then null;
  end;

  -- Decisión inexistente: notFound (CFA04) y la clave NO queda consumida.
  begin
    perform public.rate_recommendation(
      '00000000-0000-4000-d000-000000000004', '00000000-0000-4000-a000-0000000012ff', true);
    raise exception 'HU12 FAIL: decisión inexistente debía fallar';
  exception when sqlstate 'CFA04' then null;
  end;
  select * into r from public.rate_recommendation(
    '00000000-0000-4000-d000-000000000004', d2, false);
  if r.decision_id <> d2 or r.useful is not false then
    raise exception 'HU12 FAIL: una operación fallida no debe consumir la clave';
  end if;

  -- Sin escritura directa de la valoración.
  begin
    update public.recommendation_feedback set useful = true where id = d1;
    raise exception 'HU12 FAIL: UPDATE directo de useful permitido';
  exception when insufficient_privilege then null;
  end;
end $$;

-- ---------- Conservación de reason_code ----------
reset role;
update public.recommendation_feedback set reason_code = 'reservado'
 where id = current_setting('hu12.d1')::uuid;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000012a","role":"authenticated"}';
do $$
begin
  perform public.rate_recommendation(
    '00000000-0000-4000-d000-000000000005', current_setting('hu12.d1')::uuid, true);
  if not exists (select 1 from public.recommendation_feedback
                  where id = current_setting('hu12.d1')::uuid and useful is true
                    and decision = 'rejected' and reason_code = 'reservado') then
    raise exception 'HU12 FAIL: valorar sobrescribió decision o reason_code';
  end if;
  -- Valorar no modifica tareas.
  if (select string_agg(format('%s|%s|%s|%s|%s', id, estimated_minutes, remaining_minutes, status, updated_at), ',' order by id)
        from public.tasks) is distinct from current_setting('hu12.tasks_before') then
    raise exception 'HU12 FAIL: valorar modificó una tarea';
  end if;
end $$;

-- ---------- Usuario B: aislamiento ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000012b","role":"authenticated"}';

do $$
declare
  r record;
  db uuid;
begin
  -- getFeedback de una decisión ajena: invisible, igual que inexistente.
  if exists (select 1 from public.recommendation_feedback
              where id = current_setting('hu12.d1')::uuid) then
    raise exception 'HU12 FAIL: B ve la valoración de A';
  end if;
  begin
    perform public.rate_recommendation(
      '00000000-0000-4000-d000-000000000007', current_setting('hu12.d1')::uuid, false);
    raise exception 'HU12 FAIL: B valoró una decisión de A';
  exception when sqlstate 'CFA04' then null;
  end;
  -- Las claves son por usuario: B puede usar la misma operación que A.
  select id into db from public.record_recommendation_decision(
    '00000000-0000-4000-c000-000000000001', '00000000-0000-4000-a000-0000000012b1',
    '2030-03-04T14:00:00Z', 20, 'accepted');
  select * into r from public.rate_recommendation(
    '00000000-0000-4000-d000-000000000001', db, false);
  if r.decision_id <> db or r.useful is not false then
    raise exception 'HU12 FAIL: B no pudo usar una clave que usa A';
  end if;
end $$;

-- A conserva su voto tras los intentos de B.
reset role;
do $$
begin
  if (select useful from public.recommendation_feedback
       where id = current_setting('hu12.d1')::uuid) is not true then
    raise exception 'HU12 FAIL: B alteró la valoración de A';
  end if;
end $$;

-- ---------- Sin sesión ----------
set local role authenticated;
set local request.jwt.claims = '{"role":"authenticated"}';
do $$
begin
  perform public.rate_recommendation(
    '00000000-0000-4000-d000-000000000008', current_setting('hu12.d1')::uuid, true);
  raise exception 'HU12 FAIL: sin sesión debía fallar';
exception when sqlstate 'CFA01' then null;
end $$;

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
do $$
begin
  perform public.rate_recommendation(
    '00000000-0000-4000-d000-000000000008', current_setting('hu12.d1')::uuid, true);
  raise exception 'HU12 FAIL: anon pudo ejecutar la RPC';
exception when insufficient_privilege then null;
end $$;

-- ---------- Recibos guardados (como dueño) ----------
reset role;
do $$
declare
  n integer;
begin
  -- A: d000…1, …2, c000…1 (valoración), …4 (tras el fallo) y …5. B: d000…1.
  select count(*) into n from private.interaction_receipts
   where user_id = '00000000-0000-4000-a000-00000000012a' and kind = 'feedback';
  if n <> 5 then raise exception 'HU12 FAIL: A debía tener 5 recibos de valoración, tiene %', n; end if;
  select count(*) into n from private.interaction_receipts
   where user_id = '00000000-0000-4000-a000-00000000012b' and kind = 'feedback';
  if n <> 1 then raise exception 'HU12 FAIL: B debía tener 1 recibo de valoración, tiene %', n; end if;
  raise notice 'HU12 OK: todas las comprobaciones pasaron';
end $$;

rollback;
