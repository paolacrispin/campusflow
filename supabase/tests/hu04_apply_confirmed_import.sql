-- HU-04 · Verificación de apply_confirmed_import + RLS con dos usuarios.
-- Ejecutar COMPLETO en el SQL Editor de un proyecto de DESARROLLO, después de
-- aplicar la migración 202611170001. Todo ocurre dentro de una transacción que
-- termina en ROLLBACK: no deja usuarios ni filas.
-- Si una comprobación falla, se aborta con "HU04 FAIL: ...". Si todo pasa,
-- verás los avisos "HU04 OK: ..." en la pestaña de mensajes.

begin;

-- Usuarios sintéticos (solo existen durante esta transacción).
insert into auth.users (id, email, aud, role)
values ('00000000-0000-4000-a000-00000000000a', 'hu04-a@example.invalid', 'authenticated', 'authenticated'),
       ('00000000-0000-4000-a000-00000000000b', 'hu04-b@example.invalid', 'authenticated', 'authenticated');

-- ---------- Usuario A ----------
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000000a","role":"authenticated"}';

select public.apply_confirmed_import(
  '2099-02-02', '2099-06-27',
  '[{"code":"ZZT101","grp":"A","name":"Sintética I","instructor":null},
    {"code":"ZZT101","grp":"Z2","name":"Sintética I","instructor":null}]',
  '[{"code":"ZZT101","grp":"A","weekday":1,"start_minute":450,"end_minute":540,"room":"S-1"},
    {"code":"ZZT101","grp":"A","weekday":1,"start_minute":450,"end_minute":540,"room":"S-1"},
    {"code":"ZZT101","grp":"Z2","weekday":1,"start_minute":450,"end_minute":540,"room":null}]'
);

do $$ begin
  if (select count(*) from public.schedule_blocks) <> 2 then
    raise exception 'HU04 FAIL: se esperaban 2 bloques (duplicado del lote eliminado)';
  end if;
  raise notice 'HU04 OK: primera importación sin duplicados';
end $$;

-- Bloque manual (distinto) que no debe perderse al reimportar.
insert into public.schedule_blocks (user_id, subject_id, weekday, start_minute, end_minute, valid_from, valid_until, source)
select '00000000-0000-4000-a000-00000000000a', id, 5, 900, 960, '2099-02-02', '2099-06-27', 'manual'
  from public.subjects where course_code = 'ZZT101' and group_code = 'A';

-- Reimportación idéntica.
select public.apply_confirmed_import(
  '2099-02-02', '2099-06-27',
  '[{"code":"ZZT101","grp":"A","name":"Sintética I","instructor":null},
    {"code":"ZZT101","grp":"Z2","name":"Sintética I","instructor":null}]',
  '[{"code":"ZZT101","grp":"A","weekday":1,"start_minute":450,"end_minute":540,"room":"S-1"},
    {"code":"ZZT101","grp":"Z2","weekday":1,"start_minute":450,"end_minute":540,"room":null}]'
);

do $$ begin
  if (select count(*) from public.schedule_blocks where source = 'pdf_upsa') <> 2 then
    raise exception 'HU04 FAIL: reimportar duplicó bloques PDF';
  end if;
  if (select count(*) from public.schedule_blocks where source = 'manual') <> 1 then
    raise exception 'HU04 FAIL: reimportar borró el bloque manual';
  end if;
  if (select count(*) from public.subjects) <> 2 then
    raise exception 'HU04 FAIL: reimportar duplicó materias';
  end if;
  raise notice 'HU04 OK: reimportación idempotente y bloque manual intacto';
end $$;

-- El CHECK del bloque inválido se evalúa después de actualizar materias y
-- borrar el lote PDF previo. Comparar filas completas, también IDs y lote.
do $$
declare
  before_subjects jsonb;
  before_blocks jsonb;
begin
  select jsonb_agg(to_jsonb(s) order by s.id)
    into before_subjects from public.subjects s;
  select jsonb_agg(to_jsonb(b) order by b.id)
    into before_blocks from public.schedule_blocks b;
  begin
    perform public.apply_confirmed_import(
      '2099-02-02', '2099-06-27',
      '[{"code":"ZZT101","grp":"A","name":"Cambio que debe revertirse","instructor":null},
        {"code":"ZZT303","grp":"A","name":"Nueva","instructor":null}]',
      '[{"code":"ZZT101","grp":"A","weekday":3,"start_minute":450,"end_minute":540,"room":null},
        {"code":"ZZT303","grp":"A","weekday":9,"start_minute":0,"end_minute":60,"room":null}]'
    );
    raise exception 'HU04 FAIL: aceptó weekday=9';
  exception when check_violation then null;
  end;
  if before_subjects is distinct from
       (select jsonb_agg(to_jsonb(s) order by s.id) from public.subjects s)
     or before_blocks is distinct from
       (select jsonb_agg(to_jsonb(b) order by b.id) from public.schedule_blocks b) then
    raise exception 'HU04 FAIL: el lote inválido alteró materias o el lote anterior';
  end if;
  raise notice 'HU04 OK: lote inválido revertido por completo';
end $$;

-- ---------- Usuario B ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000000b","role":"authenticated"}';

do $$
declare n int;
begin
  if (select count(*) from public.schedule_blocks) <> 0
     or (select count(*) from public.subjects) <> 0 then
    raise exception 'HU04 FAIL: B ve filas de A';
  end if;

  update public.schedule_blocks set room = 'x' where true;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU04 FAIL: B modificó filas de A'; end if;

  delete from public.schedule_blocks where true;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU04 FAIL: B borró filas de A'; end if;

  begin
    insert into public.schedule_blocks (user_id, weekday, start_minute, end_minute, valid_from, valid_until)
    values ('00000000-0000-4000-a000-00000000000a', 1, 0, 60, '2099-02-02', '2099-06-27');
    raise exception 'HU04 FAIL: B insertó a nombre de A';
  exception when insufficient_privilege then null; -- RLS with check
  end;

  -- B importa lo mismo: debe quedar aislado de A.
  perform public.apply_confirmed_import(
    '2099-02-02', '2099-06-27',
    '[{"code":"ZZT101","grp":"A","name":"Sintética I","instructor":null}]',
    '[{"code":"ZZT101","grp":"A","weekday":1,"start_minute":450,"end_minute":540,"room":null}]'
  );
  if (select count(*) from public.schedule_blocks) <> 1 then
    raise exception 'HU04 FAIL: importación de B incorrecta';
  end if;
  raise notice 'HU04 OK: RLS aísla a B de A';
end $$;

-- ---------- Sin sesión ----------
set local request.jwt.claims = '{}';
do $$ begin
  begin
    perform public.apply_confirmed_import('2099-02-02', '2099-06-27',
      '[{"code":"ZZT101","grp":"A","name":"x","instructor":null}]', '[]');
    raise exception 'HU04 FAIL: aceptó llamada sin usuario';
  exception when invalid_authorization_specification then null; -- 28000
  end;
  raise notice 'HU04 OK: sin sesión se rechaza';
end $$;

-- ---------- Comprobación final como A ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000000a","role":"authenticated"}';
do $$ begin
  if (select count(*) from public.schedule_blocks) <> 3 then
    raise exception 'HU04 FAIL: la importación de B alteró a A';
  end if;
  raise notice 'HU04 OK: todas las comprobaciones pasaron';
end $$;

-- Si llegas a ver esta fila en "Results", TODAS las comprobaciones pasaron.
select 'HU04 OK: todas las comprobaciones pasaron' as resultado;

reset role;
rollback;
