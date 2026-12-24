import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/dashboard/presentation/widgets/whats_new_dialog.dart';

/// مفاتيح العلامات الإرشادية المؤقتة التي تظهر بعد مشاهدة نافذة التحديث الجديد
enum FeatureBadgeKey {
  /// بطاقة «الصيانة القادمة» في الصفحة الرئيسية (مرة واحدة)
  dashboardUpcomingMaintenance(1),

  /// تبويبة «سجل الصيانة» في صفحة الصيانة (مرة واحدة)
  maintenanceHistoryTab(1),

  /// زر «إضافة صيانة» في صفحة الصيانة (مرة واحدة)
  maintenanceAddButton(1),

  /// خيار «هل توجد أعمال صيانة إضافية ضمن هذه الفاتورة؟» داخل شاشة إضافة الصيانة (مرة واحدة)
  maintenanceAdditionalItems(1),

  /// زر «إضافة صورة» داخل شاشة إضافة الصيانة (مرتين للدلالة على دعم تعدد الصور)
  maintenanceAddInvoiceImage(2),

  /// عنصر «النسخ الاحتياطي واستعادة البيانات» في صفحة الإعدادات (مرة واحدة)
  settingsBackupTile(1);

  final int initialCount;
  const FeatureBadgeKey(this.initialCount);
}

/// مزود حالة العلامات النشطة مع عدد المرات المتبقية لكل علامة
final featureBadgesProvider =
    NotifierProvider<FeatureBadgesNotifier, Map<FeatureBadgeKey, int>>(
      FeatureBadgesNotifier.new,
    );

class FeatureBadgesNotifier extends Notifier<Map<FeatureBadgeKey, int>> {
  static const String _keyActivatedVersion = 'feature_badges_activated_version';

  static String _remainingKey(FeatureBadgeKey key, String version) =>
      'feature_badge_rem_${key.name}_$version';

  @override
  Map<FeatureBadgeKey, int> build() {
    _loadFromPrefs();
    return const <FeatureBadgeKey, int>{};
  }

  Future<void> _loadFromPrefs({SharedPreferences? prefs}) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      const version = WhatsNewCoordinator.currentReleaseVersion;
      final activated = sp.getString(_keyActivatedVersion) == version;
      if (!activated) return;

      final active = <FeatureBadgeKey, int>{};
      for (final key in FeatureBadgeKey.values) {
        final stored = sp.getInt(_remainingKey(key, version));
        final rem = stored ?? key.initialCount;
        if (rem > 0) {
          active[key] = rem;
        }
      }
      if (ref.mounted) {
        state = active;
      }
    } catch (_) {}
  }

  /// تفعيل علامات التحديث الجديد فور إغلاق نافذة «ما الجديد في هذا التحديث» (ابدأ الآن)
  Future<void> activateForCurrentRelease({SharedPreferences? prefs}) async {
    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      const version = WhatsNewCoordinator.currentReleaseVersion;
      await sp.setString(_keyActivatedVersion, version);

      final active = <FeatureBadgeKey, int>{};
      for (final key in FeatureBadgeKey.values) {
        final stored = sp.getInt(_remainingKey(key, version));
        final rem = stored ?? key.initialCount;
        if (stored == null) {
          await sp.setInt(_remainingKey(key, version), rem);
        }
        if (rem > 0) {
          active[key] = rem;
        }
      }
      if (ref.mounted) {
        state = active;
      }
    } catch (_) {}
  }

  /// إنقاص عداد العلامة بواحد عند التفاعل معها، وإخفائها نهائياً عند الوصول إلى 0
  Future<void> dismiss(
    FeatureBadgeKey key, {
    SharedPreferences? prefs,
  }) async {
    final currentRem = state[key];
    if (currentRem == null || currentRem <= 0) return;

    final nextRem = currentRem - 1;
    final nextMap = Map<FeatureBadgeKey, int>.from(state);
    if (nextRem <= 0) {
      nextMap.remove(key);
    } else {
      nextMap[key] = nextRem;
    }
    state = nextMap;

    try {
      final sp = prefs ?? await SharedPreferences.getInstance();
      const version = WhatsNewCoordinator.currentReleaseVersion;
      await sp.setInt(_remainingKey(key, version), nextRem);
    } catch (_) {}
  }
}

/// شارة «جديد» الحمراء الكبيرة والبارزة
class FeatureNewBadge extends StatelessWidget {
  final String label;

  const FeatureNewBadge({super.key, this.label = 'جديد'});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFDC2626),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFDC2626).withValues(alpha: 0.45),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// غلاف يعرض شارة «جديد» الحمراء البارزة فقط فوق الزر أو البطاقة دون تظليل أو تحديد كامل
class FeatureNewHighlight extends StatelessWidget {
  final bool active;
  final Widget child;
  final BorderRadius borderRadius;
  final String badgeLabel;
  final bool badgeOutsideTop;

  const FeatureNewHighlight({
    super.key,
    required this.active,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.badgeLabel = 'جديد',
    this.badgeOutsideTop = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!active) return child;

    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: badgeOutsideTop ? -11 : 8,
          left: 8,
          child: IgnorePointer(child: FeatureNewBadge(label: badgeLabel)),
        ),
      ],
    );
  }
}
