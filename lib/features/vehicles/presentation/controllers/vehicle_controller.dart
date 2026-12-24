import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/database_constants.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../../data/repositories/settings_repository.dart';
import '../../../../data/repositories/vehicle_repository.dart';
import '../../../../data/repositories/odometer_repository.dart';

/// موفر قائمة السيارات عبر Riverpod باستخدام AsyncNotifier الحديث
final vehiclesNotifierProvider =
    AsyncNotifierProvider<VehiclesNotifier, List<VehicleModel>>(
      VehiclesNotifier.new,
    );

//ظ/ اسم مستعار متوافق لموفر قائمة السيارات
final vehiclesProvider = vehiclesNotifierProvider;

/// مخزن حالة معرف السيارة النشطة مع الحفظ الدائم في قاعدة البيانات
class ActiveVehicleIdNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    try {
      final settingsRepo = ref.watch(settingsRepositoryProvider);
      final savedId = await settingsRepo.getSetting(
        DatabaseConstants.settingActiveVehicleId,
      );
      if (savedId != null && savedId.trim().isNotEmpty) {
        return savedId.trim();
      }
    } catch (_) {
      // التعامل الآمن مع أي استثناء
    }
    return null;
  }

  /// تعيين معرف السيارة النشطة وحفظه الدائم في الإعدادات
  Future<void> set(String? id) async {
    state = AsyncValue.data(id);
    try {
      final settingsRepo = ref.read(settingsRepositoryProvider);
      if (id != null && id.trim().isNotEmpty) {
        await settingsRepo.setSetting(
          DatabaseConstants.settingActiveVehicleId,
          id.trim(),
        );
      } else {
        await settingsRepo.setSetting(
          DatabaseConstants.settingActiveVehicleId,
          '',
        );
      }
    } catch (_) {}
  }
}

/// موفر معرف السيارة النشطة المحددة حالياً
final activeVehicleIdProvider =
    AsyncNotifierProvider<ActiveVehicleIdNotifier, String?>(
      ActiveVehicleIdNotifier.new,
    );

/// موفر كائن السيارة النشطة الحالية
final activeVehicleProvider = Provider<VehicleModel?>((ref) {
  final vehiclesAsync = ref.watch(vehiclesNotifierProvider);
  final activeIdAsync = ref.watch(activeVehicleIdProvider);

  return vehiclesAsync.maybeWhen(
    data: (vehicles) {
      if (vehicles.isEmpty) return null;
      return activeIdAsync.maybeWhen(
        data: (activeId) {
          if (activeId != null && activeId.isNotEmpty) {
            final found = vehicles.where((v) => v.id == activeId);
            if (found.isNotEmpty) return found.first;
          }
          return vehicles.first;
        },
        // أثناء جلب السيارة النشطة المحفوظة، ننتظر لتجنب وميض السيارة الأولى
        orElse: () => null,
      );
    },
    orElse: () => null,
  );
});

/// موفر آخر قراءة عداد لسيارة معينة
final vehicleLatestOdometerProvider = FutureProvider.family<int?, String>((
  ref,
  vehicleId,
) async {
  final repo = ref.watch(vehicleRepositoryProvider);
  return repo.getLatestOdometerReading(vehicleId);
});

class VehiclesNotifier extends AsyncNotifier<List<VehicleModel>> {
  @override
  Future<List<VehicleModel>> build() async {
    try {
      final repo = ref.watch(vehicleRepositoryProvider);
      return await repo.getAllVehicles();
    } catch (e, st) {
      debugPrint('Error in VehiclesNotifier.build: $e\n$st');
      rethrow;
    }
  }

