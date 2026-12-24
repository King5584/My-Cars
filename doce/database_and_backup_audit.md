# تقرير تدقيق قاعدة البيانات والنسخ الاحتياطي — My Cars

تاريخ التدقيق: 2026-12-24  
المصدر: الفحص الفعلي للكود والمخطط والاختبارات في المستودع (`lib/`, `android/`, `pubspec.yaml`).

---

## 1. إصدار التطبيق وهوية الحزمة
- **إصدار التطبيق (`pubspec.yaml`):** `1.0.1+4`
- **إصدار Flutter / Dart:** Flutter `3.47.5` / Dart `3.13.4`
- **معرّف التطبيق (`applicationId`):** `com.example.car_care` (ثابت ويجب عدم تغييره أبداً حفاظاً على تحديثات العملاء)
- **التوقيع (`android/app/build.gradle.kts`):** يقرأ إعدادات التوقيع من `android/key.properties` لنسخة Release (لم يتم المساس به أو كشفه).

## 2. إصدار SQLite الفعلي واسم القاعدة
- **اسم ملف قاعدة البيانات الحالي:** `my_cars.db`
- **الاسم التاريخي المدعوم بالترحيل التلقائي:** `car_care.db` (يُعاد تسميته تلقائياً مع `-wal` و`-shm` عند الترقية).
- **إصدار قاعدة البيانات (`DatabaseConstants.databaseVersion`):** `10`

## 3. المخطط الكامل الحالي (9 جداول)
1. `user_profile`: `id (PK)`, `display_name`, `profile_image_path`, `created_at`, `updated_at`.
2. `vehicles`: `id (PK)`, `nickname`, `manufacturer`, `model`, `year`, `plate_number`, `oil_interval_km`, `oil_type`, `image_path`, `notes`, `created_at`, `updated_at`.
3. `odometer_readings`: `id (PK)`, `vehicle_id (FK -> vehicles ON DELETE CASCADE)`, `reading_km`, `reading_date`, `recorded_at`, `notes`, `correction_of_id`.
4. `maintenance_records`: `id (PK)`, `vehicle_id (FK -> vehicles ON DELETE CASCADE)`, `category`, `title`, `description`, `service_date`, `odometer_km`, `parts_cost_minor`, `labor_cost_minor`, `total_cost_minor`, `currency_code`, `workshop_name`, `oil_type`, `oil_brand`, `next_oil_interval_km`, `invoice_image_path`, `notes`, `created_at`, `updated_at`.
5. `maintenance_items`: `id (PK)`, `maintenance_record_id (FK -> maintenance_records ON DELETE CASCADE)`, `category`, `title`, `description`, `parts_cost_minor`, `labor_cost_minor`, `total_cost_minor`, `extra_data`, `sort_order`, `created_at`, `updated_at`.
6. `maintenance_images`: `id (PK)`, `maintenance_record_id (FK -> maintenance_records ON DELETE CASCADE)`, `image_path`, `sort_order`, `created_at`.
7. `app_settings`: `key (PK)`, `value`, `updated_at`.
8. `documents`: `id (PK)`, `vehicle_id`, `document_type`, `custom_title`, `driver_name`, `issue_date`, `expiry_date`, `image_path`, `issuer`, `metadata`, `created_at`, `updated_at`.
9. `app_notifications`: `id (PK)`, `dedup_key (UNIQUE)`, `type`, `title`, `body`, `vehicle_id`, `entity_id`, `target_route`, `is_read`, `created_at`, `alert_level`, `oil_cycle_id`, `notification_id`, `scheduled_at`, `sent_at`, `status`.

