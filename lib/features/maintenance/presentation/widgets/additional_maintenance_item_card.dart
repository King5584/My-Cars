import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/maintenance_categories.dart';
import '../../../../domain/services/expense_calculation_service.dart';

/// كائن مسودة مؤقت لعمل صيانة إضافي داخل نموذج إضافة/تعديل الزيارة
class AdditionalMaintenanceItemDraft {
  final String id;
  final DateTime createdAt;
  String category;
  bool isExpanded;
  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController partsCostController;

  AdditionalMaintenanceItemDraft({
    required this.id,
    required this.createdAt,
    this.category = MaintenanceCategories.oilFilter,
    this.isExpanded = true,
    String title = '',
    String description = '',
    String partsCost = '',
  })  : titleController = TextEditingController(text: title),
        descriptionController = TextEditingController(text: description),
        partsCostController = TextEditingController(text: partsCost);

  int get partsCostMinor =>
      ExpenseCalculationService.parseMajorToMinor(partsCostController.text);

  bool get hasAnyData =>
      titleController.text.trim().isNotEmpty ||
      descriptionController.text.trim().isNotEmpty ||
      partsCostMinor > 0;

  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    partsCostController.dispose();
  }
}

/// بطاقة عمل صيانة إضافي قابلة للطي والفتح والتعديل والحذف
/// تحتوي على حقل تكلفة واحد فقط: "تكلفة القطع (اختياري)" ولا تُجمع في إجمالي الفاتورة الرئيسي
class AdditionalMaintenanceItemCard extends StatelessWidget {
  final int index;
  final AdditionalMaintenanceItemDraft draft;
  final String currencySymbol;
  final bool primaryIsOilChange;
  final VoidCallback onChanged;
  final VoidCallback onToggleExpand;
  final VoidCallback onDelete;

  const AdditionalMaintenanceItemCard({
    super.key,
    required this.index,
    required this.draft,
    required this.currencySymbol,
    required this.primaryIsOilChange,
    required this.onChanged,
    required this.onToggleExpand,
    required this.onDelete,
  });

  String _formatMinor(int minor) {
    final text = ExpenseCalculationService.formatMinorToInput(minor);
    return text.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    final partsMinor = draft.partsCostMinor;
    final isDuplicateOil = primaryIsOilChange &&
        MaintenanceCategories.isOilChangeCategory(
          draft.category,
          title: draft.titleController.text,
        );

    final subtitleText = partsMinor > 0
        ? '${draft.category} • قطع الغيار: ${_formatMinor(partsMinor)} $currencySymbol'
        : draft.category;

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            // ترويسة العنصر القابلة للطي والفتح مع الرقم التسلسلي وزر الحذف
            InkWell(
              onTap: onToggleExpand,
              borderRadius: BorderRadius.vertical(
                top: const Radius.circular(16),
                bottom: Radius.circular(draft.isExpanded ? 0 : 16),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            draft.titleController.text.trim().isNotEmpty
                                ? draft.titleController.text.trim()
                                : draft.category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'حذف العمل',
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.statusDanger,
                        size: 20,
                      ),
                      onPressed: onDelete,
                      visualDensity: VisualDensity.compact,
                    ),
                    Icon(
                      draft.isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),

            if (draft.isExpanded) ...[
              const Divider(height: 1, color: AppColors.borderLight),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. نوع الصيانة
                    DropdownButtonFormField<String>(
                      initialValue:
                          MaintenanceCategories.all.contains(draft.category)
                              ? draft.category
                              : MaintenanceCategories.other,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'نوع العمل *',
                        fillColor: Colors.white,
                        prefixIcon: Icon(
                          Icons.category_outlined,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      items: MaintenanceCategories.all
                          .map(
                            (cat) => DropdownMenuItem<String>(
                              value: cat,
                              child: Text(
                                cat,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          draft.category = val;
                          if (draft.titleController.text.trim().isEmpty ||
                              MaintenanceCategories.all
                                  .contains(draft.titleController.text.trim())) {
                            draft.titleController.text = val;
                          }
                          onChanged();
                        }
                      },
                    ),

                    if (isDuplicateOil) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: Color(0xFFD97706),
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'ملاحظة: سيتم تحديث دورة الزيت مرة واحدة فقط بناءً على العملية الرئيسية.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF92400E),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    // 2. عنوان العمل
                    TextFormField(
                      controller: draft.titleController,
                      onChanged: (_) => onChanged(),
                      decoration: const InputDecoration(
                        labelText: 'عنوان أو اسم العمل *',
                        hintText: 'مثال: تغيير فلتر الهواء الأصلي',
                        fillColor: Colors.white,
                        prefixIcon: Icon(
                          Icons.title_rounded,
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'يرجى إدخال عنوان العمل';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 12),

                    // 3. وصف تفصيلي اختياري
                    TextFormField(
                      controller: draft.descriptionController,
                      maxLines: 2,
                      onChanged: (_) => onChanged(),
                      decoration: const InputDecoration(
                        labelText: 'وصف تفصيلي (اختياري)',
                        hintText: 'تفاصيل القطع أو الملاحظات الخاصة بهذا العمل',
                        fillColor: Colors.white,
                        prefixIcon: Icon(
                          Icons.description_outlined,
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // 4. حقل تكلفة واحد فقط: تكلفة القطع (اختياري)
                    TextFormField(
                      controller: draft.partsCostController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => onChanged(),
                      decoration: InputDecoration(
                        labelText: 'تكلفة القطع (اختياري)',
                        hintText: '0',
                        suffixText: currencySymbol,
                        fillColor: Colors.white,
                        prefixIcon: const Icon(
                          Icons.shopping_bag_outlined,
                          color: AppColors.textSecondary,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
