-- Examelia: ভুল/লুকানো full filter + Supabase storage দেখা।
-- একবার Run করলেই হবে (আবার চালালেও সমস্যা নেই)।
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
-- অ্যাপ এই SQL ছাড়াও চলবে: filter fallback-এ হিসাব করবে,
-- শুধু storage কার্ডটা এই SQL ছাড়া সংখ্যা দেখাবে না।

-- লুকানো প্রশ্নের category + সংখ্যা (শুধু author পাবে)।
create or replace function public.examelia_hidden_facets()
returns table (
  class_no int,
  division text,
  subject text,
  chapter text,
  source text,
  board text,
  year text,
  type text,
  n bigint
)
language sql
stable
security definer
set search_path = public
as $$
  select
    case when q.class_no = 10 then 9
         when q.class_no = 12 then 11
         else q.class_no end,
    coalesce(q.division, ''), coalesce(q.subject, ''),
    coalesce(q.chapter, ''), coalesce(q.source, ''),
    coalesce(q.board, ''), coalesce(q.year, ''),
    coalesce(q.type, ''), count(*) as n
  from public.questions q
  where (q.is_deleted = true or q.is_published = false)
    and public.is_author()
  group by 1, 2, 3, 4, 5, 6, 7, 8;
$$;

revoke all on function public.examelia_hidden_facets() from public;
grant execute on function public.examelia_hidden_facets() to authenticated;

-- লুকানো filter দ্রুত করতে index।
create index if not exists questions_hidden_filter_idx
  on public.questions (class_no, division, subject, chapter, source, board, year, type, id)
  where is_deleted = true or is_published = false;

-- Supabase জায়গা: database মোট, questions table, file storage।
-- শুধু author পাবে; অন্যরা ফাঁকা পাবে।
create or replace function public.examelia_storage_usage()
returns table (
  database_bytes bigint,
  questions_bytes bigint,
  storage_bytes bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  file_bytes bigint := 0;
begin
  if not public.is_author() then
    return;
  end if;
  begin
    select coalesce(sum((metadata->>'size')::bigint), 0)
      into file_bytes
      from storage.objects;
  exception when others then
    file_bytes := 0;
  end;
  return query select
    pg_database_size(current_database()),
    pg_total_relation_size('public.questions'),
    file_bytes;
end;
$$;

revoke all on function public.examelia_storage_usage() from public;
grant execute on function public.examelia_storage_usage() to authenticated;
