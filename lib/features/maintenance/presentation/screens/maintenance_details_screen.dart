import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/maintenance_record_model.dart';
import '../../../settings/presentation/controllers/currency_controller.dart';
import '../controllers/maintenance_controller.dart';

/// شاشة عرض تفاصيل الصيانة (SCR-10)
/// تعرض تفاصيل العملية كاملة ومعاينة صورة الفاتورة المرفقة مع إمكانية التكبير والتصغير عبر InteractiveViewer
class MaintenanceDetailsScreen extends ConsumerWidget {
  final MaintenanceRecordModel record;

  const MaintenanceDetailsScreen({super.key, required this.record});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // مراقبة أحدث نسخة من السجل لتحديث الواجهة فور التعديل
    final recordAsync = ref.watch(maintenanceRecordDetailsProvider(record.id));
    final currentRecord = recordAsync.value ?? record;
    final currency = ref.watch(currencySymbolProvider);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        title: const Text('تفاصيل الصيانة'),
        actions: [
          IconButton(
            tooltip: 'تعديل السجل',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () {
              Navigator.pushNamed(
                context,
                AppRouter.addMaintenance,
                arguments: currentRecord,
              );
            },
          ),
          IconButton(
            tooltip: 'حذف السجل',
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.statusDanger,
            ),
            onPressed: () => _confirmDelete(context, ref, currentRecord),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. بطاقة العنوان والفئة والتاريخ
              _buildHeaderCard(currentRecord),

              const SizedBox(height: 10),

              // 2. بطاقة البيانات الفنية وقراءة العداد
              _buildTechnicalDetailsCard(currentRecord),
              const SizedBox(height: 10),

              // 3. بطاقة التكاليف المالية
              _buildCostCard(currency, currentRecord),

              const SizedBox(height: 8),

              // 4. الملاحظات (إن وجدت)
              if (currentRecord.notes != null &&
                  currentRecord.notes!.isNotEmpty) ...[
                const SizedBox(height: 10),
                _buildNotesCard(currentRecord.notes!),
              ],

              // 5. بطاقة الفاتورة المرفقة (تظهر فقط عند وجود صورة)
              if (currentRecord.invoiceImagePath != null &&
                  currentRecord.invoiceImagePath!.isNotEmpty) ...[
                const SizedBox(height: 10),
                _buildInvoiceCard(context, currentRecord.invoiceImagePath!),
              ],

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  /// 1. بطاقة العنوان والفئة
  Widget _buildHeaderCard(MaintenanceRecordModel item) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.build_circle_rounded,
                  color: AppColors.primary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.category,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: AppColors.borderLight),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(
                Icons.calendar_today_rounded,
                size: 16,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                'تاريخ الإجراء: ${AppDateFormatter.format(item.serviceDate)}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 2. بطاقة التكاليف
  Widget _buildCostCard(String currency, MaintenanceRecordModel item) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.payments_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 8),
              Text(
                'تفاصيل التكاليف',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (item.partsCostMinor > 0) ...[
            const SizedBox(height: 10),
            _buildDetailRow(
              'تكلفة قطع الغيار',
              '${(item.partsCostMinor / 100.0).toStringAsFixed(0)} $currency',
            ),
          ],
          if (item.laborCostMinor > 0) ...[
            const SizedBox(height: 10),
            _buildDetailRow(
              'أجرة الفني / اليد',
              '${(item.laborCostMinor / 100.0).toStringAsFixed(0)} $currency',
            ),
          ],
          _buildDetailRow(
            'إجمالي التكلفة',
            '${(item.totalCostMinor / 100.0).toStringAsFixed(0)} $currency',
            isHighlighted: true,
          ),
        ],
      ),
    );
  }

  /// 3. بطاقة البيانات الفنية
  Widget _buildTechnicalDetailsCard(MaintenanceRecordModel item) {
    final formattedOdo = item.odometerKm.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.speed_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 8),
              Text(
                'البيانات الفنية وقراءة العداد',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildDetailRow('قراءة العداد عند الصيانة', '$formattedOdo كم'),
          if (item.workshopName != null && item.workshopName!.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildDetailRow('مركز الصيانة / الورشة', item.workshopName!),
          ],
          if (item.oilType != null && item.oilType!.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildDetailRow('نوع الزيت المستخدم', item.oilType!),
          ],
          if (item.nextOilIntervalKm != null &&
              item.nextOilIntervalKm! > 0) ...[
            const SizedBox(height: 10),
            _buildDetailRow(
              'فترة تغيير الزيت القادمة',
              '${item.nextOilIntervalKm} كم',
            ),
          ],
        ],
      ),
    );
  }

  /// 4. بطاقة الفاتورة المرفقة وزر عرض الصورة التفاعلي
  Widget _buildInvoiceCard(BuildContext context, String imagePath) {
    final resolvedPath = ImagePathHelper.resolveSync(imagePath) ?? imagePath;
    final file = File(resolvedPath);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.receipt_long_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'فاتورة الصيانة المرفقة',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // معاينة مصغرة مع بطاقة التفاعل
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 72,
                    height: 72,
                    child: Image.file(
                      file,
                      fit: BoxFit.cover,
                      errorBuilder: (ctx, error, stackTrace) => Container(
                        color: AppColors.surfaceVariant,
                        child: const Icon(
                          Icons.broken_image_rounded,
                          color: AppColors.textSecondary,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'صورة الفاتورة متوفرة',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'يمكنك فتح الفاتورة وتكبيرها لقراءة التفاصيل والمبالغ',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // زر عرض صورة الفاتورة
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => showInvoiceZoomViewer(context, imagePath),
              icon: const Icon(
                Icons.receipt_rounded,
                color: Colors.white,
                size: 20,
              ),
              label: const Text(
                'عرض صورة الفاتورة',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 5. بطاقة الملاحظات
  Widget _buildNotesCard(String notes) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.notes_rounded,
                color: AppColors.textSecondary,
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'ملاحظات إضافية',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            notes,
            style: const TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    String title,
    String value, {
    bool isHighlighted = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: isHighlighted ? AppColors.primary : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  void _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    MaintenanceRecordModel item,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف سجل الصيانة'),
        content: Text(
          'هل أنت متأكد من حذف عملية "${item.title}"؟ لا يمكن التراجع عن هذا الإجراء.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.statusDanger,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final success = await ref
                  .read(maintenanceActionsProvider)
                  .deleteRecord(item.id, item.vehicleId);
              if (context.mounted) {
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم حذف سجل الصيانة بنجاح'),
                      backgroundColor: AppColors.statusGood,
                    ),
                  );
                  Navigator.pop(context);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('حدث خطأ أثناء حذف السجل'),
                      backgroundColor: AppColors.statusDanger,
                    ),
                  );
                }
              }
            },
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

/// دالة عامة لعرض صورة الفاتورة مع التكبير والتصغير التفاعلي InteractiveViewer
void showInvoiceZoomViewer(BuildContext context, String imagePath) {
  showDialog(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.9),
    builder: (ctx) {
      final size = MediaQuery.of(ctx).size;
      final dialogHeight = size.height * 0.82;
      final dialogWidth = size.width;

      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Column(
            children: [
              // شريط العنوان وأزرار التحكم
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.receipt_long_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'صورة فاتورة الصيانة',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                      ),
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // منطقة عرض الصورة مع التكبير والتصغير
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: double.infinity,
                    color: Colors.black,
                    child: InteractiveViewer(
                      panEnabled: true,
                      minScale: 0.8,
                      maxScale: 5.0,
                      child: Image.file(
                        File(ImagePathHelper.resolveSync(imagePath) ?? imagePath),
                        fit: BoxFit.contain,
                        errorBuilder: (ctx, error, stackTrace) => Container(
                          height: 250,
                          alignment: Alignment.center,
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.broken_image_rounded,
                                color: Colors.white54,
                                size: 48,
                              ),
                              SizedBox(height: 12),
                              Text(
                                'تعذر تحميل صورة الفاتورة، قد يكون الملف محذوفاً محلياً',
                                style: TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.zoom_in_rounded,
                      color: Colors.white70,
                      size: 16,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'استخدم إصبعين للتكبير والتصغير وفحص تفاصيل ومبالغ الفاتورة',
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
