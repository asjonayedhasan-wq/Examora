# Examelia — Google Play Store-এ তোলার পুরো গাইড (বাংলা)

> এই ফাইলটা শুধু তোমার জন্য নির্দেশনা। Play Store-এ কিছু upload করার আগে
> নিচের **আগে এই ৪টা কাজ** শেষ করো, তারপর ধাপে ধাপে এগোও।

## আগে এই ৪টা কাজ (না করলে Delete account / Privacy link কাজ করবে না)

1. **Support email বসাও।** `YOUR-SUPPORT-EMAIL-HERE` লেখাটা যেখানে যেখানে আছে
   সেখানে তোমার আসল support email বসাতে হবে। ফাইলগুলো:
   `lib/legal_screens.dart`, `web/privacy.html`, `web/terms.html`।
   এই email-টাই Play Console-এও contact email হিসেবে দেবে।
   (নিজের ব্যক্তিগত Gmail না দিয়ে আলাদা একটা email দিলে ভালো, তবে
   যেটা নিয়মিত দেখো সেটাই দাও — Google/reviewer ওখানেই যোগাযোগ করবে।)
2. **Supabase SQL চালাও।** Supabase Dashboard → **SQL Editor** → **New query**
   → `supabase/delete_account.sql` ফাইলের পুরোটা paste → **Run**।
3. **Edge Function deploy করো।** Supabase Dashboard → **Edge Functions** →
   **Deploy a new function** → নাম হুবহু লেখো: `delete-account`
   → `supabase/functions/delete-account/index.ts` ফাইলের পুরো লেখা paste
   → **Deploy**। "Verify JWT" অপশনটা চালু (default) রাখবে।
   কোনো key বসাতে হবে না — service role key Supabase নিজেই function-কে দেয়।
   **এই key কখনো অ্যাপে, GitHub-এ বা chat-এ বসাবে না।**
4. **ZIP upload করে build হতে দাও, তারপর যাচাই করো:**
   - ব্রাউজারে খোলো: `https://examelia.web.app/privacy.html` — Privacy Policy
     পেজটা আসতে হবে (অ্যাপ না, লেখার পেজ)।
   - একইভাবে: `https://examelia.web.app/terms.html`
   - ফোনে নতুন APK বসিয়ে একটা **পরীক্ষার অ্যাকাউন্ট** বানিয়ে
     Drawer → **Delete account** দিয়ে মুছে দেখো সত্যিই মোছে কিনা।
     নিজের আসল অ্যাকাউন্ট দিয়ে পরীক্ষা কোরো না!

---

## ধাপ ১: Play Console অ্যাকাউন্ট খোলা ($25 একবার)

1. যাও: `https://play.google.com/console`
2. যে Google অ্যাকাউন্ট দিয়ে অ্যাপটা রাখতে চাও সেটা দিয়ে sign in করো।
   **সাবধান:** পরে অ্যাকাউন্ট বদলানো ঝামেলা — যে Gmail স্থায়ীভাবে তোমার
   কাছেই থাকবে সেটাই ব্যবহার করো।
3. অ্যাকাউন্টের ধরন বেছে নাও:
   - **Personal** (ব্যক্তিগত) — তোমার জন্য এটাই। $25 একবারের ফি, কার্ড দিয়ে
     দিতে হয় (আন্তর্জাতিক কার্ড/dual currency কার্ড লাগতে পারে)।
   - **Organization** (প্রতিষ্ঠান) — এতে D-U-N-S নম্বর লাগে, তোমার দরকার নেই।
4. পরিচয় যাচাই (identity verification) চাইতে পারে — সরকারি ID (NID/passport)
   দিয়ে যাচাই শেষ না করলে অ্যাপ প্রকাশ করা যাবে না। নাম-ঠিকানা ID-র সঙ্গে
   মিলিয়ে দেবে।
5. Developer name দাও — এটা Play Store-এ অ্যাপের নিচে সবাই দেখবে
   (যেমন: `Examelia` বা তোমার নাম/টিমের নাম)।

## ধাপ ২: অ্যাপ তৈরি করা

1. Play Console → **Create app**
2. App name: `Examelia`
3. Default language: **Bengali (Bangladesh)** বা English — দুটোই দেওয়া যায়,
   পরে অনুবাদ যোগ করা যায়। প্রথমে Bengali দিলে বাংলাদেশের ব্যবহারকারীর জন্য
   ভালো।
4. App or game: **App**
5. Free or paid: **Free**
   (Free অ্যাপ পরে কখনো Paid করা যায় না — Examelia ফ্রি-ই থাকবে, তাই Free ঠিক আছে।)
6. Declaration গুলোতে টিক দিয়ে **Create app**।