  /// إعادة تحميل قائمة السيارات
  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(vehicleRepositoryProvider);
      return repo.getAllVehicles();
    });
  }

  /// إضافة سيارة جديدة مع قراءة العداد الأولية
  Future<bool> addVehicle({
    required String nickname,
    String? manufacturer,
    String? model,
    int? year,
    String? plateNumber,
    required int initialOdometerKm,
    required int oilIntervalKm,
    String? oilType,
    String? imagePath,
    String? notes,
  }) async {
    try {
      final repo = ref.read(vehicleRepositoryProvider);
      final now = DateTime.now();
      final id = 'veh_${now.millisecondsSinceEpoch}_${Random().nextInt(999)}';

      String? savedImagePath = imagePath?.trim().isNotEmpty == true
          ? imagePath!.trim()
          : null;
      if (savedImagePath != null) {
        savedImagePath =
            await ImagePathHelper.saveImage(
              savedImagePath,
              categoryFolderName: ImagePathHelper.folderVehicles,
              prefix: 'veh',
            ) ??
            savedImagePath;
      }

      final vehicle = VehicleModel(
        id: id,
        nickname: nickname.trim(),
        manufacturer: manufacturer?.trim().isNotEmpty == true
            ? manufacturer!.trim()
            : null,
        model: model?.trim().isNotEmpty == true ? model!.trim() : null,
        year: year,
        plateNumber: plateNumber?.trim().isNotEmpty == true
            ? plateNumber!.trim()
            : null,
        oilIntervalKm: oilIntervalKm,
        oilType: oilType?.trim().isNotEmpty == true ? oilType!.trim() : null,
        imagePath: savedImagePath,
        notes: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
        createdAt: now,
        updatedAt: now,
      );

      await repo.addVehicle(
        vehicle: vehicle,
        initialOdometerKm: initialOdometerKm,
        readingDate: now,
      );

      // تعيين السيارة المضافة كسيارة نشطة وحفظها
      await ref.read(activeVehicleIdProvider.notifier).set(id);

      final allVehicles = await repo.getAllVehicles();
      state = AsyncValue.data(allVehicles);
      await _refreshOilCycle(vehicle);
      return true;
    } catch (e, st) {
      debugPrint('Error in addVehicle: $e\n$st');
      return false;
    }
  }

  /// تحديث بيانات سيارة موجودة
  Future<bool> updateVehicle(VehicleModel updatedVehicle) async {
    try {
      final repo = ref.read(vehicleRepositoryProvider);
      final oldVehicles = state.value ?? await repo.getAllVehicles();
      final oldVehicle = oldVehicles
          .where((v) => v.id == updatedVehicle.id)
          .firstOrNull;

      String? finalImagePath = updatedVehicle.imagePath;
      if (finalImagePath != null && finalImagePath.trim().isNotEmpty) {
        if (finalImagePath != oldVehicle?.imagePath) {
          finalImagePath =
              await ImagePathHelper.saveImage(
                finalImagePath,
                categoryFolderName: ImagePathHelper.folderVehicles,
                prefix: 'veh',
              ) ??
              finalImagePath;
          if (oldVehicle?.imagePath != null &&
              oldVehicle!.imagePath != finalImagePath) {
            await ImagePathHelper.deleteImageIfExists(oldVehicle.imagePath);
          }
        }
      } else if (oldVehicle?.imagePath != null) {
        // تم مسح الصورة
        await ImagePathHelper.deleteImageIfExists(oldVehicle!.imagePath);
      }

      final toSave = updatedVehicle.copyWith(imagePath: finalImagePath);
      await repo.updateVehicle(toSave);

      final allVehicles = await repo.getAllVehicles();
      state = AsyncValue.data(allVehicles);
      await _refreshOilCycle(toSave);
      return true;
    } catch (e, st) {
      debugPrint('Error in updateVehicle: $e\n$st');
      return false;
    }
  }

  /// حذف سيارة وسجلاتها
  Future<bool> deleteVehicle(String id) async {
    try {
      final repo = ref.read(vehicleRepositoryProvider);
      final oldVehicles = state.value ?? await repo.getAllVehicles();
      final target = oldVehicles.where((v) => v.id == id).firstOrNull;
      await ref
          .read(notificationServiceProvider)
          .cancelOilNotificationsForVehicle(id);
      if (target?.imagePath != null) {
        await ImagePathHelper.deleteImageIfExists(target!.imagePath);
      }

      await repo.deleteVehicle(id);

      // إذا كانت السيارة المحذوفة هي النشطة، نعيد تعيين النشطة وحذفها من الإعدادات
      if (ref.read(activeVehicleIdProvider).value == id) {
        await ref.read(activeVehicleIdProvider.notifier).set(null);
      }

      final allVehicles = await repo.getAllVehicles();
      state = AsyncValue.data(allVehicles);
      return true;
    } catch (e, st) {
      debugPrint('Error in deleteVehicle: $e\n$st');
      return false;
    }
  }

  Future<void> _refreshOilCycle(VehicleModel vehicle) async {
    try {
      final odometerRepo = ref.read(odometerRepositoryProvider);
      final latest = await odometerRepo.getLatestReading(vehicle.id);
      final cycle = await odometerRepo.getLastOilChangeInfo(vehicle.id);
      if (latest == null ||
          cycle == null ||
          latest.readingKm < cycle.odometerKm) {
        return;
      }
      final service = ref.read(notificationServiceProvider);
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
      await service.evaluateOilMileageMilestones(
        vehicleId: vehicle.id,
        vehicleName: vehicle.nickname,
        cycleId: cycle.cycleId,
        currentKm: latest.readingKm,
        changedAtKm: cycle.odometerKm,
        intervalKm: vehicle.oilIntervalKm,
      );
    } catch (_) {
      // Keep vehicle edits independent from notification availability.
    }
  }
}
