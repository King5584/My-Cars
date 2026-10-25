import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/constants/database_constants.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/odometer_reading_model.dart';

/// موفر مستودع قراءات العداد
final odometerRepositoryProvider = Provider<OdometerRepository>((ref) {
  return OdometerRepository(ref.watch(appDatabaseProvider));
});

/// مستودع قراءات العداد وسجلاتها وتتبع تغييرات الزيت
class OdometerRepository {
  final AppDatabase _appDatabase;

  OdometerRepository(this._appDatabase);

  /// جلب جميع قراءات العداد لسيارة معينة مرتبة من الأحدث إلى الأقدم
  Future<List<OdometerReadingModel>> getReadings(String vehicleId) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableOdometerReadings,
      where: '${DatabaseConstants.colOdometerVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy: '${DatabaseConstants.colOdometerReadingDate} DESC, ${DatabaseConstants.colOdometerReadingKm} DESC',
    );
    return results.map(OdometerReadingModel.fromMap).toList();
  }

  /// جلب أحدث قراءة عداد مسجلة للسيارة مرتبة حسب الأعلى قيمة والأحدث تاريخاً
  Future<OdometerReadingModel?> getLatestReading(String vehicleId) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableOdometerReadings,
      where: '${DatabaseConstants.colOdometerVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy:
          '${DatabaseConstants.colOdometerReadingKm} DESC, ${DatabaseConstants.colOdometerReadingDate} DESC, ${DatabaseConstants.colOdometerRecordedAt} DESC',
      limit: 1,
    );
    if (results.isEmpty) return null;
    return OdometerReadingModel.fromMap(results.first);
  }

  /// إضافة قراءة جديدة للعداد
  Future<void> addReading({
    required String vehicleId,
    required int readingKm,
    DateTime? readingDate,
    String? notes,
    String? correctionOfId,
  }) async {
    final db = await _appDatabase.database;
    final now = DateTime.now();
    final actualReadingDate = readingDate ?? now;

    final reading = OdometerReadingModel(
      id: 'odo_${now.millisecondsSinceEpoch}',
      vehicleId: vehicleId,
      readingKm: readingKm,
      readingDate: actualReadingDate,
      recordedAt: now,
      notes: notes,
      correctionOfId: correctionOfId,
    );

    await db.insert(
      DatabaseConstants.tableOdometerReadings,
      reading.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// جلب بيانات آخر تغيير زيت مسجل (قراءة العداد والتاريخ)
  /// إذا لم يوجد سجل تغيير زيت في الصيانة، يتم الاعتماد على القراءة الأولية للسيارة
  Future<({int odometerKm, DateTime date})?> getLastOilChangeInfo(String vehicleId) async {
    final db = await _appDatabase.database;

    // 1. البحث في سجلات الصيانة عن آخر عملية تغيير زيت
    final maintenanceResults = await db.query(
      DatabaseConstants.tableMaintenanceRecords,
      where: '${DatabaseConstants.colMaintenanceVehicleId} = ? AND ('
          '${DatabaseConstants.colMaintenanceCategory} = ? OR '
          '${DatabaseConstants.colMaintenanceCategory} = ? OR '
          '${DatabaseConstants.colMaintenanceTitle} LIKE ?)',
      whereArgs: [
        vehicleId,
        'oil_change',
        'تغيير زيت المحرك',
        '%تغيير زيت%',
      ],
      orderBy: '${DatabaseConstants.colMaintenanceOdometerKm} DESC, ${DatabaseConstants.colMaintenanceServiceDate} DESC',
      limit: 1,
    );

    if (maintenanceResults.isNotEmpty) {
      final record = maintenanceResults.first;
      final odo = record[DatabaseConstants.colMaintenanceOdometerKm] as int;
      final dateStr = record[DatabaseConstants.colMaintenanceServiceDate] as String;
      return (
        odometerKm: odo,
        date: DateTime.parse(dateStr),
      );
    }

    // 2. إذا لم تكن هناك عملية صيانة مسجلة بعد، نأخذ أقدم قراءة عداد (القراءة الأولية عند التسجيل)
    final initialReadingResults = await db.query(
      DatabaseConstants.tableOdometerReadings,
      where: '${DatabaseConstants.colOdometerVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy: '${DatabaseConstants.colOdometerReadingDate} ASC, ${DatabaseConstants.colOdometerReadingKm} ASC',
      limit: 1,
    );

    if (initialReadingResults.isNotEmpty) {
      final initial = initialReadingResults.first;
      final odo = initial[DatabaseConstants.colOdometerReadingKm] as int;
      final dateStr = initial[DatabaseConstants.colOdometerReadingDate] as String;
      return (
        odometerKm: odo,
        date: DateTime.parse(dateStr),
      );
    }

    return null;
  }
}
