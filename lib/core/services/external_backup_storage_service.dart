import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// وجهات النسخ الاحتياطي المعتمدة في التطبيق
enum BackupDestination {
  /// التخزين الداخلي الخاص بالتطبيق (MyCars_Backups)
  internalAppStorage,

  /// مجلد خارجي يختاره المستخدم عبر Android SAF
  userSelectedExternalStorage,

  /// التصدير والمشاركة عبر ورقة المشاركة في النظام
  shareExport,
}

/// حالة ارتباط مجلد النسخ الاحتياطي الخارجي
enum ExternalDirectoryStatus {
  /// لم يختر المستخدم مجلداً بعد
  notConfigured,

  /// المجلد مرتبط ويملك التطبيق إذن القراءة والكتابة
  connected,

  /// فُقد إذن SAF أو تم إلغاؤه من إعدادات النظام أو بعد إعادة التثبيت
  permissionLost,

  /// المجلد غير متاح (محذوف أو بطاقة الذاكرة مزالة أو المزود غير متوفر)
  unavailable,

  /// المنصة الحالية لا تدعم Android SAF
  unsupportedPlatform,
}

/// بيانات حالة مجلد النسخ الاحتياطي الخارجي للعرض في الواجهة
class ExternalDirectoryInfo {
  final ExternalDirectoryStatus status;
  final String? treeUri;
  final String? displayName;
  final DateTime? lastBackupAt;
  final int? lastBackupSizeBytes;
  final String? lastBackupFileName;
  final String? lastError;

  const ExternalDirectoryInfo({
    this.status = ExternalDirectoryStatus.notConfigured,
    this.treeUri,
    this.displayName,
    this.lastBackupAt,
    this.lastBackupSizeBytes,
    this.lastBackupFileName,
    this.lastError,
  });

  bool get isConfigured => treeUri != null && treeUri!.trim().isNotEmpty;
  bool get isConnected => status == ExternalDirectoryStatus.connected;
  bool get needsReauthorization =>
      status == ExternalDirectoryStatus.permissionLost ||
      status == ExternalDirectoryStatus.unavailable;

  ExternalDirectoryInfo copyWith({
    ExternalDirectoryStatus? status,
    String? treeUri,
    String? displayName,
    DateTime? lastBackupAt,
    int? lastBackupSizeBytes,
    String? lastBackupFileName,
    String? lastError,
  }) {
    return ExternalDirectoryInfo(
      status: status ?? this.status,
      treeUri: treeUri ?? this.treeUri,
      displayName: displayName ?? this.displayName,
      lastBackupAt: lastBackupAt ?? this.lastBackupAt,
      lastBackupSizeBytes: lastBackupSizeBytes ?? this.lastBackupSizeBytes,
      lastBackupFileName: lastBackupFileName ?? this.lastBackupFileName,
      lastError: lastError ?? this.lastError,
    );
  }
}

/// نتيجة اختيار مجلد النسخ الاحتياطي الخارجي عبر منتقي النظام
class ExternalDirectoryPickResult {
  final bool success;
  final bool isCancelled;
  final String? treeUri;
  final String? displayName;
  final String? errorCode;
  final String? errorMessage;

  const ExternalDirectoryPickResult({
    required this.success,
    this.isCancelled = false,
    this.treeUri,
    this.displayName,
    this.errorCode,
    this.errorMessage,
  });

  factory ExternalDirectoryPickResult.cancelled() =>
      const ExternalDirectoryPickResult(success: false, isCancelled: true);

  factory ExternalDirectoryPickResult.failed(
    String message, {
    String? errorCode,
  }) => ExternalDirectoryPickResult(
    success: false,
    errorCode: errorCode,
    errorMessage: message,
  );
}

/// نتيجة التحقق من صلاحية المجلد المحفوظ
class ExternalDirectoryPermissionCheck {
  final bool hasPermission;
  final bool exists;
  final bool canWrite;
  final String? displayName;
  final String reason;

  const ExternalDirectoryPermissionCheck({
    required this.hasPermission,
    required this.exists,
    required this.canWrite,
    this.displayName,
    this.reason = 'ok',
  });
}

/// نتيجة حفظ ملف نسخة احتياطية في المجلد الخارجي
class ExternalBackupSaveResult {
  final bool success;
  final bool isCancelled;
  final bool permissionLost;
  final bool directoryUnavailable;
  final bool insufficientStorage;
  final String? fileUri;
  final String? fileName;
  final int sizeBytes;
  final bool verified;
  final String? errorMessage;

  const ExternalBackupSaveResult({
    required this.success,
    this.isCancelled = false,
    this.permissionLost = false,
    this.directoryUnavailable = false,
    this.insufficientStorage = false,
    this.fileUri,
    this.fileName,
    this.sizeBytes = 0,
    this.verified = false,
    this.errorMessage,
  });

