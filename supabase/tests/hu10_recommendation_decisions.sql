-- HU-10 / #26 · Verificación de la RPC record_recommendation_decision, la
-- unicidad, los recibos, la conservación de `useful`/`reason_code`, los
-- permisos y el aislamiento entre dos usuarios.
-- Ejecutar COMPLETO contra una base de DESARROLLO o desechable que tenga las
-- migraciones 202610300001 y 202612080001. Todo ocurre en una transacción que
-- termina en ROLLBACK: no deja usuarios ni filas.
-- Si una comprobación falla, se aborta con "HU10 FAIL: ...".
-- La concurrencia real (conexiones independientes) se prueba en
-- test/recommendation_decision_repository_rls_test.dart.

begin;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-4000-a000-00000000010a', 'hu10-a@example.invalid', 'authenticated', 'authenticated'),
       ('00000000-0000-4000-a000-00000000010b', 'hu10-b@example.invalid', 'authenticated', 'authenticated');

-- IDs fijos para las aserciones. Solo el setup los inserta como dueño,
-- ya que el cliente nunca fija ID después del corte de Tareas.
insert into public.tasks (id, user_id, title, due_at, estimated_minutes, remaining_minutes)
values ('00000000-0000-4000-a000-0000000010a1', '00000000-0000-4000-a000-00000000010a', 'HU10 sintética 1', '2099-03-10', 60, 45),
       ('00000000-0000-4000-a000-0000000010a2', '00000000-0000-4000-a000-00000000010a', 'HU10 sintética 2', '2099-03-11', 30, 30);

insert into public.tasks (id, user_id, title, due_at, estimated_minutes, remaining_minutes)
values ('00000000-0000-4000-a000-0000000010b1', '00000000-0000-4000-a000-00000000010b', 'HU10 sintética B', '2099-03-10', 60, 60);

-- ---------- Usuario A ----------
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000010a","role":"authenticated"}';

select set_config('hu10.tasks_before',
  (select string_agg(format('%s|%s|%s|%s|%s', id, estimated_minutes, remaining_minutes, status, updated_at), ',' order by id)
     from public.tasks), true);

do $$
declare
  t1 constant uuid := '00000000-0000-4000-a000-0000000010a1';
  at14 constant timestamptz := '2030-03-04T14:00:00Z';
  r record;
  d1 uuid;
  n integer;
