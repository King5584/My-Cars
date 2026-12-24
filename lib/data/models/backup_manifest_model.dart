import 'dart:convert';

import '../../core/services/external_backup_storage_service.dart';

class BackupMediaEntry {
  final String path;
  final int sizeBytes;
  final String sha256;

  const BackupMediaEntry({
    required this.path,
    required this.sizeBytes,
    required this.sha256,
  });

  Map<String, dynamic> toJson() => {
    'path': path,
    'sizeBytes': sizeBytes,
    'sha256': sha256,
  };

  factory BackupMediaEntry.fromJson(Map<String, dynamic> json) {
    return BackupMediaEntry(
      path: (json['path'] ?? '').toString(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      sha256: (json['sha256'] ?? '').toString(),
    );
  }
}

/// نموذج ملف manifest.json لصيغة النسخ الاحتياطي الحديثة Backup Format v2
class BackupManifestModel {
  static const int currentFormatVersion = 2;

  final int backupFormatVersion;
  final String appName;
  final String appVersion;
  final int databaseVersion;
  final String createdAt;
  final String backupType; // manual | automatic | safety
  final String databaseFile;
  final String databaseChecksum;
  final List<BackupMediaEntry> mediaFiles;
  final int mediaCount;
  final int totalBytes;
  final Map<String, dynamic> preferences;

  const BackupManifestModel({
    this.backupFormatVersion = currentFormatVersion,
    this.appName = 'My Cars',
    required this.appVersion,
    required this.databaseVersion,
    required this.createdAt,
    required this.backupType,
    this.databaseFile = 'database/my_cars.db',
    required this.databaseChecksum,
    this.mediaFiles = const [],
    required this.mediaCount,
    required this.totalBytes,
    this.preferences = const {},
  });

  Map<String, dynamic> toJson() => {
    'backupFormatVersion': backupFormatVersion,
    'appName': appName,
    'appVersion': appVersion,
    'databaseVersion': databaseVersion,
    'createdAt': createdAt,
    'backupType': backupType,
    'databaseFile': databaseFile,
    'databaseChecksum': databaseChecksum,
    'mediaFiles': mediaFiles.map((e) => e.toJson()).toList(),
    'metadata': {'mediaCount': mediaCount, 'totalBytes': totalBytes},
    if (preferences.isNotEmpty) 'preferences': preferences,
  };

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory BackupManifestModel.fromJson(Map<String, dynamic> json) {
    final rawMedia = json['mediaFiles'] as List<dynamic>? ?? const [];
    final media = rawMedia
        .whereType<Map<String, dynamic>>()
        .map(BackupMediaEntry.fromJson)
        .toList();
    final meta = json['metadata'] as Map<String, dynamic>? ?? const {};
    final prefs = json['preferences'] as Map<String, dynamic>? ?? const {};

    return BackupManifestModel(
      backupFormatVersion: (json['backupFormatVersion'] as num?)?.toInt() ?? 1,
      appName: (json['appName'] ?? 'My Cars').toString(),
      appVersion: (json['appVersion'] ?? '1.0.0').toString(),
      databaseVersion:
          (json['databaseVersion'] as num?)?.toInt() ??
          (json['schemaVersion'] as num?)?.toInt() ??
          1,
      createdAt: (json['createdAt'] ?? json['exportedAt'] ?? '').toString(),
      backupType: (json['backupType'] ?? 'manual').toString(),
      databaseFile:
          (json['databaseFile'] ?? json['databaseName'] ?? 'my_cars.db')
              .toString(),
      databaseChecksum: (json['databaseChecksum'] ?? '').toString(),
      mediaFiles: media,
      mediaCount:
          (meta['mediaCount'] as num?)?.toInt() ??
          (json['imageCount'] as num?)?.toInt() ??
          media.length,
      totalBytes: (meta['totalBytes'] as num?)?.toInt() ?? 0,
      preferences: prefs,
    );
  }
}

/// نتيجة مفصلة لعملية الاستعادة لتوضيح حالة الصور والأخطاء للمستخدم
class BackupRestoreResult {
  final bool success;
  final bool isCancelled;
  final int formatVersion;
  final bool containsMedia;
  final int restoredMediaCount;
  final String? errorMessage;

