-- v4: vocabulary progress per student and word. Only adds a new table; existing data is not changed.
-- word_id points to a word in vocab.js. box = spaced-repetition box (0 new .. 5 learned).
create table if not exists public.vocab_progress (
  student_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  word_id text not null,
  box int not null default 0 check (box between 0 and 5),
  correct int not null default 0,
  wrong int not null default 0,
  due_on date not null default current_date,
  last_seen timestamptz not null default now(),
  primary key (student_id, word_id)
);
create index if not exists vocab_progress_student_idx on public.vocab_progress(student_id, due_on);
alter table public.vocab_progress enable row level security;

drop policy if exists "vp read own or teacher" on public.vocab_progress;
create policy "vp read own or teacher" on public.vocab_progress for select
  using (student_id = (select auth.uid()) or public.is_teacher());
drop policy if exists "vp insert own" on public.vocab_progress;
create policy "vp insert own" on public.vocab_progress for insert
  with check (student_id = (select auth.uid()));
drop policy if exists "vp update own" on public.vocab_progress;
create policy "vp update own" on public.vocab_progress for update
  using (student_id = (select auth.uid())) with check (student_id = (select auth.uid()));
drop policy if exists "vp delete teacher" on public.vocab_progress;
create policy "vp delete teacher" on public.vocab_progress for delete
  using (public.is_teacher());
