# 🗺️ الدليل الهندسي الشامل: خريطة المشروع وهيكلية الملفات وآلية سير العمل
## تطبيق إدارة صيانة السيارات (My Cars) — الإصدار 1.0.1+3

---

## 📑 فهرس المحتويات
1. [المقدمة والمعمارية العامة (Architecture Overview)](#1-المقدمة-والمعمارية-العامة)
2. [المخطط الشجري لهيكل المجلدات والملفات (Project File Tree)](#2-المخطط-الشجري-لهيكل-المجلدات-والملفات)
3. [دليل وتفصيل وظائف الملفات (File-by-File Reference)](#3-دليل-وتفصيل-وظائف-الملفات)
4. [خريطة التنقل وتدفق الشاشات (Screen Navigation & User Flow)](#4-خريطة-التنقل-وتدفق-الشاشات)
5. [آلية سير العمل وتدفق البيانات وإدارة الحالة (Data & State Lifecycle Workflow)](#5-آلية-سير-العمل-وتدفق-البيانات-وإدارة-الحالة)
6. [مخطط قاعدة البيانات والعلاقات (Database Schema & ERD)](#6-مخطط-قاعدة-البيانات-والعلاقات)
7. [المنطق الرياضي والخدمات الحسابية (Business Logic Services)](#7-المنطق-الرياضي-والخدمات-الحسابية)
8. [محرك النسخ الاحتياطي الشامل والمزامنة التلقائية (Backup & Sync Engine)](#8-محرك-النسخ-الاحتياطي-الشامل-والمزامنة-التلقائية)
9. [معايير التجاوب وتجنب أخطاء الواجهات (Responsive UI & Overflow Prevention)](#9-معايير-التجاوب-وتجنب-أخطاء-الواجهات)
10. [دليل التطوير والتوسيع المستقبلي (Developer Extension Guide)](#10-دليل-التطوير-والتوسيع-المستقبلي)

---

## 1. المقدمة والمعمارية العامة

تم بناء تطبيق **My Cars** وفق أعلى المعايير الهندسية لتطبيقات الهواتف الذكية الموجهة للعمل **محلياً بالكامل (Offline-First)** دون الحاجة إلى اتصال بالإنترنت أو خوادم خارجية، مع ضمان أعلى سرعة استجابة وسرية بيانات المستخدم، وتجربة مستخدم فاخرة (UI/UX) تعتمد على أنماط التصميم الليلي العصري، الحواف المنحنية، والتحكم التفاعلي بالحالة.

### الركائز المعمارية والتقنية الأساسية:
- **معمارية الطبقات النظيفة الموجهة للميزات (Feature-First Clean Architecture)**:
  - فصل المسؤوليات بدقة إلى: طبقة العرض (`Presentation`)، منطق الأعمال والخدمات (`Domain`)، البيانات وقاعدة البيانات (`Data`)، والأساسيات المشتركة (`Core & Shared`).
- **إدارة الحالة التفاعلية (Reactive State Management)**:
  - استخدام حزمة **Riverpod** مع `NotifierProvider` و `AsyncNotifierProvider` و `FutureProvider` لتوفير تدفق بيانات آمن ومنيع ضد الأخطاء (Type-Safe & Reactive).
- **التخزين المحلي الآمن والموثوق (Local Persistence)**:
  - قاعدة بيانات علائقية متينة عبر **SQLite** (`sqflite`) تضم 6 جداول أساسية مع تفعيل القيود الصارمة (`Foreign Keys`) والحذف المتسلسل (`ON DELETE CASCADE`) وإدارة ترقيات الجداول (`Migrations`).
  - معالجة تزامن المعاملات الفورية عبر إجبار تفريغ ملفات الـ WAL (`PRAGMA wal_checkpoint(FULL)`).
- **الهوية البصرية واللغة (Visual Aesthetics & RTL)**:
  - دعم أصيل ومتكامل للاتجاه العربي من اليمين لليسار (`RTL: Right-to-Left`)، مع خط **Cairo** المختار بعناية، والتدرج الكحلي الداكن الفاخر (`#071B36` إلى `#133E78`)، والتصميم التجاوبي لمنع أي تداخلات أو فيض في الشاشات (`RenderFlex Overflows`).
- **التنقل الموحد ومكونات الواجهة القابلة لإعادة الاستخدام (Reusable Widgets System)**:
  - ترويسة علوية منحنية موحدة (`CustomCurvedHeader`) لكافة الشاشات.
  - شريط تنقل سفلي منحني ليلي (`AppBottomNavBar`) بزر رئيسية عائم ومؤشرات بصرية دقيقة يظل ثابتاً أثناء التنقل الداخلي.
  - قائمة جانبية مركزية وشاملة (`AppDrawer`) تتيح الانتقال الفوري لجميع الشاشات مع زر مخصص للعودة إلى الرئيسية.

---

## 2. المخطط الشجري لهيكل المجلدات والملفات

```text
my_cars/
├── android/                                # إعدادات ومنصة أندرويد
├── doce/                                   # المجلد التوثيقي الهندسي
│   ├── a.md                                # الوثيقة الهندسية ومتطلبات النظام الأساسية
│   └── project_structure_and_workflow.md   # هذا الملف (خريطة المشروع وسير العمل المحدثة v1.0.1+3)
├── images/                                 # أصول الصور والشعارات الثابتة
│   ├── active_car.jpg                      # صورة السيارة الافتراضية للبطاقة المتداخلة
│   ├── icon1.png                           # شعار التطبيق الأساسي (My Cars)
│   ├── icon2.png                           # الشعار البديل
│   ├── welcome_car.jpg                     # صور شاشات البداية والترحيب
│   ├── welcome_car.png
│   ├── welcome_car2.jpg
│   ├── welcome_car3.jpg
│   └── logos/                              # شعارات الشركات المصنعة (تويوتا، هيونداي، فورد...)
├── lib/                                    # الكود المصدري للتطبيق
│   ├── main.dart                           # نقطة انطلاق التطبيق وتهيئة SharedPreferences
│   ├── app/                                # إعدادات التطبيق العامة والتوجيه
│   │   ├── app.dart                        # ودجت MaterialApp وربط دورة حياة التطبيق (Auto-Backup)
│   │   ├── app_startup_screen.dart         # موجه البداية التلقائي (التحقق من Intro / User Profile)
│   │   ├── router.dart                     # سجل مسارات التطبيق والتنقل الشامل (AppRouter)
│   │   └── theme/                          # نظام التصميم البصري والألوان
│   │       ├── app_colors.dart             # الألوان الأساسية، الحالات، والتدرجات الكحلية
│   │       └── app_theme.dart              # سمات التطبيق والطباعة وخط Cairo العربي
│   ├── core/                               # الأدوات والوظائف المشتركة عبر النظام
│   │   ├── constants/                      # الثوابت العامة
│   │   │   ├── database_constants.dart     # أسماء الجداول والأعمدة وإصدار قاعدة البيانات
│   │   │   └── manufacturer_constants.dart # مصفوفة الشركات المصنعة وشعاراتها المعتمدة
│   │   ├── errors/                         # معالجة الأخطاء والإخفاقات
│   │   │   └── failures.dart               # أصناف الاستثناءات والإخفاقات
│   │   ├── utils/                          # أدوات معالجة عامة
│   │   │   ├── date_formatter.dart         # منسق التواريخ بالأرقام والتقويم الموحد
│   │   │   └── image_path_helper.dart      # مدير المسارات النسبية وحفظ الصور في app_media
│   │   └── validation/                     # التحقق من صحة المدخلات
│   │       └── input_validators.dart       # مدققات حقول الإدخال والعدادات
│   ├── data/                               # طبقة البيانات (SQLite & Repositories)
│   │   ├── database/                       # محرك وتأسيس قاعدة البيانات
│   │   │   ├── app_database.dart           # إنشاء وتهيئة وتحديث جداول SQLite الستة و checkpoints
│   │   │   ├── database_provider.dart      # موفر Riverpod لقاعدة البيانات
│   │   │   └── migrations/                 # ملفات الترقية الدورية للجداول
│   │   ├── models/                         # نماذج وهياكل البيانات (Entities)
│   │   │   ├── app_setting_model.dart      # نموذج إعدادات التطبيق
│   │   │   ├── maintenance_record_model.dart # نموذج سجلات الصيانة مع تقسيم التكاليف
│   │   │   ├── odometer_reading_model.dart # نموذج قراءات العداد
│   │   │   ├── user_profile_model.dart     # نموذج الملف الشخصي والصورة الشخصية
│   │   │   └── vehicle_model.dart          # نموذج بيانات السيارة والشركة والصورة
│   │   └── repositories/                   # مستودعات الاستعلام والحفظ
│   │       ├── backup_repository.dart      # محرك النسخ الاحتياطي ZIP الشامل وقاعدة البيانات
│   │       ├── documents_repository.dart   # إدارة وثائق السائق والسيارات
│   │       ├── maintenance_repository.dart # إدارة عمليات وسجلات الصيانة
│   │       ├── odometer_repository.dart    # إدارة قراءات العداد وتحديثاتها
│   │       ├── settings_repository.dart    # إدارة إعدادات التطبيق وتفضيلات المستخدم
│   │       └── vehicle_repository.dart     # إضافة وحذف وتعديل واسترجاع أسطول السيارات
│   ├── domain/                             # طبقة النطاق ومنطق الأعمال النقي
│   │   └── services/                       # الخدمات الرياضية والحسابية
│   │       ├── expense_calculation_service.dart # حساب مصروفات الصيانة وإحصاءاتها
│   │       └── oil_tracking_service.dart   # معادلات استهلاك وممشى وحالة زيت المحرك
│   ├── features/                           # وحدات وميزات التطبيق المستقلة (Features)
│   │   ├── backup/                         # ميزة النسخ الاحتياطي
│   │   │   └── presentation/screens/
│   │   │       └── backup_screen.dart      # شاشة تصدير واسترجاع النسخ الكاملة ومجلد MyCars_Backups
│   │   ├── dashboard/                      # لوحة التحكم المركزية (SCR-02)
│   │   │   ├── controllers/
│   │   │   │   └── bottom_nav_controller.dart # متحكم التبويب النشط في شريط التنقل
│   │   │   └── presentation/screens/
│   │   │       └── dashboard_screen.dart   # واجهة التحكم الحاوية لـ IndexedStack والشريط التجاوبي
│   │   ├── documents/                      # ميزة محفظة الوثائق الذكية
│   │   │   ├── data/models/
│   │   │   │   └── document_model.dart     # نموذج وثائق السائق والسيارة
│   │   │   └── presentation/
│   │   │       ├── controllers/
│   │   │       │   └── documents_controller.dart # موفر استرجاع وحفظ وحذف الوثائق
│   │   │       └── screens/
│   │   │           └── documents_wallet_screen.dart # شاشة محفظة الوثائق وإدارتها
│   │   ├── maintenance/                    # ميزة سجلات الصيانة
│   │   │   └── presentation/
│   │   │       ├── controllers/
│   │   │       │   └── maintenance_controller.dart # موفرات عمليات وإحصاءات الصيانة
│   │   │       └── screens/
│   │   │           ├── add_edit_maintenance_screen.dart # إضافة/تعديل صيانة مع كرت السيارة الاحترافي
│   │   │           ├── maintenance_details_screen.dart  # تفاصيل عملية الصيانة والفاتورة
│   │   │           └── maintenance_list_screen.dart     # سجل الصيانة المفلتر والمتحكم في التجاوب
│   │   ├── odometer/                       # ميزة متابعة العداد
│   │   │   └── presentation/
│   │   │       ├── controllers/
│   │   │       │   └── odometer_controller.dart    # موفرات قراءات العداد وحالة الممشى
│   │   │       └── screens/
│   │   │           └── odometer_update_screen.dart # شاشة إدخال وتصحيح قراءة العداد
│   │   ├── oil_tracking/                   # ميزة مراقبة حالة الزيت
│   │   │   └── presentation/screens/
│   │   │       └── oil_tracking_screen.dart        # مؤشر الزيت التفاعلي ومحدد السيارة
│   │   ├── onboarding/                     # ميزة التهيئة والتعريف بالمستخدم
│   │   │   └── presentation/
│   │   │       ├── controllers/
│   │   │       │   └── user_controller.dart        # موفر حالة الملف الشخصي وتحديثه
│   │   │       └── screens/
│   │   │           ├── app_intro_screen.dart       # الجولة الإرشادية للمستخدمين الجدد (3 شرائح + PageView)
│   │   │           ├── onboarding_screen.dart      # شاشة إدخال الاسم مع التوجيه الذكي ومحرك الاستعادة
│   │   │           └── welcome_screen.dart         # شاشة الترحيب التقديمية البديلة
│   │   ├── reports/                        # ميزة التقارير والرسوم البيانية
│   │   │   └── presentation/
│   │   │       ├── controllers/
│   │   │       │   └── reports_controller.dart     # موفر بيانات الفترات والرسوم البيانية
│   │   │       └── screens/
│   │   │           └── reports_screen.dart         # الرسوم البيانية وفلاتر الفترات
│   │   ├── settings/                       # ميزة الإعدادات العامة
│   │   │   └── presentation/
│   │   │       ├── controllers/
│   │   │       │   └── currency_controller.dart    # موفر العملة المعتمدة ورمزها
│   │   │       └── screens/
│   │   │           ├── profile_edit_screen.dart    # شاشة تعديل الاسم والصورة الشخصية
│   │   │           └── settings_screen.dart        # شاشة الإعدادات ونافذة العملة وبطاقة عن النظام التجاوبية
│   │   └── vehicles/                       # ميزة إدارة أسطول السيارات
│   │       └── presentation/
│   │           ├── controllers/
│   │           │   └── vehicle_controller.dart     # موفر قائمة السيارات والسيارة النشطة
│   │           └── screens/
│   │               ├── add_edit_vehicle_screen.dart# شاشة إضافة وتعديل سيارة مع قائمة منسدلة متجاوبة
│   │               ├── vehicle_details_screen.dart # شاشة تفاصيل السيارة
│   │               └── vehicles_list_screen.dart   # شاشة سياراتي مع الترويسة الموحدة
│   └── shared/                             # المكونات والودجات المشتركة وإعادة الاستخدام
│       └── widgets/
│           ├── app_bottom_nav_bar.dart     # شريط التنقل السفلي المنحني الليلي مع زر الرئيسية العائم
│           ├── app_drawer.dart             # القائمة الجانبية الشاملة الموحدة لكافة الشاشات
│           └── custom_curved_header.dart   # الترويسة العلوية الكحلية المنحنية مع زر القائمة وبدون زر رجوع
├── test/                                   # حزمة الاختبارات الآلية الشاملة (39 اختبار ناجح)
└── pubspec.yaml                            # تبعيات ومكتبات المشروع وإصداره الحالي
```

---

## 3. دليل وتفصيل وظائف الملفات

### 3.1 النواة والأدوات المشتركة (`lib/core/` و `lib/shared/`)
| الملف | الوظيفة الهندسية والتصميمية |
|---|---|
| `core/utils/image_path_helper.dart` | مدير مسارات وسائط التطبيق؛ يقوم بنسخ وتخزين كافة الصور المختارة (صور السيارات، الفواتير، الوثائق، الملف الشخصي) محلياً داخل مجلد `app_media` بصيغة مسارات نسبية لضمان تضمينها واستعادتها بسلاسة من الأرشيف المضغوط. |
| `core/constants/database_constants.dart` | مرجع أسماء ملف SQLite (`my_cars.db`)، الجداول الستة وأعمدتها، أنواع البيانات، ومفاتيح الإعدادات، مع دعم الترحيل التلقائي من (`car_care.db`). |
| `core/constants/manufacturer_constants.dart` | مصفوفة مرجعية للشركات المصنعة للسيارات مع أسمائها العربية والإنجليزية وروابط شعاراتها المعتمدة. |
| `core/utils/date_formatter.dart` | تنسيق التواريخ والتقويم بالأرقام بصيغة موحدة (`yyyy/MM/dd`). |
| `shared/widgets/custom_curved_header.dart` | ترويسة علوية كحلية منحنية؛ توفر تدرجاً ثلاثياً (`0xFF092042` إلى `0xFF133E78`)، حواف سفلية منحنية (`Radius.circular(30)`)، عنواناً أبيضاً بالوسط، وأيقونة القائمة الجانبية في اليمين، وإلغاء أزرار الرجوع في الشاشات الجذرية. |
| `shared/widgets/app_drawer.dart` | قائمة جانبية موحدة لكافة شاشات التطبيق؛ تعرض بيانات المستخدم والسيارة النشطة، وتوفر تنقلاً مباشراً لأقسام النظام مع زر أول مخصص للعودة للرئيسية (`resetToHome`). |
| `shared/widgets/app_bottom_nav_bar.dart` | شريط تنقل سفلي ذو تصميم ليلي منحني (S-Curve Notch) يحتضن الزر الأوسط العائم (الرئيسية)، ويدعم الترتيب العربي RTL للتبويبات الخمسة. |

### 3.2 طبقة البيانات (`lib/data/`)
| الملف | الوظيفة الهندسية |
|---|---|
| `data/database/app_database.dart` | مدير قاعدة البيانات المحلية SQLite؛ ينشئ ويدير الجداول الستة، ويفعل المفاتيح الخارجية (`PRAGMA foreign_keys = ON;`)، ويوفر دالة `checkpoint()` لإجبار تنفيذ `PRAGMA wal_checkpoint(FULL)` و `TRUNCATE` لضمان عدم ضياع أي بيانات على القرص. |
| `data/repositories/backup_repository.dart` | محرك النسخ الاحتياطي الشامل؛ يدعم إنشاء ملفات مضغوطة `.zip` تضم ملف قاعدة البيانات وكامل مجلد الصور `app_media` وملف الفهرس `manifest.json`، ويحفظها في مجلد المستندات `/storage/emulated/0/Documents/MyCars_Backups` مع تطبيق آلية الاحتفاظ بالنسخ التلقائية (Rolling Retention لأحدث 3 نسخ)، ويدعم الاستعادة الذكية لملفات `.zip` و `.db`. |
| `data/repositories/vehicle_repository.dart` | إدارة عمليات أسطول المركبات (إضافة، تعديل، حذف، واسترجاع) وتحديد السيارة النشطة. |
| `data/repositories/maintenance_repository.dart` | إدارة عمليات الصيانة وتصنيفها المالي وحساب التكاليف بالهللات. |
| `data/repositories/odometer_repository.dart` | تسجيل وتدقيق قراءات العداد ومنع التراجع غير المصحح. |
| `data/repositories/documents_repository.dart` | إدارة وحفظ واستعلام وثائق السائق والسيارات وتنبيهات انتهاء الصلاحية. |
| `data/repositories/settings_repository.dart` | إدارة تفضيلات المستخدم (العملة المعتمدة، معرف السيارة النشطة، الإشعارات). |

### 3.3 ميزات وشاشات التطبيق (`lib/features/`)
| الميزة / الشاشة | الوظيفة الهندسية والتفاعلية |
|---|---|
| `onboarding/app_intro_screen.dart` | شاشة الجولة التقديمية الأولى (`AppIntroScreen`)؛ تتكون من 3 صفحات منزلقة عبر `PageView` مع مؤشر نقاط تفاعلي (Dot Indicator)، وزر "التالي" الذي يتحول في الشريحة الأخيرة إلى "ابدأ الآن"، وتعيين `has_seen_intro: true` في التفضيلات لعدم تكرار الظهور. |
| `onboarding/onboarding_screen.dart` | شاشة إدخال الاسم لأول مرة؛ تتضمن خيار استعادة نسخة احتياطية مباشرة بنقرة واحدة عبر `FilePicker`، وتطبق **التوجيه الذكي**: إذا كانت قاعدة البيانات خالية من السيارات يتم توجيه المستخدم فوراً إلى شاشة إضافة سيارة (`AppRouter.addVehicle`)، وإذا كان يمتلك سيارات يتوجه إلى الرئيسية (`AppRouter.dashboard`). |
| `dashboard/dashboard_screen.dart` | لوحة التحكم المركزية والحاوية لـ `IndexedStack`؛ تعرض بطاقة السيارة النشطة، ومؤشر الزيت، وقراءة العداد، مع استخدام `MediaQuery` لحساب التناسب (`cardAspectRatio`) وتجنب الـ Overflows. |
| `vehicles/vehicles_list_screen.dart` | شاشة أسطول "سياراتي"؛ تستخدم `CustomCurvedHeader` مع زر إضافة سيارة `(+)`، وزر القائمة الجانبية، وشارات تحديد السيارة النشطة. |
| `vehicles/add_edit_vehicle_screen.dart` | إضافة وتعديل سيارة؛ تدعم رفع الصور، وتوفر قائمة منسدلة متجاوبة للشركات المصنعة داخل `Expanded` و `Flexible` لمنع التدفق الزائد في الشاشات الصغيرة. |
| `maintenance/maintenance_list_screen.dart` | سجل الصيانة المفلتر؛ يدمج التبويبات داخل الترويسة المنحنية، مع تغليف مبالغ التكلفة وتاريخ الفاتورة بـ `Flexible` و `FittedBox` لتجنب التداخل النصي. |
| `maintenance/add_edit_maintenance_screen.dart` | إضافة وتعديل صيانة؛ مزودة بكرت معلومات السيارة الاحترافي، محدد السيارة، ورفع صور الفواتير. |
| `documents/documents_wallet_screen.dart` | محفظة الوثائق الذكية؛ لإدارة رخص القيادة، استمارة السيارة، التأمين، والفحص الدوري، مع تنبيهات الصلاحية واقتراح أسماء السائقين التلقائي. |
| `reports/reports_screen.dart` | شاشة الرسوم البيانية التفاعلية للمصروفات والصيانات حسب الفئات والفترات الزمنية. |
| `settings/settings_screen.dart` | شاشة الإعدادات؛ تتضمن بطاقة "عن النظام" المتجاوبة بـ `Expanded` و `FittedBox`، ونافذة تغيير العملة المنبثقة المحمية من الـ Overflow، وروابط النسخ الاحتياطي. |
| `backup/backup_screen.dart` | إدارة النسخ الاحتياطي اليدوي؛ تصدير نسخة `.zip` شاملة إلى مجلد المستندات الخارجي، مشاركة النسخ، واستعادة البيانات من أي ملف `.zip` أو `.db`. |

---

## 4. خريطة التنقل وتدفق الشاشات

```mermaid
flowchart TD
    Start([تشغيل التطبيق main.dart]) --> Startup[AppStartupScreen]
    
    Startup -->|has_seen_intro == false| Intro[الجولة الإرشادية AppIntroScreen]
    Startup -->|has_seen_intro == true && no user profile| Onboarding[شاشة إدخال الاسم OnboardingScreen]
    Startup -->|has_seen_intro == true && user profile exists| Dashboard[لوحة التحكم DashboardScreen]
    
    Intro -->|النقر على ابدأ الآن| Onboarding
    
    Onboarding -->|خيار استعادة نسخة احتياطية| RestoreBackup[استعادة ملف ZIP أو DB وتوجيه فوري للرئيسية]
    Onboarding -->|حفظ الاسم بنجاح: فحص السيارات| CheckCars{هل توجد سيارات مسجلة؟}
    CheckCars -->|نعم: vehicles.isNotEmpty| Dashboard
    CheckCars -->|لا: vehicles.isEmpty| AddVehicleDirect[توجيه مباشر لشاشة إضافة سيارة AddEditVehicleScreen]
    
    AddVehicleDirect -->|إتمام إضافة السيارة بنجاح| Dashboard
    
    subgraph NavigationShell [قشرة التنقل الموحدة DashboardScreen]
        Dashboard -->|التبويب 2: الرئيسية| HomeTab[واجهة لوحة التحكم المركزية]
        Dashboard -->|التبويب 0: السيارات| VehiclesTab[قائمة سياراتي VehiclesListScreen]
        Dashboard -->|التبويب 1: الصيانة| MaintenanceTab[سجل الصيانة MaintenanceListScreen]
        Dashboard -->|التبويب 3: التقارير| ReportsTab[التقارير والإحصاءات ReportsScreen]
        Dashboard -->|التبويب 4: المزيد| SettingsTab[الإعدادات والمزيد SettingsScreen]
    end

    subgraph DrawerNavigation [القائمة الجانبية الموحدة AppDrawer]
        AppDrawer -->|الزر 1: الرئيسية| ResetHome[تفعيل التبويب 2 والعودة للجذر]
        AppDrawer -->|الزر 2: إدارة المركبات| VehiclesTab
        AppDrawer -->|الزر 3: سجل الصيانة| MaintenanceTab
        AppDrawer -->|الزر 4: محفظة الوثائق| DocumentsWallet[محفظة الوثائق DocumentsWalletScreen]
        AppDrawer -->|الزر 5: التقارير| ReportsTab
        AppDrawer -->|الزر 6: الإعدادات| SettingsTab
    end

    HomeTab -->|بطاقة محفظة الوثائق| DocumentsWallet
    HomeTab -->|بطاقة مستوى الزيت| OilTracking[مراقبة الزيت OilTrackingScreen]
    HomeTab -->|بطاقة الممشى| OdometerUpdate[تحديث العداد OdometerUpdateScreen]
    HomeTab -->|صورة المستخدم في الهيدر| ProfileEdit[تعديل الملف الشخصي ProfileEditScreen]
    
    VehiclesTab -->|زر + في الترويسة| AddVehicleDirect
    VehiclesTab -->|النقر على سيارة| VehicleDetails[تفاصيل السيارة VehicleDetailsScreen]
    
    MaintenanceTab -->|زر إضافة صيانة| AddMaintenance[إضافة صيانة AddEditMaintenanceScreen]
    MaintenanceTab -->|النقر على عملية| MaintenanceDetails[تفاصيل الصيانة MaintenanceDetailsScreen]
    
    SettingsTab -->|النسخ الاحتياطي| BackupScreen[شاشة النسخ الاحتياطي BackupScreen]
```

---

## 5. آلية سير العمل وتدفق البيانات وإدارة الحالة

### 5.1 مزامنة شريط التنقل والقائمة الجانبية (`BottomNavNotifier`)
- يتم التحكم في التبويب المعروض داخل `IndexedStack` عبر موفر مركزي وحيد:
  ```dart
  final bottomNavIndexProvider = NotifierProvider<BottomNavNotifier, int>(BottomNavNotifier.new);
  ```
- عند النقر على أي أيقونة في `AppBottomNavBar` أو الضغط على زر "الرئيسية" في `AppDrawer`، يتم استدعاء `setIndex(...)` أو `resetToHome()`.
- تستمع الشاشة الرئيسية `DashboardScreen` للموفر وتقوم بتحديث حالة `_currentIndex` فورياً مع تشغيل الأنيميشن الخاص بالأيقونة المحددة، مع الحفاظ على بقاء شريط التنقل معروضاً دائماً عند التنقل بين الأقسام الرئيسية.

### 5.2 منع تصادم الأزرار العائمة والـ Hero (`heroTag: null`)
- نظراً لأن `IndexedStack` يُبقي جميع الشاشات الجذرية مبنية داخل شجرة الويدجت في وقت واحد، فإن وجود أكثر من `FloatingActionButton` كان يتسبب في تصادم الـ Hero الافتراضي.
- تم حل هذه المشكلة معمارياً عبر تعيين `heroTag: null` على كافة الأزرار العائمة في الصفحات، مما أتاح سلاسة تامة وخلو كامل من الاستثناءات البرمجية.

### 5.3 التناغم التلقائي عند تغيير السيارة أو إضافة بيانات (Reactive Invalidation)
- عند اختيار سيارة نشطة جديدة من أي مكان في التطبيق:
  ```dart
  ref.read(activeVehicleProvider.notifier).setActiveVehicle(vehicle)
  ```
- يتم إبطال وإعادة بناء الحسابات التابعة تلقائياً:
  - `activeVehicleOilTrackingProvider` (إعادة حساب استهلاك ومتبقي الزيت للسيارة الجديدة).
  - `latestOdometerReadingProvider` (جلب آخر قراءة عداد مسجلة).
  - `vehicleMaintenanceRecordsProvider` (تحديث قائمة وسجلات الصيانة المعروضة).
  - `documentsProvider` (تحديث الوثائق المرتبطة بالمركبة المحددة).

---

## 6. مخطط قاعدة البيانات والعلاقات (Database Schema & ERD)

تعتمد قاعدة بيانات التطبيق على محرك SQLite (`my_cars.db`) بستة جداول رئيسية متوافقة مع الإصدار الخامس:

```mermaid
erDiagram
    user_profile {
        TEXT id PK "معرف المستخدم default_user"
        TEXT display_name "اسم المستخدم"
        TEXT profile_image_path "مسار الصورة الشخصية المحلية"
        TEXT created_at "تاريخ الإنشاء"
        TEXT updated_at "تاريخ التعديل"
    }

    vehicles {
        TEXT id PK "معرف السيارة الفريد veh_..."
        TEXT nickname "اسم السيارة / اللقب"
        TEXT manufacturer "الشركة المصنعة (تويوتا، هيونداي...)"
        TEXT model "الموديل أو الطراز"
        INTEGER year "سنة الصنع"
        TEXT plate_number "رقم اللوحة"
        INTEGER oil_interval_km "فترة تغيير الزيت (كم)"
        TEXT oil_type "نوع أو لزوجة الزيت"
        TEXT image_path "مسار صورة السيارة المحلية"
        TEXT notes "ملاحظات إضافية"
        TEXT created_at "تاريخ الإضافة"
        TEXT updated_at "تاريخ آخر تحديث"
    }

    odometer_readings {
        TEXT id PK "معرف القراءة odo_..."
        TEXT vehicle_id FK "معرف السيارة التابعة لها"
        INTEGER reading_km "قراءة العداد بالكيلومتر"
        TEXT reading_date "تاريخ تسجيل القراءة"
        TEXT recorded_at "تاريخ التدوين الفعلي"
        TEXT notes "ملاحظات"
        TEXT correction_of_id "معرف القراءة المصححة إن وجدت"
    }

    maintenance_records {
        TEXT id PK "معرف عملية الصيانة maint_..."
        TEXT vehicle_id FK "معرف السيارة التابعة لها"
        TEXT category "فئة الصيانة (زيت، فلاتر، فرامل...)"
        TEXT title "عنوان الصيانة"
        TEXT description "وصف تفصيلي"
        TEXT service_date "تاريخ تنفيذ الصيانة"
        INTEGER odometer_km "قراءة العداد وقت الصيانة"
        INTEGER parts_cost_minor "تكلفة القطع بالهللات"
        INTEGER labor_cost_minor "أجرة الفني بالهللات"
        INTEGER total_cost_minor "الإجمالي بالهللات"
        TEXT currency_code "رمز العملة SAR"
        TEXT workshop_name "مركز الصيانة أو الورشة"
        TEXT oil_type "نوع الزيت المستخدم"
        INTEGER next_oil_interval_km "فترة الزيت الجديدة"
        TEXT invoice_image_path "مسار صورة الفاتورة"
        TEXT notes "ملاحظات"
        TEXT created_at "تاريخ الإضافة"
        TEXT updated_at "تاريخ التعديل"
    }

    documents {
        TEXT id PK "معرف الوثيقة doc_..."
        TEXT vehicle_id FK "معرف السيارة (اختياري للوثائق الخاصة بالمركبة)"
        TEXT document_type "نوع الوثيقة (رخصة، استمارة، تأمين، فحص)"
        TEXT custom_title "عنوان مخصص للوثيقة"
        TEXT driver_name "اسم السائق أو صاحب الوثيقة"
        TEXT issue_date "تاريخ الإصدار"
        TEXT expiry_date "تاريخ انتهاء الصلاحية"
        TEXT image_path "مسار صورة الوثيقة"
        TEXT issuer "الجهة المصدرة"
        TEXT metadata "بيانات وصفية إضافية JSON"
        TEXT created_at "تاريخ الإضافة"
        TEXT updated_at "تاريخ التحديث"
    }

    app_settings {
        TEXT setting_key PK "مفتاح الإعداد (العملة، المسافة...)"
        TEXT setting_value "قيمة الإعداد"
        TEXT updated_at "تاريخ التحديث"
    }

    vehicles ||--o{ odometer_readings : "يمتلك قراءات عداد (CASCADE)"
    vehicles ||--o{ maintenance_records : "يمتلك سجلات صيانة دورية (CASCADE)"
    vehicles ||--o{ documents : "يمتلك وثائق مركبة مرتبطة (اختياري)"
```

---

## 7. المنطق الرياضي والخدمات الحسابية

### معادلات متابعة زيت المحرك (`OilTrackingService`)
تُطبق الخدمة القواعد الحسابية بدقة متناهية وفقاً للقسم 8 من الوثيقة الهندسية:

$$\text{المسافة المقطوعة (D)} = \text{العداد الحالي} - \text{العداد وقت التغيير}$$

$$\text{العداد المستهدف (T)} = \text{العداد وقت التغيير} + \text{فترة الزيت}$$

$$\text{المسافة المتبقية (R)} = \text{العداد المستهدف} - \text{العداد الحالي}$$

$$\text{نسبة الاستهلاك (P)} = \left(\frac{\text{المسافة المقطوعة}}{\text{فترة الزيت}}\right) \times 100$$

#### الحالات الناتجة:
- **جيد (`good`)**: إذا كانت $R > 0$ ونسبة الاستهلاك $P < 80\%$ (أيقونة خضراء مطمئنة).
- **اقترب الموعد (`nearDue`)**: إذا كانت $R > 0$ ونسبة الاستهلاك $P \ge 80\%$ (لون تحذيري برتقالي).
- **حان موعد التغيير (`due`)**: إذا كانت $R = 0$ تماماً (لون أحمر تنبيهي).
- **متجاوز الموعد (`overdue`)**: إذا كانت $R < 0$ وتكون المسافة المتجاوزة مساوية لـ $-R$ (لون أحمر حرج مع وميض).
- **بيانات غير كافية (`insufficientData`)**: إذا كانت السيارة مضافة حديثاً دون تسجيل عملية صيانة زيت سابقة.

---

## 8. محرك النسخ الاحتياطي الشامل والمزامنة التلقائية

### 8.1 هيكل حزمة النسخ الاحتياطي المضغوطة (.zip)
لضمان عدم فقدان أي صور أو بيانات عند استعادة النسخة الاحتياطية على جهاز آخر، ينتج المحرك ملف ZIP يحتوي على:
1. `my_cars.db`: ملف قاعدة بيانات SQLite الفعلي شاملاً كافة الجداول والعلاقات.
2. `app_media/`: مجلد يحتوي على كافة الصور المرفقة بالتطبيق (صور السيارات، فواتير الصيانة، صور الوثائق، وصورة الملف الشخصي).
3. `manifest.json`: ملف وصفي يحتوي على اسم التطبيق، إصدار قاعدة البيانات، وقت التصدير، وعدد الصور.

### 8.2 مسار الحفظ وتسمية الملفات
- **المجلد المستهدف**: يُحفظ الأرشيف في مجلد المستندات بالنظام `/storage/emulated/0/Documents/MyCars_Backups` لتمكين المستخدم من الوصول إليه ونقله بسهولة، مع وجود مجلد بديل تلقائي في حال تعذر الوصول المباشر.
- **تسمية النسخ اليدوية**: `backup_manual_yyyyMMdd_HHmm.zip`.
- **تسمية النسخ التلقائية**: `backup_yyyyMMdd_HHmm.zip`.

### 8.3 سياسة الاحتفاظ بالنسخ (Rolling Retention Policy)
- يقوم المحرك تلقائياً بفحص مجلد النسخ بعد كل عملية نسخ تلقائي، ويحتفظ بأحدث **3 نسخ تلقائية فقط** مع حذف الأقدم منها لتوفير مساحة التخزين على الجهاز.
- النسخ اليدوية (`manual`) **محمية دائماً** ولا يتم حذفها أبداً عبر آلية التدوير التلقائي.

### 8.4 حماية تكامل البيانات ومنع النسخ الفارغ (WAL Checkpoint)
نظراً لأن نظام SQLite يستخدم نمط Write-Ahead Logging (WAL)، فقد تبقى بعض المعاملات الأخيرة مسجلة في ملفات مؤقتة (`.db-wal` و `.db-shm`). لحل هذه المشكلة وضمان عدم استعادة ملفات فارغة:
1. يتم استدعاء أوامر تفريغ الـ WAL إجبارياً قبل البدء بالنسخ أو الضغط:
   ```dart
   await db.execute('PRAGMA wal_checkpoint(FULL);');
   await db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
   ```
2. في دورة حياة التطبيق (`AppLifecycleState.paused` أو `inactive`) داخل `app.dart`، يتم تنفيذ الـ checkpoint ثم استدعاء النسخ التلقائي بأمان مع فاصل زمني (Debounce) لمنع التكرار غير الضروري.

---

## 9. معايير التجاوب وتجنب أخطاء الواجهات (Responsive UI)

لضمان عمل التطبيق بسلاسة تامة عبر جميع الأجهزة وشاشات الهواتف دون حدوث أخطاء `RenderFlex Overflows`:
1. **استخدام `FittedBox` مع `BoxFit.scaleDown`**:
   - تم تطبيقه في بطاقة "عن النظام" وبطاقات التكلفة الإجمالية في سجل الصيانة لضمان تصغير حجم الخط تلقائياً عند ضيق المساحة.
2. **النسب الديناميكية في الشبكات (`childAspectRatio`)**:
   - في لوحة التحكم (`dashboard_screen.dart`)، يتم احتساب أبعاد بطاقات العداد والزيت والصيانة نسبياً باستخدام `MediaQuery` ومقياس الخط (`textScaler`) بدلاً من الارتفاعات الثابتة.
3. **التغليف بـ `Expanded` و `Flexible`**:
   - تغليف عناصر القوائم المنسدلة للشركات المصنعة في شاشة إضافة/تعديل سيارة بـ `Expanded` مع تفعيل `TextOverflow.ellipsis`.
   - تغليف النصوص في نافذة اختيار العملة المنبثقة لمنع التجاوز الأفقي.

---

## 10. دليل التطوير والتوسيع المستقبلي

1. **إضافة ميزة جديدة (New Feature)**:
   - أنشئ مجلداً جديداً داخل `lib/features/<اسم_الميزة>/`.
   - قم بتقسيمه إلى `presentation/controllers` و `presentation/screens`.
   - سجّل المسار الجديد في `lib/app/router.dart`.
2. **استخدام الترويسة الموحدة والقائمة الجانبية**:
   - استخدم دائماً `CustomCurvedHeader(title: 'اسم_الشاشة')` للحفاظ على الهوية البصرية وتوسيط العنوان.
   - أضف `drawer: const AppDrawer()` في الـ `Scaffold` لتمكين القائمة الجانبية.
3. **معايير الأزرار العائمة**:
   - عند إضافة أي `FloatingActionButton`، احرص دائماً على تمرير `heroTag: null` لمنع تصادم الـ Hero في الـ `IndexedStack`.
4. **الفحص والاختبارات الدورية**:
   - التحقق من خلو الكود من التحذيرات والأخطاء:
     ```bash
     flutter analyze --no-fatal-infos
     ```
   - تشغيل حزمة الاختبارات الآلية (39 اختباراً):
     ```bash
     flutter test
     ```

---
> ✍️ **تم تحديث هذا الدليل الهندسي بالكامل ليكون المرجع الفني الشامل والموثوق لتطبيق My Cars (الإصدار 1.0.1+3).**
