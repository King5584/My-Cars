# 🗺️ الدليل الهندسي الشامل: خريطة المشروع وهيكلية الملفات وآلية سير العمل
## تطبيق إدارة صيانة السيارات (My Cars) — الإصدار 1.0.1+4

> آخر تحديث: 2026-12-23

---

## 📑 فهرس المحتويات
1. [المقدمة والمعمارية العامة](#1-المقدمة-والمعمارية-العامة)
2. [المخطط الشجري لهيكل المجلدات والملفات](#2-المخطط-الشجري-لهيكل-المجلدات-والملفات)
3. [دليل وتفصيل وظائف الملفات](#3-دليل-وتفصيل-وظائف-الملفات)
4. [خريطة التنقل وتدفق الشاشات](#4-خريطة-التنقل-وتدفق-الشاشات)
5. [آلية سير العمل وتدفق البيانات وإدارة الحالة](#5-آلية-سير-العمل-وتدفق-البيانات-وإدارة-الحالة)
6. [مخطط قاعدة البيانات والعلاقات (v10)](#6-مخطط-قاعدة-البيانات-والعلاقات)
7. [نظام الصيانة متعددة الأعمال والصور المتعددة](#7-نظام-الصيانة-متعددة-الأعمال-والصور-المتعددة)
8. [نظام الإشعارات والتنبيهات المتقدم](#8-نظام-الإشعارات-والتنبيهات-المتقدم)
9. [نظام تصحيح قراءة العداد السابقة](#9-نظام-تصحيح-قراءة-العداد-السابقة)
10. [المنطق الرياضي لتتبع زيت المحرك](#10-المنطق-الرياضي-لتتبع-زيت-المحرك)
11. [محرك النسخ الاحتياطي الشامل والمزامنة التلقائية](#11-محرك-النسخ-الاحتياطي-الشامل-والمزامنة-التلقائية)
12. [معايير التجاوب والاختبارات والحالة المعروفة](#12-معايير-التجاوب-والاختبارات-والحالة-المعروفة)

---

## 1. المقدمة والمعمارية العامة

تم بناء تطبيق **My Cars** للعمل **محلياً بالكامل (Offline-First)** دون الحاجة إلى اتصال بالإنترنت أو خوادم خارجية، مع دعم كامل للغة العربية واتجاه RTL وخط **Cairo** المحلي.

### الركائز المعمارية والتقنية الأساسية:
- **Feature-First Clean Architecture**: فصل المسؤوليات إلى `app/`، `core/`، `data/`، `domain/`، `features/`، و`shared/`.
- **إدارة الحالة**: حزمة **Riverpod** (`^3.4.3`) عبر `NotifierProvider` و`AsyncNotifierProvider` و`FutureProvider`.
- **التخزين المحلي**: قاعدة بيانات **SQLite** (`sqflite ^2.4.4+1`) باسم `my_cars.db` وإصدار **`10`** تضم **9 جداول** مع تفعيل القيود (`PRAGMA foreign_keys = ON;`)، الحذف المتسلسل (`ON DELETE CASCADE`)، والترقيات التصاعدية الآمنة (`_ensureSchemaUpToDate`).
- **الإشعارات المحلية**: `flutter_local_notifications ^18.0.1` و`timezone ^0.10.0`.
- **الرسوم البيانية**: `fl_chart ^1.2.0`.
- **الوسائط والملفات**: `image_picker`, `file_picker`, `path_provider`, `archive`, `share_plus`, `shared_preferences`.

---

## 2. المخطط الشجري لهيكل المجلدات والملفات

```text
my_cars/
├── android/                                    # إعدادات ومنصة أندرويد (POST_NOTIFICATIONS + مستقبلات إعادة التشغيل)
├── doce/                                       # المجلد التوثيقي الهندسي
│   ├── a.md                                    # الوثيقة الهندسية ومتطلبات النظام الأساسية
│   └── project_structure_and_workflow.md       # هذا الدليل المحدث (v1.0.1+4 / DB v10)
├── images/                                     # أصول الصور والشعارات الثابتة
├── lib/
│   ├── main.dart                               # نقطة انطلاق التطبيق وتهيئة SharedPreferences والإشعارات
│   ├── app/
│   │   ├── app.dart                            # MaterialApp، دورة حياة التطبيق (Auto-Backup & Notification Sync)
│   │   ├── app_startup_screen.dart             # موجه البداية التلقائي
│   │   ├── router.dart                         # سجل المسارات والتنقل (AppRouter + navigatorKey)
│   │   └── theme/
│   │       ├── app_colors.dart                 # الألوان الأساسية والتدرجات الكحلية
│   │       └── app_theme.dart                  # السمة العامة وخط Cairo العربي
│   ├── core/
│   │   ├── constants/
│   │   │   ├── car_care_tips.dart              # 52 نصيحة أسبوعية للعناية بالسيارة
│   │   │   ├── currency_constants.dart         # ثوابت العملات (SAR, YER)
│   │   │   ├── database_constants.dart         # أسماء الجداول والأعمدة (DB v10)
│   │   │   ├── maintenance_categories.dart     # المرجع الموحد لتصنيفات الصيانة
│   │   │   └── manufacturer_constants.dart     # الشركات المصنعة وشعاراتها
│   │   ├── errors/
│   │   │   └── failures.dart
│   │   ├── services/
│   │   │   └── notification_service.dart       # محرك الإشعارات المحلية والجدولة والقنوات
│   │   ├── utils/
│   │   │   ├── date_formatter.dart             # منسق التواريخ الموحد
│   │   │   └── image_path_helper.dart          # مدير المسارات النسبية داخل app_media
│   │   └── validation/
│   │       └── input_validators.dart
│   ├── data/
│   │   ├── database/
│   │   │   ├── app_database.dart               # إدارة SQLite والترحيلات الآمنة حتى v10
│   │   │   ├── database_provider.dart          # موفر Riverpod لقاعدة البيانات
│   │   │   └── migrations/
│   │   ├── models/
│   │   │   ├── app_notification_model.dart     # نموذج سجل الإشعارات
│   │   │   ├── app_setting_model.dart          # نموذج الإعدادات
│   │   │   ├── document_model.dart             # نموذج الوثائق
│   │   │   ├── maintenance_image_model.dart    # نموذج صور الفواتير المتعددة
│   │   │   ├── maintenance_item_model.dart     # نموذج أعمال الصيانة الفرعية
│   │   │   ├── maintenance_record_model.dart   # نموذج زيارة الصيانة الرئيسية
│   │   │   ├── odometer_reading_model.dart     # نموذج قراءة العداد
│   │   │   ├── user_profile_model.dart         # نموذج الملف الشخصي
│   │   │   └── vehicle_model.dart              # نموذج السيارة
│   │   └── repositories/
│   │       ├── backup_repository.dart          # محرك النسخ الاحتياطي ZIP/DB والاستعادة
│   │       ├── document_repository.dart        # مستودع وثائق (مساعد/قديم)
│   │       ├── documents_repository.dart       # مستودع الوثائق الأساسي
│   │       ├── maintenance_repository.dart     # مستودع الصيانة والأعمال الفرعية والصور
│   │       ├── notifications_repository.dart   # مستودع سجل الإشعارات ومنع التكرار
│   │       ├── odometer_repository.dart        # مستودع العداد والتصحيحات وتاريخ الزيت
│   │       ├── settings_repository.dart        # مستودع إعدادات التطبيق
│   │       └── vehicle_repository.dart         # مستودع إدارة السيارات
│   ├── domain/
│   │   ├── services/
│   │   │   ├── expense_calculation_service.dart # حسابات التكاليف بالوحدات الصغرى (minor units)
│   │   │   └── oil_tracking_service.dart       # معادلات ممشى واستهلاك وتذكيرات زيت المحرك
│   │   └── validators/
│   ├── features/
│   │   ├── backup/presentation/screens/backup_screen.dart
│   │   ├── dashboard/presentation/
│   │   │   ├── controllers/bottom_nav_controller.dart
│   │   │   └── screens/dashboard_screen.dart
│   │   ├── documents/
│   │   │   ├── data/models/document_model.dart
│   │   │   └── presentation/
│   │   │       ├── controllers/documents_controller.dart
│   │   │       └── screens/documents_wallet_screen.dart
│   │   ├── maintenance/presentation/
│   │   │   ├── controllers/maintenance_controller.dart
│   │   │   ├── screens/
│   │   │   │   ├── add_edit_maintenance_screen.dart
│   │   │   │   ├── maintenance_details_screen.dart
│   │   │   │   └── maintenance_list_screen.dart
│   │   │   └── widgets/
│   │   │       ├── additional_maintenance_item_card.dart
│   │   │       └── visit_financial_summary_card.dart
│   │   ├── notifications/presentation/
│   │   │   ├── controllers/notifications_controller.dart
│   │   │   └── screens/notifications_screen.dart
│   │   ├── odometer/presentation/
│   │   │   ├── controllers/odometer_controller.dart
│   │   │   └── screens/odometer_update_screen.dart
│   │   ├── oil_tracking/presentation/screens/oil_tracking_screen.dart
│   │   ├── onboarding/presentation/
│   │   │   ├── controllers/user_controller.dart
│   │   │   └── screens/
│   │   │       ├── app_intro_screen.dart
│   │   │       ├── onboarding_screen.dart
│   │   │       └── welcome_screen.dart
│   │   ├── reports/
│   │   │   ├── domain/models/report_data.dart
│   │   │   └── presentation/
│   │   │       ├── controllers/reports_controller.dart
│   │   │       └── screens/reports_screen.dart
│   │   ├── settings/presentation/
│   │   │   ├── controllers/currency_controller.dart
│   │   │   └── screens/
│   │   │       ├── profile_edit_screen.dart
│   │   │       └── settings_screen.dart
│   │   └── vehicles/presentation/
│   │       ├── controllers/vehicle_controller.dart
│   │       └── screens/
│   │           ├── add_edit_vehicle_screen.dart
│   │           ├── vehicle_details_screen.dart
│   │           └── vehicles_list_screen.dart
│   └── shared/
│       ├── formatters/currency_formatter.dart
│       ├── widgets/
│       │   ├── app_blue_app_bar.dart         # شريط AppBar أزرق موحد (الإشعارات، الإعدادات، تفاصيل السيارة)
│       │   ├── app_bottom_nav_bar.dart
│       │   ├── app_drawer.dart
│       │   ├── app_top_feedback.dart           # رسائل تأكيد مؤقتة أعلى الشاشة بحركة دخول ناعمة
│       │   ├── custom_card.dart
│       │   └── custom_curved_header.dart
├── test/
│   ├── backup_and_restore_test.dart
│   ├── widget_test.dart
│   ├── domain/oil_tracking_service_test.dart
│   └── features/
│       ├── notifications_and_odometer_correction_test.dart
│       ├── reports_backup_test.dart
│       ├── maintenance/
│       │   ├── maintenance_test.dart
│       │   ├── multi_item_maintenance_test.dart
│       │   └── odometer_sync_and_oil_tracking_test.dart
│       ├── odometer/odometer_oil_test.dart
│       └── vehicles/vehicles_test.dart
├── README.md
└── pubspec.yaml                                # الإصدار 1.0.1+4
```

---

## 3. دليل وتفصيل وظائف الملفات الأساسية

| الملف / المسار | الوظيفة الهندسية |
|---|---|
| `core/constants/database_constants.dart` | مرجع ملف SQLite (`my_cars.db`)، إصدار القاعدة (`10`)، أسماء الجداول الـ 9 وأعمدتها، ومفاتيح الإعدادات. |
| `core/constants/maintenance_categories.dart` | مرجع موحد لتصنيفات الصيانة والتحقق من عمليات تغيير زيت المحرك. |
| `core/services/notification_service.dart` | إدارة الإشعارات المحلية، الصلاحيات (`Android 13+` و`iOS`)، قنوات الإشعارات، الجدولة الزمنية غير الدقيقة (`inexactAllowWhileIdle`) عبر `timezone`، ومنع التكرار. |
| `core/utils/image_path_helper.dart` | نسخ وتخزين الصور محلياً داخل `app_media/` بمسارات نسبية لضمان عمل النسخ الاحتياطي والاستعادة. |
| `data/database/app_database.dart` | تهيئة وترحيل قاعدة البيانات SQLite بآمان مع `PRAGMA foreign_keys = ON;` و`wal_checkpoint`. |
| `data/repositories/maintenance_repository.dart` | إدارة زيارات الصيانة مع الأعمال الفرعية (`maintenance_items`) والصور المتعددة (`maintenance_images`) داخل معاملات ذرية (`Transaction`). |
| `data/repositories/odometer_repository.dart` | إدارة قراءات العداد الفعالة واستبعاد القراءات المستبدلة بـ `correction_of_id` مع بقاء الأصل للمراجعة ومزامنة سجل الصيانة المرتبط. |
| `data/repositories/notifications_repository.dart` | تخزين واستعلام وتحديث سجل الإشعارات داخل التطبيق مع منع التكرار عبر `dedup_key`. |
| `data/repositories/backup_repository.dart` | تصدير واستعادة ملفات `.zip` (تضم `my_cars.db` + `app_media/` + `manifest.json`) وملفات `.db` الخام مع سياسة الاحتفاظ بآخر 3 نسخ تلقائية. |
| `domain/services/oil_tracking_service.dart` | حساب المسافة المقطوعة على الزيت، المتبقية، نسبة الاستهلاك، حالة الزيت، وحسابات التذكير الزمني. |
| `domain/services/expense_calculation_service.dart` | حسابات مالية دقيقة بالوحدات الصغرى (`minor units`) لتفادي أخطاء الكسور العشرية. |

---

## 4. خريطة التنقل وتدفق الشاشات

```mermaid
flowchart TD
    Start([تشغيل التطبيق main.dart]) --> Startup[AppStartupScreen]
    Startup -->|has_seen_intro == false| Intro[AppIntroScreen]
    Startup -->|no user profile| Onboarding[OnboardingScreen]
    Startup -->|user profile exists| Dashboard[DashboardScreen]
    Intro --> Onboarding
    Onboarding -->|استعادة نسخة احتياطية| Dashboard
    Onboarding -->|لا توجد سيارات| AddVehicle[AddEditVehicleScreen]
    Onboarding -->|توجد سيارات| Dashboard
    AddVehicle --> Dashboard

    subgraph Shell [DashboardScreen - IndexedStack]
        Dashboard -->|0| Vehicles[VehiclesListScreen]
        Dashboard -->|1| Maintenance[MaintenanceListScreen]
        Dashboard -->|2| Home[الرئيسية]
        Dashboard -->|3| Reports[ReportsScreen]
        Dashboard -->|4| Settings[SettingsScreen]
    end

    Home -->|جرس الإشعارات| Notifications[NotificationsScreen]
    Home -->|بطاقة الزيت| Oil[OilTrackingScreen]
    Home -->|بطاقة العداد| Odometer[OdometerUpdateScreen]
    Home -->|بطاقة الوثائق| Documents[DocumentsWalletScreen]
    Maintenance --> AddMaint[AddEditMaintenanceScreen]
    Maintenance --> MaintDetails[MaintenanceDetailsScreen]
    Settings --> Backup[BackupScreen]
    Settings --> Profile[ProfileEditScreen]
```

---

## 5. آلية سير العمل وتدفق البيانات وإدارة الحالة

- **مزامنة التبويبات**: `bottomNavIndexProvider` يربط `AppBottomNavBar` و`AppDrawer` مع `IndexedStack` في `DashboardScreen`.
- **منع تصادم الـ Hero**: تمرير `heroTag: null` للأزرار العائمة داخل `IndexedStack`.
- **النقر على الإشعار**: `NotificationService.onNotificationTap` يمرّر حمولة الإشعار إلى `AppRouter.navigatorKey` لفتح الشاشة المرتبطة وتحديث حالة القراءة في `NotificationsRepository`.
- **إعادة التقييم التفاعلية**: عند تغيير السيارة النشطة أو تحديث العداد أو حفظ صيانة أو تعديل/حذف وثيقة، يتم إبطال المزودات المرتبطة (`vehicleOilTrackingProvider`, `latestOdometerReadingProvider`, `vehicleMaintenanceRecordsProvider`, `reportsDataProvider`, `appNotificationsProvider`, `unreadNotificationsCountProvider`).

---

## 6. مخطط قاعدة البيانات والعلاقات (v10)

```mermaid
erDiagram
    user_profile {
        TEXT id PK
        TEXT display_name
        TEXT profile_image_path
        TEXT created_at
        TEXT updated_at
    }
    vehicles {
        TEXT id PK
        TEXT nickname
        TEXT manufacturer
        TEXT model
        INTEGER year
        TEXT plate_number
        INTEGER oil_interval_km
        TEXT oil_type
        TEXT image_path
        TEXT notes
        TEXT created_at
        TEXT updated_at
    }
    odometer_readings {
        TEXT id PK
        TEXT vehicle_id FK
        INTEGER reading_km
        TEXT reading_date
        TEXT recorded_at
        TEXT notes
        TEXT correction_of_id
    }
    maintenance_records {
        TEXT id PK
        TEXT vehicle_id FK
        TEXT category
        TEXT title
        TEXT description
        TEXT service_date
        INTEGER odometer_km
        INTEGER parts_cost_minor
        INTEGER labor_cost_minor
        INTEGER total_cost_minor
        TEXT currency_code
        TEXT workshop_name
        TEXT oil_type
        TEXT oil_brand
        INTEGER next_oil_interval_km
        TEXT invoice_image_path
        TEXT notes
        TEXT created_at
        TEXT updated_at
    }
    maintenance_items {
        TEXT id PK
        TEXT maintenance_record_id FK
        TEXT category
        TEXT title
        TEXT description
        INTEGER parts_cost_minor
        INTEGER labor_cost_minor
        INTEGER total_cost_minor
        TEXT extra_data
        INTEGER sort_order
        TEXT created_at
        TEXT updated_at
    }
    maintenance_images {
        TEXT id PK
        TEXT maintenance_record_id FK
        TEXT image_path
        INTEGER sort_order
        TEXT created_at
    }
    documents {
        TEXT id PK
        TEXT vehicle_id FK
        TEXT document_type
        TEXT custom_title
        TEXT driver_name
        TEXT issue_date
        TEXT expiry_date
        TEXT image_path
        TEXT issuer
        TEXT metadata
        TEXT created_at
        TEXT updated_at
    }
    app_notifications {
        TEXT id PK
        TEXT dedup_key UK
        TEXT type
        TEXT title
        TEXT body
        TEXT vehicle_id
        TEXT entity_id
        TEXT target_route
        INTEGER is_read
        TEXT alert_level
        TEXT oil_cycle_id
        INTEGER notification_id
        TEXT scheduled_at
        TEXT sent_at
        TEXT status
        TEXT created_at
    }
    app_settings {
        TEXT key PK
        TEXT value
        TEXT updated_at
    }

    vehicles ||--o{ odometer_readings : "CASCADE"
    vehicles ||--o{ maintenance_records : "CASCADE"
    maintenance_records ||--o{ maintenance_items : "CASCADE"
    maintenance_records ||--o{ maintenance_images : "CASCADE"
    vehicles ||--o{ documents : "اختياري"
```

---

## 7. نظام الصيانة متعددة الأعمال والصور المتعددة

- **زيارة واحدة = سجل واحد** في `maintenance_records`.
- **الأعمال الإضافية** تُحفظ في `maintenance_items` مرتبطة بـ `maintenance_record_id` (`ON DELETE CASCADE`).
  - لكل عمل إضافي حقل تكلفة واحد اختياري: **`تكلفة القطع (اختياري)`** (توثيق تفصيلي فقط).
  - **إجمالي الفاتورة والتقارير** يُحتسب من السجل الرئيسي فقط (`تكلفة قطع الغيار الرئيسية + أجرة الفني الرئيسية`) لمنع ازدواجية احتساب المصروفات.
- **الصور المتعددة** تُحفظ محلياً في `app_media/invoices/` وتُسجّل في `maintenance_images` (مع إبقاء `invoice_image_path` مزامَناً مع أول صورة للتوافق العكسي)، وتُعرض في معرض مصغّر قابل للتكبير في `MaintenanceDetailsScreen`.
- **ترتيب أقسام شاشة إضافة/تعديل الصيانة**:
  1. بيانات عملية الصيانة الرئيسية
  2. إعدادات دورة الزيت (عند اختيار تغيير زيت المحرك)
  3. قسم الأعمال الإضافية (Checkbox + بطاقات قابلة للطي والتوسيع)
  4. قسم التكاليف والمصروفات الرئيسية
  5. معلومات إضافية اختيارية (اسم المركز)
  6. قسم فاتورة الصيانة وإرفاق الصور المتعددة (`إضافة صورة`)
  7. زر حفظ عملية الصيانة

---

## 8. نظام الإشعارات والتنبيهات المتقدم

- **مركز الإشعارات الداخلي**: شاشة `NotificationsScreen` مرتبطة بزر الجرس في `DashboardScreen`، وتعرض عدّاد غير المقروءة الفعلي مع دعم تحديد الكل كمقروء، الحذف الفردي أو حذف الكل، والانتقال للشاشة المستهدفة، وتصنيف لوني واضح (أزرق معلوماتي، أخضر متابعة، برتقالي تنبيه قريب، أحمر داكن تحذير شديد، أحمر ضرورة التغيير).
- **الحذف ومنع العودة (Tombstones)**: عند حذف إشعار تُلغى جدولة Android المرتبطة بـ `notificationId` ويُحدَّث السجل إلى `status = 'deleted'` مع بقاء `dedup_key` كـ Tombstone غير ظاهر في المركز، فلا تعيده عملية Reconciliation أو إعادة فتح التطبيق أو إعادة التشغيل، بينما تستمر المراحل والأشهر والأسابيع التالية بشكل مستقل.
- **أنواع التنبيهات**:
  - تذكيرات عمر الزيت الشهرية من الشهر 1 إلى 24 (مع توصية احترازية في الشهر السادس ورسائل تحذيرية أوضح بعده) ومراحل ممشى الزيت (`25%`, `50%`, `80%`, `90%`, `100%`).
  - **النصائح الأسبوعية**: 52 نصيحة عربية في `CarCareTips`، نصيحة واحدة أسبوعياً على مستوى التطبيق دون تكرار قبل استنفاد المجموعة.
  - **تنبيهات الوثائق والبطاقات**: مراحل **90، 60، 30، و10 أيام** قبل انتهاء الصلاحية، مع الإلغاء وإعادة الجدولة عند التجديد أو الحذف.
- **إعدادات التنبيهات**: تمت إزالة خيار «الحد الزمني الافتراضي للإحصاءات» من `SettingsScreen` ويعمل النظام الشهري تلقائياً.
- **رسائل التأكيد المؤقتة**: `AppTopFeedback` يعرض رسائل النجاح والفشل والمعلومات أعلى الشاشة دون تكدس ودون تسجيلها في مركز الإشعارات.

---

## 9. نظام تصحيح قراءة العداد السابقة

- تم فصل **تسجيل قراءة جديدة** عن **تصحيح القراءة السابقة**:
  - أُزيل خيار التصحيح من نافذة «تحديث القراءة»، وتُرفض أي قراءة جديدة أقل من الحالية.
  - زر **«تصحيح القراءة السابقة»** يسمح بتصحيح **آخر قراءة فعالة فقط** للحفاظ على سلامة السجل التاريخي.
- **التنفيذ الذري**: داخل SQLite `Transaction` في `OdometerRepository.correctReading()` مع الاحتفاظ بالسجل الأصلي للمراجعة وربط التصحيح عبر `correction_of_id`، ومزامنة سجل الصيانة المرتبط بنفس السيارة والتاريخ والقراءة، وإلغاء إشعارات دورة الزيت السابقة وإعادة تقييم المزودات المرتبطة.

---

## 10. المنطق الرياضي لتتبع زيت المحرك

- المسافة المقطوعة على الزيت: `D = العداد الحالي - العداد وقت التغيير` (وتُعرض في `OilTrackingScreen` أسفل شارة الحالة بصيغة: **`تم المشي على الزيت X كم`**).
- العداد المستهدف: `T = العداد وقت التغيير + فترة الزيت`.
- المسافة المتبقية: `R = T - العداد الحالي`.
- نسبة الاستهلاك: `P = (D / فترة الزيت) * 100`.
- الحالات: `good` (`P < 80%`)، `nearDue` (`P >= 80%` و`R > 0`)، `due` (`R == 0`)، `overdue` (`R < 0`)، `insufficientData`.

---

## 11. محرك النسخ الاحتياطي الشامل والمزامنة التلقائية

- ينتج أرشيف `.zip` يضم: `my_cars.db` (جميع الجداول الـ 9)، مجلد `app_media/` بالكامل (صور السيارات، الفواتير المتعددة، الوثائق، الصورة الشخصية)، وملف `manifest.json`.
- **المسار**: `/storage/emulated/0/Documents/MyCars_Backups` (مع مسار بديل عند تعذر الوصول).
- **سياسة الاحتفاظ**: الاحتفاظ بأحدث **3 نسخ تلقائية** فقط، وحماية جميع النسخ اليدوية (`backup_manual_*`).
- **سلامة البيانات**: تنفيذ `PRAGMA wal_checkpoint(FULL)` و`TRUNCATE` قبل النسخ.

---

## 12. معايير التجاوب والاختبارات والحالة المعروفة

- **التجاوب**: استخدام `FittedBox`, `Expanded`, `Flexible`, وأبعاد نسبية عبر `MediaQuery` في الشاشات الرئيسية لتجنب `RenderFlex Overflows`.
- **آخر نتائج تحقق محلي (وفق `README.md` بتاريخ 2026-12-20)**:
  - `flutter analyze`: بلا ملاحظات.
  - `flutter test`: نجح مع **65 اختباراً**.
  - `flutter build apk --debug`: نجح.
- **ملاحظات معروفة / قيود حالية**:
  - لم يتوفر جهاز Android فعلي أو محاكي في هذه البيئة للتحقق من وصول الإشعارات في الخلفية أو بعد إعادة تشغيل الجهاز.
  - جدولة تذكيرات الزيت الشهرية تعمل حالياً بنافذة متحركة من 24 شهراً يُعاد بناؤها عند تشغيل التطبيق أو reconciliation.
  - خيار «الحد الزمني الافتراضي للإحصاءات» ما زال موجوداً في شاشة الإعدادات.
  - تم توحيد رسائل نجاح وفشل وتحذير ومعلومات العمليات في جميع الشاشات عبر `AppTopFeedback` (`lib/shared/widgets/app_top_feedback.dart`) بدلاً من `ScaffoldMessenger.showSnackBar`، مع الإبقاء على `showDialog` للقرارات التأكيدية (مثل حذف سيارة/وثيقة/صيانة/حساب أو تأكيد الاستعادة).
  - تم إضافة تجربة طلب صلاحية الإشعارات عند بداية الاستخدام (`lib/features/notifications/presentation/widgets/notification_permission_prompt.dart`) مع التمييز بين المفتاح العام داخل التطبيق وصلاحية النظام الفعلية ومراقبة `AppLifecycleState.resumed` في `SettingsScreen` و`MyCarsApp` لإعادة الجدولة تلقائياً عند التفعيل.
  - تم توحيد الـ AppBar العلوي عبر `AppBlueAppBar` مع انحناء سفلي `Radius.circular(30)`، وترتيب عناصر الجهة اليسرى لبطاقة الصيانة عمودياً (السعر ثم عدد أعمال الصيانة ثم شارة الفاتورة).
