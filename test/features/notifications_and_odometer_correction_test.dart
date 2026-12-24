import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:my_cars/core/constants/maintenance_categories.dart';
import 'package:my_cars/core/services/notification_service.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/models/app_notification_model.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/data/repositories/maintenance_repository.dart';
import 'package:my_cars/data/repositories/notifications_repository.dart';
import 'package:my_cars/data/repositories/odometer_repository.dart';
import 'package:my_cars/data/repositories/vehicle_repository.dart';
import 'package:my_cars/domain/services/oil_tracking_service.dart';
import 'package:my_cars/features/notifications/presentation/controllers/notifications_controller.dart';
import 'package:my_cars/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:my_cars/features/odometer/presentation/controllers/odometer_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late AppDatabase appDatabase;
  late VehicleRepository vehicleRepo;
  late OdometerRepository odometerRepo;
  late MaintenanceRepository maintenanceRepo;
  late NotificationsRepository notifRepo;
  late VehicleModel testVehicle;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ar');
  });

  setUp(() async {
    db = await AppDatabase.openInMemoryForTesting(factory: databaseFactoryFfi);
    appDatabase = AppDatabase.instance;
    vehicleRepo = VehicleRepository(appDatabase);
    odometerRepo = OdometerRepository(appDatabase);
    maintenanceRepo = MaintenanceRepository(appDatabase);
    notifRepo = NotificationsRepository(appDatabase);

    final initDate = DateTime(2026, 1, 1);
    testVehicle = VehicleModel(
      id: 'veh_notif_odo_1',
      nickname: 'لاندكروزر 2023',
      manufacturer: 'تويوتا',
      model: 'لاندكروزر',
      year: 2023,
      oilIntervalKm: 5000,
      createdAt: initDate,
      updatedAt: initDate,
    );

    await vehicleRepo.addVehicle(
      vehicle: testVehicle,
      initialOdometerKm: 340000,
      readingDate: initDate,
    );
  });

  tearDown(() async {
    await db.close();
    AppDatabase.setDatabaseForTesting(null);
  });

  group('Notifications Repository & Center', () {
    test('Inserts notifications, prevents duplicates via dedup_key, marks read, and deletes', () async {
      final n1 = AppNotificationModel(
        id: 'n1',
        dedupKey: 'oil_veh_1_340000_nearDue',
        type: AppNotificationType.oil,
        title: 'اقتراب موعد تغيير الزيت',
        body: 'تبقى 500 كم فقط',
        vehicleId: testVehicle.id,
        createdAt: DateTime(2026, 12, 18),
      );
      final n1Dup = AppNotificationModel(
        id: 'n1_dup',
        dedupKey: 'oil_veh_1_340000_nearDue',
        type: AppNotificationType.oil,
        title: 'مكرر',
        body: 'لا يجب إدراجه',
        vehicleId: testVehicle.id,
        createdAt: DateTime(2026, 12, 19),
      );
      final n2 = AppNotificationModel(
        id: 'n2',
        dedupKey: 'doc_d1_stage_7',
        type: AppNotificationType.document,
        title: 'انتهاء التأمين قريباً',
        body: 'يتبقى 7 أيام',
        vehicleId: testVehicle.id,
        entityId: 'doc_1',
        createdAt: DateTime(2026, 12, 19),
      );

      expect(await notifRepo.insertNotification(n1), isTrue);
      expect(await notifRepo.insertNotification(n1Dup), isFalse);
      expect(await notifRepo.insertNotification(n2), isTrue);

      final all = await notifRepo.getAllNotifications();
      expect(all.length, equals(2));
      expect(all.first.id, equals('n2')); // الأحدث أولاً
      expect(await notifRepo.getUnreadCount(), equals(2));

      await notifRepo.markAsRead('n2');
      expect(await notifRepo.getUnreadCount(), equals(1));

      await notifRepo.markAllAsRead();
      expect(await notifRepo.getUnreadCount(), equals(0));

      await notifRepo.deleteNotification('n1');
      expect((await notifRepo.getAllNotifications()).length, equals(1));
    });

    test(
      'Keeps future oil reminders out of the center until delivered',
      () async {
        final now = DateTime.now();
        final scheduled = AppNotificationModel(
          id: 'oil_scheduled_1',
          dedupKey: 'oil_scheduled_1',
          type: AppNotificationType.oil,
          title: 'تذكير زيت مجدول',
          body: 'تذكير الشهر الأول',
          vehicleId: testVehicle.id,
          oilCycleId: 'cycle_1',
          notificationId: 31001,
          createdAt: now,
          scheduledAt: now.add(const Duration(days: 30)),
          status: 'scheduled',
        );

        expect(await notifRepo.insertNotification(scheduled), isTrue);
        expect(await notifRepo.getAllNotifications(), isEmpty);
        expect(await notifRepo.getUnreadCount(), equals(0));

      await notifRepo.markAllAsRead();
      expect(await notifRepo.getUnreadCount(), equals(0));

        await notifRepo.markSent(scheduled.id, now);
        final visible = await notifRepo.getAllNotifications();
        expect(visible, hasLength(1));
        expect(visible.single.status, equals('sent'));
        expect(await notifRepo.getUnreadCount(), equals(1));

        await notifRepo.markAsRead(scheduled.id);
        expect(await notifRepo.getUnreadCount(), equals(0));
      },
    );

    test(
      'Migrates v9 notification rows to explicit delivery status without data loss',
      () async {
        final legacyPath =
            '${Directory.systemTemp.path}${Platform.pathSeparator}'
            'mycars_migration_${DateTime.now().microsecondsSinceEpoch}.db';
        final legacyDb = await databaseFactoryFfi.openDatabase(
          legacyPath,
          options: OpenDatabaseOptions(
            version: 9,
            onCreate: (database, _) async {
              await database.execute('''
                CREATE TABLE app_notifications (
                  id TEXT PRIMARY KEY,
                  dedup_key TEXT UNIQUE,
                  type TEXT NOT NULL,
                  title TEXT NOT NULL,
                  body TEXT NOT NULL,
                  vehicle_id TEXT,
                  entity_id TEXT,
                  target_route TEXT,
                  is_read INTEGER NOT NULL DEFAULT 0,
                  created_at TEXT NOT NULL,
                  alert_level INTEGER,
                  oil_cycle_id TEXT,
                  notification_id INTEGER,
                  scheduled_at TEXT,
                  sent_at TEXT
                );
              ''');
              await database.insert('app_notifications', {
                'id': 'legacy_sent',
                'type': 'oil',
                'title': 'مرسل',
                'body': 'سجل سابق',
                'created_at': DateTime.now().toIso8601String(),
                'notification_id': 41001,
                'sent_at': DateTime.now().toIso8601String(),
              });
              await database.insert('app_notifications', {
                'id': 'legacy_scheduled',
                'type': 'oil',
                'title': 'مجدول',
                'body': 'تذكير مستقبلي',
                'created_at': DateTime.now().toIso8601String(),
                'notification_id': 41002,
                'scheduled_at': DateTime.now()
                    .add(const Duration(days: 30))
                    .toIso8601String(),
              });
            },
          ),
        );
        addTearDown(() async {
          await legacyDb.close();
          final file = File(legacyPath);
          if (await file.exists()) await file.delete();
        });

        await AppDatabase.ensureSchemaForTesting(legacyDb);
        final rows = await legacyDb.query('app_notifications');
        expect(rows, hasLength(2));
        expect(
          rows.singleWhere((row) => row['id'] == 'legacy_sent')['status'],
          equals('sent'),
        );
        expect(
          rows.singleWhere((row) => row['id'] == 'legacy_scheduled')['status'],
          equals('scheduled'),
        );
      },
    );

    test('Mileage thresholds dispatch and enter the center once per cycle', () async {
      final dispatched = <int>[];
      final service = NotificationService(
        notificationsRepository: notifRepo,
        notificationSender: (id, title, body, details, payload) async {
          dispatched.add(id);
        },
      );
      for (final level in const [25, 50, 80, 90, 100]) {
        final sent = await service.evaluateOilMileageMilestones(
          vehicleId: testVehicle.id,
          vehicleName: testVehicle.nickname,
          cycleId: 'cycle_thresholds',
          changedAtKm: 340000,
          currentKm: 340000 + (5000 * level ~/ 100),
          intervalKm: 5000,
        );
        expect(sent, isTrue, reason: '$level% should dispatch');
      }

      final notifications = await notifRepo.getAllNotifications();
      expect(notifications, hasLength(5));
      expect(notifications.map((item) => item.alertLevel).toSet(), {
        25,
        50,
        80,
        90,
        100,
      });
      expect(notifications.every((item) => item.status == 'sent'), isTrue);
      expect(notifications.every((item) => item.vehicleId == testVehicle.id), isTrue);
      expect(dispatched, hasLength(5));

      final duplicate = await service.evaluateOilMileageMilestones(
        vehicleId: testVehicle.id,
        vehicleName: testVehicle.nickname,
        cycleId: 'cycle_thresholds',
        changedAtKm: 340000,
        currentKm: 345000,
        intervalKm: 5000,
      );
      expect(duplicate, isFalse);
      expect(dispatched, hasLength(5));
    });

    test('A direct jump to 100% dispatches only the highest level', () async {
      final dispatched = <int>[];
      final service = NotificationService(
        notificationsRepository: notifRepo,
        notificationSender: (id, title, body, details, payload) async {
          dispatched.add(id);
        },
      );

      await service.evaluateOilMileageMilestones(
        vehicleId: testVehicle.id,
        vehicleName: testVehicle.nickname,
        cycleId: 'cycle_jump',
        changedAtKm: 340000,
        currentKm: 345000,
        intervalKm: 5000,
      );

      final visible = await notifRepo.getAllNotifications();
      expect(visible, hasLength(1));
      expect(visible.single.alertLevel, equals(100));
      expect(visible.single.status, equals('sent'));
      expect(dispatched, hasLength(1));
      expect(await notifRepo.getUnreadCount(), equals(1));
    });

    test('Failed Android dispatch is not saved as sent and can be retried', () async {
      var shouldFail = true;
      final service = NotificationService(
        notificationsRepository: notifRepo,
        notificationSender: (id, title, body, details, payload) async {
          if (shouldFail) throw StateError('simulated notification failure');
        },
      );

      final failed = await service.evaluateOilMileageMilestones(
        vehicleId: testVehicle.id,
        vehicleName: testVehicle.nickname,
        cycleId: 'cycle_failure',
        changedAtKm: 340000,
        currentKm: 345000,
        intervalKm: 5000,
      );
      expect(failed, isFalse);
      expect(await notifRepo.getByDedupKey('oil_mileage_cycle_failure_100'), isNull);
      expect(await notifRepo.getAllNotifications(), isEmpty);

      shouldFail = false;
      final retried = await service.evaluateOilMileageMilestones(
        vehicleId: testVehicle.id,
        vehicleName: testVehicle.nickname,
        cycleId: 'cycle_failure',
        changedAtKm: 340000,
        currentKm: 345000,
        intervalKm: 5000,
      );
      expect(retried, isTrue);
      expect(await notifRepo.getUnreadCount(), equals(1));
    });

    test('Reconciliation detects an existing 100% reading without a new entry', () async {
      await odometerRepo.addReading(
        vehicleId: testVehicle.id,
        readingKm: 345000,
        readingDate: DateTime.now(),
      );
      final dispatched = <int>[];
      final service = NotificationService(
        notificationsRepository: notifRepo,
        notificationSender: (id, title, body, details, payload) async {
          dispatched.add(id);
        },
      );
      final container = ProviderContainer(
        overrides: [notificationServiceProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      await container.read(vehicleOilTrackingProvider(testVehicle.id).future);

      final visible = await notifRepo.getAllNotifications();
      expect(visible.where((n) => n.alertLevel == 100), hasLength(1));
      expect(visible.any((n) => n.vehicleId == testVehicle.id), isTrue);
      expect(dispatched, hasLength(visible.length));
    });

    test('Opening the notification center reconciles an existing 100% reading', () async {
      await odometerRepo.addReading(
        vehicleId: testVehicle.id,
        readingKm: 345000,
        readingDate: DateTime.now(),
      );
      final dispatched = <int>[];
      final service = NotificationService(
        notificationsRepository: notifRepo,
        notificationSender: (id, title, body, details, payload) async {
          dispatched.add(id);
        },
      );
      final container = ProviderContainer(
        overrides: [notificationServiceProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      final notifications = await container.read(appNotificationsProvider.future);

      expect(notifications.where((n) => n.alertLevel == 100), hasLength(1));
      expect(notifications.any((n) => n.vehicleId == testVehicle.id), isTrue);
      expect(dispatched, hasLength(notifications.length));
    });

    testWidgets('NotificationsScreen renders items and empty state properly', (
      tester,
    ) async {
      final sample = [
        AppNotificationModel(
          id: 'ui_n1',
          type: AppNotificationType.oil,
          title: 'تنبيه تغيير الزيت',
          body: 'تبقى 300 كم على تغيير الزيت',
          isRead: false,
          createdAt: DateTime(2026, 12, 19),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appNotificationsProvider.overrideWith((ref) async => sample),
            unreadNotificationsCountProvider.overrideWith((ref) async => 1),
          ],
          child: const MaterialApp(
            locale: Locale('ar'),
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: [Locale('ar')],
            home: NotificationsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('الإشعارات والتنبيهات'), findsOneWidget);
      expect(find.text('قراءة الكل'), findsOneWidget);
      expect(find.text('تنبيه تغيير الزيت'), findsOneWidget);
      expect(find.text('تبقى 300 كم على تغيير الزيت'), findsOneWidget);
    });
  });

  group('Odometer Correction System', () {
    test('Corrects previous reading (343060 -> 343600), keeps audit trail, updates latest & linked maintenance & oil cycle', () async {
      final serviceDate = DateTime(2026, 6, 1);

      // إضافة سجل صيانة تغيير زيت مرتبط بقراءة خاطئة 343060
      await maintenanceRepo.addMaintenanceRecord(
        MaintenanceRecordModel(
          id: 'maint_odo_sync',
          vehicleId: testVehicle.id,
          category: MaintenanceCategories.oilChange,
          title: 'تغيير زيت المحرك',
          serviceDate: serviceDate,
          odometerKm: 343060,
          partsCostMinor: 20000,
          laborCostMinor: 5000,
          totalCostMinor: 25000,
          nextOilIntervalKm: 5000,
          createdAt: serviceDate,
          updatedAt: serviceDate,
        ),
      );

      final effectiveBefore = await odometerRepo.getReadings(testVehicle.id);
      final wrongReading = effectiveBefore.firstWhere(
        (r) => r.readingKm == 343060,
      );

      // تصحيح القراءة من 343060 إلى 343600
      final res = await odometerRepo.correctReading(
        originalReadingId: wrongReading.id,
        vehicleId: testVehicle.id,
        newReadingKm: 343600,
        reason: 'تصحيح خطأ إدخال',
      );

      expect(res.success, isTrue);
      expect(res.correctedReading!.correctionOfId, equals(wrongReading.id));
      expect(res.correctedReading!.readingKm, equals(343600));

      // التحقق من بقاء السجل الأصلي للمراجعة
      final allRaw = await odometerRepo.getAllReadingsIncludingSuperseded(
        testVehicle.id,
      );
      expect(allRaw.any((r) => r.id == wrongReading.id), isTrue);
      expect(allRaw.any((r) => r.correctionOfId == wrongReading.id), isTrue);

      // التحقق من اعتماد القراءة المصححة وحدها في القراءات الفعالة
      final effectiveAfter = await odometerRepo.getReadings(testVehicle.id);
      expect(effectiveAfter.any((r) => r.readingKm == 343060), isFalse);
      expect(effectiveAfter.any((r) => r.readingKm == 343600), isTrue);

      final latest = await odometerRepo.getLatestReading(testVehicle.id);
      expect(latest!.readingKm, equals(343600));

      // التحقق من مزامنة سجل الصيانة المرتبط
      final syncedMaint = await maintenanceRepo.getMaintenanceRecordById(
        'maint_odo_sync',
      );
      expect(syncedMaint!.odometerKm, equals(343600));

      // التحقق من إعادة حساب دورة الزيت
      final oilInfo = await odometerRepo.getLastOilChangeInfo(testVehicle.id);
      expect(oilInfo!.odometerKm, equals(343600));
      final oilResult = OilTrackingService.calculate(
        currentOdometer: latest.readingKm,
        lastOilChangeOdometer: oilInfo.odometerKm,
        intervalKm: testVehicle.oilIntervalKm,
      );
      expect(oilResult.consumedDistanceKm, equals(0));
      expect(oilResult.remainingDistanceKm, equals(5000));
    });

    test('Rejects negative and chronologically inconsistent corrections unless allowOutOfOrder is true', () async {
      await odometerRepo.addReading(
        vehicleId: testVehicle.id,
        readingKm: 343060,
        readingDate: DateTime(2026, 6, 1),
      );
      await odometerRepo.addReading(
        vehicleId: testVehicle.id,
        readingKm: 344000,
        readingDate: DateTime(2026, 7, 1),
      );

      final readings = await odometerRepo.getReadings(testVehicle.id);
      final target = readings.firstWhere((r) => r.readingKm == 343060);

      // رفض قيمة سالبة
      final negRes = await odometerRepo.correctReading(
        originalReadingId: target.id,
        vehicleId: testVehicle.id,
        newReadingKm: -50,
      );
      expect(negRes.success, isFalse);

      // رفض قيمة أكبر من القراءة اللاحقة (344000)
      final invalidOrderRes = await odometerRepo.correctReading(
        originalReadingId: target.id,
        vehicleId: testVehicle.id,
        newReadingKm: 345000,
      );
      expect(invalidOrderRes.success, isFalse);
      expect(invalidOrderRes.errorMessage, isNotNull);

      // قبولها فقط عند تفعيل allowOutOfOrder
      final overrideRes = await odometerRepo.correctReading(
        originalReadingId: target.id,
        vehicleId: testVehicle.id,
        newReadingKm: 345000,
        allowOutOfOrder: true,
      );
      expect(overrideRes.success, isTrue);
    });
  });
}
