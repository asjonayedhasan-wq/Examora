-- Examelia speed fix — আবার চালালেও সমস্যা নেই (সব if not exists / create or replace)।
-- Dashboard ধীর হলে এই version-টা আবার Run করো: class ধরে ছোট হিসাবের RPC যোগ হয়েছে।
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
--
-- কেন: ৭৫ হাজার+ প্রশ্নে পুরো table টানা / group করা ধীর ছিল,
-- Postgres 57014 (statement timeout) আসত। এই index + RPC দিয়ে:
--   * বিষয় খুললে শুধু ওই বিষয়ের প্রশ্ন index ধরে আসে,
--   * Home/refresh-এ শুধু নতুন প্রশ্ন (updated_at ধরে) আসে,
--   * পরিচালনা dashboard-এর হিসাব সার্ভারেই group হয়ে আসে।
-- অ্যাপ এই SQL ছাড়াও চলবে (fallback আছে); SQL চালালে পুরো গতি পাবে।

-- ---------- Index ----------
-- বিষয়-pack: class + subject ধরে, id অনুযায়ী পেজ।
create index if not exists questions_speed_pack_idx
  on public.questions (class_no, subject, id)
  where is_published = true and is_deleted = false;

-- বিভাগ/অধ্যায়/উৎস/টাইপসহ pack ও filter।
create index if not exists questions_speed_pack_div_idx
  on public.questions (class_no, division, subject, chapter, source, type, id)
  where is_published = true and is_deleted = false;

-- Incremental sync: updated_at cursor ধরে নতুন প্রশ্ন।
create index if not exists questions_speed_updated_idx
  on public.questions (updated_at, id)
  where is_published = true and is_deleted = false;

-- Dashboard group-by ও count: index থেকেই হিসাব (table পড়া লাগে না)।
create index if not exists questions_speed_dashboard_idx
  on public.questions (is_deleted, is_published, class_no, division, subject, source, type);

-- মোট সংখ্যা (head count) দ্রুত করতে।
create index if not exists questions_speed_published_idx
  on public.questions (is_published, is_deleted, class_no);

-- Home stats (মোট/বিষয়/অধ্যায় distinct) index থেকেই।
create index if not exists questions_speed_home_stats_idx
  on public.questions (is_published, is_deleted, class_no, subject, chapter);

-- ---------- RLS: is_author() প্রতি row-তে নয়, একবার ----------
-- (select ...) আকারে লিখলে Postgres একবার হিসাব করে রাখে;
-- আগের আকারে ৭৫ হাজার row-এর প্রতিটিতে function চলতে পারত।
drop policy if exists questions_select_published on public.questions;
create policy questions_select_published on public.questions
  for select to authenticated
  using (
    (is_published = true and is_deleted = false)
    or (select public.is_author())
  );

drop policy if exists questions_write_author on public.questions;
create policy questions_write_author on public.questions
  for all to authenticated
  using ((select public.is_author()))
  with check ((select public.is_author()));

-- ---------- RPC: পরিচালনা dashboard-এর হিসাব ----------
-- শুধু author-ই ফল পাবে (ভিতরে is_author যাচাই); অন্যরা ফাঁকা পাবে।
create or replace function public.examelia_dashboard_counts()
returns table (
  class_no int,
  division text,
  subject text,
  source text,
  source_label text,
  type text,
  is_published boolean,
  n bigint
)
language sql
stable
security definer
set search_path = public
set statement_timeout = '60s'
as $$
  select q.class_no, q.division, q.subject, q.source, q.source_label,
         q.type, q.is_published, count(*) as n
  from public.questions q
  where q.is_deleted = false
    and (select public.is_author())
  group by q.class_no, q.division, q.subject, q.source, q.source_label, q.type, q.is_published;
$$;

-- এক class-এর dashboard হিসাব: পুরোটা timeout হলে app class ধরে
-- ছোট ছোট query করে, তাই হিসাব আসবেই।
create or replace function public.examelia_dashboard_counts_class(p_class int)
returns table (
  class_no int,
  division text,
  subject text,
  source text,
  source_label text,
  type text,
  is_published boolean,
  n bigint
)
language sql
stable
security definer
set search_path = public
set statement_timeout = '60s'
as $$
  select q.class_no, q.division, q.subject, q.source, q.source_label,
         q.type, q.is_published, count(*) as n
  from public.questions q
  where q.is_deleted = false
    and (q.class_no = p_class
       or (p_class = 9 and q.class_no = 10)
       or (p_class = 11 and q.class_no = 12))
    and (select public.is_author())
  group by q.class_no, q.division, q.subject, q.source, q.source_label, q.type, q.is_published;
$$;

revoke all on function public.examelia_dashboard_counts_class(int) from public;
grant execute on function public.examelia_dashboard_counts_class(int) to authenticated;

revoke all on function public.examelia_dashboard_counts() from public;
grant execute on function public.examelia_dashboard_counts() to authenticated;

-- ---------- RPC: Home-এর মোট / বিষয় / অধ্যায় সংখ্যা ----------
create or replace function public.examelia_home_stats()
returns table (
  total bigint,
  subjects bigint,
  chapters bigint
)
language sql
stable
security definer
set search_path = public
set statement_timeout = '60s'
as $$
  select count(*) as total,
         count(distinct q.subject) as subjects,
         count(distinct (q.class_no, q.subject, q.chapter)) as chapters
  from public.questions q
  where q.is_published = true and q.is_deleted = false;
$$;

revoke all on function public.examelia_home_stats() from public;
grant execute on function public.examelia_home_stats() to authenticated;

-- ---------- সার্ভার search (stem ilike) দ্রুত করতে (ঐচ্ছিক) ----------
do $$
begin
  create extension if not exists pg_trgm;
  create index if not exists questions_speed_stem_trgm_idx
    on public.questions using gin (stem gin_trgm_ops)
    where is_published = true and is_deleted = false;
exception when others then
  -- Trigram না হলেও বাকি সব ঠিক থাকবে; search তখনো চলবে, একটু ধীরে।
  null;
end $$;

analyze public.questions;
