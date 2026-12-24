import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/constants/database_constants.dart';
import '../../core/services/backup_metadata_store.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/odometer_reading_model.dart';

/// نتيجة عملية تصحيح قراءة عداد سابقة
class OdometerCorrectionResult {
  final bool success;
  final String? errorMessage;
  final OdometerReadingModel? correctedReading;

  const OdometerCorrectionResult._({
    required this.success,
    this.errorMessage,
    this.correctedReading,
  });

  factory OdometerCorrectionResult.ok(OdometerReadingModel reading) =>
      OdometerCorrectionResult._(success: true, correctedReading: reading);

  factory OdometerCorrectionResult.fail(String message) =>
      OdometerCorrectionResult._(success: false, errorMessage: message);
}

/// موفر مستودع قراءات العداد
final odometerRepositoryProvider = Provider<OdometerRepository>((ref) {
  return OdometerRepository(ref.watch(appDatabaseProvider));
});

/// مستودع قراءات العداد وسجلاتها وتتبع تغييرات الزيت والتصحيحات
class OdometerRepository {
  final AppDatabase _appDatabase;

  OdometerRepository(this._appDatabase);

  /// جلب جميع قراءات العداد الفعالة لسيارة معينة (يستبعد القراءات التي تم تصحيحها)
  /// يحتفظ بالسجل الأصلي في قاعدة البيانات لأغراض المراجعة دون احتساب مزدوج
  Future<List<OdometerReadingModel>> getReadings(String vehicleId) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableOdometerReadings,
      where: '${DatabaseConstants.colOdometerVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy:
          '${DatabaseConstants.colOdometerReadingDate} DESC, ${DatabaseConstants.colOdometerRecordedAt} DESC, ${DatabaseConstants.colOdometerReadingKm} DESC',
    );
    final all = results.map(OdometerReadingModel.fromMap).toList();
    final supersededIds = all
        .map((r) => r.correctionOfId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    return all.where((r) => !supersededIds.contains(r.id)).toList();
  }

  /// جلب جميع السجلات الخام بما فيها القراءات الأصلية المصححة (لأغراض المراجعة والاختبارات)
  Future<List<OdometerReadingModel>> getAllReadingsIncludingSuperseded(
    String vehicleId,
  ) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableOdometerReadings,
      where: '${DatabaseConstants.colOdometerVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy:
          '${DatabaseConstants.colOdometerReadingDate} DESC, ${DatabaseConstants.colOdometerRecordedAt} DESC',
    );
    return results.map(OdometerReadingModel.fromMap).toList();
  }

  /// جلب أحدث قراءة عداد فعالة مسجلة للسيارة (مع تجاهل القراءات التي تم استبدالها بتصحيح)
  Future<OdometerReadingModel?> getLatestReading(String vehicleId) async {
    final effective = await getReadings(vehicleId);
    if (effective.isEmpty) return null;

    effective.sort((a, b) {
      final kmCmp = b.readingKm.compareTo(a.readingKm);
      if (kmCmp != 0) return kmCmp;
      final dateCmp = b.readingDate.compareTo(a.readingDate);
      if (dateCmp != 0) return dateCmp;
      return b.recordedAt.compareTo(a.recordedAt);
    });
    return effective.first;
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
    await BackupMetadataStore.markDataChanged();
  }

  /// تصحيح قراءة عداد سابقة ضمن معاملة ذرية (SQLite Transaction)
  /// - يحتفظ بالقراءة الأصلية للمراجعة ويربط التصحيح بها عبر correction_of_id
  /// - يتحقق من التسلسل الزمني مع القراءات المجاورة
  /// - يزامن سجل الصيانة المرتبط بنفس التاريخ والقراءة إن وجد
  Future<OdometerCorrectionResult> correctReading({
    required String originalReadingId,
    required String vehicleId,
    required int newReadingKm,
    String? reason,
    bool allowOutOfOrder = false,
  }) async {
    if (newReadingKm < 0) {
      return OdometerCorrectionResult.fail(
        'لا يمكن أن تكون قراءة العداد سالبة.',
      );
    }

    final db = await _appDatabase.database;

    return db.transaction((txn) async {
      final origRows = await txn.query(
        DatabaseConstants.tableOdometerReadings,
        where:
            '${DatabaseConstants.colOdometerId} = ? AND ${DatabaseConstants.colOdometerVehicleId} = ?',
        whereArgs: [originalReadingId, vehicleId],
        limit: 1,
      );
      if (origRows.isEmpty) {
        return OdometerCorrectionResult.fail(
          'القراءة المراد تصحيحها غير موجودة.',
        );
      }

      final original = OdometerReadingModel.fromMap(origRows.first);

      // جلب القراءات الفعالة للتحقق من التسلسل الزمني
      final allRows = await txn.query(
        DatabaseConstants.tableOdometerReadings,
        where: '${DatabaseConstants.colOdometerVehicleId} = ?',
        whereArgs: [vehicleId],
        orderBy:
            '${DatabaseConstants.colOdometerReadingDate} ASC, ${DatabaseConstants.colOdometerRecordedAt} ASC',
      );
      final all = allRows.map(OdometerReadingModel.fromMap).toList();
      final supersededIds = all
          .map((r) => r.correctionOfId)
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toSet();
      final effective = all
          .where((r) => !supersededIds.contains(r.id))
          .toList();

      if (!allowOutOfOrder) {
        final idx = effective.indexWhere((r) => r.id == original.id);
        if (idx != -1) {
          if (idx > 0 && newReadingKm < effective[idx - 1].readingKm) {
            return OdometerCorrectionResult.fail(
              'القراءة المصححة ($newReadingKm كم) أقل من القراءة السابقة (${effective[idx - 1].readingKm} كم).',
            );
          }
          if (idx < effective.length - 1 &&
              newReadingKm > effective[idx + 1].readingKm) {
            return OdometerCorrectionResult.fail(
              'القراءة المصححة ($newReadingKm كم) أكبر من القراءة اللاحقة (${effective[idx + 1].readingKm} كم).',
            );
          }
        }
      }

      final now = DateTime.now();
      final noteText = (reason != null && reason.trim().isNotEmpty)
          ? 'تصحيح (${original.readingKm} ← $newReadingKm كم): ${reason.trim()}'
          : 'تصحيح قراءة سابقة (${original.readingKm} ← $newReadingKm كم)';

      final corrected = OdometerReadingModel(
        id: 'odo_corr_${now.millisecondsSinceEpoch}',
        vehicleId: vehicleId,
        readingKm: newReadingKm,
        readingDate: original.readingDate,
        recordedAt: now,
        notes: noteText,
        correctionOfId: original.id,
      );

      await txn.insert(
        DatabaseConstants.tableOdometerReadings,
        corrected.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // مزامنة سجل الصيانة المرتبط بنفس السيارة ونفس القراءة الأصلية ونفس التاريخ
      final origDateStr = original.readingDate.toIso8601String().substring(
        0,
        10,
      );
      await txn.update(
        DatabaseConstants.tableMaintenanceRecords,
        {
          DatabaseConstants.colMaintenanceOdometerKm: newReadingKm,
          DatabaseConstants.colMaintenanceUpdatedAt: now.toIso8601String(),
        },
        where:
            '${DatabaseConstants.colMaintenanceVehicleId} = ? AND '
            '${DatabaseConstants.colMaintenanceOdometerKm} = ? AND '
            'substr(${DatabaseConstants.colMaintenanceServiceDate}, 1, 10) = ?',
        whereArgs: [vehicleId, original.readingKm, origDateStr],
      );

      return OdometerCorrectionResult.ok(corrected);
    });
  }

  /// جلب بيانات آخر تغيير زيت مسجل (قراءة العداد والتاريخ)
  /// إذا لم يوجد سجل تغيير زيت في الصيانة، يتم الاعتماد على القراءة الأولية الفعالة للسيارة
  Future<({int odometerKm, DateTime date, String cycleId})?>
  getLastOilChangeInfo(String vehicleId) async {
    final db = await _appDatabase.database;

    // 1. البحث في سجلات الصيانة عن آخر عملية تغيير زيت
    final maintenanceResults = await db.query(
      DatabaseConstants.tableMaintenanceRecords,
      where:
          '${DatabaseConstants.colMaintenanceVehicleId} = ? AND ('
          '${DatabaseConstants.colMaintenanceCategory} = ? OR '
          '${DatabaseConstants.colMaintenanceCategory} = ? OR '
          '${DatabaseConstants.colMaintenanceTitle} LIKE ?)',
      whereArgs: [vehicleId, 'oil_change', 'تغيير زيت المحرك', '%تغيير زيت%'],
      orderBy:
          '${DatabaseConstants.colMaintenanceServiceDate} DESC, '
          '${DatabaseConstants.colMaintenanceOdometerKm} DESC',
      limit: 1,
    );

    if (maintenanceResults.isNotEmpty) {
      final record = maintenanceResults.first;
      final odo = record[DatabaseConstants.colMaintenanceOdometerKm] as int;
      final dateStr =
          record[DatabaseConstants.colMaintenanceServiceDate] as String;
      return (
        odometerKm: odo,
        date: DateTime.parse(dateStr),
        cycleId:
            '${record[DatabaseConstants.colMaintenanceId]}_${dateStr}_$odo',
      );
    }

    // 2. إذا لم تكن هناك عملية صيانة مسجلة بعد، نأخذ أقدم قراءة عداد فعالة
    final effective = await getReadings(vehicleId);
    if (effective.isNotEmpty) {
      effective.sort((a, b) {
        final dateCmp = a.readingDate.compareTo(b.readingDate);
        if (dateCmp != 0) return dateCmp;
        return a.readingKm.compareTo(b.readingKm);
      });
      final initial = effective.first;
      return (
        odometerKm: initial.readingKm,
        date: initial.readingDate,
        cycleId: 'initial_${vehicleId}_${initial.id}',
      );
    }

    return null;
  }
}
