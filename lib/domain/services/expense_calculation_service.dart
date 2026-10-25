import '../../data/models/maintenance_record_model.dart';

/// خدمة حساب المصروفات والنفقات المالية وفق القسم 11.3 من الوثيقة الهندسية
class ExpenseCalculationService {
  ExpenseCalculationService._();

  /// حساب إجمالي التكاليف لقائمة من سجلات الصيانة (بالوحدة الصغرى)
  static int calculateTotalMinor(List<MaintenanceRecordModel> records) {
    return records.fold<int>(0, (sum, record) => sum + record.totalCostMinor);
  }

  /// حساب إجمالي التكاليف لقائمة من سجلات الصيانة كقيمة رئيسية
  static double calculateTotal(List<MaintenanceRecordModel> records) {
    return calculateTotalMinor(records) / 100.0;
  }

  /// تصفية السجلات بحسب الفترة الزمنية
  static List<MaintenanceRecordModel> filterByDateRange(
    List<MaintenanceRecordModel> records, {
    required DateTime startDate,
    required DateTime endDate,
  }) {
    return records.where((record) {
      return (record.serviceDate.isAfter(startDate) ||
              record.serviceDate.isAtSameMomentAs(startDate)) &&
          (record.serviceDate.isBefore(endDate) ||
              record.serviceDate.isAtSameMomentAs(endDate));
    }).toList();
  }
}
