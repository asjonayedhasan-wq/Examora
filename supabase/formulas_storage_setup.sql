-- Examelia সূত্র: file storage bucket (একবার Run)
insert into storage.buckets (id, name, public)
values ('examelia-formulas', 'examelia-formulas', true)
on conflict (id) do update set public = true;

drop policy if exists "formulas public read" on storage.objects;
create policy "formulas public read" on storage.objects
  for select using (bucket_id = 'examelia-formulas');
