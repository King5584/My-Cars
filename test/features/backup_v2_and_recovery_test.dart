import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:my_cars/core/constants/database_constants.dart';
import 'package:my_cars/core/services/backup_metadata_store.dart';
import 'package:my_cars/core/utils/image_path_helper.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/models/backup_manifest_model.dart';
import 'package:my_cars/data/models/document_model.dart';
import 'package:my_cars/data/models/maintenance_image_model.dart';
import 'package:my_cars/data/models/maintenance_item_model.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/data/repositories/backup_repository.dart';
import 'package:my_cars/data/repositories/documents_repository.dart';
import 'package:my_cars/data/repositories/maintenance_repository.dart';
import 'package:my_cars/data/repositories/odometer_repository.dart';
import 'package:my_cars/data/repositories/vehicle_repository.dart';

class _TestPathProvider extends PathProviderPlatform {
  final Directory tempDir;
  final Directory appDocsDir;

  _TestPathProvider({required this.tempDir, required this.appDocsDir});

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
    SharedPreferences.setMockInitialValues({});
    testRoot = await Directory.systemTemp.createTemp('my_cars_backup_v2_test_');
    tempDir = Directory(p.join(testRoot.path, 'temp'))..createSync();
    docsDir = Directory(p.join(testRoot.path, 'docs'))..createSync();
    databasesDir = Directory(p.join(testRoot.path, 'databases'))..createSync();

    PathProviderPlatform.instance = _TestPathProvider(
      tempDir: tempDir,
      appDocsDir: docsDir,
    );
    await databaseFactoryFfi.setDatabasesPath(databasesDir.path);
    await AppDatabase.instance.close();
    AppDatabase.setDatabaseForTesting(null);
    await ImagePathHelper.init();

