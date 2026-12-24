import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/app_drawer.dart';
import '../../../../shared/widgets/custom_curved_header.dart';
import '../../domain/models/report_data.dart';
import 'package:my_cars/features/settings/presentation/controllers/currency_controller.dart';
import '../controllers/reports_controller.dart';

/// شاشة التقارير والإحصاءات (SCR-11)
/// مطابقة للشاشة التاسعة في المعرض مع الرسوم البيانية التفاعلية والفلاتر الزمنية
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  static const List<Color> _chartColors = [
    Color(0xFFD97706), // عنبري / زيت
    Color(0xFF2563EB), // أزرق
    Color(0xFFDC2626), // أحمر / فرامل
    Color(0xFF059669), // أخضر زمردي
    Color(0xFF7C3AED), // بنفسجي
    Color(0xFF0891B2), // سماوي
    Color(0xFFEA580C), // برتقالي
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedPeriod = ref.watch(reportPeriodProvider);
    final reportAsync = ref.watch(reportsDataProvider);
    final currencySymbol = ref.watch(currencySymbolProvider);

    final isPushedRoute = ModalRoute.of(context)?.isFirst == false;

    return PopScope(
      canPop: !isPushedRoute,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRouter.dashboard,
          (route) => false,
        );
      },
      child: Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      drawer: const AppDrawer(),
      body: Column(
        children: [
          // 1. الترويسة العلوية الكحلية المنحنية الموحدة (بدون زر رجوع)
          const CustomCurvedHeader(
            title: 'التقارير',
          ),

          // 2. محتوى صفحة التقارير
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              // 1. أزرار الفلترة الزمنية العلوية
              _buildPeriodFilterSelector(context, ref, selectedPeriod),

              const SizedBox(height: 16),

              // 2. بطاقة ملخص أرقام الفترة
              reportAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (err, stack) => const Center(child: Text('تعذر تحميل التقارير')),
                data: (data) {
                  return Column(
                    children: [
                      _buildSummaryStats(context, data, currencySymbol),
                      const SizedBox(height: 20),

                      if (data.operationCount == 0)
                        _buildEmptyReportsState(context)
                      else ...[
                        // 3. الرسم البياني الشريطي (المصاريف الشهرية)
                        _buildMonthlyBarChartCard(context, data, currencySymbol),

                        const SizedBox(height: 20),

                        // 4. الرسم البياني الدائري (توزيع المصاريف حسب الفئة)
                        _buildCategoryPieChartCard(context, data, currencySymbol),
                      ],
                    ],
                  );
                },
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
        ],
      ),
    ),
    );
  }

  /// أزرار اختيار الفترة الزمنية
  Widget _buildPeriodFilterSelector(BuildContext context, WidgetRef ref, ReportPeriod current) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          _buildFilterTab(
            label: 'آخر 3 أشهر',
            isSelected: current == ReportPeriod.threeMonths,
            onTap: () => ref.read(reportPeriodProvider.notifier).setPeriod(ReportPeriod.threeMonths),
          ),
          _buildFilterTab(
            label: 'آخر 6 أشهر',
            isSelected: current == ReportPeriod.sixMonths,
            onTap: () => ref.read(reportPeriodProvider.notifier).setPeriod(ReportPeriod.sixMonths),
          ),
          _buildFilterTab(
            label: 'سنة كاملة',
            isSelected: current == ReportPeriod.oneYear,
            onTap: () => ref.read(reportPeriodProvider.notifier).setPeriod(ReportPeriod.oneYear),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: isSelected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  /// شبكة بطاقات الإحصاءات السريعة (إجمالي المصاريف، عدد العمليات، المتوسط)
  Widget _buildSummaryStats(BuildContext context, ReportData data, String currencySymbol) {
    final totalSAR = data.totalCost.toStringAsFixed(0).replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        );

    final avgSAR = data.averageCost.toStringAsFixed(0).replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        );

    return Row(
      children: [
        // بطاقة إجمالي المصروفات
        Expanded(
          flex: 3,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, Color(0xFF1E40AF)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إجمالي التكاليف',
                  style: TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '$totalSAR $currencySymbol',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),

        // بطاقة عدد الزيارات والأعمال
        Expanded(
          flex: 2,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الزيارات',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  '${data.visitCount}',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (data.workItemsCount > data.visitCount)
                  Text(
                    '${data.workItemsCount} أعمال',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),

        // بطاقة المتوسط
        Expanded(
          flex: 2,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'المتوسط',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '$avgSAR $currencySymbol',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// الرسم البياني الشريطي للمصروفات الشهرية
  Widget _buildMonthlyBarChartCard(BuildContext context, ReportData data, String currencySymbol) {
    final entries = data.monthlyBreakdownMinor.entries.toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'المصروفات الشهرية ($currencySymbol)',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 20),

          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: (entries.map((e) => e.value / 100.0).fold(0.0, (prev, val) => val > prev ? val : prev) * 1.25)
                    .clamp(100.0, double.infinity),
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final monthName = entries[group.x.toInt()].key;
                      return BarTooltipItem(
                        '$monthName\n${rod.toY.round()} $currencySymbol',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 42,
                      getTitlesWidget: (val, meta) {
                        if (val == 0) return const SizedBox();
                        return Text(
                          val.toInt().toString(),
                          style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, meta) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= entries.length) return const SizedBox();
                        return Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Text(
                            entries[idx].key,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (val) => const FlLine(
                    color: Color(0xFFF1F5F9),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(entries.length, (index) {
                  final amount = entries[index].value / 100.0;
                  return BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: amount,
                        gradient: const LinearGradient(
                          colors: [AppColors.primary, Color(0xFF60A5FA)],
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                        width: 20,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// الرسم البياني الدائري لتوزيع التكاليف حسب الفئة
  Widget _buildCategoryPieChartCard(BuildContext context, ReportData data, String currencySymbol) {
    final entries = data.categoryBreakdownMinor.entries.toList();
    final totalMinor = data.totalCostMinor;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'توزيع المصاريف حسب نوع الصيانة',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 20),

          // الرسم الدائري
          SizedBox(
            height: 180,
            child: PieChart(
              PieChartData(
                sectionsSpace: 3,
                centerSpaceRadius: 40,
                sections: List.generate(entries.length, (i) {
                  final cat = entries[i];
                  final color = _chartColors[i % _chartColors.length];
                  final percent = totalMinor > 0 ? (cat.value / totalMinor) * 100 : 0.0;

                  return PieChartSectionData(
                    color: color,
                    value: cat.value.toDouble(),
                    title: '${percent.round()}%',
                    radius: 46,
                    titleStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  );
                }),
              ),
            ),
          ),

          const SizedBox(height: 18),
          const Divider(height: 1, color: AppColors.borderLight),
          const SizedBox(height: 14),

          // دليل الألوان (Legend)
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: List.generate(entries.length, (i) {
              final cat = entries[i];
              final color = _chartColors[i % _chartColors.length];
              final costSAR = (cat.value / 100.0).toStringAsFixed(0);

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${cat.key} ($costSAR $currencySymbol)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  /// حالة عدم وجود بيانات تقارير في الفترة
  Widget _buildEmptyReportsState(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.insert_chart_outlined_rounded,
              size: 40,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'لا توجد عمليات صيانة في هذه الفترة',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'قم بتسجيل أعمال الصيانة وتكاليفها لتظهر الإحصاءات والرسوم البيانية هنا',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
