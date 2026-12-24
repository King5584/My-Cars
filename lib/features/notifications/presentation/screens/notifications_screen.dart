import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../data/models/app_notification_model.dart';
import '../../../../data/repositories/vehicle_repository.dart';
import '../../../../shared/widgets/app_blue_app_bar.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
import '../controllers/notifications_controller.dart';

enum _NotificationFilter { all, unread, oil, document, maintenance, tip }

/// شاشة مركز الإشعارات والتنبيهات داخل التطبيق بتصميم عصري ومنظم
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  _NotificationFilter _selectedFilter = _NotificationFilter.all;

  IconData _iconForType(String type) {
    switch (type) {
      case AppNotificationType.oil:
        return Icons.water_drop_rounded;
      case AppNotificationType.document:
        return Icons.description_rounded;
      case AppNotificationType.maintenance:
        return Icons.build_circle_rounded;
      case AppNotificationType.tip:
        return Icons.lightbulb_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  String _categoryLabelForType(String type) {
    switch (type) {
      case AppNotificationType.oil:
        return 'زيت المحرك';
      case AppNotificationType.document:
        return 'الوثائق';
      case AppNotificationType.maintenance:
        return 'الصيانة';
      case AppNotificationType.tip:
        return 'نصيحة';
      default:
        return 'تنبيه';
    }
  }

  Color _colorForType(AppNotificationModel item) {
    if (item.type == AppNotificationType.tip) {
      return const Color(0xFF2563EB); // معلوماتي: أزرق
    }
    if (item.type == AppNotificationType.oil) {
      final level = item.alertLevel ?? 0;
      if (level == 25 || level == 50 || (level >= 100 && level <= 400)) {
        return const Color(0xFF16A34A); // تذكير ومتابعة: أخضر
      }
      if (level == 80 || level == 500) {
        return const Color(0xFFF97316); // تنبيه قريب: برتقالي
      }
      if (level == 90 ||
          (level >= 700 && level < 1200) ||
          (level >= 1300 && level < 2400)) {
        return const Color(0xFFB91C1C); // تحذير شديد: أحمر داكن
      }
      return const Color(0xFFDC2626); // ضرورة التغيير: أحمر
    }
    if (item.type == AppNotificationType.document) {
      final stage = item.alertLevel ?? 30;
      if (stage >= 90) return const Color(0xFF2563EB);
      if (stage >= 30) return const Color(0xFFF97316);
      return const Color(0xFFDC2626);
    }
    switch (item.type) {
      case AppNotificationType.maintenance:
        return AppColors.primary;
      default:
        return const Color(0xFF2563EB);
    }
  }

  List<AppNotificationModel> _applyFilter(List<AppNotificationModel> list) {
    return switch (_selectedFilter) {
      _NotificationFilter.all => list,
      _NotificationFilter.unread => list.where((e) => !e.isRead).toList(),
      _NotificationFilter.oil =>
        list.where((e) => e.type == AppNotificationType.oil).toList(),
      _NotificationFilter.document =>
        list.where((e) => e.type == AppNotificationType.document).toList(),
      _NotificationFilter.maintenance =>
        list.where((e) => e.type == AppNotificationType.maintenance).toList(),
      _NotificationFilter.tip =>
        list.where((e) => e.type == AppNotificationType.tip).toList(),
    };
  }

  String _filterLabel(_NotificationFilter filter) {
    return switch (filter) {
      _NotificationFilter.all => 'الكل',
      _NotificationFilter.unread => 'غير مقروءة',
      _NotificationFilter.oil => 'الزيت',
      _NotificationFilter.document => 'الوثائق',
      _NotificationFilter.maintenance => 'الصيانة',
      _NotificationFilter.tip => 'نصائح',
    };
  }

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(appNotificationsProvider);
    final unreadCount = ref.watch(unreadNotificationsCountProvider).value ?? 0;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: const AppBlueAppBar(title: 'الإشعارات والتنبيهات'),
      body: notificationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) =>
            const Center(child: Text('تعذر تحميل الإشعارات')),
        data: (notifications) {
          if (notifications.isEmpty) {
            return _buildEmptyState(
              icon: Icons.notifications_none_rounded,
              title: 'لا توجد إشعارات حالياً',
              subtitle:
                  'ستظهر هنا تنبيهات تغيير الزيت وانتهاء الوثائق ومواعيد الصيانة القادمة ونصائح العناية بسيارتك.',
            );
          }

          final filtered = _applyFilter(notifications);

          return Column(
            children: [
              // 1. شريط الملخص والإجراءات السريعة (قراءة الكل / حذف الكل)
              _buildActionsBar(
                totalCount: notifications.length,
                unreadCount: unreadCount,
              ),

              // 2. شرائح التصفية الأنيقة
              _buildFilterChips(notifications),

              // 3. قائمة الإشعارات
              Expanded(
                child: filtered.isEmpty
                    ? _buildEmptyState(
                        icon: Icons.filter_list_off_rounded,
                        title: 'لا توجد إشعارات في هذا التصنيف',
                        subtitle:
                            'جرّب اختيار «الكل» لاستعراض جميع التنبيهات المتوفرة.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (ctx, index) {
                          return _buildNotificationCard(
                            context,
                            filtered[index],
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActionsBar({
    required int totalCount,
    required int unreadCount,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: unreadCount > 0
                  ? AppColors.primary.withValues(alpha: 0.1)
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  unreadCount > 0
                      ? Icons.mark_email_unread_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 14,
                  color: unreadCount > 0
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 5),
                Text(
                  unreadCount > 0
                      ? '$unreadCount غير مقروء'
                      : 'الكل مقروء ($totalCount)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: unreadCount > 0
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          if (unreadCount > 0)
            TextButton.icon(
              onPressed: () {
                ref.read(notificationsActionsProvider).markAllAsRead();
              },
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.done_all_rounded, size: 16),
              label: const Text(
                'قراءة الكل',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: () async {
              await ref.read(notificationsActionsProvider).clearAll();
              if (mounted) {
                AppTopFeedback.showInfo(context, 'تم حذف جميع الإشعارات');
              }
            },
            style: TextButton.styleFrom(
              foregroundColor: AppColors.statusDanger,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.delete_sweep_rounded, size: 16),
            label: const Text(
              'حذف الكل',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips(List<AppNotificationModel> all) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: _NotificationFilter.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = _NotificationFilter.values[index];
          final isSelected = _selectedFilter == filter;
          return ChoiceChip(
            label: Text(
              _filterLabel(filter),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : AppColors.textSecondary,
              ),
            ),
            selected: isSelected,
            showCheckmark: false,
            selectedColor: AppColors.primary,
            backgroundColor: Colors.white,
            side: BorderSide(
              color: isSelected ? AppColors.primary : AppColors.border,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            onSelected: (_) {
              setState(() => _selectedFilter = filter);
            },
          );
        },
      ),
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    AppNotificationModel item,
  ) {
    final color = _colorForType(item);
    final icon = _iconForType(item.type);
    final categoryLabel = _categoryLabelForType(item.type);
    final dateText = AppDateFormatter.format(
      item.scheduledAt ?? item.createdAt,
    );

    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          color: AppColors.statusDanger,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22),
            SizedBox(width: 6),
            Text(
              'حذف',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
      onDismissed: (_) {
        ref.read(notificationsActionsProvider).delete(item.id);
      },
      child: Material(
        color: item.isRead ? Colors.white : const Color(0xFFF8FBFF),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openNotificationTarget(context, item),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: item.isRead
                    ? AppColors.border
                    : color.withValues(alpha: 0.35),
                width: item.isRead ? 1 : 1.3,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadow.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // شريط جانبي ملون يعكس تصنيف وأهمية التنبيه
                  Container(
                    width: 4.5,
                    decoration: BoxDecoration(
                      color: item.isRead ? color.withValues(alpha: 0.35) : color,
                    ),
                  ),

                  // محتوى البطاقة
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // الصف العلوي: الأيقونة + العنوان + شارات التصنيف والحالة
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: color.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Icon(icon, color: color, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: color.withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Text(
                                            categoryLabel,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.bold,
                                              color: color,
                                            ),
                                          ),
                                        ),
                                        if (!item.isRead) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.statusDanger
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'جديد',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.statusDanger,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      item.title,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: item.isRead
                                            ? FontWeight.w600
                                            : FontWeight.bold,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 10),

                          // نص الإشعار
                          Text(
                            item.body,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                              height: 1.5,
                            ),
                          ),

                          const SizedBox(height: 12),
                          const Divider(height: 1, color: AppColors.borderLight),
                          const SizedBox(height: 8),

                          // الشريط السفلي: التاريخ + أزرار القراءة والحذف
                          Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_rounded,
                                size: 13,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                dateText,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const Spacer(),
                              if (!item.isRead)
                                InkWell(
                                  onTap: () {
                                    ref
                                        .read(notificationsActionsProvider)
                                        .markAsRead(item.id);
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.done_rounded,
                                          size: 14,
                                          color: AppColors.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        const Text(
                                          'مقروء',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 4),
                              InkWell(
                                onTap: () {
                                  ref
                                      .read(notificationsActionsProvider)
                                      .delete(item.id);
                                },
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.statusDanger.withValues(
                                      alpha: 0.08,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.delete_outline_rounded,
                                        size: 14,
                                        color: AppColors.statusDanger,
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'حذف',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.statusDanger,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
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

  Future<void> _openNotificationTarget(
    BuildContext context,
    AppNotificationModel item,
  ) async {
    if (!item.isRead) {
      await ref.read(notificationsActionsProvider).markAsRead(item.id);
    }
    if (!context.mounted) return;
    if (item.targetRoute != null && item.targetRoute!.isNotEmpty) {
      final vehicle = item.vehicleId == null
          ? null
          : await ref
                .read(vehicleRepositoryProvider)
                .getVehicleById(item.vehicleId!);
      if (!context.mounted) return;
      Navigator.pushNamed(context, item.targetRoute!, arguments: vehicle);
    } else {
      Navigator.pushNamed(context, AppRouter.dashboard);
    }
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.18),
                ),
              ),
              child: Icon(icon, size: 46, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
