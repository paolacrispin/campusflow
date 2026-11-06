"""Regression test in a disposable PostgreSQL container; never targets Supabase."""
from pathlib import Path
import subprocess
import time
import uuid

root = Path(__file__).resolve().parents[1]
name = 'campusflow-rls-' + uuid.uuid4().hex[:12]

def docker(*args, **kwargs):
    return subprocess.run(['docker', *args], check=True, **kwargs)

def sql(statement):
    docker('exec', '-i', name, 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1',
           input=statement, text=True, stdout=subprocess.DEVNULL)

try:
    docker('run', '--detach', '--rm', '--name', name,
           '-e', 'POSTGRES_PASSWORD=disposable-test-only', 'postgres:17-alpine',
           stdout=subprocess.DEVNULL)
    for attempt in range(60):
        ready = subprocess.run(['docker', 'exec', name, 'pg_isready', '-U', 'postgres'],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if ready.returncode == 0:
            break
        time.sleep(1)
    else:
        raise RuntimeError('PostgreSQL did not start')
    sql("""
      create role anon nologin; create role authenticated nologin;
      create schema auth;
      create table auth.users(id uuid primary key);
      create function auth.uid() returns uuid language sql stable as
        $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
      grant usage on schema auth to authenticated;
      grant execute on function auth.uid() to authenticated;
    """)
    sql((root / 'supabase/migrations/202610300001_initial.sql').read_text())
    users = [f'00000000-0000-0000-0000-{i:012d}' for i in (1, 2, 3)]
    sql('insert into auth.users values ' + ','.join(f"('{u}')" for u in users) + ';')
    tables = ['profiles', 'subjects', 'schedule_blocks', 'personal_blocks', 'tasks',
              'study_sessions', 'recommendation_feedback', 'user_preferences']
    for index, user in enumerate(users[:2], 1):
        subject = f'10000000-0000-0000-0000-{index:012d}'
        task = f'20000000-0000-0000-0000-{index:012d}'
        sql(f"""
          set role authenticated; set request.jwt.claim.sub = '{user}';
          insert into profiles(user_id) values ('{user}');
          insert into subjects(id,user_id,course_code,group_code,name) values ('{subject}','{user}','SYN','G','Synthetic');
          insert into schedule_blocks(user_id,subject_id,weekday,start_minute,end_minute,valid_from,valid_until)
            values ('{user}','{subject}',1,480,540,'2026-01-01','2026-06-01');
          insert into personal_blocks(user_id,title,weekday,start_minute,end_minute,valid_from,valid_until)
            values ('{user}','Synthetic',1,600,660,'2026-01-01','2026-06-01');
          insert into tasks(id,user_id,subject_id,title,due_at,estimated_minutes,remaining_minutes)
            values ('{task}','{user}','{subject}','Synthetic','2026-06-01',30,30);
          insert into study_sessions(user_id,task_id,started_at,minutes_worked)
            values ('{user}','{task}','2026-01-01',10);
          insert into recommendation_feedback(user_id,task_id,suggested_start_at,suggested_minutes,decision)
            values ('{user}','{task}','2026-01-01',10,'accepted');
          insert into user_preferences(user_id) values ('{user}');
        """)
    for user in users[:2]:
        other = users[1] if user == users[0] else users[0]
        for table in tables:
            sql(f"""
              set role authenticated; set request.jwt.claim.sub = '{user}';
              do $$ declare n integer; row_data jsonb; begin
                select count(*) into n from {table};
                if n <> 1 then raise exception 'read isolation failed: {table}'; end if;
                update {table} set user_id=user_id where user_id='{other}';
                get diagnostics n = row_count;
                if n <> 0 then raise exception 'cross update allowed'; end if;
                delete from {table} where user_id='{other}';
                get diagnostics n = row_count;
                if n <> 0 then raise exception 'cross delete allowed'; end if;
                update {table} set user_id=user_id where user_id='{user}';
                get diagnostics n = row_count;
                if n <> 1 then raise exception 'own update denied'; end if;
                begin
                  update {table} set user_id='{users[2]}' where user_id='{user}';
                  raise exception 'ownership transfer allowed';
                exception when insufficient_privilege then null; end;
                select to_jsonb(t) into row_data from {table} t limit 1;
                row_data = row_data || jsonb_build_object('user_id','{users[2]}');
                if row_data ? 'id' then row_data = row_data || jsonb_build_object('id',gen_random_uuid()); end if;
                begin
                  insert into {table} select (jsonb_populate_record(null::{table},row_data)).*;
                  raise exception 'cross insert allowed';
                exception when insufficient_privilege then null; end;
              end $$;
            """)
    for table in tables:
        sql(f"""
          set role anon;
          do $$ begin
            begin perform * from {table}; raise exception 'anonymous access allowed';
            exception when insufficient_privilege then null; end;
          end $$;
        """)
    for user in users[:2]:
        for table in reversed(tables):
            sql(f"""
              set role authenticated; set request.jwt.claim.sub = '{user}';
              do $$ declare n integer; begin
                delete from {table} where user_id='{user}'; get diagnostics n = row_count;
                if n <> 1 then raise exception 'own delete denied: {table}'; end if;
              end $$;
            """)
    print('PASS: 8 tables, 2 users, own CRUD, cross-user read/write denial, anonymous denial')
finally:
    subprocess.run(['docker', 'rm', '-f', name], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
