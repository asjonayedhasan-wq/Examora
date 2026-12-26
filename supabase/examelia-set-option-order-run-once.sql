-- Examelia: saved set-এর MCQ অপশন ক্রম (optionOrder) account-এও
-- সেভ রাখা — একবার চালালেই হবে (run once)।
--
-- না চালালেও app-এর কিছু ভাঙবে না: সেট/প্রশ্ন আগের মতোই
-- account-এ উঠবে, শুধু অপশন ক্রমটা ওই ফোনেই থাকবে (অন্য
-- ফোনে/নতুন install-এ Set ক/খ/গ/ঘ-র ক্রম বদলে যেতে পারে)।
-- চালালে ক্রমটাও account-এ উঠবে আর সব ফোনে একই থাকবে।
--
-- Supabase Dashboard → SQL Editor → এই পুরোটা paste → Run।

alter table public.user_sets
  add column if not exists option_order jsonb not null default '{}'::jsonb;