  factory ExternalBackupSaveResult.cancelled() =>
      const ExternalBackupSaveResult(success: false, isCancelled: true);

  factory ExternalBackupSaveResult.permissionLost(String message) =>
      ExternalBackupSaveResult(
        success: false,
        permissionLost: true,
        errorMessage: message,
      );

  factory ExternalBackupSaveResult.directoryUnavailable(String message) =>
      ExternalBackupSaveResult(
        success: false,
        directoryUnavailable: true,
        errorMessage: message,
      );

  factory ExternalBackupSaveResult.insufficientStorage(String message) =>
      ExternalBackupSaveResult(
        success: false,
        insufficientStorage: true,
        errorMessage: message,
      );

  factory ExternalBackupSaveResult.failed(String message) =>
      ExternalBackupSaveResult(success: false, errorMessage: message);
}

/// نتيجة اختيار ملف نسخة احتياطية من الهاتف للاستيراد
class ExternalBackupFilePickResult {
  final bool success;
  final bool isCancelled;
  final String? tempFilePath;
  final String? displayName;
  final int sizeBytes;
  final String? errorMessage;

  const ExternalBackupFilePickResult({
    required this.success,
    this.isCancelled = false,
    this.tempFilePath,
    this.displayName,
    this.sizeBytes = 0,
    this.errorMessage,
  });

  factory ExternalBackupFilePickResult.cancelled() =>
      const ExternalBackupFilePickResult(success: false, isCancelled: true);

  factory ExternalBackupFilePickResult.failed(String message) =>
      ExternalBackupFilePickResult(success: false, errorMessage: message);
}

/// عنصر ملف نسخة احتياطية داخل المجلد الخارجي
class ExternalBackupFileEntry {
  final String name;
  final String uri;
  final int sizeBytes;
  final DateTime? lastModified;

  const ExternalBackupFileEntry({
    required this.name,
    required this.uri,
    required this.sizeBytes,
    this.lastModified,
  });
}

/// واجهة تجريدية لطبقة التخزين الخارجي (تسمح بحقن بديل وهمي في الاختبارات)
abstract class ExternalBackupStorageGateway {
  static const String defaultPublicDocumentsFolderName =
      'Documents/MyCars_Backups';

  bool get isSupportedPlatform;

  Future<ExternalDirectoryPickResult> pickBackupDirectory();

  Future<ExternalDirectoryPermissionCheck> checkBackupDirectoryPermission(
    String treeUri,
  );

  Future<bool> releaseBackupDirectoryPermission(String treeUri);

  Future<ExternalBackupSaveResult> saveBackupFile({
    required String treeUri,
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  });

  /// حفظ النسخة الاحتياطية مباشرة في المجلد المعتمد الثابت Documents/MyCars_Backups
  Future<ExternalBackupSaveResult> saveBackupToPublicDocuments({
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  });

  /// حفظ نسخة احتياطية لمرة واحدة في مكان يختاره المستخدم في كل مرة (ACTION_CREATE_DOCUMENT)
  Future<ExternalBackupSaveResult> saveBackupOneTimeWithPicker({
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  });

  Future<ExternalBackupFilePickResult> pickBackupFile();

  Future<List<ExternalBackupFileEntry>> listBackupFiles(String treeUri);

  Future<bool> deleteBackupFile({
    required String fileUri,
    required String expectedName,
  });
}

