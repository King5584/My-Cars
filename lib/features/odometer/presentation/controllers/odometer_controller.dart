import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../data/models/odometer_reading_model.dart';
import '../../../../data/repositories/odometer_repository.dart';
import '../../../../data/repositories/vehicle_repository.dart';
import '../../../../domain/services/oil_tracking_service.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

/// موفر سجل قراءات العداد لسيارة معينة
final vehicleOdometerReadingsProvider =
    FutureProvider.family<List<OdometerReadingModel>, String>((ref, vehicleId) async {
  final repo = ref.watch(odometerRepositoryProvider);
  return repo.getReadings(vehicleId);
});

/// موفر أحدث قراءة عداد لسيارة معينة
final latestOdometerReadingProvider =
    FutureProvider.family<OdometerReadingModel?, String>((ref, vehicleId) async {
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

  if (result.status == OilStatus.nearDue ||
      result.status == OilStatus.due ||
      result.status == OilStatus.overdue) {
    ref.read(notificationServiceProvider).showOilChangeNotification(
      vehicleName: vehicle.nickname,
      status: result.status,
      remainingKm: result.remainingDistanceKm,
    );
  }

  return result;
});

/// موفر حسابات الزيت للسيارة النشطة حالياً في لوحة التحكم
final activeVehicleOilTrackingProvider = FutureProvider<OilTrackingResult>((ref) async {
  final activeVehicle = ref.watch(activeVehicleProvider);
  if (activeVehicle == null) return OilTrackingResult.insufficient();

  return ref.watch(vehicleOilTrackingProvider(activeVehicle.id).future);
});

/// موفر العمليات على قراءات العداد (إضافة، تصحيح، تحديث)
final odometerNotifierProvider =
    Provider<OdometerActions>((ref) => OdometerActions(ref));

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
      await repo.addReading(
        vehicleId: vehicleId,
        readingKm: readingKm,
        readingDate: readingDate,
        notes: notes,
        correctionOfId: correctionOfId,
      );

      // تحديث المزودات المرتبطة تلقائياً في كامل التطبيق
      _ref.invalidate(vehicleOdometerReadingsProvider(vehicleId));
      _ref.invalidate(latestOdometerReadingProvider(vehicleId));
      _ref.invalidate(vehicleLatestOdometerProvider(vehicleId));
      _ref.invalidate(vehicleOilTrackingProvider(vehicleId));
      _ref.invalidate(activeVehicleOilTrackingProvider);
      _ref.invalidate(vehiclesNotifierProvider);

      return true;
    } catch (_) {
      return false;
    }
  }
}
