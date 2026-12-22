# Examelia Supabase setup — ধাপে ধাপে

এই setup একবারই করতে হবে। কোনো password, app password বা
`service_role` key chat-এ বা GitHub-এ দেবে না।

## ১. নতুন Supabase project বানাও

1. supabase.com-এ গিয়ে তোমার Supabase অ্যাকাউন্টে login করো
   (MyChat-এর project-টা আলাদা থাকবে, ওটাতে হাত দেবে না)।
2. **New project** চাপো।
3. নাম দাও: `examelia`
4. Database password শক্ত করে দাও, নিজের কাছে লিখে রাখো।
5. Region **Singapore** থাকলে সেটা নাও, plan **Free** রাখো।
6. **Create new project** চাপো, তৈরি হওয়া পর্যন্ত অপেক্ষা করো।

> Free plan-এ মোট ২টা active project থাকে। MyChat একটা,
> Examelia দ্বিতীয়টা — হয়ে যাবে।

## ২. SQL চালাও

1. বাম পাশে **SQL Editor** → **New query**।
2. এই ZIP-এর `supabase/examelia_setup.sql` ফাইলের পুরোটা paste করো।
3. **Run** চাপো। Success দেখালে হয়ে গেছে।

## ৩. Email login চালু করো

1. বাম পাশে **Authentication** → **Providers** (বা **Sign In / Providers**)।
2. **Email** provider চালু (enabled) আছে কিনা দেখো।
3. **Confirm email** চালু (ON) রাখো — তাহলেই Sign up-এ
   verification code লাগবে।

## ৪. Verification code-এর email template ঠিক করো

অ্যাপ code দিয়ে verification করে, তাই email-এ code থাকতে হবে:

1. **Authentication** → **Email Templates** → **Confirm signup**।
2. লেখার মধ্যে এই লাইনটা যোগ করো:

   ```
   তোমার verification code: {{ .Token }}
   ```

3. **Magic Link** template-এও একই লাইনটা যোগ করো — Sign up-এর
   code এই template দিয়েই যায়, এটা বাদ গেলে email গেলেও code থাকবে না।
4. একইভাবে **Reset Password** template-এও ওই লাইনটা যোগ করো
   (password ভুলে গেলে code লাগবে)।
5. Save করো।

## ৫. নিজের Gmail দিয়ে mail পাঠানোর ব্যবস্থা (Custom SMTP) — জরুরি

Supabase-এর নিজের free email দিয়ে ঘণ্টায় মাত্র কয়েকটা mail যায়,
অনেক user Sign up করলেই আটকে যাবে। তাই MyChat-এর মতো নিজের
Gmail থেকে mail যাওয়ার ব্যবস্থা করতে হবে। নতুন Gmail লাগবে না,
তোমার আগের একটা Gmail-ই Examelia-র sender হবে।

আগে Gmail-এ App Password বানাও:

1. ওই Gmail-এ login করে myaccount.google.com → **Security**।
2. **2-Step Verification** চালু না থাকলে চালু করো।
3. **App passwords**-এ যাও, নাম দাও `Examelia`, **Create** চাপো।
4. ১৬ অক্ষরের password-টা কপি করো (শুধু পরের ধাপে Supabase-এ
   বসাবে, আর কোথাও না)।

তারপর Supabase-এ বসাও:

1. **Authentication** → **SMTP Settings** (বা Project Settings →
   Auth → SMTP)।
2. **Enable Custom SMTP** চালু করো।
3. Sender email: তোমার ওই Gmail-টা।
4. Sender name: `Examelia`
5. Host: `smtp.gmail.com`
6. Port: `465`
7. Username: তোমার ওই Gmail-টা।
8. Password: উপরের ১৬ অক্ষরের App Password।
9. Save করো।

> সত্যি কথা: Gmail দিয়ে দিনে প্রায় ৫০০টা পর্যন্ত mail পাঠানো যায়,
> কখনো তার আগেও সীমা লাগতে পারে। মানে দিনে কয়েকশো নতুন Sign up
> পর্যন্ত ঠিক আছে। এর বেশি হলে **Continue with Google** দিয়ে
> Sign up করলে কোনো mail-ই লাগে না — user-দের সেটা বললেই হবে।

## ৬. Mail পাঠানোর rate limit বাড়াও

