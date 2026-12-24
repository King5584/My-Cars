import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/database_constants.dart';
import '../../core/services/backup_integrity_validator.dart';
import '../../core/services/backup_metadata_store.dart';
import '../../core/services/external_backup_storage_service.dart';
import '../../core/utils/image_path_helper.dart';
import '../database/app_database.dart';
import '../models/backup_manifest_model.dart';

import '../../features/documents/presentation/controllers/documents_controller.dart';
import '../../features/maintenance/presentation/controllers/maintenance_controller.dart';
import '../../features/maintenance/presentation/controllers/periodic_maintenance_controller.dart';
import '../../features/notifications/presentation/controllers/notifications_controller.dart';
import '../../features/odometer/presentation/controllers/odometer_controller.dart';
import '../../features/onboarding/presentation/controllers/user_controller.dart';
import '../../features/reports/presentation/controllers/reports_controller.dart';
import '../../features/settings/presentation/controllers/currency_controller.dart';
import '../../features/vehicles/presentation/controllers/vehicle_controller.dart';

/// موفر مستودع النسخ الاحتياطي مع حقن الـ Ref وبوابة التخزين الخارجي
final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  final externalGateway = ref.read(externalBackupStorageGatewayProvider);
  return BackupRepository(ref, externalGateway);
});

/// موفر حالة النسخ الاحتياطي للعرض في الشاشة
final backupStatusProvider = FutureProvider<BackupStatusSnapshot>((ref) async {
  return ref.read(backupRepositoryProvider).getBackupStatusSnapshot();
});

/// مستودع إدارة تصدير واستعادة ملفات النسخ الاحتياطي الشاملة (Backup Format v2 & Legacy v1 / .db)
class BackupRepository {
  static const String currentAppVersion = '1.0.2+6';
  static const int maxDailyAutoBackups = 7;
  static const int maxSafetyBackups = 2;

  /// قفل تزامن يمنع تنفيذ عمليتي نسخ أو استعادة في الوقت نفسه
  static bool _isOperationRunning = false;

  final Ref? _ref;
  final ExternalBackupStorageGateway _externalStorage;

  /// خيار اختبار فقط لمحاكاة فشل إنشاء النسخة الوقائية قبل الاستعادة
  @visibleForTesting
  bool forceSafetyBackupFailure = false;

  BackupRepository([this._ref, ExternalBackupStorageGateway? externalStorage])
    : _externalStorage =
          externalStorage ?? MethodChannelExternalBackupStorageGateway();

  static bool get isOperationRunning => _isOperationRunning;

  /// توليد اسم ملف نسخة احتياطية خارجية بصيغة موحدة مع منع التكرار في نفس الثانية
  static String generateExternalBackupFileName({
    DateTime? now,
    Set<String> existingNames = const {},
  }) {
    final dt = now ?? DateTime.now();
    final stamp = DateFormat('yyyy-MM-dd_HH-mm-ss').format(dt);
    final baseName = 'MyCars_Backup_$stamp';
    final initial = '$baseName.zip';
    if (!existingNames.contains(initial)) {
      return initial;
    }
    var counter = 2;
    while (existingNames.contains('${baseName}_$counter.zip')) {
      counter++;
    }
    return '${baseName}_$counter.zip';
  }

  /// التحقق من أن اسم الملف يخص نسخ تطبيق My Cars فقط
  static bool isOwnedBackupFileName(String name) {
    final lower = name.trim().toLowerCase();
    if (!lower.endsWith('.zip')) return false;
    return lower.startsWith('mycars_backup_') || lower.startsWith('backup_');
  }

  /// إنشاء ملف أرشيف مضغوط (.zip) بصيغة Backup Format v2 مع SHA-256 والتحقق قبل الترقية
  Future<File?> createBackupZipFile({
    Directory? outputDir,
    String? customFileName,
    String backupType = 'manual',
    void Function(BackupProgressStage stage)? onProgress,
    bool skipLock = false,
    bool recordInternalMetadata = true,
  }) async {
    if (!skipLock && _isOperationRunning) return null;
    if (!skipLock) _isOperationRunning = true;

    final startedAt = DateTime.now().toUtc();
    Directory? scratchDir;
    File? tempZipFile;

    try {
      onProgress?.call(BackupProgressStage.preparingDatabase);

      // 1. تفريغ كافة عمليات WAL العالقة إلى ملف قاعدة البيانات الرئيسي لضمان لقطة متسقة
      await AppDatabase.instance.checkpoint();

      final dbPath = await getDatabasesPath();
      final sourceDbPath = p.join(dbPath, DatabaseConstants.databaseName);
      final sourceDbFile = File(sourceDbPath);
      if (!await sourceDbFile.exists()) {
        return null;
      }

      final tempRoot = await getTemporaryDirectory();
      scratchDir = Directory(
        p.join(
          tempRoot.path,
          'my_cars_backup_work_${startedAt.microsecondsSinceEpoch}',
        ),
      );
      await scratchDir.create(recursive: true);

      // نسخ لقطة قاعدة البيانات إلى المجلد المؤقت لحساب البصمة وضغطها بأمان
      final snapshotDbFile = File(
        p.join(scratchDir.path, DatabaseConstants.databaseName),
      );
      await sourceDbFile.copy(snapshotDbFile.path);
      final dbBytes = await snapshotDbFile.readAsBytes();
      final dbChecksum = BackupIntegrityValidator.computeSha256(dbBytes);

      final archive = Archive();
      const dbArchivePath = 'database/${DatabaseConstants.databaseName}';
      archive.addFile(ArchiveFile(dbArchivePath, dbBytes.length, dbBytes));

      onProgress?.call(BackupProgressStage.collectingMedia);

      // 2. جمع كافة ملفات الوسائط من مجلد app_media مع حساب SHA-256 لكل ملف
      final mediaDir = await ImagePathHelper.mediaDirectory;
      final mediaEntries = <BackupMediaEntry>[];
      int totalBytes = dbBytes.length;

      if (await mediaDir.exists()) {
        final entities = mediaDir.listSync(recursive: true);
        for (final entity in entities) {
          if (entity is File) {
            final relName = p
                .relative(entity.path, from: mediaDir.path)
                .replaceAll('\\', '/');
            final zipEntryName =
                '${ImagePathHelper.mediaDirectoryName}/$relName';
            final fileBytes = await entity.readAsBytes();
            final fileHash = BackupIntegrityValidator.computeSha256(fileBytes);
            archive.addFile(
              ArchiveFile(zipEntryName, fileBytes.length, fileBytes),
            );
            mediaEntries.add(
              BackupMediaEntry(
                path: zipEntryName,
                sizeBytes: fileBytes.length,
                sha256: fileHash,
              ),
            );
            totalBytes += fileBytes.length;
          }
        }
      }

      // 3. جمع التفضيلات الضرورية غير الحساسة من SharedPreferences
      final safePrefs = await _collectSafePreferences();

      // 4. إنشاء manifest.json بصيغة Backup Format v2
      final manifest = BackupManifestModel(
        backupFormatVersion: BackupManifestModel.currentFormatVersion,
        appName: 'My Cars',
        appVersion: currentAppVersion,
        databaseVersion: DatabaseConstants.databaseVersion,
        createdAt: startedAt.toIso8601String(),
        backupType: backupType,
        databaseFile: dbArchivePath,
        databaseChecksum: dbChecksum,
        mediaFiles: mediaEntries,
        mediaCount: mediaEntries.length,
        totalBytes: totalBytes,
        preferences: safePrefs,
      );

      final manifestBytes = utf8.encode(manifest.toJsonString());
      archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      );

      // 5. كتابة الأرشيف أولاً إلى ملف مؤقت (.tmp)
      final zipData = ZipEncoder().encode(archive);
      final dateStr = DateFormat('yyyy-MM-dd_HH-mm-ss').format(DateTime.now());
      final fileName = customFileName ?? 'MyCars_Backup_$dateStr.zip';
      final targetDir = outputDir ?? tempRoot;
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }

