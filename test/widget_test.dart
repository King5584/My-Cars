import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_cars/app/app.dart';
import 'package:my_cars/data/models/user_profile_model.dart';
import 'package:my_cars/features/onboarding/presentation/controllers/user_controller.dart';
import 'package:my_cars/data/models/vehicle_model.dart';
import 'package:my_cars/features/vehicles/presentation/controllers/vehicle_controller.dart';
import 'package:my_cars/features/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:my_cars/features/documents/presentation/screens/documents_wallet_screen.dart';

class FakeNewUserProfileNotifier extends UserProfileNotifier {
  @override
  Future<UserProfileModel?> build() async => null;

  @override
  Future<bool> saveUserName(
    String displayName, {
    String? profileImagePath,
  }) async {
    return true;
  }
}

class FakeExistingUserProfileNotifier extends UserProfileNotifier {
  @override
  Future<UserProfileModel?> build() async {
    return UserProfileModel(
      id: 'default_user',
      displayName: 'أحمد محمد',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }
}

class FakeEmptyVehiclesNotifier extends VehiclesNotifier {
  @override
  Future<List<VehicleModel>> build() async => [];
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('App smoke test - verifies intro screen renders for new user', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProfileNotifierProvider.overrideWith(
            FakeNewUserProfileNotifier.new,
          ),
        ],
        child: const CarCareApp(),
      ),
    );

    await tester.pumpAndSettle();

    // التحقق من ظهور نصوص الجولة الإرشادية الأولى
    expect(find.text('My Cars'), findsOneWidget);
    expect(find.text('إدارة متكاملة لسياراتك'), findsOneWidget);
    expect(find.text('التالي'), findsOneWidget);

    // النقر على التالي للانتقال للصفحة الثانية
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    expect(find.text('أمان وخصوصية 100%'), findsOneWidget);

    // النقر على التالي للانتقال للصفحة الثالثة
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    expect(find.text('تقارير وفواتير احترافية'), findsOneWidget);
    expect(find.text('ابدأ الآن'), findsOneWidget);
  });

  testWidgets(
    'App startup test - verifies dashboard renders directly when user exists',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileNotifierProvider.overrideWith(
              FakeExistingUserProfileNotifier.new,
            ),
          ],
          child: const CarCareApp(),
        ),
      );

      await tester.pumpAndSettle();

      // التحقق من ظهور لوحة التحكم باسم المستخدم
      expect(find.text('My Cars'), findsOneWidget);
      expect(find.text('أحمد محمد'), findsOneWidget);
      expect(find.text('مستوى الزيت'), findsOneWidget);
      expect(find.text('محفظة الوثائق'), findsOneWidget);
    },
  );

  testWidgets(
    'DocumentsWalletScreen renders empty state when no documents exist',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: DocumentsWalletScreen())),
      );

      await tester.pumpAndSettle();

      expect(find.text('محفظة الوثائق'), findsOneWidget);
      expect(find.text('لا توجد وثائق مسجلة حتى الآن'), findsOneWidget);
      expect(find.text('وثائق السائق'), findsNothing);
    },
  );

  testWidgets('Onboarding screen smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: MaterialApp(home: OnboardingScreen()),
        ),
      ),
    );

    expect(find.text('مرحباً بك في My Cars'), findsOneWidget);
    expect(find.text('دخول'), findsOneWidget);
  });

  testWidgets(
    'Onboarding screen routes directly to addVehicle when no vehicles exist',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'has_seen_intro': true});

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileNotifierProvider.overrideWith(
              FakeNewUserProfileNotifier.new,
            ),
            vehiclesNotifierProvider.overrideWith(
              FakeEmptyVehiclesNotifier.new,
            ),
          ],
          child: const CarCareApp(),
        ),
      );

      await tester.pumpAndSettle();

      // كتابة الاسم والضغط على زر دخول
      await tester.enterText(find.byType(TextFormField), 'سعيد جميل');
      await tester.tap(find.text('دخول'));
      await tester.pumpAndSettle();

      // التحقق من الانتقال المباشر لشاشة إضافة سيارة جديدة
      expect(find.text('إضافة سيارة جديدة'), findsOneWidget);
      expect(find.text('اسم السيارة المميز *'), findsOneWidget);
    },
  );

  testWidgets(
    'App startup test - routes to OnboardingScreen when has_seen_intro is true and no user exists',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({'has_seen_intro': true});

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileNotifierProvider.overrideWith(
              FakeNewUserProfileNotifier.new,
            ),
          ],
          child: const CarCareApp(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('مرحباً بك في My Cars'), findsOneWidget);
      expect(find.text('دخول'), findsOneWidget);
    },
  );
}
