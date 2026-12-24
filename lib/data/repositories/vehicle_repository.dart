import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/database_constants.dart';
import '../../core/services/backup_metadata_store.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/odometer_reading_model.dart';
import '../models/vehicle_model.dart';

/// موفر مستودع السيارات عبر Riverpod
final vehicleRepositoryProvider = Provider<VehicleRepository>((ref) {
  return VehicleRepository(ref.watch(appDatabaseProvider));
});

/// مستودع إدارة بيانات السيارات وقراءات العداد الأولية
class VehicleRepository {
  final AppDatabase _appDatabase;

  VehicleRepository(this._appDatabase);

  /// جلب جميع السيارات مرتبة من الأحدث إلى الأقدم
  Future<List<VehicleModel>> getAllVehicles() async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableVehicles,
      orderBy: '${DatabaseConstants.colVehicleCreatedAt} DESC',
    );
    return results.map(VehicleModel.fromMap).toList();
  }

  /// جلب سيارة محددة بواسطة المعرف
  Future<VehicleModel?> getVehicleById(String id) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableVehicles,
      where: '${DatabaseConstants.colVehicleId} = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (results.isEmpty) return null;
    return VehicleModel.fromMap(results.first);
  }

  /// إضافة سيارة جديدة مع تسجيل قراءة العداد الأولية ضمن معاملة ذرية واحدة (Transaction)
  Future<void> addVehicle({
    required VehicleModel vehicle,
    required int initialOdometerKm,
    DateTime? readingDate,
  }) async {
    final db = await _appDatabase.database;
    final now = DateTime.now();
    final actualReadingDate = readingDate ?? now;

    await db.transaction((txn) async {
      // 1. إدراج بيانات السيارة
      await txn.insert(
        DatabaseConstants.tableVehicles,
        vehicle.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // 2. إدراج القراءة الابتدائية في سجلات العداد (القسم 6.1 و 7.2)
      final initialReading = OdometerReadingModel(
        id: 'odo_${now.millisecondsSinceEpoch}_${Random().nextInt(9999)}',
        vehicleId: vehicle.id,
        readingKm: initialOdometerKm,
        readingDate: actualReadingDate,
        recordedAt: now,
        notes: 'قراءة العداد الأولية عند تسجيل السيارة',
      );

      await txn.insert(
        DatabaseConstants.tableOdometerReadings,
        initialReading.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    await BackupMetadataStore.markDataChanged();
  }

  /// تحديث بيانات سيارة موجودة
  Future<void> updateVehicle(VehicleModel vehicle) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableVehicles,
      vehicle.toMap(),
      where: '${DatabaseConstants.colVehicleId} = ?',
      whereArgs: [vehicle.id],
    );
    await BackupMetadataStore.markDataChanged();
  }

  /// حذف سيارة وسجلاتها المرتبطة (يتم الحذف المتسلسل بفضل تفعيل PRAGMA foreign_keys = ON)
  Future<void> deleteVehicle(String id) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseConstants.tableVehicles,
      where: '${DatabaseConstants.colVehicleId} = ?',
      whereArgs: [id],
    );
    await BackupMetadataStore.markDataChanged();
  }

  /// جلب آخر قراءة مسجلة لعداد سيارة معينة
  Future<int?> getLatestOdometerReading(String vehicleId) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableOdometerReadings,
      columns: [DatabaseConstants.colOdometerReadingKm],
      where: '${DatabaseConstants.colOdometerVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy:
          '${DatabaseConstants.colOdometerReadingDate} DESC, ${DatabaseConstants.colOdometerReadingKm} DESC',
      limit: 1,
    );
    if (results.isEmpty) return null;
    return results.first[DatabaseConstants.colOdometerReadingKm] as int?;
  }
}
