import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:my_cars/core/constants/database_constants.dart';
import 'package:my_cars/core/constants/maintenance_categories.dart';
import 'package:my_cars/core/utils/image_path_helper.dart';
import 'package:my_cars/data/database/app_database.dart';
import 'package:my_cars/data/models/maintenance_image_model.dart';
import 'package:my_cars/data/models/maintenance_item_model.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/data/repositories/backup_repository.dart';
import 'package:my_cars/data/repositories/maintenance_repository.dart';
import 'package:my_cars/data/repositories/odometer_repository.dart';
import 'package:my_cars/data/repositories/vehicle_repository.dart';
import 'package:my_cars/domain/services/oil_tracking_service.dart';
import 'package:my_cars/features/maintenance/presentation/controllers/maintenance_controller.dart';
import 'package:my_cars/features/maintenance/presentation/screens/add_edit_maintenance_screen.dart';
import 'package:my_cars/features/maintenance/presentation/screens/maintenance_details_screen.dart';
import 'package:my_cars/features/maintenance/presentation/screens/maintenance_list_screen.dart';
import 'package:my_cars/features/odometer/presentation/controllers/odometer_controller.dart';
import 'package:my_cars/features/reports/presentation/controllers/reports_controller.dart';
import 'package:my_cars/features/settings/presentation/controllers/currency_controller.dart';
import 'package:my_cars/features/vehicles/presentation/controllers/vehicle_controller.dart';

class _FakePathProvider extends PathProviderPlatform {
  final Directory tempDir;
  final Directory appDocsDir;

  _FakePathProvider({required this.tempDir, required this.appDocsDir});

  @override
  Future<String?> getTemporaryPath() async => tempDir.path;

  @override
  Future<String?> getApplicationDocumentsPath() async => appDocsDir.path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late AppDatabase appDatabase;
  late VehicleRepository vehicleRepo;
  late OdometerRepository odometerRepo;
  late MaintenanceRepository maintenanceRepo;
  late VehicleModel testVehicle;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ar');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await AppDatabase.openInMemoryForTesting(factory: databaseFactoryFfi);
    appDatabase = AppDatabase.instance;
    vehicleRepo = VehicleRepository(appDatabase);
    odometerRepo = OdometerRepository(appDatabase);
    maintenanceRepo = MaintenanceRepository(appDatabase);

    final initDate = DateTime(2026, 1, 1);
    testVehicle = VehicleModel(
      id: 'veh_multi_1',
      nickname: 'كامري 2022',
      manufacturer: 'تويوتا',
      model: 'كامري',
      year: 2022,
      plateNumber: 'KSA-2022',
      oilIntervalKm: 5000,
      oilType: '5W-30',
      createdAt: initDate,
      updatedAt: initDate,
    );

