import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/notification_service.dart';
import '../../../../data/models/odometer_reading_model.dart';
import '../../../../data/repositories/odometer_repository.dart';
import '../../../../data/repositories/vehicle_repository.dart';
import '../../../../domain/services/oil_tracking_service.dart';
import '../../../maintenance/presentation/controllers/maintenance_controller.dart';
import '../../../maintenance/presentation/controllers/periodic_maintenance_controller.dart';
import '../../../notifications/presentation/controllers/notifications_controller.dart';
import '../../../reports/presentation/controllers/reports_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

/// موفر سجل قراءات العداد الفعالة لسيارة معينة
final vehicleOdometerReadingsProvider =
    FutureProvider.family<List<OdometerReadingModel>, String>((
      ref,
      vehicleId,
    ) async {
      final repo = ref.watch(odometerRepositoryProvider);
      return repo.getReadings(vehicleId);
    });

/// موفر أحدث قراءة عداد فعالة لسيارة معينة
final latestOdometerReadingProvider =
    FutureProvider.family<OdometerReadingModel?, String>((
      ref,
      vehicleId,
    ) async {
      final repo = ref.watch(odometerRepositoryProvider);
      return repo.getLatestReading(vehicleId);
    });

/// موفر حسابات وحالة الزيت لسيارة محددة بواسطة المعرف
final vehicleOilTrackingProvider =
    FutureProvider.family<OilTrackingResult, String>((ref, vehicleId) async {
      final vehicleRepo = ref.watch(vehicleRepositoryProvider);
      final odometerRepo = ref.watch(odometerRepositoryProvider);

      final vehicle = await vehicleRepo.getVehicleById(vehicleId);
      if (vehicle == null) return OilTrackingResult.insufficient();

      final latestReading = await odometerRepo.getLatestReading(vehicleId);
      final oilChangeInfo = await odometerRepo.getLastOilChangeInfo(vehicleId);

      final result = OilTrackingService.calculate(
        currentOdometer: latestReading?.readingKm,
        lastOilChangeOdometer: oilChangeInfo?.odometerKm,
        lastOilChangeDate: oilChangeInfo?.date,
        intervalKm: vehicle.oilIntervalKm,
      );

      if (oilChangeInfo != null &&
          latestReading != null &&
          latestReading.readingKm >= oilChangeInfo.odometerKm) {
        final notifications = ref.read(notificationServiceProvider);
        await notifications.scheduleOilTimeReminders(
          vehicleId: vehicle.id,
          vehicleName: vehicle.nickname,
          cycleId: oilChangeInfo.cycleId,
          changedAt: oilChangeInfo.date,
          changedAtKm: oilChangeInfo.odometerKm,
          currentKm: latestReading.readingKm,
          intervalKm: vehicle.oilIntervalKm,
        );
    await notifications.evaluateOilTimeLimit(
      vehicleId: vehicle.id,
      vehicleName: vehicle.nickname,
      cycleId: oilChangeInfo.cycleId,
      changedAt: oilChangeInfo.date,
      currentKm: latestReading.readingKm,
      changedAtKm: oilChangeInfo.odometerKm,
      intervalKm: vehicle.oilIntervalKm,
    );
    final notified = await notifications.evaluateOilMileageMilestones(
            vehicleId: vehicle.id,
            vehicleName: vehicle.nickname,
            cycleId: oilChangeInfo.cycleId,
            currentKm: latestReading.readingKm,
            changedAtKm: oilChangeInfo.odometerKm,
            intervalKm: vehicle.oilIntervalKm,
          );
        if (notified) {
          ref.invalidate(appNotificationsProvider);
          ref.invalidate(unreadNotificationsCountProvider);
        }
      }

      return result;
    });

/// موفر حسابات الزيت للسيارة النشطة حالياً في لوحة التحكم
final activeVehicleOilTrackingProvider = FutureProvider<OilTrackingResult>((
  ref,
) async {
  final activeVehicle = ref.watch(activeVehicleProvider);
  if (activeVehicle == null) return OilTrackingResult.insufficient();

  return ref.watch(vehicleOilTrackingProvider(activeVehicle.id).future);
});

/// موفر العمليات على قراءات العداد (إضافة، تصحيح، تحديث)
final odometerNotifierProvider = Provider<OdometerActions>(
  (ref) => OdometerActions(ref),
);

class OdometerActions {
  final Ref _ref;

  OdometerActions(this._ref);

