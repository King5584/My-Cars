import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_cars/core/services/feature_discovery_badges.dart';
import 'package:my_cars/features/dashboard/presentation/widgets/whats_new_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('WhatsNewCoordinator & WhatsNewDialog Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('shouldShow returns true on fresh install and after upgrading from older version', () async {
      final prefs = await SharedPreferences.getInstance();
      expect(await WhatsNewCoordinator.shouldShow(prefs: prefs), isTrue);

      await prefs.setString(WhatsNewCoordinator.keySeenVersion, '1.0.0+1');
      expect(await WhatsNewCoordinator.shouldShow(prefs: prefs), isTrue);
    });

    test('markSeen suppresses repeat display for current release version', () async {
      final prefs = await SharedPreferences.getInstance();
      await WhatsNewCoordinator.markSeen(prefs: prefs);
      expect(await WhatsNewCoordinator.shouldShow(prefs: prefs), isFalse);
      expect(
        prefs.getString(WhatsNewCoordinator.keySeenVersion),
        WhatsNewCoordinator.currentReleaseVersion,
      );
    });

    testWidgets('renders all 5 release highlights in RTL without overflow and marks seen on dismiss', (tester) async {
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('ar')],
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showWhatsNewDialog(context, prefs: prefs),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('تحديث جديد لتطبيق My Cars'), findsOneWidget);
      expect(find.text('تسجيل عدة أعمال صيانة في فاتورة واحدة'), findsOneWidget);
      expect(find.text('صيانات دورية ذكية مرتبطة بسجلك'), findsOneWidget);
      expect(find.text('نظام تنبيهات ومركز إشعارات متكامل'), findsOneWidget);
      expect(find.text('نسخ احتياطي أقوى وحفظ مباشر في الهاتف'), findsOneWidget);
      expect(find.text('تصحيح قراءة العداد وتحسينات الواجهة'), findsOneWidget);
      expect(find.text('ابدأ الآن'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('ابدأ الآن'));
      await tester.pumpAndSettle();

      expect(find.text('تحديث جديد لتطبيق My Cars'), findsNothing);
      expect(await WhatsNewCoordinator.shouldShow(prefs: prefs), isFalse);
    });

    test('FeatureBadgesNotifier activates all 5 badges and handles 1-time and 2-time dismissals permanently', () async {
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Before activation: no badges shown
      expect(container.read(featureBadgesProvider), isEmpty);

      // Activate after What's New dialog
      await container
          .read(featureBadgesProvider.notifier)
          .activateForCurrentRelease(prefs: prefs);
      final initial = container.read(featureBadgesProvider);
      expect(initial.keys, containsAll(FeatureBadgeKey.values));
      expect(initial[FeatureBadgeKey.dashboardUpcomingMaintenance], 1);
      expect(initial[FeatureBadgeKey.maintenanceAddInvoiceImage], 2);

      // Dismiss 1-time badge -> disappears immediately
      await container
          .read(featureBadgesProvider.notifier)
          .dismiss(FeatureBadgeKey.dashboardUpcomingMaintenance, prefs: prefs);
      expect(
        container
            .read(featureBadgesProvider)
            .containsKey(FeatureBadgeKey.dashboardUpcomingMaintenance),
        isFalse,
      );

      // Dismiss 2-time invoice image badge once -> stays active with remaining count 1
      await container
          .read(featureBadgesProvider.notifier)
          .dismiss(FeatureBadgeKey.maintenanceAddInvoiceImage, prefs: prefs);
      expect(
        container
            .read(featureBadgesProvider)[FeatureBadgeKey.maintenanceAddInvoiceImage],
        1,
      );

      // Dismiss 2-time invoice image badge second time -> disappears permanently
      await container
          .read(featureBadgesProvider.notifier)
          .dismiss(FeatureBadgeKey.maintenanceAddInvoiceImage, prefs: prefs);
      expect(
        container
            .read(featureBadgesProvider)
            .containsKey(FeatureBadgeKey.maintenanceAddInvoiceImage),
        isFalse,
      );

      // Re-activating for the same release does NOT bring back dismissed badges
      await container
          .read(featureBadgesProvider.notifier)
          .activateForCurrentRelease(prefs: prefs);
      expect(
        container
            .read(featureBadgesProvider)
            .containsKey(FeatureBadgeKey.dashboardUpcomingMaintenance),
        isFalse,
      );
      expect(
        container
            .read(featureBadgesProvider)
            .containsKey(FeatureBadgeKey.maintenanceAddInvoiceImage),
        isFalse,
      );
    });
  });
}