    await vehicleRepo.addVehicle(
      vehicle: testVehicle,
      initialOdometerKm: 40000,
      readingDate: initDate,
    );
  });

  tearDown(() async {
    await db.close();
    AppDatabase.setDatabaseForTesting(null);
  });

  MaintenanceItemModel makeItem({
    required String id,
    required String recordId,
    required String category,
    required String title,
    String? description,
    required int partsMinor,
    int sortOrder = 0,
  }) {
    final now = DateTime(2026, 12, 19);
    return MaintenanceItemModel(
      id: id,
      maintenanceRecordId: recordId,
      category: category,
      title: title,
      description: description,
      partsCostMinor: partsMinor,
      laborCostMinor: 0,
      totalCostMinor: partsMinor,
      sortOrder: sortOrder,
      createdAt: now,
      updatedAt: now,
    );
  }

  MaintenanceImageModel makeImage({
    required String id,
    required String recordId,
    required String path,
    int sortOrder = 0,
  }) {
    return MaintenanceImageModel(
      id: id,
      maintenanceRecordId: recordId,
      imagePath: path,
      sortOrder: sortOrder,
      createdAt: DateTime(2026, 12, 19),
    );
  }

  group('Multi-Item Maintenance & Multi-Image: Database & Business Logic', () {
    test('1. Primary operation only saves cleanly with 0 items and 0 images', () async {
      final date = DateTime(2026, 12, 1);
      final record = MaintenanceRecordModel(
        id: 'maint_single',
        vehicleId: testVehicle.id,
        category: MaintenanceCategories.oilChange,
        title: 'تغيير زيت المحرك',
        serviceDate: date,
        odometerKm: 45000,
        partsCostMinor: 300000, // 3,000
        laborCostMinor: 0,
        totalCostMinor: 300000, // 3,000
        oilType: '0W-20',
        oilBrand: 'بترومين',
        nextOilIntervalKm: 10000,
        createdAt: date,
        updatedAt: date,
      );

      await maintenanceRepo.addMaintenanceRecord(record);

      final loaded = await maintenanceRepo.getMaintenanceRecordById('maint_single');
      expect(loaded, isNotNull);
      expect(loaded!.items, isEmpty);
      expect(loaded.images, isEmpty);
      expect(loaded.totalCostMinor, equals(300000));
      expect(loaded.primaryTotalCostMinor, equals(300000));
      expect(loaded.oilBrand, equals('بترومين'));
    });

    test('2 & 3 & 4 & 5 & 6. Prompt scenario: primary 3,000 + oil filter 2,000 + air filter 1,500 => invoice total STAYS 3,000', () async {
      final date = DateTime(2026, 12, 19);
      const recordId = 'maint_prompt_example';
      final items = [
        makeItem(
          id: 'item_1',
          recordId: recordId,
          category: MaintenanceCategories.oilFilter,
          title: 'تغيير فلتر الزيت',
          partsMinor: 200000, // 2,000 (تفصيلية فقط)
          sortOrder: 0,
        ),
        makeItem(
          id: 'item_2',
          recordId: recordId,
          category: MaintenanceCategories.airFilter,
          title: 'تغيير فلتر الهواء',
          partsMinor: 150000, // 1,500 (تفصيلية فقط)
          sortOrder: 1,
        ),
      ];

      final record = MaintenanceRecordModel(
        id: recordId,
        vehicleId: testVehicle.id,
        category: MaintenanceCategories.oilChange,
        title: 'تغيير زيت المحرك',
        serviceDate: date,
        odometerKm: 46000,
        partsCostMinor: 300000, // 3,000
        laborCostMinor: 0,
        totalCostMinor: 300000, // يبقى 3,000 فقط!
        oilType: '5W-30',
        nextOilIntervalKm: 5000,
        createdAt: date,
        updatedAt: date,
        items: items,
      );

      await maintenanceRepo.addMaintenanceRecord(record);

      // لا يتم إنشاء سجلات مستقلة في maintenance_records
      final rawParents = await db.query(
        DatabaseConstants.tableMaintenanceRecords,
        where: '${DatabaseConstants.colMaintenanceVehicleId} = ?',
        whereArgs: [testVehicle.id],
      );
      expect(rawParents.length, equals(1));

      final loaded = await maintenanceRepo.getMaintenanceRecordById(recordId);
      expect(loaded, isNotNull);
      expect(loaded!.items.length, equals(2));
      expect(loaded.totalWorkItemsCount, equals(3));
      expect(loaded.partsCostMinor, equals(300000));
      expect(loaded.laborCostMinor, equals(0));
      expect(loaded.totalCostMinor, equals(300000)); // لم تُضف تكاليف الأعمال الإضافية
      expect(loaded.primaryTotalCostMinor, equals(300000));

      final vehicleTotal =
          await maintenanceRepo.getTotalMaintenanceCostMinor(testVehicle.id);
      expect(vehicleTotal, equals(300000));
    });

    test('7 & 8. Multiple invoice images saved, deduplicated, and single image removed on edit', () async {
      final date = DateTime(2026, 12, 19);
      const recordId = 'maint_multi_imgs';
      final images = [
        makeImage(
          id: 'img_1',
          recordId: recordId,
          path: 'app_media/invoices/inv_1.jpg',
          sortOrder: 0,
        ),
        makeImage(
          id: 'img_2',
          recordId: recordId,
          path: 'app_media/invoices/inv_2.jpg',
          sortOrder: 1,
        ),
        // مسار مكرر يجب منعه تلقائياً
        makeImage(
          id: 'img_dup',
          recordId: recordId,
          path: 'app_media/invoices/inv_1.jpg',
          sortOrder: 2,
        ),
      ];

      final record = MaintenanceRecordModel(
        id: recordId,
        vehicleId: testVehicle.id,
        category: MaintenanceCategories.oilChange,
        title: 'تغيير زيت المحرك',
        serviceDate: date,
        odometerKm: 47000,
        partsCostMinor: 250000,
        laborCostMinor: 50000,
        totalCostMinor: 300000,
        createdAt: date,
        updatedAt: date,
        images: images,
      );

      await maintenanceRepo.addMaintenanceRecord(record);

      var loaded = await maintenanceRepo.getMaintenanceRecordById(recordId);
      expect(loaded!.images.length, equals(2)); // تم منع التكرار
      expect(loaded.allInvoiceImagePaths, equals([
        'app_media/invoices/inv_1.jpg',
        'app_media/invoices/inv_2.jpg',
      ]));
      expect(loaded.invoiceImagePath, equals('app_media/invoices/inv_1.jpg'));

      // حذف الصورة الأولى مع الإبقاء على الثانية
      await maintenanceRepo.updateMaintenanceRecord(
        loaded.copyWith(images: [loaded.images[1]]),
      );

      loaded = await maintenanceRepo.getMaintenanceRecordById(recordId);
      expect(loaded!.images.length, equals(1));
      expect(loaded.allInvoiceImagePaths, equals(['app_media/invoices/inv_2.jpg']));
      expect(loaded.invoiceImagePath, equals('app_media/invoices/inv_2.jpg'));
    });

    test('Deleting one additional item keeps parent visit AND keeps main invoice total unchanged', () async {
      final date = DateTime(2026, 12, 19);
      const recordId = 'maint_del_one_keep_total';
      await maintenanceRepo.addMaintenanceRecord(
        MaintenanceRecordModel(
          id: recordId,
          vehicleId: testVehicle.id,
          category: MaintenanceCategories.oilChange,
          title: 'تغيير زيت المحرك',
          serviceDate: date,
          odometerKm: 45000,
          partsCostMinor: 300000,
          laborCostMinor: 0,
          totalCostMinor: 300000,
          createdAt: date,
          updatedAt: date,
          items: [
            makeItem(
              id: 'keep_i1',
              recordId: recordId,
              category: MaintenanceCategories.oilFilter,
              title: 'فلتر زيت',
              partsMinor: 200000,
              sortOrder: 0,
            ),
            makeItem(
              id: 'del_i2',
              recordId: recordId,
              category: MaintenanceCategories.airFilter,
              title: 'فلتر هواء',
              partsMinor: 150000,
              sortOrder: 1,
            ),
          ],
        ),
      );

      final deleted = await maintenanceRepo.deleteMaintenanceItem(
        recordId: recordId,
        itemId: 'del_i2',
      );
      expect(deleted, isTrue);

      final parent = await maintenanceRepo.getMaintenanceRecordById(recordId);
      expect(parent, isNotNull);
      expect(parent!.items.length, equals(1));
      expect(parent.items.first.id, equals('keep_i1'));
      expect(parent.totalCostMinor, equals(300000)); // الإجمالي الرئيسي لم يتأثر
    });

    test('11. Editing a saved multi-item record updates cleanly without duplicating parent or altering total', () async {
      final date = DateTime(2026, 12, 19);
      const recordId = 'maint_edit_clean';
      await maintenanceRepo.addMaintenanceRecord(
        MaintenanceRecordModel(
          id: recordId,
          vehicleId: testVehicle.id,
          category: MaintenanceCategories.oilChange,
          title: 'تغيير زيت المحرك',
          serviceDate: date,
          odometerKm: 45000,
          partsCostMinor: 300000,
          laborCostMinor: 50000,
          totalCostMinor: 350000,
          createdAt: date,
          updatedAt: date,
          items: [
            makeItem(
              id: 'e_i1',
              recordId: recordId,
              category: MaintenanceCategories.oilFilter,
              title: 'فلتر تجاري',
              partsMinor: 100000,
            ),
          ],
        ),
      );

      final existing = await maintenanceRepo.getMaintenanceRecordById(recordId);
      await maintenanceRepo.updateMaintenanceRecord(
        existing!.copyWith(
          items: [
            existing.items.first.copyWith(
              title: 'فلتر أصلي',
              partsCostMinor: 200000,
              totalCostMinor: 200000,
            ),
          ],
        ),
      );

      final all = await maintenanceRepo.getMaintenanceRecords(testVehicle.id);
      expect(all.length, equals(1));
      expect(all.first.items.length, equals(1));
      expect(all.first.items.first.title, equals('فلتر أصلي'));
      expect(all.first.totalCostMinor, equals(350000));
    });

    test('10. Reports NEVER double count additional items in total, category, or monthly breakdowns', () async {
      final date = DateTime.now().subtract(const Duration(days: 3));
      const recordId = 'maint_report_no_dup';
      final record = MaintenanceRecordModel(
        id: recordId,
        vehicleId: testVehicle.id,
        category: MaintenanceCategories.oilChange,
        title: 'تغيير زيت المحرك',
        serviceDate: date,
        odometerKm: 45000,
        partsCostMinor: 300000, // 3,000
        laborCostMinor: 0,
        totalCostMinor: 300000, // 3,000
        createdAt: date,
        updatedAt: date,
        items: [
          makeItem(
            id: 'r_i1',
            recordId: recordId,
            category: MaintenanceCategories.oilFilter,
            title: 'فلتر زيت',
            partsMinor: 200000, // 2,000
          ),
          makeItem(
            id: 'r_i2',
            recordId: recordId,
            category: MaintenanceCategories.airFilter,
            title: 'فلتر هواء',
            partsMinor: 150000, // 1,500
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          activeVehicleProvider.overrideWith((ref) => testVehicle),
          vehicleMaintenanceRecordsProvider(testVehicle.id)
              .overrideWith((ref) async => [record]),
        ],
      );
      addTearDown(container.dispose);

      final report = await container.read(reportsDataProvider.future);
      expect(report.visitCount, equals(1));
      expect(report.workItemsCount, equals(3));
      expect(report.totalCostMinor, equals(300000)); // 3,000 فقط وليس 6,500!
      expect(
        report.categoryBreakdownMinor[MaintenanceCategories.oilChange],
        equals(300000),
      );
      expect(
        report.categoryBreakdownMinor.values.fold<int>(0, (s, v) => s + v),
        equals(300000),
      );
    });

    test('Oil cycle updated once and odometer recorded once per multi-item visit', () async {
      final date = DateTime(2026, 12, 19);
      const recordId = 'maint_oil_odo_once';
      await maintenanceRepo.addMaintenanceRecord(
        MaintenanceRecordModel(
          id: recordId,
          vehicleId: testVehicle.id,
          category: MaintenanceCategories.oilChange,
          title: 'تغيير زيت المحرك',
          serviceDate: date,
          odometerKm: 45000,
          partsCostMinor: 300000,
          laborCostMinor: 0,
          totalCostMinor: 300000,
          oilType: '0W-20',
          nextOilIntervalKm: 10000,
          createdAt: date,
          updatedAt: date,
          items: [
            makeItem(
              id: 'oo_1',
              recordId: recordId,
              category: MaintenanceCategories.oilChange,
              title: 'زيت إضافي',
              partsMinor: 50000,
            ),
            makeItem(
              id: 'oo_2',
              recordId: recordId,
              category: MaintenanceCategories.brakes,
              title: 'فحص فرامل',
              partsMinor: 0,
            ),
          ],
        ),
      );

      final readings = await odometerRepo.getReadings(testVehicle.id);
      expect(readings.length, equals(2));
      expect(readings.first.readingKm, equals(45000));

      final updatedVehicle = await vehicleRepo.getVehicleById(testVehicle.id);
      expect(updatedVehicle!.oilIntervalKm, equals(10000));
      expect(updatedVehicle.oilType, equals('0W-20'));
    });
  });

  group('Multi-Item Maintenance & Multi-Image: Widget Tests', () {
    testWidgets('AddEditMaintenanceScreen places Additional Items before Costs and shows single cost field per extra item', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeVehicleProvider.overrideWith((ref) => testVehicle),
            latestOdometerReadingProvider(testVehicle.id)
                .overrideWith((ref) async => null),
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
            home: AddEditMaintenanceScreen(vehicle: testVehicle),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // التحقق من ترتيب الأقسام: الأعمال الإضافية فوق قسم التكاليف والمصروفات
      final additionalY = tester
          .getTopLeft(find.text('هل توجد أعمال صيانة إضافية ضمن هذه الفاتورة؟'))
          .dy;
      final costsY = tester
          .getTopLeft(find.text('التكاليف والمصروفات (ر.س)'))
          .dy;
      expect(additionalY, lessThan(costsY));

      // التحقق من وجود زر "إضافة صورة"
      expect(find.text('إضافة صورة'), findsOneWidget);

      // تفعيل الأعمال الإضافية
      await tester.ensureVisible(
        find.text('هل توجد أعمال صيانة إضافية ضمن هذه الفاتورة؟'),
      );
      await tester.tap(find.text('هل توجد أعمال صيانة إضافية ضمن هذه الفاتورة؟'));
      await tester.pumpAndSettle();

      // التحقق من وجود حقل "تكلفة القطع (اختياري)" وعدم وجود "إجمالي تكلفة العمل"
      expect(find.text('تكلفة القطع (اختياري)'), findsOneWidget);
      expect(find.text('إجمالي تكلفة العمل'), findsNothing);
      expect(find.text('إضافة عمل صيانة آخر'), findsOneWidget);
    });

    testWidgets('MaintenanceListScreen shows ONE card with work items badge and invoice link', (tester) async {
      final date = DateTime(2026, 12, 19);
      final record = MaintenanceRecordModel(
        id: 'maint_ui_1',
        vehicleId: testVehicle.id,
        category: MaintenanceCategories.oilChange,
        title: 'الصيانة الدورية',
        serviceDate: date,
        odometerKm: 50000,
        partsCostMinor: 300000,
        laborCostMinor: 0,
        totalCostMinor: 300000,
        createdAt: date,
        updatedAt: date,
        items: [
          makeItem(
            id: 'ui_i1',
            recordId: 'maint_ui_1',
            category: MaintenanceCategories.oilFilter,
            title: 'فلتر زيت',
            partsMinor: 200000,
          ),
          makeItem(
            id: 'ui_i2',
            recordId: 'maint_ui_1',
            category: MaintenanceCategories.airFilter,
            title: 'فلتر هواء',
            partsMinor: 150000,
          ),
        ],
        images: [
          makeImage(id: 'uimg1', recordId: 'maint_ui_1', path: 'app_media/invoices/a.jpg', sortOrder: 0),
          makeImage(id: 'uimg2', recordId: 'maint_ui_1', path: 'app_media/invoices/b.jpg', sortOrder: 1),
        ],
      );

      final oilResult = OilTrackingService.calculate(
        currentOdometer: 50000,
        lastOilChangeOdometer: 45000,
        intervalKm: 5000,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeVehicleProvider.overrideWith((ref) => testVehicle),
            vehicleMaintenanceRecordsProvider(testVehicle.id)
                .overrideWith((ref) async => [record]),
            vehicleTotalCostProvider(testVehicle.id)
                .overrideWith((ref) async => 300000),
            vehicleOilTrackingProvider(testVehicle.id)
                .overrideWith((ref) async => oilResult),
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
            home: MaintenanceListScreen(vehicle: testVehicle),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('الصيانة الدورية'), findsOneWidget);
      expect(find.text('3 أعمال صيانة'), findsOneWidget);
      expect(find.text('فاتورة'), findsOneWidget);
      expect(find.text('3,000 ر.س'), findsWidgets);
    });

    testWidgets('MaintenanceDetailsScreen shows main cost, additional item parts cost, and multi-image gallery', (tester) async {
      final date = DateTime(2026, 12, 19);
      final record = MaintenanceRecordModel(
        id: 'maint_det_1',
        vehicleId: testVehicle.id,
        category: MaintenanceCategories.oilChange,
        title: 'تغيير زيت المحرك',
        serviceDate: date,
        odometerKm: 50000,
        partsCostMinor: 300000,
        laborCostMinor: 0,
        totalCostMinor: 300000,
        oilType: '5W-30',
        oilBrand: 'موبيل 1',
        createdAt: date,
        updatedAt: date,
        items: [
          makeItem(
            id: 'det_i1',
            recordId: 'maint_det_1',
            category: MaintenanceCategories.oilFilter,
            title: 'تغيير فلتر الزيت',
            description: 'فلتر أصلي',
            partsMinor: 200000,
          ),
        ],
        images: [
          makeImage(id: 'di1', recordId: 'maint_det_1', path: 'app_media/invoices/d1.jpg', sortOrder: 0),
          makeImage(id: 'di2', recordId: 'maint_det_1', path: 'app_media/invoices/d2.jpg', sortOrder: 1),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            maintenanceRecordDetailsProvider(record.id)
                .overrideWith((ref) async => record),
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
            home: MaintenanceDetailsScreen(record: record),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('موبيل 1'), findsOneWidget);
      expect(find.text('أعمال الصيانة الإضافية (1)'), findsOneWidget);
      expect(find.text('تكلفة القطع: 2,000 ر.س'), findsOneWidget);
      expect(find.text('صور الفاتورة المرفقة (2)'), findsOneWidget);
      expect(find.text('3,000 ر.س'), findsWidgets);
    });
  });

  group('Multi-Item Maintenance & Multi-Image: Migration & Backup/Restore', () {
    test('9 & 12. Full ZIP Backup & Restore preserves multi-item visit AND all invoice images', () async {
      final root = await Directory.systemTemp.createTemp('my_cars_zip_multi2_');
      addTearDown(() async {
        try {
          await AppDatabase.instance.close();
        } catch (_) {}
        AppDatabase.setDatabaseForTesting(null);
        if (root.existsSync()) {
          try {
            root.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final tempDir = Directory(p.join(root.path, 'temp'))..createSync();
      final docsDir = Directory(p.join(root.path, 'docs'))..createSync();
      final dbsDir = Directory(p.join(root.path, 'dbs'))..createSync();
      PathProviderPlatform.instance = _FakePathProvider(
        tempDir: tempDir,
        appDocsDir: docsDir,
      );

      await databaseFactoryFfi.setDatabasesPath(dbsDir.path);
      await AppDatabase.instance.close();
      AppDatabase.setDatabaseForTesting(null);
      await ImagePathHelper.init();

      final vRepo = VehicleRepository(AppDatabase.instance);
      final mRepo = MaintenanceRepository(AppDatabase.instance);
      final bRepo = BackupRepository();

      final mediaDir = await ImagePathHelper.mediaDirectory;
      final invoicesDir = Directory(
        p.join(mediaDir.path, ImagePathHelper.folderInvoices),
      )..createSync(recursive: true);
      final inv1 = File(p.join(invoicesDir.path, 'multi_inv_1.jpg'));
      final inv2 = File(p.join(invoicesDir.path, 'multi_inv_2.jpg'));
      await inv1.writeAsBytes(utf8.encode('INVOICE_IMAGE_ONE'));
      await inv2.writeAsBytes(utf8.encode('INVOICE_IMAGE_TWO'));

      final now = DateTime(2026, 12, 19);
      await vRepo.addVehicle(
        vehicle: VehicleModel(
          id: 'veh_zip_multi',
          nickname: 'باترول 2024',
          oilIntervalKm: 10000,
          createdAt: now,
          updatedAt: now,
        ),
        initialOdometerKm: 10000,
        readingDate: now,
      );

      await mRepo.addMaintenanceRecord(
        MaintenanceRecordModel(
          id: 'maint_zip_multi',
          vehicleId: 'veh_zip_multi',
          category: MaintenanceCategories.oilChange,
          title: 'صيانة الوكالة الشاملة',
          serviceDate: now,
          odometerKm: 20000,
          partsCostMinor: 300000,
          laborCostMinor: 0,
          totalCostMinor: 300000,
          oilBrand: 'نيسان أصلي',
          createdAt: now,
          updatedAt: now,
          items: [
            makeItem(
              id: 'zip_i1',
              recordId: 'maint_zip_multi',
              category: MaintenanceCategories.oilFilter,
              title: 'فلتر زيت أصلي',
              partsMinor: 200000,
              sortOrder: 0,
            ),
            makeItem(
              id: 'zip_i2',
              recordId: 'maint_zip_multi',
              category: MaintenanceCategories.airFilter,
              title: 'فلتر هواء أصلي',
              partsMinor: 150000,
              sortOrder: 1,
            ),
          ],
          images: [
            makeImage(
              id: 'zip_img1',
              recordId: 'maint_zip_multi',
              path: 'app_media/invoices/multi_inv_1.jpg',
              sortOrder: 0,
            ),
            makeImage(
              id: 'zip_img2',
              recordId: 'maint_zip_multi',
              path: 'app_media/invoices/multi_inv_2.jpg',
              sortOrder: 1,
            ),
          ],
        ),
      );

      final zipFile = await bRepo.createBackupZipFile(outputDir: tempDir);
      expect(zipFile, isNotNull);

      // مسح البيانات وجميع صور الفواتير
      await AppDatabase.instance.clearAllData();
      await inv1.delete();
      await inv2.delete();
      expect(await inv1.exists(), isFalse);
      expect(await inv2.exists(), isFalse);

      // استعادة النسخة الاحتياطية
      final ok = await bRepo.restoreFromFile(zipFile!);
      expect(ok, isTrue);

      final restoredRecord = await mRepo.getMaintenanceRecordById('maint_zip_multi');
      expect(restoredRecord, isNotNull);
      expect(restoredRecord!.oilBrand, equals('نيسان أصلي'));
      expect(restoredRecord.totalCostMinor, equals(300000));
      expect(restoredRecord.items.length, equals(2));
      expect(restoredRecord.images.length, equals(2));
      expect(await inv1.exists(), isTrue);
      expect(await inv2.exists(), isTrue);
      expect(utf8.decode(await inv1.readAsBytes()), equals('INVOICE_IMAGE_ONE'));
      expect(utf8.decode(await inv2.readAsBytes()), equals('INVOICE_IMAGE_TWO'));
    });

    test('Migration from v5 database preserves old single invoice_image_path in maintenance_images', () async {
      final root = await Directory.systemTemp.createTemp('my_cars_mig_v7_');
      addTearDown(() async {
        try {
          await AppDatabase.instance.close();
        } catch (_) {}
        AppDatabase.setDatabaseForTesting(null);
        if (root.existsSync()) {
          try {
            root.deleteSync(recursive: true);
          } catch (_) {}
        }
      });

      final tempDir = Directory(p.join(root.path, 'temp'))..createSync();
      final docsDir = Directory(p.join(root.path, 'docs'))..createSync();
      final dbsDir = Directory(p.join(root.path, 'dbs'))..createSync();
      PathProviderPlatform.instance = _FakePathProvider(
        tempDir: tempDir,
        appDocsDir: docsDir,
      );
      await databaseFactoryFfi.setDatabasesPath(dbsDir.path);
      final oldDbPath = p.join(dbsDir.path, 'v5_legacy_inv.db');

      final v5Db = await databaseFactoryFfi.openDatabase(
        oldDbPath,
        options: OpenDatabaseOptions(
          version: 5,
          onCreate: (d, v) async {
            await d.execute('''
              CREATE TABLE ${DatabaseConstants.tableUserProfile} (
                ${DatabaseConstants.colUserId} TEXT PRIMARY KEY,
                ${DatabaseConstants.colUserDisplayName} TEXT NOT NULL,
                ${DatabaseConstants.colUserProfileImagePath} TEXT,
                ${DatabaseConstants.colUserCreatedAt} TEXT NOT NULL,
                ${DatabaseConstants.colUserUpdatedAt} TEXT NOT NULL
              );
            ''');
            await d.execute('''
              CREATE TABLE ${DatabaseConstants.tableVehicles} (
                ${DatabaseConstants.colVehicleId} TEXT PRIMARY KEY,
                ${DatabaseConstants.colVehicleNickname} TEXT NOT NULL,
                ${DatabaseConstants.colVehicleManufacturer} TEXT,
                ${DatabaseConstants.colVehicleModel} TEXT,
                ${DatabaseConstants.colVehicleYear} INTEGER,
                ${DatabaseConstants.colVehiclePlateNumber} TEXT,
                ${DatabaseConstants.colVehicleOilIntervalKm} INTEGER NOT NULL,
                ${DatabaseConstants.colVehicleOilType} TEXT,
                ${DatabaseConstants.colVehicleImagePath} TEXT,
                ${DatabaseConstants.colVehicleNotes} TEXT,
                ${DatabaseConstants.colVehicleCreatedAt} TEXT NOT NULL,
                ${DatabaseConstants.colVehicleUpdatedAt} TEXT NOT NULL
              );
            ''');
            await d.execute('''
              CREATE TABLE ${DatabaseConstants.tableOdometerReadings} (
                ${DatabaseConstants.colOdometerId} TEXT PRIMARY KEY,
                ${DatabaseConstants.colOdometerVehicleId} TEXT NOT NULL,
                ${DatabaseConstants.colOdometerReadingKm} INTEGER NOT NULL,
                ${DatabaseConstants.colOdometerReadingDate} TEXT NOT NULL,
                ${DatabaseConstants.colOdometerRecordedAt} TEXT NOT NULL,
                ${DatabaseConstants.colOdometerNotes} TEXT,
                ${DatabaseConstants.colOdometerCorrectionOfId} TEXT
              );
            ''');
            await d.execute('''
              CREATE TABLE ${DatabaseConstants.tableMaintenanceRecords} (
                ${DatabaseConstants.colMaintenanceId} TEXT PRIMARY KEY,
                ${DatabaseConstants.colMaintenanceVehicleId} TEXT NOT NULL,
                ${DatabaseConstants.colMaintenanceCategory} TEXT NOT NULL,
                ${DatabaseConstants.colMaintenanceTitle} TEXT NOT NULL,
                ${DatabaseConstants.colMaintenanceDescription} TEXT,
                ${DatabaseConstants.colMaintenanceServiceDate} TEXT NOT NULL,
                ${DatabaseConstants.colMaintenanceOdometerKm} INTEGER NOT NULL,
                ${DatabaseConstants.colMaintenancePartsCostMinor} INTEGER NOT NULL DEFAULT 0,
                ${DatabaseConstants.colMaintenanceLaborCostMinor} INTEGER NOT NULL DEFAULT 0,
                ${DatabaseConstants.colMaintenanceTotalCostMinor} INTEGER NOT NULL,
                ${DatabaseConstants.colMaintenanceCurrencyCode} TEXT NOT NULL DEFAULT 'SAR',
                ${DatabaseConstants.colMaintenanceWorkshopName} TEXT,
                ${DatabaseConstants.colMaintenanceOilType} TEXT,
                ${DatabaseConstants.colMaintenanceNextOilIntervalKm} INTEGER,
                ${DatabaseConstants.colMaintenanceInvoiceImagePath} TEXT,
                ${DatabaseConstants.colMaintenanceNotes} TEXT,
                ${DatabaseConstants.colMaintenanceCreatedAt} TEXT NOT NULL,
                ${DatabaseConstants.colMaintenanceUpdatedAt} TEXT NOT NULL
              );
            ''');
            await d.execute('''
              CREATE TABLE ${DatabaseConstants.tableAppSettings} (
                ${DatabaseConstants.colSettingKey} TEXT PRIMARY KEY,
                ${DatabaseConstants.colSettingValue} TEXT NOT NULL,
                ${DatabaseConstants.colSettingUpdatedAt} TEXT NOT NULL
              );
            ''');

            final nowIso = DateTime(2026, 5, 1).toIso8601String();
            await d.insert(DatabaseConstants.tableVehicles, {
              DatabaseConstants.colVehicleId: 'v5_car',
              DatabaseConstants.colVehicleNickname: 'سيارة قديمة',
              DatabaseConstants.colVehicleOilIntervalKm: 5000,
              DatabaseConstants.colVehicleCreatedAt: nowIso,
              DatabaseConstants.colVehicleUpdatedAt: nowIso,
            });
            await d.insert(DatabaseConstants.tableMaintenanceRecords, {
              DatabaseConstants.colMaintenanceId: 'v5_maint',
              DatabaseConstants.colMaintenanceVehicleId: 'v5_car',
              DatabaseConstants.colMaintenanceCategory: 'تغيير زيت المحرك',
              DatabaseConstants.colMaintenanceTitle: 'تغيير زيت قديم',
              DatabaseConstants.colMaintenanceServiceDate: '2026-05-01',
              DatabaseConstants.colMaintenanceOdometerKm: 30000,
              DatabaseConstants.colMaintenancePartsCostMinor: 20000,
              DatabaseConstants.colMaintenanceLaborCostMinor: 5000,
              DatabaseConstants.colMaintenanceTotalCostMinor: 25000,
              DatabaseConstants.colMaintenanceCurrencyCode: 'SAR',
              DatabaseConstants.colMaintenanceInvoiceImagePath:
                  'app_media/invoices/legacy_inv.jpg',
              DatabaseConstants.colMaintenanceCreatedAt: nowIso,
              DatabaseConstants.colMaintenanceUpdatedAt: nowIso,
            });
          },
        ),
      );
      await v5Db.close();

      final backupRepo = BackupRepository();
      await AppDatabase.instance.close();
      AppDatabase.setDatabaseForTesting(null);
      await ImagePathHelper.init();

      final restored = await backupRepo.restoreFromFile(File(oldDbPath));
      expect(restored, isTrue);

      final repo = MaintenanceRepository(AppDatabase.instance);
      final oldRecords = await repo.getMaintenanceRecords('v5_car');
      expect(oldRecords.length, equals(1));
      expect(oldRecords.first.title, equals('تغيير زيت قديم'));
      expect(oldRecords.first.totalCostMinor, equals(25000));
      expect(oldRecords.first.images.length, equals(1));
      expect(
        oldRecords.first.images.first.imagePath,
        equals('app_media/invoices/legacy_inv.jpg'),
      );
    });
  });
}
