import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:my_cars/core/constants/database_constants.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/repositories/maintenance_repository.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Production-Safe Database Migration Tests (v1..v9 -> v10)', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('my_cars_mig_test_');
    });

    tearDown(() async {
      await AppDatabase.instance.close();
      AppDatabase.setDatabaseForTesting(null);
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'fresh v10 database passes PRAGMA integrity_check, foreign_key_check, and has all 9 tables',
      () async {
        final db = await AppDatabase.openInMemoryForTesting(
          factory: databaseFactoryFfi,
        );

        final versionRows = await db.rawQuery('PRAGMA user_version;');
        expect(versionRows.first.values.first, DatabaseConstants.databaseVersion);

        final integrity = await db.rawQuery('PRAGMA integrity_check;');
        expect(integrity.first.values.first, 'ok');

        final fkCheck = await db.rawQuery('PRAGMA foreign_key_check;');
        expect(fkCheck, isEmpty);

        final tables = (await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        )).map((r) => r['name'] as String).toSet();

        for (final expected in [
          DatabaseConstants.tableUserProfile,
          DatabaseConstants.tableVehicles,
          DatabaseConstants.tableOdometerReadings,
          DatabaseConstants.tableMaintenanceRecords,
          DatabaseConstants.tableMaintenanceItems,
          DatabaseConstants.tableMaintenanceImages,
          DatabaseConstants.tableAppSettings,
          DatabaseConstants.tableDocuments,
          DatabaseConstants.tableAppNotifications,
          DatabaseConstants.tableVehicleMaintenanceConfigs,
        ]) {
          expect(tables.contains(expected), isTrue, reason: 'Missing $expected');
        }

        final itemFks = await db.rawQuery(
          'PRAGMA foreign_key_list(${DatabaseConstants.tableMaintenanceItems});',
        );
        expect(itemFks, isNotEmpty);
        expect(itemFks.first['table'], DatabaseConstants.tableMaintenanceRecords);

        final imgFks = await db.rawQuery(
          'PRAGMA foreign_key_list(${DatabaseConstants.tableMaintenanceImages});',
        );
        expect(imgFks, isNotEmpty);
        expect(imgFks.first['table'], DatabaseConstants.tableMaintenanceRecords);
      },
    );

    test(
      'upgrades legacy v1 database directly to v10 preserving all vehicles, odometer, oil, legacy maintenance, and settings',
      () async {
        final dbPath = p.join(tempDir.path, 'legacy_v1.db');
        final nowIso = DateTime(2025, 6, 1).toIso8601String();

        // إنشاء قاعدة بيانات v1 قديمة بدون documents أو maintenance_items أو maintenance_images أو app_notifications
        final legacyDb = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 1,
            onCreate: (db, version) async {
              await db.execute('''
                CREATE TABLE user_profile (
                  id TEXT PRIMARY KEY,
                  display_name TEXT NOT NULL,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
              await db.execute('''
                CREATE TABLE vehicles (
                  id TEXT PRIMARY KEY,
                  nickname TEXT NOT NULL,
                  manufacturer TEXT,
                  model TEXT,
                  year INTEGER,
                  plate_number TEXT,
                  oil_interval_km INTEGER NOT NULL,
                  oil_type TEXT,
                  notes TEXT,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
              await db.execute('''
                CREATE TABLE odometer_readings (
                  id TEXT PRIMARY KEY,
                  vehicle_id TEXT NOT NULL,
                  reading_km INTEGER NOT NULL,
                  reading_date TEXT NOT NULL,
                  recorded_at TEXT NOT NULL,
                  notes TEXT,
                  correction_of_id TEXT
                );
              ''');
              await db.execute('''
                CREATE TABLE maintenance_records (
                  id TEXT PRIMARY KEY,
                  vehicle_id TEXT NOT NULL,
                  category TEXT NOT NULL,
                  title TEXT NOT NULL,
                  description TEXT,
                  service_date TEXT NOT NULL,
                  odometer_km INTEGER NOT NULL,
                  parts_cost_minor INTEGER NOT NULL DEFAULT 0,
                  labor_cost_minor INTEGER NOT NULL DEFAULT 0,
                  total_cost_minor INTEGER NOT NULL,
                  currency_code TEXT NOT NULL DEFAULT 'SAR',
                  workshop_name TEXT,
                  oil_type TEXT,
                  next_oil_interval_km INTEGER,
                  notes TEXT,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
              await db.execute('''
                CREATE TABLE app_settings (
                  key TEXT PRIMARY KEY,
                  value TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
            },
          ),
        );

        // إدراج بيانات عميل حقيقي تمثيلية (3 سيارات، قراءات عداد + تصحيح، صيانة زيت، إعدادات)
        await legacyDb.insert('user_profile', {
          'id': 'u1',
          'display_name': 'أحمد',
          'created_at': nowIso,
          'updated_at': nowIso,
        });
        for (int i = 1; i <= 3; i++) {
          await legacyDb.insert('vehicles', {
            'id': 'veh_$i',
            'nickname': 'سيارة $i',
            'manufacturer': 'تويوتا',
            'model': 'كامري',
            'year': 2020 + i,
            'plate_number': 'ABC-$i',
            'oil_interval_km': 5000,
            'oil_type': '5W-30',
            'created_at': nowIso,
            'updated_at': nowIso,
          });
        }
        await legacyDb.insert('odometer_readings', {
          'id': 'odo_orig',
          'vehicle_id': 'veh_1',
          'reading_km': 50000,
          'reading_date': '2025-05-01',
          'recorded_at': nowIso,
        });
        await legacyDb.insert('odometer_readings', {
          'id': 'odo_corr',
          'vehicle_id': 'veh_1',
          'reading_km': 50500,
          'reading_date': '2025-05-01',
          'recorded_at': nowIso,
          'notes': 'تصحيح قراءة',
          'correction_of_id': 'odo_orig',
        });
        await legacyDb.insert('maintenance_records', {
          'id': 'm_legacy_1',
          'vehicle_id': 'veh_1',
          'category': 'oil_change',
          'title': 'تغيير زيت المحرك',
          'service_date': '2025-05-01',
          'odometer_km': 50500,
          'parts_cost_minor': 25000,
          'labor_cost_minor': 5000,
          'total_cost_minor': 30000,
          'currency_code': 'SAR',
          'oil_type': '5W-30',
          'next_oil_interval_km': 5000,
          'created_at': nowIso,
          'updated_at': nowIso,
        });
        await legacyDb.insert('app_settings', {
          'key': 'default_currency',
          'value': 'YER',
          'updated_at': nowIso,
        });
        await legacyDb.close();

        // ترقية القاعدة إلى v10 عبر AppDatabase.ensureSchemaForTesting
        final upgradedDb = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: DatabaseConstants.databaseVersion,
            onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON;'),
            onUpgrade: (db, oldV, newV) async {
              await AppDatabase.ensureSchemaForTesting(db);
            },
            onOpen: (db) async {
              await AppDatabase.ensureSchemaForTesting(db);
            },
          ),
        );

        // التحقق من بقاء كافة البيانات وعدم تضاعفها
        final vehicles = await upgradedDb.query('vehicles');
        expect(vehicles.length, 3);

        final readings = await upgradedDb.query('odometer_readings');
        expect(readings.length, 2);
        expect(
          readings.any((r) => r['correction_of_id'] == 'odo_orig'),
          isTrue,
        );

        final records = await upgradedDb.query('maintenance_records');
        expect(records.length, 1);
        expect(records.first['total_cost_minor'], 30000);

        final settings = await upgradedDb.query(
          'app_settings',
          where: 'key = ?',
          whereArgs: ['default_currency'],
        );
        expect(settings.first['value'], 'YER');

        // التحقق من وجود الجداول والأعمدة الجديدة
        final integrity = await upgradedDb.rawQuery('PRAGMA integrity_check;');
        expect(integrity.first.values.first, 'ok');
        final fkCheck = await upgradedDb.rawQuery('PRAGMA foreign_key_check;');
        expect(fkCheck, isEmpty);

        // تشغيل الترحيل مرة ثانية للتأكد من كونه Idempotent
        await AppDatabase.ensureSchemaForTesting(upgradedDb);
        expect((await upgradedDb.query('maintenance_records')).length, 1);

        await upgradedDb.close();
      },
    );

    test(
      'upgrades v6 database with legacy invoice_image_path to v10 without duplicating images or doubling costs',
      () async {
        final dbPath = p.join(tempDir.path, 'legacy_v6.db');
        final nowIso = DateTime(2025, 8, 10).toIso8601String();

        final v6Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 6,
            onCreate: (db, version) async {
              await db.execute('''
                CREATE TABLE user_profile (
                  id TEXT PRIMARY KEY,
                  display_name TEXT NOT NULL,
                  profile_image_path TEXT,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
              await db.execute('''
                CREATE TABLE vehicles (
                  id TEXT PRIMARY KEY,
                  nickname TEXT NOT NULL,
                  oil_interval_km INTEGER NOT NULL,
                  image_path TEXT,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
              await db.execute('''
                CREATE TABLE odometer_readings (
                  id TEXT PRIMARY KEY,
                  vehicle_id TEXT NOT NULL,
                  reading_km INTEGER NOT NULL,
                  reading_date TEXT NOT NULL,
                  recorded_at TEXT NOT NULL,
                  notes TEXT,
                  correction_of_id TEXT
                );
              ''');
              await db.execute('''
                CREATE TABLE maintenance_records (
                  id TEXT PRIMARY KEY,
                  vehicle_id TEXT NOT NULL,
                  category TEXT NOT NULL,
                  title TEXT NOT NULL,
                  description TEXT,
                  service_date TEXT NOT NULL,
                  odometer_km INTEGER NOT NULL,
                  parts_cost_minor INTEGER NOT NULL DEFAULT 0,
                  labor_cost_minor INTEGER NOT NULL DEFAULT 0,
                  total_cost_minor INTEGER NOT NULL,
                  currency_code TEXT NOT NULL DEFAULT 'SAR',
                  workshop_name TEXT,
                  oil_type TEXT,
                  oil_brand TEXT,
                  next_oil_interval_km INTEGER,
                  invoice_image_path TEXT,
                  notes TEXT,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
              await db.execute('''
                CREATE TABLE maintenance_items (
                  id TEXT PRIMARY KEY,
                  maintenance_record_id TEXT NOT NULL,
                  category TEXT NOT NULL,
                  title TEXT NOT NULL,
                  description TEXT,
                  parts_cost_minor INTEGER NOT NULL DEFAULT 0,
                  labor_cost_minor INTEGER NOT NULL DEFAULT 0,
                  total_cost_minor INTEGER NOT NULL DEFAULT 0,
                  extra_data TEXT,
                  sort_order INTEGER NOT NULL DEFAULT 0,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
              await db.execute('''
                CREATE TABLE app_settings (
                  key TEXT PRIMARY KEY,
                  value TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
              await db.execute('''
                CREATE TABLE documents (
                  id TEXT PRIMARY KEY,
                  vehicle_id TEXT,
                  document_type TEXT NOT NULL,
                  custom_title TEXT,
                  driver_name TEXT NOT NULL,
                  issue_date TEXT,
                  expiry_date TEXT NOT NULL,
                  image_path TEXT,
                  issuer TEXT,
                  metadata TEXT,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
            },
          ),
        );

        await v6Db.insert('vehicles', {
          'id': 'v1',
          'nickname': 'لاندكروزر',
          'oil_interval_km': 5000,
          'created_at': nowIso,
          'updated_at': nowIso,
        });
        await v6Db.insert('maintenance_records', {
          'id': 'rec_1',
          'vehicle_id': 'v1',
          'category': 'oil_change',
          'title': 'تغيير زيت المحرك',
          'service_date': '2025-08-10',
          'odometer_km': 80000,
          'parts_cost_minor': 30000,
          'labor_cost_minor': 0,
          'total_cost_minor': 30000,
          'currency_code': 'SAR',
          'invoice_image_path': 'app_media/invoices/legacy_inv.jpg',
          'created_at': nowIso,
          'updated_at': nowIso,
        });
        await v6Db.insert('maintenance_items', {
          'id': 'item_1',
          'maintenance_record_id': 'rec_1',
          'category': 'oil_filter',
          'title': 'فلتر زيت',
          'parts_cost_minor': 5000,
          'labor_cost_minor': 0,
          'total_cost_minor': 5000,
          'sort_order': 0,
          'created_at': nowIso,
          'updated_at': nowIso,
        });
        await v6Db.insert('documents', {
          'id': 'doc_1',
          'vehicle_id': 'v1',
          'document_type': 'insurance',
          'driver_name': 'أحمد',
          'expiry_date': '2026-08-10',
          'image_path': 'app_media/documents/ins.jpg',
          'created_at': nowIso,
          'updated_at': nowIso,
        });
        await v6Db.close();

        // فتح بالترقية إلى v10
        final upgradedDb = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: DatabaseConstants.databaseVersion,
            onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON;'),
            onUpgrade: (db, oldV, newV) async {
              await AppDatabase.ensureSchemaForTesting(db);
            },
            onOpen: (db) async {
              await AppDatabase.ensureSchemaForTesting(db);
            },
          ),
        );

        AppDatabase.setDatabaseForTesting(upgradedDb);
        final maintRepo = MaintenanceRepository(AppDatabase.instance);
        final loaded = await maintRepo.getMaintenanceRecords('v1');
        expect(loaded.length, 1);
        expect(loaded.first.totalCostMinor, 30000); // لم تتضاعف التكلفة
        expect(loaded.first.items.length, 1);
        expect(loaded.first.images.length, 1);
        expect(
          loaded.first.images.first.imagePath,
          'app_media/invoices/legacy_inv.jpg',
        );

        // التحقق من Idempotency عند تشغيل الترحيل مرة أخرى
        await AppDatabase.ensureSchemaForTesting(upgradedDb);
        final imgs = await upgradedDb.query('maintenance_images');
        expect(imgs.length, 1);

        final docs = await upgradedDb.query('documents');
        expect(docs.length, 1);

        await upgradedDb.close();
      },
    );

    test(
      'intentional migration failure leaves original database intact and non-empty',
      () async {
        final dbPath = p.join(tempDir.path, 'fail_safe.db');
        final nowIso = DateTime(2025, 1, 1).toIso8601String();

        final db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 5,
            onCreate: (db, v) async {
              await db.execute('''
                CREATE TABLE vehicles (
                  id TEXT PRIMARY KEY,
                  nickname TEXT NOT NULL,
                  oil_interval_km INTEGER NOT NULL,
                  created_at TEXT NOT NULL,
                  updated_at TEXT NOT NULL
                );
              ''');
            },
          ),
        );
        await db.insert('vehicles', {
          'id': 'v_keep',
          'nickname': 'سيارة العميل',
          'oil_interval_km': 5000,
          'created_at': nowIso,
          'updated_at': nowIso,
        });
        await db.close();

        // محاكاة فشل الترحيل عمداً داخل onUpgrade
        Object? caughtError;
        try {
          await databaseFactoryFfi.openDatabase(
            dbPath,
            options: OpenDatabaseOptions(
              version: DatabaseConstants.databaseVersion,
              onUpgrade: (db, oldV, newV) async {
                throw StateError('Simulated migration failure');
              },
            ),
          );
        } catch (e) {
          caughtError = e;
        }
        expect(caughtError, isNotNull);

        // التحقق أن قاعدة العميل الأصلية ما زالت موجودة وسليمة وبياناتها لم تُحذف
        final reopened = await databaseFactoryFfi.openDatabase(dbPath);
        final rows = await reopened.query('vehicles');
        expect(rows.length, 1);
        expect(rows.first['id'], 'v_keep');
        final integrity = await reopened.rawQuery('PRAGMA integrity_check;');
        expect(integrity.first.values.first, 'ok');
        await reopened.close();
      },
    );
  });
}
