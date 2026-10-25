import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/maintenance_record_model.dart';
import '../../../../data/repositories/maintenance_repository.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../reports/presentation/controllers/reports_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

/// موفر قائمة سجلات الصيانة لسيارة محددة
final vehicleMaintenanceRecordsProvider =
    FutureProvider.family<List<MaintenanceRecordModel>, String>((ref, vehicleId) async {
  final repo = ref.watch(maintenanceRepositoryProvider);
  return repo.getMaintenanceRecords(vehicleId);
});

/// موفر سجلات الصيانة للسيارة النشطة حالياً
final activeVehicleMaintenanceRecordsProvider =
    FutureProvider<List<MaintenanceRecordModel>>((ref) async {
  final activeVehicle = ref.watch(activeVehicleProvider);
  if (activeVehicle == null) return [];
  return ref.watch(vehicleMaintenanceRecordsProvider(activeVehicle.id).future);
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
final vehicleTotalCostProvider =
    FutureProvider.family<int, String>((ref, vehicleId) async {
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
    FutureProvider.family<MaintenanceRecordModel?, String>((ref, recordId) async {
  final repo = ref.watch(maintenanceRepositoryProvider);
  return repo.getMaintenanceRecordById(recordId);
});

/// موفر إجراءات وعمليات الصيانة (إضافة، تعديل، حذف)
final maintenanceActionsProvider =
    Provider<MaintenanceActions>((ref) => MaintenanceActions(ref));

class MaintenanceActions {
  final Ref _ref;

  MaintenanceActions(this._ref);

  /// إضافة عملية صيانة جديدة وتحديث جميع المزودات المرتبطة
  Future<bool> addRecord(MaintenanceRecordModel record) async {
    try {
      final repo = _ref.read(maintenanceRepositoryProvider);

      MaintenanceRecordModel recordToSave = record;
      if (record.invoiceImagePath != null && record.invoiceImagePath!.trim().isNotEmpty) {
        final saved = await ImagePathHelper.saveImage(
          record.invoiceImagePath,
          categoryFolderName: ImagePathHelper.folderInvoices,
          prefix: 'invoice',
        );
        if (saved != null) {
          recordToSave = record.copyWith(invoiceImagePath: saved);
        }
      }

      await repo.addMaintenanceRecord(recordToSave);

      _invalidateAll(recordToSave.vehicleId, recordToSave.id);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// تعديل عملية صيانة
  Future<bool> updateRecord(MaintenanceRecordModel record) async {
    try {
      final repo = _ref.read(maintenanceRepositoryProvider);
      final existing = await repo.getMaintenanceRecordById(record.id);

      MaintenanceRecordModel recordToSave = record;
      if (record.invoiceImagePath != null && record.invoiceImagePath!.trim().isNotEmpty) {
        if (record.invoiceImagePath != existing?.invoiceImagePath) {
          final saved = await ImagePathHelper.saveImage(
            record.invoiceImagePath,
            categoryFolderName: ImagePathHelper.folderInvoices,
            prefix: 'invoice',
          ) ?? record.invoiceImagePath;
          recordToSave = record.copyWith(invoiceImagePath: saved);
          if (existing?.invoiceImagePath != null && existing!.invoiceImagePath != saved) {
            await ImagePathHelper.deleteImageIfExists(existing.invoiceImagePath);
          }
        }
      } else if (existing?.invoiceImagePath != null) {
        await ImagePathHelper.deleteImageIfExists(existing!.invoiceImagePath);
      }

      await repo.updateMaintenanceRecord(recordToSave);

      _invalidateAll(recordToSave.vehicleId, recordToSave.id);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// حذف عملية صيانة
  Future<bool> deleteRecord(String recordId, String vehicleId) async {
    try {
      final repo = _ref.read(maintenanceRepositoryProvider);
      final existing = await repo.getMaintenanceRecordById(recordId);
      if (existing?.invoiceImagePath != null) {
        await ImagePathHelper.deleteImageIfExists(existing!.invoiceImagePath);
      }

      await repo.deleteMaintenanceRecord(recordId);

      _invalidateAll(vehicleId, recordId);
      return true;
    } catch (_) {
      return false;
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
    _ref.invalidate(vehiclesNotifierProvider);
    _ref.invalidate(reportsDataProvider);
  }
}
