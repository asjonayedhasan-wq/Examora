-- Examelia Live Exam — run once
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
-- আবার চালালেও সমস্যা নেই (idempotent)।
--
-- কী হয়:
-- * শিক্ষক (tutor) নিজে code ঠিক করে পরীক্ষা বানান; code আগে
--   ব্যবহৃত হলে তৈরি হবে না (unique)।
-- * ছাত্র Live Exam-এ code দিয়ে পরীক্ষা দেয়। উত্তর exam row-তে
--   আলাদা column-এ থাকে; ছাত্র সরাসরি table পড়তে পারে না
--   (RLS) — শুধু RPC দিয়ে উত্তর-ছাড়া প্রশ্ন পায়। Submit-এর
--   পরেই সঠিক উত্তর ফেরত আসে।
-- * পরীক্ষা শুরু হলেই server-এ শেষের সময় (end_at) ঠিক হয়ে
--   যায় — app বন্ধ/background-এ গেলেও সময় চলতেই থাকে,
--   আবার ঢুকলে বাকি সময়ই পাওয়া যায়।
-- * ফলাফল শিক্ষক ও ছাত্র দুজনেই দেখতে পারেন।
-- * CQ খাতায় লিখে ছবি upload (bucket examelia-live-cq,
--   private): ছাত্র নিজের ছবি, শিক্ষক নিজের পরীক্ষার ছাত্রের
--   ছবি দেখতে পারেন; শিক্ষক CQ-তে ০–১০ নম্বর দেন।
-- এই ফাইলটাই আগের live-exam SQL-এর বদলি — আবার চালানো নিরাপদ।

create extension if not exists pgcrypto;

