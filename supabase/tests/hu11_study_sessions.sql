-- HU-11 / #12 · Verificación de la RPC record_study_session: descuento atómico,
-- recibos, vínculo con decisiones, saldo cero, tareas completadas y
-- eliminadas, permisos y aislamiento entre dos usuarios.
-- Ejecutar COMPLETO contra una base de DESARROLLO o desechable con las
-- migraciones hasta 202612090004. Todo ocurre en una transacción que termina
-- en ROLLBACK. Si una comprobación falla, se aborta con "HU11 FAIL: ...".
-- La concurrencia real se prueba en test/study_session_repository_rls_test.dart.

begin;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-4000-a000-00000000011a', 'hu11-a@example.invalid', 'authenticated', 'authenticated'),
       ('00000000-0000-4000-a000-00000000011b', 'hu11-b@example.invalid', 'authenticated', 'authenticated');

-- IDs fijos para las aserciones. Solo el setup los inserta como dueño,
-- ya que el cliente nunca fija ID después del corte de Tareas.
insert into public.tasks (id, user_id, title, due_at, estimated_minutes, remaining_minutes)
values ('00000000-0000-4000-a000-0000000011a1', '00000000-0000-4000-a000-00000000011a', 'HU11 sintética 1', '2099-03-10', 60, 45),
       ('00000000-0000-4000-a000-0000000011a2', '00000000-0000-4000-a000-00000000011a', 'HU11 sintética 2', '2099-03-11', 30, 30),
       ('00000000-0000-4000-a000-0000000011a3', '00000000-0000-4000-a000-00000000011a', 'HU11 sintética 3', '2099-03-12', 30, 30);

insert into public.tasks (id, user_id, title, due_at, estimated_minutes, remaining_minutes)
values ('00000000-0000-4000-a000-0000000011b1', '00000000-0000-4000-a000-00000000011b', 'HU11 sintética B', '2099-03-10', 60, 60);

-- ---------- Usuario A ----------
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000011a","role":"authenticated"}';

do $$
declare
  t1 constant uuid := '00000000-0000-4000-a000-0000000011a1';
  t2 constant uuid := '00000000-0000-4000-a000-0000000011a2';
  at14 constant timestamptz := '2030-03-04T14:00:00Z';
  d_acc uuid;
  d_rej uuid;
  d_other uuid;
  r record;
  s1 uuid;
  n integer;
