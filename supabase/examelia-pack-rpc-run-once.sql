-- Examelia pack download speed — আবার চালালেও সমস্যা নেই
-- (সব if not exists / create or replace, কোনো data মোছে না)।
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
--
-- কেন: Intermediate-এর বড় বিষয়ে (উচ্চতর গণিত ২য় ~৯ হাজার,
-- বাংলা ১ম পত্রও বড়) পুরো-subject query server-এ ভারী হয়ে
-- statement timeout / 0 row দিচ্ছিল, download loop হচ্ছিল।
-- এই SQL চালালে:
--   * class+subject+chapter index ধরে অধ্যায়ের প্রশ্ন সরাসরি আসে,
--   * examelia_pack_page RPC ৬০ সেকেন্ড timeout নিয়ে keyset
--     page দেয় (শুধু login করা user, শুধু published প্রশ্ন)।
-- App এই SQL ছাড়াও চলবে (অধ্যায় ধরে সরাসরি query fallback);
-- SQL চালালে download সবচেয়ে দ্রুত/নির্ভরযোগ্য হবে।

create index if not exists questions_speed_pack_idx
  on public.questions (class_no, subject, id)
  where is_published = true and is_deleted = false;

create index if not exists questions_speed_pack_chapter_idx
  on public.questions (class_no, subject, chapter, id)
  where is_published = true and is_deleted = false;

create index if not exists questions_speed_pack_div_idx
  on public.questions (class_no, division, subject, chapter, source, type, id)
  where is_published = true and is_deleted = false;

alter table public.questions
  add column if not exists explanation text not null default '';

create or replace function public.examelia_pack_page(
  p_classes int[],
  p_subjects text[],
  p_divisions text[],
  p_chapter text,
  p_after_id text,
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
         coalesce(q.explanation, '') as explanation, q.updated_at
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
    and (coalesce(p_after_id, '') = '' or q.id > p_after_id)
  order by q.id
  limit least(greatest(coalesce(p_limit, 200), 1), 500);
$$;

revoke all on function public.examelia_pack_page(int[], text[], text[], text, text, int) from public;
grant execute on function public.examelia_pack_page(int[], text[], text[], text, text, int) to authenticated;

analyze public.questions;
