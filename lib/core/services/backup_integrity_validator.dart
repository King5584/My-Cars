import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../data/models/backup_manifest_model.dart';
import '../constants/database_constants.dart';

class BackupValidationResult {
  final bool isValid;
  final int formatVersion;
  final int databaseVersion;
  final BackupManifestModel? manifest;
  final File? sqliteFile;
  final String? errorMessage;

  const BackupValidationResult({
    required this.isValid,
    this.formatVersion = 1,
    this.databaseVersion = 0,
    this.manifest,
    this.sqliteFile,
    this.errorMessage,
  });

  factory BackupValidationResult.fail(String message) =>
      BackupValidationResult(isValid: false, errorMessage: message);
}

/// خدمة التحقق الصارم من سلامة ملفات النسخ الاحتياطي (ZIP v1 / v2 وملفات SQLite الخام)
class BackupIntegrityValidator {
  BackupIntegrityValidator._();

  static const int maxArchiveEntries = 5000;
  static const int maxTotalExtractedBytes = 500 * 1024 * 1024; // 500 MB

  static String computeSha256(List<int> bytes) {
    return sha256.convert(bytes).toString();
  }

  static Future<String> computeFileSha256(File file) async {
    final bytes = await file.readAsBytes();
    return computeSha256(bytes);
  }

  /// التحقق من أن مسار الملف داخل الأرشيف آمن ولا يحاول الهروب (ZIP Slip)
  static bool isSafeArchivePath(String entryName, String extractRootPath) {
    final sanitized = entryName.replaceAll('\\', '/').trim();
    if (sanitized.isEmpty ||
        sanitized.startsWith('/') ||
        sanitized.contains('..') ||
        RegExp(r'^[a-zA-Z]:').hasMatch(sanitized)) {
      return false;
    }
    final normalized = p.normalize(sanitized);
    if (normalized.startsWith('..') || p.isAbsolute(normalized)) {
      return false;
    }
    final target = p.join(extractRootPath, normalized);
    return p.isWithin(extractRootPath, target);
  }

  /// فك الأرشيف إلى مجلد مؤقت والتحقق من manifest وChecksums وZIP Slip وسلامة SQLite
  static Future<BackupValidationResult> extractAndValidateZip({
    required File zipFile,
    required Directory extractDir,
  }) async {
    try {
      if (!await zipFile.exists()) {
        return BackupValidationResult.fail('ملف النسخة الاحتياطية غير موجود');
      }

      final bytes = await zipFile.readAsBytes();
      final Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes);
      } catch (_) {
        return BackupValidationResult.fail(
          'ملف النسخة الاحتياطية تالف ولا يمكن فك ضغطه',
        );
      }

      if (archive.isEmpty) {
        return BackupValidationResult.fail('ملف النسخة الاحتياطية فارغ');
      }
      if (archive.length > maxArchiveEntries) {
        return BackupValidationResult.fail(
          'الأرشيف يحتوي على عدد ملفات يتجاوز الحد المسموح به',
        );
      }

      int totalExtractedBytes = 0;
      for (final item in archive) {
        if (!item.isFile) continue;

        if (!isSafeArchivePath(item.name, extractDir.path)) {
          return BackupValidationResult.fail(
            'تم رفض الأرشيف لاحتوائه على مسار غير آمن',
          );
        }

        final content = item.content as List<int>;
        totalExtractedBytes += content.length;
        if (totalExtractedBytes > maxTotalExtractedBytes) {
          return BackupValidationResult.fail(
            'حجم الملفات المستخرجة يتجاوز الحد الآمن المسموح به',
          );
        }

        final normalized = p.normalize(item.name.replaceAll('\\', '/'));
        final outFile = File(p.join(extractDir.path, normalized));
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(content);
      }