begin
  select id into d_acc from public.record_recommendation_decision(
    '00000000-0000-4000-f000-000000000001', t1, at14, 20, 'accepted');
  select id into d_rej from public.record_recommendation_decision(
    '00000000-0000-4000-f000-000000000002', t1, at14, 30, 'rejected');
  select id into d_other from public.record_recommendation_decision(
    '00000000-0000-4000-f000-000000000003', t2, at14, 20, 'accepted');
  perform set_config('hu11.d_acc', d_acc::text, true);

  -- 1 · Sesión independiente: descuenta, incrementa la revisión, sigue pendiente.
  select * into r from public.record_study_session(
    '00000000-0000-4000-b000-000000000011', t1, at14, at14 + interval '10 min', 10, null);
  s1 := r.id;
  if r.remaining_minutes <> 35 or r.recommendation_decision_id is not null
     or r.task_id <> t1 or r.minutes_worked <> 10 then
    raise exception 'HU11 FAIL: sesión independiente';
  end if;
  if not exists (select 1 from public.tasks where id = t1 and remaining_minutes = 35
                   and estimated_minutes = 60 and status = 'pending' and revision = 2) then
    raise exception 'HU11 FAIL: el descuento debe cambiar solo saldo y revisión';
  end if;

  -- 2 · Reintento idéntico: mismo recibo, sin descuento ni revisión nueva.
  select * into r from public.record_study_session(
    '00000000-0000-4000-b000-000000000011', t1, at14, at14 + interval '10 min', 10, null);
  if r.id <> s1 or r.remaining_minutes <> 35 then
    raise exception 'HU11 FAIL: el reintento cambió el recibo';
  end if;
  if (select remaining_minutes from public.tasks where id = t1) <> 35
     or (select revision from public.tasks where id = t1) <> 2
     or (select count(*) from public.study_sessions where task_id = t1) <> 1 then
    raise exception 'HU11 FAIL: el reintento volvió a descontar';
  end if;

  -- 3 · Misma clave con otra carga: conflicto.
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000011', t1, at14, at14 + interval '10 min', 11, null);
    raise exception 'HU11 FAIL: clave con otros minutos';
  exception when sqlstate 'CFA05' then null;
  end;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000011', t1, at14, at14 + interval '10 min', 10, d_acc);
    raise exception 'HU11 FAIL: clave pasando de null a una decisión';
  exception when sqlstate 'CFA05' then null;
  end;

  -- 4 · Sesiones vinculadas: varias por decisión y minutos distintos de los
  -- sugeridos.
  select * into r from public.record_study_session(
    '00000000-0000-4000-b000-000000000012', t1, at14, at14 + interval '5 min', 5, d_acc);
  if r.remaining_minutes <> 30 or r.recommendation_decision_id <> d_acc then
    raise exception 'HU11 FAIL: sesión vinculada';
  end if;
  select * into r from public.record_study_session(
    '00000000-0000-4000-b000-000000000013', t1, at14 + interval '1 hour', at14 + interval '70 min', 7, d_acc);
  if r.remaining_minutes <> 23 then
    raise exception 'HU11 FAIL: segunda sesión de la misma decisión';
  end if;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000012', t1, at14, at14 + interval '5 min', 5, null);
    raise exception 'HU11 FAIL: clave pasando de una decisión a null';
  exception when sqlstate 'CFA05' then null;
  end;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000012', t1, at14, at14 + interval '5 min', 5, d_rej);
    raise exception 'HU11 FAIL: clave cambiando de decisión';
  exception when sqlstate 'CFA05' then null;
  end;

  -- 5 · Decisiones no elegibles.
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000014', t1, at14, at14 + interval '5 min', 5, d_rej);
    raise exception 'HU11 FAIL: decisión rechazada';
  exception when sqlstate 'CFA11' then null;
  end;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000014', t1, at14, at14 + interval '5 min', 5, d_other);
    raise exception 'HU11 FAIL: decisión de otra tarea';
  exception when sqlstate 'CFA04' then null;
  end;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000014', t1, at14, at14 + interval '5 min', 5,
      '00000000-0000-4000-a000-0000000011ff');
    raise exception 'HU11 FAIL: decisión inexistente';
  exception when sqlstate 'CFA04' then null;
  end;

  -- 6 · Saldo: exceder falla sin consumir la clave; llegar a cero mantiene
  -- la tarea pendiente.
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000015', t1, at14, at14 + interval '1 hour', 24, null);
    raise exception 'HU11 FAIL: minutos mayores que el saldo';
  exception when sqlstate 'CFA10' then null;
  end;
  if (select remaining_minutes from public.tasks where id = t1) <> 23 then
    raise exception 'HU11 FAIL: un fallo dejó efectos parciales';
  end if;
  select * into r from public.record_study_session(
    '00000000-0000-4000-b000-000000000015', t1, at14, at14 + interval '1 hour', 23, null);
  if r.remaining_minutes <> 0
     or not exists (select 1 from public.tasks where id = t1 and remaining_minutes = 0
                      and status = 'pending') then
    raise exception 'HU11 FAIL: saldo cero debe seguir pendiente';
  end if;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000016', t1, at14, at14 + interval '1 min', 1, null);
    raise exception 'HU11 FAIL: sesión sin saldo';
  exception when sqlstate 'CFA10' then null;
  end;

  -- 7 · Entradas inválidas.
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000017', t2, at14, at14 + interval '1 min', 0, null);
    raise exception 'HU11 FAIL: minutos 0';
  exception when sqlstate 'CFA03' then null;
  end;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000017', t2, at14, at14, 5, null);
    raise exception 'HU11 FAIL: fin igual al inicio';
  exception when sqlstate 'CFA12' then null;
  end;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000017', null, at14, at14 + interval '1 min', 5, null);
    raise exception 'HU11 FAIL: tarea nula';
  exception when sqlstate 'CFA02' then null;
  end;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000017', '00000000-0000-4000-a000-0000000011ff',
      at14, at14 + interval '1 min', 5, null);
    raise exception 'HU11 FAIL: tarea inexistente';
  exception when sqlstate 'CFA04' then null;
  end;

  -- 8 · Tarea completada: rechaza sesiones nuevas.
  perform public.set_task_status(t2, 1, 'done');
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000018', t2, at14, at14 + interval '5 min', 5, d_other);
    raise exception 'HU11 FAIL: sesión sobre tarea completada';
  exception when sqlstate 'CFA09' then null;
  end;

  -- 9 · Cambiar la decisión después: la sesión conserva el vínculo y su
  -- reintento no revalida la aceptación.
  perform public.record_recommendation_decision(
    '00000000-0000-4000-f000-000000000004', t1, at14, 20, 'rejected');
  if (select count(*) from public.study_sessions where recommendation_decision_id = d_acc) <> 2 then
    raise exception 'HU11 FAIL: las sesiones perdieron el vínculo';
  end if;
  select * into r from public.record_study_session(
    '00000000-0000-4000-b000-000000000012', t1, at14, at14 + interval '5 min', 5, d_acc);
  if r.remaining_minutes <> 30 then
    raise exception 'HU11 FAIL: el reintento debe devolver el saldo histórico';
  end if;
  -- Valorar no altera los vínculos.
  perform public.rate_recommendation('00000000-0000-4000-f000-000000000005', d_acc, true);
  if (select count(*) from public.study_sessions where recommendation_decision_id = d_acc) <> 2 then
    raise exception 'HU11 FAIL: valorar alteró los vínculos';
  end if;

  -- 10 · Historial: inicio descendente.
  select count(*) into n from public.study_sessions where task_id = t1;
  if n <> 4 or (select started_at from public.study_sessions where task_id = t1
                 order by started_at desc, id limit 1) <> at14 + interval '1 hour' then
    raise exception 'HU11 FAIL: historial';
  end if;

  -- 11 · Sin DML directo.
  begin
    insert into public.study_sessions (user_id, task_id, started_at, minutes_worked)
    values ('00000000-0000-4000-a000-00000000011a', t1, at14, 5);
    raise exception 'HU11 FAIL: INSERT directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.study_sessions set minutes_worked = 1 where id = s1;
    raise exception 'HU11 FAIL: UPDATE directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.study_sessions where id = s1;
    raise exception 'HU11 FAIL: DELETE directo permitido';
  exception when insufficient_privilege then null;
  end;
