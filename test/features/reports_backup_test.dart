import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cars/data/models/backup_manifest_model.dart';
import 'package:my_cars/data/repositories/backup_repository.dart';
import 'package:my_cars/features/backup/presentation/screens/backup_screen.dart';
import 'package:my_cars/features/reports/domain/models/report_data.dart';
import 'package:my_cars/features/reports/presentation/controllers/reports_controller.dart';
import 'package:my_cars/features/reports/presentation/screens/reports_screen.dart';
import 'package:my_cars/features/settings/presentation/screens/settings_screen.dart';

void main() {
  group('SCR-11: ReportData & Domain Logic Tests', () {
    test('ReportData empty factory creates zeroed data', () {
      final empty = ReportData.empty();
      expect(empty.totalCostMinor, 0);
      expect(empty.totalCost, 0.0);
      expect(empty.operationCount, 0);
      expect(empty.averageCostMinor, 0);
      expect(empty.averageCost, 0.0);
      expect(empty.categoryBreakdownMinor, isEmpty);
      expect(empty.monthlyBreakdownMinor, isEmpty);
    });

    test(
      'ReportData converts minor units to major currency units correctly',
      () {
        const data = ReportData(
          totalCostMinor: 45000,
          operationCount: 3,
          averageCostMinor: 15000,
          categoryBreakdownMinor: {'زيت المحرك': 30000, 'فحمات فرامل': 15000},
          monthlyBreakdownMinor: {'أغسطس': 30000, 'سبتمبر': 15000},
        );

        expect(data.totalCost, 450.0);
        expect(data.averageCost, 150.0);
        expect(data.operationCount, 3);
        expect(data.categoryBreakdownMinor['زيت المحرك'], 30000);
        expect(data.monthlyBreakdownMinor['أغسطس'], 30000);
      },
    );

    test('ReportPeriod enum has expected values', () {
      expect(ReportPeriod.values.length, 3);
      expect(ReportPeriod.threeMonths, isA<ReportPeriod>());
      expect(ReportPeriod.sixMonths, isA<ReportPeriod>());
      expect(ReportPeriod.oneYear, isA<ReportPeriod>());
    });
  });

  group('SCR-11, SCR-12 & Settings: Widget Rendering Tests', () {
    Widget buildTestApp(Widget child, {List<dynamic> overrides = const []}) {
      return ProviderScope(
        overrides: overrides.cast(),
        child: MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('ar')],
          home: child,
        ),
      );
    }

    testWidgets('ReportsScreen renders title and period filter buttons', (
      tester,
    ) async {
      const dummyReport = ReportData(
        totalCostMinor: 50000,
        operationCount: 2,
        averageCostMinor: 25000,
        categoryBreakdownMinor: {'زيت المحرك': 30000, 'فلاتر': 20000},
        monthlyBreakdownMinor: {'سبتمبر': 50000},
      );

      await tester.pumpWidget(
        buildTestApp(
          const ReportsScreen(),
          overrides: [
            reportsDataProvider.overrideWith((ref) async => dummyReport),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('التقارير'), findsOneWidget);
      expect(find.text('آخر 3 أشهر'), findsOneWidget);
      expect(find.text('آخر 6 أشهر'), findsOneWidget);
      expect(find.text('سنة كاملة'), findsOneWidget);
    });

    testWidgets('BackupScreen renders export and restore cards', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildTestApp(
          const BackupScreen(),
          overrides: [
            backupStatusProvider.overrideWith(
              (ref) async => const BackupStatusSnapshot(),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('النسخ الاحتياطي والاستعادة'), findsOneWidget);
      expect(find.text('حماية بياناتك'), findsOneWidget);
      expect(find.text('النسخ الاحتياطي التلقائي'), findsOneWidget);
      expect(find.text('تصدير ومشاركة النسخة الشاملة (.zip)'), findsOneWidget);
      expect(find.text('استعادة نسخة احتياطية (.zip / .db)'), findsOneWidget);
      expect(find.text('استيراد نسخة من الهاتف'), findsOneWidget);
    });

    testWidgets('SettingsScreen renders menu items', (tester) async {
      await tester.pumpWidget(buildTestApp(const SettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('الإعدادات'), findsOneWidget);
      expect(find.text('النسخ الاحتياطي واستعادة البيانات'), findsOneWidget);
      expect(find.text('التقارير والإحصاءات'), findsOneWidget);
      expect(find.text('إدارة السيارات'), findsOneWidget);
    });
  });
}
