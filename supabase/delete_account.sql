-- Examelia — নিজের অ্যাকাউন্টের তথ্য মোছা (Play Store account deletion)
-- Supabase Dashboard -> SQL Editor -> New query -> পুরোটা paste করে Run।
-- আবার চালালেও সমস্যা নেই।
--
-- এটা শুধু database-এর তথ্য মোছে (profiles, user_sets, user_marks)।
-- Login (auth) অ্যাকাউন্ট মোছার কাজটা Edge Function delete-account করে:
-- supabase/functions/delete-account/index.ts
-- দুটোই বসানো থাকলে অ্যাপের Delete account পুরোপুরি কাজ করবে।

create or replace function public.delete_my_account_data()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not signed in';
  end if;
  -- শুধু নিজের তথ্যই মোছা যায় (auth.uid() দিয়ে বাঁধা)।
  delete from public.user_sets where user_id = uid;
  delete from public.user_marks where user_id = uid;
  delete from public.authors where user_id = uid;
  delete from public.profiles where id = uid;
end;
$$;

revoke all on function public.delete_my_account_data() from public;
revoke all on function public.delete_my_account_data() from anon;
grant execute on function public.delete_my_account_data() to authenticated;
