import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/maintenance_image_model.dart';
import '../../../../data/models/maintenance_record_model.dart';
import '../../../../data/repositories/maintenance_repository.dart';
import '../../../notifications/presentation/controllers/notifications_controller.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../reports/presentation/controllers/reports_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';
import 'periodic_maintenance_controller.dart';

/// متحكم التبويب النشط داخل شاشة الصيانة (0: سجل الصيانة، 1: الصيانة القادمة)
class MaintenanceTabIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) {
    final clamped = index.clamp(0, 1);
    if (state != clamped) {
      state = clamped;
    }
  }
}

final maintenanceTabIndexProvider =
    NotifierProvider<MaintenanceTabIndexNotifier, int>(
      MaintenanceTabIndexNotifier.new,
    );

/// موفر قائمة سجلات الصيانة لسيارة محددة
final vehicleMaintenanceRecordsProvider =
    FutureProvider.family<List<MaintenanceRecordModel>, String>((
      ref,
      vehicleId,
    ) async {
      final repo = ref.watch(maintenanceRepositoryProvider);
      return repo.getMaintenanceRecords(vehicleId);
    });

/// موفر سجلات الصيانة للسيارة النشطة حالياً
final activeVehicleMaintenanceRecordsProvider =
    FutureProvider<List<MaintenanceRecordModel>>((ref) async {
      final activeVehicle = ref.watch(activeVehicleProvider);
      if (activeVehicle == null) return [];
      return ref.watch(
        vehicleMaintenanceRecordsProvider(activeVehicle.id).future,
      );
    });

/// موفر أحدث سجل صيانة للسيارة النشطة (للعرض في لوحة التحكم Dashboard)
final activeVehicleLatestMaintenanceProvider =
    FutureProvider<MaintenanceRecordModel?>((ref) async {
      final activeVehicle = ref.watch(activeVehicleProvider);
      if (activeVehicle == null) return null;
      final repo = ref.watch(maintenanceRepositoryProvider);
      return repo.getLatestMaintenanceRecord(activeVehicle.id);
    });

/// موفر إجمالي تكاليف الصيانة لسيارة معينة (بالوحدات الصغرى - هللات)
final vehicleTotalCostProvider = FutureProvider.family<int, String>((
  ref,
  vehicleId,
) async {
  final repo = ref.watch(maintenanceRepositoryProvider);
  return repo.getTotalMaintenanceCostMinor(vehicleId);
});

/// موفر إجمالي تكاليف الصيانة للسيارة النشطة
final activeVehicleTotalCostProvider = FutureProvider<int>((ref) async {
  final activeVehicle = ref.watch(activeVehicleProvider);
  if (activeVehicle == null) return 0;
  return ref.watch(vehicleTotalCostProvider(activeVehicle.id).future);
});

/// موفر تفاصيل سجل صيانة محدد بواسطة المعرف
final maintenanceRecordDetailsProvider =
    FutureProvider.family<MaintenanceRecordModel?, String>((
      ref,
      recordId,
    ) async {
      final repo = ref.watch(maintenanceRepositoryProvider);
      return repo.getMaintenanceRecordById(recordId);
    });

/// موفر إجراءات وعمليات الصيانة (إضافة، تعديل، حذف)
final maintenanceActionsProvider = Provider<MaintenanceActions>(
  (ref) => MaintenanceActions(ref),
);

class MaintenanceActions {
  final Ref _ref;

  MaintenanceActions(this._ref);

  /// حفظ قائمة صور الفاتورة محلياً داخل مجلد التطبيق مع منع التكرار
  Future<List<MaintenanceImageModel>> _persistImages({
    required MaintenanceRecordModel record,
    Set<String> existingSavedPaths = const {},
  }) async {
    final List<MaintenanceImageModel> result = [];
    final Set<String> seenPaths = {};
    final now = DateTime.now();

    final sourceImages = record.images.isNotEmpty
        ? record.images
        : (record.invoiceImagePath != null &&
                  record.invoiceImagePath!.trim().isNotEmpty
              ? [
                  MaintenanceImageModel(
                    id: 'img_${now.millisecondsSinceEpoch}_0',
                    maintenanceRecordId: record.id,
                    imagePath: record.invoiceImagePath!.trim(),
                    sortOrder: 0,
                    createdAt: now,
                  ),
                ]
              : const <MaintenanceImageModel>[]);

    int order = 0;
    for (final img in sourceImages) {
      final rawPath = img.imagePath.trim();
      if (rawPath.isEmpty || seenPaths.contains(rawPath)) continue;

      String finalPath = rawPath;
      if (!existingSavedPaths.contains(rawPath)) {
        final saved = await ImagePathHelper.saveImage(
          rawPath,
          categoryFolderName: ImagePathHelper.folderInvoices,
          prefix: 'invoice',
        );
        if (saved != null && saved.trim().isNotEmpty) {
          finalPath = saved.trim();
        }
      }

      if (seenPaths.contains(finalPath)) continue;
      seenPaths.add(finalPath);

      result.add(
        img.copyWith(
          maintenanceRecordId: record.id,
          imagePath: finalPath,
          sortOrder: order++,
        ),
      );
    }

    return result;
  }

