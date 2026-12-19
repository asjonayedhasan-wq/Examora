# সূত্র JSON format (collector-এর জন্য)
Bucket: `examelia-formulas` (public read, SQL একবার Run)
Path: `<classNo>/<ASCII slug>.json` (বাংলা নামে Supabase InvalidKey দেয়)
উদাহরণ: `11/podarthobiggan-1st-potro.json`, `9/gonit.json`, `13/rosayon-1st-potro.json`
classNo: 6,7,8, SSC=9, HSC=11, Admission=13
```json
{"classNo":11,"subject":"পদার্থবিজ্ঞান ১ম পত্র","version":2,
 "chapters":[{"chapter":"অধ্যায় ৩: গতিবিদ্যা","formulas":[
   {"title":"বেগের সূত্র","formula":"v = u + at","symbols":[{"symbol":"v","meaning":"শেষ বেগ"},{"symbol":"u","meaning":"আদি বেগ"},{"symbol":"a","meaning":"ত্বরণ"},{"symbol":"t","meaning":"সময়"}]}]}]}
```
App একবার ডাউনলোড করে ফোনে cache করে; পরে অফলাইন। নতুন version এলে একই path-এ file replace, user ↻ আপডেট চাপবে।

দেখানোর নিয়ম: title, তারপর সূত্র অনেক বড় font-এ মাঝখানে, নিচে প্রতিটা চিহ্নের পরিচয় আলাদা লাইনে মাঝখানে সূত্রের অর্ধেক font-এ। "কোন কাজে লাগে" note নেই।

আপলোড: পরিচালনা → "সূত্র / File storage আপলোড" থেকে সরাসরি —
supabase.com লাগবে না। একসাথে সব class-এর combined JSON
({"type":"formulas","formulas":[{classNo,subject,chapter,title,
formula,symbols:[{symbol,meaning}]}]}) দিলেও app নিজে
class+subject অনুযায়ী ভাগ করে pack বানিয়ে bucket-এ তুলবে।
আগের pack-এর সাথে মিলিয়ে যোগ (merge) default; বন্ধ করলে replace।
অনিশ্চিত প্রশ্নের JSON একই জায়গায় দিলে examelia-uncertain
bucket-এ যাবে। লেখার অনুমতির জন্য formulas_storage_setup.sql
একবার Run (author-only policy)।
