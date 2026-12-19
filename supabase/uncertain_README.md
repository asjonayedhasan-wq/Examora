# অনিশ্চিত/ভুল প্রশ্ন — file storage
- SQL একবার: `uncertain_storage_setup.sql` (private bucket `examelia-uncertain`, শুধু author)
- Import auto split: নিশ্চিত → database; অনিশ্চিত (`_uncertain`/`uncertain:true`/status uncertain-wrong-hidden-draft/`is_published:false`, অথবা ফাইলের নামে `uncertain`) → file storage chunk (`chunks/c<class>-<ascii-slug>-<hash>.json`, class+division+subject) + `manifest.json`
- পরিচালনা → ভুল/লুকানো: full filter, সংখ্যা manifest থেকে; তালিকার জন্য ক্লাস+বিষয় বাছো
- Edit: Draft save (Publish বন্ধ) = file-এই; Publish চালু+confirm = main bank database-এ, file থেকে সরে
- পুরনো database hidden প্রশ্নও একই তালিকায় থাকে (মুছে ফেলা হয়নি)
