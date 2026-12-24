import 'package:flutter_test/flutter_test.dart';
import 'package:my_cars/domain/services/oil_tracking_service.dart';

void main() {
  group('OilTrackingService Mathematical Logic (Section 8.3 & 8.4)', () {
    test('mileage milestones select only the highest crossed level', () {
      expect(OilTrackingService.highestReachedMileageAlert(24.9), isNull);
      expect(OilTrackingService.highestReachedMileageAlert(25), 25);
      expect(OilTrackingService.highestReachedMileageAlert(63), 50);
      expect(OilTrackingService.highestReachedMileageAlert(85), 80);
      expect(OilTrackingService.highestReachedMileageAlert(95), 90);
      expect(OilTrackingService.highestReachedMileageAlert(100), 100);
    });

    test('monthly reminder date clamps to calendar month end', () {
      expect(
        OilTrackingService.monthAnniversary(DateTime(2025, 1, 31), 1),
        DateTime(2025, 2, 28),
      );
      expect(
        OilTrackingService.monthAnniversary(DateTime(2024, 1, 31), 1),
        DateTime(2024, 2, 29),
      );
    });

    test('monthly anniversary calculation continues after month twelve', () {
      final changedAt = DateTime(2025, 1, 20);
      for (var month = 1; month <= 24; month++) {
        final due = OilTrackingService.monthAnniversary(changedAt, month);
        expect(due, DateTime(2025, 1 + month, 20));
      }
    });

    test('Practical example from Section 8.4 of engineering document', () {
      // قراءة العداد عند آخر تغيير زيت: 120,000 كم
      // فترة تغيير الزيت: 5,000 كم
      // قراءة العداد الحالية: 123,400 كم
      final result = OilTrackingService.calculate(
        currentOdometer: 123400,
        lastOilChangeOdometer: 120000,
        intervalKm: 5000,
        lastOilChangeDate: DateTime(2025, 1, 15),
      );

      // 1. ممشى الزيت المستهلك: D = 123,400 - 120,000 = 3,400 كم
      expect(result.consumedDistanceKm, equals(3400));

      // 2. قراءة العداد المستهدفة: On = 120,000 + 5,000 = 125,000 كم
      expect(result.targetNextOdometerKm, equals(125000));

      // 3. المسافة المتبقية: R = 125,000 - 123,400 = 1,600 كم
      expect(result.remainingDistanceKm, equals(1600));

      // 4. نسبة استهلاك فترة الزيت: (3,400 / 5,000) * 100 = 68%
      expect(result.consumptionPercentage, equals(68.0));

      // 5. الحالة: جيد (أقل من 80% ومتبقي > 0)
      expect(result.status, equals(OilStatus.good));
      expect(result.statusLabel, equals('جيد'));
    });

    test('Near Due condition: percentage >= 80% and remaining > 0', () {
      // 124,000 كم من 125,000 كم (4,000 / 5,000 = 80%)
      final result = OilTrackingService.calculate(
        currentOdometer: 124000,
        lastOilChangeOdometer: 120000,
        intervalKm: 5000,
      );

      expect(result.consumedDistanceKm, equals(4000));
      expect(result.remainingDistanceKm, equals(1000));
      expect(result.consumptionPercentage, equals(80.0));
      expect(result.status, equals(OilStatus.nearDue));
      expect(result.statusLabel, equals('اقترب موعد التغيير'));
    });

    test('Due condition: R == 0 when current odometer reaches target', () {
      // 125,000 كم
      final result = OilTrackingService.calculate(
        currentOdometer: 125000,
        lastOilChangeOdometer: 120000,
        intervalKm: 5000,
      );

      expect(result.consumedDistanceKm, equals(5000));
      expect(result.remainingDistanceKm, equals(0));
      expect(result.consumptionPercentage, equals(100.0));
      expect(result.status, equals(OilStatus.due));
      expect(result.statusLabel, equals('حان موعد التغيير'));
    });

    test('Overdue condition: R < 0 when current odometer exceeds target', () {
      // 126,200 كم تجاوز بـ 1,200 كم
      final result = OilTrackingService.calculate(
        currentOdometer: 126200,
        lastOilChangeOdometer: 120000,
        intervalKm: 5000,
      );

      expect(result.consumedDistanceKm, equals(6200));
      expect(result.remainingDistanceKm, equals(0));
      expect(result.overdueDistanceKm, equals(1200));
      expect(result.consumptionPercentage, equals(100.0));
      expect(result.status, equals(OilStatus.overdue));
      expect(result.statusLabel, equals('متجاوز الموعد'));
    });

    test(
      'Inconsistent data: current odometer less than last change odometer',
      () {
        final result = OilTrackingService.calculate(
          currentOdometer: 119000,
          lastOilChangeOdometer: 120000,
          intervalKm: 5000,
        );

        expect(result.status, equals(OilStatus.insufficientData));
        expect(result.statusLabel, equals('لا توجد بيانات كافية'));
      },
    );

    test('Null or invalid inputs return insufficient data result', () {
      final result1 = OilTrackingService.calculate(
        currentOdometer: null,
        lastOilChangeOdometer: 120000,
        intervalKm: 5000,
      );
      expect(result1.status, equals(OilStatus.insufficientData));

      final result2 = OilTrackingService.calculate(
        currentOdometer: 120000,
        lastOilChangeOdometer: 120000,
        intervalKm: 0,
      );
      expect(result2.status, equals(OilStatus.insufficientData));
    });
  });
}