      // قراءة manifest.json إن وجد
      BackupManifestModel? manifest;
      final manifestFile = File(p.join(extractDir.path, 'manifest.json'));
      if (await manifestFile.exists()) {
        try {
          final decoded = jsonDecode(await manifestFile.readAsString());
          if (decoded is! Map<String, dynamic>) {
            return BackupValidationResult.fail('صيغة manifest.json غير صالحة');
          }
          manifest = BackupManifestModel.fromJson(decoded);
        } catch (_) {
          return BackupValidationResult.fail('تعذر قراءة بيانات manifest.json');
        }
      }

      final formatVersion = manifest?.backupFormatVersion ?? 1;
      if (formatVersion > BackupManifestModel.currentFormatVersion) {
        return BackupValidationResult.fail(
          'إصدار صيغة النسخة الاحتياطية ($formatVersion) أحدث من الإصدار المدعوم حالياً',
        );
      }

      // تحديد ملف قاعدة البيانات
      File? sqliteFile;
      if (manifest != null && formatVersion >= 2) {
        if (!isSafeArchivePath(manifest.databaseFile, extractDir.path)) {
          return BackupValidationResult.fail('مسار قاعدة البيانات في manifest غير آمن');
        }
        final candidate = File(
          p.join(extractDir.path, p.normalize(manifest.databaseFile)),
        );
        if (!await candidate.exists()) {
          return BackupValidationResult.fail('ملف قاعدة البيانات مفقود داخل النسخة');
        }
        sqliteFile = candidate;

        // التحقق من Checksum قاعدة البيانات
        if (manifest.databaseChecksum.isEmpty) {
          return BackupValidationResult.fail('بصمة التحقق (Checksum) مفقودة لقاعدة البيانات');
        }
        final actualDbHash = await computeFileSha256(sqliteFile);
        if (actualDbHash != manifest.databaseChecksum) {
          return BackupValidationResult.fail(
            'فشل التحقق من سلامة قاعدة البيانات (عدم تطابق Checksum)',
          );
        }

        // التحقق من وجود وسلامة كل ملف وسائط مسجل في manifest
        for (final media in manifest.mediaFiles) {
          if (!isSafeArchivePath(media.path, extractDir.path)) {
            return BackupValidationResult.fail('مسار ملف وسائط غير آمن داخل manifest');
          }
          final mediaFile = File(
            p.join(extractDir.path, p.normalize(media.path)),
          );
          if (!await mediaFile.exists()) {
            return BackupValidationResult.fail(
              'ملف وسائط مفقود داخل النسخة: ${p.basename(media.path)}',
            );
          }
          if (media.sha256.isNotEmpty) {
            final actualHash = await computeFileSha256(mediaFile);
            if (actualHash != media.sha256) {
              return BackupValidationResult.fail(
                'فشل التحقق من سلامة ملف وسائط: ${p.basename(media.path)}',
              );
            }
          }
        }
      } else {
        sqliteFile = findSqliteFile(extractDir);
        if (sqliteFile == null) {
          return BackupValidationResult.fail(
            'لم يتم العثور على قاعدة بيانات صالحة داخل ملف النسخة',
          );
        }
      }

      // فحص سلامة SQLite (integrity_check + foreign_key_check + user_version + core tables)
      final sqliteValidation = await validateSqliteDatabaseFile(sqliteFile);
      if (!sqliteValidation.isValid) {
        return sqliteValidation;
      }

