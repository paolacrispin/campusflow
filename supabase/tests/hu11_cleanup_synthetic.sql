-- HU-11 / #12 · Limpieza de los datos sintéticos que deja
-- test/study_session_repository_rls_test.dart en DESARROLLO.
-- Solo toca tareas con título «HU-11 sintética …» (activas, completadas o
-- eliminadas lógicamente) y lo que depende de ellas (sesiones, recibos y
-- decisiones). Ejecutar como dueño en el SQL Editor. Revisar primero el
-- conteo (paso 1); el borrado (paso 2) va en una transacción.

-- Paso 1 · Qué se borraría.
select t.user_id,
       count(distinct t.id) as tareas,
       count(distinct t.id) filter (where t.deleted_at is not null) as eliminadas,
       count(s.id) as sesiones
  from public.tasks t
  left join public.study_sessions s
    on s.task_id = t.id and s.user_id = t.user_id
 where t.title like 'HU-11 sintética %'
 group by t.user_id;

-- Paso 2 · Borrado en orden de dependencias: las sesiones primero, porque
-- pueden apuntar a una decisión (study_sessions_decision_fkey).
begin;
delete from public.study_sessions s
 using public.tasks t
 where s.task_id = t.id and s.user_id = t.user_id
   and t.title like 'HU-11 sintética %';
delete from private.interaction_receipts r
 using public.tasks t
 where r.task_id = t.id and r.user_id = t.user_id
   and t.title like 'HU-11 sintética %';
delete from public.recommendation_feedback f
 using public.tasks t
 where f.task_id = t.id and f.user_id = t.user_id
   and t.title like 'HU-11 sintética %';
delete from public.tasks t
 where t.title like 'HU-11 sintética %';
commit;