begin
  -- Aceptar: crea la fila con useful = null.
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000001', t1, at14, 20, 'accepted');
  d1 := r.id;
  if r.decision <> 'accepted' or r.task_id <> t1 or r.suggested_start_at <> at14
     or r.suggested_minutes <> 20 then
    raise exception 'HU10 FAIL: resultado de aceptación incorrecto';
  end if;
  select count(*) into n from public.recommendation_feedback
   where id = d1 and useful is null and reason_code is null and decision = 'accepted';
  if n <> 1 then raise exception 'HU10 FAIL: la fila nueva debe tener useful = null'; end if;
  perform set_config('hu10.d1', d1::text, true);

  -- Reintento idéntico: mismo ID, sin filas nuevas.
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000001', t1, at14, 20, 'accepted');
  if r.id <> d1 then raise exception 'HU10 FAIL: el reintento cambió el ID'; end if;
  select count(*) into n from public.recommendation_feedback;
  if n <> 1 then raise exception 'HU10 FAIL: el reintento duplicó la fila'; end if;

  -- Rechazar con otra clave: mismo ID, nuevo valor.
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000002', t1, at14, 20, 'rejected');
  if r.id <> d1 or r.decision <> 'rejected' then
    raise exception 'HU10 FAIL: cambiar la decisión debe conservar el ID';
  end if;

  -- Replay antiguo: devuelve el recibo histórico y NO revierte el cambio.
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000001', t1, at14, 20, 'accepted');
  if r.id <> d1 or r.decision <> 'accepted' then
    raise exception 'HU10 FAIL: el replay debe devolver el resultado histórico';
  end if;
  if (select decision from public.recommendation_feedback where id = d1) <> 'rejected' then
    raise exception 'HU10 FAIL: un replay antiguo revirtió la decisión vigente';
  end if;

  -- Misma clave con otra carga: operationConflict (CFA05).
  begin
    perform public.record_recommendation_decision(
      '00000000-0000-4000-b000-000000000001', t1, at14, 20, 'rejected');
    raise exception 'HU10 FAIL: misma clave con otro valor debía fallar';
  exception when sqlstate 'CFA05' then null;
  end;
  begin
    perform public.record_recommendation_decision(
      '00000000-0000-4000-b000-000000000001', t1, at14 + interval '5 min', 20, 'accepted');
    raise exception 'HU10 FAIL: misma clave con otro inicio debía fallar';
  exception when sqlstate 'CFA05' then null;
  end;

  -- Consulta por identidad (findDecision): presente y ausente.
  select count(*) into n from public.recommendation_feedback
   where task_id = t1 and suggested_start_at = at14 and suggested_minutes = 20
     and decision = 'rejected';
  if n <> 1 then raise exception 'HU10 FAIL: findDecision presente'; end if;
  select count(*) into n from public.recommendation_feedback
   where task_id = t1 and suggested_start_at = at14 and suggested_minutes = 25;
  if n <> 0 then raise exception 'HU10 FAIL: findDecision ausente'; end if;

  -- Otra duración = otra recomendación = otro ID.
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000003', t1, at14, 25, 'accepted');
  if r.id = d1 then raise exception 'HU10 FAIL: otra identidad reutilizó el ID'; end if;

  -- Validaciones de entrada.
  begin
    perform public.record_recommendation_decision(
      '00000000-0000-4000-b000-000000000009', t1, at14, 0, 'accepted');
    raise exception 'HU10 FAIL: minutos 0 debían fallar';
  exception when sqlstate 'CFA03' then null;
  end;
  begin
    perform public.record_recommendation_decision(
      '00000000-0000-4000-b000-000000000009', t1, at14, 20, 'maybe');
    raise exception 'HU10 FAIL: valor de decisión inválido debía fallar';
  exception when sqlstate 'CFA06' then null;
  end;
  begin
    perform public.record_recommendation_decision(
      '00000000-0000-4000-b000-000000000009', null, at14, 20, 'accepted');
    raise exception 'HU10 FAIL: tarea nula debía fallar';
  exception when sqlstate 'CFA02' then null;
  end;

  -- Tarea inexistente: notFound (CFA04) y la clave NO queda consumida.
  begin
    perform public.record_recommendation_decision(
      '00000000-0000-4000-b000-000000000004',
      '00000000-0000-4000-a000-0000000010ff', at14, 20, 'accepted');
    raise exception 'HU10 FAIL: tarea inexistente debía fallar';
  exception when sqlstate 'CFA04' then null;
  end;
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000004',
    '00000000-0000-4000-a000-0000000010a2', at14, 20, 'accepted');
  if r.task_id <> '00000000-0000-4000-a000-0000000010a2' then
    raise exception 'HU10 FAIL: una operación fallida no debe consumir la clave';
  end if;

  -- Sin DML directo sobre decisiones ni acceso a los recibos.
  begin
    insert into public.recommendation_feedback (user_id, task_id, suggested_start_at, suggested_minutes, decision)
    values ('00000000-0000-4000-a000-00000000010a', t1, at14 + interval '1 day', 20, 'accepted');
    raise exception 'HU10 FAIL: INSERT directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.recommendation_feedback set useful = true where id = d1;
    raise exception 'HU10 FAIL: UPDATE directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.recommendation_feedback where id = d1;
    raise exception 'HU10 FAIL: DELETE directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    perform 1 from private.interaction_receipts;
    raise exception 'HU10 FAIL: los recibos son legibles';
  exception when insufficient_privilege then null;
  end;
end $$;

