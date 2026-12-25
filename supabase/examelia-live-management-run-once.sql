-- Examelia Live Exam management — run once
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
-- আবার চালালেও সমস্যা নেই (idempotent)।
--
-- কী হয় (akter, ২০২৬-১২-২৫):
-- * শুধু নতুন (এই SQL চালানোর পর বানানো) পরীক্ষা: বানানোর
--   ১৫ দিন পর auto-delete, নাম edit, প্রশ্ন snapshot file
--   storage-এও থাকে। আগের বানানো পরীক্ষায় হাত দেওয়া হয় না —
--   শুধু শিক্ষক নিজে delete করতে পারবেন।
-- * শিক্ষক নিজের বানানো পরীক্ষা যেকোনো সময় delete করতে পারেন —
--   database থেকে সঙ্গে সঙ্গে মুছে যায়, attempt cascade-এ যায়,
--   CQ ছবি app storage থেকে সরিয়ে দেয়।
-- * শিক্ষক পরীক্ষার নাম (title) edit করতে পারেন।
-- * উত্তর database-এই থাকে (RLS): ছাত্র submit-এর আগে উত্তর
--   পড়তে পারে না। File storage-এ নিলে এই নিশ্চয়তা থাকত না।

-- ---------- নতুন পরীক্ষা চিহ্ন: managed ----------
-- আগের row গুলো managed=false থাকে (auto-delete/edit নয়),
-- এই SQL-এর পর বানানো পরীক্ষা managed=true।
alter table public.examelia_live_exams
  add column if not exists managed boolean not null default false;

create or replace function public.examelia_live_create(
  p_code text, p_title text, p_minutes int, p_negative numeric,
  p_questions jsonb, p_answers jsonb, p_tutor_name text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text := public.examelia_live_norm_code(p_code);
  v_count int := coalesce(jsonb_array_length(p_questions), 0);
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if v_code !~ '^[a-z0-9][a-z0-9_-]{3,23}$' then
    raise exception 'bad_code';
  end if;
  if v_count < 1 or v_count > 300 then
    raise exception 'bad_questions';
  end if;
  if exists (select 1 from public.examelia_live_exams where code = v_code) then
    raise exception 'code_taken';
  end if;
  insert into public.examelia_live_exams
    (code, tutor_id, tutor_name, title, minutes, negative,
     questions, answers, managed)
  values
    (v_code, auth.uid(), coalesce(p_tutor_name, ''),
     coalesce(p_title, ''), greatest(1, least(600, p_minutes)),
     coalesce(p_negative, 0), p_questions, p_answers, true);
  return jsonb_build_object('ok', true, 'code', v_code, 'count', v_count);
exception
  when unique_violation then
    raise exception 'code_taken';
end;
$$;

create or replace function public.examelia_live_my_exams()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(row_to_json(t) order by t.created_at desc),
                  '[]'::jsonb)
  from (
    select e.code, e.title, e.minutes, e.created_at, e.managed,
           jsonb_array_length(e.questions) as total,
           count(a.id) as attempts,
           count(a.submitted_at) as submitted
    from public.examelia_live_exams e
    left join public.examelia_live_attempts a on a.exam_id = e.id
    where e.tutor_id = auth.uid()
    group by e.id
  ) t;
$$;