1. **Authentication** → **Rate Limits**।
2. Email পাঠানোর সীমা (emails per hour) বাড়িয়ে যেমন `500` করে দাও।
   Custom SMTP বসানোর পরই এটা বাড়ানো যায়।

## ৭. URL configuration

1. **Authentication** → **URL Configuration**।
2. Site URL: `https://examelia.web.app`
3. Redirect URLs-এ যোগ করো:
   - `https://examelia.web.app/**`
   - `examelia://login-callback`

## ৮. Continue with Google চালু করো

1. console.cloud.google.com-এ গিয়ে একটা project বানাও
   (নাম `Examelia`), **APIs & Services** → **OAuth consent screen**
   সাজাও (External, app name Examelia, তোমার email)।
2. **Credentials** → **Create credentials** → **OAuth client ID** →
   **Web application**। Authorized redirect URI-তে বসাও:

   ```
   https://তোমার-project-ref.supabase.co/auth/v1/callback
   ```

   (project-ref মানে Supabase project URL-এর প্রথম অংশটা।)
3. তৈরি হওয়া **Client ID** আর **Client secret** কপি করো।
4. Supabase-এ **Authentication** → **Providers** → **Google**
   চালু করে Client ID + Client secret বসিয়ে Save করো।

> Android-এ Google login browser খুলে ফিরে আসে, তাই আলাদা
> SHA-1 বসানো লাগে না এই ব্যবস্থায়। Web-এও একইভাবে চলবে।

## ৯. GitHub-এ দুটো secret দাও

1. Supabase-এ **Project Settings** → **API** থেকে **Project URL**
   আর **anon public** key কপি করো।
2. GitHub-এ Examelia repo → **Settings** →
   **Secrets and variables** → **Actions** → **New repository secret**।
3. প্রথমটা: নাম `EXAMELIA_SUPABASE_URL`, value-তে Project URL।
4. দ্বিতীয়টা: নাম `EXAMELIA_SUPABASE_ANON_KEY`, value-তে anon public key।

> `service_role` key কখনো অ্যাপে, GitHub-এ বা chat-এ দেবে না।
> শুধু anon public key-টাই লাগবে, ওটা অ্যাপে থাকা নিরাপদ কারণ
> আসল পাহারা দেয় database-এর RLS নিয়ম।

## ১০. ZIP আপলোড করে build দাও

আপলোডের ক্রম:

1. আগে `examelia-hm2-ict-solutions-changes.zip` (আগেই আপলোড করা থাকলে বাদ)
2. সবার শেষে `examelia-professional-auth-changes.zip`

তারপর build চালিয়ে APK আর web দুটোই দেখে নাও।

## ১১. নিজের মেইলে পরিচালনার অধিকার দাও (একবার)

1. নতুন অ্যাপ/web খুলে নিজের Gmail দিয়ে **Sign up** করো,
   email-এর code দিয়ে verification শেষ করো।
2. Supabase **SQL Editor**-এ নিচেরটা চালাও, শুধু email-এর
   জায়গায় তোমার Gmail বসাবে:

   ```sql
   insert into public.authors (user_id, email)
   select id, email from auth.users
   where lower(email) = lower('তোমার-gmail@gmail.com')
   on conflict (user_id) do nothing;
   ```

3. অ্যাপ থেকে Logout করে আবার Login করো। এবার বাম পাশের
   হ্যামবার্গার মেনুতে **পরিচালনা** মেনুটা আসবে — আলাদা কোনো
   লেখা বা বাটন ছাড়াই তোমার মেইলেই সব নিয়ন্ত্রণ থাকবে।
   বাকি সবাই সাধারণ user থাকবে, তাদের ওই মেনু দেখাবে না।

## মনে রাখো

- প্রথমবার login করতে ইন্টারনেট লাগবে। তারপর session আর
  cache করা প্রশ্ন দিয়ে offline-ও অ্যাপ চলবে।
- বইয়ের প্রায় ১৫ হাজার প্রশ্ন এখনো অ্যাপের ভিতরেই আছে।
  Supabase তৈরি হলে সেগুলো database-এ তোলা হবে, তারপর
  অ্যাপ অনেক ছোট হয়ে যাবে।
- Free project ৭ দিন একদম ব্যবহার না হলে pause হতে পারে।
  নিয়মিত user থাকলে এই সমস্যা হবে না।
