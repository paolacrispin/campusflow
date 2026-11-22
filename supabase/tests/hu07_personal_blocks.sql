-- HU-07 · Verificación de personal_blocks: CHECK, cruces y RLS con dos usuarios.
-- Ejecutar COMPLETO contra una base de DESARROLLO o desechable que tenga la
-- migración 202610300001. Todo ocurre en una transacción que termina en
-- ROLLBACK: no deja usuarios ni filas.
-- Si una comprobación falla, se aborta con "HU07 FAIL: ...".

begin;

insert into auth.users (id, email, aud, role)
values ('00000000-0000-4000-a000-00000000070a', 'hu07-a@example.invalid', 'authenticated', 'authenticated'),
       ('00000000-0000-4000-a000-00000000070b', 'hu07-b@example.invalid', 'authenticated', 'authenticated');

-- ---------- Usuario A: CRUD propio, cruces y validaciones ----------
set local role authenticated;
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000070a","role":"authenticated"}';

insert into public.personal_blocks (id, user_id, title, weekday, start_minute, end_minute, valid_from, valid_until)
values ('00000000-0000-4000-a000-0000000007a1', '00000000-0000-4000-a000-00000000070a', 'Sintético 1', 1, 600, 660, '2099-02-02', '2099-06-27'),
       ('00000000-0000-4000-a000-0000000007a2', '00000000-0000-4000-a000-00000000070a', 'Sintético 2', 1, 630, 690, '2099-02-02', '2099-06-27'),
       ('00000000-0000-4000-a000-0000000007a3', '00000000-0000-4000-a000-00000000070a', 'Sintético 3', 7, 0, 1440, '2099-02-02', '2099-02-02');

do $$
declare
  n integer;
  bad record;
begin
  if (select count(*) from public.personal_blocks) <> 3 then
    raise exception 'HU07 FAIL: se esperaban 3 bloqueos (cruces permitidos)';
  end if;

  update public.personal_blocks set title = 'Editado' where id = '00000000-0000-4000-a000-0000000007a1';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'HU07 FAIL: no pudo editar su bloqueo'; end if;

  delete from public.personal_blocks where id = '00000000-0000-4000-a000-0000000007a3';
  get diagnostics n = row_count;
  if n <> 1 then raise exception 'HU07 FAIL: no pudo borrar su bloqueo'; end if;
  raise notice 'HU07 OK: CRUD propio y cruces permitidos';

  for bad in
    select * from (values
      (0, 600, 660, date '2099-02-02', date '2099-06-27'),
      (8, 600, 660, '2099-02-02', '2099-06-27'),
      (1, -1, 660, '2099-02-02', '2099-06-27'),
      (1, 600, 1441, '2099-02-02', '2099-06-27'),
      (1, 600, 600, '2099-02-02', '2099-06-27'),
      (1, 1380, 60, '2099-02-02', '2099-06-27'),
      (1, 600, 660, '2099-06-27', '2099-02-02')
    ) as v(weekday, s, e, f, u)
  loop
    begin
      insert into public.personal_blocks (user_id, title, weekday, start_minute, end_minute, valid_from, valid_until)
      values ('00000000-0000-4000-a000-00000000070a', 'Inválido', bad.weekday, bad.s, bad.e, bad.f, bad.u);
      raise exception 'HU07 FAIL: aceptó valores inválidos %', bad;
    exception when check_violation then null;
    end;
  end loop;

  begin
    insert into public.personal_blocks (user_id, title, weekday, start_minute, end_minute, valid_from, valid_until)
    values ('00000000-0000-4000-a000-00000000070a', null, 1, 600, 660, '2099-02-02', '2099-06-27');
    raise exception 'HU07 FAIL: aceptó título nulo';
  exception when not_null_violation then null;
  end;
  raise notice 'HU07 OK: valores inválidos rechazados';
end $$;

-- ---------- Usuario B: no alcanza lo de A ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000070b","role":"authenticated"}';

insert into public.personal_blocks (id, user_id, title, weekday, start_minute, end_minute, valid_from, valid_until)
values ('00000000-0000-4000-a000-0000000007b1', '00000000-0000-4000-a000-00000000070b', 'Sintético B', 1, 600, 660, '2099-02-02', '2099-06-27');

do $$
declare n integer;
begin
  if (select count(*) from public.personal_blocks) <> 1 then
    raise exception 'HU07 FAIL: B ve bloqueos ajenos';
  end if;
  update public.personal_blocks set title = 'Ajeno' where id = '00000000-0000-4000-a000-0000000007a1';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU07 FAIL: B editó un bloqueo de A'; end if;
  delete from public.personal_blocks where id = '00000000-0000-4000-a000-0000000007a1';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU07 FAIL: B borró un bloqueo de A'; end if;
  begin
    insert into public.personal_blocks (user_id, title, weekday, start_minute, end_minute, valid_from, valid_until)
    values ('00000000-0000-4000-a000-00000000070a', 'Ajeno', 1, 600, 660, '2099-02-02', '2099-06-27');
    raise exception 'HU07 FAIL: B insertó a nombre de A';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.personal_blocks set user_id = '00000000-0000-4000-a000-00000000070a'
      where id = '00000000-0000-4000-a000-0000000007b1';
    raise exception 'HU07 FAIL: B transfirió su bloqueo a A';
  exception when insufficient_privilege then null;
  end;
  raise notice 'HU07 OK: B aislado de A';
end $$;

-- ---------- Usuario A: no alcanza lo de B; lo suyo quedó intacto ----------
set local request.jwt.claims = '{"sub":"00000000-0000-4000-a000-00000000070a","role":"authenticated"}';

do $$
declare n integer;
begin
  if (select count(*) from public.personal_blocks) <> 2 then
    raise exception 'HU07 FAIL: A ve bloqueos ajenos o perdió los suyos';
  end if;
  if (select title from public.personal_blocks where id = '00000000-0000-4000-a000-0000000007a1') <> 'Editado' then
    raise exception 'HU07 FAIL: el bloqueo de A fue alterado';
  end if;
  update public.personal_blocks set title = 'Ajeno' where id = '00000000-0000-4000-a000-0000000007b1';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU07 FAIL: A editó un bloqueo de B'; end if;
  delete from public.personal_blocks where id = '00000000-0000-4000-a000-0000000007b1';
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'HU07 FAIL: A borró un bloqueo de B'; end if;
  begin
    insert into public.personal_blocks (user_id, title, weekday, start_minute, end_minute, valid_from, valid_until)
    values ('00000000-0000-4000-a000-00000000070b', 'Ajeno', 1, 600, 660, '2099-02-02', '2099-06-27');
    raise exception 'HU07 FAIL: A insertó a nombre de B';
  exception when insufficient_privilege then null;
  end;
  raise notice 'HU07 OK: A aislado de B y datos intactos';
end $$;

-- ---------- Sin sesión ----------
reset role;
set local role anon;
set local request.jwt.claims = '{"role":"anon"}';

do $$ begin
  begin
    perform 1 from public.personal_blocks;
    raise exception 'HU07 FAIL: anon pudo consultar bloqueos';
  exception when insufficient_privilege then null;
  end;
  raise notice 'HU07 OK: anon sin acceso';
end $$;

reset role;
rollback;
