import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/features/vehicles/presentation/controllers/vehicle_controller.dart';
import 'package:my_cars/features/vehicles/presentation/screens/vehicles_list_screen.dart';
import 'package:my_cars/features/vehicles/presentation/screens/add_edit_vehicle_screen.dart';
import 'package:my_cars/features/vehicles/presentation/screens/vehicle_details_screen.dart';

class FakeEmptyVehiclesNotifier extends VehiclesNotifier {
  @override
  Future<List<VehicleModel>> build() async => [];
}

class FakePopulatedVehiclesNotifier extends VehiclesNotifier {
  @override
  Future<List<VehicleModel>> build() async => [
    VehicleModel(
      id: 'test_veh_1',
      nickname: 'تويوتا كامري 2020',
      manufacturer: 'تويوتا',
      model: 'كامري',
      year: 2020,
      plateNumber: 'ABC-1234',
      oilIntervalKm: 5000,
      oilType: '5W-30',
      notes: 'سيارة ممتازة',
      createdAt: DateTime(2025, 3, 15),
      updatedAt: DateTime(2025, 3, 15),
    ),
  ];
}

void main() {
  testWidgets('VehiclesListScreen renders empty state when no vehicles', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesNotifierProvider.overrideWith(FakeEmptyVehiclesNotifier.new),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: VehiclesListScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('سياراتي'), findsOneWidget);
    expect(find.text('لم تقم بإضافة أي سيارة بعد'), findsOneWidget);
    expect(find.text('إضافة سيارة'), findsOneWidget);
  });

  testWidgets('VehiclesListScreen renders vehicle card when populated', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesNotifierProvider.overrideWith(
            FakePopulatedVehiclesNotifier.new,
          ),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: VehiclesListScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('تويوتا كامري 2020'), findsOneWidget);
    expect(find.text('ABC-1234'), findsNothing);
    expect(find.text('مستوى الزيت'), findsOneWidget);
    expect(find.text('العداد'), findsOneWidget);
  });

  testWidgets('AddEditVehicleScreen renders all required fields', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: AddEditVehicleScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('إضافة سيارة جديدة'), findsOneWidget);
    expect(find.text('اسم السيارة المميز *'), findsOneWidget);
    expect(find.text('قراءة العداد الحالية (كم) *'), findsOneWidget);
    expect(find.text('فترة تغيير الزيت (كم) *'), findsOneWidget);
    expect(find.text('إضافة السيارة'), findsOneWidget);
  });

  testWidgets('VehicleDetailsScreen renders tabs and details correctly', (
    WidgetTester tester,
  ) async {
    final vehicle = VehicleModel(
      id: 'test_veh_1',
      nickname: 'تويوتا كامري 2020',
      manufacturer: 'تويوتا',
      model: 'كامري',
      year: 2020,
      plateNumber: 'ABC-1234',
      oilIntervalKm: 5000,
      oilType: '5W-30',
      notes: null,
      createdAt: DateTime(2025, 3, 15),
      updatedAt: DateTime(2025, 3, 15),
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: VehicleDetailsScreen(vehicle: vehicle),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('تفاصيل السيارة'), findsOneWidget);
    expect(find.text('معلومات عامة'), findsOneWidget);
    expect(find.text('العداد والزيت'), findsOneWidget);
    expect(find.text('تعديل البيانات'), findsOneWidget);
    expect(find.text('تم'), findsOneWidget);
    expect(find.text('سنة الصنع'), findsOneWidget);
  });

  test('Active vehicle changes when activeVehicleIdProvider is set', () async {
    final v1 = VehicleModel(
      id: 'veh_1',
      nickname: 'السيارة الأولى',
      oilIntervalKm: 5000,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    final v2 = VehicleModel(
      id: 'veh_2',
      nickname: 'السيارة الثانية',
      oilIntervalKm: 5000,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final container = ProviderContainer(
      overrides: [
        vehiclesNotifierProvider.overrideWith(
          () => _MultiVehiclesNotifier([v1, v2]),
        ),
      ],
    );

    // Wait for both vehicles list and active vehicle ID initialization to complete
    await container.read(vehiclesNotifierProvider.future);
    await container.read(activeVehicleIdProvider.future);

    // Initial load: active car should be the first one
    expect(container.read(activeVehicleProvider)?.id, 'veh_1');

    // Switch active car to veh_2
    await container.read(activeVehicleIdProvider.notifier).set('veh_2');

    // Active car must now be veh_2
    expect(container.read(activeVehicleProvider)?.id, 'veh_2');
    expect(container.read(activeVehicleIdProvider).value, 'veh_2');
  });

  testWidgets('VehiclesListScreen displays active badge for active car', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesNotifierProvider.overrideWith(
            FakePopulatedVehiclesNotifier.new,
          ),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: VehiclesListScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('النشطة'), findsOneWidget);
  });

  test('VehicleModel.fromMap safely parses irregular or legacy SQLite rows', () {
    final rawMap = {
      'id': 'veh_test_123',
      'nickname': 'تويوتا كامري',
      'manufacturer': 'تويوتا',
      'model': null,
      'year': '2015',
      'plate_number': null,
      'oil_interval_km': null,
      'oil_type': null,
      'image_path': null,
      'notes': null,
      'created_at': '2026-01-01T00:00:00.000',
      'updated_at': null,
    };

    final vehicle = VehicleModel.fromMap(rawMap);
    expect(vehicle.id, equals('veh_test_123'));
    expect(vehicle.nickname, equals('تويوتا كامري'));
    expect(vehicle.year, equals(2015));
    expect(vehicle.oilIntervalKm, equals(5000));
    expect(vehicle.createdAt, isNotNull);
    expect(vehicle.updatedAt, isNotNull);
  });
}

class _MultiVehiclesNotifier extends VehiclesNotifier {
  final List<VehicleModel> _vehicles;
  _MultiVehiclesNotifier(this._vehicles);

  @override
  Future<List<VehicleModel>> build() async => _vehicles;
}