-- ---------- নতুন পরীক্ষার প্রশ্ন snapshot: private file storage ----------
-- উত্তর এখানে থাকে না, শুধু প্রশ্ন (উত্তর ছাড়া)। Database-এর
-- snapshot-ই মূল ভরসা (server scoring/fallback), file copy
-- অতিরিক্ত — upload fail হলেও পরীক্ষা ভাঙে না।
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('examelia-live-exams', 'examelia-live-exams', false, 2097152,
        array['application/json'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Path: <tutor_id>/<code>.json — শুধু নিজের শিক্ষক।
drop policy if exists live_exams_file_insert_own on storage.objects;
create policy live_exams_file_insert_own on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'examelia-live-exams'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists live_exams_file_select_own on storage.objects;
create policy live_exams_file_select_own on storage.objects
  for select to authenticated
  using (
    bucket_id = 'examelia-live-exams'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists live_exams_file_delete_own_or_orphan on storage.objects;
create policy live_exams_file_delete_own_or_orphan on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'examelia-live-exams'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or not exists (
        select 1 from public.examelia_live_exams e
        where e.code = split_part(storage.filename(name), '.', 1)
      )
    )
  );

-- ---------- RPC: নাম edit (শুধু নতুন পরীক্ষা, নিজের শিক্ষক) ----------
create or replace function public.examelia_live_rename(
  p_code text, p_title text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_title text := btrim(coalesce(p_title, ''));
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if char_length(v_title) < 1 or char_length(v_title) > 120 then
    raise exception 'bad_title';
  end if;
  update public.examelia_live_exams
     set title = v_title
   where code = public.examelia_live_norm_code(p_code)
     and tutor_id = auth.uid()
     and managed;
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;
  return jsonb_build_object('status', 'ok', 'title', v_title);
end;
$$;

-- ---------- RPC: CQ ছবির path (শুধু নিজের শিক্ষক) ----------
-- Delete-এর আগে app এই path গুলো storage থেকে সরায়।
create or replace function public.examelia_live_exam_photo_paths(p_code text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(o.name), '[]'::jsonb)
  from storage.objects o
  where o.bucket_id = 'examelia-live-cq'
    and (storage.foldername(o.name))[2]
        = public.examelia_live_norm_code(p_code)
    and exists (
      select 1 from public.examelia_live_exams e
      where e.code = public.examelia_live_norm_code(p_code)
        and e.tutor_id = auth.uid()
    );
$$;

-- ---------- RPC: পরীক্ষা delete (শুধু নিজের শিক্ষক) ----------
-- Attempt গুলো foreign key cascade-এ সঙ্গে সঙ্গে মুছে যায়।
create or replace function public.examelia_live_delete_exam(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  delete from public.examelia_live_exams
   where code = public.examelia_live_norm_code(p_code)
     and tutor_id = auth.uid();
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;
  return jsonb_build_object('status', 'ok');
end;
$$;

-- ---------- RPC: ১৫ দিনের পুরনো পরীক্ষা auto-delete ----------
-- যেকোনো login করা user app খুললেই এটা ডাকে; মুছে যাওয়া
-- পরীক্ষার CQ ছবির path ফেরত আসে, app storage থেকে সরায়।
create or replace function public.examelia_live_cleanup_expired()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_codes text[];
  v_paths jsonb;
  v_snapshots jsonb;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  select array_agg(code) into v_codes
  from public.examelia_live_exams
  where managed and created_at < now() - interval '15 days';
  if v_codes is null then
    return jsonb_build_object('status', 'ok', 'deleted', 0,
                              'photo_paths', '[]'::jsonb,
                              'snapshot_paths', '[]'::jsonb);
  end if;
  select coalesce(jsonb_agg(o.name), '[]'::jsonb) into v_paths
  from storage.objects o
  where o.bucket_id = 'examelia-live-cq'
    and (storage.foldername(o.name))[2] = any (v_codes);
  select coalesce(jsonb_agg(o.name), '[]'::jsonb) into v_snapshots
  from storage.objects o
  where o.bucket_id = 'examelia-live-exams'
    and split_part(storage.filename(o.name), '.', 1) = any (v_codes);
  delete from public.examelia_live_exams where code = any (v_codes);
  return jsonb_build_object('status', 'ok',
                            'deleted', array_length(v_codes, 1),
                            'photo_paths', v_paths,
                            'snapshot_paths', v_snapshots);
end;
$$;

-- ---------- Storage delete policy: শিক্ষক + orphan ছবি ----------
-- নিজের পরীক্ষার ছাত্রের ছবি শিক্ষক সরাতে পারবেন; পরীক্ষা মুছে
-- গেলে (manual/auto) বাকি orphan ছবিও cleanup-এ সরানো যাবে।
drop policy if exists live_cq_delete_tutor_or_orphan on storage.objects;
create policy live_cq_delete_tutor_or_orphan on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'examelia-live-cq'
    and (
      exists (
        select 1 from public.examelia_live_exams e
        where e.code = (storage.foldername(name))[2]
          and e.tutor_id = auth.uid()
      )
      or not exists (
        select 1 from public.examelia_live_exams e
        where e.code = (storage.foldername(name))[2]
      )
    )
  );

-- ---------- pg_cron থাকলে প্রতিদিন cleanup (না থাকলে app-ই করে) ----------
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule(
      'examelia-live-cleanup-15d', '17 3 * * *',
      $job$delete from public.examelia_live_exams
           where managed
             and created_at < now() - interval '15 days'$job$);
  end if;
exception when others then
  null; -- cron না হলেও app খুললেই cleanup চলবে
end;
$$;

-- ---------- Permission: শুধু login করা user ----------
revoke all on function public.examelia_live_rename(text, text) from public, anon;
revoke all on function public.examelia_live_exam_photo_paths(text) from public, anon;
revoke all on function public.examelia_live_delete_exam(text) from public, anon;
revoke all on function public.examelia_live_cleanup_expired() from public, anon;

grant execute on function public.examelia_live_rename(text, text) to authenticated;
grant execute on function public.examelia_live_exam_photo_paths(text) to authenticated;
grant execute on function public.examelia_live_delete_exam(text) to authenticated;
grant execute on function public.examelia_live_cleanup_expired() to authenticated;