/// التنفيذ الفعلي عبر Android MethodChannel (SAF)
class MethodChannelExternalBackupStorageGateway
    implements ExternalBackupStorageGateway {
  static const MethodChannel _channel = MethodChannel(
    'com.mycars.backup/storage',
  );

  @override
  bool get isSupportedPlatform => Platform.isAndroid;

  @override
  Future<ExternalDirectoryPickResult> pickBackupDirectory() async {
    if (!isSupportedPlatform) {
      return ExternalDirectoryPickResult.failed(
        'ميزة اختيار المجلد الخارجي عبر SAF متاحة على Android فقط',
        errorCode: 'unsupported_platform',
      );
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'pickBackupDirectory',
      );
      if (raw == null) {
        return ExternalDirectoryPickResult.failed('تعذر ربط المجلد المختار');
      }
      final status = raw['status']?.toString();
      if (status == 'cancelled') {
        return ExternalDirectoryPickResult.cancelled();
      }
      if (status == 'ok') {
        final uri = raw['treeUri']?.toString();
        if (uri == null || uri.isEmpty) {
          return ExternalDirectoryPickResult.failed('تعذر قراءة معرف المجلد');
        }
        return ExternalDirectoryPickResult(
          success: true,
          treeUri: uri,
          displayName: raw['displayName']?.toString(),
        );
      }
      return ExternalDirectoryPickResult.failed(
        raw['message']?.toString() ?? 'تعذر ربط المجلد المختار',
        errorCode: raw['code']?.toString(),
      );
    } on MissingPluginException {
      return ExternalDirectoryPickResult.failed(
        'طبقة التخزين الخارجي غير متوفرة على هذا الجهاز',
        errorCode: 'missing_plugin',
      );
    } catch (_) {
      return ExternalDirectoryPickResult.failed('تعذر فتح منتقي المجلدات');
    }
  }

  @override
  Future<ExternalDirectoryPermissionCheck> checkBackupDirectoryPermission(
    String treeUri,
  ) async {
    if (!isSupportedPlatform) {
      return const ExternalDirectoryPermissionCheck(
        hasPermission: false,
        exists: false,
        canWrite: false,
        reason: 'unsupported_platform',
      );
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'checkBackupDirectoryPermission',
        {'treeUri': treeUri},
      );
      if (raw == null) {
        return const ExternalDirectoryPermissionCheck(
          hasPermission: false,
          exists: false,
          canWrite: false,
          reason: 'directory_unavailable',
        );
      }
      return ExternalDirectoryPermissionCheck(
        hasPermission: raw['hasPermission'] == true,
        exists: raw['exists'] == true,
        canWrite: raw['canWrite'] == true,
        displayName: raw['displayName']?.toString(),
        reason: raw['reason']?.toString() ?? 'ok',
      );
    } catch (_) {
      return const ExternalDirectoryPermissionCheck(
        hasPermission: false,
        exists: false,
        canWrite: false,
        reason: 'directory_unavailable',
      );
    }
  }

  @override
  Future<bool> releaseBackupDirectoryPermission(String treeUri) async {
    if (!isSupportedPlatform) return true;
    try {
      final res = await _channel.invokeMethod<bool>(
        'releaseBackupDirectoryPermission',
        {'treeUri': treeUri},
      );
      return res ?? true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<ExternalBackupSaveResult> saveBackupFile({
    required String treeUri,
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  }) async {
    if (!isSupportedPlatform) {
      return ExternalBackupSaveResult.failed(
        'الحفظ الخارجي عبر SAF متاح على Android فقط',
      );
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'saveBackupFile',
        {
          'treeUri': treeUri,
          'sourcePath': sourcePath,
          'fileName': fileName,
          'mimeType': mimeType,
        },
      );
      if (raw == null) {
        return ExternalBackupSaveResult.failed('تعذر حفظ النسخة الاحتياطية');
      }

      final status = raw['status']?.toString();
      final message =
          raw['message']?.toString() ?? 'تعذر حفظ النسخة الاحتياطية';

      if (status == 'ok') {
        return ExternalBackupSaveResult(
          success: true,
          fileUri: raw['fileUri']?.toString(),
          fileName: raw['fileName']?.toString() ?? fileName,
          sizeBytes: (raw['sizeBytes'] as num?)?.toInt() ?? 0,
          verified: raw['verified'] == true,
        );
      }
      if (status == 'permission_lost') {
        return ExternalBackupSaveResult.permissionLost(message);
      }
      if (status == 'directory_unavailable') {
        return ExternalBackupSaveResult.directoryUnavailable(message);
      }
      if (status == 'insufficient_storage') {
        return ExternalBackupSaveResult.insufficientStorage(message);
      }
      return ExternalBackupSaveResult.failed(message);
    } on MissingPluginException {
      return ExternalBackupSaveResult.failed(
        'طبقة التخزين الخارجي غير متوفرة على هذا الجهاز',
      );
    } catch (_) {
      return ExternalBackupSaveResult.failed('تعذر حفظ النسخة الاحتياطية');
    }
  }

  @override
  Future<ExternalBackupSaveResult> saveBackupToPublicDocuments({
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  }) async {
    if (!isSupportedPlatform) {
      return ExternalBackupSaveResult.failed(
        'الحفظ في مجلد المستندات متاح على Android فقط',
      );
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'saveBackupToPublicDocuments',
        {
          'sourcePath': sourcePath,
          'fileName': fileName,
          'mimeType': mimeType,
        },
      );
      return _parseSaveResult(raw, fileName);
    } on MissingPluginException {
      return ExternalBackupSaveResult.failed(
        'طبقة التخزين الخارجي غير متوفرة على هذا الجهاز',
      );
    } catch (_) {
      return ExternalBackupSaveResult.failed(
        'تعذر حفظ النسخة الاحتياطية في مجلد المستندات',
      );
    }
  }

  @override
  Future<ExternalBackupSaveResult> saveBackupOneTimeWithPicker({
    required String sourcePath,
    required String fileName,
    String mimeType = 'application/zip',
  }) async {
    if (!isSupportedPlatform) {
      return ExternalBackupSaveResult.failed(
        'اختيار مكان الحفظ متاح على Android فقط',
      );
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'saveBackupOneTimeWithPicker',
        {
          'sourcePath': sourcePath,
          'fileName': fileName,
          'mimeType': mimeType,
        },
      );
      return _parseSaveResult(raw, fileName);
    } on MissingPluginException {
      return ExternalBackupSaveResult.failed(
        'طبقة التخزين الخارجي غير متوفرة على هذا الجهاز',
      );
    } catch (_) {
      return ExternalBackupSaveResult.failed('تعذر حفظ النسخة الاحتياطية');
    }
  }

  ExternalBackupSaveResult _parseSaveResult(
    Map<String, dynamic>? raw,
    String fallbackFileName,
  ) {
    if (raw == null) {
      return ExternalBackupSaveResult.failed('تعذر حفظ النسخة الاحتياطية');
    }
    final status = raw['status']?.toString();
    final message = raw['message']?.toString() ?? 'تعذر حفظ النسخة الاحتياطية';
    if (status == 'cancelled') {
      return ExternalBackupSaveResult.cancelled();
    }
    if (status == 'ok') {
      return ExternalBackupSaveResult(
        success: true,
        fileUri: raw['fileUri']?.toString(),
        fileName: raw['fileName']?.toString() ?? fallbackFileName,
        sizeBytes: (raw['sizeBytes'] as num?)?.toInt() ?? 0,
        verified: raw['verified'] == true,
      );
    }
    if (status == 'permission_lost') {
      return ExternalBackupSaveResult.permissionLost(message);
    }
    if (status == 'directory_unavailable') {
      return ExternalBackupSaveResult.directoryUnavailable(message);
    }
    if (status == 'insufficient_storage') {
      return ExternalBackupSaveResult.insufficientStorage(message);
    }
    return ExternalBackupSaveResult.failed(message);
  }

  @override
  Future<ExternalBackupFilePickResult> pickBackupFile() async {
    if (!isSupportedPlatform) {
      return ExternalBackupFilePickResult.failed(
        'منتقي SAF متاح على Android فقط',
      );
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'pickBackupFile',
      );
      if (raw == null) {
        return ExternalBackupFilePickResult.failed(
          'تعذر فتح ملف النسخة الاحتياطية',
        );
      }
      final status = raw['status']?.toString();
      if (status == 'cancelled') {
        return ExternalBackupFilePickResult.cancelled();
      }
      if (status == 'ok') {
        final tempPath = raw['tempPath']?.toString();
        if (tempPath == null || tempPath.isEmpty) {
          return ExternalBackupFilePickResult.failed(
            'تعذر قراءة الملف المختار',
          );
        }
        return ExternalBackupFilePickResult(
          success: true,
          tempFilePath: tempPath,
          displayName: raw['displayName']?.toString(),
          sizeBytes: (raw['sizeBytes'] as num?)?.toInt() ?? 0,
        );
      }
      return ExternalBackupFilePickResult.failed(
        raw['message']?.toString() ?? 'تعذر فتح ملف النسخة الاحتياطية',
      );
    } catch (_) {
      return ExternalBackupFilePickResult.failed(
        'تعذر فتح ملف النسخة الاحتياطية',
      );
    }
  }

  @override
  Future<List<ExternalBackupFileEntry>> listBackupFiles(String treeUri) async {
    if (!isSupportedPlatform) return const [];
    try {
      final rawList = await _channel.invokeListMethod<dynamic>(
        'listBackupFiles',
        {'treeUri': treeUri},
      );
      if (rawList == null) return const [];
      return rawList
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (m) => ExternalBackupFileEntry(
              name: (m['name'] ?? '').toString(),
              uri: (m['uri'] ?? '').toString(),
              sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
              lastModified: m['lastModified'] is num
                  ? DateTime.fromMillisecondsSinceEpoch(
                      (m['lastModified'] as num).toInt(),
                    )
                  : null,
            ),
          )
          .where((e) => e.name.isNotEmpty && e.uri.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<bool> deleteBackupFile({
    required String fileUri,
    required String expectedName,
  }) async {
    if (!isSupportedPlatform) return false;
    try {
      final res = await _channel.invokeMethod<bool>('deleteBackupFile', {
        'fileUri': fileUri,
        'expectedName': expectedName,
      });
      return res ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// موفر بوابة التخزين الخارجي (قابل للاستبدال في الاختبارات)
final externalBackupStorageGatewayProvider =
    Provider<ExternalBackupStorageGateway>((ref) {
      return MethodChannelExternalBackupStorageGateway();
    });
