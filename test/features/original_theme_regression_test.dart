import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_cars/app/app.dart';
import 'package:my_cars/app/theme/app_colors.dart';
import 'package:my_cars/app/theme/app_theme.dart';
import 'package:my_cars/features/settings/presentation/screens/settings_screen.dart';

void main() {
  group('Original Theme Restoration Regression Tests', () {
    testWidgets(
      'SettingsScreen does not display any appearance or dark/light mode controls',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'app_theme_mode': 'dark',
        });

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              locale: const Locale('ar'),
              supportedLocales: const [Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: AppTheme.lightTheme,
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('الإعدادات'), findsOneWidget);
        expect(find.text('المظهر'), findsNothing);
        expect(find.text('مظهر التطبيق'), findsNothing);
        expect(find.text('الوضع الليلي'), findsNothing);
        expect(find.text('الوضع النهاري'), findsNothing);
        expect(find.text('حسب النظام'), findsNothing);

        final ctx = tester.element(find.byType(SettingsScreen));
        expect(Theme.of(ctx).brightness, Brightness.light);
        expect(
          Theme.of(ctx).scaffoldBackgroundColor,
          AppColors.scaffoldBackground,
        );
      },
    );

    testWidgets(
      'MyCarsApp ignores legacy app_theme_mode preference and stays on original light theme even under dark platform brightness',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'app_theme_mode': 'dark',
          'has_seen_intro': false,
        });

        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(
          () => tester.platformDispatcher.clearPlatformBrightnessTestValue(),
        );

        await tester.pumpWidget(const ProviderScope(child: MyCarsApp()));
        await tester.pump();

        final materialApp = tester.widget<MaterialApp>(
          find.byType(MaterialApp),
        );
        expect(materialApp.theme?.brightness, Brightness.light);
        expect(materialApp.darkTheme, isNull);
        expect(materialApp.themeMode, ThemeMode.system);
      },
    );
  });
}
