import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_cars/app/router.dart';
import 'package:my_cars/core/services/notification_service.dart';
import 'package:my_cars/features/notifications/presentation/widgets/notification_permission_prompt.dart';
import 'package:my_cars/shared/widgets/app_top_feedback.dart';

void main() {
  group('AppTopFeedback Unified Component Tests', () {
    tearDown(() {
      AppTopFeedback.dismiss();
    });

    testWidgets(
      'displays success, error, info, and warning at top in RTL without stacking',
      (tester) async {
        late BuildContext capturedContext;

        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: AppRouter.navigatorKey,
            home: Builder(
              builder: (context) {
                capturedContext = context;
                return const Scaffold(body: Center(child: Text('Home')));
              },
            ),
          ),
        );

        AppTopFeedback.showSuccess(capturedContext, 'تم تسجيل السيارة بنجاح');
        await tester.pump();
        expect(find.text('تم تسجيل السيارة بنجاح'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

        // استبدال الرسالة الحالية دون تكدس
        AppTopFeedback.showError(capturedContext, 'تعذر تسجيل السيارة');
        await tester.pump();
        expect(find.text('تم تسجيل السيارة بنجاح'), findsNothing);
        expect(find.text('تعذر تسجيل السيارة'), findsOneWidget);
        expect(find.byIcon(Icons.error_rounded), findsOneWidget);

        AppTopFeedback.warning(
          capturedContext,
          'يرجى التحقق من قراءة العداد',
        );
        await tester.pump();
        expect(find.text('يرجى التحقق من قراءة العداد'), findsOneWidget);
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

        AppTopFeedback.info(capturedContext, 'تم تحديث البيانات');
        await tester.pump();
        expect(find.text('تم تحديث البيانات'), findsOneWidget);
        expect(find.byIcon(Icons.info_rounded), findsOneWidget);

        // تنظيف المؤقت قبل انتهاء الاختبار
        AppTopFeedback.dismiss();
        await tester.pump();
      },
    );

    testWidgets(
      'message persists across Navigator.pop when triggered before closing screen',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: AppRouter.navigatorKey,
            home: Builder(
              builder: (rootCtx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(rootCtx).push(
                        MaterialPageRoute<void>(
                          builder: (childCtx) => Scaffold(
                            body: Center(
                              child: ElevatedButton(
                                onPressed: () {
                                  AppTopFeedback.showSuccess(
                                    childCtx,
                                    'تم تسجيل السيارة بنجاح',
                                  );
                                  Navigator.of(childCtx).pop();
                                },
                                child: const Text('Save'),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Open'), findsOneWidget);
        expect(find.text('تم تسجيل السيارة بنجاح'), findsOneWidget);

        AppTopFeedback.dismiss();
        await tester.pump();
      },
    );
  });

  group('Notification Permission Onboarding & Lifecycle Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      'skips onboarding prompt when system permission is already granted',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final service = NotificationService(
          systemPermissionChecker: () async => true,
        );

        final shouldShow =
            await NotificationPermissionCoordinator.shouldShowPrompt(
              notificationService: service,
              prefs: prefs,
            );

        expect(shouldShow, isFalse);
        expect(
          prefs.getBool(NotificationPermissionCoordinator.keyOnboardingSeen),
          isTrue,
        );
      },
    );

    test(
      'shows onboarding prompt once when permission is not granted and not seen yet',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final service = NotificationService(
          systemPermissionChecker: () async => false,
        );

        final shouldShow =
            await NotificationPermissionCoordinator.shouldShowPrompt(
              notificationService: service,
              prefs: prefs,
            );

        expect(shouldShow, isTrue);
      },
    );

    test(
      'requestSystemPermission calls native permission dialog directly and saves state',
      () async {
        final prefs = await SharedPreferences.getInstance();
        var requested = false;
        final service = NotificationService(
          systemPermissionChecker: () async => false,
          systemPermissionRequester: () async {
            requested = true;
            return true;
          },
        );

        final granted =
            await NotificationPermissionCoordinator.requestSystemPermission(
              notificationService: service,
              prefs: prefs,
            );

        expect(requested, isTrue);
        expect(granted, isTrue);
        expect(
          prefs.getBool(NotificationPermissionCoordinator.keyOnboardingSeen),
          isTrue,
        );
        expect(
          prefs.getBool(
            NotificationPermissionCoordinator.keyPermissionRequested,
          ),
          isTrue,
        );
      },
    );

    test(
      'denying native permission returns false without blocking and does not repeat prompt',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final service = NotificationService(
          systemPermissionChecker: () async => false,
          systemPermissionRequester: () async => false,
        );

        final granted =
            await NotificationPermissionCoordinator.requestSystemPermission(
              notificationService: service,
              prefs: prefs,
            );

        expect(granted, isFalse);

        final shouldShowAgain =
            await NotificationPermissionCoordinator.shouldShowPrompt(
              notificationService: service,
              prefs: prefs,
            );
        expect(shouldShowAgain, isFalse);
      },
    );
  });
}
