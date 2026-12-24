import 'package:shared_preferences/shared_preferences.dart';

/// متجر بيانات حالة النسخ الاحتياطي التلقائي وتتبع تغييرات البيانات (Dirty State)
/// يستخدم SharedPreferences دون رفع إصدار SQLite أو إشغال القاعدة
class BackupMetadataStore {
  BackupMetadataStore._();

  static const String keyLastSuccessfulBackupAt = 'last_successful_backup_at';
  static const String keyLastDataChangeAt = 'last_data_change_at';
  static const String keyLastBackupStatus = 'last_backup_status';
  static const String keyLastBackupChecksum = 'last_backup_checksum';
  static const String keyLastBackupError = 'last_backup_error';
  static const String keyLastBackupCheckAt = 'last_backup_check_at';
  static const String keyAutoBackupEnabled = 'auto_backup_enabled';

  // مفاتيح النسخ الاحتياطي الخارجي (محلية فقط لهذا التثبيت ولا تُنقل عبر النسخ الاحتياطية)
  static const String keyExternalBackupTreeUri = 'external_backup_tree_uri';
  static const String keyExternalBackupDisplayName =
      'external_backup_display_name';
  static const String keyExternalBackupLastAt = 'external_backup_last_at';
  static const String keyExternalBackupLastSizeBytes =
      'external_backup_last_size_bytes';
  static const String keyExternalBackupLastFileName =
      'external_backup_last_file_name';
  static const String keyExternalBackupLastError = 'external_backup_last_error';

