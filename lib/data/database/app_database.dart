import 'dart:async';
import 'dart:io' as io;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/constants/database_constants.dart';

/// مدير قاعدة البيانات المحلية SQLite لتطبيق My Cars
/// يعمل دون اتصال بالإنترنت (Offline First) ويطبق سلامة البيانات والربط الخارجي.
class AppDatabase {
  AppDatabase._internal();

  static final AppDatabase instance = AppDatabase._internal();

  static Database? _database;

  /// الحصول على كائن قاعدة البيانات مع تهيئته عند الحاجة
  Future<Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _database = await _initDatabase();
    return _database!;
  }

  /// تعيين كائن قاعدة بيانات مخصص للاختبارات الآلية
  static void setDatabaseForTesting(Database? db) {
    _database = db;
  }

  static Future<void> ensureSchemaForTesting(Database db) =>
      instance._ensureSchemaUpToDate(db);

  /// فتح قاعدة بيانات في الذاكرة للاختبارات الآلية
  static Future<Database> openInMemoryForTesting({
    DatabaseFactory? factory,
  }) async {
    final effectiveFactory = factory ?? databaseFactory;
    final db = await effectiveFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: DatabaseConstants.databaseVersion,
        onConfigure: instance._onConfigure,
        onCreate: instance._onCreate,
        onOpen: instance._onOpen,
      ),
    );
    _database = db;
    return db;
  }

  /// تهيئة وفتح ملف قاعدة البيانات مع ترحيل آمن وتلقائي من الاسم القديم
  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final newPath = p.join(dbPath, DatabaseConstants.databaseName);
    final legacyPath = p.join(dbPath, DatabaseConstants.legacyDatabaseName);

    // ترحيل آمن وتلقائي لملف قاعدة البيانات القديم (car_care.db -> my_cars.db) لضمان عدم ضياع البيانات
    await _migrateLegacyDatabaseIfNeeded(
      legacyPath: legacyPath,
      newPath: newPath,
    );

    return await openDatabase(
      newPath,
      version: DatabaseConstants.databaseVersion,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
  }

  /// فحص وترحيل ملفات قاعدة البيانات القديمة مع ملفات -wal و -shm إن وجدت
  Future<void> _migrateLegacyDatabaseIfNeeded({
    required String legacyPath,
    required String newPath,
  }) async {
    try {
      final newFile = io.File(newPath);
      final legacyFile = io.File(legacyPath);

      if (!await newFile.exists() && await legacyFile.exists()) {
        // نقل الملف الرئيسي
        await legacyFile.rename(newPath);

        // نقل ملفات -wal و -shm المرافقة إن وجدت
        final legacyWal = io.File('$legacyPath-wal');
        if (await legacyWal.exists()) {
          await legacyWal.rename('$newPath-wal');
        }

        final legacyShm = io.File('$legacyPath-shm');
        if (await legacyShm.exists()) {
          await legacyShm.rename('$newPath-shm');
        }
      }
    } catch (_) {
      // محاولة النسخ كإجراء بديل في حال تعذر إعادة التسمية المباشرة
      try {
        final newFile = io.File(newPath);
        final legacyFile = io.File(legacyPath);
        if (!await newFile.exists() && await legacyFile.exists()) {
          await legacyFile.copy(newPath);
        }
      } catch (_) {}
    }
  }

  /// تفعيل قيود المفاتيح الأجنبية في SQLite لضمان سلامة العلاقات والحذف المتسلسل
  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON;');
  }

  /// التأكد من ترقية وسلامة المخطط عند فتح الاتصال
  Future<void> _onOpen(Database db) async {
    await _ensureSchemaUpToDate(db);
  }

  /// إنشاء الجداول كما هي محددة في القسم 15 من الوثيقة الهندسية
  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    // 1. جدول الملف الشخصي المحلي (15.1)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableUserProfile} (
        ${DatabaseConstants.colUserId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colUserDisplayName} TEXT NOT NULL,
        ${DatabaseConstants.colUserProfileImagePath} TEXT,
        ${DatabaseConstants.colUserCreatedAt} TEXT NOT NULL,
        ${DatabaseConstants.colUserUpdatedAt} TEXT NOT NULL
      );
    ''');

    // 2. جدول السيارات (15.2)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableVehicles} (
        ${DatabaseConstants.colVehicleId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colVehicleNickname} TEXT NOT NULL,
        ${DatabaseConstants.colVehicleManufacturer} TEXT,
        ${DatabaseConstants.colVehicleModel} TEXT,
        ${DatabaseConstants.colVehicleYear} INTEGER,
        ${DatabaseConstants.colVehiclePlateNumber} TEXT,
        ${DatabaseConstants.colVehicleOilIntervalKm} INTEGER NOT NULL,
        ${DatabaseConstants.colVehicleOilType} TEXT,
        ${DatabaseConstants.colVehicleImagePath} TEXT,
        ${DatabaseConstants.colVehicleNotes} TEXT,
        ${DatabaseConstants.colVehicleCreatedAt} TEXT NOT NULL,
        ${DatabaseConstants.colVehicleUpdatedAt} TEXT NOT NULL
      );
    ''');

    // 3. جدول قراءات العداد (15.3)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableOdometerReadings} (
        ${DatabaseConstants.colOdometerId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colOdometerVehicleId} TEXT NOT NULL,
        ${DatabaseConstants.colOdometerReadingKm} INTEGER NOT NULL,
        ${DatabaseConstants.colOdometerReadingDate} TEXT NOT NULL,
        ${DatabaseConstants.colOdometerRecordedAt} TEXT NOT NULL,
        ${DatabaseConstants.colOdometerNotes} TEXT,
        ${DatabaseConstants.colOdometerCorrectionOfId} TEXT,
        FOREIGN KEY (${DatabaseConstants.colOdometerVehicleId}) 
          REFERENCES ${DatabaseConstants.tableVehicles} (${DatabaseConstants.colVehicleId}) 
          ON DELETE CASCADE
      );
    ''');

    // فهارس جدول قراءات العداد لتحسين سرعة الاستعلامات والترتيب الزمني
    batch.execute('''
      CREATE INDEX idx_odometer_vehicle_id 
      ON ${DatabaseConstants.tableOdometerReadings} (${DatabaseConstants.colOdometerVehicleId});
    ''');
    batch.execute('''
      CREATE INDEX idx_odometer_date 
      ON ${DatabaseConstants.tableOdometerReadings} (${DatabaseConstants.colOdometerReadingDate} DESC);
    ''');

    // 4. جدول سجلات الصيانة (15.4)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableMaintenanceRecords} (
        ${DatabaseConstants.colMaintenanceId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colMaintenanceVehicleId} TEXT NOT NULL,
        ${DatabaseConstants.colMaintenanceCategory} TEXT NOT NULL,
        ${DatabaseConstants.colMaintenanceTitle} TEXT NOT NULL,
        ${DatabaseConstants.colMaintenanceDescription} TEXT,
        ${DatabaseConstants.colMaintenanceServiceDate} TEXT NOT NULL,
        ${DatabaseConstants.colMaintenanceOdometerKm} INTEGER NOT NULL,
        ${DatabaseConstants.colMaintenancePartsCostMinor} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colMaintenanceLaborCostMinor} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colMaintenanceTotalCostMinor} INTEGER NOT NULL,
        ${DatabaseConstants.colMaintenanceCurrencyCode} TEXT NOT NULL DEFAULT 'SAR',
        ${DatabaseConstants.colMaintenanceWorkshopName} TEXT,
        ${DatabaseConstants.colMaintenanceOilType} TEXT,
        ${DatabaseConstants.colMaintenanceOilBrand} TEXT,
        ${DatabaseConstants.colMaintenanceNextOilIntervalKm} INTEGER,
        ${DatabaseConstants.colMaintenanceInvoiceImagePath} TEXT,
        ${DatabaseConstants.colMaintenancePeriodicTypeCode} TEXT,
        ${DatabaseConstants.colMaintenanceNotes} TEXT,
        ${DatabaseConstants.colMaintenanceCreatedAt} TEXT NOT NULL,
        ${DatabaseConstants.colMaintenanceUpdatedAt} TEXT NOT NULL,
        FOREIGN KEY (${DatabaseConstants.colMaintenanceVehicleId}) 
          REFERENCES ${DatabaseConstants.tableVehicles} (${DatabaseConstants.colVehicleId}) 
          ON DELETE CASCADE
      );
    ''');

    // فهارس جدول الصيانة
    batch.execute('''
      CREATE INDEX idx_maintenance_vehicle_id 
      ON ${DatabaseConstants.tableMaintenanceRecords} (${DatabaseConstants.colMaintenanceVehicleId});
    ''');
    batch.execute('''
      CREATE INDEX idx_maintenance_service_date 
      ON ${DatabaseConstants.tableMaintenanceRecords} (${DatabaseConstants.colMaintenanceServiceDate} DESC);
    ''');
    batch.execute('''
      CREATE INDEX idx_maintenance_category 
      ON ${DatabaseConstants.tableMaintenanceRecords} (${DatabaseConstants.colMaintenanceCategory});
    ''');

    // 4.1 جدول أعمال الصيانة الفرعية التابعة للزيارة (One-to-Many)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableMaintenanceItems} (
        ${DatabaseConstants.colMaintItemId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colMaintItemRecordId} TEXT NOT NULL,
        ${DatabaseConstants.colMaintItemCategory} TEXT NOT NULL,
        ${DatabaseConstants.colMaintItemTitle} TEXT NOT NULL,
        ${DatabaseConstants.colMaintItemDescription} TEXT,
        ${DatabaseConstants.colMaintItemPartsCostMinor} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colMaintItemLaborCostMinor} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colMaintItemTotalCostMinor} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colMaintItemExtraData} TEXT,
        ${DatabaseConstants.colMaintItemSortOrder} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colMaintItemCreatedAt} TEXT NOT NULL,
        ${DatabaseConstants.colMaintItemUpdatedAt} TEXT NOT NULL,
        FOREIGN KEY (${DatabaseConstants.colMaintItemRecordId})
          REFERENCES ${DatabaseConstants.tableMaintenanceRecords} (${DatabaseConstants.colMaintenanceId})
          ON DELETE CASCADE
      );
    ''');
    batch.execute('''
      CREATE INDEX idx_maintenance_items_record_id
      ON ${DatabaseConstants.tableMaintenanceItems} (${DatabaseConstants.colMaintItemRecordId});
    ''');
    batch.execute('''
      CREATE INDEX idx_maintenance_items_category
      ON ${DatabaseConstants.tableMaintenanceItems} (${DatabaseConstants.colMaintItemCategory});
    ''');

    // 4.2 جدول صور الفواتير المرفقة بزيارة الصيانة (One-to-Many)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableMaintenanceImages} (
        ${DatabaseConstants.colMaintImageId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colMaintImageRecordId} TEXT NOT NULL,
        ${DatabaseConstants.colMaintImagePath} TEXT NOT NULL,
        ${DatabaseConstants.colMaintImageSortOrder} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colMaintImageCreatedAt} TEXT NOT NULL,
        FOREIGN KEY (${DatabaseConstants.colMaintImageRecordId})
          REFERENCES ${DatabaseConstants.tableMaintenanceRecords} (${DatabaseConstants.colMaintenanceId})
          ON DELETE CASCADE
      );
    ''');
    batch.execute('''
      CREATE INDEX idx_maintenance_images_record_id
      ON ${DatabaseConstants.tableMaintenanceImages} (${DatabaseConstants.colMaintImageRecordId});
    ''');

    // 5. جدول الإعدادات العامة للتطبيق (15.5)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableAppSettings} (
        ${DatabaseConstants.colSettingKey} TEXT PRIMARY KEY,
        ${DatabaseConstants.colSettingValue} TEXT NOT NULL,
        ${DatabaseConstants.colSettingUpdatedAt} TEXT NOT NULL
      );
    ''');

    // إدخال الإعدادات الافتراضية
    final nowIso = DateTime.now().toIso8601String();
    batch.insert(DatabaseConstants.tableAppSettings, {
      DatabaseConstants.colSettingKey: 'default_currency',
      DatabaseConstants.colSettingValue: 'SAR',
      DatabaseConstants.colSettingUpdatedAt: nowIso,
    });
    batch.insert(DatabaseConstants.tableAppSettings, {
      DatabaseConstants.colSettingKey: 'distance_unit',
      DatabaseConstants.colSettingValue: 'KM',
      DatabaseConstants.colSettingUpdatedAt: nowIso,
    });
    batch.insert(DatabaseConstants.tableAppSettings, {
      DatabaseConstants.colSettingKey: 'schema_version',
      DatabaseConstants.colSettingValue: '1',
      DatabaseConstants.colSettingUpdatedAt: nowIso,
    });

    // 6. جدول الوثائق (15.6)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableDocuments} (
        ${DatabaseConstants.colDocumentId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colDocumentVehicleId} TEXT,
        ${DatabaseConstants.colDocumentType} TEXT NOT NULL,
        ${DatabaseConstants.colDocumentCustomTitle} TEXT,
        ${DatabaseConstants.colDocumentDriverName} TEXT NOT NULL,
        ${DatabaseConstants.colDocumentIssueDate} TEXT,
        ${DatabaseConstants.colDocumentExpiryDate} TEXT NOT NULL,
        ${DatabaseConstants.colDocumentImagePath} TEXT,
        ${DatabaseConstants.colDocumentIssuer} TEXT,
        ${DatabaseConstants.colDocumentMetadata} TEXT,
        ${DatabaseConstants.colDocumentCreatedAt} TEXT NOT NULL,
        ${DatabaseConstants.colDocumentUpdatedAt} TEXT NOT NULL
      );
    ''');

    batch.execute('''
      CREATE INDEX idx_documents_vehicle_id 
      ON ${DatabaseConstants.tableDocuments} (${DatabaseConstants.colDocumentVehicleId});
    ''');
    batch.execute('''
      CREATE INDEX idx_documents_driver_name 
      ON ${DatabaseConstants.tableDocuments} (${DatabaseConstants.colDocumentDriverName});
    ''');

    // 7. جدول سجل الإشعارات داخل التطبيق (15.7)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableAppNotifications} (
        ${DatabaseConstants.colNotifId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colNotifDedupKey} TEXT UNIQUE,
        ${DatabaseConstants.colNotifType} TEXT NOT NULL,
        ${DatabaseConstants.colNotifTitle} TEXT NOT NULL,
        ${DatabaseConstants.colNotifBody} TEXT NOT NULL,
        ${DatabaseConstants.colNotifVehicleId} TEXT,
        ${DatabaseConstants.colNotifEntityId} TEXT,
        ${DatabaseConstants.colNotifRoute} TEXT,
        ${DatabaseConstants.colNotifIsRead} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colNotifCreatedAt} TEXT NOT NULL,
        ${DatabaseConstants.colNotifAlertLevel} INTEGER,
        ${DatabaseConstants.colNotifOilCycleId} TEXT,
        ${DatabaseConstants.colNotifNotificationId} INTEGER,
        ${DatabaseConstants.colNotifScheduledAt} TEXT,
        ${DatabaseConstants.colNotifSentAt} TEXT,
        ${DatabaseConstants.colNotifStatus} TEXT NOT NULL DEFAULT 'sent'
      );
    ''');
    batch.execute('''
      CREATE INDEX idx_app_notifications_created_at
      ON ${DatabaseConstants.tableAppNotifications} (${DatabaseConstants.colNotifCreatedAt} DESC);
    ''');
    batch.execute('''
      CREATE INDEX idx_app_notifications_is_read
      ON ${DatabaseConstants.tableAppNotifications} (${DatabaseConstants.colNotifIsRead});
    ''');

    // 8. جدول إعدادات الصيانة الدورية لكل سيارة (15.8 - v11)
    batch.execute('''
      CREATE TABLE ${DatabaseConstants.tableVehicleMaintenanceConfigs} (
        ${DatabaseConstants.colVmcId} TEXT PRIMARY KEY,
        ${DatabaseConstants.colVmcVehicleId} TEXT NOT NULL,
        ${DatabaseConstants.colVmcTypeCode} TEXT NOT NULL,
        ${DatabaseConstants.colVmcNameAr} TEXT NOT NULL,
        ${DatabaseConstants.colVmcDescriptionAr} TEXT,
        ${DatabaseConstants.colVmcIconKey} TEXT,
        ${DatabaseConstants.colVmcDueType} TEXT NOT NULL DEFAULT 'mileage',
        ${DatabaseConstants.colVmcIntervalKm} INTEGER,
        ${DatabaseConstants.colVmcIntervalMonths} INTEGER,
        ${DatabaseConstants.colVmcIntervalDays} INTEGER,
        ${DatabaseConstants.colVmcIsEnabled} INTEGER NOT NULL DEFAULT 1,
        ${DatabaseConstants.colVmcIsCustom} INTEGER NOT NULL DEFAULT 0,
        ${DatabaseConstants.colVmcLinkedCategory} TEXT NOT NULL,
        ${DatabaseConstants.colVmcUpdatedAt} TEXT NOT NULL,
        UNIQUE(${DatabaseConstants.colVmcVehicleId}, ${DatabaseConstants.colVmcTypeCode}),
        FOREIGN KEY (${DatabaseConstants.colVmcVehicleId})
          REFERENCES ${DatabaseConstants.tableVehicles} (${DatabaseConstants.colVehicleId})
          ON DELETE CASCADE
      );
    ''');
    batch.execute('''
      CREATE INDEX idx_vmc_vehicle_id
      ON ${DatabaseConstants.tableVehicleMaintenanceConfigs} (${DatabaseConstants.colVmcVehicleId});
    ''');

    await batch.commit(noResult: true);
    // تفعيل وضمان اكتمال المخطط والفهارس
    await _ensureSchemaUpToDate(db);
  }

  /// الترحيل الآمن لمخطط قاعدة البيانات عند تحديث الإصدارات
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await _ensureSchemaUpToDate(db);
  }

  /// فحص وترقية وقائية شاملة للمخطط لضمان التوافق العكسي مع قواعد بيانات الإصدار الأول (v1)
  /// تضمن تفعيل المفاتيح الأجنبية، وجود جدول الوثائق، أعمدة الصور المحدثة، والفهارس القياسية
  Future<void> _ensureSchemaUpToDate(Database db) async {
    // 1. تفعيل قيود المفاتيح الأجنبية
    await db.execute('PRAGMA foreign_keys = ON;');

    // 2. إنشاء جدول الوثائق (documents) إذا لم يكن موجوداً
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS ${DatabaseConstants.tableDocuments} (
          ${DatabaseConstants.colDocumentId} TEXT PRIMARY KEY,
          ${DatabaseConstants.colDocumentVehicleId} TEXT,
          ${DatabaseConstants.colDocumentType} TEXT NOT NULL,
          ${DatabaseConstants.colDocumentCustomTitle} TEXT,
          ${DatabaseConstants.colDocumentDriverName} TEXT NOT NULL,
          ${DatabaseConstants.colDocumentIssueDate} TEXT,
          ${DatabaseConstants.colDocumentExpiryDate} TEXT NOT NULL,
          ${DatabaseConstants.colDocumentImagePath} TEXT,
          ${DatabaseConstants.colDocumentIssuer} TEXT,
          ${DatabaseConstants.colDocumentMetadata} TEXT,
          ${DatabaseConstants.colDocumentCreatedAt} TEXT NOT NULL,
          ${DatabaseConstants.colDocumentUpdatedAt} TEXT NOT NULL
        );
      ''');
    } catch (_) {}

    // 3. فحص وإضافة عمود profile_image_path في جدول user_profile إن لم يكن موجوداً
    try {
      final userCols = await db.rawQuery(
        'PRAGMA table_info(${DatabaseConstants.tableUserProfile});',
      );
      final hasProfileImg = userCols.any(
        (c) => c['name'] == DatabaseConstants.colUserProfileImagePath,
      );
      if (!hasProfileImg) {
        await db.execute(
          'ALTER TABLE ${DatabaseConstants.tableUserProfile} ADD COLUMN ${DatabaseConstants.colUserProfileImagePath} TEXT;',
        );
      }
    } catch (_) {}

    // 4. فحص وإضافة عمود image_path في جدول vehicles إن لم يكن موجوداً
    try {
      final vehCols = await db.rawQuery(
        'PRAGMA table_info(${DatabaseConstants.tableVehicles});',
      );
      final hasVehImg = vehCols.any(
        (c) => c['name'] == DatabaseConstants.colVehicleImagePath,
      );
      if (!hasVehImg) {
        await db.execute(
          'ALTER TABLE ${DatabaseConstants.tableVehicles} ADD COLUMN ${DatabaseConstants.colVehicleImagePath} TEXT;',
        );
      }
    } catch (_) {}

    // 5. فحص وإضافة عمود invoice_image_path و oil_brand في جدول maintenance_records إن لم يكونا موجودين
    try {
      final maintCols = await db.rawQuery(
        'PRAGMA table_info(${DatabaseConstants.tableMaintenanceRecords});',
      );
      final hasInvoiceImg = maintCols.any(
        (c) => c['name'] == DatabaseConstants.colMaintenanceInvoiceImagePath,
      );
      if (!hasInvoiceImg) {
        await db.execute(
          'ALTER TABLE ${DatabaseConstants.tableMaintenanceRecords} ADD COLUMN ${DatabaseConstants.colMaintenanceInvoiceImagePath} TEXT;',
        );
      }
      final hasOilBrand = maintCols.any(
        (c) => c['name'] == DatabaseConstants.colMaintenanceOilBrand,
      );
      if (!hasOilBrand) {
        await db.execute(
          'ALTER TABLE ${DatabaseConstants.tableMaintenanceRecords} ADD COLUMN ${DatabaseConstants.colMaintenanceOilBrand} TEXT;',
        );
      }
      final hasPeriodicTypeCode = maintCols.any(
        (c) => c['name'] == DatabaseConstants.colMaintenancePeriodicTypeCode,
      );
      if (!hasPeriodicTypeCode) {
        await db.execute(
          'ALTER TABLE ${DatabaseConstants.tableMaintenanceRecords} ADD COLUMN ${DatabaseConstants.colMaintenancePeriodicTypeCode} TEXT;',
        );
      }
    } catch (_) {}

    // 5.1 إنشاء جدول أعمال الصيانة الفرعية (maintenance_items) إذا لم يكن موجوداً (Migration v5 -> v6)
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS ${DatabaseConstants.tableMaintenanceItems} (
          ${DatabaseConstants.colMaintItemId} TEXT PRIMARY KEY,
          ${DatabaseConstants.colMaintItemRecordId} TEXT NOT NULL,
          ${DatabaseConstants.colMaintItemCategory} TEXT NOT NULL,
          ${DatabaseConstants.colMaintItemTitle} TEXT NOT NULL,
          ${DatabaseConstants.colMaintItemDescription} TEXT,
          ${DatabaseConstants.colMaintItemPartsCostMinor} INTEGER NOT NULL DEFAULT 0,
          ${DatabaseConstants.colMaintItemLaborCostMinor} INTEGER NOT NULL DEFAULT 0,
          ${DatabaseConstants.colMaintItemTotalCostMinor} INTEGER NOT NULL DEFAULT 0,
          ${DatabaseConstants.colMaintItemExtraData} TEXT,
          ${DatabaseConstants.colMaintItemSortOrder} INTEGER NOT NULL DEFAULT 0,
          ${DatabaseConstants.colMaintItemCreatedAt} TEXT NOT NULL,
          ${DatabaseConstants.colMaintItemUpdatedAt} TEXT NOT NULL,
          FOREIGN KEY (${DatabaseConstants.colMaintItemRecordId})
            REFERENCES ${DatabaseConstants.tableMaintenanceRecords} (${DatabaseConstants.colMaintenanceId})
            ON DELETE CASCADE
        );
      ''');
    } catch (_) {}

    // 5.2 إنشاء جدول صور الفواتير المتعددة (maintenance_images) إذا لم يكن موجوداً (Migration v6 -> v7)
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS ${DatabaseConstants.tableMaintenanceImages} (
          ${DatabaseConstants.colMaintImageId} TEXT PRIMARY KEY,
          ${DatabaseConstants.colMaintImageRecordId} TEXT NOT NULL,
          ${DatabaseConstants.colMaintImagePath} TEXT NOT NULL,
          ${DatabaseConstants.colMaintImageSortOrder} INTEGER NOT NULL DEFAULT 0,
          ${DatabaseConstants.colMaintImageCreatedAt} TEXT NOT NULL,
          FOREIGN KEY (${DatabaseConstants.colMaintImageRecordId})
            REFERENCES ${DatabaseConstants.tableMaintenanceRecords} (${DatabaseConstants.colMaintenanceId})
            ON DELETE CASCADE
        );
      ''');

      // ترحيل تلقائي وآمن لأي صور فواتير قديمة محفوظة في عمود invoice_image_path
      final legacyWithImg = await db.rawQuery('''
        SELECT r.${DatabaseConstants.colMaintenanceId},
               r.${DatabaseConstants.colMaintenanceInvoiceImagePath},
               r.${DatabaseConstants.colMaintenanceCreatedAt}
        FROM ${DatabaseConstants.tableMaintenanceRecords} r
        WHERE r.${DatabaseConstants.colMaintenanceInvoiceImagePath} IS NOT NULL
          AND TRIM(r.${DatabaseConstants.colMaintenanceInvoiceImagePath}) != ''
          AND NOT EXISTS (
            SELECT 1 FROM ${DatabaseConstants.tableMaintenanceImages} img
            WHERE img.${DatabaseConstants.colMaintImageRecordId} = r.${DatabaseConstants.colMaintenanceId}
          );
      ''');

      for (final row in legacyWithImg) {
        final recId = row[DatabaseConstants.colMaintenanceId]?.toString();
        final imgPath = row[DatabaseConstants.colMaintenanceInvoiceImagePath]
            ?.toString();
        final createdAt =
            row[DatabaseConstants.colMaintenanceCreatedAt]?.toString() ??
            DateTime.now().toIso8601String();
        if (recId != null && imgPath != null && imgPath.trim().isNotEmpty) {
          await db.insert(DatabaseConstants.tableMaintenanceImages, {
            DatabaseConstants.colMaintImageId: 'img_legacy_$recId',
            DatabaseConstants.colMaintImageRecordId: recId,
            DatabaseConstants.colMaintImagePath: imgPath.trim(),
            DatabaseConstants.colMaintImageSortOrder: 0,
            DatabaseConstants.colMaintImageCreatedAt: createdAt,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    } catch (_) {}

    // 5.3 إنشاء جدول سجل الإشعارات داخل التطبيق (app_notifications) إذا لم يكن موجوداً (Migration v7 -> v8)
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS ${DatabaseConstants.tableAppNotifications} (
          ${DatabaseConstants.colNotifId} TEXT PRIMARY KEY,
          ${DatabaseConstants.colNotifDedupKey} TEXT UNIQUE,
          ${DatabaseConstants.colNotifType} TEXT NOT NULL,
          ${DatabaseConstants.colNotifTitle} TEXT NOT NULL,
          ${DatabaseConstants.colNotifBody} TEXT NOT NULL,
          ${DatabaseConstants.colNotifVehicleId} TEXT,
          ${DatabaseConstants.colNotifEntityId} TEXT,
          ${DatabaseConstants.colNotifRoute} TEXT,
          ${DatabaseConstants.colNotifIsRead} INTEGER NOT NULL DEFAULT 0,
          ${DatabaseConstants.colNotifCreatedAt} TEXT NOT NULL,
          ${DatabaseConstants.colNotifAlertLevel} INTEGER,
          ${DatabaseConstants.colNotifOilCycleId} TEXT,
          ${DatabaseConstants.colNotifNotificationId} INTEGER,
          ${DatabaseConstants.colNotifScheduledAt} TEXT,
          ${DatabaseConstants.colNotifSentAt} TEXT
        );
      ''');
    } catch (_) {}

    // Safe v8 -> v9 migration for notification schedule and oil-cycle metadata.
    try {
      final columns = await db.rawQuery(
        'PRAGMA table_info(${DatabaseConstants.tableAppNotifications});',
      );
      final names = columns.map((column) => column['name']).toSet();
      const additions = <String, String>{
        DatabaseConstants.colNotifAlertLevel: 'INTEGER',
        DatabaseConstants.colNotifOilCycleId: 'TEXT',
        DatabaseConstants.colNotifNotificationId: 'INTEGER',
        DatabaseConstants.colNotifScheduledAt: 'TEXT',
        DatabaseConstants.colNotifSentAt: 'TEXT',
        DatabaseConstants.colNotifStatus: "TEXT NOT NULL DEFAULT 'sent'",
      };
      for (final entry in additions.entries) {
        if (!names.contains(entry.key)) {
          await db.execute(
            'ALTER TABLE ${DatabaseConstants.tableAppNotifications} '
            'ADD COLUMN ${entry.key} ${entry.value};',
          );
        }
      }
      await db.execute('''
        UPDATE ${DatabaseConstants.tableAppNotifications}
        SET ${DatabaseConstants.colNotifStatus} = CASE
          WHEN ${DatabaseConstants.colNotifSentAt} IS NOT NULL THEN 'sent'
          WHEN ${DatabaseConstants.colNotifScheduledAt} IS NOT NULL THEN 'scheduled'
          ELSE 'sent'
        END
        WHERE ${DatabaseConstants.colNotifStatus} IS NULL
           OR ${DatabaseConstants.colNotifStatus} = 'sent';
      ''');
    } catch (_) {}

    // 5.4 إنشاء جدول إعدادات الصيانة الدورية لكل سيارة (Migration v10 -> v11)
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS ${DatabaseConstants.tableVehicleMaintenanceConfigs} (
          ${DatabaseConstants.colVmcId} TEXT PRIMARY KEY,
          ${DatabaseConstants.colVmcVehicleId} TEXT NOT NULL,
          ${DatabaseConstants.colVmcTypeCode} TEXT NOT NULL,
          ${DatabaseConstants.colVmcNameAr} TEXT NOT NULL,
          ${DatabaseConstants.colVmcDescriptionAr} TEXT,
          ${DatabaseConstants.colVmcIconKey} TEXT,
          ${DatabaseConstants.colVmcDueType} TEXT NOT NULL DEFAULT 'mileage',
          ${DatabaseConstants.colVmcIntervalKm} INTEGER,
          ${DatabaseConstants.colVmcIntervalMonths} INTEGER,
          ${DatabaseConstants.colVmcIntervalDays} INTEGER,
          ${DatabaseConstants.colVmcIsEnabled} INTEGER NOT NULL DEFAULT 1,
          ${DatabaseConstants.colVmcIsCustom} INTEGER NOT NULL DEFAULT 0,
          ${DatabaseConstants.colVmcLinkedCategory} TEXT NOT NULL,
          ${DatabaseConstants.colVmcUpdatedAt} TEXT NOT NULL,
          UNIQUE(${DatabaseConstants.colVmcVehicleId}, ${DatabaseConstants.colVmcTypeCode}),
          FOREIGN KEY (${DatabaseConstants.colVmcVehicleId})
            REFERENCES ${DatabaseConstants.tableVehicles} (${DatabaseConstants.colVehicleId})
            ON DELETE CASCADE
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_vmc_vehicle_id
        ON ${DatabaseConstants.tableVehicleMaintenanceConfigs} (
          ${DatabaseConstants.colVmcVehicleId}
        );
      ''');
    } catch (_) {}

    // 6. إنشاء الفهارس القياسية لتحسين الأداء وسرعة الاستعلامات (Index Optimization)
    try {
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_maintenance_vehicle_date 
        ON ${DatabaseConstants.tableMaintenanceRecords} (
          ${DatabaseConstants.colMaintenanceVehicleId}, 
          ${DatabaseConstants.colMaintenanceServiceDate} DESC
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_odometer_vehicle_date 
        ON ${DatabaseConstants.tableOdometerReadings} (
          ${DatabaseConstants.colOdometerVehicleId}, 
          ${DatabaseConstants.colOdometerReadingDate} DESC
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_documents_expiry 
        ON ${DatabaseConstants.tableDocuments} (
          ${DatabaseConstants.colDocumentExpiryDate} ASC
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_documents_vehicle_id 
        ON ${DatabaseConstants.tableDocuments} (
          ${DatabaseConstants.colDocumentVehicleId}
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_documents_driver_name 
        ON ${DatabaseConstants.tableDocuments} (
          ${DatabaseConstants.colDocumentDriverName}
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_maintenance_items_record_id
        ON ${DatabaseConstants.tableMaintenanceItems} (
          ${DatabaseConstants.colMaintItemRecordId}
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_maintenance_items_category
        ON ${DatabaseConstants.tableMaintenanceItems} (
          ${DatabaseConstants.colMaintItemCategory}
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_maintenance_images_record_id
        ON ${DatabaseConstants.tableMaintenanceImages} (
          ${DatabaseConstants.colMaintImageRecordId}
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_app_notifications_created_at
        ON ${DatabaseConstants.tableAppNotifications} (
          ${DatabaseConstants.colNotifCreatedAt} DESC
        );
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_app_notifications_is_read
        ON ${DatabaseConstants.tableAppNotifications} (
          ${DatabaseConstants.colNotifIsRead}
        );
      ''');
    } catch (_) {}
  }

  /// مسح جميع البيانات من كافة الجداول وإعادة التهيئة لحذف الحساب
  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(DatabaseConstants.tableAppNotifications);
      await txn.delete(DatabaseConstants.tableVehicleMaintenanceConfigs);
      await txn.delete(DatabaseConstants.tableMaintenanceImages);
      await txn.delete(DatabaseConstants.tableMaintenanceItems);
      await txn.delete(DatabaseConstants.tableMaintenanceRecords);
      await txn.delete(DatabaseConstants.tableOdometerReadings);
      await txn.delete(DatabaseConstants.tableDocuments);
      await txn.delete(DatabaseConstants.tableVehicles);
      await txn.delete(DatabaseConstants.tableUserProfile);
      await txn.delete(DatabaseConstants.tableAppSettings);
    });
  }

  /// تفريغ كافة سجلات التراجع والتسجيل المسبق إلى ملف قاعدة البيانات الرئيسي (WAL Checkpoint)
  Future<void> checkpoint() async {
    try {
      final db = await database;
      await db.execute('PRAGMA wal_checkpoint(FULL);');
      await db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}
  }

  /// إغلاق قاعدة البيانات
  Future<void> close() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
  }

  /// حذف قاعدة البيانات (يُستخدم للاختبارات أو إعادة التهيئة الشاملة)
  Future<void> deleteDatabaseFile() async {
    await close();
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, DatabaseConstants.databaseName);
    await deleteDatabase(path);
  }
}
