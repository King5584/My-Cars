import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../app/theme/app_colors.dart';
import '../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../features/onboarding/presentation/controllers/user_controller.dart';
import '../features/onboarding/presentation/screens/app_intro_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_screen.dart';

/// الشاشة التمهيدية لتحديد المسار الابتدائي تلقائياً:
/// 1. إذا كان المستخدم مسجلاً مسبقاً -> ينتقل للوحة التحكم مباشرة (DashboardScreen)
/// 2. إذا لم يشاهد الجولة الإرشادية بعد -> يعرض شاشة الجولة الإرشادية (AppIntroScreen)
/// 3. إذا شاهد الجولة الإرشادية ولم يسجل بعد -> يعرض شاشة إدخال الاسم (OnboardingScreen)
class AppStartupScreen extends ConsumerWidget {
  const AppStartupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userProfileAsync = ref.watch(userProfileNotifierProvider);
    final hasSeenIntroAsync = ref.watch(hasSeenIntroProvider);

    return userProfileAsync.when(
      loading: () => const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(
            color: AppColors.primary,
          ),
        ),
      ),
      error: (error, stack) => const AppIntroScreen(),
      data: (user) {
        if (user != null && user.displayName.trim().isNotEmpty) {
          return const DashboardScreen();
        }

        return hasSeenIntroAsync.when(
          loading: () => const Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: CircularProgressIndicator(
                color: AppColors.primary,
              ),
            ),
          ),
          error: (err, stack) => const AppIntroScreen(),
          data: (hasSeenIntro) {
            if (!hasSeenIntro) {
              return const AppIntroScreen();
            }
            return const OnboardingScreen();
          },
        );
      },
    );
  }
}
