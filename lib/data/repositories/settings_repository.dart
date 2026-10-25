import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/constants/database_constants.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/user_profile_model.dart';

/// موفر مستودع الإعدادات والملف الشخصي
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(appDatabaseProvider));
});

/// مستودع إدارة بيانات المستخدم والإعدادات المحلية
class SettingsRepository {
  final AppDatabase _appDatabase;

  SettingsRepository(this._appDatabase);

  /// جلب الملف التعريفي للمستخدم (إن وجد)
  Future<UserProfileModel?> getUserProfile() async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableUserProfile,
      limit: 1,
    );
    if (results.isEmpty) return null;
    return UserProfileModel.fromMap(results.first);
  }

  /// حفظ أو تحديث اسم المستخدم المحلي
  Future<void> saveUserProfile(String displayName, {String? profileImagePath}) async {
    final db = await _appDatabase.database;
    final existing = await getUserProfile();
    final now = DateTime.now();

    if (existing == null) {
      final profile = UserProfileModel(
        id: 'default_user',
        displayName: displayName.trim(),
        profileImagePath: profileImagePath,
        createdAt: now,
        updatedAt: now,
      );
      await db.insert(DatabaseConstants.tableUserProfile, profile.toMap());
    } else {
      final updated = existing.copyWith(
        displayName: displayName.trim(),
        profileImagePath: profileImagePath ?? existing.profileImagePath,
        updatedAt: now,
      );
      await db.update(
        DatabaseConstants.tableUserProfile,
        updated.toMap(),
        where: '${DatabaseConstants.colUserId} = ?',
        whereArgs: [existing.id],
      );
    }
  }

  /// تحديث بيانات الملف الشخصي (الاسم والصورة) مع إمكانية مسح الصورة
  Future<void> updateProfile({
    required String displayName,
    String? profileImagePath,
    bool clearImage = false,
  }) async {
    final db = await _appDatabase.database;
    final existing = await getUserProfile();
    final now = DateTime.now();

    if (existing == null) {
      final profile = UserProfileModel(
        id: 'default_user',
        displayName: displayName.trim(),
        profileImagePath: clearImage ? null : profileImagePath,
        createdAt: now,
        updatedAt: now,
      );
      await db.insert(DatabaseConstants.tableUserProfile, profile.toMap());
    } else {
      final updated = existing.copyWith(
        displayName: displayName.trim(),
        profileImagePath: profileImagePath,
        clearProfileImage: clearImage,
        updatedAt: now,
      );
      await db.update(
        DatabaseConstants.tableUserProfile,
        updated.toMap(),
        where: '${DatabaseConstants.colUserId} = ?',
        whereArgs: [existing.id],
      );
    }
  }

  /// الحصول على قيمة إعداد معين
  Future<String?> getSetting(String key) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableAppSettings,
      columns: [DatabaseConstants.colSettingValue],
      where: '${DatabaseConstants.colSettingKey} = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (results.isEmpty) return null;
    return results.first[DatabaseConstants.colSettingValue] as String?;
  }

  /// تعيين أو تحديث إعداد
  Future<void> setSetting(String key, String value) async {
    final db = await _appDatabase.database;
    final nowIso = DateTime.now().toIso8601String();
    await db.insert(
      DatabaseConstants.tableAppSettings,
      {
        DatabaseConstants.colSettingKey: key,
        DatabaseConstants.colSettingValue: value,
        DatabaseConstants.colSettingUpdatedAt: nowIso,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
