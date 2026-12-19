-- Examelia: অনিশ্চিত/ভুল প্রশ্নের জন্য private file storage bucket।
-- একবার Run করলেই হবে (আবার চালালেও সমস্যা নেই)।
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
--
-- Bucket: examelia-uncertain (private — public নয়)
-- শুধু author (public.is_author()) পড়তে/লিখতে/বদলাতে/মুছতে পারবে।
-- অন্য login করা user বা বাইরের কেউ ভুল প্রশ্ন দেখতে পাবে না।
-- এই SQL চালালে database-এর কোনো প্রশ্ন বদলাবে/মুছবে না।

-- Bucket তৈরি (আগে থাকলে সেটিং ঠিক করে নেওয়া)।
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'examelia-uncertain',
  'examelia-uncertain',
  false,
  20971520,  -- 20 MB প্রতি ফাইল
  array['application/json']
)
on conflict (id) do update
  set public = false,
      file_size_limit = 20971520,
      allowed_mime_types = array['application/json'];

-- পুরনো একই নামের policy থাকলে সরিয়ে নতুন করে বসানো।
drop policy if exists examelia_uncertain_select on storage.objects;
drop policy if exists examelia_uncertain_insert on storage.objects;
drop policy if exists examelia_uncertain_update on storage.objects;
drop policy if exists examelia_uncertain_delete on storage.objects;

-- পড়া: শুধু author।
create policy examelia_uncertain_select
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'examelia-uncertain'
    and public.is_author()
  );

-- নতুন ফাইল তোলা: শুধু author।
create policy examelia_uncertain_insert
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'examelia-uncertain'
    and public.is_author()
  );

-- ফাইল বদলানো (chunk/manifest আবার লেখা): শুধু author।
create policy examelia_uncertain_update
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'examelia-uncertain'
    and public.is_author()
  )
  with check (
    bucket_id = 'examelia-uncertain'
    and public.is_author()
  );

-- ফাইল মোছা: শুধু author।
create policy examelia_uncertain_delete
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'examelia-uncertain'
    and public.is_author()
  );
