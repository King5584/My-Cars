import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/repositories/periodic_maintenance_repository.dart';
import '../../../../domain/services/periodic_maintenance_service.dart';
import '../../../notifications/presentation/controllers/notifications_controller.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';
import '../../domain/models/periodic_maintenance_models.dart';
import 'maintenance_controller.dart';

/// موفر إعدادات الصيانة الدورية لسيارة محددة
final vehicleMaintenanceConfigsProvider =
    FutureProvider.family<List<VehicleMaintenanceConfigModel>, String>((
      ref,
      vehicleId,
    ) async {
      final repo = ref.watch(periodicMaintenanceRepositoryProvider);
      return repo.getConfigsForVehicle(vehicleId);
    });

/// موفر تقييمات الصيانة الدورية الفعلية لسيارة محددة
/// يرتبط تفاعلياً بسجل الصيانة + قراءة العداد المعتمدة + إعدادات السيارة
final vehiclePeriodicMaintenanceProvider =
    FutureProvider.family<List<PeriodicMaintenanceEvaluation>, String>((
      ref,
      vehicleId,
    ) async {
      final configs = await ref.watch(
        vehicleMaintenanceConfigsProvider(vehicleId).future,
      );
      final records = await ref.watch(
        vehicleMaintenanceRecordsProvider(vehicleId).future,
      );
      final latestOdo = await ref.watch(
        latestOdometerReadingProvider(vehicleId).future,
      );

      final enabledConfigs = configs.where((c) => c.isEnabled).toList();
      final evaluations = <PeriodicMaintenanceEvaluation>[];

      for (final config in enabledConfigs) {
        final lastExec = PeriodicMaintenanceService.findLatestExecution(
          typeCode: config.typeCode,
          records: records,
        );
        evaluations.add(
          PeriodicMaintenanceService.evaluate(
            config: config,
            currentOdometerKm: latestOdo?.readingKm,
            lastExecution: lastExec,
          ),
        );
      }

      // ترتيب الصيانات حسب درجة الاستحقاق الفعلية (المتجاوزة -> المستحقة -> التحذير -> القادمة -> الجيدة -> بدون سجل)
      evaluations.sort((a, b) {
        final pCompare = a.status.sortPriority.compareTo(b.status.sortPriority);
        if (pCompare != 0) return pCompare;
        return b.rawProgressPercent.compareTo(a.rawProgressPercent);
      });

      return evaluations;
    });

/// موفر الصيانات الدورية للسيارة النشطة حالياً
final activeVehiclePeriodicMaintenanceProvider =
    FutureProvider<List<PeriodicMaintenanceEvaluation>>((ref) async {
      final activeVehicle = ref.watch(activeVehicleProvider);
      if (activeVehicle == null) return const [];
      return ref.watch(
        vehiclePeriodicMaintenanceProvider(activeVehicle.id).future,
      );
    });

/// إجراءات تعديل إعدادات الصيانة الدورية لكل سيارة
final periodicMaintenanceActionsProvider = Provider<PeriodicMaintenanceActions>(
  (ref) => PeriodicMaintenanceActions(ref),
);

class PeriodicMaintenanceActions {
  final Ref _ref;

  PeriodicMaintenanceActions(this._ref);

  Future<void> saveConfig(VehicleMaintenanceConfigModel config) async {
    await _ref
        .read(periodicMaintenanceRepositoryProvider)
        .upsertConfig(config);
    _invalidate(config.vehicleId);
  }

  Future<void> toggleEnabled(
    VehicleMaintenanceConfigModel config,
    bool enabled,
  ) async {
    await saveConfig(config.copyWith(isEnabled: enabled));
  }

  Future<void> addCustomConfig({
    required String vehicleId,
    required String nameAr,
    String descriptionAr = '',
    required MaintenanceDueType dueType,
    int? intervalKm,
    int? intervalMonths,
    required String linkedCategory,
  }) async {
    final now = DateTime.now();
    final typeCode = 'custom_${now.microsecondsSinceEpoch}';
    final config = VehicleMaintenanceConfigModel(
      id: 'vmc_${vehicleId}_$typeCode',
      vehicleId: vehicleId,
      typeCode: typeCode,
      nameAr: nameAr.trim(),
      descriptionAr: descriptionAr.trim(),
      iconKey: 'custom',
      dueType: dueType,
      intervalKm: intervalKm,
      intervalMonths: intervalMonths,
      isEnabled: true,
      isCustom: true,
      linkedCategory: linkedCategory,
      updatedAt: now,
    );
    await saveConfig(config);
  }

  Future<bool> deleteCustomConfig({
    required String vehicleId,
    required String configId,
  }) async {
    final deleted = await _ref
        .read(periodicMaintenanceRepositoryProvider)
        .deleteCustomConfig(vehicleId: vehicleId, configId: configId);
    if (deleted) _invalidate(vehicleId);
    return deleted;
  }

  Future<void> resetDefaults(String vehicleId) async {
    await _ref
        .read(periodicMaintenanceRepositoryProvider)
        .resetDefaultsForVehicle(vehicleId);
    _invalidate(vehicleId);
  }

  void _invalidate(String vehicleId) {
    _ref.invalidate(vehicleMaintenanceConfigsProvider(vehicleId));
    _ref.invalidate(vehiclePeriodicMaintenanceProvider(vehicleId));
    _ref.invalidate(activeVehiclePeriodicMaintenanceProvider);
    _ref.invalidate(appNotificationsProvider);
    _ref.invalidate(unreadNotificationsCountProvider);
  }
}