  /// إضافة قراءة جديدة للعداد بعد التحقق من صحتها
  Future<bool> addReading({
    required String vehicleId,
    required int readingKm,
    DateTime? readingDate,
    String? notes,
    String? correctionOfId,
  }) async {
    try {
      final repo = _ref.read(odometerRepositoryProvider);
      if (readingKm < 0) return false;
      final latest = await repo.getLatestReading(vehicleId);
      if (latest != null && readingKm < latest.readingKm) return false;
      await repo.addReading(
        vehicleId: vehicleId,
        readingKm: readingKm,
        readingDate: readingDate,
        notes: notes,
        correctionOfId: correctionOfId,
      );

      _invalidateAll(vehicleId);
      await _evaluateOilCycle(vehicleId);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// تصحيح قراءة عداد سابقة مع مزامنة الصيانة وإعادة تقييم الزيت والإشعارات
  Future<OdometerCorrectionResult> correctReading({
    required String originalReadingId,
    required String vehicleId,
    required int newReadingKm,
    String? reason,
    bool allowOutOfOrder = false,
  }) async {
    try {
      final repo = _ref.read(odometerRepositoryProvider);
      final result = await repo.correctReading(
        originalReadingId: originalReadingId,
        vehicleId: vehicleId,
        newReadingKm: newReadingKm,
        reason: reason,
        allowOutOfOrder: allowOutOfOrder,
      );

      if (result.success) {
        _invalidateAll(vehicleId);
        await _evaluateOilCycle(vehicleId);
      }

      return result;
    } catch (e) {
      return OdometerCorrectionResult.fail('حدث خطأ أثناء حفظ التصحيح: $e');
    }
  }

  Future<void> _evaluateOilCycle(String vehicleId) async {
    final vehicle = await _ref
        .read(vehicleRepositoryProvider)
        .getVehicleById(vehicleId);
    final latest = await _ref
        .read(odometerRepositoryProvider)
        .getLatestReading(vehicleId);
    final cycle = await _ref
        .read(odometerRepositoryProvider)
        .getLastOilChangeInfo(vehicleId);
    if (vehicle == null ||
        latest == null ||
        cycle == null ||
        latest.readingKm < cycle.odometerKm) {
      return;
    }
    final service = _ref.read(notificationServiceProvider);
    await service.scheduleOilTimeReminders(
      vehicleId: vehicle.id,
      vehicleName: vehicle.nickname,
      cycleId: cycle.cycleId,
      changedAt: cycle.date,
      changedAtKm: cycle.odometerKm,
      currentKm: latest.readingKm,
      intervalKm: vehicle.oilIntervalKm,
    );
    await service.evaluateOilTimeLimit(
      vehicleId: vehicle.id,
      vehicleName: vehicle.nickname,
      cycleId: cycle.cycleId,
      changedAt: cycle.date,
      currentKm: latest.readingKm,
      changedAtKm: cycle.odometerKm,
      intervalKm: vehicle.oilIntervalKm,
    );
    final notified = await service.evaluateOilMileageMilestones(
            vehicleId: vehicle.id,
            vehicleName: vehicle.nickname,
            cycleId: cycle.cycleId,
            currentKm: latest.readingKm,
            changedAtKm: cycle.odometerKm,
            intervalKm: vehicle.oilIntervalKm,
          );
    if (notified) {
      _ref.invalidate(appNotificationsProvider);
      _ref.invalidate(unreadNotificationsCountProvider);
    }
  }

  void _invalidateAll(String vehicleId) {
    _ref.invalidate(vehicleOdometerReadingsProvider(vehicleId));
    _ref.invalidate(latestOdometerReadingProvider(vehicleId));
    _ref.invalidate(vehicleLatestOdometerProvider(vehicleId));
    _ref.invalidate(vehicleOilTrackingProvider(vehicleId));
    _ref.invalidate(activeVehicleOilTrackingProvider);
    _ref.invalidate(vehiclesNotifierProvider);
    _ref.invalidate(vehicleMaintenanceRecordsProvider(vehicleId));
    _ref.invalidate(activeVehicleMaintenanceRecordsProvider);
    _ref.invalidate(vehiclePeriodicMaintenanceProvider(vehicleId));
    _ref.invalidate(activeVehiclePeriodicMaintenanceProvider);
    _ref.invalidate(reportsDataProvider);
    _ref.invalidate(appNotificationsProvider);
    _ref.invalidate(unreadNotificationsCountProvider);
  }
}
