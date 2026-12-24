import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/database_constants.dart';
import '../../core/services/backup_metadata_store.dart';
import '../../features/maintenance/domain/models/periodic_maintenance_models.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';

final periodicMaintenanceRepositoryProvider =
    Provider<PeriodicMaintenanceRepository>((ref) {
      final db = ref.watch(appDatabaseProvider);
      return PeriodicMaintenanceRepository(db);
    });

/// مستودع إعدادات الصيانة الدورية المستقلة لكل سيارة (SQLite: vehicle_maintenance_configs)
class PeriodicMaintenanceRepository {
  final AppDatabase _appDatabase;

  PeriodicMaintenanceRepository(this._appDatabase);

  /// تهيئة الإعدادات الافتراضية لسيارة معينة بطريقة Idempotent دون المساس بالإعدادات المخصصة سابقاً
  Future<void> ensureDefaultsForVehicle(String vehicleId) async {
    final db = await _appDatabase.database;
    final vehicleExists = await db.query(
      DatabaseConstants.tableVehicles,
      columns: [DatabaseConstants.colVehicleId],
      where: '${DatabaseConstants.colVehicleId} = ?',
      whereArgs: [vehicleId],
      limit: 1,
    );
    if (vehicleExists.isEmpty) return;

    final existing = await db.query(
      DatabaseConstants.tableVehicleMaintenanceConfigs,
      columns: [DatabaseConstants.colVmcTypeCode],
      where: '${DatabaseConstants.colVmcVehicleId} = ?',
      whereArgs: [vehicleId],
    );
    final existingCodes = existing
        .map((r) => r[DatabaseConstants.colVmcTypeCode]?.toString())
        .whereType<String>()
        .toSet();

    final missing = PeriodicMaintenanceCatalog.defaults
        .where((def) => !existingCodes.contains(def.code))
        .toList();
    if (missing.isEmpty) return;

    final now = DateTime.now();
    final batch = db.batch();
    for (final def in missing) {
      final config = VehicleMaintenanceConfigModel(
        id: 'vmc_${vehicleId}_${def.code}',
        vehicleId: vehicleId,
        typeCode: def.code,
        nameAr: def.nameAr,
        descriptionAr: def.descriptionAr,
        iconKey: def.iconKey,
        dueType: def.defaultDueType,
        intervalKm: def.defaultIntervalKm,
        intervalMonths: def.defaultIntervalMonths,
        intervalDays: def.defaultIntervalDays,
        isEnabled: def.defaultEnabled,
        isCustom: false,
        linkedCategory: def.linkedCategory,
        updatedAt: now,
      );
      batch.insert(
        DatabaseConstants.tableVehicleMaintenanceConfigs,
        config.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    await batch.commit(noResult: true);
  }

  /// جلب جميع إعدادات الصيانة الدورية لسيارة محددة
  Future<List<VehicleMaintenanceConfigModel>> getConfigsForVehicle(
    String vehicleId,
  ) async {
    await ensureDefaultsForVehicle(vehicleId);
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableVehicleMaintenanceConfigs,
      where: '${DatabaseConstants.colVmcVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy:
          '${DatabaseConstants.colVmcIsCustom} ASC, ${DatabaseConstants.colVmcIsEnabled} DESC, ${DatabaseConstants.colVmcNameAr} ASC',
    );
    return rows.map(VehicleMaintenanceConfigModel.fromMap).toList();
  }

  /// حفظ أو تحديث إعداد صيانة دورية لسيارة محددة (مع منع تكرار نفس النوع لنفس السيارة)
  Future<void> upsertConfig(VehicleMaintenanceConfigModel config) async {
    final db = await _appDatabase.database;
    await db.insert(
      DatabaseConstants.tableVehicleMaintenanceConfigs,
      config.copyWith(updatedAt: DateTime.now()).toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await BackupMetadataStore.markDataChanged();
  }

  /// حذف صيانة دورية مخصصة فقط بأمان
  Future<bool> deleteCustomConfig({
    required String vehicleId,
    required String configId,
  }) async {
    final db = await _appDatabase.database;
    final deleted = await db.delete(
      DatabaseConstants.tableVehicleMaintenanceConfigs,
      where:
          '${DatabaseConstants.colVmcId} = ? AND ${DatabaseConstants.colVmcVehicleId} = ? AND ${DatabaseConstants.colVmcIsCustom} = 1',
      whereArgs: [configId, vehicleId],
    );
    if (deleted > 0) {
      await BackupMetadataStore.markDataChanged();
    }
    return deleted > 0;
  }

  /// إعادة الإعدادات الافتراضية لسيارة محددة فقط (مع الإبقاء على سجلات الصيانة التاريخية كما هي)
  Future<void> resetDefaultsForVehicle(String vehicleId) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseConstants.tableVehicleMaintenanceConfigs,
      where:
          '${DatabaseConstants.colVmcVehicleId} = ? AND ${DatabaseConstants.colVmcIsCustom} = 0',
      whereArgs: [vehicleId],
    );
    await ensureDefaultsForVehicle(vehicleId);
    await BackupMetadataStore.markDataChanged();
  }
}
