-- Examelia Supabase setup
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
-- আবার চালালেও সমস্যা নেই (idempotent-এর কাছাকাছি)।

create extension if not exists pgcrypto;

-- ---------- Tables ----------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null default '',
  name text not null default '',
  username text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.authors (
  user_id uuid primary key references auth.users (id) on delete cascade,
  email text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.questions (
  id text primary key,
  class_no int not null default 9,
  division text not null default '',
  subject text not null default '',
  chapter text not null default '',
  source text not null default 'general',
  source_label text not null default '',
  type text not null default 'mcq',
  stem text not null default '',
  options jsonb not null default '[]'::jsonb,
  board text not null default '',
  year text not null default '',
  institution text not null default '',
  answer text not null default '',
  is_published boolean not null default true,
  is_deleted boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.user_sets (
  id text not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null default '',
  question_ids jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, id)
);

create table if not exists public.user_marks (
  user_id uuid primary key references auth.users (id) on delete cascade,
  reactions jsonb not null default '{}'::jsonb,
  priorities jsonb not null default '{}'::jsonb,
  ratings jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create index if not exists questions_class_subject_idx
  on public.questions (class_no, subject);
create index if not exists questions_published_idx
  on public.questions (is_published, is_deleted);
create index if not exists questions_updated_idx
  on public.questions (updated_at desc);
create index if not exists user_sets_user_idx
  on public.user_sets (user_id, created_at desc);
create unique index if not exists profiles_username_unique_idx
  on public.profiles (lower(username)) where username <> '';

-- ---------- updated_at trigger ----------
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_touch on public.profiles;
create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

drop trigger if exists questions_touch on public.questions;
create trigger questions_touch before update on public.questions
  for each row execute function public.touch_updated_at();

drop trigger if exists user_sets_touch on public.user_sets;
create trigger user_sets_touch before update on public.user_sets
  for each row execute function public.touch_updated_at();

drop trigger if exists user_marks_touch on public.user_marks;
create trigger user_marks_touch before update on public.user_marks
  for each row execute function public.touch_updated_at();

-- ---------- Author check (security definer, RLS recursion এড়াতে) ----------
create or replace function public.is_author()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.authors where user_id = auth.uid()
  );
$$;

create or replace function public.set_author(target_user uuid, make_author boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_author() then
    raise exception 'শুধু Author-ই Author বানাতে/সরাতে পারে';
  end if;
  if make_author then
    insert into public.authors (user_id, email)
    select id, coalesce(email, '') from auth.users where id = target_user
    on conflict (user_id) do nothing;
  else
    delete from public.authors where user_id = target_user;
  end if;
end;
$$;

revoke all on function public.set_author(uuid, boolean) from public;
grant execute on function public.set_author(uuid, boolean) to authenticated;
grant execute on function public.is_author() to authenticated;

-- ---------- Signup হলে profile নিজে নিজে তৈরি ----------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, name, username)
  values (
    new.id,
    coalesce(new.email, ''),
    coalesce(new.raw_user_meta_data ->> 'name',
             new.raw_user_meta_data ->> 'full_name', ''),
    coalesce(new.raw_user_meta_data ->> 'username', '')
  )
  on conflict (id) do update
    set email = excluded.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- Tombstone view: মুছে ফেলা built-in প্রশ্নের শুধু id ----------
-- (প্রশ্নের লেখা যায় না, শুধু id — যাতে cache থেকে সরানো যায়)
create or replace view public.question_tombstones
with (security_invoker = false) as
  select id from public.questions where is_deleted = true;

grant select on public.question_tombstones to authenticated;

-- ---------- RLS ----------
alter table public.profiles enable row level security;
alter table public.authors enable row level security;
alter table public.questions enable row level security;
alter table public.user_sets enable row level security;
alter table public.user_marks enable row level security;

-- profiles: নিজেরটা নিজে, Author সবারটা দেখতে পারে
drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.is_author());

drop policy if exists profiles_insert_own on public.profiles;
create policy profiles_insert_own on public.profiles
  for insert to authenticated
  with check (id = auth.uid());

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = auth.uid() or public.is_author())
  with check (id = auth.uid() or public.is_author());

-- authors: শুধু Author-রাই তালিকা দেখতে পারে; বদল RPC দিয়ে
drop policy if exists authors_select_author on public.authors;
create policy authors_select_author on public.authors
  for select to authenticated
  using (public.is_author());

-- questions: login করা সবাই publish করা প্রশ্ন পড়তে পারে,
-- Author সবকিছু (যোগ/বদল/লুকানো/মোছা) করতে পারে
drop policy if exists questions_select_published on public.questions;
create policy questions_select_published on public.questions
  for select to authenticated
  using (
    (is_published = true and is_deleted = false)
    or public.is_author()
  );

drop policy if exists questions_write_author on public.questions;
create policy questions_write_author on public.questions
  for all to authenticated
  using (public.is_author())
  with check (public.is_author());

-- user_sets / user_marks: শুধু নিজেরটা
drop policy if exists user_sets_own on public.user_sets;
create policy user_sets_own on public.user_sets
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists user_marks_own on public.user_marks;
create policy user_marks_own on public.user_marks
  for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- ---------- নিজেকে Author বানানো (একবার, নিজের Gmail বসিয়ে) ----------
-- আগে অ্যাপে নিজের Gmail দিয়ে Sign up করে নাও, তারপর নিচের লাইনগুলোর
-- সামনের -- তুলে দিয়ে email বসিয়ে আলাদা করে Run করো:
--
-- insert into public.authors (user_id, email)
-- select id, email from auth.users
-- where lower(email) = lower('তোমার-gmail@gmail.com')
-- on conflict (user_id) do nothing;
