/// نموذج بيانات التقارير والإحصائيات
class ReportData {
  final int totalCostMinor;
  final int operationCount;
  final int averageCostMinor;
  final Map<String, int> categoryBreakdownMinor;
  final Map<String, int> monthlyBreakdownMinor;

  const ReportData({
    required this.totalCostMinor,
    required this.operationCount,
    required this.averageCostMinor,
    required this.categoryBreakdownMinor,
    required this.monthlyBreakdownMinor,
  });

  double get totalCost => totalCostMinor / 100.0;
  double get averageCost => averageCostMinor / 100.0;

  factory ReportData.empty() {
    return const ReportData(
      totalCostMinor: 0,
      operationCount: 0,
      averageCostMinor: 0,
      categoryBreakdownMinor: {},
      monthlyBreakdownMinor: {},
    );
  }
}
