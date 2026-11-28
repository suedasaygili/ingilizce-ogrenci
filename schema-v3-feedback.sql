-- v3: feedback from students. Only adds a new table; existing data is not changed.
create table if not exists public.feedback (
  id bigint generated always as identity primary key,
  student_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  topic text not null check (topic in ('lesson','exercise','site','other')),
  rating int check (rating between 1 and 5),
  message text not null check (length(message) between 1 and 4000),
  is_read boolean not null default false,
  teacher_reply text,
  replied_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists feedback_created_idx on public.feedback(created_at desc);
alter table public.feedback enable row level security;

drop policy if exists "fb insert own" on public.feedback;
create policy "fb insert own" on public.feedback for insert
  with check (student_id = (select auth.uid()));
drop policy if exists "fb read own or teacher" on public.feedback;
create policy "fb read own or teacher" on public.feedback for select
  using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "fb update teacher" on public.feedback;
create policy "fb update teacher" on public.feedback for update
  using (public.is_teacher()) with check (public.is_teacher());
drop policy if exists "fb delete teacher" on public.feedback;
create policy "fb delete teacher" on public.feedback for delete
  using (public.is_teacher());
-- students can only set these columns when they insert; only the teacher updates read/reply
revoke insert, update on public.feedback from anon, authenticated;
grant insert (topic, rating, message) on public.feedback to authenticated;
grant update (is_read, teacher_reply, replied_at) on public.feedback to authenticated;