## 4. جميع الجداول والعلاقات
- `PRAGMA foreign_keys = ON` مفعّل في `_onConfigure` و`_ensureSchemaUpToDate`.
- `vehicles (1) -> (*) odometer_readings` عبر `ON DELETE CASCADE`.
- `vehicles (1) -> (*) maintenance_records` عبر `ON DELETE CASCADE`.
- `maintenance_records (1) -> (*) maintenance_items` عبر `ON DELETE CASCADE`.
- `maintenance_records (1) -> (*) maintenance_images` عبر `ON DELETE CASCADE`.
- فهارس الأداء تغطي `odometer_readings`, `maintenance_records`, `maintenance_items`, `maintenance_images`, `documents`, `app_notifications`.

## 5. تاريخ الترحيلات الموجودة
- `car_care.db -> my_cars.db`: ترحيل آمن لاسم الملف مع `-wal` و`-shm`.
- `v1 -> v5`: إضافة جدول `documents`، وأعمدة `profile_image_path`, `vehicles.image_path`, `maintenance_records.invoice_image_path`, `maintenance_records.oil_brand`، والفهارس القياسية.
- `v5 -> v6`: إنشاء جدول `maintenance_items`.
- `v6 -> v7`: إنشاء جدول `maintenance_images` مع ترحيل تلقائي Idempotent لأي صورة قديمة في `invoice_image_path`.
- `v7 -> v8`: إنشاء جدول `app_notifications`.
- `v8 -> v9/v10`: إضافة أعمدة `alert_level`, `oil_cycle_id`, `notification_id`, `scheduled_at`, `sent_at`, `status` في `app_notifications`.

## 6. إصدارات قواعد البيانات التي يمكن ترقيتها
- جميع الإصدارات التاريخية من `v1` حتى `v10` (سواء كانت بالاسم القديم `car_care.db` أو `my_cars.db`) تُرقى تلقائياً وبطريقة Idempotent عبر `_ensureSchemaUpToDate(db)` دون حذف أي جدول أو صف.

## 7. نقاط الخطر المكتشفة في النظام قبل التطوير
| # | نقطة الخطر | الخطورة | الأثر على العميل |
|---|---|---|---|
| 1 | عدم وجود نقطة استرجاع (Safety Backup) أو Rollback عند فشل الاستعادة | حرجة | تلف أو فقدان قاعدة البيانات أو الصور إذا تعثرت الاستعادة في منتصفها |
| 2 | غياب Checksum (SHA-256) و`PRAGMA integrity_check` و`PRAGMA foreign_key_check` وفحص `user_version` عند الاستعادة | حرجة | إمكانية استعادة ملف تالف أو نسخة أحدث غير متوافقة |
| 3 | غياب قفل تزامن (Mutex / Async Lock) لعمليات النسخ والاستعادة | عالية | تعارض بين النسخ التلقائي واليدوي أو الاستعادة المتزامنة |
| 4 | الكتابة المباشرة لملف ZIP النهائي دون ملف مؤقت `.tmp` وتحقق قبل الترقية | عالية | بقاء ملف ZIP ناقص أو تالف وحذف نسخة أقدم سليمة |
| 5 | النسخ التلقائي لا يتتبع تغيّر البيانات (Dirty State) ويعمل فقط عند `paused/inactive` | متوسطة | إنشاء نسخ مكررة دون تغييرات، وعدم وجود فحص تعويضي عند الفتح أو عرض للحالة |
| 6 | عدم إبطال مزودات الإشعارات (`appNotificationsProvider`) بعد الاستعادة | متوسطة | بقاء حالة إشعارات قديمة في الذاكرة بعد الاستعادة |
| 7 | رسالة الاستعادة لملف `.db` خام تدّعي استعادة الصور رغم عدم وجودها | متوسطة | تضليل المستخدم عند استعادة ملف قاعدة بيانات منفرد |
| 8 | غياب حدود الحجم وعدد الملفات عند فك ZIP | متوسطة | مخاطرة استهلاك الذاكرة/التخزين من أرشيفات غير طبيعية |

