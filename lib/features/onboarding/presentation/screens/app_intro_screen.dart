import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';

/// موفر حالة التحقق مما إذا كان المستخدم قد شاهد الجولة الإرشادية
final hasSeenIntroProvider = FutureProvider<bool>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool('has_seen_intro') ?? false;
});

/// شاشة الجولة الإرشادية للمستخدمين الجدد (SCR-01 - App Intro Screen)
/// تعرض 3 صفحات منزلقة توضح ميزات التطبيق الرئيسية
class AppIntroScreen extends ConsumerStatefulWidget {
  const AppIntroScreen({super.key});

  @override
  ConsumerState<AppIntroScreen> createState() => _AppIntroScreenState();
}

class _AppIntroScreenState extends ConsumerState<AppIntroScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isCompleting = false;

  final List<_IntroPageData> _pages = const [
    _IntroPageData(
      title: 'إدارة متكاملة لسياراتك',
      description:
          'تتبع سجلات الصيانة ومواعيد تغيير الزيت والتكاليف بسهولة تامة.',
      mainIcon: Icons.directions_car_rounded,
      secondaryIcons: [
        Icons.build_circle_rounded,
        Icons.water_drop_rounded,
        Icons.speed_rounded,
      ],
      gradientColors: [Color(0xFF0D254C), Color(0xFF1E40AF)],
      accentColor: Color(0xFF38BDF8),
    ),
    _IntroPageData(
      title: 'أمان وخصوصية 100%',
      description:
          'يعمل التطبيق بدون إنترنت (Offline-First). بياناتك محفوظة في جهازك مع نسخ احتياطي تلقائي ذكي.',
      mainIcon: Icons.verified_user_rounded,
      secondaryIcons: [
        Icons.cloud_off_rounded,
        Icons.storage_rounded,
        Icons.backup_rounded,
      ],
      gradientColors: [Color(0xFF065F46), Color(0xFF059669)],
      accentColor: Color(0xFF34D399),
    ),
    _IntroPageData(
      title: 'تقارير وفواتير احترافية',
      description:
          'استخرج فواتير صيانة وتقارير شاملة لسيارتك بصيغة PDF بضغطة زر.',
      mainIcon: Icons.analytics_rounded,
      secondaryIcons: [
        Icons.picture_as_pdf_rounded,
        Icons.pie_chart_rounded,
        Icons.receipt_long_rounded,
      ],
      gradientColors: [Color(0xFF4338CA), Color(0xFF6366F1)],
      accentColor: Color(0xFFA5B4FC),
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// إتمام الجولة الإرشادية وحفظ القيمة في SharedPreferences
  Future<void> _completeIntro() async {
    if (_isCompleting) return;
    setState(() => _isCompleting = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('has_seen_intro', true);
      ref.invalidate(hasSeenIntroProvider);
    } catch (_) {
      // الاستمرار في التوجيه حتى لو حدث استثناء في التخزين
    }

    if (!mounted) return;
    Navigator.pushReplacementNamed(context, AppRouter.onboarding);
  }

  void _onNextPressed() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _completeIntro();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLastPage = _currentPage == _pages.length - 1;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              // 1. الشريط العلوي: شعار التطبيق وزر التخطي
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // شعار التطبيق المصغر مع الاسم
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0D254C), Color(0xFF1E40AF)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF0D254C).withValues(alpha: 0.2),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.directions_car_filled_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'My Cars',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),

                    // زر التخطي (يختفي في الصفحة الأخيرة)
                    AnimatedOpacity(
                      opacity: isLastPage ? 0.0 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      child: isLastPage
                          ? const SizedBox(width: 50, height: 36)
                          : TextButton(
                              onPressed: _completeIntro,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.textSecondary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                              child: const Text(
                                'تخطي',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),

              // 2. محتوى الصفحات المنزلقة (PageView)
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _pages.length,
                  onPageChanged: (index) {
                    setState(() => _currentPage = index);
                  },
                  itemBuilder: (context, index) {
                    return _buildPageItem(_pages[index]);
                  },
                ),
              ),

              // 3. الجزء السفلي: مؤشر النقاط وزر التالي / ابدأ الآن
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // مؤشر النقاط (Dot Indicator)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _pages.length,
                        (index) => _buildDot(index == _currentPage),
                      ),
                    ),

                    const SizedBox(height: 28),

                    // زر الإجراء الرئيسي
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _isCompleting ? null : _onNextPressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 3,
                          shadowColor: AppColors.primary.withValues(alpha: 0.4),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _isCompleting
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    isLastPage ? 'ابدأ الآن' : 'التالي',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    isLastPage
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.arrow_back_rounded,
                                    size: 20,
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// بناء صفحة واحدة من الصفحات الإرشادية بتصميم متجاوب
  Widget _buildPageItem(_IntroPageData data) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Spacer(flex: 1),

                  // الرسمة المركزية التوضيحية
                  _buildIllustration(data),

                  const SizedBox(height: 36),

                  // العنوان الرئيسي
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      data.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // الوصف الإرشادي
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      data.description,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.6,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),

                  const Spacer(flex: 2),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// الرسمة التوضيحية ذات التدرج اللوني والأيقونات الطافية
  Widget _buildIllustration(_IntroPageData data) {
    return SizedBox(
      width: 220,
      height: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // حلقة توهج خلفية ناعمة
          Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: data.accentColor.withValues(alpha: 0.12),
            ),
          ),

          // الدائرة الرئيسية المتدرجة
          Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: data.gradientColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: data.gradientColors.first.withValues(alpha: 0.35),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                data.mainIcon,
                size: 72,
                color: Colors.white,
              ),
            ),
          ),

          // شارات طافية محيطة (Floating Badges)
          Positioned(
            top: 10,
            right: 18,
            child: _buildFloatingBadge(
              icon: data.secondaryIcons[0],
              accentColor: data.accentColor,
            ),
          ),
          Positioned(
            bottom: 14,
            left: 14,
            child: _buildFloatingBadge(
              icon: data.secondaryIcons[1],
              accentColor: data.accentColor,
            ),
          ),
          Positioned(
            bottom: 24,
            right: 8,
            child: _buildFloatingBadge(
              icon: data.secondaryIcons[2],
              accentColor: data.accentColor,
              size: 38,
              iconSize: 18,
            ),
          ),
        ],
      ),
    );
  }

  /// شارة أيقونة طافية تعزز الفخامة والجمالية
  Widget _buildFloatingBadge({
    required IconData icon,
    required Color accentColor,
    double size = 44,
    double iconSize = 22,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: accentColor.withValues(alpha: 0.3),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: Icon(
          icon,
          size: iconSize,
          color: AppColors.primary,
        ),
      ),
    );
  }

  /// نقطة في مؤشر الصفحات (Animated Dot)
  Widget _buildDot(bool isActive) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      height: 8,
      width: isActive ? 28 : 8,
      decoration: BoxDecoration(
        color: isActive ? AppColors.primary : const Color(0xFFCBD5E1),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}

/// بيانات الصفحة في الجولة الإرشادية
class _IntroPageData {
  final String title;
  final String description;
  final IconData mainIcon;
  final List<IconData> secondaryIcons;
  final List<Color> gradientColors;
  final Color accentColor;

  const _IntroPageData({
    required this.title,
    required this.description,
    required this.mainIcon,
    required this.secondaryIcons,
    required this.gradientColors,
    required this.accentColor,
  });
}
