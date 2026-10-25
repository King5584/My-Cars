import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/constants/database_constants.dart';
import '../../core/utils/image_path_helper.dart';
import '../database/app_database.dart';

import '../../features/onboarding/presentation/controllers/user_controller.dart';
import '../../features/vehicles/presentation/controllers/vehicle_controller.dart';
import '../../features/odometer/presentation/controllers/odometer_controller.dart';
import '../../features/maintenance/presentation/controllers/maintenance_controller.dart';
import '../../features/reports/presentation/controllers/reports_controller.dart';
import '../../features/documents/presentation/controllers/documents_controller.dart';
import '../../features/settings/presentation/controllers/currency_controller.dart';

/// موفر مستودع النسخ الاحتياطي مع حقن الـ Ref
final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepository(ref);
});

/// مستودع إدارة تصدير واستعادة ملفات النسخ الاحتياطي الشاملة (.zip) والملفات الخام (.db)
class BackupRepository {
  final Ref? _ref;

  BackupRepository([this._ref]);

  /// إنشاء ملف أرشيف مضغوط (.zip) شامل لقاعدة البيانات وكافة الصور المرفقة
  Future<File?> createBackupZipFile({
    Directory? outputDir,
    String? customFileName,
  }) async {
    try {
      // 1. تفريغ كافة عمليات WAL العالقة إلى ملف قاعدة البيانات الرئيسي لضمان سلامة وتكامل البيانات
      try {
        final db = await AppDatabase.instance.database;
        await db.execute('PRAGMA wal_checkpoint(FULL);');
        await db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
      } catch (_) {}
      await AppDatabase.instance.checkpoint();

      // 2. التحقق من وجود ملف قاعدة البيانات
      final dbPath = await getDatabasesPath();
      final sourceDbPath = p.join(dbPath, DatabaseConstants.databaseName);
      final sourceDbFile = File(sourceDbPath);

      if (!await sourceDbFile.exists()) {
        return null;
      }

      final archive = Archive();

      // 3. إضافة ملف قاعدة البيانات إلى الأرشيف
      final dbBytes = await sourceDbFile.readAsBytes();
      archive.addFile(
        ArchiveFile(DatabaseConstants.databaseName, dbBytes.length, dbBytes),
      );

      // 4. إضافة كافة ملفات الصور من مجلد app_media مع الحفاظ على المسار النسبي app_media/<filename>
      final mediaDir = await ImagePathHelper.mediaDirectory;
      int imageCount = 0;
      if (await mediaDir.exists()) {
        final entities = mediaDir.listSync(recursive: true);
        for (final entity in entities) {
          if (entity is File) {
            final relName = p.relative(entity.path, from: mediaDir.path).replaceAll('\\', '/');
            final zipEntryName = '${ImagePathHelper.mediaDirectoryName}/$relName';
            final fileBytes = await entity.readAsBytes();
            archive.addFile(
              ArchiveFile(zipEntryName, fileBytes.length, fileBytes),
            );
            imageCount++;
          }
        }
      }

      // 5. إضافة ملف وصفي manifest.json
      final now = DateTime.now();
      final manifestMap = {
        'appName': 'My Cars',
        'schemaVersion': DatabaseConstants.databaseVersion,
        'exportedAt': now.toIso8601String(),
        'imageCount': imageCount,
        'databaseName': DatabaseConstants.databaseName,
      };
      final manifestBytes = utf8.encode(jsonEncode(manifestMap));
      archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      );

      // 6. ضغط الأرشيف وتوليد ملف ZIP
      final zipData = ZipEncoder().encode(archive);

      final dateStr = DateFormat('yyyyMMdd_HHmmss').format(now);
      final fileName = customFileName ?? 'my_cars_backup_$dateStr.zip';
      final targetDir = outputDir ?? await getTemporaryDirectory();
      final zipFile = File(p.join(targetDir.path, fileName));
      await zipFile.writeAsBytes(zipData);

      return zipFile;
    } catch (_) {
      return null;
    }
  }

  /// الحصول على مجلد النسخ الاحتياطية المستهدف (/storage/emulated/0/Documents/MyCars_Backups) مع دعم مجلد بديل للبيئات الأخرى
  Future<Directory> getMyCarsBackupsDirectory() async {
    if (Platform.isAndroid) {
      final androidDocsDir =
          Directory('/storage/emulated/0/Documents/MyCars_Backups');
      try {
        if (!await androidDocsDir.exists()) {
          await androidDocsDir.create(recursive: true);
        }
        return androidDocsDir;
      } catch (_) {
        // في حال تعذر الوصول المباشر
      }
    }
    final baseDir = await getApplicationDocumentsDirectory();
    final fallbackDir = Directory(p.join(baseDir.path, 'MyCars_Backups'));
    if (!await fallbackDir.exists()) {
      await fallbackDir.create(recursive: true);
    }
    return fallbackDir;
  }

  /// محرك النسخ الاحتياطي الشامل (Auto & Manual Backup)
  /// - المسار المستهدف: /storage/emulated/0/Documents/MyCars_Backups
  /// - صيغة الملف: backup_yyyyMMdd_HHmm.zip (أو backup_manual_yyyyMMdd_HHmm.zip للنسخ اليدوي)
  /// - آلية الاحتفاظ (Rolling Retention): الاحتفاظ بأحدث 3 نسخ تلقائية فقط، دون حذف النسخ اليدوية
  Future<File?> createBackup({bool isManual = false}) async {
    try {
      final now = DateTime.now();
      final dateStr = DateFormat('yyyyMMdd_HHmm').format(now);
      final fileName =
          isManual ? 'backup_manual_$dateStr.zip' : 'backup_$dateStr.zip';

      final targetDir = await getMyCarsBackupsDirectory();
      final backupFile = await createBackupZipFile(
        outputDir: targetDir,
        customFileName: fileName,
      );

      if (backupFile == null || !await backupFile.exists()) {
        return null;
      }

      // تطبيق آلية الاحتفاظ (Rolling Retention) على النسخ التلقائية القديمة
      await _applyRollingRetention(targetDir);

      return backupFile;
    } catch (_) {
      return null;
    }
  }

  /// إنشاء نسخة احتياطية تلقائية مع ضمان دمج سجلات WAL وتطابق مسار قاعدة البيانات 100% مع النسخ اليدوي
  Future<File?> createAutoBackup() => createBackup(isManual: false);

  /// آلية الاحتفاظ بالنسخ التلقائية (Rolling Retention)
  /// تحتفظ بأحدث 3 نسخ تلقائية فقط، ولا تحذف النسخ اليدوية (manual)
  Future<void> _applyRollingRetention(Directory backupDir) async {
    try {
      if (!await backupDir.exists()) return;

      final entities = backupDir.listSync();
      final autoBackups = <File>[];

      for (final entity in entities) {
        if (entity is File && entity.path.toLowerCase().endsWith('.zip')) {
          final name = p.basename(entity.path).toLowerCase();
          // النسخة التلقائية تبدأ بـ backup_ ولا تحتوي على كلمة manual
          if (name.startsWith('backup_') && !name.contains('manual')) {
            autoBackups.add(entity);
          }
        }
      }

      // ترتيب النسخ التلقائية من الأحدث إلى الأقدم حسب تاريخ التعديل
      autoBackups.sort(
        (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
      );

      // حذف النسخ التلقائية القديمة التي تتجاوز أحدث 3 نسخ
      if (autoBackups.length > 3) {
        for (int i = 3; i < autoBackups.length; i++) {
          try {
            await autoBackups[i].delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// تصدير النسخة الاحتياطية الشاملة (.zip) ومشاركتها مع المستخدم
  Future<bool> exportDatabase() async {
    try {
      final zipFile = await createBackupZipFile();
      if (zipFile == null || !await zipFile.exists()) {
        return false;
      }

      final now = DateTime.now();
      final shareResult = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(zipFile.path, name: p.basename(zipFile.path))],
          subject: 'نسخة احتياطية شاملة لتطبيق My Cars',
          text: 'نسخة احتياطية شاملة لتطبيق My Cars تشمل قاعدة البيانات والصور بتاريخ ${DateFormat('yyyy/MM/dd').format(now)}',
        ),
      );

      return shareResult.status != ShareResultStatus.dismissed;
    } catch (_) {
      return false;
    }
  }

  /// استعادة ذكية من ملف تم اختياره (سواء كان .zip شامل أو .db خام، أو بدون امتداد)
  /// بالاعتماد على فحص البصمة الرقمية للملف (Magic Bytes Detection)
  Future<bool> restoreFromFile(File pickedFile, [Ref? callerRef]) async {
    try {
      if (!await pickedFile.exists()) return false;

      // 1. قراءة البايتات الأولى لتحديد نوع الملف بالبصمة الرقمية
      final header = await _readFileHeader(pickedFile);
      final isZipFile = _isZip(header) || pickedFile.path.toLowerCase().endsWith('.zip');
      final isSqliteFile = _isSqlite(header) ||
          pickedFile.path.toLowerCase().endsWith('.db') ||
          pickedFile.path.toLowerCase().endsWith('.sqlite');

      if (!isZipFile && !isSqliteFile) {
        return false;
      }

      if (isZipFile) {
        return await _restoreFromZipArchive(pickedFile, callerRef);
      } else {
        return await _restoreFromRawSqlite(pickedFile, callerRef);
      }
    } catch (_) {
      try {
        await AppDatabase.instance.database;
      } catch (_) {}
      return false;
    }
  }

  /// استعادة قاعدة البيانات من خلال نافذة اختيار الملفات
  Future<bool> restoreDatabase([Ref? callerRef]) async {
    try {
      final result = await FilePickerPlatform.instance.pickFiles(
        type: FileType.any,
      );

      if (result.isEmpty) {
        return false;
      }

      final pickedPath = result.first.path;
      if (pickedPath == null) return false;

      final pickedFile = File(pickedPath);
      return await restoreFromFile(pickedFile, callerRef);
    } catch (_) {
      try {
        await AppDatabase.instance.database;
      } catch (_) {}
      return false;
    }
  }

  /// الحالة أ: استعادة ملف SQLite خام (v1 أو v2، مع أو بدون امتداد)
  Future<bool> _restoreFromRawSqlite(File file, Ref? callerRef) async {
    final tempDir = await getTemporaryDirectory();
    final tempVerifyPath = p.join(
      tempDir.path,
      'temp_verify_${DateTime.now().millisecondsSinceEpoch}.db',
    );
    final tempVerifyFile = await file.copy(tempVerifyPath);

    try {
      // 1. التحقق من وجود الجداول الخمسة الأساسية
      final isValid = await _validateDatabaseTables(tempVerifyFile.path);
      if (!isValid) {
        await tempVerifyFile.delete();
        return false;
      }

      // 2. إغلاق اتصال قاعدة البيانات الحالي بأمان
      await AppDatabase.instance.close();

      // 3. تنظيف ملفات WAL و SHM السابقة إن وجدت
      final dbPath = await getDatabasesPath();
      final destinationPath = p.join(dbPath, DatabaseConstants.databaseName);

      final walFile = File('$destinationPath-wal');
      if (await walFile.exists()) await walFile.delete();
      final shmFile = File('$destinationPath-shm');
      if (await shmFile.exists()) await shmFile.delete();

      // 4. استبدال ملف قاعدة البيانات الحالي بالملف المستورد
      await tempVerifyFile.copy(destinationPath);
      await tempVerifyFile.delete();

      // 5. إعادة فتح قاعدة البيانات (حيث ستقوم دالة _ensureSchemaUpToDate بترقية المخطط تلقائياً)
      await AppDatabase.instance.database;

      // 6. إبطال وإعادة تحميل كافة مزودات Riverpod فوراً
      _invalidateAllProviders(callerRef ?? _ref);

      return true;
    } catch (_) {
      if (await tempVerifyFile.exists()) {
        try {
          await tempVerifyFile.delete();
        } catch (_) {}
      }
      try {
        await AppDatabase.instance.database;
      } catch (_) {}
      return false;
    }
  }

  /// الحالة ب: استعادة أرشيف .zip شامل يحتوي على قاعدة البيانات ومجلد الصور app_media/
  Future<bool> _restoreFromZipArchive(File zipFile, Ref? callerRef) async {
    final tempDir = await getTemporaryDirectory();
    final restoreTempDir = Directory(
      p.join(tempDir.path, 'my_cars_restore_${DateTime.now().millisecondsSinceEpoch}'),
    );
    await restoreTempDir.create(recursive: true);

    try {
      // 1. فك ضغط الأرشيف في المجلد المؤقت مع حماية المسارات
      final bytes = await zipFile.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);

      for (final item in archive) {
        if (item.isFile) {
          final normalizedName = p.normalize(item.name);
          final targetFilePath = p.join(restoreTempDir.path, normalizedName);
          // حماية أمنية ضد هجمات Zip-Slip
          if (p.isWithin(restoreTempDir.path, targetFilePath)) {
            final outFile = File(targetFilePath);
            await outFile.parent.create(recursive: true);
            final content = item.content as List<int>;
            await outFile.writeAsBytes(content);
          }
        }
      }

      // 2. البحث عن ملف قاعدة البيانات داخل المجلد المفكوك
      final sqliteFile = _findSqliteFile(restoreTempDir);
      if (sqliteFile == null) {
        await restoreTempDir.delete(recursive: true);
        return false;
      }

      // 3. التحقق من سلامة الجداول الخمسة الأساسية
      final isValid = await _validateDatabaseTables(sqliteFile.path);
      if (!isValid) {
        await restoreTempDir.delete(recursive: true);
        return false;
      }

      // 4. إغلاق اتصال قاعدة البيانات الحالي بأمان
      await AppDatabase.instance.close();

      final dbPath = await getDatabasesPath();
      final destinationPath = p.join(dbPath, DatabaseConstants.databaseName);

      // تنظيف ملفات WAL و SHM السابقة
      final walFile = File('$destinationPath-wal');
      if (await walFile.exists()) await walFile.delete();
      final shmFile = File('$destinationPath-shm');
      if (await shmFile.exists()) await shmFile.delete();

      // 5. استبدال ملف قاعدة البيانات بالملف المستخرج
      await sqliteFile.copy(destinationPath);

      // 6. نسخ جميع الصور المستخرجة من app_media/ إلى مجلد الوسائط الدائم للتطبيق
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
          }
        }
      }

      // 7. تنظيف المجلد المؤقت
      await restoreTempDir.delete(recursive: true);

      // 8. إعادة فتح قاعدة البيانات (تفعيل تلقائي لترقية المخطط)
      await AppDatabase.instance.database;

      // 9. إبطال وإعادة تحميل كافة مزودات Riverpod فوراً
      _invalidateAllProviders(callerRef ?? _ref);

      return true;
    } catch (_) {
      if (await restoreTempDir.exists()) {
        try {
          await restoreTempDir.delete(recursive: true);
        } catch (_) {}
      }
      try {
        await AppDatabase.instance.database;
      } catch (_) {}
      return false;
    }
  }

  /// قراءة أول 16 بايت من الملف
  Future<List<int>> _readFileHeader(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open(mode: FileMode.read);
      return await raf.read(16);
    } catch (_) {
      return [];
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
    }
  }

  /// التحقق من بصمة ملفات الأرشيف المضغوط ZIP
  bool _isZip(List<int> bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
            (bytes[2] == 0x05 && bytes[3] == 0x06) ||
            (bytes[2] == 0x07 && bytes[3] == 0x08) ||
            (bytes[2] == 0x01 && bytes[3] == 0x02));
  }

  /// التحقق من بصمة ملفات SQLite (SQLite format 3)
  bool _isSqlite(List<int> bytes) {
    if (bytes.length < 15) return false;
    return String.fromCharCodes(bytes.take(15)) == 'SQLite format 3';
  }

  /// فحص وجود الجداول الخمسة الأساسية في ملف SQLite المراد استعادته
  Future<bool> _validateDatabaseTables(String dbFilePath) async {
    Database? tempDb;
    try {
      tempDb = await openReadOnlyDatabase(dbFilePath);
      final tables = await tempDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tableNames = tables
          .map((r) => r['name'] as String?)
          .whereType<String>()
          .toSet();

      final requiredTables = [
        DatabaseConstants.tableUserProfile,
        DatabaseConstants.tableVehicles,
        DatabaseConstants.tableOdometerReadings,
        DatabaseConstants.tableMaintenanceRecords,
        DatabaseConstants.tableAppSettings,
      ];

      return requiredTables.every(tableNames.contains);
    } catch (_) {
      return false;
    } finally {
      try {
        await tempDb?.close();
      } catch (_) {}
    }
  }

  /// البحث عن ملف قاعدة البيانات داخل مجلد فك الأرشيف
  File? _findSqliteFile(Directory dir) {
    final directMyCars = File(p.join(dir.path, DatabaseConstants.databaseName));
    if (directMyCars.existsSync()) return directMyCars;

    final directLegacy = File(p.join(dir.path, DatabaseConstants.legacyDatabaseName));
    if (directLegacy.existsSync()) return directLegacy;

    final entities = dir.listSync(recursive: true);
    for (final entity in entities) {
      if (entity is File) {
        final name = p.basename(entity.path).toLowerCase();
        if (name.endsWith('.db') || name.endsWith('.sqlite')) {
          return entity;
        }
      }
    }

    // فحص البصمة الرقمية للملفات غير ذات الامتداد
    for (final entity in entities) {
      if (entity is File) {
        try {
          final raf = entity.openSync(mode: FileMode.read);
          final header = raf.readSync(16);
          raf.closeSync();
          if (_isSqlite(header)) {
            return entity;
          }
        } catch (_) {}
      }
    }

    return null;
  }

  /// إبطال صلاحية كافة المزودات الرئيسية لتحديث الواجهات فوراً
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
      ref.invalidate(reportsDataProvider);
      ref.invalidate(documentsProvider);
      ref.invalidate(savedDriverNamesProvider);
      ref.invalidate(appCurrencyProvider);
    } catch (_) {}
  }
}
