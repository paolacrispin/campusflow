-- #59 · Verificación del corte de permisos SIN dejarlo activo.
-- Aplica el contenido de supabase/pending/202612090003_tasks_cutover.sql
-- dentro de una transacción, comprueba que las escrituras directas fallan y
-- que las RPCs y el alta siguen funcionando, y termina en ROLLBACK.
-- Requiere las migraciones hasta 202612090002. Si una comprobación falla, se
-- aborta con "HU59 CORTE FAIL: ...".

begin;

-- Corte (mismo contenido que supabase/pending/202612090003_tasks_cutover.sql).
revoke all on public.tasks from anon, authenticated;
grant select on public.tasks to authenticated;
grant insert (user_id, subject_id, title, due_at, priority, estimated_minutes,
              remaining_minutes, divisible, status)
  on public.tasks to authenticated;
drop policy if exists tasks_update_active on public.tasks;
drop policy if exists tasks_delete_active on public.tasks;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-4000-a000-00000000059c', 'hu59-c@example.invalid', 'authenticated', 'authenticated');

set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000059c","role":"authenticated"}';

do $$
declare
  t uuid;
  r public.tasks%rowtype;
begin
  -- El alta sigue funcionando con las columnas de negocio.
  insert into public.tasks (user_id, title, due_at, estimated_minutes, remaining_minutes)
  values ('00000000-0000-4000-a000-00000000059c', 'HU59 corte', '2099-03-10', 60, 60)
  returning id into t;

  -- Columnas del servidor: denegadas.
  begin
    insert into public.tasks (user_id, title, due_at, estimated_minutes, remaining_minutes, revision)
    values ('00000000-0000-4000-a000-00000000059c', 'x', '2099-03-10', 60, 60, 5);
    raise exception 'HU59 CORTE FAIL: el alta fijó la revisión';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.tasks (id, user_id, title, due_at, estimated_minutes, remaining_minutes)
    values (gen_random_uuid(), '00000000-0000-4000-a000-00000000059c', 'x', '2099-03-10', 60, 60);
    raise exception 'HU59 CORTE FAIL: el alta fijó el ID';
  exception when insufficient_privilege then null;
  end;

  -- Escrituras directas: denegadas (también sobre filas propias).
  begin
    update public.tasks set remaining_minutes = 0 where id = t;
    raise exception 'HU59 CORTE FAIL: UPDATE directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.tasks where id = t;
    raise exception 'HU59 CORTE FAIL: DELETE directo permitido';
  exception when insufficient_privilege then null;
  end;
  begin
    truncate public.tasks;
    raise exception 'HU59 CORTE FAIL: TRUNCATE permitido';
  exception when insufficient_privilege then null;
  end;

  -- Las RPCs siguen funcionando.
  select * into r from public.patch_task(t, 1, '{"title":"HU59 corte editada"}');
  if r.revision <> 2 then raise exception 'HU59 CORTE FAIL: patch_task'; end if;
  select * into r from public.set_task_status(t, 2, 'done');
  if r.revision <> 3 then raise exception 'HU59 CORTE FAIL: set_task_status'; end if;
  perform public.soft_delete_task(t, 3);
  if exists (select 1 from public.tasks where id = t) then
    raise exception 'HU59 CORTE FAIL: soft_delete_task';
  end if;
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
do $$ begin raise notice 'HU59 CORTE OK: todas las comprobaciones pasaron'; end $$;

rollback;
