import '../../data/models/maintenance_item_model.dart';
import '../../data/models/maintenance_record_model.dart';

/// خدمة حساب المصروفات والنفقات المالية وفق القسم 11.3 من الوثيقة الهندسية
/// تعتمد بالكامل على الوحدات الصغرى (minor units) كأعداد صحيحة لتجنب أخطاء الفواصل العشرية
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

  /// تحويل نص مبلغ بالوحدة الرئيسية (مثل "150.50") إلى وحدات صغرى (15050) بدقة عالية
  static int parseMajorToMinor(String? rawText) {
    if (rawText == null) return 0;
    final cleaned = rawText.trim().replaceAll(',', '').replaceAll(' ', '');
    if (cleaned.isEmpty) return 0;

    final negative = cleaned.startsWith('-');
    final unsigned = negative ? cleaned.substring(1) : cleaned;
    if (unsigned.isEmpty) return 0;

    final parts = unsigned.split('.');
    final whole = int.tryParse(parts[0].isEmpty ? '0' : parts[0]);
    if (whole == null) {
      final fallback = double.tryParse(cleaned) ?? 0.0;
      return (fallback * 100).round();
    }

    int frac = 0;
    if (parts.length > 1) {
      final fracStr = parts[1];
      if (fracStr.length == 1) {
        frac = (int.tryParse(fracStr) ?? 0) * 10;
      } else if (fracStr.length == 2) {
        frac = int.tryParse(fracStr) ?? 0;
      } else {
        final firstThree = fracStr.substring(0, 3);
        final parsed = int.tryParse(firstThree) ?? 0;
        frac = (parsed / 10).round();
      }
    }

    final result = whole * 100 + frac;
    return negative ? -result : result;
  }

  /// تنسيق الوحدات الصغرى إلى نص بدون أصفار عشرية زائدة (مثل 350 أو 150.5)
  static String formatMinorToInput(int minor, {bool emptyWhenZero = false}) {
    if (minor <= 0 && emptyWhenZero) return '';
    if (minor % 100 == 0) {
      return (minor ~/ 100).toString();
    }
    final val = minor / 100.0;
    return val.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
  }

  /// حساب ملخص مالي دقيق لزيارة صيانة (العملية الرئيسية + الأعمال الإضافية)
  static ({int partsMinor, int laborMinor, int totalMinor})
      calculateVisitTotalsMinor({
    required int primaryPartsMinor,
    required int primaryLaborMinor,
    required int primaryTotalMinor,
    required List<MaintenanceItemModel> additionalItems,
  }) {
    final addParts = additionalItems.fold<int>(
      0,
      (sum, item) => sum + item.partsCostMinor,
    );
    final addLabor = additionalItems.fold<int>(
      0,
      (sum, item) => sum + item.laborCostMinor,
    );
    final addTotal = additionalItems.fold<int>(
      0,
      (sum, item) => sum + item.totalCostMinor,
    );

    return (
      partsMinor: primaryPartsMinor + addParts,
      laborMinor: primaryLaborMinor + addLabor,
      totalMinor: primaryTotalMinor + addTotal,
    );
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