      return BackupValidationResult(
        isValid: true,
        formatVersion: formatVersion,
        databaseVersion: sqliteValidation.databaseVersion,
        manifest: manifest,
        sqliteFile: sqliteFile,
      );
    } catch (e) {
      return BackupValidationResult.fail('تعذر التحقق من ملف النسخة الاحتياطية');
    }
  }

  /// التحقق الشامل من ملف قاعدة بيانات SQLite منفرد
  static Future<BackupValidationResult> validateSqliteDatabaseFile(
    File dbFile,
  ) async {
    if (!await dbFile.exists()) {
      return BackupValidationResult.fail('ملف قاعدة البيانات غير موجود');
    }

    // التحقق من البصمة الرقمية SQLite format 3
    final header = await readFileHeader(dbFile);
    if (!isSqliteHeader(header)) {
      return BackupValidationResult.fail('الملف المختار ليس قاعدة بيانات SQLite صالحة');
    }

    Database? tempDb;
    try {
      tempDb = await openReadOnlyDatabase(dbFile.path);

      // 1. التحقق من user_version (منع استعادة إصدار أحدث غير مدعوم)
      final versionRows = await tempDb.rawQuery('PRAGMA user_version;');
      final dbVersion = (versionRows.first.values.first as num?)?.toInt() ?? 0;
      if (dbVersion > DatabaseConstants.databaseVersion) {
        return BackupValidationResult.fail(
          'إصدار قاعدة البيانات ($dbVersion) أحدث من إصدار التطبيق الحالي (${DatabaseConstants.databaseVersion})، يرجى تحديث التطبيق أولاً',
        );
      }

      // 2. التحقق من سلامة بنية SQLite
      final integrityRows = await tempDb.rawQuery('PRAGMA integrity_check;');
      final integrityResult =
          integrityRows.first.values.first?.toString().toLowerCase() ?? '';
      if (integrityResult != 'ok') {
        return BackupValidationResult.fail(
          'قاعدة البيانات تالفة (فشل PRAGMA integrity_check)',
        );
      }

      // 3. التحقق من سلامة المفاتيح الأجنبية
      final fkRows = await tempDb.rawQuery('PRAGMA foreign_key_check;');
      if (fkRows.isNotEmpty) {
        return BackupValidationResult.fail(
          'قاعدة البيانات تحتوي على علاقات تالفة (فشل PRAGMA foreign_key_check)',
        );
      }

      // 4. التحقق من وجود الجداول الخمسة الأساسية
      final tables = await tempDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tableNames = tables
          .map((r) => r['name'] as String?)
          .whereType<String>()
          .toSet();

      const requiredTables = [
        DatabaseConstants.tableUserProfile,
        DatabaseConstants.tableVehicles,
        DatabaseConstants.tableOdometerReadings,
        DatabaseConstants.tableMaintenanceRecords,
        DatabaseConstants.tableAppSettings,
      ];

      if (!requiredTables.every(tableNames.contains)) {
        return BackupValidationResult.fail(
          'قاعدة البيانات لا تحتوي على الجداول الأساسية لتطبيق My Cars',
        );
      }

      return BackupValidationResult(
        isValid: true,
        formatVersion: 1,
        databaseVersion: dbVersion,
        sqliteFile: dbFile,
      );
    } catch (_) {
      return BackupValidationResult.fail('تعذر فتح أو فحص ملف قاعدة البيانات');
    } finally {
      try {
        await tempDb?.close();
      } catch (_) {}
    }
  }

  static Future<List<int>> readFileHeader(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open(mode: FileMode.read);
      return await raf.read(16);
    } catch (_) {
      return const [];
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
    }
  }

  static bool isZipHeader(List<int> bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
            (bytes[2] == 0x05 && bytes[3] == 0x06) ||
            (bytes[2] == 0x07 && bytes[3] == 0x08) ||
            (bytes[2] == 0x01 && bytes[3] == 0x02));
  }

  static bool isSqliteHeader(List<int> bytes) {
    if (bytes.length < 15) return false;
    return String.fromCharCodes(bytes.take(15)) == 'SQLite format 3';
  }

  static File? findSqliteFile(Directory dir) {
    final v2Candidate = File(
      p.join(dir.path, 'database', DatabaseConstants.databaseName),
    );
    if (v2Candidate.existsSync()) return v2Candidate;

    final directMyCars = File(p.join(dir.path, DatabaseConstants.databaseName));
    if (directMyCars.existsSync()) return directMyCars;

    final directLegacy = File(
      p.join(dir.path, DatabaseConstants.legacyDatabaseName),
    );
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

    for (final entity in entities) {
      if (entity is File) {
        try {
          final raf = entity.openSync(mode: FileMode.read);
          final header = raf.readSync(16);
          raf.closeSync();
          if (isSqliteHeader(header)) return entity;
        } catch (_) {}
      }
    }
    return null;
  }
}