-- ---------- Tables ----------
create table if not exists public.examelia_live_exams (
  id uuid primary key default gen_random_uuid(),
  code text not null unique
    check (char_length(code) between 4 and 24),
  tutor_id uuid not null references auth.users (id) on delete cascade,
  tutor_name text not null default '',
  title text not null default '',
  minutes int not null default 30 check (minutes between 1 and 600),
  negative numeric not null default 0,
  -- প্রশ্ন snapshot: [{i,type,stem,options}] — উত্তর এখানে নেই,
  -- মূল প্রশ্নের id-ও নেই, যাতে ছাত্র উত্তর খুঁজে না পায়।
  questions jsonb not null default '[]'::jsonb,
  -- উত্তর: [{i,answer,correct_index}] — শুধু শিক্ষক/RPC পড়তে পারে।
  answers jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.examelia_live_attempts (
  id uuid primary key default gen_random_uuid(),
  exam_id uuid not null
    references public.examelia_live_exams (id) on delete cascade,
  student_id uuid not null references auth.users (id) on delete cascade,
  student_name text not null default '',
  started_at timestamptz not null default now(),
  end_at timestamptz not null,
  submitted_at timestamptz,
  -- ছাত্রের উত্তর: {"0": 2, "1": "লেখা উত্তর", ...} (i -> option/লেখা)
  student_answers jsonb not null default '{}'::jsonb,
  -- লেখা উত্তরের self-mark: {"1": true, ...}
  self_marks jsonb not null default '{}'::jsonb,
  -- শিক্ষকের দেওয়া নম্বর: {"3": 8.5, ...} (CQ ০–১০, short ০–১)
  teacher_marks jsonb not null default '{}'::jsonb,
  score numeric not null default 0,
  total int not null default 0,
  unique (exam_id, student_id)
);

alter table public.examelia_live_attempts
  add column if not exists teacher_marks jsonb not null default '{}'::jsonb;

create index if not exists examelia_live_exams_tutor_idx
  on public.examelia_live_exams (tutor_id, created_at desc);
create index if not exists examelia_live_attempts_exam_idx
  on public.examelia_live_attempts (exam_id, submitted_at);
create index if not exists examelia_live_attempts_student_idx
  on public.examelia_live_attempts (student_id, started_at desc);

-- ---------- RLS ----------
alter table public.examelia_live_exams enable row level security;
alter table public.examelia_live_attempts enable row level security;

-- পরীক্ষার row (উত্তরসহ) শুধু নিজের শিক্ষকই সরাসরি পড়তে পারেন।
drop policy if exists live_exams_select_own on public.examelia_live_exams;
create policy live_exams_select_own on public.examelia_live_exams
  for select to authenticated
  using (tutor_id = auth.uid());

drop policy if exists live_exams_delete_own on public.examelia_live_exams;
create policy live_exams_delete_own on public.examelia_live_exams
  for delete to authenticated
  using (tutor_id = auth.uid());

-- Attempt সরাসরি শুধু নিজের ছাত্র বা ওই পরীক্ষার শিক্ষক পড়তে
-- পারেন। Insert/update সরাসরি বন্ধ — শুধু নিচের RPC দিয়ে।
drop policy if exists live_attempts_select_own
  on public.examelia_live_attempts;
create policy live_attempts_select_own on public.examelia_live_attempts
  for select to authenticated
  using (
    student_id = auth.uid()
    or exists (
      select 1 from public.examelia_live_exams e
      where e.id = exam_id and e.tutor_id = auth.uid()
    )
  );

-- ---------- CQ ছবির private bucket ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('examelia-live-cq', 'examelia-live-cq', false, 6291456,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Path: <student_id>/<code>/<question_i>/<file>
drop policy if exists live_cq_insert_own on storage.objects;
create policy live_cq_insert_own on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'examelia-live-cq'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists live_cq_select_own_or_tutor on storage.objects;
create policy live_cq_select_own_or_tutor on storage.objects
  for select to authenticated
  using (
    bucket_id = 'examelia-live-cq'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or exists (
        select 1 from public.examelia_live_exams e
        where e.code = (storage.foldername(name))[2]
          and e.tutor_id = auth.uid()
      )
    )
  );

drop policy if exists live_cq_delete_own on storage.objects;
create policy live_cq_delete_own on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'examelia-live-cq'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- ---------- Helpers ----------
-- code যাচাই: ৪–২৪ অক্ষর, ইংরেজি অক্ষর/সংখ্যা/-/_ (case-insensitive,
-- সংরক্ষণ হয় ছোট হাতের অক্ষরে যাতে ছাত্র বড়/ছোট যেভাবেই
-- লিখুক মিলে যায়)।
create or replace function public.examelia_live_norm_code(p_code text)
returns text
language sql
immutable
as $$
  select lower(btrim(coalesce(p_code, '')));
$$;

-- ---------- RPC: code খালি আছে কিনা ----------
create or replace function public.examelia_live_code_available(p_code text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.examelia_live_norm_code(p_code) ~ '^[a-z0-9][a-z0-9_-]{3,23}$'
     and not exists (
       select 1 from public.examelia_live_exams
       where code = public.examelia_live_norm_code(p_code)
     );
$$;

-- ---------- RPC: পরীক্ষা বানাও (শিক্ষক নিজে code দেন) ----------
create or replace function public.examelia_live_create(
  p_code text,
  p_title text,
  p_minutes int,
  p_negative numeric,
  p_questions jsonb,
  p_answers jsonb,
  p_tutor_name text
)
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
     questions, answers)
  values
    (v_code, auth.uid(), coalesce(p_tutor_name, ''),
     coalesce(p_title, ''), greatest(1, least(600, p_minutes)),
     coalesce(p_negative, 0), p_questions, p_answers);
  return jsonb_build_object('ok', true, 'code', v_code, 'count', v_count);
exception
  when unique_violation then
    raise exception 'code_taken';
end;
$$;

-- ---------- RPC: পরীক্ষা শুরু / resume / ফলাফল ----------
-- প্রথমবার ঢুকলেই attempt তৈরি হয় ও end_at ঠিক হয়ে যায়।
-- আবার ঢুকলে একই end_at ফেরত আসে (সময় চলতেই থাকে)।
-- Submit হয়ে গেলে ফলাফল + সঠিক উত্তর ফেরত আসে।
create or replace function public.examelia_live_start(
  p_code text,
  p_student_name text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_exam public.examelia_live_exams%rowtype;
  v_attempt public.examelia_live_attempts%rowtype;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  select * into v_exam from public.examelia_live_exams
  where code = public.examelia_live_norm_code(p_code);
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;

  select * into v_attempt from public.examelia_live_attempts
  where exam_id = v_exam.id and student_id = auth.uid();
  if not found then
    insert into public.examelia_live_attempts
      (exam_id, student_id, student_name, end_at, total)
    values
      (v_exam.id, auth.uid(), coalesce(p_student_name, ''),
       now() + make_interval(mins => v_exam.minutes),
       public.examelia_live_total(v_exam.questions))
    returning * into v_attempt;
  end if;

  if v_attempt.submitted_at is not null then
    return jsonb_build_object(
      'status', 'submitted',
      'code', v_exam.code,
      'title', v_exam.title,
      'tutor_name', v_exam.tutor_name,
      'minutes', v_exam.minutes,
      'negative', v_exam.negative,
      'questions', v_exam.questions,
      'score', v_attempt.score,
      'total', v_attempt.total,
      'student_answers', v_attempt.student_answers,
      'self_marks', v_attempt.self_marks,
      'teacher_marks', v_attempt.teacher_marks,
      'correct', v_exam.answers,
      'submitted_at', v_attempt.submitted_at
    );
  end if;

  return jsonb_build_object(
    'status', 'running',
    'code', v_exam.code,
    'title', v_exam.title,
    'tutor_name', v_exam.tutor_name,
    'minutes', v_exam.minutes,
    'negative', v_exam.negative,
    'questions', v_exam.questions,
    'end_at', v_attempt.end_at
  );
end;
$$;

-- ---------- Score হিসাব (ভেতরের helper) ----------
create or replace function public.examelia_live_total(p_questions jsonb)
returns int
language sql
stable
as $$
  select coalesce(sum(case when q->>'type' = 'cq' then 10 else 1 end), 0)::int
  from jsonb_array_elements(coalesce(p_questions, '[]'::jsonb)) q;
$$;

drop function if exists public.examelia_live_score(
  public.examelia_live_exams, jsonb, jsonb);
create or replace function public.examelia_live_score(
  p_exam public.examelia_live_exams,
  p_student_answers jsonb,
  p_self_marks jsonb,
  p_teacher_marks jsonb default '{}'::jsonb
)
returns numeric
language plpgsql
stable
as $$
declare
  v_score numeric := 0;
  v_q jsonb;
  v_a jsonb;
  v_i text;
  v_given jsonb;
begin
  for v_q in select * from jsonb_array_elements(p_exam.questions) loop
    v_i := v_q->>'i';
    select a into v_a from jsonb_array_elements(p_exam.answers) a
    where a->>'i' = v_i limit 1;
    v_given := p_student_answers -> v_i;
    if v_q->>'type' = 'mcq' then
      if v_given is not null and jsonb_typeof(v_given) = 'number' then
        if (v_given #>> '{}')::int
            = coalesce((v_a->>'correct_index')::int, -1) then
          v_score := v_score + 1;
        else
          v_score := v_score - coalesce(p_exam.negative, 0);
        end if;
      end if;
    else
      -- শিক্ষকের নম্বর থাকলে সেটাই (CQ ০–১০, short ০–১);
      -- না থাকলে short-এ self-mark ঠিক হলে ১, CQ-তে ০
      -- (শিক্ষক ছবি দেখে নম্বর না দেওয়া পর্যন্ত)।
      if p_teacher_marks ? v_i then
        v_score := v_score + greatest(0, least(
          case when v_q->>'type' = 'cq' then 10 else 1 end,
          coalesce((p_teacher_marks ->> v_i)::numeric, 0)));
      elsif v_q->>'type' <> 'cq'
          and coalesce((p_self_marks ->> v_i)::boolean, false) then
        v_score := v_score + 1;
      end if;
    end if;
  end loop;
  return v_score;
end;
$$;

-- ---------- RPC: submit ----------
create or replace function public.examelia_live_submit(
  p_code text,
  p_student_answers jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_exam public.examelia_live_exams%rowtype;
  v_attempt public.examelia_live_attempts%rowtype;
  v_score numeric;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  select * into v_exam from public.examelia_live_exams
  where code = public.examelia_live_norm_code(p_code);
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;
  select * into v_attempt from public.examelia_live_attempts
  where exam_id = v_exam.id and student_id = auth.uid()
  for update;
  if not found then
    raise exception 'not_started';
  end if;
  if v_attempt.submitted_at is not null then
    -- আগেই submit হয়েছে: আগের ফলই ফেরত (double submit-এ বদলাবে না)।
    return jsonb_build_object(
      'status', 'submitted', 'code', v_exam.code,
      'title', v_exam.title, 'questions', v_exam.questions,
      'score', v_attempt.score, 'total', v_attempt.total,
      'student_answers', v_attempt.student_answers,
      'self_marks', v_attempt.self_marks,
      'teacher_marks', v_attempt.teacher_marks,
      'correct', v_exam.answers,
      'submitted_at', v_attempt.submitted_at);
  end if;
  v_score := public.examelia_live_score(
    v_exam, coalesce(p_student_answers, '{}'::jsonb), '{}'::jsonb);
  update public.examelia_live_attempts
  set submitted_at = now(),
      student_answers = coalesce(p_student_answers, '{}'::jsonb),
      score = v_score,
      total = public.examelia_live_total(v_exam.questions)
  where id = v_attempt.id
  returning * into v_attempt;
  return jsonb_build_object(
    'status', 'submitted', 'code', v_exam.code,
    'title', v_exam.title, 'questions', v_exam.questions,
    'score', v_attempt.score, 'total', v_attempt.total,
    'student_answers', v_attempt.student_answers,
    'self_marks', v_attempt.self_marks,
      'teacher_marks', v_attempt.teacher_marks,
    'correct', v_exam.answers,
    'submitted_at', v_attempt.submitted_at);
end;
$$;

-- ---------- RPC: লেখা উত্তরের self-mark ----------
create or replace function public.examelia_live_self_mark(
  p_code text,
  p_self_marks jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_exam public.examelia_live_exams%rowtype;
  v_attempt public.examelia_live_attempts%rowtype;
  v_score numeric;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  select * into v_exam from public.examelia_live_exams
  where code = public.examelia_live_norm_code(p_code);
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;
  select * into v_attempt from public.examelia_live_attempts
  where exam_id = v_exam.id and student_id = auth.uid()
  for update;
  if not found or v_attempt.submitted_at is null then
    raise exception 'not_submitted';
  end if;
  v_score := public.examelia_live_score(
    v_exam, v_attempt.student_answers,
    coalesce(p_self_marks, '{}'::jsonb), v_attempt.teacher_marks);
  update public.examelia_live_attempts
  set self_marks = coalesce(p_self_marks, '{}'::jsonb),
      score = v_score,
      total = public.examelia_live_total(v_exam.questions)
  where id = v_attempt.id
  returning * into v_attempt;
  return jsonb_build_object(
    'status', 'submitted', 'code', v_exam.code,
    'score', v_attempt.score, 'total', v_attempt.total,
    'self_marks', v_attempt.self_marks,
    'teacher_marks', v_attempt.teacher_marks,
    'total', v_attempt.total);
end;
$$;

-- ---------- RPC: শিক্ষকের নম্বর (CQ ছবি / short) ----------
create or replace function public.examelia_live_teacher_mark(
  p_code text,
  p_student_id uuid,
  p_teacher_marks jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_exam public.examelia_live_exams%rowtype;
  v_attempt public.examelia_live_attempts%rowtype;
  v_score numeric;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  select * into v_exam from public.examelia_live_exams
  where code = public.examelia_live_norm_code(p_code)
    and tutor_id = auth.uid();
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;
  select * into v_attempt from public.examelia_live_attempts
  where exam_id = v_exam.id and student_id = p_student_id
  for update;
  if not found or v_attempt.submitted_at is null then
    raise exception 'not_submitted';
  end if;
  v_score := public.examelia_live_score(
    v_exam, v_attempt.student_answers, v_attempt.self_marks,
    coalesce(p_teacher_marks, '{}'::jsonb));
  update public.examelia_live_attempts
  set teacher_marks = coalesce(p_teacher_marks, '{}'::jsonb),
      score = v_score,
      total = public.examelia_live_total(v_exam.questions)
  where id = v_attempt.id
  returning * into v_attempt;
  return jsonb_build_object(
    'status', 'submitted', 'code', v_exam.code,
    'score', v_attempt.score, 'total', v_attempt.total,
    'teacher_marks', v_attempt.teacher_marks);
end;
$$;

-- ---------- RPC: আমার বানানো পরীক্ষা (শিক্ষক) ----------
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
    select e.code, e.title, e.minutes, e.created_at,
           jsonb_array_length(e.questions) as total,
           count(a.id) as attempts,
           count(a.submitted_at) as submitted
    from public.examelia_live_exams e
    left join public.examelia_live_attempts a on a.exam_id = e.id
    where e.tutor_id = auth.uid()
    group by e.id
  ) t;
$$;

-- ---------- RPC: এক পরীক্ষার সব ফলাফল (শুধু ওই শিক্ষক) ----------
create or replace function public.examelia_live_results(p_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_exam public.examelia_live_exams%rowtype;
begin
  select * into v_exam from public.examelia_live_exams
  where code = public.examelia_live_norm_code(p_code)
    and tutor_id = auth.uid();
  if not found then
    return jsonb_build_object('status', 'not_found');
  end if;
  return jsonb_build_object(
    'status', 'ok',
    'code', v_exam.code,
    'title', v_exam.title,
    'questions', v_exam.questions,
    'correct', v_exam.answers,
    'results', coalesce((
      select jsonb_agg(row_to_json(t) order by t.score desc, t.submitted_at)
      from (
        select student_id, student_name, score, total, started_at, submitted_at,
               student_answers, self_marks, teacher_marks
        from public.examelia_live_attempts
        where exam_id = v_exam.id and submitted_at is not null
      ) t
    ), '[]'::jsonb)
  );
end;
$$;

-- ---------- RPC: আমার ফলাফল (ছাত্র) ----------
create or replace function public.examelia_live_my_results()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(row_to_json(t) order by t.started_at desc),
                  '[]'::jsonb)
  from (
    select e.code, e.title, e.tutor_name, a.score, a.total,
           a.started_at, a.submitted_at, a.end_at
    from public.examelia_live_attempts a
    join public.examelia_live_exams e on e.id = a.exam_id
    where a.student_id = auth.uid()
  ) t;
$$;

-- ---------- Permission: শুধু login করা user ----------
revoke all on function public.examelia_live_code_available(text) from public, anon;
revoke all on function public.examelia_live_create(text, text, int, numeric, jsonb, jsonb, text) from public, anon;
revoke all on function public.examelia_live_start(text, text) from public, anon;
revoke all on function public.examelia_live_submit(text, jsonb) from public, anon;
revoke all on function public.examelia_live_self_mark(text, jsonb) from public, anon;
revoke all on function public.examelia_live_my_exams() from public, anon;
revoke all on function public.examelia_live_results(text) from public, anon;
revoke all on function public.examelia_live_my_results() from public, anon;
revoke all on function public.examelia_live_score(public.examelia_live_exams, jsonb, jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.examelia_live_total(jsonb) from public, anon, authenticated;
revoke all on function public.examelia_live_teacher_mark(text, uuid, jsonb) from public, anon;

grant execute on function public.examelia_live_code_available(text) to authenticated;
grant execute on function public.examelia_live_create(text, text, int, numeric, jsonb, jsonb, text) to authenticated;
grant execute on function public.examelia_live_start(text, text) to authenticated;
grant execute on function public.examelia_live_submit(text, jsonb) to authenticated;
grant execute on function public.examelia_live_self_mark(text, jsonb) to authenticated;
grant execute on function public.examelia_live_my_exams() to authenticated;
grant execute on function public.examelia_live_results(text) to authenticated;
grant execute on function public.examelia_live_my_results() to authenticated;
grant execute on function public.examelia_live_teacher_mark(text, uuid, jsonb) to authenticated;