    backupRepo = BackupRepository();
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    AppDatabase.setDatabaseForTesting(null);
    if (await testRoot.exists()) {
      await testRoot.delete(recursive: true);
    }
  });

  group('Backup Format v2, Integrity Validator, Safe Restore & Auto-Backup', () {
    test(
      'full round-trip: vehicle + multi-item maintenance + 3 invoice images + document + corrected odometer -> Backup v2 -> Clean Restore',
      () async {
        final vehicleRepo = VehicleRepository(AppDatabase.instance);
        final maintRepo = MaintenanceRepository(AppDatabase.instance);
        final odoRepo = OdometerRepository(AppDatabase.instance);
        final docRepo = DocumentsRepository(AppDatabase.instance);
        final now = DateTime(2026, 6, 15, 10, 0);

        // 1. إنشاء سيارة وقراءة عداد + تصحيحها
        final vehicle = VehicleModel(
          id: 'veh_rt_1',
          nickname: 'كامري 2023',
          manufacturer: 'تويوتا',
          model: 'كامري',
          year: 2023,
          plateNumber: 'KSA-999',
          oilIntervalKm: 5000,
          oilType: '5W-30',
          createdAt: now,
          updatedAt: now,
        );
        await vehicleRepo.addVehicle(vehicle: vehicle, initialOdometerKm: 10000);
        await odoRepo.addReading(
          vehicleId: vehicle.id,
          readingKm: 15000,
          readingDate: now,
          notes: 'قراءة أصلية',
        );
        final readingsBefore = await odoRepo.getReadings(vehicle.id);
        final corrRes = await odoRepo.correctReading(
          originalReadingId: readingsBefore.first.id,
          vehicleId: vehicle.id,
          newReadingKm: 15200,
          reason: 'تصحيح خطأ إدخال',
        );
        expect(corrRes.success, isTrue);

        // 2. إنشاء 3 صور فواتير + صورة وثيقة في app_media/
        final invPaths = <String>[];
        for (int i = 1; i <= 3; i++) {
          final src = File(p.join(tempDir.path, 'inv_$i.jpg'));
          await src.writeAsBytes(utf8.encode('FAKE_INVOICE_IMAGE_DATA_$i'));
          final savedRel = await ImagePathHelper.saveImage(
            src.path,
            categoryFolderName: ImagePathHelper.folderInvoices,
            prefix: 'inv_$i',
          );
          expect(savedRel, isNotNull);
          invPaths.add(savedRel!);
        }

        final docSrc = File(p.join(tempDir.path, 'doc_ins.jpg'));
        await docSrc.writeAsBytes(utf8.encode('FAKE_DOC_IMAGE_DATA'));
        final savedDocImg = await ImagePathHelper.saveImage(
          docSrc.path,
          categoryFolderName: ImagePathHelper.folderDocuments,
          prefix: 'doc',
        );
        expect(savedDocImg, isNotNull);

        // 3. تسجيل زيارة صيانة واحدة مع 3 أعمال إضافية و3 صور فواتير
        final record = MaintenanceRecordModel(
          id: 'maint_rt_1',
          vehicleId: vehicle.id,
          category: 'oil_change',
          title: 'تغيير زيت المحرك',
          serviceDate: now,
          odometerKm: 15200,
          partsCostMinor: 30000,
          laborCostMinor: 5000,
          totalCostMinor: 35000,
          currencyCode: 'SAR',
          oilType: '5W-30',
          nextOilIntervalKm: 5000,
          invoiceImagePath: invPaths.first,
          items: [
            MaintenanceItemModel(
              id: 'item_1',
              maintenanceRecordId: 'maint_rt_1',
              category: 'oil_filter',
              title: 'فلتر زيت',
              partsCostMinor: 4000,
              laborCostMinor: 0,
              totalCostMinor: 4000,
              sortOrder: 0,
              createdAt: now,
              updatedAt: now,
            ),
            MaintenanceItemModel(
              id: 'item_2',
              maintenanceRecordId: 'maint_rt_1',
              category: 'air_filter',
              title: 'فلتر هواء',
              partsCostMinor: 6000,
              laborCostMinor: 0,
              totalCostMinor: 6000,
              sortOrder: 1,
              createdAt: now,
              updatedAt: now,
            ),
            MaintenanceItemModel(
              id: 'item_3',
              maintenanceRecordId: 'maint_rt_1',
              category: 'brakes',
              title: 'فحص الفرامل',
              partsCostMinor: 0,
              laborCostMinor: 0,
              totalCostMinor: 0,
              sortOrder: 2,
              createdAt: now,
              updatedAt: now,
            ),
          ],
          images: [
            for (int i = 0; i < invPaths.length; i++)
              MaintenanceImageModel(
                id: 'img_rt_$i',
                maintenanceRecordId: 'maint_rt_1',
                imagePath: invPaths[i],
                sortOrder: i,
                createdAt: now,
              ),
          ],
          createdAt: now,
          updatedAt: now,
        );
        await maintRepo.addMaintenanceRecord(record);

        await docRepo.insertDocument(
          DocumentModel(
            id: 'doc_rt_1',
            vehicleId: vehicle.id,
            documentType: DocumentType.insurance,
            driverName: 'سالم',
            expiryDate: DateTime(2027, 6, 15),
            imagePath: savedDocImg,
            createdAt: now,
            updatedAt: now,
          ),
        );

        // 4. إنشاء نسخة Backup Format v2
        final backupZip = await backupRepo.createBackup(isManual: true);
        expect(backupZip, isNotNull);
        expect(await backupZip!.exists(), isTrue);

        // فحص محتويات الأرشيف والـ manifest
        final archive = ZipDecoder().decodeBytes(await backupZip.readAsBytes());
        final manifestEntry = archive.firstWhere(
          (f) => f.name == 'manifest.json',
        );
        final manifest = BackupManifestModel.fromJson(
          jsonDecode(utf8.decode(manifestEntry.content as List<int>))
              as Map<String, dynamic>,
        );
        expect(manifest.backupFormatVersion, 2);
        expect(manifest.databaseVersion, DatabaseConstants.databaseVersion);
        expect(manifest.databaseFile, 'database/my_cars.db');
        expect(manifest.databaseChecksum.length, 64);
        expect(manifest.mediaCount, 4);
        expect(manifest.mediaFiles.length, 4);

        // 5. محاكاة هاتف جديد نظيف (مسح القاعدة والصور)
        await AppDatabase.instance.deleteDatabaseFile();
        final mediaDir = await ImagePathHelper.mediaDirectory;
        if (await mediaDir.exists()) {
          await mediaDir.delete(recursive: true);
        }
        await ImagePathHelper.init();

        // 6. استعادة النسخة عبر Staged Restore Pipeline
        final restoreResult = await backupRepo.restoreFromFileDetailed(backupZip);
        expect(restoreResult.success, isTrue);
        expect(restoreResult.formatVersion, 2);
        expect(restoreResult.containsMedia, isTrue);
        expect(restoreResult.restoredMediaCount, 4);

        // 7. التحقق من مطابقة البيانات والصور بعد الاستعادة
        final restoredVehicles = await vehicleRepo.getAllVehicles();
        expect(restoredVehicles.length, 1);
        expect(restoredVehicles.first.nickname, 'كامري 2023');

        final restoredMaint = await maintRepo.getMaintenanceRecords(vehicle.id);
        expect(restoredMaint.length, 1);
        expect(restoredMaint.first.totalCostMinor, 35000); // لا تضاعف في التكلفة
        expect(restoredMaint.first.items.length, 3);
        expect(restoredMaint.first.images.length, 3);
        for (int i = 0; i < 3; i++) {
          expect(restoredMaint.first.images[i].sortOrder, i);
          final resolved = ImagePathHelper.resolveSync(
            restoredMaint.first.images[i].imagePath,
          );
          expect(resolved, isNotNull);
          expect(File(resolved!).existsSync(), isTrue);
        }

        final restoredDocs = await docRepo.getAllDocuments();
        expect(restoredDocs.length, 1);
        final resolvedDoc = ImagePathHelper.resolveSync(
          restoredDocs.first.imagePath,
        );
        expect(resolvedDoc, isNotNull);
        expect(File(resolvedDoc!).existsSync(), isTrue);

        final latestOdo = await odoRepo.getLatestReading(vehicle.id);
        expect(latestOdo?.readingKm, 15200);
      },
    );

    test(
      'rejects corrupted checksum ZIP, ZIP Slip archive, and future DB version while preserving live customer data',
      () async {
        final vehicleRepo = VehicleRepository(AppDatabase.instance);
        final now = DateTime(2026, 6, 15);
        await vehicleRepo.addVehicle(
          vehicle: VehicleModel(
            id: 'v_live',
            nickname: 'سيارة العميل الحية',
            oilIntervalKm: 5000,
            createdAt: now,
            updatedAt: now,
          ),
          initialOdometerKm: 20000,
        );

        // أ) إنشاء نسخة صالحة ثم التلاعب بقاعدة البيانات داخلها لإفساد SHA-256
        final validZip = await backupRepo.createBackup(isManual: true);
        expect(validZip, isNotNull);
        final decoded = ZipDecoder().decodeBytes(await validZip!.readAsBytes());
        final tamperedArchive = Archive();
        for (final f in decoded) {
          if (f.name == 'database/my_cars.db') {
            final bytes = List<int>.from(f.content as List<int>);
            bytes[bytes.length - 1] = bytes[bytes.length - 1] ^ 0xFF;
            tamperedArchive.addFile(ArchiveFile(f.name, bytes.length, bytes));
          } else {
            tamperedArchive.addFile(f);
          }
        }
        final tamperedZip = File(p.join(tempDir.path, 'tampered.zip'));
        await tamperedZip.writeAsBytes(ZipEncoder().encode(tamperedArchive));

        final resTampered = await backupRepo.restoreFromFileDetailed(tamperedZip);
        expect(resTampered.success, isFalse);
        expect(resTampered.errorMessage, contains('Checksum'));

        // ب) اختبار منع ZIP Slip
        final slipArchive = Archive()
          ..addFile(ArchiveFile('../evil.txt', 4, utf8.encode('evil')));
        final slipZip = File(p.join(tempDir.path, 'slip.zip'));
        await slipZip.writeAsBytes(ZipEncoder().encode(slipArchive));

        final resSlip = await backupRepo.restoreFromFileDetailed(slipZip);
        expect(resSlip.success, isFalse);

        // ج) اختبار رفض قاعدة بيانات أحدث من إصدار التطبيق (user_version = 99)
        final futureDbPath = p.join(tempDir.path, 'future_v99.db');
        final fDb = await databaseFactoryFfi.openDatabase(
          futureDbPath,
          options: OpenDatabaseOptions(
            version: 99,
            onCreate: (db, v) async {
              await db.execute(
                'CREATE TABLE user_profile (id TEXT PRIMARY KEY);',
              );
            },
          ),
        );
        await fDb.close();
        final resFuture = await backupRepo.restoreFromFileDetailed(
          File(futureDbPath),
        );
        expect(resFuture.success, isFalse);
        expect(resFuture.errorMessage, contains('99'));

        // التحقق أن قاعدة بيانات العميل الحية لم تتأثر مطلقاً بكل المحاولات الفاشلة
        final liveVehicles = await vehicleRepo.getAllVehicles();
        expect(liveVehicles.length, 1);
        expect(liveVehicles.first.id, 'v_live');
      },
    );

    test(
      'auto-backup skips when no data changed, runs when dirty, and retention keeps max 7 auto backups without deleting manual backups',
      () async {
        final vehicleRepo = VehicleRepository(AppDatabase.instance);
        final now = DateTime(2026, 6, 15);
        await vehicleRepo.addVehicle(
          vehicle: VehicleModel(
            id: 'v_auto',
            nickname: 'سيارة الاختبار',
            oilIntervalKm: 5000,
            createdAt: now,
            updatedAt: now,
          ),
          initialOdometerKm: 1000,
        );

        // أول تشغيل للنسخ التلقائي يجب أن ينشئ نسخة (لعدم وجود نسخة سابقة)
        final firstAuto = await backupRepo.runAutoBackupIfNeeded();
        expect(firstAuto, isNotNull);

        // التشغيل الثاني مباشرة دون أي تعديل على البيانات يجب أن يُتخطى
        final secondAuto = await backupRepo.runAutoBackupIfNeeded(
          now: DateTime.now().add(const Duration(days: 2)),
        );
        expect(secondAuto, isNull);

        // تعديل بيانات -> يجب أن يعمل النسخ التلقائي بعد 24 ساعة
        await BackupMetadataStore.markDataChanged(
          at: DateTime.now().add(const Duration(seconds: 2)),
        );
        final thirdAuto = await backupRepo.runAutoBackupIfNeeded(
          now: DateTime.now().add(const Duration(days: 2)),
        );
        expect(thirdAuto, isNotNull);

        // اختبار سياسة الاحتفاظ: 9 نسخ تلقائية + 2 يدوية => تبقى 7 تلقائية و2 يدوية
        final backupsDir = await backupRepo.getMyCarsBackupsDirectory();
        for (int i = 0; i < 9; i++) {
          final f = File(p.join(backupsDir.path, 'backup_auto_2026-06-0${i}_10-00-00.zip'));
          await f.writeAsBytes(utf8.encode('auto_$i'));
        }
        for (int i = 0; i < 2; i++) {
          final f = File(p.join(backupsDir.path, 'backup_manual_2026-06-0${i}_10-00-00.zip'));
          await f.writeAsBytes(utf8.encode('manual_$i'));
        }
        await backupRepo.applyRetentionPolicy(backupsDir);

        final remaining = backupsDir
            .listSync()
            .whereType<File>()
            .map((e) => p.basename(e.path))
            .toList();
        final remainingAuto = remaining
            .where((n) => n.startsWith('backup_auto_'))
            .toList();
        final remainingManual = remaining
            .where((n) => n.startsWith('backup_manual_'))
            .toList();

        expect(remainingAuto.length, BackupRepository.maxDailyAutoBackups);
        expect(remainingManual.length, 2);
      },
    );

    test(
      'restoring raw legacy .db file succeeds and accurately reports containsMedia = false',
      () async {
        final vehicleRepo = VehicleRepository(AppDatabase.instance);
        final now = DateTime(2026, 6, 15);
        await vehicleRepo.addVehicle(
          vehicle: VehicleModel(
            id: 'v_raw',
            nickname: 'سيارة ملف خام',
            oilIntervalKm: 5000,
            createdAt: now,
            updatedAt: now,
          ),
          initialOdometerKm: 5000,
        );
        await AppDatabase.instance.checkpoint();

        final rawCopy = File(p.join(tempDir.path, 'legacy_export.db'));
        final liveDb = File(p.join(databasesDir.path, DatabaseConstants.databaseName));
        await liveDb.copy(rawCopy.path);

        await AppDatabase.instance.deleteDatabaseFile();

        final res = await backupRepo.restoreFromFileDetailed(rawCopy);
        expect(res.success, isTrue);
        expect(res.containsMedia, isFalse);
        expect(res.restoredMediaCount, 0);

        final restored = await vehicleRepo.getAllVehicles();
        expect(restored.length, 1);
        expect(restored.first.id, 'v_raw');
      },
    );
  });
}
