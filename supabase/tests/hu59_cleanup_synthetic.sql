-- #59 · Limpieza de los datos sintéticos que deja
-- test/task_revision_repository_rls_test.dart en DESARROLLO.
-- Solo toca tareas con título «HU-59 sintética …» (activas o eliminadas
-- lógicamente) y lo que depende de ellas (recibos, decisiones y sesiones).
-- Ejecutar como dueño en el SQL Editor. Revisar primero el conteo (paso 1);
-- el borrado (paso 2) va en una transacción.

-- Paso 1 · Qué se borraría.
select t.user_id, count(*) as tareas, count(t.deleted_at) as eliminadas
  from public.tasks t
 where t.title like 'HU-59 sintética %'
 group by t.user_id;

-- Paso 2 · Borrado en orden de dependencias.
begin;
delete from private.interaction_receipts r
 using public.tasks t
 where r.task_id = t.id and r.user_id = t.user_id
   and t.title like 'HU-59 sintética %';
delete from public.recommendation_feedback f
 using public.tasks t
 where f.task_id = t.id and f.user_id = t.user_id
   and t.title like 'HU-59 sintética %';
delete from public.study_sessions s
 using public.tasks t
 where s.task_id = t.id and s.user_id = t.user_id
   and t.title like 'HU-59 sintética %';
delete from public.tasks t
 where t.title like 'HU-59 sintética %';
commit;