      tempZipFile = File(p.join(targetDir.path, '$fileName.tmp'));
      await tempZipFile.writeAsBytes(zipData, flush: true);

      // 6. التحقق من سلامة الأرشيف المؤقت قبل اعتماده وترقيته
      onProgress?.call(BackupProgressStage.validatingArchive);
      final verifyDir = Directory(p.join(scratchDir.path, 'verify'));
      await verifyDir.create(recursive: true);
      final validation = await BackupIntegrityValidator.extractAndValidateZip(
        zipFile: tempZipFile,
        extractDir: verifyDir,
      );
      if (!validation.isValid) {
        if (backupType != 'safety') {
          await BackupMetadataStore.recordBackupFailure(
            error: validation.errorMessage ?? 'فشل التحقق من سلامة النسخة',
          );
        }
        return null;
      }

      // 7. الترقية الذرية للملف المؤقت إلى الملف النهائي
      final finalZipFile = File(p.join(targetDir.path, fileName));
      if (await finalZipFile.exists()) {
        await finalZipFile.delete();
      }
      await tempZipFile.rename(finalZipFile.path);
      tempZipFile = null;

      if (backupType != 'safety' && recordInternalMetadata) {
        await BackupMetadataStore.recordBackupSuccess(
          startedAt: startedAt,
          checksum: dbChecksum,
        );
        try {
          _ref?.invalidate(backupStatusProvider);
        } catch (_) {}
      }

