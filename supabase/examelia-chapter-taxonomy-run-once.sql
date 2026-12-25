-- Examelia chapter taxonomy RPC (akter, 2026-12-25)
-- Run once in Supabase SQL Editor. Safe to re-run.
-- App: chapter list server থেকে আসল নাম+count; এই RPC না
-- থাকলে app direct scan fallback-এ চলে, ভাঙে না।
create or replace function public.examelia_chapter_taxonomy(
  p_classes int[],
  p_subjects text[]
)
returns table (chapter text, total bigint)
language sql
stable
security definer
set search_path = public
as $$
  select q.chapter, count(*)::bigint as total
  from public.questions q
  where q.is_published = true
    and q.is_deleted = false
    and q.class_no = any (p_classes)
    and q.subject = any (p_subjects)
    and coalesce(q.chapter, '') <> ''
  group by q.chapter;
$$;

grant execute on function public.examelia_chapter_taxonomy(int[], text[])
  to authenticated;
