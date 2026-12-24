-- Examelia উপ-অধ্যায় (sub-chapter) — একবার চালালেই হবে,
-- আবার চালালেও সমস্যা নেই (কোনো data মোছে না)।
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা
-- paste করে Run।
--
-- কেন: গণিত + উচ্চতর গণিতের প্রশ্ন অধ্যায়ের ভেতরে উপ-অধ্যায়
-- (৮.১, ৮.২…) ধরে বাছা যাবে — Practice/প্রশ্ন বানানো/Auto/
-- Self Test/Live Exam সবখানে। এই SQL চালালে:
--   * questions টেবিলে sub_chapter column (tag না থাকলে ''),
--   * filter-এর index,
--   * examelia_question_page RPC-তে p_sub_chapter param
--     ('' = সব, '__general__' = শুধু untagged/সাধারণ,
--      '8.1' = শুধু ওই উপ-অধ্যায়; stored রূপ ইংরেজি সংখ্যায়),
--   * examelia_pack_page RPC-তেও একই param (অধ্যায় download)।
--
-- পুরনো app-ও চলবে: পুরনো signature-এর call-এ p_sub_chapter
-- না থাকলে default '' ধরে সব প্রশ্নই আসবে আগের মতো।
-- নতুন app এই SQL ছাড়াও চলবে (column/param না থাকলে
-- fallback), তবে উপ-অধ্যায় filter server-এ কাজ করতে আর
-- tag database-এ উঠতে এই SQL একবার চালাতে হবে।

alter table public.questions
  add column if not exists sub_chapter text not null default '';

create index if not exists questions_speed_subchapter_idx
  on public.questions (class_no, subject, chapter, sub_chapter, id)
  where is_published = true and is_deleted = false;

-- Return column বাড়ছে (sub_chapter) বলে পুরনো function
-- drop করে নতুনটা তৈরি; p_sub_chapter-এর default '' থাকায়
-- পুরনো app-এর call (param ছাড়া) আগের মতোই চলবে।
drop function if exists public.examelia_question_page(
  int[], text[], text[], text, text[], boolean, boolean, boolean, text,
  text, text[], text, text, int, int
);
drop function if exists public.examelia_question_page(
  int[], text[], text[], text, text[], boolean, boolean, boolean, text,
  text, text[], text, text, int, int, text
);

create function public.examelia_question_page(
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
  p_limit int,
  p_sub_chapter text default ''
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
  sub_chapter text,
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
        coalesce(p_sub_chapter, '') = ''
        or (p_sub_chapter = '__general__'
            and coalesce(q.sub_chapter, '') = '')
        or q.sub_chapter = p_sub_chapter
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
         coalesce(f.explanation, '') as explanation,
         coalesce(f.sub_chapter, '') as sub_chapter, f.updated_at,
         count(*) over () as total_count
  from filtered f
  order by f.id
  offset greatest(coalesce(p_offset, 0), 0)
  limit least(greatest(coalesce(p_limit, 25), 1), 100);
$$;

revoke all on function public.examelia_question_page(
  int[], text[], text[], text, text[], boolean, boolean, boolean, text,
  text, text[], text, text, int, int, text
) from public;
grant execute on function public.examelia_question_page(
  int[], text[], text[], text, text[], boolean, boolean, boolean, text,
  text, text[], text, text, int, int, text
) to authenticated;

-- অধ্যায় download-এর pack RPC-তেও একই উপ-অধ্যায় param।
drop function if exists public.examelia_pack_page(
  int[], text[], text[], text, text, int
);
drop function if exists public.examelia_pack_page(
  int[], text[], text[], text, text, int, text
);

create function public.examelia_pack_page(
  p_classes int[],
  p_subjects text[],
  p_divisions text[],
  p_chapter text,
  p_after_id text,
  p_limit int,
  p_sub_chapter text default ''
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
  sub_chapter text,
  updated_at timestamptz
)
language sql
stable
security definer
set search_path = public
set statement_timeout = '60s'
as $$
  select q.id, q.class_no, q.division, q.subject, q.chapter,
         q.source, q.source_label, q.type, q.stem, q.options,
         q.board, q.year, q.institution, q.answer,
         coalesce(q.explanation, '') as explanation,
         coalesce(q.sub_chapter, '') as sub_chapter, q.updated_at
  from public.questions q
  where auth.uid() is not null
    and q.is_published = true
    and q.is_deleted = false
    and q.class_no = any (p_classes)
    and q.subject = any (p_subjects)
    and (p_divisions is null or q.division = any (p_divisions))
    and (coalesce(p_chapter, '') = '' or q.chapter = p_chapter)
    and (
      coalesce(p_sub_chapter, '') = ''
      or (p_sub_chapter = '__general__'
          and coalesce(q.sub_chapter, '') = '')
      or q.sub_chapter = p_sub_chapter
    )
    and (coalesce(p_after_id, '') = '' or q.id > p_after_id)
  order by q.id
  limit least(greatest(coalesce(p_limit, 200), 1), 500);
$$;

revoke all on function public.examelia_pack_page(
  int[], text[], text[], text, text, int, text
) from public;
grant execute on function public.examelia_pack_page(
  int[], text[], text[], text, text, int, text
) to authenticated;

analyze public.questions;
