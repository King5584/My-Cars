import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../maintenance/presentation/controllers/maintenance_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';
import '../../domain/models/report_data.dart';

/// الفترات الزمنية المتاحة لتصفية التقارير (القسم 11.2)
enum ReportPeriod {
  threeMonths,
  sixMonths,
  oneYear,
}

class ReportPeriodNotifier extends Notifier<ReportPeriod> {
  @override
  ReportPeriod build() => ReportPeriod.sixMonths;

  void setPeriod(ReportPeriod period) => state = period;
}

final reportPeriodProvider =
    NotifierProvider<ReportPeriodNotifier, ReportPeriod>(ReportPeriodNotifier.new);

/// موفر حسابات التقارير والإحصاءات المجمعة للسيارة النشطة
/// يحتسب إجمالي كل فاتورة صيانة مرة واحدة فقط من السجل الرئيسي دون ازدواجية مع الأعمال الإضافية
final reportsDataProvider = FutureProvider<ReportData>((ref) async {
  final activeVehicle = ref.watch(activeVehicleProvider);
  if (activeVehicle == null) return ReportData.empty();

  final records = await ref.watch(vehicleMaintenanceRecordsProvider(activeVehicle.id).future);
  final period = ref.watch(reportPeriodProvider);

  final now = DateTime.now();
  final Duration filterDuration;
  switch (period) {
    case ReportPeriod.threeMonths:
      filterDuration = const Duration(days: 90);
      break;
    case ReportPeriod.sixMonths:
      filterDuration = const Duration(days: 180);
      break;
    case ReportPeriod.oneYear:
      filterDuration = const Duration(days: 365);
      break;
  }

  final cutoffDate = now.subtract(filterDuration);
  final filtered = records
      .where(
        (r) =>
            r.serviceDate.isAfter(cutoffDate) ||
            r.serviceDate.isAtSameMomentAs(cutoffDate),
      )
      .toList();

  if (filtered.isEmpty) {
    return ReportData.empty();
  }

  int totalMinor = 0;
  int totalWorkItems = 0;
  final Map<String, int> catMap = {};
  final Map<String, int> monthMap = {};

  final monthFormatter = DateFormat('MMMM', 'ar');

  for (final r in filtered) {
    // إجمالي الفاتورة يُحتسب مرة واحدة فقط من العملية الرئيسية (لا نجمع تكاليف الأعمال الإضافية)
    totalMinor += r.totalCostMinor;

    // عدد الأعمال الفعلية داخل الزيارة (العملية الرئيسية + الأعمال الإضافية)
    totalWorkItems += r.totalWorkItemsCount;

    // توزيع حسب فئة العملية الرئيسية لمنع ازدواجية احتساب تكاليف الأعمال الإضافية
    catMap[r.category] = (catMap[r.category] ?? 0) + r.totalCostMinor;

    // تجميع حسب الشهر (إجمالي الزيارة مرة واحدة فقط)
    final monthKey = monthFormatter.format(r.serviceDate);
    monthMap[monthKey] = (monthMap[monthKey] ?? 0) + r.totalCostMinor;
  }

  final int visitCount = filtered.length;
  final int avgMinor = visitCount > 0 ? (totalMinor / visitCount).round() : 0;

  return ReportData(
    totalCostMinor: totalMinor,
    operationCount: visitCount,
    workItemsCount: totalWorkItems,
    averageCostMinor: avgMinor,
    categoryBreakdownMinor: catMap,
    monthlyBreakdownMinor: monthMap,
  );
});
