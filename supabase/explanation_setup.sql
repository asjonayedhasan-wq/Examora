-- Examelia MCQ ব্যাখ্যা — একবার চালাও (Supabase SQL Editor)।
-- না চালালেও app চলবে, শুধু ব্যাখ্যা sync/import হবে না।
alter table public.questions
  add column if not exists explanation text not null default '';
