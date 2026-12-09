-- HU-12 / #28 · Limpieza de los datos sintéticos que deja
-- test/recommendation_feedback_repository_rls_test.dart en DESARROLLO.
-- Solo toca tareas con título «HU-12 sintética …» y lo que depende de ellas
-- (recibos de decisión y de valoración, y decisiones). Ejecutar como dueño en
-- el SQL Editor. Revisar primero el conteo (paso 1); el borrado (paso 2) va
-- en una transacción.

-- Paso 1 · Qué se borraría.
select t.user_id, count(distinct t.id) as tareas, count(f.id) as decisiones
  from public.tasks t
  left join public.recommendation_feedback f on f.task_id = t.id and f.user_id = t.user_id
 where t.title like 'HU-12 sintética %'
 group by t.user_id;

-- Paso 2 · Borrado en orden de dependencias.
begin;
delete from private.interaction_receipts r
 using public.tasks t
 where r.task_id = t.id and r.user_id = t.user_id
   and t.title like 'HU-12 sintética %';
delete from public.recommendation_feedback f
 using public.tasks t
 where f.task_id = t.id and f.user_id = t.user_id
   and t.title like 'HU-12 sintética %';
delete from public.tasks t
 where t.title like 'HU-12 sintética %';
commit;
