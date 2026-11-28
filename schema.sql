-- English learning app: schema + row level security
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  email text,
  role text not null default 'student' check (role in ('student','teacher')),
  created_at timestamptz not null default now()
);

create table if not exists public.placement_results (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  answers jsonb not null,
  level text not null,
  total int not null,
  by_level jsonb not null,
  by_skill jsonb not null,
  minutes int,
  created_at timestamptz not null default now()
);
create index if not exists placement_results_user_idx on public.placement_results(user_id, created_at desc);

-- new sign-up -> profile row (name comes from sign-up form metadata)
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name, email)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name',''), new.email);
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_teacher() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'teacher');
$$;

alter table public.profiles enable row level security;
alter table public.placement_results enable row level security;

drop policy if exists "profiles read own or teacher" on public.profiles;
create policy "profiles read own or teacher" on public.profiles
  for select using (id = auth.uid() or public.is_teacher());

-- students may change only their name; role changes are blocked by the column grant below
drop policy if exists "profiles update own" on public.profiles;
create policy "profiles update own" on public.profiles
  for update using (id = auth.uid()) with check (id = auth.uid());
revoke update on public.profiles from authenticated, anon;
grant update (full_name) on public.profiles to authenticated;

drop policy if exists "results insert own" on public.placement_results;
create policy "results insert own" on public.placement_results
  for insert with check (user_id = auth.uid());

drop policy if exists "results read own or teacher" on public.placement_results;
create policy "results read own or teacher" on public.placement_results
  for select using (user_id = auth.uid() or public.is_teacher());

drop policy if exists "results delete teacher" on public.placement_results;
create policy "results delete teacher" on public.placement_results
  for delete using (public.is_teacher());

-- After the teacher signs up, run once (replace the email):
-- update public.profiles set role = 'teacher' where email = 'TEACHER_EMAIL';

-- Security hardening (Supabase advisor): these functions should not be callable from the public API
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.is_teacher() from public, anon;
grant execute on function public.is_teacher() to authenticated;
