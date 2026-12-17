# حارس الصغار / Muskids Guard

<div dir="rtl">

**حارس الصغار** تطبيق مفتوح المصدر يساعد العائلات على إدارة وقت استخدام الشاشة وإدارة التطبيقات على أجهزة الأطفال. يدعم التطبيق أجهزة Android وWindows والمنصة الإلكترونية، ويتيح التحكم المحلي والتحكم عن بُعد من خلال Firebase.


</div>

**Muskids Guard** is an open-source family screen-time and app-management application for Android, Windows, and the web. It supports both local device controls and remote synchronization through Firebase.

---

## العربية

### نبذة

يقوم التطبيق بفصل الأدوار بين الجهازين:

- **جهاز الطفل:** يعرض إشعار الحظر عند انتهاء الوقت ويمنع التطبيقات المختارة حسب وضع الحماية.
- **جهاز ولي الأمر:** يضيف الوقت، يقفل الجهاز فورًا، ويختار التطبيقات المسموح بها أو المحظورة.
- **لوحة الويب:** تتيح فتح الحساب والوصول إلى التحكم عن بُعد من المتصفح.

### المميزات

- إضافة 15 أو 30 أو 60 دقيقة إلى وقت الاستخدام.
- قفل الجهاز فورًا أو تشغيل قفل كامل الشاشة على Windows.
- وضع القائمة السوداء لحظر تطبيقات محددة.
- وضع القائمة البيضاء للسماح بتطبيقات محددة فقط.
- قفل التطبيقات والتنقل بعد انتهاء الوقت باستخدام خدمة الوصول على Android.
- إيقاف الحماية مؤقتًا لمدة خمس دقائق عند الحاجة.
- مزامنة إعدادات الحماية عن بُعد عبر Firebase Authentication وCloud Firestore.
- واجهة عربية مبنية بـ Flutter.

### المنصات

| المنصة | الحالة |
|---|---|
| Android | مدعومة، وتتطلب تفعيل خدمة Accessibility يدويًا |
| Windows | مدعومة، مع وضع نافذة كاملة ومنع الإغلاق أثناء القفل |
| Web | مدعومة كلوحة تحكم |

### المتطلبات

- مشروع Firebase نشط.
- تفعيل Firebase Authentication بطريق **Email/Password**.
- تفعيل Cloud Firestore.
- مفاتيح إعداد مشروع Firebase:
  - Firebase Web API Key
  - Firebase Project ID

### إعداد Firebase

