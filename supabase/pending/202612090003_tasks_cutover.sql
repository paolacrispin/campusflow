-- #59 · Corte de permisos de Tareas.
--
-- Está en supabase/pending/ para que ninguna herramienta la aplique por
-- error. Al activarla, moverla a supabase/migrations/ con fecha nueva.
--
-- ⚠ NO APLICAR hasta que esté integrado el cliente de Tareas compatible (PR de
-- la líder) que usa patch_task, set_task_status y soft_delete_task. Mientras
-- tanto, el cliente actual sigue usando UPDATE/DELETE directos.
--
-- Depende de 202612090002_tasks_revision_soft_delete.sql.
--
-- Qué hace:
--   1. Retira UPDATE, DELETE y TRUNCATE directos sobre tasks: editar, cambiar
--      estado y eliminar solo es posible por las RPCs con revisión.
--   2. Limita el alta directa a las columnas de negocio; dueño (RLS),
--      revisión, marca de eliminación y fechas los fija el servidor.
--   3. Retira las políticas de las rutas anteriores.

begin;

revoke all on public.tasks from anon, authenticated;
grant select on public.tasks to authenticated;
grant insert (user_id, subject_id, title, due_at, priority, estimated_minutes,
              remaining_minutes, divisible, status)
  on public.tasks to authenticated;

drop policy if exists tasks_update_active on public.tasks;
drop policy if exists tasks_delete_active on public.tasks;

do $$
begin
  if has_table_privilege('authenticated', 'public.tasks',
       'update, delete, truncate, references, trigger') then
    raise exception '#59 corte: authenticated conserva escrituras directas sobre tasks';
  end if;
  if has_column_privilege('authenticated', 'public.tasks', 'revision', 'insert')
     or has_column_privilege('authenticated', 'public.tasks', 'deleted_at', 'insert')
     or has_column_privilege('authenticated', 'public.tasks', 'id', 'insert') then
    raise exception '#59 corte: el alta directa puede fijar columnas del servidor';
  end if;
  if not has_column_privilege('authenticated', 'public.tasks', 'title', 'insert')
     or not has_table_privilege('authenticated', 'public.tasks', 'select') then
    raise exception '#59 corte: authenticated perdió el alta o la lectura';
  end if;
  if has_table_privilege('anon', 'public.tasks', 'select, insert, update, delete') then
    raise exception '#59 corte: anon tiene acceso a tasks';
  end if;
end $$;

commit;
