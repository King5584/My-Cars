import 'package:flutter/material.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../domain/models/periodic_maintenance_models.dart';

/// بطاقة صيانة دورية قابلة لإعادة الاستخدام مرتبطة فعلياً بسجل الصيانة وقراءة العداد
class PeriodicMaintenanceCard extends StatelessWidget {
  final PeriodicMaintenanceEvaluation evaluation;
  final VehicleModel vehicle;
  final VoidCallback? onEditConfig;

  const PeriodicMaintenanceCard({
    super.key,
    required this.evaluation,
    required this.vehicle,
    this.onEditConfig,
  });

  Color _statusColor(PeriodicMaintenanceStatus status) {
    return switch (status) {
      PeriodicMaintenanceStatus.overdue => AppColors.statusDanger,
      PeriodicMaintenanceStatus.due => AppColors.statusDanger,
      PeriodicMaintenanceStatus.urgent => const Color(0xFFB91C1C),
      PeriodicMaintenanceStatus.warning => AppColors.statusWarning,
      PeriodicMaintenanceStatus.upcoming => AppColors.primary,
      PeriodicMaintenanceStatus.good => AppColors.statusGood,
      PeriodicMaintenanceStatus.noHistory => AppColors.textSecondary,
    };
  }

  IconData _iconForKey(String key) {
    return switch (key) {
      'brakes' || 'brake_fluid' => Icons.disc_full_rounded,
      'tires' || 'tire_pressure' || 'alignment' => Icons.trip_origin_rounded,
      'air_filter' || 'ac_filter' || 'ac' => Icons.air_rounded,
      'battery' || 'lights' || 'spark_plug' => Icons.bolt_rounded,
      'cooling' => Icons.thermostat_rounded,
      'transmission' => Icons.settings_rounded,
      'suspension' || 'belts' || 'exhaust' => Icons.build_rounded,
      'wipers' => Icons.water_drop_outlined,
      'fire_extinguisher' => Icons.local_fire_department_rounded,
      'general_inspection' => Icons.fact_check_rounded,
      _ => Icons.build_circle_rounded,
    };
  }

  String _formatKm(int km) {
    return km.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = evaluation.config;
    final statusColor = _statusColor(evaluation.status);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: evaluation.status == PeriodicMaintenanceStatus.overdue ||
                  evaluation.status == PeriodicMaintenanceStatus.due
              ? statusColor.withValues(alpha: 0.45)
              : AppColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _iconForKey(cfg.iconKey),
                  color: statusColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cfg.nameAr,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (cfg.descriptionAr.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        cfg.descriptionAr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      evaluation.status.labelAr,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ),
                  if (onEditConfig != null)
                    IconButton(
                      tooltip: 'تعديل فاصل الصيانة',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      icon: const Icon(
                        Icons.tune_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                      onPressed: onEditConfig,
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.borderLight),
          const SizedBox(height: 10),

          if (!evaluation.hasHistory) ...[
            Text(
              cfg.hasConfiguredInterval
                  ? 'لم يتم تسجيل تنفيذ سابق لهذه الصيانة بعد.'
                  : 'تتطلب هذه الصيانة تحديد الفاصل المناسب وفق توصية المصنع من الإعدادات.',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ] else ...[
            _buildInfoRow(
              'آخر تنفيذ',
              '${_formatKm(evaluation.lastExecution!.odometerKm)} كم · ${AppDateFormatter.format(evaluation.lastExecution!.date)}',
            ),
            if (evaluation.nextDueKm != null) ...[
              const SizedBox(height: 6),
              _buildInfoRow(
                'الاستحقاق القادم (مسافة)',
                '${_formatKm(evaluation.nextDueKm!)} كم',
              ),
            ],
            if (evaluation.nextDueDate != null) ...[
              const SizedBox(height: 6),
              _buildInfoRow(
                'الاستحقاق القادم (تاريخ)',
                AppDateFormatter.format(evaluation.nextDueDate!),
              ),
            ],
            const SizedBox(height: 6),
            _buildRemainingRow(statusColor),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  evaluation.dueReason != null
                      ? 'نسبة الاستهلاك (${evaluation.dueReason})'
                      : 'نسبة الاستهلاك',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  '${evaluation.progressPercentInt}%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: evaluation.visualProgress,
                minHeight: 7,
                backgroundColor: statusColor.withValues(alpha: 0.14),
                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              ),
            ),
          ],

          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 40,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  AppRouter.addMaintenance,
                  arguments: {
                    'vehicle': vehicle,
                    'category': cfg.linkedCategory,
                    'periodicTypeCode': cfg.typeCode,
                    'title': cfg.nameAr,
                  },
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: const Icon(Icons.check_circle_outline_rounded, size: 17),
              label: const Text(
                'تسجيل التنفيذ',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRemainingRow(Color statusColor) {
    final parts = <String>[];
    if (evaluation.overdueKm > 0) {
      parts.add('متجاوزة بـ ${_formatKm(evaluation.overdueKm)} كم');
    } else if (evaluation.remainingKm != null) {
      parts.add('المتبقي ${_formatKm(evaluation.remainingKm!)} كم');
    }
    if (evaluation.overdueDays > 0) {
      parts.add('متجاوزة بـ ${evaluation.overdueDays} يوماً');
    } else if (evaluation.remainingDays != null) {
      parts.add('المتبقي ${evaluation.remainingDays} يوماً');
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          'الوضع الحالي',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            parts.isEmpty ? 'جيدة' : parts.join(' · '),
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: statusColor,
            ),
          ),
        ),
      ],
    );
  }
}
