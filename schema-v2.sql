-- v2: lesson plans, teacher input, exercise assignments.
-- Only adds new tables; existing tables and rows are not changed.

-- Study settings per student (format and available time). Student and teacher can edit;
-- plan_level can only be changed by the teacher (guard trigger below).
create table if not exists public.study_profiles (
  student_id uuid primary key default auth.uid() references public.profiles(id) on delete cascade,
  lesson_format text not null default 'online' check (lesson_format in ('in_person','online')),
  lesson_minutes int not null default 60 check (lesson_minutes in (45,60,90)),
  lessons_per_week int not null default 1 check (lessons_per_week between 1 and 5),
  study_minutes_week int not null default 60 check (study_minutes_week between 0 and 600),
  plan_level text check (plan_level in ('A1','A2','B1','B2','C1')),
  updated_at timestamptz not null default now()
);

create or replace function public.guard_study_profile() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_teacher() then
    if tg_op = 'INSERT' then new.plan_level := null;
    else new.plan_level := old.plan_level; end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists study_profiles_guard on public.study_profiles;
create trigger study_profiles_guard before insert or update on public.study_profiles
  for each row execute function public.guard_study_profile();
revoke execute on function public.guard_study_profile() from public, anon, authenticated;

-- Teacher-only notes and focus areas (students cannot read this table).
create table if not exists public.teacher_notes (
  student_id uuid primary key references public.profiles(id) on delete cascade,
  notes text not null default '',
  focus text[] not null default '{}',
  updated_at timestamptz not null default now()
);

-- Exercises the teacher assigns. exercise_id points to the bank in exercises.js.
create table if not exists public.assignments (
  id bigint generated always as identity primary key,
  student_id uuid not null references public.profiles(id) on delete cascade,
  exercise_id text not null,
  note text not null default '',
  reason text not null default '',
  due_on date,
  status text not null default 'assigned' check (status in ('assigned','done')),
  answers jsonb,
  score int,
  max_score int,
  completed_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists assignments_student_idx on public.assignments(student_id, created_at desc);

-- Lessons the teacher has taught (lesson_id points to lessons.js).
create table if not exists public.lesson_log (
  id bigint generated always as identity primary key,
  student_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id text not null,
  lesson_format text not null check (lesson_format in ('in_person','online')),
  held_on date not null default current_date,
  summary text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists lesson_log_student_idx on public.lesson_log(student_id, held_on desc);

alter table public.study_profiles enable row level security;
alter table public.teacher_notes enable row level security;
alter table public.assignments enable row level security;
alter table public.lesson_log enable row level security;

-- study_profiles
drop policy if exists "sp read own or teacher" on public.study_profiles;
create policy "sp read own or teacher" on public.study_profiles for select
  using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "sp insert own or teacher" on public.study_profiles;
create policy "sp insert own or teacher" on public.study_profiles for insert
  with check (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "sp update own or teacher" on public.study_profiles;
create policy "sp update own or teacher" on public.study_profiles for update
  using (student_id = (select auth.uid()) or public.is_teacher())
  with check (student_id = (select auth.uid()) or public.is_teacher());

-- teacher_notes: teacher only
drop policy if exists "tn teacher all" on public.teacher_notes;
create policy "tn teacher all" on public.teacher_notes for all
  using (public.is_teacher()) with check (public.is_teacher());

-- assignments: teacher manages; student reads own and can only submit answers
drop policy if exists "as read own or teacher" on public.assignments;
create policy "as read own or teacher" on public.assignments for select
  using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "as insert teacher" on public.assignments;
create policy "as insert teacher" on public.assignments for insert
  with check (public.is_teacher());
drop policy if exists "as delete teacher" on public.assignments;
create policy "as delete teacher" on public.assignments for delete
  using (public.is_teacher());
drop policy if exists "as update own or teacher" on public.assignments;
create policy "as update own or teacher" on public.assignments for update
  using (student_id = (select auth.uid()) or public.is_teacher())
  with check (student_id = (select auth.uid()) or public.is_teacher());
revoke update on public.assignments from authenticated, anon;
grant update (status, answers, score, max_score, completed_at) on public.assignments to authenticated;

-- lesson_log: teacher writes; student reads own
drop policy if exists "ll read own or teacher" on public.lesson_log;
create policy "ll read own or teacher" on public.lesson_log for select
  using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "ll insert teacher" on public.lesson_log;
create policy "ll insert teacher" on public.lesson_log for insert with check (public.is_teacher());
drop policy if exists "ll delete teacher" on public.lesson_log;
create policy "ll delete teacher" on public.lesson_log for delete using (public.is_teacher());
