import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:my_cars/core/constants/database_constants.dart';
import 'package:my_cars/core/utils/image_path_helper.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/models/document_model.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/data/repositories/backup_repository.dart';
import 'package:my_cars/data/repositories/documents_repository.dart';
import 'package:my_cars/data/repositories/maintenance_repository.dart';
import 'package:my_cars/data/repositories/odometer_repository.dart';
import 'package:my_cars/data/repositories/vehicle_repository.dart';

/// محاكي لمسارات النظام في بيئة الاختبار
class FakePathProviderPlatform extends PathProviderPlatform {
  final Directory tempDir;
  final Directory appDocsDir;

  FakePathProviderPlatform({required this.tempDir, required this.appDocsDir});

  @override
  Future<String?> getTemporaryPath() async => tempDir.path;

  @override
  Future<String?> getApplicationDocumentsPath() async => appDocsDir.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory testRoot;
  late Directory tempDir;
  late Directory docsDir;
  late Directory databasesDir;
  late BackupRepository backupRepo;

  setUp(() async {
    // تجهيز مجلدات اختبار معزولة
    testRoot = await Directory.systemTemp.createTemp('my_cars_backup_test_');
    tempDir = Directory(p.join(testRoot.path, 'temp'))
      ..createSync(recursive: true);
    docsDir = Directory(p.join(testRoot.path, 'docs'))
      ..createSync(recursive: true);
    databasesDir = Directory(p.join(testRoot.path, 'databases'))
      ..createSync(recursive: true);

    PathProviderPlatform.instance = FakePathProviderPlatform(
      tempDir: tempDir,
      appDocsDir: docsDir,
    );

    // توجيه مسار قواعد البيانات في sqflite إلى مجلد الاختبار
    await databaseFactory.setDatabasesPath(databasesDir.path);

    // إعادة ضبط كائن قاعدة البيانات
    await AppDatabase.instance.close();
    AppDatabase.setDatabaseForTesting(null);
    await ImagePathHelper.init();

    backupRepo = BackupRepository();
  });