> **Package name সাবধান:** অ্যাপের package name হলো `com.examelia.examelia`।
> একবার AAB upload করলে এই নাম আর বদলানো যাবে না। নামটা ঠিক আছে কিনা
> upload-এর আগেই নিশ্চিত হও।

## ধাপ ৩: Closed testing — ১২ জন tester, ১৪ দিন (Personal অ্যাকাউন্টের নিয়ম)

নতুন **Personal** developer অ্যাকাউন্টে সরাসরি সবার জন্য (Production) অ্যাপ
ছাড়া যায় না। আগে **Closed test**-এ:

- কমপক্ষে **১২ জন tester**-কে opt-in করাতে হবে,
- তারা টানা কমপক্ষে **১৪ দিন** test-এ থাকবে,
- তারপর Play Console-এ **Apply for production access** বাটন আসবে, সেখানে
  কিছু প্রশ্নের উত্তর দিয়ে আবেদন করতে হবে।

করণীয়:

1. Play Console → তোমার অ্যাপ → **Testing → Closed testing** → **Create track**
   (বা default track ব্যবহার করো)।
2. **Testers** ট্যাবে tester-দের email যোগ করো (Google অ্যাকাউন্টের email)।
   ১২ জনের বেশি (১৫–২০ জন) রাখো — কেউ opt-in না করলে বা ছেড়ে দিলে যেন
   ১২-এর নিচে না নামে। পরিচিত শিক্ষক/বন্ধুদের নাও, যারা সত্যিই অ্যাপটা
   খুলে ব্যবহার করবে।
3. Closed track-এ প্রথম AAB upload করো (ধাপ ৫ দেখো)।
4. Tester-দের opt-in link পাঠাও। প্রত্যেককে link খুলে **Become a tester**
   চাপতে হবে, তারপর Play Store থেকে অ্যাপ বসাতে হবে।
5. ১৪ দিন পার হলে **Apply for production access**-এ আবেদন করো। প্রশ্নগুলোতে
   সত্যি করে লেখো: কারা test করেছে, কী feedback পেয়েছ, কী ঠিক করেছ।
6. অনুমতি পেলে **Production** track-এ একই/নতুন AAB দিয়ে release করা যাবে।

> Tester কেনা/ভুয়া tester ব্যবহার কোরো না — Google ধরতে পারলে অ্যাকাউন্ট
> বন্ধ হতে পারে। আসল মানুষ, আসল ব্যবহার।

## ধাপ ৪: Store listing (অ্যাপের পেজে যা দেখাবে)

Play Console → **Grow → Store presence → Main store listing**

- **App name:** `Examelia`
- **Short description** (সর্বোচ্চ ৮০ অক্ষর), উদাহরণ:
  `প্রশ্ন বেছে সেট বানাও, প্র্যাকটিস করো, প্রশ্নপত্র PDF বানাও`
- **Full description**, উদাহরণ কাঠামো:
  - Examelia কী, কার জন্য (শিক্ষক ও শিক্ষার্থী)
  - ক্লাস ৩ থেকে HSC — পাঠ্যবই, বোর্ড ও স্কুল/কলেজ প্রশ্ন
  - MCQ / সৃজনশীল (CQ) / সংক্ষিপ্ত — অধ্যায়, উৎস, বোর্ড অনুযায়ী filter
  - নিজের প্রশ্নসেট বানানো ও সেভ, প্র্যাকটিস, উত্তরসহ প্রশ্নপত্র PDF
  - Offline cache — একবার download হলে ইন্টারনেট ছাড়াও চলে
  - কোনো বিজ্ঞাপন নেই
  - যা সত্যি নয় তা লিখবে না (যেমন অন্য অ্যাপের নাম/তুলনা, "সেরা" জাতীয়
    প্রমাণহীন দাবি)।
- **App icon:** 512 × 512 PNG (অ্যাপের amber E আইকনটা ব্যবহার করো)।
- **Feature graphic:** 1024 × 500 PNG — এটা বানাতে হবে (অ্যাপের নাম +
  আইকন + এক লাইনের বর্ণনা)। এটা ছাড়া listing সম্পূর্ণ হবে না।
- **Phone screenshots:** কমপক্ষে ২টা, ভালো হয় ৪–৮টা। ফোন থেকে আসল স্ক্রিনের
  ছবি নাও: Home/ক্লাস, প্রশ্ন বাছাই (filter), সেট বানানো, প্রশ্নপত্র preview,
  প্র্যাকটিস। ছবিতে নিজের email/ব্যক্তিগত তথ্য যেন না থাকে।
- **Category:** **Education**
- **Contact email:** তোমার support email (আগের ধাপেরটা)।
- **Privacy Policy URL:** `https://examelia.web.app/privacy.html`
  (আগে ব্রাউজারে খুলে নিশ্চিত হও পেজটা আসে।)