  const BackupRestoreResult({
    required this.success,
    this.isCancelled = false,
    this.formatVersion = 1,
    this.containsMedia = false,
    this.restoredMediaCount = 0,
    this.errorMessage,
  });

  factory BackupRestoreResult.cancelled() =>
      const BackupRestoreResult(success: false, isCancelled: true);

  factory BackupRestoreResult.failed(String message) =>
      BackupRestoreResult(success: false, errorMessage: message);
}

/// مراحل تقدم النسخ الاحتياطي أو الاستعادة لعرضها في الواجهة دون نسب وهمية
enum BackupProgressStage {
  idle,
  preparingDatabase,
  collectingMedia,
  validatingArchive,
  savingExternal,
  creatingSafetyBackup,
  applyingRestore,
  completed,
}

/// معاينة معلومات ملف نسخة احتياطية قبل تأكيد الاستعادة
class BackupPreviewInfo {
  final String filePath;
  final String displayName;
  final int sizeBytes;
  final bool isZip;
  final int formatVersion;
  final String? appVersion;
  final int databaseVersion;
  final DateTime? createdAt;
  final int? vehicleCount;
  final int mediaCount;
  final bool isCompatible;
  final String? errorMessage;
  final bool isTemporaryCopy;

  const BackupPreviewInfo({
    required this.filePath,
    required this.displayName,
    required this.sizeBytes,
    required this.isZip,
    this.formatVersion = 1,
    this.appVersion,
    this.databaseVersion = 0,
    this.createdAt,
    this.vehicleCount,
    this.mediaCount = 0,
    this.isCompatible = true,
    this.errorMessage,
    this.isTemporaryCopy = false,
  });

  factory BackupPreviewInfo.invalid({
    required String filePath,
    required String displayName,
    required int sizeBytes,
    required String errorMessage,
    bool isTemporaryCopy = false,
  }) => BackupPreviewInfo(
    filePath: filePath,
    displayName: displayName,
    sizeBytes: sizeBytes,
    isZip: false,
    isCompatible: false,
    errorMessage: errorMessage,
    isTemporaryCopy: isTemporaryCopy,
  );
}

/// عنصر نسخة احتياطية داخلية للعرض والاستعادة المباشرة
class InternalBackupFileInfo {
  final String filePath;
  final String fileName;
  final String backupType; // manual | automatic | safety
  final int sizeBytes;
  final DateTime lastModified;

  const InternalBackupFileInfo({
    required this.filePath,
    required this.fileName,
    required this.backupType,
    required this.sizeBytes,
    required this.lastModified,
  });
}

/// حالة نظام النسخ الاحتياطي للعرض في الشاشة
class BackupStatusSnapshot {
  final DateTime? lastSuccessfulBackupAt;
  final DateTime? lastDataChangeAt;
  final DateTime? lastCheckAt;
  final String status; // up_to_date | pending_changes | failed | never
  final String? lastError;
  final String? lastChecksum;
  final bool autoBackupEnabled;
  final int autoBackupsCount;
  final int manualBackupsCount;
  final int safetyBackupsCount;
  final int totalStorageBytes;
  final ExternalDirectoryInfo externalDirectory;

  const BackupStatusSnapshot({
    this.lastSuccessfulBackupAt,
    this.lastDataChangeAt,
    this.lastCheckAt,
    this.status = 'never',
    this.lastError,
    this.lastChecksum,
    this.autoBackupEnabled = true,
    this.autoBackupsCount = 0,
    this.manualBackupsCount = 0,
    this.safetyBackupsCount = 0,
    this.totalStorageBytes = 0,
    this.externalDirectory = const ExternalDirectoryInfo(),
  });

  int get totalInternalBackupsCount =>
      autoBackupsCount + manualBackupsCount + safetyBackupsCount;

  bool get hasPendingChanges {
    if (lastSuccessfulBackupAt == null) return true;
    if (lastDataChangeAt == null) return false;
    return lastDataChangeAt!.isAfter(lastSuccessfulBackupAt!);
  }
}
