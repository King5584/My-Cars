import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/constants/database_constants.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/maintenance_record_model.dart';
import '../models/odometer_reading_model.dart';

/// موفر مستودع سجلات الصيانة
final maintenanceRepositoryProvider = Provider<MaintenanceRepository>((ref) {
  return MaintenanceRepository(ref.watch(appDatabaseProvider));
});

/// مستودع إدارة سجلات الصيانة والتكاليف
class MaintenanceRepository {
  final AppDatabase _appDatabase;

  MaintenanceRepository(this._appDatabase);

  /// جلب جميع سجلات الصيانة لسيارة معينة مرتبة من الأحدث إلى الأقدم
  Future<List<MaintenanceRecordModel>> getMaintenanceRecords(String vehicleId) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableMaintenanceRecords,
      where: '${DatabaseConstants.colMaintenanceVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy: '${DatabaseConstants.colMaintenanceServiceDate} DESC, ${DatabaseConstants.colMaintenanceCreatedAt} DESC',
    );
    return results.map(MaintenanceRecordModel.fromMap).toList();
  }

  /// جلب أحدث سجل صيانة مسجل للسيارة
  Future<MaintenanceRecordModel?> getLatestMaintenanceRecord(String vehicleId) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableMaintenanceRecords,
      where: '${DatabaseConstants.colMaintenanceVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy: '${DatabaseConstants.colMaintenanceServiceDate} DESC, ${DatabaseConstants.colMaintenanceCreatedAt} DESC',
      limit: 1,
    );
    if (results.isEmpty) return null;
    return MaintenanceRecordModel.fromMap(results.first);
  }

  /// جلب سجل صيانة محدد بواسطة المعرف
  Future<MaintenanceRecordModel?> getMaintenanceRecordById(String id) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableMaintenanceRecords,
      where: '${DatabaseConstants.colMaintenanceId} = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (results.isEmpty) return null;
    return MaintenanceRecordModel.fromMap(results.first);
  }

  /// حساب إجمالي تكاليف الصيانة لسيارة معينة بالوحدات الصغرى (هللات)
  Future<int> getTotalMaintenanceCostMinor(String vehicleId) async {
    final db = await _appDatabase.database;
    final result = await db.rawQuery(
      'SELECT SUM(${DatabaseConstants.colMaintenanceTotalCostMinor}) as total '
      'FROM ${DatabaseConstants.tableMaintenanceRecords} '
      'WHERE ${DatabaseConstants.colMaintenanceVehicleId} = ?',
      [vehicleId],
    );

    if (result.isNotEmpty && result.first['total'] != null) {
      return (result.first['total'] as num).toInt();
    }
    return 0;
  }

  /// إضافة سجل صيانة جديد ضمن معاملة ذرية Transaction
  /// مع تطبيق القواعد الهندسية:
  /// 1. حفظ سجل الصيانة.
  /// 2. تحديث قراءة العداد إذا كانت قراءة الصيانة أحدث.
  /// 3. إذا كان "تغيير زيت"، تحديث فترة ونوع الزيت المعتمد للسيارة.
  Future<void> addMaintenanceRecord(MaintenanceRecordModel record) async {
    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      // 1. إدراج سجل الصيانة
      await txn.insert(
        DatabaseConstants.tableMaintenanceRecords,
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // 2. التحقق من أعلى قراءة عداد مسجلة وتحديث جدول odometer_readings تلقائياً
      final maxOdoResult = await txn.rawQuery(
        'SELECT MAX(${DatabaseConstants.colOdometerReadingKm}) as max_km '
        'FROM ${DatabaseConstants.tableOdometerReadings} '
        'WHERE ${DatabaseConstants.colOdometerVehicleId} = ?',
        [record.vehicleId],
      );

      final int? maxOdo = maxOdoResult.isNotEmpty && maxOdoResult.first['max_km'] != null
          ? (maxOdoResult.first['max_km'] as num).toInt()
          : null;

      // فقط إذا كانت قراءة الصيانة أكبر من أعلى قراءة مسجلة أو لا توجد قراءات سابقة
      if (maxOdo == null || record.odometerKm > maxOdo) {
        final now = DateTime.now();
        final odoReading = OdometerReadingModel(
          id: 'odo_${now.millisecondsSinceEpoch}',
          vehicleId: record.vehicleId,
          readingKm: record.odometerKm,
          readingDate: record.serviceDate,
          recordedAt: now,
          notes: 'تحديث تلقائي من سجل صيانة',
        );

        await txn.insert(
          DatabaseConstants.tableOdometerReadings,
          odoReading.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // 3. قاعدة تغيير الزيت (القسم 8.7): تحديث دورة الزيت وفترة التغيير
      final isOilChange = record.category == 'oil_change' ||
          record.category == 'تغيير زيت المحرك' ||
          record.title.contains('تغيير زيت');

      if (isOilChange &&
          record.nextOilIntervalKm != null &&
          record.nextOilIntervalKm! > 0) {
        final Map<String, dynamic> vehicleUpdate = {
          DatabaseConstants.colVehicleOilIntervalKm: record.nextOilIntervalKm,
          DatabaseConstants.colVehicleUpdatedAt: DateTime.now().toIso8601String(),
        };

        if (record.oilType != null && record.oilType!.isNotEmpty) {
          vehicleUpdate[DatabaseConstants.colVehicleOilType] = record.oilType;
        }

        await txn.update(
          DatabaseConstants.tableVehicles,
          vehicleUpdate,
          where: '${DatabaseConstants.colVehicleId} = ?',
          whereArgs: [record.vehicleId],
        );
      }
    });
  }

  /// تحديث سجل صيانة موجود ضمن معاملة ذرية Transaction
  /// مع تحديث قراءة العداد ودورة الزيت عند الحاجة
  Future<void> updateMaintenanceRecord(MaintenanceRecordModel record) async {
    final db = await _appDatabase.database;

    await db.transaction((txn) async {
      // 1. تحديث بيانات السجل في جدول maintenance_records
      await txn.update(
        DatabaseConstants.tableMaintenanceRecords,
        record.toMap(),
        where: '${DatabaseConstants.colMaintenanceId} = ?',
        whereArgs: [record.id],
      );

      // 2. التحقق من أعلى قراءة عداد مسجلة وتحديث جدول odometer_readings تلقائياً
      final maxOdoResult = await txn.rawQuery(
        'SELECT MAX(${DatabaseConstants.colOdometerReadingKm}) as max_km '
        'FROM ${DatabaseConstants.tableOdometerReadings} '
        'WHERE ${DatabaseConstants.colOdometerVehicleId} = ?',
        [record.vehicleId],
      );

      final int? maxOdo = maxOdoResult.isNotEmpty && maxOdoResult.first['max_km'] != null
          ? (maxOdoResult.first['max_km'] as num).toInt()
          : null;

      if (maxOdo == null || record.odometerKm > maxOdo) {
        final now = DateTime.now();
        final odoReading = OdometerReadingModel(
          id: 'odo_${now.millisecondsSinceEpoch}',
          vehicleId: record.vehicleId,
          readingKm: record.odometerKm,
          readingDate: record.serviceDate,
          recordedAt: now,
          notes: 'تحديث تلقائي من سجل صيانة',
        );

        await txn.insert(
          DatabaseConstants.tableOdometerReadings,
          odoReading.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      // 3. قاعدة تغيير الزيت: تحديث دورة الزيت وفترة التغيير في جدول السيارات
      final isOilChange = record.category == 'oil_change' ||
          record.category == 'تغيير زيت المحرك' ||
          record.title.contains('تغيير زيت');

      if (isOilChange &&
          record.nextOilIntervalKm != null &&
          record.nextOilIntervalKm! > 0) {
        final Map<String, dynamic> vehicleUpdate = {
          DatabaseConstants.colVehicleOilIntervalKm: record.nextOilIntervalKm,
          DatabaseConstants.colVehicleUpdatedAt: DateTime.now().toIso8601String(),
        };

        if (record.oilType != null && record.oilType!.isNotEmpty) {
          vehicleUpdate[DatabaseConstants.colVehicleOilType] = record.oilType;
        }

        await txn.update(
          DatabaseConstants.tableVehicles,
          vehicleUpdate,
          where: '${DatabaseConstants.colVehicleId} = ?',
          whereArgs: [record.vehicleId],
        );
      }
    });
  }

  /// حذف سجل صيانة
  Future<void> deleteMaintenanceRecord(String id) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseConstants.tableMaintenanceRecords,
      where: '${DatabaseConstants.colMaintenanceId} = ?',
      whereArgs: [id],
    );
  }
}
