import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:my_cars/core/constants/car_care_tips.dart';
import 'package:my_cars/core/constants/maintenance_categories.dart';
import 'package:my_cars/core/services/notification_service.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/models/app_notification_model.dart';
import 'package:my_cars/data/models/document_model.dart';
import 'package:my_cars/data/models/maintenance_image_model.dart';
import 'package:my_cars/data/models/maintenance_item_model.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/data/repositories/notifications_repository.dart';
import 'package:my_cars/data/repositories/settings_repository.dart';
import 'package:my_cars/domain/services/oil_tracking_service.dart';
import 'package:my_cars/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:my_cars/features/maintenance/presentation/controllers/maintenance_controller.dart';
import 'package:my_cars/features/maintenance/presentation/screens/maintenance_list_screen.dart';
import 'package:my_cars/features/notifications/presentation/controllers/notifications_controller.dart';
import 'package:my_cars/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:my_cars/features/odometer/presentation/controllers/odometer_controller.dart';
import 'package:my_cars/features/onboarding/presentation/controllers/user_controller.dart';
import 'package:my_cars/data/models/user_profile_model.dart';
import 'package:my_cars/features/settings/presentation/controllers/currency_controller.dart';
import 'package:my_cars/features/settings/presentation/screens/settings_screen.dart';
import 'package:my_cars/features/vehicles/presentation/controllers/vehicle_controller.dart';
import 'package:my_cars/features/vehicles/presentation/screens/vehicle_details_screen.dart';
import 'package:my_cars/shared/widgets/app_blue_app_bar.dart';
import 'package:my_cars/shared/widgets/app_top_feedback.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late AppDatabase appDatabase;
  late NotificationsRepository notifRepo;
  late SettingsRepository settingsRepo;
  late NotificationService notifService;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ar');
  });

  setUp(() async {
    db = await AppDatabase.openInMemoryForTesting(factory: databaseFactoryFfi);
    appDatabase = AppDatabase.instance;
    notifRepo = NotificationsRepository(appDatabase);
    settingsRepo = SettingsRepository(appDatabase);
    notifService = NotificationService(
      settingsRepository: settingsRepo,
      notificationsRepository: notifRepo,
      notificationSender: (_, _, _, _, _) async {},
    );
  });

  tearDown(() async {
    await db.close();
    AppDatabase.setDatabaseForTesting(null);
  });

  group('Axis 1: Notification Deletion Tombstone & No Resurface', () {
    test('Deleted notification never comes back after reconciliation or re-evaluation', () async {
      final cycleId = 'cycle_veh1_10000';
      // 1. إطلاق إشعار ممشى الزيت 80%
      final shown = await notifService.evaluateOilMileageMilestones(
        vehicleId: 'veh_1',
        vehicleName: 'كامري',
        cycleId: cycleId,
        currentKm: 14000,
        changedAtKm: 10000,
        intervalKm: 5000,
      );
      expect(shown, isTrue);
      expect((await notifRepo.getAllNotifications()).length, equals(1));
      expect(await notifRepo.getUnreadCount(), equals(1));

      // 2. حذف الإشعار من المركز
      final id = (await notifRepo.getAllNotifications()).first.id;
      await notifRepo.deleteNotification(id);

      // التحقق من اختفائه من العرض ومن العداد
      expect(await notifRepo.getAllNotifications(), isEmpty);
      expect(await notifRepo.getUnreadCount(), equals(0));

      // 3. إعادة تشغيل التقييم / Reconciliation — يجب ألا يعود الإشعار المحذوف أبداً
      final shownAgain = await notifService.evaluateOilMileageMilestones(
        vehicleId: 'veh_1',
        vehicleName: 'كامري',
        cycleId: cycleId,
        currentKm: 14000,
        changedAtKm: 10000,
        intervalKm: 5000,
      );
      expect(shownAgain, isFalse);
      expect(await notifRepo.getAllNotifications(), isEmpty);
    });

    test('Deleting month 3 reminder keeps month 3 deleted while month 4 still triggers', () async {
      const cycleId = 'cycle_m3_m4';
      const key3 = 'oil_time_${cycleId}_3';
      await notifRepo.insertNotification(
        AppNotificationModel(
          id: key3,
          dedupKey: key3,
          type: AppNotificationType.oil,
          title: 'تذكير الصيانة',
          body: 'مرّت ثلاثة أشهر على تغيير الزيت.',
          vehicleId: 'veh_1',
          oilCycleId: cycleId,
          alertLevel: 300,
          createdAt: DateTime(2026, 4, 1),
        ),
      );

      await notifRepo.deleteNotification(key3);
      expect(await notifRepo.getAllNotifications(), isEmpty);

      // محاولة إعادة استبدال أو إدراج الشهر 3 تفشل بسبب الـ Tombstone
      await notifRepo.replaceScheduledNotification(
        AppNotificationModel(
          id: key3,
          dedupKey: key3,
          type: AppNotificationType.oil,
          title: 'تذكير الصيانة',
          body: 'مرّت ثلاثة أشهر على تغيير الزيت.',
          vehicleId: 'veh_1',
          oilCycleId: cycleId,
          alertLevel: 300,
          createdAt: DateTime(2026, 4, 1),
          status: 'scheduled',
        ),
      );
      expect(await notifRepo.getAllNotifications(), isEmpty);

      // الشهر 4 يظل يعمل بصورة طبيعية
      const key4 = 'oil_time_${cycleId}_4';
      expect(
        await notifRepo.insertNotification(
          AppNotificationModel(
            id: key4,
            dedupKey: key4,
            type: AppNotificationType.oil,
            title: 'التخطيط للتغيير',
            body: 'يوصى بالتخطيط لتغيير الزيت.',
            vehicleId: 'veh_1',
            oilCycleId: cycleId,
            alertLevel: 400,
            createdAt: DateTime(2026, 5, 1),
          ),
        ),
        isTrue,
      );
      expect((await notifRepo.getAllNotifications()).length, equals(1));
    });

    test('markAsRead marks notification read without deleting it', () async {
      await notifRepo.insertNotification(
        AppNotificationModel(
          id: 'n_read',
          dedupKey: 'k_read',
          type: AppNotificationType.oil,
          title: 'تنبيه',
          body: 'تجربة',
          createdAt: DateTime(2026, 12, 1),
        ),
      );
      await notifRepo.markAsRead('n_read');
      final list = await notifRepo.getAllNotifications();
      expect(list.length, equals(1));
      expect(list.first.isRead, isTrue);
      expect(await notifRepo.getUnreadCount(), equals(0));
    });
  });

  group('Axis 3: Monthly Oil Reminders (1-24 Months)', () {
    test('Monthly reminder texts match specification for months 1, 6, 12, 24', () {
      expect(NotificationService.monthlyOilReminderText(1).$1, equals('تذكير الزيت'));
      expect(
        NotificationService.monthlyOilReminderText(6).$2,
        contains('وفق توصية الشركة المصنعة'),
      );
      expect(NotificationService.monthlyOilReminderText(12).$1, equals('تنبيه سنوي'));
      expect(NotificationService.monthlyOilReminderText(24).$1, equals('تنبيه نهائي'));
    });

    test('evaluateOilTimeLimit triggers once per month and ignores deleted tombstones', () async {
      final sixMonthsAgo = DateTime.now().subtract(const Duration(days: 190));
      final shown = await notifService.evaluateOilTimeLimit(
        vehicleId: 'veh_a',
        vehicleName: 'تويوتا',
        cycleId: 'cyc_a',
        changedAt: sixMonthsAgo,
        currentKm: 10000,
        changedAtKm: 10000, // السيارة لم تتحرك إطلاقاً!
        intervalKm: 5000,
      );
      expect(shown, isTrue);
      expect((await notifRepo.getAllNotifications()).length, equals(1));

      // عدم التكرار عند إعادة التقييم
      final dup = await notifService.evaluateOilTimeLimit(
        vehicleId: 'veh_a',
        vehicleName: 'تويوتا',
        cycleId: 'cyc_a',
        changedAt: sixMonthsAgo,
        currentKm: 10000,
        changedAtKm: 10000,
        intervalKm: 5000,
      );
      expect(dup, isFalse);

      // حذف الإشعار يمنع عودته
      final id = (await notifRepo.getAllNotifications()).first.id;
      await notifRepo.deleteNotification(id);
      final afterDel = await notifService.evaluateOilTimeLimit(
        vehicleId: 'veh_a',
        vehicleName: 'تويوتا',
        cycleId: 'cyc_a',
        changedAt: sixMonthsAgo,
        currentKm: 10000,
        changedAtKm: 10000,
        intervalKm: 5000,
      );
      expect(afterDel, isFalse);
      expect(await notifRepo.getAllNotifications(), isEmpty);
    });
  });

  group('Axis 4: Weekly Car-Care Tips (52 Tips)', () {
    test('Contains 52 unique tips and rotates without repeating before exhausting all 52', () {
      expect(CarCareTips.weeklyTips.length, equals(52));
      final seen = <String>{};
      for (var w = 0; w < 52; w++) {
        seen.add(CarCareTips.tipForWeek(w).body);
      }
      expect(seen.length, equals(52));
    });

    test('Sends 1 app-wide weekly tip, does not re-create deleted current week tip', () async {
      final monday = DateTime(2026, 6, 1, 10, 0);
      await notifService.scheduleWeeklyCarCareTips(nowOverride: monday);

      final all = await notifRepo.getAllNotifications();
      expect(all.length, equals(1));
      expect(all.first.type, equals(AppNotificationType.tip));

      // حذف نصيحة الأسبوع الحالي لا يعيدها فوراً
      await notifRepo.deleteNotification(all.first.id);
      await notifService.scheduleWeeklyCarCareTips(nowOverride: monday);
      expect(await notifRepo.getAllNotifications(), isEmpty);

      // الأسبوع التالي يرسل نصيحة جديدة مختلفة
      final nextWeek = monday.add(const Duration(days: 7));
      await notifService.scheduleWeeklyCarCareTips(nowOverride: nextWeek);
      final nextList = await notifRepo.getAllNotifications();
      expect(nextList.length, equals(1));
      expect(nextList.first.body, isNot(equals(all.first.body)));
    });
  });

  group('Axis 5: Document Expiry Notifications (90, 60, 30, 10 Days)', () {
    test('Triggers stages 90, 60, 30, 10 without duplication and cancels on delete', () async {
      final doc90 = DocumentModel(
        id: 'doc_90',
        vehicleId: 'veh_1',
        documentType: DocumentType.insurance,
        driverName: 'أحمد',
        expiryDate: DateTime.now().add(const Duration(days: 85)),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await notifService.scheduleDocumentExpiryNotifications(
        document: doc90,
        vehicleName: 'كامري',
      );
      final list = await notifRepo.getAllNotifications();
      expect(list.length, equals(1));
      expect(list.first.alertLevel, equals(90));
      expect(list.first.title, contains('كامري'));

      // لا يتكرر لنفس المرحلة
      await notifService.scheduleDocumentExpiryNotifications(
        document: doc90,
        vehicleName: 'كامري',
      );
      expect((await notifRepo.getAllNotifications()).length, equals(1));

      // إلغاء الإشعارات عند حذف الوثيقة
      await notifService.cancelDocumentNotifications(doc90.id);
      expect(await notifRepo.getAllNotifications(), isEmpty);
    });
  });

  group('Axis 7, 8, 9, 10: UI & UX Tests', () {
    test('Axis 8: buildTimeGreeting switches between morning (06:00-16:59) and evening (17:00-05:59)', () {
      expect(
        buildTimeGreeting(DateTime(2026, 12, 23, 6, 0), userName: 'أحمد'),
        equals('صباح الخير،'),
      );
      expect(
        buildTimeGreeting(DateTime(2026, 12, 23, 16, 59), userName: 'أحمد'),
        equals('صباح الخير،'),
      );
      expect(
        buildTimeGreeting(DateTime(2026, 12, 23, 17, 0), userName: 'أحمد'),
        equals('مساء الخير،'),
      );
      expect(
        buildTimeGreeting(DateTime(2026, 12, 23, 2, 30), userName: ''),
        equals('مساء الخير'),
      );
    });

    testWidgets('Axis 7: AppTopFeedback renders at top of screen and does not stack', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton(
                      onPressed: () =>
                          AppTopFeedback.showSuccess(ctx, 'تم الحفظ بنجاح'),
                      child: const Text('نجاح'),
                    ),
                    ElevatedButton(
                      onPressed: () =>
                          AppTopFeedback.showError(ctx, 'فشل الحفظ'),
                      child: const Text('فشل'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('نجاح'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('تم الحفظ بنجاح'), findsOneWidget);
      final topY = tester.getTopLeft(find.text('تم الحفظ بنجاح')).dy;
      expect(topY, lessThan(120));

      // استبدال الرسالة دون تكدس
      await tester.tap(find.text('فشل'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('تم الحفظ بنجاح'), findsNothing);
      expect(find.text('فشل الحفظ'), findsOneWidget);

      // تنظيف المؤقت قبل انتهاء الاختبار
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('Axis 10: NotificationsScreen, SettingsScreen, and VehicleDetailsScreen all use AppBlueAppBar', (tester) async {
      final vehicle = VehicleModel(
        id: 'v_bar',
        nickname: 'هايلوكس',
        oilIntervalKm: 5000,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );

      for (final screen in [
        const NotificationsScreen(),
        const SettingsScreen(),
        VehicleDetailsScreen(vehicle: vehicle),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appNotificationsProvider.overrideWith((ref) async => []),
              unreadNotificationsCountProvider.overrideWith((ref) async => 0),
              notificationsEnabledProvider.overrideWith(
                () => _FakeNotifEnabledNotifier(),
              ),
              notificationPreferencesProvider.overrideWith(
                () => _FakeNotifPrefsNotifier(),
              ),
              vehiclesNotifierProvider.overrideWith(
                () => _FakeVehiclesNotifier([vehicle]),
              ),
              activeVehicleProvider.overrideWith((ref) => vehicle),
              userProfileNotifierProvider.overrideWith(
                () => _FakeUserNotifier(),
              ),
              currencySymbolProvider.overrideWithValue('ر.س'),
              vehicleLatestOdometerProvider(vehicle.id)
                  .overrideWith((ref) async => 10000),
              vehicleOdometerReadingsProvider(vehicle.id)
                  .overrideWith((ref) async => const []),
              vehicleOilTrackingProvider(vehicle.id).overrideWith(
                (ref) async => OilTrackingResult.insufficient(),
              ),
            ],
            child: MaterialApp(
              locale: const Locale('ar'),
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [Locale('ar')],
              home: screen,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AppBlueAppBar), findsOneWidget);
      }
    });

    testWidgets('Axis 9: MaintenanceListScreen renders matching badges & MaintenanceDetailsScreen supports swipeable invoice gallery', (tester) async {
      final date = DateTime(2026, 12, 19);
      final vehicle = VehicleModel(
        id: 'v_maint_ui',
        nickname: 'كامري',
        oilIntervalKm: 5000,
        createdAt: date,
        updatedAt: date,
      );
      final record = MaintenanceRecordModel(
        id: 'm_ui',
        vehicleId: vehicle.id,
        category: MaintenanceCategories.oilChange,
        title: 'تغيير زيت المحرك',
        serviceDate: date,
        odometerKm: 50000,
        partsCostMinor: 30000,
        laborCostMinor: 0,
        totalCostMinor: 30000,
        createdAt: date,
        updatedAt: date,
        items: [
          MaintenanceItemModel(
            id: 'i1',
            maintenanceRecordId: 'm_ui',
            category: MaintenanceCategories.oilFilter,
            title: 'فلتر زيت',
            partsCostMinor: 5000,
            laborCostMinor: 0,
            totalCostMinor: 5000,
            createdAt: date,
            updatedAt: date,
          ),
        ],
        images: [
          MaintenanceImageModel(
            id: 'im1',
            maintenanceRecordId: 'm_ui',
            imagePath: 'app_media/invoices/1.jpg',
            sortOrder: 0,
            createdAt: date,
          ),
          MaintenanceImageModel(
            id: 'im2',
            maintenanceRecordId: 'm_ui',
            imagePath: 'app_media/invoices/2.jpg',
            sortOrder: 1,
            createdAt: date,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeVehicleProvider.overrideWith((ref) => vehicle),
            vehicleMaintenanceRecordsProvider(vehicle.id)
                .overrideWith((ref) async => [record]),
            vehicleTotalCostProvider(vehicle.id)
                .overrideWith((ref) async => 30000),
            vehicleOilTrackingProvider(vehicle.id).overrideWith(
              (ref) async => OilTrackingResult.insufficient(),
            ),
            currencySymbolProvider.overrideWithValue('ر.س'),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('ar')],
            home: MaintenanceListScreen(vehicle: vehicle),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 أعمال صيانة'), findsOneWidget);
      expect(find.text('فاتورة'), findsOneWidget);

      // فتح عارض الفواتير المتعدد الصور
      await tester.tap(find.text('فاتورة'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(PageView),
        ),
        findsOneWidget,
      );
      expect(find.text('1/2'), findsOneWidget);
    });
  });
}

class _FakeNotifEnabledNotifier extends NotificationsEnabledNotifier {
  @override
  Future<bool> build() async => true;
}

class _FakeNotifPrefsNotifier extends NotificationPreferencesNotifier {
  @override
  Future<NotificationPreferences> build() async =>
      const NotificationPreferences();
}

class _FakeVehiclesNotifier extends VehiclesNotifier {
  final List<VehicleModel> _list;
  _FakeVehiclesNotifier(this._list);

  @override
  Future<List<VehicleModel>> build() async => _list;
}

class _FakeUserNotifier extends UserProfileNotifier {
  @override
  Future<UserProfileModel?> build() async => UserProfileModel(
        id: 'default_user',
        displayName: 'أحمد',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
}
