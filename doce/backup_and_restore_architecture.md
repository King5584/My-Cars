# معمارية النسخ الاحتياطي والاستعادة والترحيل الآمن — My Cars

الإصدار: التطبيق `1.0.1+4` | قاعدة البيانات SQLite `v10` | صيغة النسخ `Backup Format v2`

---

## 1. قاعدة البيانات والمخطط (ERD)
- اسم القاعدة: `my_cars.db` (مع ترحيل تلقائي آمن من `car_care.db` وملفات `-wal` / `-shm`).
- إصدار SQLite الفعلي: `v10` (9 جداول، `PRAGMA foreign_keys = ON`).

```mermaid
erDiagram
    vehicles ||--o{ odometer_readings : "ON DELETE CASCADE"
    vehicles ||--o{ maintenance_records : "ON DELETE CASCADE"
    maintenance_records ||--o{ maintenance_items : "ON DELETE CASCADE"
    maintenance_records ||--o{ maintenance_images : "ON DELETE CASCADE"
    vehicles ||--o{ documents : "vehicle_id (optional)"
    vehicles ||--o{ app_notifications : "vehicle_id (optional)"
```

## 2. صيغة النسخ الاحتياطي (Backup Format v2 & Legacy v1)
- **Backup Format v2 (الحالية):**
  ```text
  MyCars_Backup_YYYY-MM-DD_HH-MM-SS.zip
  ├── manifest.json          # backupFormatVersion: 2, appVersion, databaseVersion, SHA-256 checksums, metadata, safe preferences
  ├── database/my_cars.db    # لقطة متسقة بعد PRAGMA wal_checkpoint(FULL/TRUNCATE)
  └── app_media/             # profiles/, vehicles/, invoices/, documents/
  ```
- **التوافق العكسي (Legacy v1 & Raw `.db`):**
  - يدعم `BackupIntegrityValidator` و`BackupRepository` استعادة أرشيفات v1 (`my_cars.db` في الجذر) وملفات `.db` الخام (حتى بدون امتداد عبر Magic Bytes `SQLite format 3`) مع إبلاغ المستخدم بوضوح أن ملف `.db` المنفرد لا يحتوي صوراً مرفقة.

## 3. التحقق من السلامة (`BackupIntegrityValidator`)
- حماية ضد ZIP Slip (`isSafeArchivePath`) وحدود الحجم (500 م.ب) وعدد الملفات (5000 ملف).
- التحقق من `SHA-256` لقاعدة البيانات ولكل ملف وسائط مسجل في `manifest.json`.
- فحص `PRAGMA user_version <= 10` (رفض استعادة قواعد أحدث غير متوافقة).
- فحص `PRAGMA integrity_check == 'ok'` و`PRAGMA foreign_key_check` ووجود الجداول الأساسية الخمسة.

## 4. خط أنابيب الاستعادة الآمنة (Staged Safe Restore Pipeline)
1. تحديد النوع عبر Magic Bytes (`ZIP` أو `SQLite`).
2. فك الضغط في مجلد مؤقت والتحقق الشامل عبر `BackupIntegrityValidator`.
3. تجربة ترقية النسخة المؤقتة إلى `v10` قبل المساس بالقاعدة الحية.
4. إنشاء **نسخة وقائية (Safety Backup)** لبيانات العميل الحالية.
5. إغلاق القاعدة الحية وحذف `-wal`/`-shm` واستبدال القاعدة والوسائط.
6. إعادة فتح القاعدة والتحقق بـ `PRAGMA integrity_check`؛ وعند أي فشل يتم **Rollback تلقائي** من النسخة الوقائية.
7. إبطال كافة مزودات Riverpod بما فيها الإشعارات (`appNotificationsProvider`, `unreadNotificationsCountProvider`, `notificationPreferencesProvider`).

## 5. النسخ الاحتياطي التلقائي وسياسة الاحتفاظ
- يتتبع `BackupMetadataStore` تغييرات البيانات (`last_data_change_at`) عند عمليات الكتابة في السيارات والصيانة والعداد والوثائق دون إنشاء نسخة لكل عملية.
- يُفحص `runAutoBackupIfNeeded()` عند فتح التطبيق واستئنافه وتجميده (`MyCarsApp`)، ويتخطى النسخ إذا لم تتغير البيانات منذ آخر نسخة ناجحة.
- **سياسة الاحتفاظ:** الاحتفاظ بآخر **7 نسخ تلقائية** و**نسختين وقائيتين**، وعدم حذف النسخ اليدوية مطلقاً، وعدم حذف أي نسخة سابقة قبل نجاح واعتماد النسخة الجديدة ذرياً (`.tmp -> .zip`).
- **مسار التخزين:** التخزين المخصص للتطبيق `getApplicationDocumentsDirectory()/MyCars_Backups` (متوافق تماماً مع Android Scoped Storage دون طلب `MANAGE_EXTERNAL_STORAGE`)، مع دعم التصدير والمشاركة لنقل البيانات لهاتف آخر.

## 6. القيود المعروفة وما تم اختباره
- يعتمد النسخ التلقائي حالياً على دورة حياة التطبيق (الفتح / الاستئناف / الإيقاف) ولا يستخدم WorkManager في خلفية النظام عند إغلاق التطبيق تماماً.
- **ما تم اختباره فعلياً:** اختبارات الترحيل (`database_migration_test.dart`)، واختبارات النسخ v2 والتحقق والـ Rollback والـ ZIP Slip و`user_version` والاحتفاظ والـ Round-trip الكامل (`backup_v2_and_recovery_test.dart`)، واختبارات المشروع السابقة.
- **ما لم يُختبر:** التشغيل الفعلي على جهاز Android حقيقي (لم يتوفر جهاز/محاكي متصل في هذه البيئة).
