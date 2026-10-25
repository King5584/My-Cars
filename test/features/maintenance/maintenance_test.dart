import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/domain/services/oil_tracking_service.dart';
import 'package:my_cars/features/maintenance/presentation/controllers/maintenance_controller.dart';
import 'package:my_cars/features/maintenance/presentation/screens/add_edit_maintenance_screen.dart';
import 'package:my_cars/features/maintenance/presentation/screens/maintenance_list_screen.dart';
import 'package:my_cars/features/odometer/presentation/controllers/odometer_controller.dart';
import 'package:my_cars/features/vehicles/presentation/controllers/vehicle_controller.dart';

final testVehicle = VehicleModel(
  id: 'veh_test_1',
  nickname: 'تويوتا كامري 2020',
  manufacturer: 'تويوتا',
  model: 'كامري',
  year: 2020,
  plateNumber: 'ABC-1234',
  oilIntervalKm: 5000,
  oilType: '5W-30',
  createdAt: DateTime(2025, 1, 1),
  updatedAt: DateTime(2025, 1, 1),
);

class FakeMaintenanceVehiclesNotifier extends VehiclesNotifier {
  @override
  Future<List<VehicleModel>> build() async => [testVehicle];
}

void main() {
  final testRecord = MaintenanceRecordModel(
    id: 'maint_1',
    vehicleId: 'veh_test_1',
    category: 'تغيير زيت المحرك',
    title: 'تغيير زيت وفلتر أصلي',
    serviceDate: DateTime(2025, 4, 10),
    odometerKm: 48750,
    partsCostMinor: 30000, // 300 ر.س
    laborCostMinor: 15000, // 150 ر.س
    totalCostMinor: 45000, // 450 ر.س
    workshopName: 'بترومين',
    oilType: '5W-30',
    nextOilIntervalKm: 5000,
    createdAt: DateTime(2025, 4, 10),
    updatedAt: DateTime(2025, 4, 10),
  );

  group('Maintenance Financial Units & Models', () {
    test('Calculates minor currency units (Halalas) to main currency (SAR) accurately', () {
      expect(testRecord.totalCost, equals(450.0));
      expect(testRecord.partsCost, equals(300.0));
      expect(testRecord.laborCost, equals(150.0));
      expect(
        testRecord.partsCost + testRecord.laborCost,
        equals(testRecord.totalCost),
      );
    });

    test('Handles invoiceImagePath serialization and copyWith', () {
      final recordWithInvoice = testRecord.copyWith(
        invoiceImagePath: '/data/user/0/com.carcare.app/invoices/inv_1.jpg',
      );
      expect(
        recordWithInvoice.invoiceImagePath,
        equals('/data/user/0/com.carcare.app/invoices/inv_1.jpg'),
      );

      final map = recordWithInvoice.toMap();
      expect(
        map['invoice_image_path'],
        equals('/data/user/0/com.carcare.app/invoices/inv_1.jpg'),
      );

      final restored = MaintenanceRecordModel.fromMap(map);
      expect(
        restored.invoiceImagePath,
        equals('/data/user/0/com.carcare.app/invoices/inv_1.jpg'),
      );

      final cleared = restored.copyWith(clearInvoiceImagePath: true);
      expect(cleared.invoiceImagePath, isNull);
    });
  });

  group('MaintenanceListScreen (SCR-08) Widget Tests', () {
    testWidgets('Renders tabs, total costs header, and maintenance cards', (
      WidgetTester tester,
    ) async {
      final oilResult = OilTrackingService.calculate(
        currentOdometer: 48750,
        lastOilChangeOdometer: 45000,
        intervalKm: 5000,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeVehicleProvider.overrideWith((ref) => testVehicle),
            vehicleMaintenanceRecordsProvider(testVehicle.id)
                .overrideWith((ref) => Future.value([testRecord])),
            vehicleTotalCostProvider(testVehicle.id)
                .overrideWith((ref) => Future.value(45000)),
            vehicleOilTrackingProvider(testVehicle.id)
                .overrideWith((ref) => Future.value(oilResult)),
          ],
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: MaintenanceListScreen(vehicle: testVehicle),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. عنوان الشاشة والتبويبات
      expect(find.text('الصيانة'), findsOneWidget);
      expect(find.text('سجل الصيانة'), findsOneWidget);
      expect(find.text('الصيانة القادمة'), findsOneWidget);

      // 2. بطاقة الملخص المالي
      expect(find.text('إجمالي تكاليف الصيانة'), findsOneWidget);
      expect(find.text('450 ر.س'), findsWidgets);
      expect(find.text('1 عمليات'), findsOneWidget);

      // 3. عنصر بطاقة الصيانة
      expect(find.text('تغيير زيت وفلتر أصلي'), findsOneWidget);

      // 4. زر الإضافة
      expect(find.text('إضافة صيانة'), findsOneWidget);
    });
  });

  group('AddEditMaintenanceScreen (SCR-09) Widget Tests', () {
    testWidgets(
      'Shows oil specific fields when "تغيير زيت المحرك" is selected and calculates total cost',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeVehicleProvider.overrideWith((ref) => testVehicle),
              latestOdometerReadingProvider(testVehicle.id)
                  .overrideWith((ref) => Future.value(null)),
            ],
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: AddEditMaintenanceScreen(vehicle: testVehicle),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // 1. التحقق من ظهور حقول الصيانة الأساسية
        expect(find.text('إضافة صيانة جديدة'), findsOneWidget);
        expect(find.text('نوع الصيانة *'), findsOneWidget);
        expect(find.text('عنوان العملية / وصف مختصر *'), findsOneWidget);

        // 2. التحقق من ظهور حقول الزيت الذهبية (القسم 8.7) لأن النوع الافتراضي هو "تغيير زيت المحرك"
        expect(find.text('إعدادات دورة الزيت الجديدة'), findsOneWidget);
        expect(find.text('نوع الزيت المستخدم'), findsOneWidget);
        expect(find.text('فترة تغيير الزيت القادمة (كم) *'), findsOneWidget);

        // 3. اختبار الحساب التلقائي لإجمالي التكلفة (قطع + فني)
        final partsCostFinder = find.widgetWithText(
          TextFormField,
          'تكلفة القطع',
        );
        final laborCostFinder = find.widgetWithText(
          TextFormField,
          'أجرة الفني',
        );

        await tester.enterText(partsCostFinder, '250');
        await tester.enterText(laborCostFinder, '100');
        await tester.pump();

        // الإجمالي التلقائي 250 + 100 = 350
        expect(find.text('350'), findsOneWidget);

        // 4. التحقق من وجود زر الحفظ
        expect(find.text('حفظ عملية الصيانة'), findsOneWidget);
      },
    );

    testWidgets(
      'Renders edit mode correctly with recordToEdit pre-populated and without trailing zero decimals',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeVehicleProvider.overrideWith((ref) => testVehicle),
              vehiclesNotifierProvider.overrideWith(
                FakeMaintenanceVehiclesNotifier.new,
              ),
            ],
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: AddEditMaintenanceScreen(
                  vehicle: testVehicle,
                  recordToEdit: testRecord,
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // 1. عنوان الشاشة في وضع التعديل
        expect(find.text('تعديل عملية الصيانة'), findsOneWidget);

        // 2. التحقق من تعبئة الحقول تلقائياً
        expect(find.text('تغيير زيت وفلتر أصلي'), findsOneWidget);
        expect(find.text('48750'), findsOneWidget);
        expect(find.text('300'), findsOneWidget); // بدون .0
        expect(find.text('150'), findsOneWidget); // بدون .0
        expect(find.text('450'), findsOneWidget); // بدون .0
        expect(find.text('بترومين'), findsOneWidget);

        // 3. التحقق من نص زر الحفظ في وضع التعديل
        expect(find.text('حفظ التعديلات'), findsOneWidget);
      },
    );

    testWidgets(
      'Tapping maintenance card opens bottom sheet with "تعديل السجل" and "حذف السجل"',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeVehicleProvider.overrideWith((ref) => testVehicle),
              vehicleMaintenanceRecordsProvider(testVehicle.id)
                  .overrideWith((ref) => Future.value([testRecord])),
              vehicleTotalCostProvider(testVehicle.id)
                  .overrideWith((ref) => Future.value(45000)),
              vehicleOilTrackingProvider(testVehicle.id).overrideWith(
                (ref) => Future.value(
                  OilTrackingService.calculate(
                    currentOdometer: 48750,
                    lastOilChangeOdometer: 45000,
                    intervalKm: 5000,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: MaintenanceListScreen(vehicle: testVehicle),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // الضغط على بطاقة الصيانة لفتح الـ Bottom Sheet
        await tester.tap(find.text('تغيير زيت وفلتر أصلي'));
        await tester.pumpAndSettle();

        // التحقق من ظهور زري تعديل السجل وحذف السجل
        expect(find.text('تعديل السجل'), findsOneWidget);
        expect(find.text('حذف السجل'), findsOneWidget);
      },
    );
  });
}