## 8. البيانات التي تدخل في النسخة الحالية وما ينقصها
- تدخل قاعدة `my_cars.db` (بما فيها كافة الجداول التسعة: السيارات، الصيانة، الأعمال الإضافية، روابط الصور، العداد وتصحيحه، الوثائق، الإعدادات، الإشعارات) وملفات `app_media/` (صور السيارات، الملف الشخصي، الفواتير المتعددة، الوثائق).
- ما كان ينقص النسخة: `backupFormatVersion`، `appVersion`، `databaseVersion`، `backupType`، بصمات `SHA-256` للقاعدة ولكل ملف وسائط، وأحجام الملفات، وتضمين التفضيلات الأساسية خارج SQLite (مثل `has_seen_intro`).

## 9. هل نحتاج إلى DB v11 أم لا؟
- **لا — الإبقاء على DB v10.**
- **السبب:** المخطط الحالي v10 مكتمل تماماً لجميع الميزات (الأعمال المتعددة، الصور المتعددة، تصحيح العداد، الإشعارات والـ Tombstones، الوثائق، الإعدادات). بيانات حالة النسخ الاحتياطي التلقائي (`last_successful_backup_at`, `last_data_change_at`, `last_backup_status`, إلخ) تُخزن بأمان في `SharedPreferences` دون الحاجة لرفع إصدار SQLite أو تعريض قواعد العملاء لترحيل غير مبرر.

## 10. هل نحتاج إلى Backup Format v2؟
- **نعم.** نحتاج `Backup Format v2` بإصدار مستقل عن SQLite يحتوي `manifest.json` منظم مع `SHA-256` للقاعدة والوسائط ومسار `database/my_cars.db` و`app_media/...` مع الحفاظ الكامل على قراءة واستعادة `Backup Format v1` وملفات `.db` الخام.

## 11. هل النسخ الحالية تشمل جميع الصور؟
- نعم، كانت تجمع محتويات `app_media/` بالكامل، ولكن دون توثيق قائمة الملفات وبصماتها (`SHA-256`) في `manifest.json` ودون التحقق من وجودها وسلامتها عند الاستعادة.

## 12. هل الاستعادة الحالية آمنة؟
- **ليست آمنة بمستوى الإنتاج قبل التطوير:** لغياب Safety Backup والـ Rollback والتحقق عبر `SHA-256` و`PRAGMA integrity_check` و`PRAGMA user_version`.

## 13. هل النسخ التلقائي يعمل في الخلفية فعلياً أم عند فتح التطبيق فقط؟
- حالياً يعمل فقط عند انتقال التطبيق إلى `paused` أو `inactive` في `MyCarsApp.didChangeAppLifecycleState`، ولا يعمل في خلفية النظام بشكل مستقل عند إغلاق التطبيق، كما لا يتحقق من تغيّر البيانات قبل النسخ.

## 14. التوصية الهندسية
1. **إبقاء DB v10** وإضافة اختبارات ترحيل شاملة (`database_migration_test.dart`) تغطي الترقية من `v1`..`v9` إلى `v10` مع `PRAGMA integrity_check` و`PRAGMA foreign_key_check` واختبار فشل الترحيل.
2. **تطوير Backup Format v2 + `BackupIntegrityValidator`** (باستخدام `crypto` لـ SHA-256) مع كتابة ذرية عبر `.tmp` وقفل تزامن `AsyncLock`.
3. **بناء Staged Safe Restore Pipeline** مع Safety Backup وRollback تلقائي ودعم كامل لـ v1 ZIP وv2 ZIP و`.db` الخام وإعادة تزامن الإشعارات.
4. **تطوير Auto Backup** بتتبع Dirty State (`BackupMetadataStore`) وسياسة احتفاظ ذكية (7 نسخ تلقائية يومية + نسخة وقائية، وعدم حذف النسخ اليدوية مطلقاً) وفحص تعويضي عند الفتح/الاستئناف/الإيقاف، مع توثيق قيود الخلفية على Android بصراحة.
5. **تطوير واجهة شاشة النسخ الاحتياطي** لعرض الحالة الحقيقية وآخر نجاح/فشل والمساحة المستخدمة وعدد النسخ وتقدم المراحل.
