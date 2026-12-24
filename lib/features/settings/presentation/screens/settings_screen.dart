import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/currency_constants.dart';
import '../../../../core/services/feature_discovery_badges.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../shared/widgets/app_blue_app_bar.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
import '../controllers/currency_controller.dart';
import '../../../dashboard/presentation/controllers/bottom_nav_controller.dart';
import '../../../onboarding/presentation/controllers/user_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';
import '../../../notifications/presentation/controllers/notifications_controller.dart';

/// شاشة المزيد والإعدادات بتصميم احترافي (Premium Design)
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  bool _systemNotificationsEnabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshSystemNotificationStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshSystemNotificationStatus(fromResume: true);
    }
  }

  Future<void> _refreshSystemNotificationStatus({
    bool fromResume = false,
  }) async {
    try {
      final enabled = await ref
          .read(notificationServiceProvider)
          .areSystemNotificationsEnabled();
      if (!mounted) return;
      final becameEnabled =
          fromResume && !_systemNotificationsEnabled && enabled;
      if (enabled != _systemNotificationsEnabled) {
        setState(() => _systemNotificationsEnabled = enabled);
      }
      if (becameEnabled) {
        final masterEnabled =
            ref.read(notificationsEnabledProvider).value ?? true;
        if (masterEnabled) {
          await ref
              .read(notificationPreferencesProvider.notifier)
              .refreshEnabledOilReminders();
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final userProfile = ref.watch(userProfileNotifierProvider).value;
    final userName = userProfile?.displayName ?? 'المستخدم';
    final profileImagePath = userProfile?.profileImagePath;
    final activeVehicle = ref.watch(activeVehicleProvider);

    final isPushedRoute = ModalRoute.of(context)?.isFirst == false;

    return PopScope(
      canPop: !isPushedRoute,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRouter.dashboard,
          (route) => false,
        );
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        appBar: const AppBlueAppBar(title: 'الإعدادات'),
        body: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. بطاقة الملف الشخصي (Profile Card)
              _buildSectionTitle('الحساب الشخصي'),
              const SizedBox(height: 10),
              _buildProfileCard(
                context,
                userName,
                profileImagePath,
                activeVehicle,
              ),

              const SizedBox(height: 28),

              // 2. قائمة الخيارات العامة (General Settings)
              _buildSectionTitle('الإعدادات العامة'),
              const SizedBox(height: 10),
              _buildOptionsGroup(context, ref),

              const SizedBox(height: 28),

              // 2.1 إعدادات التنبيهات والإشعارات
              _buildSectionTitle('إعدادات التنبيهات والإشعارات'),
              const SizedBox(height: 10),
              _buildNotificationSettingsGroup(context, ref),

              const SizedBox(height: 32),

              // 3. بطاقة عن التطبيق والمطور (About & Developer - Premium Card)
              _buildSectionTitle('عن النظام'),
              const SizedBox(height: 10),
              _buildAboutDeveloperCard(),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  /// عنوان القسم (Section Title)
  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: AppColors.textSecondary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  /// بطاقة الملف الشخصي
  Widget _buildProfileCard(
    BuildContext context,
    String userName,
    String? profileImagePath,
    dynamic activeVehicle,
  ) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.borderLight),
      ),
      shadowColor: AppColors.shadow.withValues(alpha: 0.05),
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.pushNamed(context, AppRouter.profileEdit);
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // الصورة الشخصية
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.primaryLight, width: 2),
                  color: AppColors.primaryLight.withValues(alpha: 0.5),
                ),
                child: ClipOval(
                  child: () {
                    final resolved = ImagePathHelper.resolveSync(
                      profileImagePath,
                    );
                    if (resolved != null && File(resolved).existsSync()) {
                      return Image.file(
                        File(resolved),
                        key: ValueKey(resolved),
                        fit: BoxFit.cover,
                      );
                    }
                    return const Icon(
                      Icons.person_rounded,
                      color: AppColors.primary,
                      size: 32,
                    );
                  }(),
                ),
              ),
              const SizedBox(width: 16),

              // بيانات المستخدم
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: activeVehicle != null
                            ? const Color(0xFFF0FDF4)
                            : const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        activeVehicle != null
                            ? 'السيارة: ${activeVehicle.nickname}'
                            : 'لا توجد سيارة نشطة',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: activeVehicle != null
                              ? const Color(0xFF166534)
                              : const Color(0xFF991B1B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // أيقونة التعديل
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.edit_rounded,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// مجموعة خيارات الإعدادات
  Widget _buildOptionsGroup(BuildContext context, WidgetRef ref) {
    final currentCurrency = ref
        .watch(appCurrencyProvider)
        .maybeWhen(data: (c) => c, orElse: () => AppCurrency.sar);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderLight),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildSettingTile(
            icon: Icons.currency_exchange_rounded,
            iconColor: const Color(0xFFF59E0B),
            iconBg: const Color(0xFFFEF3C7),
            title: 'تغيير عملة التطبيق',
            subtitle:
                'العملة الحالية: ${currentCurrency.nameAr} (${currentCurrency.symbol})',
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Text(
                currentCurrency.symbol,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFB45309),
                ),
              ),
            ),
            onTap: () => _showCurrencyDialog(context, ref, currentCurrency),
          ),
          const Divider(
            height: 1,
            indent: 60,
            endIndent: 16,
            color: AppColors.borderLight,
          ),
          FeatureNewHighlight(
            active: ref
                .watch(featureBadgesProvider)
                .containsKey(FeatureBadgeKey.settingsBackupTile),
            borderRadius: BorderRadius.circular(14),
            badgeOutsideTop: false,
            child: _buildSettingTile(
              icon: Icons.cloud_sync_rounded,
              iconColor: const Color(0xFF3B82F6),
              iconBg: const Color(0xFFEFF6FF),
              title: 'النسخ الاحتياطي واستعادة البيانات',
              subtitle: 'تصدير أو استيراد ملف قاعدة البيانات',
              onTap: () {
                ref
                    .read(featureBadgesProvider.notifier)
                    .dismiss(FeatureBadgeKey.settingsBackupTile);
                Navigator.pushNamed(context, AppRouter.backup);
              },
            ),
          ),
          const Divider(
            height: 1,
            indent: 60,
            endIndent: 16,
            color: AppColors.borderLight,
          ),
          _buildSettingTile(
            icon: Icons.insert_chart_rounded,
            iconColor: const Color(0xFF8B5CF6),
            iconBg: const Color(0xFFF5F3FF),
            title: 'التقارير والإحصاءات',
            subtitle: 'رسوم بيانية لمصاريف واستهلاك الصيانة',
            onTap: () => Navigator.pushNamed(context, AppRouter.reports),
          ),
          const Divider(
            height: 1,
            indent: 60,
            endIndent: 16,
            color: AppColors.borderLight,
          ),
          _buildSettingTile(
            icon: Icons.directions_car_rounded,
            iconColor: const Color(0xFF10B981),
            iconBg: const Color(0xFFECFDF5),
            title: 'إدارة السيارات',
            subtitle: 'عرض وإضافة وتعديل بيانات السيارات',
            onTap: () => ref.read(bottomNavIndexProvider.notifier).setIndex(0),
          ),
        ],
      ),
    );
  }

  Future<void> _handleMasterNotificationToggle(
    BuildContext context,
    WidgetRef ref,
    bool targetValue,
  ) async {
    final allowed = await ref
        .read(notificationPreferencesProvider.notifier)
        .setMasterEnabled(targetValue);
    final systemEnabled = await ref
        .read(notificationServiceProvider)
        .areSystemNotificationsEnabled();
    if (!mounted) return;
    setState(() => _systemNotificationsEnabled = systemEnabled);

    if (!context.mounted) return;
    if (targetValue) {
      if (allowed && systemEnabled) {
        AppTopFeedback.showSuccess(context, 'تم تفعيل الإشعارات بنجاح');
      } else {
        AppTopFeedback.showWarning(
          context,
          'يرجى السماح بالإشعارات من إعدادات الهاتف لتصلك التنبيهات',
        );
      }
    } else {
      AppTopFeedback.showInfo(context, 'تم إيقاف إشعارات التطبيق');
    }
  }

  /// مجموعة إعدادات التنبيهات والإشعارات المفصلة
  Widget _buildNotificationSettingsGroup(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(notificationsEnabledProvider).value ?? true;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderLight),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildSettingTile(
            icon: Icons.notifications_active_rounded,
            iconColor: AppColors.primary,
            iconBg: AppColors.primaryLight,
            title: 'الإشعارات والتنبيهات',
            subtitle: 'تفعيل أو إيقاف جميع إشعارات التطبيق',
            trailing: Switch.adaptive(
              value: enabled,
              activeTrackColor: AppColors.primary,
              onChanged: (value) =>
                  _handleMasterNotificationToggle(context, ref, value),
            ),
            onTap: () =>
                _handleMasterNotificationToggle(context, ref, !enabled),
          ),
          if (Platform.isAndroid && !_systemNotificationsEnabled) ...[
            const Divider(
              height: 1,
              indent: 60,
              endIndent: 16,
              color: AppColors.borderLight,
            ),
            _buildSettingTile(
              icon: Icons.settings_applications_rounded,
              iconColor: const Color(0xFFD97706),
              iconBg: const Color(0xFFFEF3C7),
              title: 'تفعيل الإشعارات من إعدادات الهاتف',
              subtitle: 'صلاحية الإشعارات معطلة حالياً على مستوى النظام',
              onTap: () => ref
                  .read(notificationServiceProvider)
                  .openNotificationSettings(),
            ),
          ],
        ],
      ),
    );
  }

  /// نافذة اختيار العملة
  void _showCurrencyDialog(
    BuildContext context,
    WidgetRef ref,
    AppCurrency current,
  ) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.currency_exchange_rounded,
                        color: Color(0xFFF59E0B),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تغيير عملة التطبيق',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'اختر العملة المستخدمة في عرض التكاليف والتقارير',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Divider(height: 1, color: AppColors.borderLight),
                const SizedBox(height: 10),
                ...AppCurrency.values.map((currency) {
                  final isSelected = currency == current;
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primaryLight.withValues(alpha: 0.35)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primary
                            : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      leading: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary
                              : const Color(0xFFF1F5F9),
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          currency.symbol,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      title: Text(
                        currency.nameAr,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w600,
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        'رمز العملة: ${currency.symbol} (${currency.code})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.primary,
                            )
                          : null,
                      onTap: () async {
                        Navigator.pop(ctx);
                        await ref
                            .read(appCurrencyProvider.notifier)
                            .setCurrency(currency);
                        if (context.mounted) {
                          AppTopFeedback.showSuccess(
                            context,
                            'تم تغيير العملة إلى ${currency.displayName} بنجاح',
                          );
                        }
                      },
                    ),
                  );
                }),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  /// بطاقة معلومات التطبيق والمطور (تصميم فخم)
  Widget _buildAboutDeveloperCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F172A),
            Color(0xFF1E293B),
            Color(0xFF334155),
          ], // تدرج رمادي داكن فخم
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.25),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          // رسمة زخرفية في الخلفية
          Positioned(
            right: -20,
            top: -20,
            child: Icon(
              Icons.directions_car_rounded,
              size: 120,
              color: Colors.white.withValues(alpha: 0.05),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // رأس البطاقة: اسم التطبيق والإصدار
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.handyman_rounded,
                        color: Color(0xFF38BDF8),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              'My Cars — صيانة السيارات',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              'الإصدار 1.0.2',
                              style: TextStyle(
                                fontSize: 13,
                                color: Color(0xFF94A3B8), // Slate 400
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 15),
                const Divider(color: Color(0xFF475569), height: 1),
                const SizedBox(height: 15),

                // مميزات التطبيق
                Row(
                  children: const [
                    Icon(
                      Icons.shield_rounded,
                      color: Color(0xFF10B981),
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'قاعدة بيانات محلية آمنة 100%  ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFFE2E8F0),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 15),

                // معلومات المطور
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.code_rounded,
                        color: Color(0xFFF59E0B),
                        size: 25,
                      ), // أيقونة كود برتقالية
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                'تطوير وهندسة برمجية',
                                style: TextStyle(
                                  color: Color(0xFF94A3B8),
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                ' - king saeed',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// عنصر مفرد في قائمة الإعدادات (ListTile مخصص)
  Widget _buildSettingTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[trailing, const SizedBox(width: 8)],
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
