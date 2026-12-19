# সূত্র JSON format (collector-এর জন্য)
Bucket: `examelia-formulas` (public read, SQL একবার Run)
Path: `<classNo>/<subject, space-এর বদলে _>.json`
উদাহরণ: `11/পদার্থবিজ্ঞান_১ম_পত্র.json`, `9/গণিত.json`, `13/রসায়ন.json`
classNo: 6,7,8, SSC=9, HSC=11, Admission=13
```json
{"classNo":11,"subject":"পদার্থবিজ্ঞান ১ম পত্র","version":2,
 "chapters":[{"chapter":"অধ্যায় ৩: গতিবিদ্যা","formulas":[
   {"title":"বেগের সূত্র","formula":"v = u + at","symbols":[{"symbol":"v","meaning":"শেষ বেগ"},{"symbol":"u","meaning":"আদি বেগ"},{"symbol":"a","meaning":"ত্বরণ"},{"symbol":"t","meaning":"সময়"}]}]}]}
```
App একবার ডাউনলোড করে ফোনে cache করে; পরে অফলাইন। নতুন version এলে একই path-এ file replace, user ↻ আপডেট চাপবে।

দেখানোর নিয়ম: title, তারপর সূত্র অনেক বড় font-এ মাঝখানে, নিচে প্রতিটা চিহ্নের পরিচয় আলাদা লাইনে মাঝখানে সূত্রের অর্ধেক font-এ। "কোন কাজে লাগে" note নেই।