## ধাপ ৫: AAB upload করা

1. GitHub-এ এই ZIP upload করার পর workflow চলবে। শেষ হলে GitHub →
   **Actions** → সর্বশেষ run → **Artifacts** থেকে **`examelia-aab`** download
   করো। ভিতরে `app-release.aab` ফাইলটা পাবে।
   - `examelia-apk` artifact-টা আগের মতোই থাকবে সরাসরি share করার জন্য।
   - Play Store-এ শুধু **AAB**-ই upload হয়, APK নয়।
2. Play Console → **Testing → Closed testing** → তোমার track →
   **Create new release**।
3. **Play App Signing:** প্রথমবার জিজ্ঞেস করবে — **Use Play App Signing**
   বেছে নাও (default)। তোমার বর্তমান keystore-টা হবে **upload key**;
   Google আসল signing key নিজের কাছে রাখবে। এতে upload key হারালেও
   Google-এর মাধ্যমে reset করা যায়।
   তবু নিজের keystore ফাইল আর password নিরাপদ জায়গায় backup রাখো।
4. `app-release.aab` upload করো।
5. Release notes লেখো (বাংলা/English), যেমন:
   `প্রথম closed test সংস্করণ।`
6. **Save → Review release → Start rollout to Closed testing**।

> **Version code নিয়ম:** প্রতিবার নতুন AAB upload করলে version code আগেরটার
> চেয়ে বড় হতে হবে। আমাদের workflow GitHub run number ব্যবহার করে, তাই
> প্রতিটি নতুন build-এ এটা নিজে নিজেই বাড়ে। পুরনো AAB আবার upload করা
> যাবে না — সবসময় সর্বশেষ build-এর AAB দাও।

## ধাপ ৬: App content — সব ফর্মের উত্তর

Play Console → **Policy → App content**। প্রতিটা ফর্ম পূরণ না করলে release
আটকে যাবে। Examelia-র জন্য উত্তর:

### Privacy Policy
- URL: `https://examelia.web.app/privacy.html`

### App access (reviewer কীভাবে ঢুকবে) — খুব গুরুত্বপূর্ণ
অ্যাপে login ছাড়া ঢোকা যায় না, তাই reviewer-এর জন্য পরীক্ষার অ্যাকাউন্ট
দিতেই হবে, নাহলে reject হবে।

1. আগে অ্যাপে একটা আলাদা পরীক্ষার অ্যাকাউন্ট বানাও (নিজের আসলটা নয়)।
   Email verification শেষ করে, login করে দেখো ঢোকা যায়।
2. ফর্মে বেছে নাও: **All or some functionality is restricted**।
3. নির্দেশনা লেখো, উদাহরণ:
   ```
   The app requires login. Use this test account:
   Email: <পরীক্ষার email>
   Password: <পরীক্ষার password>
   After login, pick a class and subject to see questions, create a
   question set, and use Practice. Account deletion: drawer or
   Settings → Privacy → Delete account.
   ```
4. এই অ্যাকাউন্টটা কখনো মুছবে না/ password বদলাবে না, যতদিন অ্যাপ
   Play Store-এ থাকবে।

### Ads
- **No, my app does not contain ads** (অ্যাপে সত্যিই কোনো বিজ্ঞাপন নেই)।

### Content rating (বয়স রেটিং প্রশ্নাবলি)
- Category: **Education** / Reference জাতীয় (যেটা মেলে)।
- সহিংসতা, যৌন বিষয়, গালি, জুয়া, মাদক — সবকটাতে **No**।
- ব্যবহারকারীরা কি নিজেদের মধ্যে যোগাযোগ করতে পারে / অন্যের বানানো
  content দেখতে পারে? **No** — সেট/marks শুধু নিজের অ্যাকাউন্টে থাকে,
  কারো সঙ্গে share হয় না, chat-ও নেই।
- Location share হয়? **No**।
- Digital purchase আছে? **No**।
- আশা করা রেটিং: **Everyone**।

### Target audience
- বয়সের দল বেছে নাও: **13–15, 16–17, 18+** (অর্থাৎ ১৩+)।
- "Appeals primarily to children?" — **No**। Examelia মূলত শিক্ষক ও
  বড় শিক্ষার্থীদের টুল।
- **কেন ১৩-এর নিচে দেবে না:** ১৩-এর নিচের বয়স বেছে নিলে Google-এর
  Families policy প্রযোজ্য হবে — অনেক বাড়তি নিয়ম, সীমাবদ্ধতা আর reject-এর
  ঝুঁকি। অ্যাপে ক্লাস ৩-এর প্রশ্ন থাকলেও অ্যাকাউন্ট খুলে সেট বানানোর
  কাজটা শিক্ষক/অভিভাবকের — তাই ১৩+ সঠিক ও নিরাপদ পছন্দ।

