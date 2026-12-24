import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cars/core/constants/database_constants.dart';
import 'package:my_cars/core/services/backup_metadata_store.dart';
import 'package:my_cars/core/services/external_backup_storage_service.dart';
import 'package:my_cars/core/utils/image_path_helper.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/models/backup_manifest_model.dart';
import 'package:my_cars/data/models/maintenance_image_model.dart';
import 'package:my_cars/data/models/maintenance_item_model.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/data/repositories/backup_repository.dart';
import 'package:my_cars/data/repositories/maintenance_repository.dart';
import 'package:my_cars/data/repositories/vehicle_repository.dart';
import 'package:my_cars/features/backup/presentation/screens/backup_screen.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestPathProvider extends PathProviderPlatform {
  final String docsPath;
  final String tempPath;
  _TestPathProvider(this.docsPath, this.tempPath);

  @override
  Future<String?> getApplicationDocumentsPath() async => docsPath;

  @override
  Future<String?> getTemporaryPath() async => tempPath;
}

class _FakeExternalBackupStorageGateway
    implements ExternalBackupStorageGateway {
  final Directory externalDir;
  bool supported = true;
  bool hasPermission = true;
  bool directoryExists = true;
  bool canWrite = true;
  bool cancelDirectoryPick = false;
  bool cancelFilePick = false;
  bool cancelOneTimeSave = false;
  bool failWrite = false;
  bool failInsufficientStorage = false;
  bool failVerification = false;
  String? nextPickedFilePath;
  String? nextPickedFileDisplayName;
  String nextPickedUri =
      'content://com.android.externalstorage.documents/tree/primary%3ADocuments%2FMyCars';
  String nextPickedDisplayName = 'MyCars';
  final List<String> releasedUris = [];
  Completer<void>? saveDelayCompleter;

  _FakeExternalBackupStorageGateway(this.externalDir);

  @override
  bool get isSupportedPlatform => supported;

  @override
  Future<ExternalDirectoryPickResult> pickBackupDirectory() async {
    if (cancelDirectoryPick) {
      return ExternalDirectoryPickResult.cancelled();
    }
    return ExternalDirectoryPickResult(
      success: true,
      treeUri: nextPickedUri,
      displayName: nextPickedDisplayName,
    );
  }

  @override
  Future<ExternalDirectoryPermissionCheck> checkBackupDirectoryPermission(
    String treeUri,
  ) async {
    if (!directoryExists) {
      return const ExternalDirectoryPermissionCheck(
        hasPermission: false,
        exists: false,
        canWrite: false,
        reason: 'directory_unavailable',
      );
    }
    if (!hasPermission || !canWrite) {
      return const ExternalDirectoryPermissionCheck(
        hasPermission: false,
        exists: true,
        canWrite: false,
        reason: 'permission_lost',
      );
    }
    return ExternalDirectoryPermissionCheck(
      hasPermission: true,
      exists: true,
      canWrite: true,
      displayName: nextPickedDisplayName,
      reason: 'ok',
    );
  }

  @override
  Future<bool> releaseBackupDirectoryPermission(String treeUri) async {
    releasedUris.add(treeUri);
    return true;
  }

  @override
  Future<ExternalBackupSaveResult> saveBackupFile({
    required String treeUri,
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  }) async {
    if (saveDelayCompleter != null) {
      await saveDelayCompleter!.future;
    }
    if (!hasPermission || !canWrite) {
      return ExternalBackupSaveResult.permissionLost(
        'لم يعد التطبيق يملك إذن الوصول إلى المجلد',
      );
    }
    if (!directoryExists) {
      return ExternalBackupSaveResult.directoryUnavailable(
        'المجلد المختار غير متاح حالياً',
      );
    }
    if (failInsufficientStorage) {
      return ExternalBackupSaveResult.insufficientStorage(
        'المساحة التخزينية غير كافية لحفظ النسخة الاحتياطية',
      );
    }
    if (failWrite) {
      return ExternalBackupSaveResult.failed(
        'تعذر حفظ النسخة الاحتياطية في المجلد المختار',
      );
    }
    if (failVerification) {
      return ExternalBackupSaveResult.failed(
        'تعذر التحقق من سلامة الملف بعد الحفظ',
      );
    }

    if (!await externalDir.exists()) {
      await externalDir.create(recursive: true);
    }
    final src = File(sourcePath);
    final dest = File(p.join(externalDir.path, fileName));
    await src.copy(dest.path);
    final size = await dest.length();
    return ExternalBackupSaveResult(
      success: true,
      fileUri: 'content://fake/$fileName',
      fileName: fileName,
      sizeBytes: size,
      verified: true,
    );
  }

  @override
  Future<ExternalBackupSaveResult> saveBackupToPublicDocuments({
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  }) async {
    return saveBackupFile(
      treeUri: 'mediastore://documents/MyCars_Backups',
      sourcePath: sourcePath,
      fileName: fileName,
      mimeType: mimeType,
    );
  }

  @override
  Future<ExternalBackupSaveResult> saveBackupOneTimeWithPicker({
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  }) async {
    if (cancelOneTimeSave) {
      return ExternalBackupSaveResult.cancelled();
    }
    return saveBackupFile(
      treeUri: 'content://onetime/custom',
      sourcePath: sourcePath,
      fileName: fileName,
      mimeType: mimeType,
    );
  }

  @override
  Future<ExternalBackupFilePickResult> pickBackupFile() async {
    if (cancelFilePick || nextPickedFilePath == null) {
      return ExternalBackupFilePickResult.cancelled();
    }
    final f = File(nextPickedFilePath!);
    return ExternalBackupFilePickResult(
      success: true,
      tempFilePath: f.path,
      displayName: nextPickedFileDisplayName ?? p.basename(f.path),
      sizeBytes: await f.exists() ? await f.length() : 0,
    );
  }

  @override
  Future<List<ExternalBackupFileEntry>> listBackupFiles(String treeUri) async {
    if (!await externalDir.exists()) return const [];
    final entries = <ExternalBackupFileEntry>[];
    for (final entity in externalDir.listSync()) {
      if (entity is File) {
        final name = p.basename(entity.path);
        if (BackupRepository.isOwnedBackupFileName(name)) {
          entries.add(
            ExternalBackupFileEntry(
              name: name,
              uri: 'content://fake/$name',
              sizeBytes: entity.lengthSync(),
              lastModified: entity.lastModifiedSync(),
            ),
          );
        }
      }
    }
    return entries;
  }

  @override
  Future<bool> deleteBackupFile({
    required String fileUri,
    required String expectedName,
  }) async {
    if (!BackupRepository.isOwnedBackupFileName(expectedName)) return false;
    final f = File(p.join(externalDir.path, expectedName));
    if (await f.exists()) {
      await f.delete();
      return true;
    }
    return false;
  }
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory sandboxDir;
  late Directory docsDir;
  late Directory tempDir;
  late Directory dbDir;
  late Directory externalDir;
  late _FakeExternalBackupStorageGateway fakeGateway;
  late BackupRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sandboxDir = await Directory.systemTemp.createTemp('my_cars_saf_test_');
    docsDir = Directory(p.join(sandboxDir.path, 'docs'))..createSync();
    tempDir = Directory(p.join(sandboxDir.path, 'temp'))..createSync();
    dbDir = Directory(p.join(sandboxDir.path, 'dbs'))..createSync();
    externalDir = Directory(p.join(sandboxDir.path, 'external'))..createSync();

    PathProviderPlatform.instance = _TestPathProvider(
      docsDir.path,
      tempDir.path,
    );
    await databaseFactoryFfi.setDatabasesPath(dbDir.path);
    await AppDatabase.instance.close();
    await ImagePathHelper.init();

    fakeGateway = _FakeExternalBackupStorageGateway(externalDir);
    repo = BackupRepository(null, fakeGateway);
  });

  tearDown(() async {
    await AppDatabase.instance.close();
    if (await sandboxDir.exists()) {
      try {
        await sandboxDir.delete(recursive: true);
      } catch (_) {}
    }
  });

  Future<void> seedMultiVehicleAndMaintenanceData() async {
    await AppDatabase.instance.database;
    final vehicleRepo = VehicleRepository(AppDatabase.instance);
    final maintenanceRepo = MaintenanceRepository(AppDatabase.instance);
    final now = DateTime(2026, 6, 15, 10, 0);

    await vehicleRepo.addVehicle(
      vehicle: VehicleModel(
        id: 'veh_ext_1',
        nickname: 'تويوتا كامري',
        manufacturer: 'تويوتا',
        model: 'كامري',
        year: 2022,
        plateNumber: 'KSA-101',
        oilIntervalKm: 5000,
        oilType: '5W-30',
        createdAt: now,
        updatedAt: now,
      ),
      initialOdometerKm: 45000,
    );
    await vehicleRepo.addVehicle(
      vehicle: VehicleModel(
        id: 'veh_ext_2',
        nickname: 'هيونداي سوناتا',
        manufacturer: 'هيونداي',
        model: 'سوناتا',
        year: 2021,
        plateNumber: 'KSA-202',
        oilIntervalKm: 5000,
        oilType: '5W-30',
        createdAt: now,
        updatedAt: now,
      ),
      initialOdometerKm: 28000,
    );

    final mediaDir = await ImagePathHelper.mediaDirectory;
    final img1 = File(p.join(mediaDir.path, 'inv_1.jpg'))
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
    final img2 = File(p.join(mediaDir.path, 'inv_2.jpg'))
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, 5, 6, 7, 8]);

    await maintenanceRepo.addMaintenanceRecord(
      MaintenanceRecordModel(
        id: 'maint_ext_1',
        vehicleId: 'veh_ext_1',
        category: 'oil_change',
        title: 'صيانة شاملة',
        serviceDate: now,
        odometerKm: 45000,
        partsCostMinor: 30000,
        laborCostMinor: 10000,
        totalCostMinor: 40000,
        currencyCode: 'SAR',
        invoiceImagePath: p.basename(img1.path),
        createdAt: now,
        updatedAt: now,
        items: [
          MaintenanceItemModel(
            id: 'item_ext_1',
            maintenanceRecordId: 'maint_ext_1',
            category: 'oil_filter',
            title: 'فلتر زيت أصلي',
            partsCostMinor: 5000,
            laborCostMinor: 0,
            totalCostMinor: 5000,
            sortOrder: 0,
            createdAt: now,
            updatedAt: now,
          ),
          MaintenanceItemModel(
            id: 'item_ext_2',
            maintenanceRecordId: 'maint_ext_1',
            category: 'air_filter',
            title: 'فلتر هواء',
            partsCostMinor: 8000,
            laborCostMinor: 0,
            totalCostMinor: 8000,
            sortOrder: 1,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        images: [
          MaintenanceImageModel(
            id: 'img_ext_1',
            maintenanceRecordId: 'maint_ext_1',
            imagePath: p.basename(img1.path),
            sortOrder: 0,
            createdAt: now,
          ),
          MaintenanceImageModel(
            id: 'img_ext_2',
            maintenanceRecordId: 'maint_ext_1',
            imagePath: p.basename(img2.path),
            sortOrder: 1,
            createdAt: now,
          ),
        ],
      ),
    );
  }

  group('Unit Tests: External Backup Naming, Ownership & Validation', () {
    test('generates standard filename and prevents same-second collision', () {
      final dt = DateTime(2026, 12, 24, 16, 30, 45);
      final name1 = BackupRepository.generateExternalBackupFileName(now: dt);
      expect(name1, 'MyCars_Backup_2026-12-24_16-30-45.zip');

      final name2 = BackupRepository.generateExternalBackupFileName(
        now: dt,
        existingNames: {name1},
      );
      expect(name2, 'MyCars_Backup_2026-12-24_16-30-45_2.zip');

      final name3 = BackupRepository.generateExternalBackupFileName(
        now: dt,
        existingNames: {name1, name2},
      );
      expect(name3, 'MyCars_Backup_2026-12-24_16-30-45_3.zip');
    });

    test('isOwnedBackupFileName accepts only My Cars ZIP patterns', () {
      expect(
        BackupRepository.isOwnedBackupFileName(
          'MyCars_Backup_2026-12-24_10-00-00.zip',
        ),
        isTrue,
      );
      expect(
        BackupRepository.isOwnedBackupFileName(
          'backup_manual_2026-12-24_10-00-00.zip',
        ),
        isTrue,
      );
      expect(BackupRepository.isOwnedBackupFileName('photos.zip'), isFalse);
      expect(BackupRepository.isOwnedBackupFileName('notes.txt'), isFalse);
      expect(
        BackupRepository.isOwnedBackupFileName('MyCars_Backup_temp.tmp'),
        isFalse,
      );
    });

    test('inspectBackupFile rejects corrupt ZIP file', () async {
      final corruptZip = File(p.join(tempDir.path, 'corrupt.zip'))
        ..writeAsBytesSync([0x50, 0x4B, 0x03, 0x04, 0x00, 0x99]);

      final preview = await repo.inspectBackupFile(corruptZip);
      expect(preview.isCompatible, isFalse);
      expect(preview.errorMessage, isNotNull);
    });

    test(
      'inspectBackupFile rejects future unsupported format version',
      () async {
        final archive = Archive();
        final futureManifest = utf8.encode(
          jsonEncode({
            'backupFormatVersion': 99,
            'appName': 'My Cars',
            'appVersion': '9.0.0',
            'databaseVersion': DatabaseConstants.databaseVersion,
            'createdAt': DateTime.now().toIso8601String(),
            'backupType': 'manual',
            'databaseFile': 'database/my_cars.db',
            'databaseChecksum': 'abc',
          }),
        );
        archive.addFile(
          ArchiveFile('manifest.json', futureManifest.length, futureManifest),
        );
        final zipFile = File(p.join(tempDir.path, 'future.zip'))
          ..writeAsBytesSync(ZipEncoder().encode(archive));

        final preview = await repo.inspectBackupFile(zipFile);
        expect(preview.isCompatible, isFalse);
        expect(preview.errorMessage, contains('99'));
      },
    );

    test('SAF URI is never exported into manifest safe preferences', () async {
      await seedMultiVehicleAndMaintenanceData();
      await repo.pickAndSaveExternalDirectory();

      final zip = await repo.createBackup(isManual: true);
      expect(zip, isNotNull);

      final archive = ZipDecoder().decodeBytes(await zip!.readAsBytes());
      final manifestEntry = archive.firstWhere(
        (f) => f.name == 'manifest.json',
      );
      final manifestJson = jsonDecode(
        utf8.decode(manifestEntry.content as List<int>),
      ) as Map<String, dynamic>;
      final prefsMap =
          manifestJson['preferences'] as Map<String, dynamic>? ?? {};

      expect(
        prefsMap.containsKey(BackupMetadataStore.keyExternalBackupTreeUri),
        isFalse,
      );
      expect(
        prefsMap.containsKey(BackupMetadataStore.keyExternalBackupDisplayName),
        isFalse,
      );
    });
  });

  group('Repository Tests: External SAF Backup, Recovery & Safety Policy', () {
    test('fixed default directory is always connected to Documents/MyCars_Backups', () async {
      final info = await repo.getExternalDirectoryInfo();
      expect(info.status, ExternalDirectoryStatus.connected);
      expect(
        info.displayName,
        ExternalBackupStorageGateway.defaultPublicDocumentsFolderName,
      );
    });

    test('one-time external backup supports custom location and cancellation without changing default folder', () async {
      await seedMultiVehicleAndMaintenanceData();

      fakeGateway.cancelOneTimeSave = true;
      final cancelled = await repo.createOneTimeExternalBackup();
      expect(cancelled.isCancelled, isTrue);
      expect(cancelled.success, isFalse);
      fakeGateway.cancelOneTimeSave = false;

      final saved = await repo.createOneTimeExternalBackup();
      expect(saved.success, isTrue);
      expect(saved.verified, isTrue);

      final info = await repo.getExternalDirectoryInfo();
      expect(
        info.displayName,
        ExternalBackupStorageGateway.defaultPublicDocumentsFolderName,
      );
    });

    test('creates verified external backup in fixed Documents/MyCars_Backups, preserves internal backups, and updates metadata only on success', () async {
      await seedMultiVehicleAndMaintenanceData();

      // Create an internal backup first
      final internalZip = await repo.createBackup(isManual: true);
      expect(internalZip, isNotNull);

      final extRes = await repo.createExternalBackup();
      expect(extRes.success, isTrue);
      expect(extRes.verified, isTrue);
      expect(extRes.sizeBytes, greaterThan(0));
      expect(extRes.fileName, startsWith('MyCars_Backup_'));

      // File exists in external folder and passes integrity validation
      final savedExternalFile = File(
        p.join(externalDir.path, extRes.fileName!),
      );
      expect(await savedExternalFile.exists(), isTrue);

      final preview = await repo.inspectBackupFile(savedExternalFile);
      expect(preview.isCompatible, isTrue);
      expect(preview.vehicleCount, 2);
      expect(preview.mediaCount, 2);
      expect(preview.databaseVersion, DatabaseConstants.databaseVersion);

      // Internal backup is completely preserved
      expect(await internalZip!.exists(), isTrue);

      // External metadata updated
      final status = await repo.getBackupStatusSnapshot();
      expect(
        status.externalDirectory.status,
        ExternalDirectoryStatus.connected,
      );
      expect(
        status.externalDirectory.displayName,
        ExternalBackupStorageGateway.defaultPublicDocumentsFolderName,
      );
      expect(status.externalDirectory.lastBackupAt, isNotNull);
      expect(status.externalDirectory.lastBackupSizeBytes, extRes.sizeBytes);
    });

    test('handles write failure, verification failure, and insufficient storage without touching previous backups or updating lastBackupAt', () async {
      await seedMultiVehicleAndMaintenanceData();

      // Save first good external backup + unrelated user file
      final firstRes = await repo.createExternalBackup();
      expect(firstRes.success, isTrue);
      final firstFile = File(p.join(externalDir.path, firstRes.fileName!));
      final unrelatedFile = File(p.join(externalDir.path, 'user_doc.pdf'))
        ..writeAsStringSync('keep me');

      final statusBefore = await repo.getBackupStatusSnapshot();
      final timestampBefore = statusBefore.externalDirectory.lastBackupAt;

      // 1. Insufficient storage failure
      fakeGateway.failInsufficientStorage = true;
      final spaceRes = await repo.createExternalBackup();
      expect(spaceRes.success, isFalse);
      expect(spaceRes.insufficientStorage, isTrue);
      fakeGateway.failInsufficientStorage = false;

      // 2. Write failure
      fakeGateway.failWrite = true;
      final writeRes = await repo.createExternalBackup();
      expect(writeRes.success, isFalse);
      fakeGateway.failWrite = false;

      // 3. Verification failure
      fakeGateway.failVerification = true;
      final verifyRes = await repo.createExternalBackup();
      expect(verifyRes.success, isFalse);
      fakeGateway.failVerification = false;

      // Previous external backup & unrelated file are intact, timestamp unchanged
      expect(await firstFile.exists(), isTrue);
      expect(await unrelatedFile.exists(), isTrue);
      final statusAfter = await repo.getBackupStatusSnapshot();
      expect(statusAfter.externalDirectory.lastBackupAt, timestampBefore);
    });

    test('restores external backup with multi-vehicle, multi-item maintenance & multi-images, and aborts if safety backup fails', () async {
      await seedMultiVehicleAndMaintenanceData();
      await repo.pickAndSaveExternalDirectory();

      final extRes = await repo.createExternalBackup();
      expect(extRes.success, isTrue);
      final externalZip = File(p.join(externalDir.path, extRes.fileName!));

      // Abort policy: if safety backup fails, restore must NOT proceed
      repo.forceSafetyBackupFailure = true;
      final previewBlocked = await repo.inspectBackupFile(externalZip);
      final blockedRes = await repo.restoreFromPreview(previewBlocked);
      expect(blockedRes.success, isFalse);
      expect(blockedRes.errorMessage, contains('الوقائية'));
      repo.forceSafetyBackupFailure = false;

      // Clear all data to simulate fresh install / data wipe
      await AppDatabase.instance.clearAllData();
      final vehicleRepo = VehicleRepository(AppDatabase.instance);
      expect((await vehicleRepo.getAllVehicles()).length, 0);

      // Restore from external ZIP via preview pipeline
      final preview = await repo.inspectBackupFile(externalZip);
      expect(preview.isCompatible, isTrue);
      final restored = await repo.restoreFromPreview(preview);
      expect(restored.success, isTrue);
      expect(restored.restoredMediaCount, 2);

      // Verify vehicles, multi-item maintenance, and multi-images restored
      final vehicles = await vehicleRepo.getAllVehicles();
      expect(vehicles.length, 2);

      final maintenanceRepo = MaintenanceRepository(AppDatabase.instance);
      final records = await maintenanceRepo.getMaintenanceRecords('veh_ext_1');
      expect(records.length, 1);
      expect(records.first.items.length, 2);
      expect(records.first.images.length, 2);

      // Verify safety backup was created in internal backups directory
      final internalList = await repo.listInternalBackups();
      expect(internalList.any((b) => b.backupType == 'safety'), isTrue);
    });

    test('prevents concurrent backup operations', () async {
      await seedMultiVehicleAndMaintenanceData();
      await repo.pickAndSaveExternalDirectory();
      fakeGateway.saveDelayCompleter = Completer<void>();

      final firstFuture = repo.createExternalBackup();
      // Give first call a tick to acquire lock
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final secondRes = await repo.createExternalBackup();
      expect(secondRes.success, isFalse);
      expect(secondRes.errorMessage, contains('قيد التنفيذ'));

      fakeGateway.saveDelayCompleter!.complete();
      final firstRes = await firstFuture;
      expect(firstRes.success, isTrue);
    });
  });

  group('Widget Tests: BackupScreen External SAF UI & Import Preview', () {
    Widget buildApp(List<dynamic> overrides) {
      return ProviderScope(
        overrides: overrides.cast(),
        child: const MaterialApp(
          locale: Locale('ar'),
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: [Locale('ar')],
          home: BackupScreen(),
        ),
      );
    }

    testWidgets(
      'shows fixed Documents/MyCars_Backups folder, mandatory auto-backup badge, and one-time save button in RTL',
      (tester) async {
        await tester.pumpWidget(
          buildApp([
            backupStatusProvider.overrideWith(
              (ref) async => BackupStatusSnapshot(
                externalDirectory: ExternalDirectoryInfo(
                  status: ExternalDirectoryStatus.connected,
                  treeUri: 'mediastore://documents/MyCars_Backups',
                  displayName: ExternalBackupStorageGateway
                      .defaultPublicDocumentsFolderName,
                  lastBackupAt: DateTime(2026, 12, 24, 15, 30),
                  lastBackupSizeBytes: 256 * 1024,
                ),
              ),
            ),
          ]),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('النسخ الاحتياطي الخارجي (ذاكرة الهاتف)'),
          findsOneWidget,
        );
        expect(find.text('مجلد التطبيق المعتمد (ثابت)'), findsOneWidget);
        expect(find.text('Documents/MyCars_Backups'), findsOneWidget);
        expect(find.text('حفظ نسخة في الهاتف'), findsOneWidget);
        expect(find.text('حفظ نسخة في مكان آخر (لمرة واحدة)'), findsOneWidget);
        expect(find.text('تغيير المجلد'), findsNothing);
        expect(find.text('اختيار مجلد الحفظ'), findsNothing);
        expect(find.text('مفعّل تلقائياً'), findsOneWidget);
        expect(find.byType(Switch), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'tapping one-time external save button calls one-time picker and shows success feedback',
      (tester) async {
        final fakeRepo = _WidgetFakeBackupRepository(fakeGateway);

        await tester.pumpWidget(
          buildApp([
            externalBackupStorageGatewayProvider.overrideWithValue(fakeGateway),
            backupRepositoryProvider.overrideWithValue(fakeRepo),
            backupStatusProvider.overrideWith(
              (ref) async => const BackupStatusSnapshot(
                externalDirectory: ExternalDirectoryInfo(
                  status: ExternalDirectoryStatus.connected,
                  displayName: ExternalBackupStorageGateway
                      .defaultPublicDocumentsFolderName,
                ),
              ),
            ),
          ]),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('حفظ نسخة في مكان آخر (لمرة واحدة)'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(fakeRepo.oneTimeSaveCalled, isTrue);
        expect(
          find.text('تم حفظ النسخة الاحتياطية في المكان المختار بنجاح'),
          findsOneWidget,
        );

        await tester.pump(const Duration(seconds: 4));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'tapping import shows preview confirmation dialog and handles cancel cleanly',
      (tester) async {
        final fakeRepo = _WidgetFakeBackupRepository(
          fakeGateway,
          previewToReturn: BackupPreviewInfo(
            filePath: p.join(externalDir.path, 'MyCars_Backup_test.zip'),
            displayName: 'MyCars_Backup_test.zip',
            sizeBytes: 128 * 1024,
            isZip: true,
            formatVersion: 2,
            appVersion: '1.0.2+6',
            databaseVersion: DatabaseConstants.databaseVersion,
            createdAt: DateTime(2026, 12, 24, 14, 0),
            vehicleCount: 2,
            mediaCount: 3,
            isCompatible: true,
          ),
        );

        await tester.pumpWidget(
          buildApp([
            externalBackupStorageGatewayProvider.overrideWithValue(fakeGateway),
            backupRepositoryProvider.overrideWithValue(fakeRepo),
            backupStatusProvider.overrideWith(
              (ref) async => const BackupStatusSnapshot(
                externalDirectory: ExternalDirectoryInfo(
                  status: ExternalDirectoryStatus.connected,
                  treeUri: 'content://fake/tree',
                  displayName: 'MyCars_Phone',
                ),
              ),
            ),
          ]),
        );
        await tester.pumpAndSettle();

        final importBtn = find.text('استيراد نسخة من الهاتف');
        await tester.ensureVisible(importBtn);
        await tester.tap(importBtn);
        await tester.pumpAndSettle();

        // Confirmation dialog with backup metadata appears
        expect(find.text('تأكيد الاستعادة'), findsNWidgets(2));
        expect(find.text('MyCars_Backup_test.zip'), findsOneWidget);
        expect(find.text('عدد السيارات:'), findsOneWidget);
        expect(find.text('2'), findsWidgets);

        // Cancel dialog cleanly
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'tapping external save button triggers external backup and shows success feedback',
      (tester) async {
        final fakeRepo = _WidgetFakeBackupRepository(fakeGateway);

        await tester.pumpWidget(
          buildApp([
            externalBackupStorageGatewayProvider.overrideWithValue(fakeGateway),
            backupRepositoryProvider.overrideWithValue(fakeRepo),
            backupStatusProvider.overrideWith(
              (ref) async => const BackupStatusSnapshot(
                externalDirectory: ExternalDirectoryInfo(
                  status: ExternalDirectoryStatus.connected,
                  treeUri: 'content://fake/tree',
                  displayName: 'MyCars_Phone',
                ),
              ),
            ),
          ]),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('حفظ نسخة في الهاتف'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(fakeRepo.externalSaveCalled, isTrue);
        expect(
          find.text('تم حفظ النسخة الاحتياطية في الهاتف بنجاح'),
          findsOneWidget,
        );

        // Flush AppTopFeedback timer cleanly
        await tester.pump(const Duration(seconds: 4));
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _WidgetFakeBackupRepository extends BackupRepository {
  final BackupPreviewInfo? previewToReturn;
  bool externalSaveCalled = false;
  bool oneTimeSaveCalled = false;

  _WidgetFakeBackupRepository(
    ExternalBackupStorageGateway gateway, {
    this.previewToReturn,
  }) : super(null, gateway);

  @override
  Future<ExternalBackupSaveResult> createExternalBackup({
    void Function(BackupProgressStage stage)? onProgress,
    SharedPreferences? prefs,
  }) async {
    externalSaveCalled = true;
    return const ExternalBackupSaveResult(
      success: true,
      fileUri: 'content://fake/MyCars_Backup_test.zip',
      fileName: 'MyCars_Backup_test.zip',
      sizeBytes: 64 * 1024,
      verified: true,
    );
  }

  @override
  Future<ExternalBackupSaveResult> createOneTimeExternalBackup({
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    oneTimeSaveCalled = true;
    return const ExternalBackupSaveResult(
      success: true,
      fileUri: 'content://onetime/MyCars_Backup_test.zip',
      fileName: 'MyCars_Backup_test.zip',
      sizeBytes: 64 * 1024,
      verified: true,
    );
  }

  @override
  Future<ExternalBackupFilePickResult> pickBackupFileForImport() async {
    return ExternalBackupFilePickResult(
      success: true,
      tempFilePath: previewToReturn?.filePath ?? 'fake.zip',
      displayName: previewToReturn?.displayName ?? 'fake.zip',
      sizeBytes: previewToReturn?.sizeBytes ?? 1024,
    );
  }

  @override
  Future<BackupPreviewInfo> inspectBackupFile(
    File file, {
    String? displayName,
    bool isTemporaryCopy = false,
  }) async {
    return previewToReturn ??
        BackupPreviewInfo.invalid(
          filePath: file.path,
          displayName: displayName ?? 'fake.zip',
          sizeBytes: 0,
          errorMessage: 'ملف غير صالح',
        );
  }

  @override
  Future<void> cleanupPreviewTempFile(BackupPreviewInfo preview) async {}
}
