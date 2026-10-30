-- DABE Student Planner: esquema inicial para Supabase Postgres (DESARROLLO).
-- Revisar y aplicar de forma consciente; no es una migración aplicada ni verificada en DB.
-- Todas las tablas de usuario requieren auth.uid() y RLS.

create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  timezone text not null default 'America/La_Paz',
  created_at timestamptz not null default now()
);

create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  course_code text not null,
  group_code text not null,
  name text not null,
  instructor text,
  created_at timestamptz not null default now(),
  unique (id, user_id),
  unique (user_id, course_code, group_code)
);

create table if not exists public.schedule_blocks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid references public.subjects(id),
  weekday smallint not null check (weekday between 1 and 7),
  start_minute smallint not null check (start_minute >= 0 and start_minute < 1440),
  end_minute smallint not null check (end_minute > 0 and end_minute <= 1440),
  valid_from date not null,
  valid_until date not null,
  room text,
  source text not null default 'manual' check (source in ('manual','pdf_upsa')),
  import_batch_id uuid,
  created_at timestamptz not null default now(),
  check (start_minute < end_minute),
  check (valid_until >= valid_from),
  unique (id, user_id),
  foreign key (subject_id, user_id) references public.subjects(id, user_id)
);

create table if not exists public.personal_blocks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  weekday smallint not null check (weekday between 1 and 7),
  start_minute smallint not null check (start_minute >= 0 and start_minute < 1440),
  end_minute smallint not null check (end_minute > 0 and end_minute <= 1440),
  valid_from date not null,
  valid_until date not null,
  check (start_minute < end_minute),
  check (valid_until >= valid_from)
);

create table if not exists public.tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  subject_id uuid,
  title text not null,
  due_at timestamptz not null,
  priority smallint not null default 2 check (priority between 1 and 3),
  estimated_minutes integer not null check (estimated_minutes > 0),
  remaining_minutes integer not null check (remaining_minutes >= 0),
  divisible boolean not null default true,
  status text not null default 'pending' check (status in ('pending','done')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (remaining_minutes <= estimated_minutes),
  unique (id, user_id),
  foreign key (subject_id, user_id) references public.subjects(id, user_id)
);

create table if not exists public.study_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  task_id uuid not null,
  started_at timestamptz not null,
  ended_at timestamptz,
  minutes_worked integer not null check (minutes_worked > 0),
  created_at timestamptz not null default now(),
  check (ended_at is null or ended_at >= started_at),
  foreign key (task_id, user_id) references public.tasks(id, user_id)
);

create table if not exists public.recommendation_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  task_id uuid not null,
  suggested_start_at timestamptz not null,
  suggested_minutes integer not null check (suggested_minutes > 0),
  decision text not null check (decision in ('accepted','rejected')),
  useful boolean,
  reason_code text,
  created_at timestamptz not null default now(),
  foreign key (task_id, user_id) references public.tasks(id, user_id)
);

create table if not exists public.user_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  study_start_minute smallint not null default 480,
  study_end_minute smallint not null default 1320,
  min_session_minutes smallint not null default 20,
  buffer_minutes smallint not null default 5,
  check (study_start_minute >= 0 and study_start_minute < 1440),
  check (study_end_minute > 0 and study_end_minute <= 1440),
  check (study_start_minute < study_end_minute),
  check (min_session_minutes > 0),
  check (buffer_minutes >= 0)
);

create index if not exists schedule_blocks_user_weekday_idx on public.schedule_blocks (user_id, weekday);
create index if not exists tasks_user_due_idx on public.tasks (user_id, due_at);
create index if not exists personal_blocks_user_weekday_idx on public.personal_blocks (user_id, weekday);

alter table public.profiles enable row level security;
alter table public.subjects enable row level security;
alter table public.schedule_blocks enable row level security;
alter table public.personal_blocks enable row level security;
alter table public.tasks enable row level security;
alter table public.study_sessions enable row level security;
alter table public.recommendation_feedback enable row level security;
alter table public.user_preferences enable row level security;

-- Regla CRUD básica: cada persona opera exclusivamente sus propias filas.
create policy profiles_own on public.profiles for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy subjects_own on public.subjects for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy schedule_blocks_own on public.schedule_blocks for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy personal_blocks_own on public.personal_blocks for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy tasks_own on public.tasks for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy study_sessions_own on public.study_sessions for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy recommendation_feedback_own on public.recommendation_feedback for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy user_preferences_own on public.user_preferences for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- Minimizar superficie de Data API. Supabase recomienda revisar exposed schemas y grants.
revoke all on public.profiles, public.subjects, public.schedule_blocks,
  public.personal_blocks, public.tasks, public.study_sessions,
  public.recommendation_feedback, public.user_preferences from anon;
grant select, insert, update, delete on
  public.profiles, public.subjects, public.schedule_blocks,
  public.personal_blocks, public.tasks, public.study_sessions,
  public.recommendation_feedback, public.user_preferences to authenticated;

-- TODO: RPC autenticada transaccional para aplicar lote confirmado de importación
-- y para descontar minutos de tarea al registrar sesión. No usar dos requests
-- independientes suponiendo que forman una sola transacción.
