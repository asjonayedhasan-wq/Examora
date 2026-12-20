-- Examelia: in-app update APK-এর জন্য public file storage bucket।
-- Firebase Spark plan-এ APK/executable hosting নিষেধ, তাই APK
-- Supabase storage-এ থাকবে (free), update.json Firebase-এ।
-- একবার Run করলেই হবে (আবার চালালেও সমস্যা নেই)।
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
--
-- Bucket: examelia-apk (public — সবাই শুধু download করতে পারবে,
-- upload শুধু GitHub workflow Supabase Secret key (sb_secret_...) দিয়ে করবে)।
-- এই SQL চালালে database-এর কোনো প্রশ্ন বদলাবে/মুছবে না।

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'examelia-apk',
  'examelia-apk',
  true,
  52428800,  -- 50 MB প্রতি ফাইল (free plan-এর সর্বোচ্চ)
  array['application/vnd.android.package-archive', 'application/octet-stream']
)
on conflict (id) do update
  set public = true,
      file_size_limit = 52428800,
      allowed_mime_types = array['application/vnd.android.package-archive', 'application/octet-stream'];

drop policy if exists examelia_apk_public_read on storage.objects;

-- পড়া/download: সবাই (public bucket)।
create policy examelia_apk_public_read
  on storage.objects
  for select
  to public
  using (bucket_id = 'examelia-apk');
