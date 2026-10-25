import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/data/repositories/maintenance_repository.dart';
import 'package:my_cars/data/repositories/odometer_repository.dart';
import 'package:my_cars/data/repositories/vehicle_repository.dart';
import 'package:my_cars/domain/services/oil_tracking_service.dart';

void main() {
  late Database db;
  late AppDatabase appDatabase;
  late VehicleRepository vehicleRepo;
  late OdometerRepository odometerRepo;
  late MaintenanceRepository maintenanceRepo;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    db = await AppDatabase.openInMemoryForTesting(factory: databaseFactoryFfi);
    appDatabase = AppDatabase.instance;
    vehicleRepo = VehicleRepository(appDatabase);
    odometerRepo = OdometerRepository(appDatabase);
    maintenanceRepo = MaintenanceRepository(appDatabase);
  });

  tearDown(() async {
    await db.close();
    AppDatabase.setDatabaseForTesting(null);
  });

  group('Phase 2 Integration Tests: Odometer Single Source of Truth & Oil Tracking', () {
    test(
      'Scenario 1: Adding maintenance with higher odometer automatically updates odometer_readings table',
      () async {
        // 1. تسجيل سيارة جديدة بقراءة عداد أولية 30,000 كم
        final initialDate = DateTime(2026, 1, 1);
        final vehicle = VehicleModel(
          id: 'veh_sync_1',
          nickname: 'هايلوكس 2022',
          oilIntervalKm: 5000,
          createdAt: initialDate,
          updatedAt: initialDate,
        );

        await vehicleRepo.addVehicle(
          vehicle: vehicle,
          initialOdometerKm: 30000,
          readingDate: initialDate,
        );

        // التحقق من قراءة العداد الأولية في odometer_readings
        var latestReading = await odometerRepo.getLatestReading(vehicle.id);
        expect(latestReading, isNotNull);
        expect(latestReading!.readingKm, equals(30000));

        // 2. إضافة سجل صيانة بقراءة عداد أعلى (35,000 كم)
        final maintenanceDate = DateTime(2026, 4, 15);
        final maintenance = MaintenanceRecordModel(
          id: 'maint_sync_1',
          vehicleId: vehicle.id,
          category: 'oil_change',
          title: 'تغيير زيت المحرك 10,000 كم',
          serviceDate: maintenanceDate,
          odometerKm: 35000,
          partsCostMinor: 25000,
          laborCostMinor: 5000,
          totalCostMinor: 30000,
          nextOilIntervalKm: 5000,
          createdAt: maintenanceDate,
          updatedAt: maintenanceDate,
        );

        await maintenanceRepo.addMaintenanceRecord(maintenance);

        // 3. التحقق من إدراج سجل جديد تلقائياً في odometer_readings بنفس القراءة وتاريخ الصيانة
        latestReading = await odometerRepo.getLatestReading(vehicle.id);
        expect(latestReading, isNotNull);
        expect(latestReading!.readingKm, equals(35000));
        expect(latestReading.notes, equals('تحديث تلقائي من سجل صيانة'));
        expect(latestReading.readingDate.year, equals(2026));
        expect(latestReading.readingDate.month, equals(4));
        expect(latestReading.readingDate.day, equals(15));

        // التحقق من أن عدد قراءات العداد أصبح 2
        final allReadings = await odometerRepo.getReadings(vehicle.id);
        expect(allReadings.length, equals(2));
      },
    );

    test(
      'Scenario 2 (Real Customer Data): Adding a historical maintenance invoice retroactively does not degrade current odometer or oil tracking',
      () async {
        // 1. إنشاء السيارة
        final vehicle = VehicleModel(
          id: 'veh_client_case',
          nickname: 'كامري 2021',
          oilIntervalKm: 5000,
          createdAt: DateTime(2025, 1, 1),
          updatedAt: DateTime(2025, 1, 1),
        );

        await vehicleRepo.addVehicle(
          vehicle: vehicle,
          initialOdometerKm: 30000,
          readingDate: DateTime(2025, 1, 1),
        );

        // 2. تسجيل عملية تغيير زيت حديثة بتاريخ 2026-10-04 وعداد 36,552 كم
        final recentOilChange = MaintenanceRecordModel(
          id: 'maint_recent_oil',
          vehicleId: vehicle.id,
          category: 'تغيير زيت المحرك',
          title: 'تغيير زيت وفلتر أصلي بترومين',
          serviceDate: DateTime(2026, 10, 4),
          odometerKm: 36552,
          partsCostMinor: 20000,
          laborCostMinor: 5000,
          totalCostMinor: 25000,
          nextOilIntervalKm: 5000,
          createdAt: DateTime(2026, 10, 4),
          updatedAt: DateTime(2026, 10, 4),
        );

        await maintenanceRepo.addMaintenanceRecord(recentOilChange);

        // التحقق من أن العداد الحالي أصبح 36,552 كم
        var currentOdo = await odometerRepo.getLatestReading(vehicle.id);
        expect(currentOdo!.readingKm, equals(36552));

        // 3. قيام المستخدم لاحقاً بإضافة فاتورة صيانة قديمة بأثر رجعي:
        // تاريخ 2025-06-20 وعداد 20,000 كم (أقل من العداد الحالي)
        final oldHistoricalInvoice = MaintenanceRecordModel(
          id: 'maint_old_invoice',
          vehicleId: vehicle.id,
          category: 'oil_change',
          title: 'فاتورة قديمة موثقة من الورشة',
          serviceDate: DateTime(2025, 6, 20),
          odometerKm: 20000,
          partsCostMinor: 15000,
          laborCostMinor: 3000,
          totalCostMinor: 18000,
          nextOilIntervalKm: 5000,
          createdAt: DateTime(2026, 10, 22), // تاريخ الإدخال اليوم
          updatedAt: DateTime(2026, 10, 22),
        );

        await maintenanceRepo.addMaintenanceRecord(oldHistoricalInvoice);

        // 4. التحقق الحاسم:
        // أ) سجل الصيانة التاريخي تم حفظه بنجاح
        final records = await maintenanceRepo.getMaintenanceRecords(vehicle.id);
        expect(records.any((r) => r.id == 'maint_old_invoice'), isTrue);

        // ب) لم يتم خفض العداد الحالي وظل 36,552 كم
        currentOdo = await odometerRepo.getLatestReading(vehicle.id);
        expect(currentOdo!.readingKm, equals(36552));

        // ج) آخر عملية تغيير زيت معتمدة هي 2026-10-04 بقراءة 36,552 كم
        final lastOilInfo = await odometerRepo.getLastOilChangeInfo(vehicle.id);
        expect(lastOilInfo, isNotNull);
        expect(lastOilInfo!.odometerKm, equals(36552));
        expect(lastOilInfo.date.year, equals(2026));
        expect(lastOilInfo.date.month, equals(10));
        expect(lastOilInfo.date.day, equals(4));

        // د) حساب تتبع الزيت سليم ومستند للصيانة الأحدث
        final trackingResult = OilTrackingService.calculate(
          currentOdometer: currentOdo.readingKm,
          lastOilChangeOdometer: lastOilInfo.odometerKm,
          lastOilChangeDate: lastOilInfo.date,
          intervalKm: vehicle.oilIntervalKm,
          currentDate: DateTime(2026, 10, 22),
        );

        expect(trackingResult.consumedDistanceKm, equals(0));
        expect(trackingResult.remainingDistanceKm, equals(5000));
        expect(trackingResult.status, equals(OilStatus.good));
        expect(trackingResult.daysElapsed, equals(18)); // 2026-10-22 - 2026-10-04 = 18 يوم
      },
    );

    test('Scenario 3: Time-based tracking calculates daysElapsed, estimatedNextDate, and remaining days correctly', () {
      final changeDate = DateTime(2026, 4, 1);
      final currentDate = DateTime(2026, 6, 10);

      final result = OilTrackingService.calculate(
        currentOdometer: 52000,
        lastOilChangeOdometer: 50000,
        lastOilChangeDate: changeDate,
        intervalKm: 5000,
        currentDate: currentDate,
      );

      // 1. الأيام المنقضية (70 يوماً من 1 أبريل إلى 10 يونيو)
      expect(result.daysElapsed, equals(70));
      expect(result.daysSinceLastChange, equals(70));

      // 2. الموعد التقديري القادم (بعد 180 يوماً / 6 أشهر)
      expect(result.estimatedNextDate, equals(changeDate.add(const Duration(days: 180))));

      // 3. الأيام المتبقية حتى التاريخ التقديري القادم
      expect(result.daysRemainingTime, equals(110)); // 180 - 70 = 110
    });

    test('Scenario 4: OilTrackingService.findLatestOilChange selects highest odometer and latest service date', () {
      final records = [
        MaintenanceRecordModel(
          id: 'rec_old',
          vehicleId: 'veh_test',
          category: 'oil_change',
          title: 'فاتورة سابقة',
          serviceDate: DateTime(2025, 5, 10),
          odometerKm: 25000,
          partsCostMinor: 10000,
          laborCostMinor: 2000,
          totalCostMinor: 12000,
          createdAt: DateTime(2026, 10, 20),
          updatedAt: DateTime(2026, 10, 20),
        ),
        MaintenanceRecordModel(
          id: 'rec_latest',
          vehicleId: 'veh_test',
          category: 'تغيير زيت المحرك',
          title: 'صيانة حديثة',
          serviceDate: DateTime(2026, 10, 4),
          odometerKm: 36552,
          partsCostMinor: 20000,
          laborCostMinor: 5000,
          totalCostMinor: 25000,
          createdAt: DateTime(2026, 10, 4),
          updatedAt: DateTime(2026, 10, 4),
        ),
      ];

      final latest = OilTrackingService.findLatestOilChange(records);
      expect(latest, isNotNull);
      expect(latest!.id, equals('rec_latest'));
      expect(latest.odometerKm, equals(36552));
    });
  });
}
