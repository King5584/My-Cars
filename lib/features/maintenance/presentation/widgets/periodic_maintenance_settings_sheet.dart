import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/maintenance_categories.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
import '../../domain/models/periodic_maintenance_models.dart';
import '../controllers/periodic_maintenance_controller.dart';

/// فتح نافذة إعدادات الصيانة الدورية المستقلة للسيارة النشطة
Future<void> showPeriodicMaintenanceSettingsSheet(
  BuildContext context, {
  required VehicleModel vehicle,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollController) => _PeriodicMaintenanceSettingsSheet(
        vehicle: vehicle,
        scrollController: scrollController,
      ),
    ),
  );
}

class _PeriodicMaintenanceSettingsSheet extends ConsumerWidget {
  final VehicleModel vehicle;
  final ScrollController scrollController;

  const _PeriodicMaintenanceSettingsSheet({
    required this.vehicle,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configsAsync = ref.watch(vehicleMaintenanceConfigsProvider(vehicle.id));

    return SafeArea(
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'إعدادات الصيانة الدورية',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'السيارة: ${vehicle.nickname}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _showAddCustomDialog(context, ref),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('مخصصة'),
                ),
                IconButton(
                  tooltip: 'إعادة الإعدادات الافتراضية',
                  icon: const Icon(
                    Icons.restart_alt_rounded,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: () async {
                    await ref
                        .read(periodicMaintenanceActionsProvider)
                        .resetDefaults(vehicle.id);
                    if (context.mounted) {
                      AppTopFeedback.showSuccess(
                        context,
                        'تمت إعادة الإعدادات الافتراضية للسيارة',
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.borderLight),
          Expanded(
            child: configsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) =>
                  const Center(child: Text('تعذر تحميل إعدادات الصيانة')),
              data: (configs) {
                return ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: configs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, index) {
                    final cfg = configs[index];
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.scaffoldBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _showEditConfigDialog(context, ref, cfg),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cfg.nameAr,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _configSummary(cfg),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'تعديل الفاصل',
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 19,
                              color: AppColors.primary,
                            ),
                            onPressed: () =>
                                _showEditConfigDialog(context, ref, cfg),
                          ),
                          if (cfg.isCustom)
                            IconButton(
                              tooltip: 'حذف الصيانة المخصصة',
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 19,
                                color: AppColors.statusDanger,
                              ),
                              onPressed: () async {
                                await ref
                                    .read(periodicMaintenanceActionsProvider)
                                    .deleteCustomConfig(
                                      vehicleId: vehicle.id,
                                      configId: cfg.id,
                                    );
                                if (context.mounted) {
                                  AppTopFeedback.showInfo(
                                    context,
                                    'تم حذف الصيانة المخصصة',
                                  );
                                }
                              },
                            ),
                          Switch.adaptive(
                            value: cfg.isEnabled,
                            activeTrackColor: AppColors.primary,
                            onChanged: (val) => ref
                                .read(periodicMaintenanceActionsProvider)
                                .toggleEnabled(cfg, val),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _configSummary(VehicleMaintenanceConfigModel cfg) {
    final parts = <String>[cfg.dueType.labelAr];
    if (cfg.intervalKm != null && cfg.intervalKm! > 0) {
      parts.add('${cfg.intervalKm} كم');
    }
    if (cfg.intervalMonths != null && cfg.intervalMonths! > 0) {
      parts.add('${cfg.intervalMonths} شهر');
    }
    if (!cfg.hasConfiguredInterval) {
      parts.add('اضغط لتحديد الفاصل');
    }
    return parts.join(' • ');
  }

  Future<void> _showEditConfigDialog(
    BuildContext context,
    WidgetRef ref,
    VehicleMaintenanceConfigModel cfg,
  ) async {
    final kmCtrl = TextEditingController(
      text: cfg.intervalKm != null ? '${cfg.intervalKm}' : '',
    );
    final monthsCtrl = TextEditingController(
      text: cfg.intervalMonths != null ? '${cfg.intervalMonths}' : '',
    );
    var selectedType = cfg.dueType;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            cfg.nameAr,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<MaintenanceDueType>(
                  initialValue: selectedType,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'نوع الاستحقاق'),
                  items: MaintenanceDueType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(
                            t.labelAr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedType = v);
                  },
                ),
                const SizedBox(height: 12),
                if (selectedType == MaintenanceDueType.mileage ||
                    selectedType == MaintenanceDueType.whicheverFirst)
                  TextField(
                    controller: kmCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'فاصل الكيلومترات (كم)',
                      hintText: 'مثال: 10000',
                    ),
                  ),
                if (selectedType == MaintenanceDueType.whicheverFirst)
                  const SizedBox(height: 12),
                if (selectedType == MaintenanceDueType.time ||
                    selectedType == MaintenanceDueType.whicheverFirst)
                  TextField(
                    controller: monthsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'الفاصل بالأشهر',
                      hintText: 'مثال: 6 أو 12',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final km = int.tryParse(kmCtrl.text.trim());
      final months = int.tryParse(monthsCtrl.text.trim());
      await ref
          .read(periodicMaintenanceActionsProvider)
          .saveConfig(
            cfg.copyWith(
              dueType: selectedType,
              intervalKm: (km != null && km > 0) ? km : null,
              clearIntervalKm: km == null || km <= 0,
              intervalMonths: (months != null && months > 0) ? months : null,
              clearIntervalMonths: months == null || months <= 0,
              isEnabled: true,
            ),
          );
      if (context.mounted) {
        AppTopFeedback.showSuccess(context, 'تم تحديث إعدادات الصيانة بنجاح');
      }
    }
    kmCtrl.dispose();
    monthsCtrl.dispose();
  }

  Future<void> _showAddCustomDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameCtrl = TextEditingController();
    final kmCtrl = TextEditingController();
    final monthsCtrl = TextEditingController();
    var dueType = MaintenanceDueType.mileage;
    var category = MaintenanceCategories.periodicService;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'إضافة صيانة دورية مخصصة',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'اسم الصيانة',
                    hintText: 'مثال: تنظيف بوابة الهواء',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<MaintenanceDueType>(
                  initialValue: dueType,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'نوع الاستحقاق'),
                  items: MaintenanceDueType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(
                            t.labelAr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => dueType = v);
                  },
                ),
                const SizedBox(height: 12),
                if (dueType == MaintenanceDueType.mileage ||
                    dueType == MaintenanceDueType.whicheverFirst)
                  TextField(
                    controller: kmCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'فاصل الكيلومترات (كم)',
                    ),
                  ),
                if (dueType == MaintenanceDueType.whicheverFirst)
                  const SizedBox(height: 12),
                if (dueType == MaintenanceDueType.time ||
                    dueType == MaintenanceDueType.whicheverFirst)
                  TextField(
                    controller: monthsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'الفاصل بالأشهر',
                    ),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'التصنيف المرتبط'),
                  items: MaintenanceCategories.all
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(
                            c,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => category = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && nameCtrl.text.trim().isNotEmpty) {
      final km = int.tryParse(kmCtrl.text.trim());
      final months = int.tryParse(monthsCtrl.text.trim());
      await ref
          .read(periodicMaintenanceActionsProvider)
          .addCustomConfig(
            vehicleId: vehicle.id,
            nameAr: nameCtrl.text.trim(),
            dueType: dueType,
            intervalKm: (km != null && km > 0) ? km : null,
            intervalMonths: (months != null && months > 0) ? months : null,
            linkedCategory: category,
          );
      if (context.mounted) {
        AppTopFeedback.showSuccess(context, 'تمت إضافة الصيانة المخصصة بنجاح');
      }
    }
    nameCtrl.dispose();
    kmCtrl.dispose();
    monthsCtrl.dispose();
  }
}