### Data safety (তথ্য নিরাপত্তা ফর্ম) — হুবহু এই উত্তরগুলো দাও

প্রথম প্রশ্ন: **Does your app collect or share any of the required user
data types?** → **Yes**

তারপর প্রতিটা তথ্যের ধরনে:

| তথ্যের ধরন | Collect? | Share? | কেন (Purpose) | Optional? |
|---|---|---|---|---|
| Personal info → **Name** | Yes | No | Account management, App functionality | Required |
| Personal info → **Email address** | Yes | No | Account management, App functionality | Required |
| Personal info → **User IDs** (username ও account id) | Yes | No | Account management, App functionality | Required |
| App activity → **Other user-generated content** (সেভ করা প্রশ্নসেট ও marks) | Yes | No | App functionality | Optional (ব্যবহারকারী বানালে তবেই) |

বাকি সব ধরনে (Location, Financial info, Health, Messages, Photos/videos,
Audio, Contacts, Calendar, App info and performance, Device IDs ইত্যাদি)
→ **No / বেছে নেবে না**। অ্যাপ এগুলোর কিছুই নেয় না; কোনো analytics/ads
SDK-ও নেই।

শেষের প্রশ্নগুলো:

- **Is all user data encrypted in transit?** → **Yes** (সব HTTPS)।
- **Do you provide a way for users to request that their data is deleted?**
  → **Yes**।
- **Account deletion URL** (যেখানে চাইবে):
  `https://examelia.web.app/privacy.html#delete-account`
  এই পেজে অ্যাপ ও web থেকে অ্যাকাউন্ট মোছার ধাপ লেখা আছে, আর অ্যাপের
  ভিতরেও Drawer / Settings → Privacy → **Delete account** আছে —
  Google দুটোই চায় (অ্যাপের ভিতরে + web link)।

> Supabase/Google/Firebase এখানে "share" হিসেবে গণ্য হয় না, কারণ তারা
> শুধু আমাদের হয়ে অ্যাপ চালানোর জন্য তথ্য প্রসেস করে (service provider)।
> তাই Share = No সঠিক।

### বাকি ফর্মগুলো
- **Government apps:** No
- **Financial features:** No / None
- **Health:** No
- **News app:** No
- **COVID-19 / অন্য বিশেষ ফর্ম** এলে: প্রযোজ্য নয় হলে No।

## ধাপ ৭: Release-এর আগে শেষ যাচাই (checklist)

- [ ] `https://examelia.web.app/privacy.html` ব্রাউজারে খোলে
- [ ] `https://examelia.web.app/terms.html` খোলে
- [ ] সব জায়গায় `YOUR-SUPPORT-EMAIL-HERE`-এর বদলে আসল support email বসেছে
- [ ] Supabase-এ `delete_account.sql` Run হয়েছে
- [ ] Edge Function `delete-account` Deploy হয়েছে
- [ ] পরীক্ষার অ্যাকাউন্ট দিয়ে Delete account সত্যিই কাজ করে
- [ ] Reviewer-এর পরীক্ষার অ্যাকাউন্ট login হয়, App access ফর্মে দেওয়া আছে
- [ ] AAB সর্বশেষ build-এর, Closed testing-এ rollout হয়েছে
- [ ] ১২+ tester opt-in করেছে, ১৪ দিনের হিসাব শুরু হয়েছে
- [ ] Store listing: icon, feature graphic, screenshots, বর্ণনা, category
- [ ] Data safety, content rating, target audience, ads — সব ফর্ম সম্পূর্ণ

## সাধারণ সমস্যা

- **"Version code already used"** — পুরনো AAB দিয়েছ। GitHub-এ নতুন build
  চালিয়ে সর্বশেষ `examelia-aab` artifact দাও।
- **Privacy Policy URL reject** — পেজটা খুলছে কিনা দেখো; URL হুবহু
  `https://examelia.web.app/privacy.html` হতে হবে, login ছাড়াই খুলতে হবে।
- **Reviewer ঢুকতে পারেনি বলে reject** — App access-এ দেওয়া পরীক্ষার
  অ্যাকাউন্টটা নিজে login করে যাচাই করো, password ঠিক আছে কিনা দেখো।
- **Delete account কাজ করে না** — SQL Run আর Edge Function Deploy দুটোই
  হয়েছে কিনা দেখো (নাম হুবহু `delete-account`)।
- **Production access বাটন আসে না** — ১২ জন tester opt-in অবস্থায় টানা
  ১৪ দিন পার হতে হবে; মাঝে কেউ ছেড়ে গেলে দিনের হিসাব আটকাতে পারে।