  /// إضافة عملية صيانة جديدة وتحديث جميع المزودات المرتبطة
  Future<bool> addRecord(MaintenanceRecordModel record) async {
    try {
      final repo = _ref.read(maintenanceRepositoryProvider);

      final persistedImages = await _persistImages(record: record);
      final recordToSave = record.copyWith(
        images: persistedImages,
        invoiceImagePath: persistedImages.isNotEmpty
            ? persistedImages.first.imagePath
            : null,
        clearInvoiceImagePath: persistedImages.isEmpty,
      );

      await repo.addMaintenanceRecord(recordToSave);

      _invalidateAll(recordToSave.vehicleId, recordToSave.id);
      await _refreshOilTracking(recordToSave.vehicleId);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// تعديل عملية صيانة ومزامنة صور الفاتورة وحذف الصور المزالة محلياً
  Future<bool> updateRecord(MaintenanceRecordModel record) async {
    try {
      final repo = _ref.read(maintenanceRepositoryProvider);
      final existing = await repo.getMaintenanceRecordById(record.id);
      final existingPaths =
          existing?.allInvoiceImagePaths.toSet() ?? <String>{};

      final persistedImages = await _persistImages(
        record: record,
        existingSavedPaths: existingPaths,
      );
      final keptPaths = persistedImages.map((e) => e.imagePath).toSet();

      // حذف الملفات المحلية فقط للصور التي أزالها المستخدم
      for (final oldPath in existingPaths) {
        if (!keptPaths.contains(oldPath)) {
          await ImagePathHelper.deleteImageIfExists(oldPath);
        }
      }

      final recordToSave = record.copyWith(
        images: persistedImages,
        invoiceImagePath: persistedImages.isNotEmpty
            ? persistedImages.first.imagePath
            : null,
        clearInvoiceImagePath: persistedImages.isEmpty,
      );

      await repo.updateMaintenanceRecord(recordToSave);

      _invalidateAll(recordToSave.vehicleId, recordToSave.id);
      await _refreshOilTracking(recordToSave.vehicleId);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// حذف عمل صيانة فرعي واحد فقط دون حذف الزيارة الرئيسية
  Future<bool> deleteItem({
    required String recordId,
    required String itemId,
    required String vehicleId,
  }) async {
    try {
      final repo = _ref.read(maintenanceRepositoryProvider);
      final deleted = await repo.deleteMaintenanceItem(
        recordId: recordId,
        itemId: itemId,
      );
      if (deleted) {
        _invalidateAll(vehicleId, recordId);
      }
      return deleted;
    } catch (_) {
      return false;
    }
  }

  /// حذف عملية صيانة (الزيارة الرئيسية مع كافة الأعمال والصور التابعة لها)
  Future<bool> deleteRecord(String recordId, String vehicleId) async {
    try {
      final repo = _ref.read(maintenanceRepositoryProvider);
      final existing = await repo.getMaintenanceRecordById(recordId);
      if (existing != null) {
        for (final path in existing.allInvoiceImagePaths.toSet()) {
          await ImagePathHelper.deleteImageIfExists(path);
        }
      }

      await repo.deleteMaintenanceRecord(recordId);

      _invalidateAll(vehicleId, recordId);
      await _refreshOilTracking(vehicleId);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _refreshOilTracking(String vehicleId) async {
    try {
      await _ref.read(vehicleOilTrackingProvider(vehicleId).future);
    } catch (_) {
      // Maintenance saves remain successful if notification scheduling fails.
    }
  }

  /// إبطال وتحديث المزودات المرتبطة تلقائياً في كامل التطبيق
  void _invalidateAll(String vehicleId, [String? recordId]) {
    _ref.invalidate(vehicleMaintenanceRecordsProvider(vehicleId));
    _ref.invalidate(activeVehicleMaintenanceRecordsProvider);
    _ref.invalidate(activeVehicleLatestMaintenanceProvider);
    _ref.invalidate(vehicleTotalCostProvider(vehicleId));
    _ref.invalidate(activeVehicleTotalCostProvider);
    if (recordId != null) {
      _ref.invalidate(maintenanceRecordDetailsProvider(recordId));
    }

    // تحديث مزودات العداد والزيت لأن إضافة صيانة زيت أو عداد يؤثر عليها فوراً
    _ref.invalidate(vehicleOdometerReadingsProvider(vehicleId));
    _ref.invalidate(latestOdometerReadingProvider(vehicleId));
    _ref.invalidate(vehicleLatestOdometerProvider(vehicleId));
    _ref.invalidate(vehicleOilTrackingProvider(vehicleId));
    _ref.invalidate(activeVehicleOilTrackingProvider);
    _ref.invalidate(vehiclePeriodicMaintenanceProvider(vehicleId));
    _ref.invalidate(activeVehiclePeriodicMaintenanceProvider);
    _ref.invalidate(appNotificationsProvider);
    _ref.invalidate(unreadNotificationsCountProvider);
    _ref.invalidate(vehiclesNotifierProvider);
    _ref.invalidate(reportsDataProvider);
  }
}