-- ---------- Conservación de useful y reason_code (simula #28) ----------
reset role;
update public.recommendation_feedback
   set useful = true, reason_code = 'reservado'
 where id = current_setting('hu10.d1')::uuid;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000010a","role":"authenticated"}';
do $$
declare
  r record;
begin
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000005', '00000000-0000-4000-a000-0000000010a1',
    '2030-03-04T14:00:00Z', 20, 'accepted');
  if r.id <> current_setting('hu10.d1')::uuid then
    raise exception 'HU10 FAIL: cambiar la decisión creó otra fila';
  end if;
  if not exists (select 1 from public.recommendation_feedback
                  where id = r.id and decision = 'accepted'
                    and useful is true and reason_code = 'reservado') then
    raise exception 'HU10 FAIL: cambiar la decisión sobrescribió useful = true o reason_code';
  end if;
end $$;

reset role;
update public.recommendation_feedback set useful = false
 where id = current_setting('hu10.d1')::uuid;

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000010a","role":"authenticated"}';
do $$
declare
  r record;
begin
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000006', '00000000-0000-4000-a000-0000000010a1',
    '2030-03-04T14:00:00Z', 20, 'rejected');
  if not exists (select 1 from public.recommendation_feedback
                  where id = r.id and decision = 'rejected' and useful is false) then
    raise exception 'HU10 FAIL: cambiar la decisión sobrescribió useful = false';
  end if;
  -- Decidir no modifica tareas.
  if (select string_agg(format('%s|%s|%s|%s|%s', id, estimated_minutes, remaining_minutes, status, updated_at), ',' order by id)
        from public.tasks) is distinct from current_setting('hu10.tasks_before') then
    raise exception 'HU10 FAIL: decidir modificó una tarea';
  end if;
end $$;

-- ---------- Usuario B: aislamiento ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000010b","role":"authenticated"}';

do $$
declare
  r record;
begin
  if exists (select 1 from public.recommendation_feedback) then
    raise exception 'HU10 FAIL: B ve decisiones de A';
  end if;
  -- Tarea ajena: el mismo notFound que una inexistente.
  begin
    perform public.record_recommendation_decision(
      '00000000-0000-4000-b000-000000000007', '00000000-0000-4000-a000-0000000010a1',
      '2030-03-04T14:00:00Z', 20, 'accepted');
    raise exception 'HU10 FAIL: B decidió sobre una tarea de A';
  exception when sqlstate 'CFA04' then null;
  end;
  -- Las claves son por usuario: B puede usar la misma operación que A.
  select * into r from public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000001', '00000000-0000-4000-a000-0000000010b1',
    '2030-03-04T14:00:00Z', 20, 'accepted');
  if r.id = current_setting('hu10.d1')::uuid then
    raise exception 'HU10 FAIL: B reutilizó la fila de A';
  end if;
end $$;

-- ---------- Sin sesión ----------
set local request.jwt.claims = '{"role":"authenticated"}';
do $$
begin
  perform public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000008', '00000000-0000-4000-a000-0000000010a1',
    '2030-03-04T14:00:00Z', 20, 'accepted');
  raise exception 'HU10 FAIL: sin sesión debía fallar';
exception when sqlstate 'CFA01' then null;
end $$;

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
do $$
begin
  perform public.record_recommendation_decision(
    '00000000-0000-4000-b000-000000000008', '00000000-0000-4000-a000-0000000010a1',
    '2030-03-04T14:00:00Z', 20, 'accepted');
  raise exception 'HU10 FAIL: anon pudo ejecutar la RPC';
exception when insufficient_privilege then null;
end $$;

-- ---------- Recibos guardados (como dueño) ----------
reset role;
do $$
declare
  n integer;
begin
  -- A: op 1, 2, 3, 4 (tras el fallo), 5 y 6. B: op 1.
  select count(*) into n from private.interaction_receipts
   where user_id = '00000000-0000-4000-a000-00000000010a' and kind = 'decision';
  if n <> 6 then raise exception 'HU10 FAIL: A debía tener 6 recibos, tiene %', n; end if;
  select count(*) into n from private.interaction_receipts
   where user_id = '00000000-0000-4000-a000-00000000010b';
  if n <> 1 then raise exception 'HU10 FAIL: B debía tener 1 recibo, tiene %', n; end if;
  raise notice 'HU10 OK: todas las comprobaciones pasaron';
end $$;

rollback;
