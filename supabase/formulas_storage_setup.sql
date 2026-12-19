-- Examelia সূত্র: file storage bucket + পরিচালনা থেকে আপলোডের অনুমতি
-- একবার Run (আবার চালালেও সমস্যা নেই)।
-- পড়া: সবাই (public bucket)। লেখা/বদলানো/মোছা: শুধু author
-- (public.is_author()) — app-এর পরিচালনা → "সূত্র / File storage
-- আপলোড" থেকে সরাসরি pack উঠবে, supabase.com লাগবে না।
insert into storage.buckets (id, name, public)
values ('examelia-formulas', 'examelia-formulas', true)
on conflict (id) do update set public = true;

drop policy if exists "formulas public read" on storage.objects;
create policy "formulas public read" on storage.objects
  for select using (bucket_id = 'examelia-formulas');

drop policy if exists examelia_formulas_insert on storage.objects;
drop policy if exists examelia_formulas_update on storage.objects;
drop policy if exists examelia_formulas_delete on storage.objects;

create policy examelia_formulas_insert
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'examelia-formulas'
    and public.is_author()
  );

create policy examelia_formulas_update
  on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'examelia-formulas'
    and public.is_author()
  )
  with check (
    bucket_id = 'examelia-formulas'
    and public.is_author()
  );

create policy examelia_formulas_delete
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'examelia-formulas'
    and public.is_author()
  );
