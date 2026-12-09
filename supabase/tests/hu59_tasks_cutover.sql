-- #59 · Verificación sobre una instancia desechable con las migraciones hasta
-- 202612090004 y el candidato exacto de supabase/pending/ ya ejecutado.
-- Los datos sintéticos de este script se revierten al terminar.

begin;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-4000-a000-00000000059c', 'hu59-cutover@example.invalid', 'authenticated', 'authenticated');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000059c","role":"authenticated"}';

do $$
declare
  v_subject uuid;
  v_task public.tasks%rowtype;
  v_forbidden name;
begin
  insert into public.subjects (user_id, course_code, group_code, name)
  values (auth.uid(), 'HU59', 'A', 'Materia sintética')
  returning id into v_subject;

  -- Las nueve columnas exactas del adaptador. RETURNING * refleja la lectura
  -- del resultado de PostgREST.
  insert into public.tasks (user_id, subject_id, title, due_at, priority,
                            estimated_minutes, remaining_minutes, divisible, status)
  values (auth.uid(), v_subject, 'HU59 corte', '2099-03-10', 2, 60, 40, true, 'pending')
  returning * into v_task;
  if v_task.revision <> 1 or v_task.deleted_at is not null then
    raise exception 'HU59 CORTE FAIL: valores gestionados por el servidor en el alta';
  end if;

  foreach v_forbidden in array array['id','revision','deleted_at','created_at','updated_at'] loop
    begin
      execute format(
        'insert into public.tasks (user_id, title, due_at, estimated_minutes, remaining_minutes, %I)
         values ($1, $2, $3, 60, 40, null)', v_forbidden
      ) using auth.uid(), 'Inserción sintética', v_task.due_at;
      raise exception 'HU59 CORTE FAIL: INSERT permitió %', v_forbidden;
    exception when insufficient_privilege then null;
    end;
  end loop;

  begin
    update public.tasks set remaining_minutes = 0 where id = v_task.id;
    raise exception 'HU59 CORTE FAIL: UPDATE directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.tasks where id = v_task.id;
    raise exception 'HU59 CORTE FAIL: DELETE directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    truncate public.tasks;
    raise exception 'HU59 CORTE FAIL: TRUNCATE permitido';
  exception when insufficient_privilege then null;
  end;

  perform public.record_study_session('00000000-0000-4000-a000-00000000059d',
    v_task.id, '2099-03-09T12:00:00Z', '2099-03-09T12:15:00Z', 15, null);

  begin
    perform public.patch_task(v_task.id, 1, '{"title":"Edición obsoleta"}');
    raise exception 'HU59 CORTE FAIL: una edición previa a la sesión se confirmó';
  exception when sqlstate 'CFA07' then null;
  end;

  select * into v_task from public.patch_task(v_task.id, 2, '{"title":"HU59 corte editada"}');
  if v_task.revision <> 3 or v_task.remaining_minutes <> 25 or v_task.estimated_minutes <> 60 then
    raise exception 'HU59 CORTE FAIL: patch_task no conservó el saldo vigente';
  end if;

  select * into v_task from public.set_task_status(v_task.id, 3, 'done');
  if v_task.revision <> 4 or v_task.remaining_minutes <> 25 then
    raise exception 'HU59 CORTE FAIL: set_task_status alteró el saldo';
  end if;
  perform public.soft_delete_task(v_task.id, 4);
  if exists (select 1 from public.tasks where id = v_task.id)
     or exists (select 1 from public.study_sessions where task_id = v_task.id) then
    raise exception 'HU59 CORTE FAIL: eliminación lógica visible';
  end if;

  if (select remaining_minutes from public.record_study_session(
    '00000000-0000-4000-a000-00000000059d', v_task.id,
    '2099-03-09T12:00:00Z', '2099-03-09T12:15:00Z', 15, null
  )) is distinct from 25 then
    raise exception 'HU59 CORTE FAIL: el reintento no recuperó el recibo';
  end if;

  begin
    delete from public.subjects where id = v_subject;
    raise exception 'HU59 CORTE FAIL: se borró la materia vinculada';
  exception when foreign_key_violation then null;
  end;
end $$;

set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
do $$
begin
  perform 1 from public.tasks;
  raise exception 'HU59 CORTE FAIL: anon lee tasks';
exception when insufficient_privilege then null;
end $$;

reset role;

do $$
begin
  if not exists (
    select from public.tasks t join public.study_sessions s on (s.task_id, s.user_id) = (t.id, t.user_id)
    where s.operation_id = '00000000-0000-4000-a000-00000000059d'
      and t.deleted_at is not null and t.revision = 5 and t.remaining_minutes = 25
      and s.remaining_minutes_after = 25
  ) then
    raise exception 'HU59 CORTE FAIL: el historial, la revisión o el saldo cambiaron';
  end if;
  raise notice 'HU59 CORTE OK: todas las comprobaciones pasaron';
end $$;

rollback;