      onProgress?.call(BackupProgressStage.completed);
      return finalZipFile;
    } catch (e) {
      if (backupType != 'safety' && recordInternalMetadata) {
        await BackupMetadataStore.recordBackupFailure(
          error: 'تعذر إنشاء النسخة الاحتياطية: $e',
        );
      }
      return null;
    } finally {
      if (tempZipFile != null && await tempZipFile.exists()) {
        try {
          await tempZipFile.delete();
        } catch (_) {}
      }
      if (scratchDir != null && await scratchDir.exists()) {
        try {
          await scratchDir.delete(recursive: true);
        } catch (_) {}
      }
      if (!skipLock) _isOperationRunning = false;
    }
  }

  /// الحصول على مجلد النسخ الاحتياطية الخاص بالتطبيق (متوافق مع Scoped Storage على Android الحديث)
  Future<Directory> getMyCarsBackupsDirectory() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final appBackupsDir = Directory(p.join(baseDir.path, 'MyCars_Backups'));
    if (!await appBackupsDir.exists()) {
      await appBackupsDir.create(recursive: true);
    }
    return appBackupsDir;
  }

  /// محرك النسخ الاحتياطي الشامل (Auto & Manual Backup)
  Future<File?> createBackup({
    bool isManual = false,
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    try {
      final now = DateTime.now();
      final dateStr = DateFormat('yyyy-MM-dd_HH-mm-ss').format(now);
      final fileName = isManual
          ? 'backup_manual_$dateStr.zip'
          : 'backup_auto_$dateStr.zip';

      final targetDir = await getMyCarsBackupsDirectory();
      final backupFile = await createBackupZipFile(
        outputDir: targetDir,
        customFileName: fileName,
        backupType: isManual ? 'manual' : 'automatic',
        onProgress: onProgress,
      );

      if (backupFile == null || !await backupFile.exists()) {
        return null;
      }

      // تطبيق سياسة الاحتفاظ فقط بعد نجاح واعتماد النسخة الجديدة
      await applyRetentionPolicy(targetDir);

      return backupFile;
    } catch (_) {
      return null;
    }
  }

  /// إنشاء نسخة احتياطية تلقائية مباشرة
  Future<File?> createAutoBackup() => createBackup(isManual: false);

  /// تنفيذ النسخ الاحتياطي التلقائي فقط عند الحاجة (تغيّر البيانات + مرور المدة أو عدم وجود نسخة)
  Future<File?> runAutoBackupIfNeeded({
    DateTime? now,
    SharedPreferences? prefs,
    bool ignoreTimeIntervalIfDirty = false,
  }) async {
    if (_isOperationRunning) return null;
    final needed = await BackupMetadataStore.shouldRunAutoBackup(
      now: now,
      prefs: prefs,
      ignoreTimeIntervalIfDirty: ignoreTimeIntervalIfDirty,
    );
    if (!needed) {
      await BackupMetadataStore.recordCheckSkipped(prefs: prefs);
      return null;
    }
    return createAutoBackup();
  }

  /// سياسة الاحتفاظ بالنسخ:
  /// - الاحتفاظ بآخر 7 نسخ تلقائية يومية
  /// - الاحتفاظ بآخر نسختين وقائيتين (safety)
  /// - عدم حذف النسخ اليدوية (manual) مطلقاً
  /// - تنظيف أي ملفات .tmp قديمة عالقة
  Future<void> applyRetentionPolicy(Directory backupDir) async {
    try {
      if (!await backupDir.exists()) return;

      final entities = backupDir.listSync();
      final autoBackups = <File>[];
      final safetyBackups = <File>[];

      for (final entity in entities) {
        if (entity is! File) continue;
        final name = p.basename(entity.path).toLowerCase();

        if (name.endsWith('.tmp')) {
          try {
            await entity.delete();
          } catch (_) {}
          continue;
        }

        if (!name.endsWith('.zip')) continue;

        final detectedType = _detectBackupTypeFromZipOrName(entity);
        if (detectedType == 'automatic') {
          autoBackups.add(entity);
        } else if (detectedType == 'safety') {
          safetyBackups.add(entity);
        }
        // manual backups are NEVER auto-deleted
      }

      autoBackups.sort(
        (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
      );
      if (autoBackups.length > maxDailyAutoBackups) {
        for (int i = maxDailyAutoBackups; i < autoBackups.length; i++) {
          try {
            await autoBackups[i].delete();
          } catch (_) {}
        }
      }

      safetyBackups.sort(
        (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
      );
      if (safetyBackups.length > maxSafetyBackups) {
        for (int i = maxSafetyBackups; i < safetyBackups.length; i++) {
          try {
            await safetyBackups[i].delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// تصدير النسخة الاحتياطية الشاملة (.zip) ومشاركتها مع المستخدم
  Future<bool> exportDatabase({
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    try {
      final zipFile = await createBackupZipFile(
        backupType: 'manual',
        onProgress: onProgress,
      );
      if (zipFile == null || !await zipFile.exists()) {
        return false;
      }

      final now = DateTime.now();
      final shareResult = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(zipFile.path, name: p.basename(zipFile.path))],
          subject: 'نسخة احتياطية شاملة لتطبيق My Cars',
          text:
              'نسخة احتياطية شاملة لتطبيق My Cars تشمل قاعدة البيانات والصور بتاريخ ${DateFormat('yyyy/MM/dd').format(now)}',
        ),
      );

      return shareResult.status != ShareResultStatus.dismissed;
    } catch (_) {
      return false;
    }
  }

  /// استعادة ذكية (واجهة متوافقة عكسياً تعيد bool)
  Future<bool> restoreFromFile(File pickedFile, [Ref? callerRef]) async {
    final res = await restoreFromFileDetailed(pickedFile, callerRef: callerRef);
    return res.success;
  }

  /// استعادة ذكية مفصلة عبر Staged Restore Pipeline مع Safety Backup وRollback تلقائي
  Future<BackupRestoreResult> restoreFromFileDetailed(
    File pickedFile, {
    Ref? callerRef,
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    if (_isOperationRunning) {
      return BackupRestoreResult.failed(
        'توجد عملية نسخ أو استعادة قيد التنفيذ حالياً، يرجى الانتظار',
      );
    }
    _isOperationRunning = true;

    try {
      if (!await pickedFile.exists()) {
        return BackupRestoreResult.failed('الملف المختار غير موجود');
      }

      final header = await BackupIntegrityValidator.readFileHeader(pickedFile);
      final isZipFile =
          BackupIntegrityValidator.isZipHeader(header) ||
          pickedFile.path.toLowerCase().endsWith('.zip');
      final isSqliteFile =
          BackupIntegrityValidator.isSqliteHeader(header) ||
          pickedFile.path.toLowerCase().endsWith('.db') ||
          pickedFile.path.toLowerCase().endsWith('.sqlite');

      if (!isZipFile && !isSqliteFile) {
        return BackupRestoreResult.failed(
          'صيغة الملف غير مدعومة، يرجى اختيار ملف .zip أو .db صالح',
        );
      }

      if (isZipFile) {
        return await _restoreFromZipArchiveStaged(
          pickedFile,
          callerRef: callerRef,
          onProgress: onProgress,
        );
      } else {
        return await _restoreFromRawSqliteStaged(
          pickedFile,
          callerRef: callerRef,
          onProgress: onProgress,
        );
      }
    } catch (e) {
      try {
        await AppDatabase.instance.database;
      } catch (_) {}
      return BackupRestoreResult.failed('حدث خطأ أثناء الاستعادة: $e');
    } finally {
      _isOperationRunning = false;
    }
  }

  /// استعادة قاعدة البيانات من خلال نافذة اختيار الملفات (متوافق عكسياً)
  Future<bool> restoreDatabase([Ref? callerRef]) async {
    final res = await restoreDatabaseDetailed(callerRef: callerRef);
    return res.success;
  }

  /// استعادة مفصلة عبر نافذة اختيار الملفات مع التمييز بين الإلغاء والفشل
  Future<BackupRestoreResult> restoreDatabaseDetailed({
    Ref? callerRef,
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    try {
      final result = await FilePickerPlatform.instance.pickFiles(
        type: FileType.any,
      );

      if (result.isEmpty || result.first.path == null) {
        return BackupRestoreResult.cancelled();
      }

      return await restoreFromFileDetailed(
        File(result.first.path!),
        callerRef: callerRef,
        onProgress: onProgress,
      );
    } catch (e) {
      return BackupRestoreResult.failed('تعذر فتح ملف النسخة الاحتياطية');
    }
  }

  /// استعادة آمنة لملف SQLite خام (.db) مع Safety Backup وRollback
  Future<BackupRestoreResult> _restoreFromRawSqliteStaged(
    File file, {
    Ref? callerRef,
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final workDir = Directory(
      p.join(
        tempDir.path,
        'my_cars_raw_restore_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await workDir.create(recursive: true);

    File? safetyBackupZip;
    try {
      onProgress?.call(BackupProgressStage.validatingArchive);
      final stagedDbFile = await file.copy(
        p.join(workDir.path, DatabaseConstants.databaseName),
      );

      final validation =
          await BackupIntegrityValidator.validateSqliteDatabaseFile(
            stagedDbFile,
          );
      if (!validation.isValid) {
        return BackupRestoreResult.failed(
          validation.errorMessage ?? 'ملف قاعدة البيانات غير صالح',
        );
      }

      // ترقية النسخة المؤقتة قبل المساس بالقاعدة الحية للتأكد من سلامة الترحيل
      final migratedOk = await _testMigrateStagedDb(stagedDbFile);
      if (!migratedOk) {
        return BackupRestoreResult.failed(
          'تعذر ترقية قاعدة البيانات القديمة بأمان',
        );
      }

      // إنشاء نسخة وقائية للوضع الحالي قبل الاستبدال
      onProgress?.call(BackupProgressStage.creatingSafetyBackup);
      final liveDbExists = await _liveDatabaseExists();
      safetyBackupZip = await _createSafetyBackup();
      if (liveDbExists && safetyBackupZip == null) {
        return BackupRestoreResult.failed(
          'تعذر إنشاء النسخة الوقائية قبل الاستعادة، تم إلغاء العملية حفاظاً على بياناتك الحالية',
        );
      }

      // إغلاق القاعدة الحية وتنفيذ الاستبدال
      onProgress?.call(BackupProgressStage.applyingRestore);
      await AppDatabase.instance.close();

      final dbPath = await getDatabasesPath();
      final destinationPath = p.join(dbPath, DatabaseConstants.databaseName);
      await _deleteWalAndShm(destinationPath);

      await stagedDbFile.copy(destinationPath);

      // إعادة فتح القاعدة والتحقق من سلامتها
      final reopened = await AppDatabase.instance.database;
      final integrity = await reopened.rawQuery('PRAGMA integrity_check;');
      if (integrity.first.values.first?.toString().toLowerCase() != 'ok') {
        throw StateError('Post-restore integrity check failed');
      }

      _invalidateAllProviders(callerRef ?? _ref);
      onProgress?.call(BackupProgressStage.completed);

      return const BackupRestoreResult(
        success: true,
        formatVersion: 1,
        containsMedia: false,
        restoredMediaCount: 0,
      );
    } catch (e) {
      await _rollbackFromSafetyBackup(safetyBackupZip);
      return BackupRestoreResult.failed(
        'تعذر إكمال الاستعادة، تم الحفاظ على بياناتك الحالية بأمان',
      );
    } finally {
      if (await workDir.exists()) {
        try {
          await workDir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// استعادة آمنة لأرشيف ZIP (v1 أو v2) مع Checksums وSafety Backup وRollback
  Future<BackupRestoreResult> _restoreFromZipArchiveStaged(
    File zipFile, {
    Ref? callerRef,
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final restoreTempDir = Directory(
      p.join(
        tempDir.path,
        'my_cars_restore_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await restoreTempDir.create(recursive: true);

    File? safetyBackupZip;
    try {
      onProgress?.call(BackupProgressStage.validatingArchive);
      final validation = await BackupIntegrityValidator.extractAndValidateZip(
        zipFile: zipFile,
        extractDir: restoreTempDir,
      );
      if (!validation.isValid || validation.sqliteFile == null) {
        return BackupRestoreResult.failed(
          validation.errorMessage ?? 'ملف النسخة الاحتياطية غير صالح أو تالف',
        );
      }

      // تجربة ترقية النسخة المؤقتة قبل المساس بقاعدة العميل الحية
      final migratedOk = await _testMigrateStagedDb(validation.sqliteFile!);
      if (!migratedOk) {
        return BackupRestoreResult.failed(
          'تعذر ترقية قاعدة البيانات داخل النسخة الاحتياطية',
        );
      }

      // إنشاء نسخة وقائية للحالة الحالية قبل أي استبدال
      onProgress?.call(BackupProgressStage.creatingSafetyBackup);
      final liveDbExists = await _liveDatabaseExists();
      safetyBackupZip = await _createSafetyBackup();
      if (liveDbExists && safetyBackupZip == null) {
        return BackupRestoreResult.failed(
          'تعذر إنشاء النسخة الوقائية قبل الاستعادة، تم إلغاء العملية حفاظاً على بياناتك الحالية',
        );
      }

      // إغلاق القاعدة الحية وتبديل القاعدة والوسائط
      onProgress?.call(BackupProgressStage.applyingRestore);
      await AppDatabase.instance.close();

      final dbPath = await getDatabasesPath();
      final destinationPath = p.join(dbPath, DatabaseConstants.databaseName);
      await _deleteWalAndShm(destinationPath);

      await validation.sqliteFile!.copy(destinationPath);

      // استعادة جميع ملفات الوسائط من app_media/
      int restoredMediaCount = 0;
      final extractedMediaDir = Directory(
        p.join(restoreTempDir.path, ImagePathHelper.mediaDirectoryName),
      );
      if (await extractedMediaDir.exists()) {
        final permanentMediaDir = await ImagePathHelper.mediaDirectory;
        final mediaEntities = extractedMediaDir.listSync(recursive: true);
        for (final entity in mediaEntities) {
          if (entity is File) {
            final rel = p.relative(entity.path, from: extractedMediaDir.path);
            final destFile = File(p.join(permanentMediaDir.path, rel));
            await destFile.parent.create(recursive: true);
            await entity.copy(destFile.path);
            restoredMediaCount++;
          }
        }
      }

      // إعادة فتح القاعدة والتحقق من سلامتها
      final reopened = await AppDatabase.instance.database;
      final integrity = await reopened.rawQuery('PRAGMA integrity_check;');
      if (integrity.first.values.first?.toString().toLowerCase() != 'ok') {
        throw StateError('Post-restore integrity check failed');
      }

      // استعادة التفضيلات الآمنة من manifest إن وجدت
      if (validation.manifest != null &&
          validation.manifest!.preferences.isNotEmpty) {
        await _applySafePreferences(validation.manifest!.preferences);
      }

      _invalidateAllProviders(callerRef ?? _ref);
      onProgress?.call(BackupProgressStage.completed);

      return BackupRestoreResult(
        success: true,
        formatVersion: validation.formatVersion,
        containsMedia: restoredMediaCount > 0,
        restoredMediaCount: restoredMediaCount,
      );
    } catch (_) {
      await _rollbackFromSafetyBackup(safetyBackupZip);
      return BackupRestoreResult.failed(
        'تعذر إكمال الاستعادة، تم استرجاع بياناتك السابقة بأمان',
      );
    } finally {
      if (await restoreTempDir.exists()) {
        try {
          await restoreTempDir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  Future<bool> _liveDatabaseExists() async {
    try {
      final dbPath = await getDatabasesPath();
      return await File(p.join(dbPath, DatabaseConstants.databaseName))
          .exists();
    } catch (_) {
      return false;
    }
  }

  /// إنشاء نسخة وقائية سريعة قبل الاستعادة للحماية من أي فشل مفاجئ
  Future<File?> _createSafetyBackup() async {
    if (forceSafetyBackupFailure) return null;
    try {
      final dbPath = await getDatabasesPath();
      final liveDb = File(p.join(dbPath, DatabaseConstants.databaseName));
      if (!await liveDb.exists()) return null;

      final backupsDir = await getMyCarsBackupsDirectory();
      final stamp = DateFormat('yyyy-MM-dd_HH-mm-ss').format(DateTime.now());
      final safetyFile = await createBackupZipFile(
        outputDir: backupsDir,
        customFileName: 'backup_safety_$stamp.zip',
        backupType: 'safety',
        skipLock: true,
      );
      if (safetyFile != null) {
        await applyRetentionPolicy(backupsDir);
      }
      return safetyFile;
    } catch (_) {
      return null;
    }
  }

  /// التراجع التلقائي إلى النسخة الوقائية في حال فشل الاستعادة بعد مرحلة الاستبدال
  Future<void> _rollbackFromSafetyBackup(File? safetyZip) async {
    try {
      if (safetyZip == null || !await safetyZip.exists()) {
        await AppDatabase.instance.database;
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final rollbackDir = Directory(
        p.join(
          tempDir.path,
          'my_cars_rollback_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      await rollbackDir.create(recursive: true);

      try {
        final validation = await BackupIntegrityValidator.extractAndValidateZip(
          zipFile: safetyZip,
          extractDir: rollbackDir,
        );
        if (validation.isValid && validation.sqliteFile != null) {
          await AppDatabase.instance.close();
          final dbPath = await getDatabasesPath();
          final destinationPath = p.join(
            dbPath,
            DatabaseConstants.databaseName,
          );
          await _deleteWalAndShm(destinationPath);
          await validation.sqliteFile!.copy(destinationPath);
        }
      } finally {
        if (await rollbackDir.exists()) {
          await rollbackDir.delete(recursive: true);
        }
      }
      await AppDatabase.instance.database;
    } catch (_) {}
  }

  /// تجربة ترقية النسخة المؤقتة قبل المساس بقاعدة العميل الحية
  Future<bool> _testMigrateStagedDb(File stagedDbFile) async {
    Database? db;
    try {
      db = await openDatabase(
        stagedDbFile.path,
        version: DatabaseConstants.databaseVersion,
        onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON;'),
        onUpgrade: (d, oldV, newV) async {
          await AppDatabase.ensureSchemaForTesting(d);
        },
        onOpen: (d) async {
          await AppDatabase.ensureSchemaForTesting(d);
        },
      );
      final integrity = await db.rawQuery('PRAGMA integrity_check;');
      return integrity.first.values.first?.toString().toLowerCase() == 'ok';
    } catch (_) {
      return false;
    } finally {
      try {
        await db?.close();
      } catch (_) {}
      await _deleteWalAndShm(stagedDbFile.path);
    }
  }

  Future<void> _deleteWalAndShm(String dbFilePath) async {
    for (final suffix in const ['-wal', '-shm']) {
      final f = File('$dbFilePath$suffix');
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
  }

  Future<Map<String, dynamic>> _collectSafePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return {
        if (prefs.containsKey('has_seen_intro'))
          'has_seen_intro': prefs.getBool('has_seen_intro'),
        if (prefs.containsKey('notification_onboarding_seen'))
          'notification_onboarding_seen': prefs.getBool(
            'notification_onboarding_seen',
          ),
        if (prefs.containsKey(BackupMetadataStore.keyAutoBackupEnabled))
          BackupMetadataStore.keyAutoBackupEnabled: prefs.getBool(
            BackupMetadataStore.keyAutoBackupEnabled,
          ),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> _applySafePreferences(Map<String, dynamic> prefsMap) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in const [
        'has_seen_intro',
        'notification_onboarding_seen',
        BackupMetadataStore.keyAutoBackupEnabled,
      ]) {
        final val = prefsMap[key];
        if (val is bool) {
          await prefs.setBool(key, val);
        }
      }
    } catch (_) {}
  }

  String _detectBackupTypeFromZipOrName(File zipFile) {
    try {
      final bytes = zipFile.readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(bytes);
      for (final item in archive) {
        if (item.isFile && item.name == 'manifest.json') {
          final jsonMap = jsonDecode(utf8.decode(item.content as List<int>));
          if (jsonMap is Map<String, dynamic>) {
            final t = jsonMap['backupType']?.toString();
            if (t == 'automatic' || t == 'manual' || t == 'safety') {
              return t!;
            }
          }
        }
      }
    } catch (_) {}

    final name = p.basename(zipFile.path).toLowerCase();
    if (name.contains('safety')) return 'safety';
    if (name.contains('manual') || name.startsWith('mycars_backup_')) {
      return 'manual';
    }
    if (name.startsWith('backup_')) return 'automatic';
    return 'manual';
  }

  /// قراءة حالة النسخ الاحتياطي الشاملة للعرض في واجهة المستخدم
  Future<BackupStatusSnapshot> getBackupStatusSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final backupsDir = await getMyCarsBackupsDirectory();

      int autoCount = 0;
      int manualCount = 0;
      int safetyCount = 0;
      int totalBytes = 0;

      if (await backupsDir.exists()) {
        for (final entity in backupsDir.listSync()) {
          if (entity is File && entity.path.toLowerCase().endsWith('.zip')) {
            totalBytes += entity.lengthSync();
            final type = _detectBackupTypeFromZipOrName(entity);
            if (type == 'automatic') {
              autoCount++;
            } else if (type == 'manual') {
              manualCount++;
            } else if (type == 'safety') {
              safetyCount++;
            }
          }
        }
      }

      final lastSuccess = BackupMetadataStore.parseDate(
        prefs.getString(BackupMetadataStore.keyLastSuccessfulBackupAt),
      );
      final lastChange = BackupMetadataStore.parseDate(
        prefs.getString(BackupMetadataStore.keyLastDataChangeAt),
      );
      final lastCheck = BackupMetadataStore.parseDate(
        prefs.getString(BackupMetadataStore.keyLastBackupCheckAt),
      );
      final lastError = prefs.getString(BackupMetadataStore.keyLastBackupError);
      final lastChecksum = prefs.getString(
        BackupMetadataStore.keyLastBackupChecksum,
      );
      const autoEnabled = true;
      var status =
          prefs.getString(BackupMetadataStore.keyLastBackupStatus) ?? 'never';

      if (status != 'failed') {
        if (lastSuccess == null) {
          status = 'never';
        } else if (lastChange != null && lastChange.isAfter(lastSuccess)) {
          status = 'pending_changes';
        } else {
          status = 'up_to_date';
        }
      }

      final externalDirectory = await getExternalDirectoryInfo(prefs: prefs);

      return BackupStatusSnapshot(
        lastSuccessfulBackupAt: lastSuccess?.toLocal(),
        lastDataChangeAt: lastChange?.toLocal(),
        lastCheckAt: lastCheck?.toLocal(),
        status: status,
        lastError: lastError,
        lastChecksum: lastChecksum,
        autoBackupEnabled: autoEnabled,
        autoBackupsCount: autoCount,
        manualBackupsCount: manualCount,
        safetyBackupsCount: safetyCount,
        totalStorageBytes: totalBytes,
        externalDirectory: externalDirectory,
      );
    } catch (_) {
      return const BackupStatusSnapshot();
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // طبقة النسخ الاحتياطي الخارجي الآمن (Android SAF) + المعاينة والاستيراد
  // ═══════════════════════════════════════════════════════════════════════════

  /// قراءة حالة مجلد النسخ الاحتياطي الخارجي المعتمد الثابت (Documents/MyCars_Backups)
  Future<ExternalDirectoryInfo> getExternalDirectoryInfo({
    SharedPreferences? prefs,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    final lastAt = BackupMetadataStore.parseDate(
      sp.getString(BackupMetadataStore.keyExternalBackupLastAt),
    )?.toLocal();
    final lastSize = sp.getInt(
      BackupMetadataStore.keyExternalBackupLastSizeBytes,
    );
    final lastFileName = sp.getString(
      BackupMetadataStore.keyExternalBackupLastFileName,
    );
    final lastError = sp.getString(
      BackupMetadataStore.keyExternalBackupLastError,
    );

    if (!_externalStorage.isSupportedPlatform) {
      return ExternalDirectoryInfo(
        status: ExternalDirectoryStatus.unsupportedPlatform,
        displayName:
            ExternalBackupStorageGateway.defaultPublicDocumentsFolderName,
        lastBackupAt: lastAt,
        lastBackupSizeBytes: lastSize,
        lastBackupFileName: lastFileName,
        lastError: lastError,
      );
    }

    return ExternalDirectoryInfo(
      status: ExternalDirectoryStatus.connected,
      treeUri: 'mediastore://documents/MyCars_Backups',
      displayName:
          ExternalBackupStorageGateway.defaultPublicDocumentsFolderName,
      lastBackupAt: lastAt,
      lastBackupSizeBytes: lastSize,
      lastBackupFileName: lastFileName,
      lastError: lastError,
    );
  }

  /// اختيار مجلد النسخ الاحتياطي الخارجي عبر منتقي النظام والتحقق الفعلي قبل الحفظ
  Future<ExternalDirectoryPickResult> pickAndSaveExternalDirectory({
    SharedPreferences? prefs,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    final previousUri = await BackupMetadataStore.getExternalBackupTreeUri(
      prefs: sp,
    );

    final pickResult = await _externalStorage.pickBackupDirectory();
    if (!pickResult.success ||
        pickResult.treeUri == null ||
        pickResult.treeUri!.trim().isEmpty) {
      return pickResult;
    }

    // التحقق الفعلي من الإذن والكتابة قبل الادعاء بنجاح الربط
    final verify = await _externalStorage.checkBackupDirectoryPermission(
      pickResult.treeUri!,
    );
    if (!verify.hasPermission || !verify.exists || !verify.canWrite) {
      return ExternalDirectoryPickResult.failed(
        'تعذر التحقق من إذن الكتابة في المجلد المختار',
        errorCode: 'permission_verify_failed',
      );
    }

    final finalName =
        (verify.displayName != null && verify.displayName!.trim().isNotEmpty)
        ? verify.displayName!.trim()
        : (pickResult.displayName ?? 'مجلد النسخ الاحتياطية');

    await BackupMetadataStore.saveExternalBackupDirectory(
      treeUri: pickResult.treeUri!,
      displayName: finalName,
      prefs: sp,
    );

    // تحرير الإذن القديم إذا تم تغييره لمجلد مختلف
    if (previousUri != null &&
        previousUri.isNotEmpty &&
        previousUri != pickResult.treeUri) {
      await _externalStorage.releaseBackupDirectoryPermission(previousUri);
    }

    try {
      _ref?.invalidate(backupStatusProvider);
    } catch (_) {}

    return ExternalDirectoryPickResult(
      success: true,
      treeUri: pickResult.treeUri,
      displayName: finalName,
    );
  }

  /// فك ارتباط مجلد النسخ الاحتياطي الخارجي وتحرير إذن SAF
  Future<void> disconnectExternalDirectory({SharedPreferences? prefs}) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    final savedUri = await BackupMetadataStore.getExternalBackupTreeUri(
      prefs: sp,
    );
    if (savedUri != null && savedUri.isNotEmpty) {
      await _externalStorage.releaseBackupDirectoryPermission(savedUri);
    }
    await BackupMetadataStore.clearExternalBackupDirectory(prefs: sp);
    try {
      _ref?.invalidate(backupStatusProvider);
    } catch (_) {}
  }

  /// إنشاء نسخة احتياطية كاملة بصيغة ZIP v2 وحفظها مباشرة في المجلد المعتمد Documents/MyCars_Backups
  Future<ExternalBackupSaveResult> createExternalBackup({
    void Function(BackupProgressStage stage)? onProgress,
    SharedPreferences? prefs,
  }) async {
    if (_isOperationRunning) {
      return ExternalBackupSaveResult.failed(
        'توجد عملية نسخ أو استعادة قيد التنفيذ حالياً، يرجى الانتظار',
      );
    }
    _isOperationRunning = true;

    Directory? scratchDir;
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      if (!_externalStorage.isSupportedPlatform) {
        return ExternalBackupSaveResult.failed(
          'الحفظ في مجلد المستندات متاح على Android فقط',
        );
      }

      // 1. إنشاء أرشيف ZIP v2 متسق ومتحقق منه داخل مجلد مؤقت
      final tempRoot = await getTemporaryDirectory();
      scratchDir = Directory(
        p.join(
          tempRoot.path,
          'my_cars_external_stage_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      await scratchDir.create(recursive: true);

      final targetFileName = generateExternalBackupFileName();

      final stagedZip = await createBackupZipFile(
        outputDir: scratchDir,
        customFileName: targetFileName,
        backupType: 'manual',
        onProgress: onProgress,
        skipLock: true,
        recordInternalMetadata: false,
      );

      if (stagedZip == null || !await stagedZip.exists()) {
        const err = 'تعذر إنشاء ملف النسخة الاحتياطية';
        await BackupMetadataStore.recordExternalBackupFailure(
          error: err,
          prefs: sp,
        );
        return ExternalBackupSaveResult.failed(err);
      }

      // 2. حفظ الأرشيف المتحقق منه مباشرة في Documents/MyCars_Backups مع التحقق بعد الكتابة
      onProgress?.call(BackupProgressStage.savingExternal);
      final saveResult = await _externalStorage.saveBackupToPublicDocuments(
        sourcePath: stagedZip.path,
        fileName: targetFileName,
        mimeType: 'application/zip',
      );

      if (!saveResult.success) {
        final err =
            saveResult.errorMessage ?? 'تعذر حفظ النسخة الاحتياطية في الهاتف';
        await BackupMetadataStore.recordExternalBackupFailure(
          error: err,
          prefs: sp,
        );
        try {
          _ref?.invalidate(backupStatusProvider);
        } catch (_) {}
        return saveResult;
      }

      // 3. تحديث تاريخ وحجم آخر نسخة خارجية فقط بعد اكتمال الحفظ والتحقق
      await BackupMetadataStore.recordExternalBackupSuccess(
        fileName: saveResult.fileName ?? targetFileName,
        sizeBytes: saveResult.sizeBytes > 0
            ? saveResult.sizeBytes
            : stagedZip.lengthSync(),
        prefs: sp,
      );

      try {
        _ref?.invalidate(backupStatusProvider);
      } catch (_) {}

      onProgress?.call(BackupProgressStage.completed);
      return saveResult;
    } catch (_) {
      const err = 'تعذر حفظ النسخة الاحتياطية';
      try {
        await BackupMetadataStore.recordExternalBackupFailure(
          error: err,
          prefs: prefs,
        );
      } catch (_) {}
      return ExternalBackupSaveResult.failed(err);
    } finally {
      if (scratchDir != null && await scratchDir.exists()) {
        try {
          await scratchDir.delete(recursive: true);
        } catch (_) {}
      }
      _isOperationRunning = false;
    }
  }

  /// حفظ نسخة احتياطية لمرة واحدة في مكان يختاره المستخدم كل مرة عبر منتقي النظام (دون تغيير المجلد المعتمد)
  Future<ExternalBackupSaveResult> createOneTimeExternalBackup({
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    if (_isOperationRunning) {
      return ExternalBackupSaveResult.failed(
        'توجد عملية نسخ أو استعادة قيد التنفيذ حالياً، يرجى الانتظار',
      );
    }
    _isOperationRunning = true;

    Directory? scratchDir;
    try {
      if (!_externalStorage.isSupportedPlatform) {
        return ExternalBackupSaveResult.failed(
          'اختيار مكان الحفظ متاح على Android فقط',
        );
      }

      final tempRoot = await getTemporaryDirectory();
      scratchDir = Directory(
        p.join(
          tempRoot.path,
          'my_cars_onetime_stage_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      await scratchDir.create(recursive: true);

      final targetFileName = generateExternalBackupFileName();
      final stagedZip = await createBackupZipFile(
        outputDir: scratchDir,
        customFileName: targetFileName,
        backupType: 'manual',
        onProgress: onProgress,
        skipLock: true,
        recordInternalMetadata: false,
      );

      if (stagedZip == null || !await stagedZip.exists()) {
        return ExternalBackupSaveResult.failed(
          'تعذر إنشاء ملف النسخة الاحتياطية',
        );
      }

      onProgress?.call(BackupProgressStage.savingExternal);
      final saveResult = await _externalStorage.saveBackupOneTimeWithPicker(
        sourcePath: stagedZip.path,
        fileName: targetFileName,
        mimeType: 'application/zip',
      );

      if (saveResult.success) {
        onProgress?.call(BackupProgressStage.completed);
      }
      return saveResult;
    } catch (_) {
      return ExternalBackupSaveResult.failed('تعذر حفظ النسخة الاحتياطية');
    } finally {
      if (scratchDir != null && await scratchDir.exists()) {
        try {
          await scratchDir.delete(recursive: true);
        } catch (_) {}
      }
      _isOperationRunning = false;
    }
  }

  /// استعراض النسخ الاحتياطية الداخلية المتوفرة للاستعادة المباشرة
  Future<List<InternalBackupFileInfo>> listInternalBackups() async {
    try {
      final backupsDir = await getMyCarsBackupsDirectory();
      if (!await backupsDir.exists()) return const [];

      final results = <InternalBackupFileInfo>[];
      for (final entity in backupsDir.listSync()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!name.toLowerCase().endsWith('.zip')) continue;
        final stat = entity.statSync();
        results.add(
          InternalBackupFileInfo(
            filePath: entity.path,
            fileName: name,
            backupType: _detectBackupTypeFromZipOrName(entity),
            sizeBytes: stat.size,
            lastModified: stat.modified,
          ),
        );
      }
      results.sort((a, b) => b.lastModified.compareTo(a.lastModified));
      return results;
    } catch (_) {
      return const [];
    }
  }

  /// اختيار ملف نسخة احتياطية من الهاتف عبر SAF على Android أو FilePicker على الأنظمة الأخرى
  Future<ExternalBackupFilePickResult> pickBackupFileForImport() async {
    if (_externalStorage.isSupportedPlatform) {
      return _externalStorage.pickBackupFile();
    }
    try {
      final result = await FilePickerPlatform.instance.pickFiles(
        type: FileType.any,
      );
      if (result.isEmpty || result.first.path == null) {
        return ExternalBackupFilePickResult.cancelled();
      }
      final file = File(result.first.path!);
      return ExternalBackupFilePickResult(
        success: true,
        tempFilePath: file.path,
        displayName: p.basename(file.path),
        sizeBytes: await file.exists() ? await file.length() : 0,
      );
    } catch (_) {
      return ExternalBackupFilePickResult.failed(
        'تعذر فتح ملف النسخة الاحتياطية',
      );
    }
  }

  /// فحص ومعاينة ملف نسخة احتياطية قبل الاستعادة دون المساس بالبيانات الحية
  Future<BackupPreviewInfo> inspectBackupFile(
    File file, {
    String? displayName,
    bool isTemporaryCopy = false,
  }) async {
    final name = displayName ?? p.basename(file.path);
    if (!await file.exists()) {
      return BackupPreviewInfo.invalid(
        filePath: file.path,
        displayName: name,
        sizeBytes: 0,
        errorMessage: 'ملف النسخة الاحتياطية غير موجود',
        isTemporaryCopy: isTemporaryCopy,
      );
    }

    final sizeBytes = await file.length();
    final header = await BackupIntegrityValidator.readFileHeader(file);
    final isZip =
        BackupIntegrityValidator.isZipHeader(header) ||
        file.path.toLowerCase().endsWith('.zip');
    final isSqlite =
        BackupIntegrityValidator.isSqliteHeader(header) ||
        file.path.toLowerCase().endsWith('.db') ||
        file.path.toLowerCase().endsWith('.sqlite');

    if (!isZip && !isSqlite) {
      return BackupPreviewInfo.invalid(
        filePath: file.path,
        displayName: name,
        sizeBytes: sizeBytes,
        errorMessage: 'النسخة الاحتياطية غير صالحة أو تالفة',
        isTemporaryCopy: isTemporaryCopy,
      );
    }

    Directory? inspectTempDir;
    try {
      final tempRoot = await getTemporaryDirectory();
      inspectTempDir = Directory(
        p.join(
          tempRoot.path,
          'my_cars_inspect_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      await inspectTempDir.create(recursive: true);

      BackupValidationResult validation;
      if (isZip) {
        validation = await BackupIntegrityValidator.extractAndValidateZip(
          zipFile: file,
          extractDir: inspectTempDir,
        );
      } else {
        final copied = await file.copy(
          p.join(inspectTempDir.path, DatabaseConstants.databaseName),
        );
        validation = await BackupIntegrityValidator.validateSqliteDatabaseFile(
          copied,
        );
      }

      if (!validation.isValid || validation.sqliteFile == null) {
        return BackupPreviewInfo.invalid(
          filePath: file.path,
          displayName: name,
          sizeBytes: sizeBytes,
          errorMessage:
              validation.errorMessage ?? 'النسخة الاحتياطية غير صالحة أو تالفة',
          isTemporaryCopy: isTemporaryCopy,
        );
      }

      // قراءة عدد السيارات من قاعدة البيانات المعزولة للعرض في نافذة التأكيد
      int? vehicleCount;
      Database? readOnlyDb;
      try {
        readOnlyDb = await openReadOnlyDatabase(validation.sqliteFile!.path);
        final rows = await readOnlyDb.rawQuery(
          'SELECT COUNT(*) AS c FROM ${DatabaseConstants.tableVehicles}',
        );
        vehicleCount = (rows.first['c'] as num?)?.toInt();
      } catch (_) {
      } finally {
        try {
          await readOnlyDb?.close();
        } catch (_) {}
      }

      final manifest = validation.manifest;
      final createdAt = manifest != null
          ? DateTime.tryParse(manifest.createdAt)?.toLocal()
          : (await file.lastModified()).toLocal();

      return BackupPreviewInfo(
        filePath: file.path,
        displayName: name,
        sizeBytes: sizeBytes,
        isZip: isZip,
        formatVersion: validation.formatVersion,
        appVersion: manifest?.appVersion,
        databaseVersion: validation.databaseVersion,
        createdAt: createdAt,
        vehicleCount: vehicleCount,
        mediaCount: manifest?.mediaCount ?? 0,
        isCompatible: true,
        isTemporaryCopy: isTemporaryCopy,
      );
    } catch (_) {
      return BackupPreviewInfo.invalid(
        filePath: file.path,
        displayName: name,
        sizeBytes: sizeBytes,
        errorMessage: 'النسخة الاحتياطية غير صالحة أو تالفة',
        isTemporaryCopy: isTemporaryCopy,
      );
    } finally {
      if (inspectTempDir != null && await inspectTempDir.exists()) {
        try {
          await inspectTempDir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// تنفيذ الاستعادة من معاينة مؤكدة مع تنظيف النسخة المؤقتة المستوردة بعد الانتهاء
  Future<BackupRestoreResult> restoreFromPreview(
    BackupPreviewInfo preview, {
    Ref? callerRef,
    void Function(BackupProgressStage stage)? onProgress,
  }) async {
    try {
      if (!preview.isCompatible) {
        return BackupRestoreResult.failed(
          preview.errorMessage ?? 'النسخة الاحتياطية غير متوافقة',
        );
      }
      return await restoreFromFileDetailed(
        File(preview.filePath),
        callerRef: callerRef,
        onProgress: onProgress,
      );
    } finally {
      if (preview.isTemporaryCopy) {
        try {
          final tempFile = File(preview.filePath);
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  /// تنظيف ملف معاينة مؤقت عند إلغاء المستخدم لعملية الاستعادة
  Future<void> cleanupPreviewTempFile(BackupPreviewInfo preview) async {
    if (!preview.isTemporaryCopy) return;
    try {
      final tempFile = File(preview.filePath);
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    } catch (_) {}
  }

  /// إبطال صلاحية كافة المزودات الرئيسية بما فيها الإشعارات لتحديث الواجهات فوراً
  void _invalidateAllProviders(Ref? ref) {
    if (ref == null) return;
    try {
      ref.invalidate(userProfileNotifierProvider);
      ref.invalidate(vehiclesNotifierProvider);
      ref.invalidate(activeVehicleProvider);
      ref.invalidate(activeVehicleIdProvider);
      ref.invalidate(activeVehicleMaintenanceRecordsProvider);
      ref.invalidate(activeVehicleLatestMaintenanceProvider);
      ref.invalidate(activeVehicleTotalCostProvider);
      ref.invalidate(activeVehicleOilTrackingProvider);
      ref.invalidate(activeVehiclePeriodicMaintenanceProvider);
      ref.invalidate(reportsDataProvider);
      ref.invalidate(documentsProvider);
      ref.invalidate(savedDriverNamesProvider);
      ref.invalidate(appCurrencyProvider);
      ref.invalidate(appNotificationsProvider);
      ref.invalidate(unreadNotificationsCountProvider);
      ref.invalidate(notificationPreferencesProvider);
      ref.invalidate(backupStatusProvider);
    } catch (_) {}
  }
}
