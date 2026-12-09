# يوفيا شات - تطبيق الأندرويد

تطبيق مسنجر أصلي (Flutter/Dart) لـ يوفيا شات، بيشتغل على نفس السيرفر ونفس الحسابات بتاعة نسخة الويب
(`https://yoviachat.vercel.app`). الواجهة مبنية من الصفر بـ Flutter، مش غلاف حوالين الويب.

## اللي موجود دلوقتي

- تسجيل دخول وإنشاء حساب بنفس حسابات يوفيا (رقم أو اسم مستخدم + باسورد)، مع أكواد الاسترجاع عند التسجيل.
- قائمة المحادثات: صورة/حرف، آخر رسالة، الوقت، عدد غير المقروء، كتم، أرشفة.
- شاشة المحادثة: فقاعات، رد على رسالة، صور، علامات التسليم والقراءة، فواصل أيام.
- تحديث شبه لحظي بنفس أسلوب الويب (سحب كل 3 ثواني وهو مفتوح، وبيتوقف لما التطبيق في الخلفية).
- كاش محلي (SQLite): تفتح المحادثات وتقرا الرسايل من غير نت.
- طابور إرسال (outbox): تكتب وتبعت وأنت أوفلاين، والرسالة تطلع لوحدها أول ما النت يرجع.
- إشعارات محلية لما رسالة توصل والتطبيق مفتوح ومش جوه المحادثة.
- واجهة عربية RTL بالكامل، ثيم يوفيا الداكن (#0d0e12 + الذهبي #c9a14a)، خط IBM Plex Sans Arabic، وأيقونة التطبيق بهوية يوفيا.

## اللي لسه

- إشعارات push حقيقية والتطبيق مقفول: محتاجة مشروع Firebase مجاني (google-services.json) مربوط بنفس الحساب، وبعدها إرسال من السيرفر.
- مكالمات صوت/فيديو (السيرفر فيه إشارات المكالمات بالفعل، التطبيق لسه مش واصلها).
- الحالات (status)، الملصقات، GIF، إنشاء جروبات من التطبيق.
- توقيع نسخة المتجر (keystore) وحساب Google Play.

## البنية

```
lib/
  main.dart                 نقطة البداية
  app.dart                  MaterialApp + RTL + بوابة الدخول
  core/api.dart             عميل الـ PHP API (نفس نقاط النهاية اللي الويب بيستخدمها)
  core/models.dart          User / ChatItem / Message / Peer
  core/store.dart           SharedPreferences للجلسة + SQLite للكاش والـ outbox
  core/app_state.dart       الحالة الواحدة: جلسة، محادثات، رسايل، سحب دوري، طابور
  core/notify.dart          إشعارات محلية
  ui/                       الشاشات (دخول، محادثات، محادثة، إضافة، إعدادات) + الثيم
```

## نقاط النهاية المستخدمة

`POST /api/auth/login`, `POST /api/auth/register`, `GET /api/me`, `PATCH /api/me`,
`GET /api/chats`, `GET /api/chats/{id}/messages`, `POST /api/chats/{id}/messages`,
`POST /api/chats/{id}/images`, `POST /api/chats/{id}/read`, `POST /api/chats/direct`,
`GET /api/users?q=`, `POST /api/chats/{id}/mute`, `POST /api/chats/{id}/archive`.

## البناء

البناء على GitHub Actions (ملف `.github/workflows/android.yml`): كل push على `main` بيطلع APK
ويرفعه على release اسمه `apk-latest`.

محليًا:

```bash
flutter pub get
flutter build apk --release
```

النسخة الحالية موقّعة بمفاتيح الـ debug عشان تتجرب على الموبايل. النشر على Google Play محتاج keystore خاص.