end $$;

-- ---------- Tarea eliminada ----------
do $$
declare
  t3 constant uuid := '00000000-0000-4000-a000-0000000011a3';
  at14 constant timestamptz := '2030-03-05T14:00:00Z';
  r record;
  s3 uuid;
begin
  select id into s3 from public.record_study_session(
    '00000000-0000-4000-b000-000000000021', t3, at14, at14 + interval '10 min', 10, null);
  perform public.soft_delete_task(t3, 2);
  if exists (select 1 from public.study_sessions where task_id = t3) then
    raise exception 'HU11 FAIL: sesiones de tarea eliminada visibles';
  end if;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000022', t3, at14, at14 + interval '5 min', 5, null);
    raise exception 'HU11 FAIL: sesión nueva sobre tarea eliminada';
  exception when sqlstate 'CFA04' then null;
  end;
  select * into r from public.record_study_session(
    '00000000-0000-4000-b000-000000000021', t3, at14, at14 + interval '10 min', 10, null);
  if r.id <> s3 or r.remaining_minutes <> 20 then
    raise exception 'HU11 FAIL: el recibo de una tarea eliminada';
  end if;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000021', t3, at14, at14 + interval '10 min', 9, null);
    raise exception 'HU11 FAIL: carga distinta con tarea eliminada';
  exception when sqlstate 'CFA05' then null;
  end;
end $$;

-- ---------- Usuario B: aislamiento ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000011b","role":"authenticated"}';
do $$
declare
  r record;
begin
  if exists (select 1 from public.study_sessions) then
    raise exception 'HU11 FAIL: B ve sesiones de A';
  end if;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000031', '00000000-0000-4000-a000-0000000011a2',
      '2030-03-04T14:00:00Z', '2030-03-04T14:05:00Z', 5, null);
    raise exception 'HU11 FAIL: B registró en una tarea de A';
  exception when sqlstate 'CFA04' then null;
  end;
  begin
    perform public.record_study_session(
      '00000000-0000-4000-b000-000000000031', '00000000-0000-4000-a000-0000000011b1',
      '2030-03-04T14:00:00Z', '2030-03-04T14:05:00Z', 5, current_setting('hu11.d_acc')::uuid);
    raise exception 'HU11 FAIL: B vinculó una decisión de A';
  exception when sqlstate 'CFA04' then null;
  end;
  -- Claves por usuario: B usa la misma clave que A.
  select * into r from public.record_study_session(
    '00000000-0000-4000-b000-000000000011', '00000000-0000-4000-a000-0000000011b1',
    '2030-03-04T14:00:00Z', '2030-03-04T14:05:00Z', 5, null);
  if r.remaining_minutes <> 55 then
    raise exception 'HU11 FAIL: B no pudo usar una clave que usa A';
  end if;
end $$;

-- ---------- Sin sesión y anon ----------
set local request.jwt.claims = '{"role":"authenticated"}';
do $$
begin
  perform public.record_study_session(
    '00000000-0000-4000-b000-000000000041', '00000000-0000-4000-a000-0000000011a1',
    '2030-03-04T14:00:00Z', '2030-03-04T14:05:00Z', 5, null);
  raise exception 'HU11 FAIL: sin sesión debía fallar';
exception when sqlstate 'CFA01' then null;
end $$;

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
do $$
begin
  perform public.record_study_session(
    '00000000-0000-4000-b000-000000000041', '00000000-0000-4000-a000-0000000011a1',
    '2030-03-04T14:00:00Z', '2030-03-04T14:05:00Z', 5, null);
  raise exception 'HU11 FAIL: anon pudo ejecutar la RPC';
exception when insufficient_privilege then null;
end $$;

-- ---------- Estado final (como dueño) ----------
reset role;
do $$
begin
  if (select remaining_minutes from public.tasks where id = '00000000-0000-4000-a000-0000000011a1') <> 0
     or (select count(*) from public.study_sessions
          where user_id = '00000000-0000-4000-a000-00000000011a') <> 5
     or (select remaining_minutes from public.tasks where id = '00000000-0000-4000-a000-0000000011a3') <> 20 then
    raise exception 'HU11 FAIL: estado final inesperado';
  end if;
  raise notice 'HU11 OK: todas las comprobaciones pasaron';
end $$;

rollback;
