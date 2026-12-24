/// نموذج بيانات التقارير والإحصائيات
class ReportData {
  final int totalCostMinor;
  final int operationCount; // عدد زيارات الصيانة (للتوافق العكسي)
  final int workItemsCount; // إجمالي عدد أعمال الصيانة (الرئيسية + الإضافية)
  final int averageCostMinor;
  final Map<String, int> categoryBreakdownMinor;
  final Map<String, int> monthlyBreakdownMinor;

  const ReportData({
    required this.totalCostMinor,
    required this.operationCount,
    int? workItemsCount,
    required this.averageCostMinor,
    required this.categoryBreakdownMinor,
    required this.monthlyBreakdownMinor,
  }) : workItemsCount = workItemsCount ?? operationCount;

  /// عدد زيارات الصيانة
  int get visitCount => operationCount;

  double get totalCost => totalCostMinor / 100.0;
  double get averageCost => averageCostMinor / 100.0;

  factory ReportData.empty() {
    return const ReportData(
      totalCostMinor: 0,
      operationCount: 0,
      workItemsCount: 0,
      averageCostMinor: 0,
      categoryBreakdownMinor: {},
      monthlyBreakdownMinor: {},
    );
  }
}