أنشئ مشروعًا في [Firebase Console](https://console.firebase.google.com/) وأعد تفعيل الخدمات التالية:

1. افتح **Authentication → Sign-in method** وفعل **Email/Password**.
2. افتح **Firestore Database** وأنشئ قاعدة بيانات.
3. افتح إعدادات مشروع Firebase واحصل على:
   - Web API Key
   - Project ID
4. استخدم Firebase Rules الموجودة في [`firestore.rules`](firestore.rules) للسماح لكل مستخدم بالقراءة والكتابة على مستنده الخاص فقط.

ويجب أن يحتوي حساب المستخدم على المستند التالي داخل Firestore:

```text
users/{uid}
```

يقوم التطبيق بقراءة وكتابة الحقول التالية:

| الحقل | النوع | الغرض |
|---|---|---|
| `until` | integer timestamp | وقت انتهاء القفل بالمللي ثانية |
| `mode` | string | `allow` أو `block` |
| `apps` | string | أسماء حزم التطبيقات مفصول بينها بفواصل |
| `installed` | string | قائمة التطبيقات المثبتة |

### إعداد GitHub Actions

لا يلزم تخزين مفتاح Firebase كـ Secret سري، لأن مفاتيح Firebase للويب ليست بيانات اعتماد سرية قابلة للاستخدام كخدمة. أضف القيم التالية كـ **Repository variables**:

1. افتح **Settings → Secrets and variables → Actions → Variables**.
2. أضف المتغيرين:

| اسم المتغير | القيمة |
|---|---|
| `FIREBASE_API_KEY` | Firebase Web API Key |
| `FIREBASE_PROJECT_ID` | Firebase Project ID |

يقوم سير العمل بضخ القيم عند البناء باستخدام `--dart-define`:

```text
--dart-define=API_KEY=<FIREBASE_API_KEY>
--dart-define=PROJECT_ID=<FIREBASE_PROJECT_ID>
```

عند عمل Push إلى فرع `main`، ينشئ سير العمل `Build and Release` الإصدارات التالية:

- ملف APK للأندرويد.
- ملف ZIP لنظام Windows.
- نسخة ويب منشورة على GitHub Pages.
- إصدار Release على GitHub.

### التشغيل المحلي

```bash
git clone https://github.com/cooolv/Muskids-Guard.git
cd Muskids-Guard
flutter pub get
flutter run \
  --dart-define=API_KEY=YOUR_FIREBASE_API_KEY \
  --dart-define=PROJECT_ID=YOUR_FIREBASE_PROJECT_ID
```

لا تستخدم القيم الحقيقية في المصدر أو في الملفات المنشورة عن طريق الخطأ.

### أذونات Android

يحتاج التطبيق إلى إذن خدمة Accessibility:

```xml
android.permission.INTERNET
android.permission.BIND_ACCESSIBILITY_SERVICE
```

يطلب الإذن عن طريق زر **تفعيل الحماية** ويعرض الإعدادات الرسمية لنظام Android. يجب على ولي الأمر مراجعة الإذن والموافقة عليه يدويًا.

> ⚠️ التطبيق ليس بديلًا لآلية رقابة الوالدين الرسمية أو لأدوات الحماية على مستوى النظام. قد تختلف فعاليته حسب إصدار Android وإعدادات الشركة المصنعة أو إدارة الجهاز.

---

## English

### Overview

Muskids Guard separates roles between devices:

- **Child device:** displays a lock overlay after the allowed time ends and blocks configured applications.
- **Parent device:** adds usage time, locks the device immediately, and manages allowed or blocked apps.
- **Web dashboard:** signs in to Firebase and supports remote control from a browser.

### Features

- Add 15, 30, or 60 minutes to the permitted usage time.
- Lock a device immediately.
- Enable full-screen, prevent-close behavior on Windows.
- Block selected apps or allow only selected apps.
- Use Android AccessibilityService to enforce app and navigation restrictions.
- Temporarily pause protection for five minutes.
- Synchronize settings remotely with Firebase Authentication and Cloud Firestore.
- Arabic user interface built with Flutter.

### Supported Platforms

| Platform | Support |
|---|---|
| Android | Supported; requires manually enabling the Accessibility service |
| Windows | Supported; includes fullscreen locking and prevent-close behavior |
| Web | Supported as a parent dashboard |

### Requirements

- An active Firebase project.
- Firebase Authentication with **Email/Password** enabled.
- Cloud Firestore enabled.
- Firebase project values:
  - Firebase Web API Key
  - Firebase Project ID

### Firebase Setup

Create a project in [Firebase Console](https://console.firebase.google.com/) and enable:

1. **Authentication → Sign-in method → Email/Password**.
2. **Firestore Database**.
3. Copy the Web API Key and Project ID from Project Settings.
4. Apply [`firestore.rules`](firestore.rules) so that a user can read and write only their own document.

The app uses this Firestore document:

```text
users/{uid}
```

Fields used by the application:

| Field | Type | Purpose |
|---|---|---|
| `until` | integer timestamp | Lock deadline in milliseconds |
| `mode` | string | `allow` or `block` |
| `apps` | string | Comma-separated Android package names |
| `installed` | string | Detected installed apps |

### GitHub Actions Configuration

Configure repository variables, not service secrets:

1. Open **Settings → Secrets and variables → Actions → Variables**.
2. Add:

| Variable name | Value |
|---|---|
| `FIREBASE_API_KEY` | Firebase Web API Key |
| `FIREBASE_PROJECT_ID` | Firebase Project ID |

The workflow injects both values through `--dart-define`:

```text
--dart-define=API_KEY=<FIREBASE_API_KEY>
--dart-define=PROJECT_ID=<FIREBASE_PROJECT_ID>
```

A push to `main` runs the **Build and Release** workflow to create:

- An Android APK.
- A Windows ZIP package.
- A web build deployed to GitHub Pages.
- A GitHub Release.

### Local Development

```bash
git clone https://github.com/cooolv/Muskids-Guard.git
cd Muskids-Guard
flutter pub get
flutter run \
  --dart-define=API_KEY=YOUR_FIREBASE_API_KEY \
  --dart-define=PROJECT_ID=YOUR_FIREBASE_PROJECT_ID
```

Do not commit real configuration values to source control.

### Android Permissions

The app requests the following capabilities:

```xml
android.permission.INTERNET
android.permission.BIND_ACCESSIBILITY_SERVICE
```

The **Enable Protection** button opens Android's official Accessibility settings. The parent or device owner must grant the permission manually.

> ⚠️ This project is not a replacement for official parental-control or enterprise device-management systems. Behavior can vary across Android versions, device manufacturers, and device-management policies.

### Security and Privacy

- Firebase Security Rules restrict access to the authenticated user's own document.
- The app stores configuration and login state locally with `SharedPreferences`.
- Firebase API keys and project IDs are application identifiers, not administrator credentials.
- Review Firebase Authentication providers and Firestore rules before publishing.
- Restrict registration or add additional security checks if the app is intended for a closed family group.

---

## التثبيت والتنزيل / Installation

التنزيلات الرسمية متاحة من صفحة [GitHub Releases](https://github.com/cooolv/Muskids-Guard/releases).

Official builds are available on [GitHub Releases](https://github.com/cooolv/Muskids-Guard/releases).

1. Android: نزّل ملف `KidsGuard.apk` وثبّته بعد تفعيل مصدر غير معروف لهذا الملف عند الحاجة.
2. Windows: نزّل ملف `KidsGuard-Windows.zip` وفك الضغط وشغّل البرنامج.
3. Web: استخدم إصدار GitHub Pages المنشور من سير العمل.

1. Android: download `KidsGuard.apk` and install it after allowing installation from the selected source.
2. Windows: download `KidsGuard-Windows.zip`, extract it, and run the application.
3. Web: use the GitHub Pages deployment created by the workflow.

## التقنية / Technology

- Flutter and Dart
- Firebase Authentication
- Cloud Firestore
- Android Accessibility APIs
- GitHub Actions
- GitHub Pages

## المساهمة / Contributing

المساهمات مرحب بها. يرجى فتح Issue لمناقشة ميزة أو مشكلة كبيرة قبل إرسال Pull Request، وإرفاق خطوات إعادة الإنتاج والتغييرات ذات الصلة.

Contributions are welcome. Open an issue to discuss a substantial feature or bug before submitting a pull request, and include reproduction steps and relevant test coverage.

## الترخيص / License

أضف ملف License مناسبًا قبل نشر التطبيق تجاريًا أو مشاركته علنًا.

Add an appropriate license file before publishing or distributing the app commercially or publicly.