  tearDown(() async {
    try {
      await AppDatabase.instance.close();
    } catch (_) {}
    AppDatabase.setDatabaseForTesting(null);
    if (testRoot.existsSync()) {
      try {
        testRoot.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  group('Phase 3: Backup & Restore Engine Tests', () {
    test(
      'Scenario 1: Full ZIP Export & Restore with Database and Media Photos',
      () async {
        final vehicleRepo = VehicleRepository(AppDatabase.instance);
        final odometerRepo = OdometerRepository(AppDatabase.instance);
        final maintenanceRepo = MaintenanceRepository(AppDatabase.instance);
        final docsRepo = DocumentsRepository(AppDatabase.instance);

        // 1. إنشاء صورة تجريبية داخل مجلد app_media/vehicles
        final mediaDir = await ImagePathHelper.mediaDirectory;
        final vehiclesDir = Directory(
          p.join(mediaDir.path, ImagePathHelper.folderVehicles),
        )..createSync(recursive: true);
        final samplePhoto = File(p.join(vehiclesDir.path, 'test_car.jpg'));
        final samplePhotoBytes = utf8.encode(
          'FAKE_IMAGE_BINARY_DATA_FOR_TESTING',
        );
        await samplePhoto.writeAsBytes(samplePhotoBytes);

        // 2. إدخال بيانات تجريبية (سيارة، عداد، صيانة، وثيقة)
        final now = DateTime(2026, 4, 10);
        final vehicle = VehicleModel(
          id: 'veh_backup_test_1',
          nickname: 'نيسان باترول 2023',
          manufacturer: 'نيسان',
          model: 'باترول',
          year: 2023,
          plateNumber: 'XYZ-9999',
          oilIntervalKm: 10000,
          oilType: '0W-20',
          imagePath: 'app_media/vehicles/test_car.jpg',
          createdAt: now,
          updatedAt: now,
        );

        await vehicleRepo.addVehicle(
          vehicle: vehicle,
          initialOdometerKm: 15000,
          readingDate: now,
        );

        await maintenanceRepo.addMaintenanceRecord(
          MaintenanceRecordModel(
            id: 'maint_backup_1',
            vehicleId: vehicle.id,
            category: 'صيانة دورية',
            title: 'تغيير زيت وفلتر الوكالة',
            serviceDate: now,
            odometerKm: 20000,
            partsCostMinor: 30000,
            laborCostMinor: 15000,
            totalCostMinor: 45000,
            createdAt: now,
            updatedAt: now,
          ),
        );

        await docsRepo.insertDocument(
          DocumentModel(
            id: 'doc_backup_1',
            vehicleId: vehicle.id,
            documentType: DocumentType.registration,
            driverName: 'سعيد القحطاني',
            expiryDate: DateTime(2027, 4, 10),
            createdAt: now,
            updatedAt: now,
          ),
        );

        // 3. تصدير الأرشيف الشامل (.zip)
        final exportDir = Directory(p.join(testRoot.path, 'exports'))
          ..createSync(recursive: true);
        final zipFile = await backupRepo.createBackupZipFile(
          outputDir: exportDir,
        );

        expect(zipFile, isNotNull);
        expect(await zipFile!.exists(), isTrue);
        expect(zipFile.path.endsWith('.zip'), isTrue);

        // فحص محتويات الـ ZIP للتأكد من المعايير الهندسية (my_cars.db + app_media/ + manifest.json)
        final zipBytes = await zipFile.readAsBytes();
        final archive = ZipDecoder().decodeBytes(zipBytes);
        final fileNames = archive.map((e) => e.name).toSet();

        expect(
          fileNames.contains('database/${DatabaseConstants.databaseName}'),
          isTrue,
        );
        expect(fileNames.contains('app_media/vehicles/test_car.jpg'), isTrue);
        expect(fileNames.contains('manifest.json'), isTrue);

        // التحقق من صحة ملف manifest.json (Backup Format v2)
        final manifestEntry = archive.firstWhere(
          (e) => e.name == 'manifest.json',
        );
        final manifestString = utf8.decode(manifestEntry.content as List<int>);
        final manifestMap = jsonDecode(manifestString) as Map<String, dynamic>;
        expect(manifestMap['appName'], equals('My Cars'));
        expect(manifestMap['backupFormatVersion'], equals(2));
        expect(
          (manifestMap['metadata'] as Map<String, dynamic>)['mediaCount'],
          equals(1),
        );

        // 4. محاكاة مسح البيانات من الجهاز (Data Wipe)
        await AppDatabase.instance.clearAllData();
        await samplePhoto.delete();
        expect(await samplePhoto.exists(), isFalse);

        final vehiclesAfterClear = await vehicleRepo.getAllVehicles();
        expect(vehiclesAfterClear, isEmpty);

        // 5. استعادة النسخة الاحتياطية الشاملة من ملف الـ .zip
        final restoreSuccess = await backupRepo.restoreFromFile(zipFile);
        expect(restoreSuccess, isTrue);

        // 6. التحقق من عودة البيانات والملفات بالكامل
        final restoredVehicles = await vehicleRepo.getAllVehicles();
        expect(restoredVehicles.length, equals(1));
        expect(restoredVehicles.first.nickname, equals('نيسان باترول 2023'));

        final restoredReadings = await odometerRepo.getReadings(vehicle.id);
        expect(restoredReadings.isNotEmpty, isTrue);

        final restoredMaint = await maintenanceRepo.getMaintenanceRecords(
          vehicle.id,
        );
        expect(restoredMaint.length, equals(1));
        expect(restoredMaint.first.title, equals('تغيير زيت وفلتر الوكالة'));

        final restoredDocs = await docsRepo.getAllDocuments();
        expect(restoredDocs.length, equals(1));
        expect(restoredDocs.first.driverName, equals('سعيد القحطاني'));

        // التحقق من عودة ملف الصورة في مجلد app_media وتطابق بياناتها
        final restoredPhoto = File(p.join(vehiclesDir.path, 'test_car.jpg'));
        expect(await restoredPhoto.exists(), isTrue);
        final restoredBytes = await restoredPhoto.readAsBytes();
        expect(
          utf8.decode(restoredBytes),
          equals('FAKE_IMAGE_BINARY_DATA_FOR_TESTING'),
        );
      },
    );

    test('Scenario 2: Real Client Simulation - Raw SQLite v1 File Without Extension (Magic Bytes & Auto Migration)', () async {
      // 1. إنشاء ملف SQLite خام يحاكي تماماً قواعد بيانات الإصدار الأول (v1)
      // 5 جداول فقط وبدون جدول documents وبدون أعمدة الصور وبدون امتداد لاسم الملف
      final rawClientFilePath = p.join(
        testRoot.path,
        'customer_raw_backup_file',
      );

      final v1Db = await databaseFactory.openDatabase(
        rawClientFilePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            // إنشاء الجداول الخمسة الأساسية بمخطط v1
            await db.execute('''
                CREATE TABLE ${DatabaseConstants.tableUserProfile} (
                  ${DatabaseConstants.colUserId} TEXT PRIMARY KEY,
                  ${DatabaseConstants.colUserDisplayName} TEXT NOT NULL,
                  ${DatabaseConstants.colUserCreatedAt} TEXT NOT NULL,
                  ${DatabaseConstants.colUserUpdatedAt} TEXT NOT NULL
                );
              ''');

            await db.execute('''
                CREATE TABLE ${DatabaseConstants.tableVehicles} (
                  ${DatabaseConstants.colVehicleId} TEXT PRIMARY KEY,
                  ${DatabaseConstants.colVehicleNickname} TEXT NOT NULL,
                  ${DatabaseConstants.colVehicleManufacturer} TEXT,
                  ${DatabaseConstants.colVehicleModel} TEXT,
                  ${DatabaseConstants.colVehicleYear} INTEGER,
                  ${DatabaseConstants.colVehiclePlateNumber} TEXT,
                  ${DatabaseConstants.colVehicleOilIntervalKm} INTEGER NOT NULL,
                  ${DatabaseConstants.colVehicleOilType} TEXT,
                  ${DatabaseConstants.colVehicleNotes} TEXT,
                  ${DatabaseConstants.colVehicleCreatedAt} TEXT NOT NULL,
                  ${DatabaseConstants.colVehicleUpdatedAt} TEXT NOT NULL
                );
              ''');

            await db.execute('''
                CREATE TABLE ${DatabaseConstants.tableOdometerReadings} (
                  ${DatabaseConstants.colOdometerId} TEXT PRIMARY KEY,
                  ${DatabaseConstants.colOdometerVehicleId} TEXT NOT NULL,
                  ${DatabaseConstants.colOdometerReadingKm} INTEGER NOT NULL,
                  ${DatabaseConstants.colOdometerReadingDate} TEXT NOT NULL,
                  ${DatabaseConstants.colOdometerRecordedAt} TEXT NOT NULL,
                  ${DatabaseConstants.colOdometerNotes} TEXT,
                  ${DatabaseConstants.colOdometerCorrectionOfId} TEXT
                );
              ''');

            await db.execute('''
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
                  ${DatabaseConstants.colMaintenanceNextOilIntervalKm} INTEGER,
                  ${DatabaseConstants.colMaintenanceNotes} TEXT,
                  ${DatabaseConstants.colMaintenanceCreatedAt} TEXT NOT NULL,
                  ${DatabaseConstants.colMaintenanceUpdatedAt} TEXT NOT NULL
                );
              ''');

            await db.execute('''
                CREATE TABLE ${DatabaseConstants.tableAppSettings} (
                  ${DatabaseConstants.colSettingKey} TEXT PRIMARY KEY,
                  ${DatabaseConstants.colSettingValue} TEXT NOT NULL,
                  ${DatabaseConstants.colSettingUpdatedAt} TEXT NOT NULL
                );
              ''');

            // إدخال بيانات v1 للعميل
            final nowIso = DateTime.now().toIso8601String();
            await db.insert(DatabaseConstants.tableAppSettings, {
              DatabaseConstants.colSettingKey: 'default_currency',
              DatabaseConstants.colSettingValue: 'SAR',
              DatabaseConstants.colSettingUpdatedAt: nowIso,
            });

            await db.insert(DatabaseConstants.tableVehicles, {
              DatabaseConstants.colVehicleId: 'v1_car_customer',
              DatabaseConstants.colVehicleNickname: 'تويوتا كامري 2018',
              DatabaseConstants.colVehicleManufacturer: 'تويوتا',
              DatabaseConstants.colVehicleModel: 'كامري',
              DatabaseConstants.colVehicleYear: 2018,
              DatabaseConstants.colVehiclePlateNumber: 'أ ب ج 1111',
              DatabaseConstants.colVehicleOilIntervalKm: 5000,
              DatabaseConstants.colVehicleOilType: '10W-30',
              DatabaseConstants.colVehicleNotes:
                  'سيارة العميل من الإصدار الأول',
              DatabaseConstants.colVehicleCreatedAt: nowIso,
              DatabaseConstants.colVehicleUpdatedAt: nowIso,
            });

            await db.insert(DatabaseConstants.tableMaintenanceRecords, {
              DatabaseConstants.colMaintenanceId: 'maint_v1_record_1',
              DatabaseConstants.colMaintenanceVehicleId: 'v1_car_customer',
              DatabaseConstants.colMaintenanceCategory: 'زيت المحرك',
              DatabaseConstants.colMaintenanceTitle: 'تغيير زيت مكينة',
              DatabaseConstants.colMaintenanceServiceDate: nowIso,
              DatabaseConstants.colMaintenanceOdometerKm: 75000,
              DatabaseConstants.colMaintenancePartsCostMinor: 12000,
              DatabaseConstants.colMaintenanceLaborCostMinor: 3000,
              DatabaseConstants.colMaintenanceTotalCostMinor: 15000,
              DatabaseConstants.colMaintenanceCurrencyCode: 'SAR',
              DatabaseConstants.colMaintenanceCreatedAt: nowIso,
              DatabaseConstants.colMaintenanceUpdatedAt: nowIso,
            });
          },
        ),
      );

      await v1Db.close();

      // 2. التحقق من أن الملف حقيقي وبدون أي امتداد، وأن أول 15 بايت تبدأ بـ 'SQLite format 3'
      final customerFile = File(rawClientFilePath);
      expect(await customerFile.exists(), isTrue);
      expect(p.extension(rawClientFilePath), isEmpty);

      final headerBytes = await customerFile.openRead(0, 16).first;
      expect(
        String.fromCharCodes(headerBytes.take(15)),
        equals('SQLite format 3'),
      );

      // 3. تمرير الملف بدون امتداد إلى دالة الاستعادة الذكية
      final restoreSuccess = await backupRepo.restoreFromFile(customerFile);
      expect(restoreSuccess, isTrue);

      // 4. التحقق من سلامة البيانات وترقية المخطط تلقائياً
      final vehicleRepo = VehicleRepository(AppDatabase.instance);
      final maintenanceRepo = MaintenanceRepository(AppDatabase.instance);
      final docsRepo = DocumentsRepository(AppDatabase.instance);

      final vehicles = await vehicleRepo.getAllVehicles();
      expect(vehicles.length, equals(1));
      expect(vehicles.first.id, equals('v1_car_customer'));
      expect(vehicles.first.nickname, equals('تويوتا كامري 2018'));
      expect(vehicles.first.imagePath, isNull); // العمود تمت إضافته بدون أخطاء

      final maintRecords = await maintenanceRepo.getMaintenanceRecords(
        'v1_car_customer',
      );
      expect(maintRecords.length, equals(1));
      expect(maintRecords.first.title, equals('تغيير زيت مكينة'));
      expect(maintRecords.first.invoiceImagePath, isNull);

      // التأكد من أن جدول documents تم إنشاؤه تلقائياً وقابل للاستخدام بعد استعادة ملف v1
      final docs = await docsRepo.getAllDocuments();
      expect(docs, isEmpty);

      // إضافة وثيقة جديدة للتأكد من عمل المخطط المحدث بسلاسة
      await docsRepo.insertDocument(
        DocumentModel(
          id: 'new_doc_after_v1_restore',
          vehicleId: 'v1_car_customer',
          documentType: DocumentType.insurance,
          driverName: 'عميل My Cars',
          expiryDate: DateTime(2027, 1, 1),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      final docsAfterAdd = await docsRepo.getAllDocuments();
      expect(docsAfterAdd.length, equals(1));
      expect(docsAfterAdd.first.driverName, equals('عميل My Cars'));
    });
  });
}
