import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../app/theme/app_colors.dart';
import '../../core/utils/image_path_helper.dart';
import '../../data/models/vehicle_model.dart';
import '../../features/dashboard/presentation/controllers/bottom_nav_controller.dart';
import '../../features/onboarding/presentation/controllers/user_controller.dart';
import '../../features/vehicles/presentation/controllers/vehicle_controller.dart';

/// مكون القائمة الجانبية الموحد والقابل لإعادة الاستخدام (Reusable App Drawer)
/// يعرض بيانات المستخدم الحالية، السيارة النشطة، وروابط التنقل السريع لكافة أقسام التطبيق
class AppDrawer extends ConsumerWidget {
  final String? customUserName;
  final String? customProfileImagePath;
  final VehicleModel? customActiveVehicle;

  const AppDrawer({
    super.key,
    this.customUserName,
    this.customProfileImagePath,
    this.customActiveVehicle,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final topPadding = MediaQuery.of(context).padding.top;

    // استرجاع بيانات المستخدم النشط
    final userProfileAsync = ref.watch(userProfileNotifierProvider);
    final userProfile = userProfileAsync.value;
    final String userName =
        customUserName ?? (userProfile?.displayName ?? 'المستخدم');
    final String? profileImagePath =
        customProfileImagePath ?? userProfile?.profileImagePath;

    // استرجاع السيارة النشطة
    final activeVehicle =
        customActiveVehicle ?? ref.watch(activeVehicleProvider);

    return Drawer(
      backgroundColor: const Color(0xFFF8FAFC),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(28),
          bottomLeft: Radius.circular(28),
        ),
      ),
      child: Column(
        children: [
          // 1. الترويسة العلوية للـ Drawer
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
              top: topPadding + 20,
              bottom: 24,
              right: 20,
              left: 20,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  Color(0xFF071B36),
                  Color(0xFF0B2548),
                  Color(0xFF1E3A8A),
                ],
              ),
              borderRadius: BorderRadius.only(bottomLeft: Radius.circular(28)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x26071B36),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // شعار التطبيق كعلامة مائية خفيفة في الخلفية
                Positioned(
                  left: -5,
                  bottom: -5,
                  child: Opacity(
                    opacity: 0.12,
                    child: Image.asset(
                      'images/icon1.png',
                      width: 95,
                      height: 95,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // صورة المستخدم الشخصية
                    Container(
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF38BDF8),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF38BDF8)
                                .withValues(alpha: 0.35),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: () {
                          final resolved = ImagePathHelper.resolveSync(
                            profileImagePath,
                          );
                          if (resolved != null && File(resolved).existsSync()) {
                            return Image.file(
                              File(resolved),
                              fit: BoxFit.cover,
                            );
                          }
                          return Container(
                            color: const Color(0xFF1E88E5),
                            child: const Icon(
                              Icons.person_rounded,
                              color: Colors.white,
                              size: 34,
                            ),
                          );
                        }(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      userName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    // شارة السيارة النشطة
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFF38BDF8).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.directions_car_rounded,
                            color: Color(0xFF38BDF8),
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              activeVehicle != null
                                  ? 'السيارة النشطة: ${activeVehicle.nickname}'
                                  : 'لا توجد سيارة نشطة',
                              style: const TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 2. قائمة الروابط
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              children: [
                // 1. زر العودة إلى الشاشة الرئيسية (أول زر)
                _buildDrawerItem(
                  icon: Icons.home_rounded,
                  iconColor: const Color(0xFF2563EB),
                  iconBg: const Color(0xFFEFF6FF),
                  title: 'الرئيسية',
                  subtitle: 'لوحة التحكم والمؤشرات الحيوية',
                  onTap: () => _navigateToTab(context, ref, 2),
                ),
                const SizedBox(height: 10),
                _buildDrawerItem(
                  icon: Icons.directions_car_rounded,
                  iconColor: const Color(0xFF10B981),
                  iconBg: const Color(0xFFECFDF5),
                  title: 'إدارة المركبات',
                  subtitle: 'عرض وإضافة وتبديل السيارات',
                  onTap: () => _navigateToTab(context, ref, 0),
                ),
                const SizedBox(height: 10),
                _buildDrawerItem(
                  icon: Icons.build_rounded,
                  iconColor: const Color(0xFF3B82F6),
                  iconBg: const Color(0xFFEFF6FF),
                  title: 'سجل الصيانة',
                  subtitle: 'متابعة عمليات الصيانة والتكاليف',
                  onTap: () => _navigateToTab(context, ref, 1),
                ),
                const SizedBox(height: 10),
                _buildDrawerItem(
                  icon: Icons.folder_shared_rounded,
                  iconColor: const Color(0xFF1565C0),
                  iconBg: const Color(0xFFE3F2FD),
                  title: 'محفظة الوثائق',
                  subtitle: 'إدارة رخص القيادة وأوراق السيارة',
                  onTap: () {
                    Navigator.pop(context);
                    if (ModalRoute.of(context)?.settings.name !=
                        AppRouter.documentsWallet) {
                      Navigator.pushNamed(context, AppRouter.documentsWallet);
                    }
                  },
                ),
                const SizedBox(height: 10),
                _buildDrawerItem(
                  icon: Icons.insert_chart_rounded,
                  iconColor: const Color(0xFF8B5CF6),
                  iconBg: const Color(0xFFF5F3FF),
                  title: 'التقارير والإحصاءات',
                  subtitle: 'تحليل المصروفات والرسوم البيانية',
                  onTap: () => _navigateToTab(context, ref, 3),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  child: Divider(height: 1, color: AppColors.borderLight),
                ),
                _buildDrawerItem(
                  icon: Icons.settings_rounded,
                  iconColor: const Color(0xFF0EA5E9),
                  iconBg: const Color(0xFFF0F9FF),
                  title: 'الإعدادات والمزيد',
                  subtitle: 'النسخ الاحتياطي ومعلومات النظام',
                  onTap: () => _navigateToTab(context, ref, 4),
                ),
              ],
            ),
          ),

          // 3. البطاقة السفلية (شعار التطبيق ومعلومات المطور)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0F172A).withValues(alpha: 0.16),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'images/icon1.png',
                        width: 28,
                        height: 28,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'My Cars — صيانة السيارات',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(height: 1, color: Colors.white.withValues(alpha: 0.12)),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: const [
                          Icon(
                            Icons.code_rounded,
                            color: Color(0xFFF59E0B),
                            size: 18,
                          ),
                          SizedBox(width: 5),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'تطوير وهندسة برمجية',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFF94A3B8),
                                    fontSize: 12,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  ' - king saeed',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'الإصدار 1.0.2',
                        style: TextStyle(
                          color: Color(0xFF38BDF8),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// التنقل الذكي إلى تبويبات التطبيق الرئيسية مع الحفاظ على القائمة السفلية
  void _navigateToTab(BuildContext context, WidgetRef ref, int targetIndex) {
    Navigator.of(context).pop(); // إغلاق القائمة الجانبية أولاً
    ref.read(bottomNavIndexProvider.notifier).setIndex(targetIndex);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  /// بطاقة زر موحدة داخل القائمة الجانبية
  Widget _buildDrawerItem({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderLight),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadow.withValues(alpha: 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
