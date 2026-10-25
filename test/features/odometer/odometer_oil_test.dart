import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_cars/data/models/odometer_reading_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/domain/services/oil_tracking_service.dart';
import 'package:my_cars/features/odometer/presentation/controllers/odometer_controller.dart';
import 'package:my_cars/features/odometer/presentation/screens/odometer_update_screen.dart';
import 'package:my_cars/features/oil_tracking/presentation/screens/oil_tracking_screen.dart';
import 'package:my_cars/features/vehicles/presentation/controllers/vehicle_controller.dart';

void main() {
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

  final testReading = OdometerReadingModel(
    id: 'odo_1',
    vehicleId: 'veh_test_1',
    readingKm: 48750,
    readingDate: DateTime(2025, 4, 1),
    recordedAt: DateTime(2025, 4, 1),
  );

  testWidgets(
    'OdometerUpdateScreen renders correctly and shows validation warning for lower readings',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeVehicleProvider.overrideWith((ref) => testVehicle),
            latestOdometerReadingProvider(testVehicle.id)
                .overrideWith((ref) => Future.value(testReading)),
            vehicleOdometerReadingsProvider(testVehicle.id)
                .overrideWith((ref) => Future.value([testReading])),
          ],
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: OdometerUpdateScreen(vehicle: testVehicle),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. التحقق من ظهور عنوان الشاشة وقراءة العداد الكبيرة
      expect(find.text('العداد'), findsOneWidget);
      expect(find.text('تويوتا كامري 2020'), findsOneWidget);
      expect(find.text('48,750'), findsOneWidget);
      expect(find.text('تحديث القراءة'), findsOneWidget);
      expect(find.text('سجل قراءات العداد'), findsOneWidget);

      // 2. النقر على زر "تحديث القراءة" لفتح النافذة السفلية
      await tester.tap(find.text('تحديث القراءة'));
      await tester.pumpAndSettle();

      expect(find.text('تسجيل قراءة عداد جديدة'), findsOneWidget);
      expect(find.text('آخر قراءة مسجلة: 48750 كم'), findsOneWidget);

      // 3. محاولة إدخال قراءة أقل من القراءة الحالية (مثلاً 40000) دون تحديد خيار التصحيح
      await tester.enterText(find.byType(TextField).first, '40000');
      await tester.tap(find.text('حفظ القراءة'));
      await tester.pumpAndSettle();

      // 4. التحقق من ظهور رسالة الخطأ التحذيرية المحددة في الوثيقة الهندسية
      expect(
        find.text(
          'القراءة أقل من السابقة، استخدم خيار التصحيح إذا كان تعديلاً لقراءة خاطئة',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'OilTrackingScreen renders circular gauge, last change date, and remaining distance',
    (WidgetTester tester) async {
      final oilResult = OilTrackingService.calculate(
        currentOdometer: 48750,
        lastOilChangeOdometer: 45000,
        intervalKm: 5000,
        lastOilChangeDate: DateTime(2025, 2, 1),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeVehicleProvider.overrideWith((ref) => testVehicle),
            vehicleOilTrackingProvider(testVehicle.id)
                .overrideWith((ref) => Future.value(oilResult)),
          ],
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: OilTrackingScreen(vehicle: testVehicle),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. التحقق من عناصر الشاشة الرئيسية
      expect(find.text('الزيت'), findsOneWidget);
      expect(find.text('تويوتا كامري 2020'), findsOneWidget);

      // 2. نسبة الاستهلاك (3,750 من 5,000 = 75%)
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('من الحد الأقصى'), findsOneWidget);
      expect(find.text('جيد'), findsOneWidget);

      // 3. تاريخ آخر تغيير
      expect(find.text('متى آخر تغيير للزيت؟'), findsOneWidget);

      // 4. المسافة المتبقية (1,250 كم من أصل 5,000 كم)
      expect(find.text('المسافة المتبقية لتغيير الزيت'), findsOneWidget);
      expect(find.text('1250 كم'), findsOneWidget);
      expect(find.text('من أصل 5000 كم'), findsOneWidget);

      // 5. زر الإضافة السفلي
      expect(find.text('إضافة قراءة زيت جديدة'), findsOneWidget);
    },
  );
}
