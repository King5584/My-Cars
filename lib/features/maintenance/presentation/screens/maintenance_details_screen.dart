import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/maintenance_item_model.dart';
import '../../../../data/models/maintenance_record_model.dart';
import '../../../../domain/services/expense_calculation_service.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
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
              _buildHeaderCard(context, currentRecord),

              const SizedBox(height: 10),

              // 2. بطاقة البيانات الفنية وقراءة العداد
              _buildTechnicalDetailsCard(context, currentRecord),
              const SizedBox(height: 10),

              // 2.1 بطاقة أعمال الصيانة الإضافية (تظهر عند وجود أعمال تابعة للزيارة)
              if (currentRecord.hasAdditionalItems) ...[
                _buildAdditionalItemsCard(
                  context,
                  ref,
                  currentRecord,
                  currency,
                ),
                const SizedBox(height: 10),
              ],

              // 3. بطاقة التكاليف المالية
              _buildCostCard(context, currency, currentRecord),

              const SizedBox(height: 8),

              // 4. الملاحظات (إن وجدت)
              if (currentRecord.notes != null &&
                  currentRecord.notes!.isNotEmpty) ...[
                const SizedBox(height: 10),
                _buildNotesCard(context, currentRecord.notes!),
              ],

              // 5. بطاقة صور الفاتورة المرفقة (تظهر فقط عند وجود صورة واحدة على الأقل)
              if (currentRecord.hasInvoiceImages) ...[
                const SizedBox(height: 10),
                _buildInvoiceGalleryCard(
                  context,
                  currentRecord.allInvoiceImagePaths,
                ),
              ],

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  /// 1. بطاقة العنوان والفئة
  Widget _buildHeaderCard(BuildContext context, MaintenanceRecordModel item) {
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
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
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
                        if (item.hasAdditionalItems)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${item.totalWorkItemsCount} أعمال صيانة',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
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

  String _formatMinor(int minor) {
    final text = ExpenseCalculationService.formatMinorToInput(minor);
    return text.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  /// بطاقة أعمال الصيانة الإضافية مع إمكانية حذف عمل واحد دون حذف الزيارة
  Widget _buildAdditionalItemsCard(
    BuildContext context,
    WidgetRef ref,
    MaintenanceRecordModel record,
    String currency,
  ) {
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
              const Icon(
                Icons.playlist_add_check_rounded,
                color: AppColors.primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Text(
                'أعمال الصيانة الإضافية (${record.additionalItemsCount})',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...List.generate(record.items.length, (index) {
            final sub = record.items[index];
            return Container(
              margin: EdgeInsets.only(
                bottom: index == record.items.length - 1 ? 0 : 10,
              ),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderLight),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sub.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sub.category,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${_formatMinor(sub.totalCostMinor)} $currency',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'حذف هذا العمل فقط',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                          color: AppColors.statusDanger,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            _confirmDeleteItem(context, ref, record, sub),
                      ),
                    ],
                  ),
                  if (sub.description != null &&
                      sub.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      sub.description!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                  if (sub.partsCostMinor > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      'تكلفة القطع: ${_formatMinor(sub.partsCostMinor)} $currency',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  /// 2. بطاقة التكاليف
  Widget _buildCostCard(
    BuildContext context,
    String currency,
    MaintenanceRecordModel item,
  ) {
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
                'ملخص الفاتورة والتكاليف',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (item.partsCostMinor > 0) ...[
            _buildDetailRow(
              'تكلفة قطع الغيار',
              '${_formatMinor(item.partsCostMinor)} $currency',
            ),
            const SizedBox(height: 8),
          ],
          if (item.laborCostMinor > 0) ...[
            _buildDetailRow(
              'أجرة الفني',
              '${_formatMinor(item.laborCostMinor)} $currency',
            ),
            const SizedBox(height: 8),
          ],
          _buildDetailRow(
            'إجمالي الفاتورة',
            '${_formatMinor(item.totalCostMinor)} $currency',
            isHighlighted: true,
          ),
        ],
      ),
    );
  }

  /// 3. بطاقة البيانات الفنية
  Widget _buildTechnicalDetailsCard(
    BuildContext context,
    MaintenanceRecordModel item,
  ) {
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
          if (item.oilBrand != null && item.oilBrand!.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildDetailRow('ماركة الزيت', item.oilBrand!),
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

  /// 4. بطاقة معرض صور الفاتورة المرفقة مع التكبير التفاعلي لكل صورة
  Widget _buildInvoiceGalleryCard(BuildContext context, List<String> imagePaths) {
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
              Expanded(
                child: Text(
                  imagePaths.length == 1
                      ? 'فاتورة الصيانة المرفقة'
                      : 'صور الفاتورة المرفقة (${imagePaths.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: imagePaths.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: imagePaths.length == 1 ? 1 : 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: imagePaths.length == 1 ? 2.2 : 1,
            ),
            itemBuilder: (ctx, index) {
              final rawPath = imagePaths[index];
              final resolvedPath =
                  ImagePathHelper.resolveSync(rawPath) ?? rawPath;
              return InkWell(
                onTap: () => showInvoiceGalleryViewer(
                  context,
                  imagePaths,
                  initialIndex: index,
                ),
                borderRadius: BorderRadius.circular(14),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceVariant,
                      border: Border.all(color: AppColors.borderLight),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Image.file(
                      File(resolvedPath),
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => const Center(
                        child: Icon(
                          Icons.broken_image_rounded,
                          color: AppColors.textSecondary,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => showInvoiceGalleryViewer(context, imagePaths),
              icon: const Icon(Icons.photo_library_rounded, size: 18),
              label: Text(
                imagePaths.length == 1
                    ? 'عرض الفاتورة'
                    : 'عرض الفواتير (${imagePaths.length})',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'اضغط على أي صورة لفتحها بالحجم الكامل والتكبير والتنقل بالسحب',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// 5. بطاقة الملاحظات
  Widget _buildNotesCard(BuildContext context, String notes) {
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

  void _confirmDeleteItem(
    BuildContext context,
    WidgetRef ref,
    MaintenanceRecordModel record,
    MaintenanceItemModel item,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف عمل الصيانة'),
        content: Text(
          'هل أنت متأكد من حذف عمل "${item.title}"؟ لن يتم حذف زيارة الصيانة الرئيسية أو تغيير إجمالي الفاتورة الرئيسي.',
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
                  .deleteItem(
                    recordId: record.id,
                    itemId: item.id,
                    vehicleId: record.vehicleId,
                  );
              if (context.mounted) {
                if (success) {
                  AppTopFeedback.showSuccess(
                    context,
                    'تم حذف العمل وتحديث إجمالي الفاتورة بنجاح',
                  );
                } else {
                  AppTopFeedback.showError(context, 'حدث خطأ أثناء حذف العمل');
                }
              }
            },
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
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
                  AppTopFeedback.showSuccess(
                    context,
                    'تم حذف سجل الصيانة بنجاح',
                  );
                  Navigator.pop(context);
                } else {
                  AppTopFeedback.showError(context, 'حدث خطأ أثناء حذف السجل');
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

/// دالة عامة لعرض صورة واحدة أو معرض صور الفواتير بالتنقل بالسحب والتكبير التفاعلي
void showInvoiceZoomViewer(BuildContext context, String imagePath) {
  showInvoiceGalleryViewer(context, [imagePath]);
}

/// عارض صور الفواتير متعدد الصور مع السحب يميناً ويساراً ومؤشر الصفحات (مثل 1/3) والتكبير
void showInvoiceGalleryViewer(
  BuildContext context,
  List<String> imagePaths, {
  int initialIndex = 0,
}) {
  if (imagePaths.isEmpty) return;
  showDialog(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.92),
    builder: (ctx) => _InvoiceGalleryDialog(
      imagePaths: imagePaths,
      initialIndex: initialIndex.clamp(0, imagePaths.length - 1),
    ),
  );
}

class _InvoiceGalleryDialog extends StatefulWidget {
  final List<String> imagePaths;
  final int initialIndex;

  const _InvoiceGalleryDialog({
    required this.imagePaths,
    required this.initialIndex,
  });

  @override
  State<_InvoiceGalleryDialog> createState() => _InvoiceGalleryDialogState();
}

class _InvoiceGalleryDialogState extends State<_InvoiceGalleryDialog> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final total = widget.imagePaths.length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
        child: SizedBox(
          width: size.width,
          height: size.height * 0.84,
          child: Column(
            children: [
              // شريط العنوان ومؤشر رقم الصورة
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
                        'صور فاتورة الصيانة',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (total > 1)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        margin: const EdgeInsets.only(left: 8),
                        decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_currentIndex + 1}/$total',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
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
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // منطقة السحب والتكبير
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: double.infinity,
                    color: Colors.black,
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: total,
                      onPageChanged: (idx) {
                        setState(() => _currentIndex = idx);
                      },
                      itemBuilder: (pageCtx, idx) {
                        final rawPath = widget.imagePaths[idx];
                        final resolved =
                            ImagePathHelper.resolveSync(rawPath) ?? rawPath;
                        return InteractiveViewer(
                          panEnabled: true,
                          minScale: 0.8,
                          maxScale: 5.0,
                          child: Center(
                            child: Image.file(
                              File(resolved),
                              fit: BoxFit.contain,
                              errorBuilder: (c, e, s) => const Column(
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
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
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
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.zoom_in_rounded,
                      color: Colors.white70,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      total > 1
                          ? 'اسحب للتنقل بين الصور أو استخدم إصبعين للتكبير'
                          : 'استخدم إصبعين للتكبير والتصغير وفحص تفاصيل الفاتورة',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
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
}