  /// تسجيل حدوث تعديل على بيانات المستخدم (سيارة، صيانة، عداد، زيت، وثيقة، إعداد)
  /// لا ينشئ نسخة فورية، بل يضبط علامة التغيير فقط لمنع النسخ المكرر عند غياب التغييرات
  static Future<void> markDataChanged({
    DateTime? at,
    SharedPreferences? prefs,
  }) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      final now = (at ?? DateTime.now()).toUtc();
      await sp.setString(keyLastDataChangeAt, now.toIso8601String());
      final currentStatus = sp.getString(keyLastBackupStatus);
      if (currentStatus == 'up_to_date') {
        await sp.setString(keyLastBackupStatus, 'pending_changes');
      }
    } catch (_) {}
  }

  /// تسجيل نجاح إنشاء النسخة الاحتياطية مع حماية علامة التغيير إذا تعدلت البيانات أثناء النسخ
  static Future<void> recordBackupSuccess({
    required DateTime startedAt,
    required String checksum,
    SharedPreferences? prefs,
  }) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      final finishedUtc = DateTime.now().toUtc();
      await sp.setString(
        keyLastSuccessfulBackupAt,
        finishedUtc.toIso8601String(),
      );
      await sp.setString(keyLastBackupCheckAt, finishedUtc.toIso8601String());
      await sp.setString(keyLastBackupChecksum, checksum);
      await sp.remove(keyLastBackupError);

      // إذا حدث تغيير جديد على البيانات بعد لحظة بدء النسخة، نبقي الحالة pending_changes
      final lastChange = parseDate(sp.getString(keyLastDataChangeAt));
      final dirtyDuringBackup =
          lastChange != null && lastChange.isAfter(startedAt.toUtc());
      await sp.setString(
        keyLastBackupStatus,
        dirtyDuringBackup ? 'pending_changes' : 'up_to_date',
      );
    } catch (_) {}
  }

  static Future<void> recordBackupFailure({
    required String error,
    SharedPreferences? prefs,
  }) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      final nowUtc = DateTime.now().toUtc();
      await sp.setString(keyLastBackupCheckAt, nowUtc.toIso8601String());
      await sp.setString(keyLastBackupStatus, 'failed');
      await sp.setString(keyLastBackupError, error);
    } catch (_) {}
  }

  static Future<void> recordCheckSkipped({SharedPreferences? prefs}) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      await sp.setString(
        keyLastBackupCheckAt,
        DateTime.now().toUtc().toIso8601String(),
      );
    } catch (_) {}
  }

  /// النسخ الاحتياطي التلقائي إجباري ومفعّل دائماً لحماية بيانات العميل
  static Future<bool> isAutoBackupEnabled({SharedPreferences? prefs}) async {
    return true;
  }

  static Future<void> setAutoBackupEnabled(
    bool enabled, {
    SharedPreferences? prefs,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    await sp.setBool(keyAutoBackupEnabled, true);
  }

  /// يحدد ما إذا كانت هناك حاجة فعلية لإنشاء نسخة تلقائية
  /// - النسخ التلقائي إجباري ومفعّل دائماً
  /// - يتخطى النسخ إذا لم تتغير البيانات منذ آخر نسخة ناجحة
  /// - ينفذ النسخ إذا لم توجد نسخة سابقة، أو مر يوم جديد / 24 ساعة مع وجود تغييرات
  static Future<bool> shouldRunAutoBackup({
    DateTime? now,
    SharedPreferences? prefs,
    bool ignoreTimeIntervalIfDirty = false,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();

    final current = (now ?? DateTime.now()).toUtc();
    final lastSuccess = parseDate(sp.getString(keyLastSuccessfulBackupAt));
    final lastChange = parseDate(sp.getString(keyLastDataChangeAt));

    if (lastSuccess == null) return true;

    // لا حاجة لنسخة مكررة إذا لم تتغير البيانات منذ آخر نسخة ناجحة
    if (lastChange == null || !lastChange.isAfter(lastSuccess)) {
      return false;
    }

    if (ignoreTimeIntervalIfDirty) return true;

    final elapsedHours = current.difference(lastSuccess).inHours;
    final isDifferentDay =
        current.year != lastSuccess.year ||
        current.month != lastSuccess.month ||
        current.day != lastSuccess.day;

    return elapsedHours >= 24 || isDifferentDay;
  }

  static DateTime? parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }

  /// حفظ معرف مجلد SAF واسمه القابل للعرض (محلي للتثبيت الحالي فقط)
  static Future<void> saveExternalBackupDirectory({
    required String treeUri,
    String? displayName,
    SharedPreferences? prefs,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    await sp.setString(keyExternalBackupTreeUri, treeUri);
    if (displayName != null && displayName.trim().isNotEmpty) {
      await sp.setString(keyExternalBackupDisplayName, displayName.trim());
    }
    await sp.remove(keyExternalBackupLastError);
  }

  static Future<String?> getExternalBackupTreeUri({
    SharedPreferences? prefs,
  }) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      final val = sp.getString(keyExternalBackupTreeUri);
      if (val == null || val.trim().isEmpty) return null;
      return val;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> getExternalBackupDisplayName({
    SharedPreferences? prefs,
  }) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      return sp.getString(keyExternalBackupDisplayName);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearExternalBackupDirectory({
    SharedPreferences? prefs,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    await sp.remove(keyExternalBackupTreeUri);
    await sp.remove(keyExternalBackupDisplayName);
    await sp.remove(keyExternalBackupLastError);
  }

  /// تسجيل نجاح حفظ نسخة خارجية (يُستدعى فقط بعد اكتمال الكتابة والتحقق)
  static Future<void> recordExternalBackupSuccess({
    required String fileName,
    required int sizeBytes,
    DateTime? at,
    SharedPreferences? prefs,
  }) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      final timestamp = (at ?? DateTime.now()).toUtc();
      await sp.setString(keyExternalBackupLastAt, timestamp.toIso8601String());
      await sp.setInt(keyExternalBackupLastSizeBytes, sizeBytes);
      await sp.setString(keyExternalBackupLastFileName, fileName);
      await sp.remove(keyExternalBackupLastError);
    } catch (_) {}
  }

  static Future<void> recordExternalBackupFailure({
    required String error,
    SharedPreferences? prefs,
  }) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      await sp.setString(keyExternalBackupLastError, error);
    } catch (_) {}
  }
}
