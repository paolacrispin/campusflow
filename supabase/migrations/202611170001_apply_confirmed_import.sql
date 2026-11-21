-- HU-04 · RPC transaccional para guardar un horario importado y confirmado.
-- DESARROLLO: revisar y aplicar de forma consciente (requiere revisión de la líder).
--
-- Semántica (ver docs/02_DATA_CONTRACTS.md, sección HU-04):
--   * Una llamada = una transacción: si algo falla no queda nada a medias.
--   * Upsert de materias por (user_id, course_code, group_code).
--   * Borra SOLO bloques source='pdf_upsa' del usuario cuya vigencia se cruza
--     con [p_valid_from, p_valid_until]; los bloques 'manual' nunca se tocan.
--   * Inserta los bloques nuevos sin duplicados; omite los que ya existen
--     como bloque manual idéntico (misma materia, día, horas y vigencia cruzada).
--   * Idempotente: repetir la llamada deja el mismo conjunto de filas
--     (los id/import_batch_id de los bloques PDF se regeneran).
--   * SECURITY INVOKER: corre con el rol del usuario, por lo que las
--     políticas RLS de subjects/schedule_blocks siguen siendo la autoridad.
--
-- Formato JSON esperado (lo arma lib/data/supabase_schedule_repository.dart):
--   p_subjects: [{"code","grp","name","instructor"}]
--   p_blocks:   [{"code","grp","weekday","start_minute","end_minute","room"}]

create or replace function public.apply_confirmed_import(
  p_valid_from date,
  p_valid_until date,
  p_subjects jsonb,
  p_blocks jsonb
) returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_batch uuid := gen_random_uuid();
begin
  if v_user is null then
    raise exception 'not authenticated' using errcode = '28000';
  end if;
  if p_valid_from is null or p_valid_until is null or p_valid_until < p_valid_from then
    raise exception 'invalid validity range' using errcode = '22023';
  end if;
  if jsonb_typeof(p_subjects) is distinct from 'array'
     or jsonb_typeof(p_blocks) is distinct from 'array' then
    raise exception 'subjects and blocks must be arrays' using errcode = '22023';
  end if;
  if jsonb_array_length(p_subjects) = 0
     or jsonb_array_length(p_subjects) > 50
     or jsonb_array_length(p_blocks) > 200 then
    raise exception 'invalid batch size' using errcode = '22023';
  end if;

  -- Validaciones de contenido (el cliente ya valida; aquí no se confía en él).
  if exists (
    select 1
      from jsonb_to_recordset(p_subjects) as s(code text, grp text, name text, instructor text)
     where coalesce(btrim(s.code), '') = ''
        or coalesce(btrim(s.grp), '') = ''
        or coalesce(btrim(s.name), '') = ''
  ) then
    raise exception 'incomplete subject' using errcode = '22023';
  end if;

  if exists (
    select 1
      from jsonb_to_recordset(p_subjects) as s(code text, grp text)
     group by btrim(s.code), btrim(s.grp)
    having count(*) > 1
  ) then
    raise exception 'duplicated subject' using errcode = '22023';
  end if;

  if exists (
    select 1
      from jsonb_to_recordset(p_blocks) as b(code text, grp text)
     where not exists (
       select 1
         from jsonb_to_recordset(p_subjects) as s(code text, grp text)
        where btrim(s.code) = btrim(b.code) and btrim(s.grp) = btrim(b.grp))
  ) then
    raise exception 'block without subject' using errcode = '22023';
  end if;

  -- Serializa importaciones concurrentes del mismo usuario.
  perform pg_advisory_xact_lock(hashtextextended('apply_confirmed_import:' || v_user::text, 0));

  -- 1. Materias: crear o actualizar nombre/docente. RLS exige user_id = auth.uid().
  insert into public.subjects (user_id, course_code, group_code, name, instructor)
  select v_user, btrim(s.code), btrim(s.grp), btrim(s.name), nullif(btrim(s.instructor), '')
    from jsonb_to_recordset(p_subjects) as s(code text, grp text, name text, instructor text)
  on conflict (user_id, course_code, group_code)
  do update set name = excluded.name, instructor = excluded.instructor;

  -- 2. Reemplazar la importación PDF anterior del mismo periodo (nunca 'manual').
  delete from public.schedule_blocks
   where user_id = v_user
     and source = 'pdf_upsa'
     and valid_from <= p_valid_until
     and valid_until >= p_valid_from;

  -- 3. Insertar bloques sin duplicados; omitir los que ya existen como manuales.
  --    Valores fuera de rango los rechazan los CHECK de la tabla (aborta todo).
  insert into public.schedule_blocks
    (user_id, subject_id, weekday, start_minute, end_minute,
     valid_from, valid_until, room, source, import_batch_id)
  select v_user, s.id, b.weekday, b.start_minute, b.end_minute,
         p_valid_from, p_valid_until, b.room, 'pdf_upsa', v_batch
    from (
      select distinct on (code, grp, weekday, start_minute, end_minute)
             code, grp, weekday, start_minute, end_minute, room
        from (
          select btrim(r.code) as code, btrim(r.grp) as grp,
                 r.weekday::smallint as weekday,
                 r.start_minute::smallint as start_minute,
                 r.end_minute::smallint as end_minute,
                 nullif(btrim(r.room), '') as room
            from jsonb_to_recordset(p_blocks)
                 as r(code text, grp text, weekday int, start_minute int, end_minute int, room text)
        ) raw
       order by code, grp, weekday, start_minute, end_minute, room nulls last
    ) b
    join public.subjects s
      on s.user_id = v_user
     and s.course_code = b.code
     and s.group_code = b.grp
   where not exists (
     select 1 from public.schedule_blocks m
      where m.user_id = v_user
        and m.source = 'manual'
        and m.subject_id = s.id
        and m.weekday = b.weekday
        and m.start_minute = b.start_minute
        and m.end_minute = b.end_minute
        and m.valid_from <= p_valid_until
        and m.valid_until >= p_valid_from);

  return v_batch;
end;
$$;

revoke all on function public.apply_confirmed_import(date, date, jsonb, jsonb) from public, anon;
grant execute on function public.apply_confirmed_import(date, date, jsonb, jsonb) to authenticated;
