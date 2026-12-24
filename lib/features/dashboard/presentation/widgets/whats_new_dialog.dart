import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../app/theme/app_colors.dart';

/// منسق عرض نافذة «ما الجديد في هذا التحديث» مرة واحدة فقط لكل إصدار
class WhatsNewCoordinator {
  WhatsNewCoordinator._();

  static const String keySeenVersion = 'whats_new_seen_version';

  /// رقم الإصدار الحالي المرتبط بهذه النشرة (مطابق لـ pubspec.yaml)
  static const String currentReleaseVersion = '1.0.2+6';
  static const String displayReleaseVersion = '1.0.2';

  /// تعيد true إذا كان المستخدم جديداً أو قام بالتحديث من إصدار أقدم ولم يشاهد هذه النشرة بعد
  static Future<bool> shouldShow({SharedPreferences? prefs}) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      return sp.getString(keySeenVersion) != currentReleaseVersion;
    } catch (_) {
      return false;
    }
  }

  /// حفظ مشاهدة نشرة الإصدار الحالي حتى لا تتكرر مجدداً
  static Future<void> markSeen({SharedPreferences? prefs}) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      await sp.setString(keySeenVersion, currentReleaseVersion);
    } catch (_) {}
  }
}

class _WhatsNewFeatureItem {
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String description;

  const _WhatsNewFeatureItem({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.description,
  });
}

const List<_WhatsNewFeatureItem> _whatsNewFeatures = [
  _WhatsNewFeatureItem(
    icon: Icons.receipt_long_rounded,
    iconColor: Color(0xFF0284C7),
    iconBg: Color(0xFFE0F2FE),
    title: 'تسجيل عدة أعمال صيانة في فاتورة واحدة',
    description:
        'أضف العملية الرئيسية مع أي أعمال إضافية ضمن نفس الزيارة، وأرفق أكثر من صورة للفاتورة بسهولة.',
  ),
  _WhatsNewFeatureItem(
    icon: Icons.event_repeat_rounded,
    iconColor: Color(0xFF059669),
    iconBg: Color(0xFFD1FAE5),
    title: 'صيانات دورية ذكية مرتبطة بسجلك',
    description:
        'متابعة تلقائية للصيانات القادمة (مثل الفرامل والإطارات والفلاتر وغيرها) مع إمكانية تخصيص مواعيدها لكل سيارة.',
  ),
  _WhatsNewFeatureItem(
    icon: Icons.notifications_active_rounded,
    iconColor: Color(0xFFD97706),
    iconBg: Color(0xFFFEF3C7),
    title: 'نظام تنبيهات ومركز إشعارات متكامل',
    description:
        'تذكيرات شهرية لعمر الزيت، تنبيهات مبكرة قبل انتهاء الوثائق، ونصائح أسبوعية للعناية بسيارتك.',
  ),
  _WhatsNewFeatureItem(
    icon: Icons.folder_copy_rounded,
    iconColor: Color(0xFF2563EB),
    iconBg: Color(0xFFDBEAFE),
    title: 'نسخ احتياطي أقوى وحفظ مباشر في الهاتف',
    description:
        'حفظ النسخ مباشرة في مجلد Documents/MyCars_Backups الظاهر في مدير الملفات، مع خيار الحفظ في أي مكان آخر ومعاينة النسخة قبل الاستعادة.',
  ),
  _WhatsNewFeatureItem(
    icon: Icons.speed_rounded,
    iconColor: Color(0xFF7C3AED),
    iconBg: Color(0xFFEDE9FE),
    title: 'تصحيح قراءة العداد وتحسينات الواجهة',
    description:
        'إمكانية تصحيح آخر قراءة عداد بسهولة، وتنسيق أوضح لأرقام الممشى والتكاليف في جميع الشاشات.',
  ),
];

/// عرض نافذة «تحديث جديد لتطبيق My Cars» بحركة دخول ناعمة وتصميم متناسق مع هوية التطبيق
Future<void> showWhatsNewDialog(
  BuildContext context, {
  SharedPreferences? prefs,
}) async {
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'ما الجديد في التحديث',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogCtx, _, _) => const _WhatsNewDialogBody(),
    transitionBuilder: (dialogCtx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
  await WhatsNewCoordinator.markSeen(prefs: prefs);
}

class _WhatsNewDialogBody extends StatelessWidget {
  const _WhatsNewDialogBody();

  @override
  Widget build(BuildContext context) {
    final maxDialogHeight = MediaQuery.of(context).size.height * 0.82;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: maxDialogHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Material(
              color: Colors.white,
              elevation: 16,
              shadowColor: Colors.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(26),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. الترويسة الكحلية المتدرجة بهوية My Cars
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [
                          Color(0xFF071B36),
                          Color(0xFF0B2548),
                          Color(0xFF134074),
                        ],
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                              ),
                              child: const Text(
                                'الإصدار ${WhatsNewCoordinator.displayReleaseVersion}',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => Navigator.of(context).pop(),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: const Color(0xFF38BDF8).withValues(
                              alpha: 0.18,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF38BDF8).withValues(
                                alpha: 0.55,
                              ),
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Color(0xFF7DD3FC),
                            size: 28,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'تحديث جديد لتطبيق My Cars',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 18.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'أضفنا تحسينات ومزايا جديدة لتجربة أدق وأسهل في متابعة سيارتك وصيانتها',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            height: 1.5,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. قائمة المزايا الجديدة (قابلة للتمرير لتفادي أي Overflow)
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Column(
                        children: [
                          for (int i = 0; i < _whatsNewFeatures.length; i++) ...[
                            _buildFeatureTile(_whatsNewFeatures[i]),
                            if (i != _whatsNewFeatures.length - 1)
                              const SizedBox(height: 10),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // 3. زر البدء أسفل النافذة
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'ابدأ الآن',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureTile(_WhatsNewFeatureItem feature) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: feature.iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(feature.icon, color: feature.iconColor, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  feature.title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  feature.description,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
