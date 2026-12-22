-- Examelia pagination — আবার চালালেও সমস্যা নেই
-- (সব if not exists / create or replace, কোনো data মোছে না)।
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
--
-- কেন: প্রশ্নের তালিকা এখন daricomma ধাঁচে পেজ ধরে আসে —
-- একবারে ২৫টা সরাসরি database থেকে, Next চাপলে পরের ২৫টা।
-- পুরো বিষয় download করে তালিকা দেখানো হয় না, তাই বড়
-- বিষয়েও (উচ্চতর গণিত ২য় ~৯ হাজার প্রশ্ন) তালিকা দ্রুত খোলে।
-- এই SQL চালালে:
--   * examelia_question_page RPC filterসহ এক পেজ + মোট
--     সংখ্যা দেয় (শুধু login করা user, শুধু published প্রশ্ন),
--   * filter-এর indexগুলো query দ্রুত রাখে।
-- App এই SQL ছাড়াও চলবে (সরাসরি table query fallback);
-- SQL চালালে pagination সবচেয়ে দ্রুত/নির্ভরযোগ্য হবে।

create index if not exists questions_speed_pack_idx
  on public.questions (class_no, subject, id)
  where is_published = true and is_deleted = false;

create index if not exists questions_speed_pack_chapter_idx
  on public.questions (class_no, subject, chapter, id)
  where is_published = true and is_deleted = false;

create index if not exists questions_speed_page_idx
  on public.questions (class_no, subject, chapter, source, type, id)
  where is_published = true and is_deleted = false;

create index if not exists questions_speed_board_idx
  on public.questions (class_no, subject, source, board, year, id)
  where is_published = true and is_deleted = false;

alter table public.questions
  add column if not exists explanation text not null default '';

create or replace function public.examelia_question_page(
  p_classes int[],
  p_subjects text[],
  p_divisions text[],
  p_chapter text,
  p_sources text[],
  p_include_admission boolean,
  p_only_ev boolean,
  p_exclude_ev boolean,
  p_ev_subject text,
  p_type text,
  p_boards text[],
  p_year text,
  p_search text,
  p_offset int,
  p_limit int
)
returns table (
  id text,
  class_no int,
  division text,
  subject text,
  chapter text,
  source text,
  source_label text,
  type text,
  stem text,
  options jsonb,
  board text,
  year text,
  institution text,
  answer text,
  explanation text,
  updated_at timestamptz,
  total_count bigint
)
language sql
stable
security definer
set search_path = public
set statement_timeout = '60s'
as $$
  with filtered as (
    select q.*
    from public.questions q
    where auth.uid() is not null
      and q.is_published = true
      and q.is_deleted = false
      and q.class_no = any (p_classes)
      and q.subject = any (p_subjects)
      and (p_divisions is null or q.division = any (p_divisions))
      and (
        coalesce(p_chapter, '') = ''
        or q.chapter = p_chapter
        or (starts_with(q.chapter, p_chapter)
            and substring(q.chapter from length(p_chapter) + 1 for 1)
                in (':', ' ', '-', '–', '—', '।', '('))
        or (q.chapter <> '' and starts_with(p_chapter, q.chapter)
            and substring(p_chapter from length(q.chapter) + 1 for 1)
                in (':', ' ', '-', '–', '—', '।', '('))
      )
      and (
        (coalesce(p_include_admission, false) and q.class_no = 13)
        or p_sources is null
        or cardinality(p_sources) = 0
        or q.source = any (p_sources)
      )
      and (
        not coalesce(p_only_ev, false)
        or q.division = 'English Version'
        or q.source_label ilike '%English Version%'
        or (coalesce(p_ev_subject, '') <> '' and q.subject = p_ev_subject)
      )
      and (
        not coalesce(p_exclude_ev, false)
        or (
          coalesce(q.division, '') <> 'English Version'
          and coalesce(q.source_label, '') not ilike '%English Version%'
        )
      )
      and (coalesce(p_type, '') = '' or q.type = p_type)
      and (
        p_boards is null
        or cardinality(p_boards) = 0
        or (q.source = 'board' and q.board = any (p_boards))
      )
      and (coalesce(p_year, '') = '' or q.year = p_year)
      and (
        coalesce(p_search, '') = ''
        or q.stem ilike '%' || replace(replace(p_search, '%', ''), '_', '') || '%'
      )
  )
  select f.id, f.class_no, f.division, f.subject, f.chapter,
         f.source, f.source_label, f.type, f.stem, f.options,
         f.board, f.year, f.institution, f.answer,
         coalesce(f.explanation, '') as explanation, f.updated_at,
         count(*) over () as total_count
  from filtered f
  order by f.id
  offset greatest(coalesce(p_offset, 0), 0)
  limit least(greatest(coalesce(p_limit, 25), 1), 100);
$$;

revoke all on function public.examelia_question_page(
  int[], text[], text[], text, text[], boolean, boolean, boolean, text,
  text, text[], text, text, int, int
) from public;
grant execute on function public.examelia_question_page(
  int[], text[], text[], text, text[], boolean, boolean, boolean, text,
  text, text[], text, text, int, int
) to authenticated;

analyze public.questions;
