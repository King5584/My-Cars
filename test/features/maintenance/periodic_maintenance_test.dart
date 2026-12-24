import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:my_cars/core/constants/database_constants.dart';
import 'package:my_cars/core/constants/maintenance_categories.dart';
import 'package:my_cars/core/services/notification_service.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/models/maintenance_item_model.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/data/repositories/maintenance_repository.dart';
import 'package:my_cars/data/repositories/notifications_repository.dart';
import 'package:my_cars/data/repositories/odometer_repository.dart';
import 'package:my_cars/data/repositories/periodic_maintenance_repository.dart';
import 'package:my_cars/data/repositories/settings_repository.dart';
import 'package:my_cars/data/repositories/vehicle_repository.dart';
import 'package:my_cars/domain/services/periodic_maintenance_service.dart';
import 'package:my_cars/features/maintenance/domain/models/periodic_maintenance_models.dart';
import 'package:my_cars/features/maintenance/presentation/widgets/periodic_maintenance_card.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('PeriodicMaintenanceService Unit Tests', () {
    final now = DateTime(2026, 6, 15);

    VehicleMaintenanceConfigModel brakeConfig({int km = 10000}) =>
        VehicleMaintenanceConfigModel(
          id: 'vmc_v1_brake',
          vehicleId: 'v1',
          typeCode: PeriodicMaintenanceCatalog.brakeInspection,
          nameAr: 'فحص منظومة الفرامل والأقمشة',
          dueType: MaintenanceDueType.mileage,
          intervalKm: km,
          linkedCategory: MaintenanceCategories.brakes,
          updatedAt: now,
        );

    test('calculates mileage due, remaining, progress clamped 0..100, and overdue text without negative remaining', () {
      final cfg = brakeConfig(km: 10000);
      final exec = PeriodicMaintenanceExecution(
        recordId: 'r1',
        date: DateTime(2026, 1, 1),
        odometerKm: 50000,
      );

      final at55k = PeriodicMaintenanceService.evaluate(
        config: cfg,
        currentOdometerKm: 55000,
        lastExecution: exec,
        now: now,
      );
      expect(at55k.nextDueKm, 60000);
      expect(at55k.remainingKm, 5000);
      expect(at55k.progressPercentInt, 50);
      expect(at55k.status, PeriodicMaintenanceStatus.upcoming);

      final at60k = PeriodicMaintenanceService.evaluate(
        config: cfg,
        currentOdometerKm: 60000,
        lastExecution: exec,
        now: now,
      );
      expect(at60k.remainingKm, 0);
      expect(at60k.progressPercentInt, 100);
      expect(at60k.status, PeriodicMaintenanceStatus.due);

      final at62500 = PeriodicMaintenanceService.evaluate(
        config: cfg,
        currentOdometerKm: 62500,
        lastExecution: exec,
        now: now,
      );
      expect(at62500.remainingKm, 0);
      expect(at62500.overdueKm, 2500);
      expect(at62500.visualProgress, 1.0);
      expect(at62500.status, PeriodicMaintenanceStatus.overdue);
    });

    test('handles calendar month addition on month-end and leap years accurately', () {
      expect(
        PeriodicMaintenanceService.addCalendarMonths(DateTime(2025, 1, 31), 1),
        DateTime(2025, 2, 28),
      );
      expect(
        PeriodicMaintenanceService.addCalendarMonths(DateTime(2024, 1, 31), 1),
        DateTime(2024, 2, 29),
      );
    });

    test('whicheverFirst picks the earlier due condition and reports dueReason', () {
      final cfg = VehicleMaintenanceConfigModel(
        id: 'vmc_v1_battery',
        vehicleId: 'v1',
        typeCode: PeriodicMaintenanceCatalog.batteryInspection,
        nameAr: 'فحص البطارية ونظام الشحن',
        dueType: MaintenanceDueType.whicheverFirst,
        intervalKm: 10000,
        intervalMonths: 6,
        linkedCategory: MaintenanceCategories.battery,
        updatedAt: now,
      );

      final exec = PeriodicMaintenanceExecution(
        recordId: 'r_bat',
        date: DateTime(2026, 1, 1),
        odometerKm: 20000,
      );

      // لم يمشِ سوى 1000 كم، لكن مر 6 أشهر كاملة => مستحقة بالوقت
      final evalByTime = PeriodicMaintenanceService.evaluate(
        config: cfg,
        currentOdometerKm: 21000,
        lastExecution: exec,
        now: DateTime(2026, 7, 1),
      );
      expect(evalByTime.status, PeriodicMaintenanceStatus.due);
      expect(evalByTime.dueReason, 'الوقت');
    });

    test('returns noHistory when no execution exists without inventing overdue state', () {
      final eval = PeriodicMaintenanceService.evaluate(
        config: brakeConfig(),
        currentOdometerKm: 80000,
        lastExecution: null,
        now: now,
      );
      expect(eval.status, PeriodicMaintenanceStatus.noHistory);
      expect(eval.visualProgress, 0.0);
      expect(eval.hasHistory, isFalse);
    });

    test('multi-item invoice updates multiple independent cycles and prevents false positives', () {
      final invoice = MaintenanceRecordModel(
        id: 'visit_1',
        vehicleId: 'v1',
        category: MaintenanceCategories.oilChange,
        title: 'تغيير زيت المحرك',
        serviceDate: DateTime(2026, 5, 1),
        odometerKm: 60000,
        totalCostMinor: 30000,
        items: [
          MaintenanceItemModel(
            id: 'i1',
            maintenanceRecordId: 'visit_1',
            category: MaintenanceCategories.brakes,
            title: 'فحص منظومة الفرامل والأقمشة',
            totalCostMinor: 0,
            extraData: jsonEncode({
              'periodic_type_code': PeriodicMaintenanceCatalog.brakeInspection,
            }),
            createdAt: now,
            updatedAt: now,
          ),
          MaintenanceItemModel(
            id: 'i2',
            maintenanceRecordId: 'visit_1',
            category: MaintenanceCategories.tires,
            title: 'تدوير الإطارات',
            totalCostMinor: 0,
            extraData: jsonEncode({
              'periodic_type_code': PeriodicMaintenanceCatalog.tireRotation,
            }),
            createdAt: now,
            updatedAt: now,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      final bumperRepair = MaintenanceRecordModel(
        id: 'visit_bumper',
        vehicleId: 'v1',
        category: MaintenanceCategories.other,
        title: 'إصلاح الصدام الأمامي',
        serviceDate: DateTime(2026, 6, 1),
        odometerKm: 62000,
        totalCostMinor: 50000,
        createdAt: now,
        updatedAt: now,
      );

      // سجل قديم أُدخل لاحقاً لا يجب أن يستبدل التنفيذ الأحدث
      final olderBrake = MaintenanceRecordModel(
        id: 'visit_old',
        vehicleId: 'v1',
        category: MaintenanceCategories.brakes,
        title: 'صيانة الفرامل',
        periodicTypeCode: PeriodicMaintenanceCatalog.brakeInspection,
        serviceDate: DateTime(2026, 1, 1),
        odometerKm: 50000,
        totalCostMinor: 10000,
        createdAt: now,
        updatedAt: now,
      );

      final records = [bumperRepair, olderBrake, invoice];

      final latestBrake = PeriodicMaintenanceService.findLatestExecution(
        typeCode: PeriodicMaintenanceCatalog.brakeInspection,
        records: records,
      );
      expect(latestBrake?.recordId, 'visit_1');
      expect(latestBrake?.odometerKm, 60000);

      final latestTires = PeriodicMaintenanceService.findLatestExecution(
        typeCode: PeriodicMaintenanceCatalog.tireRotation,
        records: records,
      );
      expect(latestTires?.recordId, 'visit_1');

      // إصلاح الصدام لم يمس دورة التبريد أو البطارية
      final latestBattery = PeriodicMaintenanceService.findLatestExecution(
        typeCode: PeriodicMaintenanceCatalog.batteryInspection,
        records: records,
      );
      expect(latestBattery, isNull);
    });
  });

  group('End-to-End Integration, DB Persistence, Multi-Vehicle & Notifications', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AppDatabase.openInMemoryForTesting(factory: databaseFactoryFfi);
    });

    tearDown(() async {
      await AppDatabase.instance.close();
      AppDatabase.setDatabaseForTesting(null);
    });

    test(
      'full brake lifecycle scenario: 60k due -> execute at 60k -> 70k due (0% good) -> odo 65k (50% upcoming) + oil untouched + multi-vehicle isolation',
      () async {
        final vehicleRepo = VehicleRepository(AppDatabase.instance);
        final odoRepo = OdometerRepository(AppDatabase.instance);
        final maintRepo = MaintenanceRepository(AppDatabase.instance);
        final periodicRepo = PeriodicMaintenanceRepository(AppDatabase.instance);
        final now = DateTime(2026, 6, 1);

        final v1 = VehicleModel(
          id: 'veh_1',
          nickname: 'كامري 1',
          oilIntervalKm: 5000,
          createdAt: now,
          updatedAt: now,
        );
        final v2 = VehicleModel(
          id: 'veh_2',
          nickname: 'كورولا 2',
          oilIntervalKm: 5000,
          createdAt: now,
          updatedAt: now,
        );
        await vehicleRepo.addVehicle(vehicle: v1, initialOdometerKm: 50000);
        await vehicleRepo.addVehicle(vehicle: v2, initialOdometerKm: 30000);

        // سجل فرامل سابق عند 50,000 + سجل زيت عند 58,000
        await maintRepo.addMaintenanceRecord(
          MaintenanceRecordModel(
            id: 'm_brake_50k',
            vehicleId: v1.id,
            category: MaintenanceCategories.brakes,
            title: 'فحص منظومة الفرامل والأقمشة',
            periodicTypeCode: PeriodicMaintenanceCatalog.brakeInspection,
            serviceDate: DateTime(2026, 2, 1),
            odometerKm: 50000,
            totalCostMinor: 10000,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await maintRepo.addMaintenanceRecord(
          MaintenanceRecordModel(
            id: 'm_oil_58k',
            vehicleId: v1.id,
            category: MaintenanceCategories.oilChange,
            title: 'تغيير زيت المحرك',
            serviceDate: DateTime(2026, 5, 1),
            odometerKm: 58000,
            totalCostMinor: 25000,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await odoRepo.addReading(
          vehicleId: v1.id,
          readingKm: 60000,
          readingDate: now,
        );

        final configsV1 = await periodicRepo.getConfigsForVehicle(v1.id);
        final brakeCfg = configsV1.firstWhere(
          (c) => c.typeCode == PeriodicMaintenanceCatalog.brakeInspection,
        );

        // 1. قبل التنفيذ عند 60,000 كم
        var records = await maintRepo.getMaintenanceRecords(v1.id);
        var eval = PeriodicMaintenanceService.evaluate(
          config: brakeCfg,
          currentOdometerKm: 60000,
          lastExecution: PeriodicMaintenanceService.findLatestExecution(
            typeCode: brakeCfg.typeCode,
            records: records,
          ),
          now: now,
        );
        expect(eval.nextDueKm, 60000);
        expect(eval.remainingKm, 0);
        expect(eval.progressPercentInt, 100);
        expect(eval.status, PeriodicMaintenanceStatus.due);

        // 2. تسجيل تنفيذ الفرامل عند 60,000 كم
        await maintRepo.addMaintenanceRecord(
          MaintenanceRecordModel(
            id: 'm_brake_60k',
            vehicleId: v1.id,
            category: MaintenanceCategories.brakes,
            title: 'فحص منظومة الفرامل والأقمشة',
            periodicTypeCode: PeriodicMaintenanceCatalog.brakeInspection,
            serviceDate: DateTime(2026, 6, 1),
            odometerKm: 60000,
            totalCostMinor: 15000,
            createdAt: now,
            updatedAt: now,
          ),
        );

        records = await maintRepo.getMaintenanceRecords(v1.id);
        eval = PeriodicMaintenanceService.evaluate(
          config: brakeCfg,
          currentOdometerKm: 60000,
          lastExecution: PeriodicMaintenanceService.findLatestExecution(
            typeCode: brakeCfg.typeCode,
            records: records,
          ),
          now: now,
        );
        expect(eval.lastExecution?.recordId, 'm_brake_60k');
        expect(eval.nextDueKm, 70000);
        expect(eval.remainingKm, 10000);
        expect(eval.progressPercentInt, 0);
        expect(eval.status, PeriodicMaintenanceStatus.good);

        // التأكد أن دورة الزيت بقيت عند 58,000 ولم تتأثر
        final oilInfo = await odoRepo.getLastOilChangeInfo(v1.id);
        expect(oilInfo?.odometerKm, 58000);

        // 3. تحديث العداد إلى 65,000 كم => المتبقي 5,000 كم والنسبة 50%
        await odoRepo.addReading(
          vehicleId: v1.id,
          readingKm: 65000,
          readingDate: DateTime(2026, 6, 10),
        );
        final latestOdo = await odoRepo.getLatestReading(v1.id);
        eval = PeriodicMaintenanceService.evaluate(
          config: brakeCfg,
          currentOdometerKm: latestOdo?.readingKm,
          lastExecution: PeriodicMaintenanceService.findLatestExecution(
            typeCode: brakeCfg.typeCode,
            records: records,
          ),
          now: DateTime(2026, 6, 10),
        );
        expect(eval.remainingKm, 5000);
        expect(eval.progressPercentInt, 50);
        expect(eval.status, PeriodicMaintenanceStatus.upcoming);

        // 4. حذف سجل الفرامل الأخير (m_brake_60k) يعيد الدورة للسجل الأقدم (m_brake_50k)
        await maintRepo.deleteMaintenanceRecord('m_brake_60k');
        records = await maintRepo.getMaintenanceRecords(v1.id);
        final afterDelete = PeriodicMaintenanceService.findLatestExecution(
          typeCode: brakeCfg.typeCode,
          records: records,
        );
        expect(afterDelete?.recordId, 'm_brake_50k');

        // 5. استقلالية الإعدادات بين السيارتين
        await periodicRepo.upsertConfig(brakeCfg.copyWith(intervalKm: 15000));
        final configsV2 = await periodicRepo.getConfigsForVehicle(v2.id);
        final brakeCfgV2 = configsV2.firstWhere(
          (c) => c.typeCode == PeriodicMaintenanceCatalog.brakeInspection,
        );
        expect(brakeCfgV2.intervalKm, 10000);

        // 6. اختبار الإشعارات: أعلى مرحلة فقط (100) + منع التكرار + احترام Tombstone
        final notifRepo = NotificationsRepository(AppDatabase.instance);
        final settingsRepo = SettingsRepository(AppDatabase.instance);
        final sentTitles = <String>[];
        final notifService = NotificationService(
          settingsRepository: settingsRepo,
          notificationsRepository: notifRepo,
          notificationSender: (id, title, body, details, payload) async {
            sentTitles.add(title);
          },
          systemPermissionChecker: () async => true,
        );

        final overdueEval = PeriodicMaintenanceService.evaluate(
          config: brakeCfg,
          currentOdometerKm: 65000,
          lastExecution: afterDelete,
          now: DateTime(2026, 6, 10),
        );
        final sent1 = await notifService.evaluatePeriodicMaintenanceNotifications(
          vehicleId: v1.id,
          vehicleName: v1.nickname,
          evaluations: [overdueEval],
        );
        expect(sent1, isTrue);
        expect(sentTitles.length, 1);

        // إعادة التقييم لا تكرر الإشعار
        final sent2 = await notifService.evaluatePeriodicMaintenanceNotifications(
          vehicleId: v1.id,
          vehicleName: v1.nickname,
          evaluations: [overdueEval],
        );
        expect(sent2, isFalse);

        // حذف الإشعار (Tombstone) يمنع عودته عند إعادة التقييم
        final allNotifs = await notifRepo.getAllNotifications();
        await notifRepo.deleteNotification(allNotifs.first.id);
        final sent3 = await notifService.evaluatePeriodicMaintenanceNotifications(
          vehicleId: v1.id,
          vehicleName: v1.nickname,
          evaluations: [overdueEval],
        );
        expect(sent3, isFalse);

        // تعطيل المفتاح العام يمنع الإرسال
        await settingsRepo.setSetting(
          DatabaseConstants.settingNotificationsEnabled,
          'false',
        );
        final sent4 = await notifService.evaluatePeriodicMaintenanceNotifications(
          vehicleId: v2.id,
          vehicleName: v2.nickname,
          evaluations: [overdueEval],
        );
        expect(sent4, isFalse);
      },
    );
  });

  group('PeriodicMaintenanceCard Widget Tests', () {
    testWidgets('renders due state, progress, and RTL button without overflow', (
      tester,
    ) async {
      final now = DateTime(2026, 6, 1);
      final vehicle = VehicleModel(
        id: 'v_w1',
        nickname: 'كامري',
        oilIntervalKm: 5000,
        createdAt: now,
        updatedAt: now,
      );
      final cfg = VehicleMaintenanceConfigModel(
        id: 'vmc_w1',
        vehicleId: vehicle.id,
        typeCode: PeriodicMaintenanceCatalog.brakeInspection,
        nameAr: 'فحص منظومة الفرامل والأقمشة',
        descriptionAr: 'فحص الفحمات والهوبات',
        iconKey: 'brakes',
        dueType: MaintenanceDueType.mileage,
        intervalKm: 10000,
        linkedCategory: MaintenanceCategories.brakes,
        updatedAt: now,
      );
      final eval = PeriodicMaintenanceService.evaluate(
        config: cfg,
        currentOdometerKm: 60000,
        lastExecution: PeriodicMaintenanceExecution(
          recordId: 'r_w1',
          date: DateTime(2026, 1, 1),
          odometerKm: 50000,
        ),
        now: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: PeriodicMaintenanceCard(
                  evaluation: eval,
                  vehicle: vehicle,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('فحص منظومة الفرامل والأقمشة'), findsOneWidget);
      expect(find.text('حان موعد الصيانة'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('تسجيل التنفيذ'), findsOneWidget);
    });
  });
}
