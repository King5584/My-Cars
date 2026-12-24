import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/maintenance_categories.dart';
import '../../../../core/services/feature_discovery_badges.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/maintenance_image_model.dart';
import '../../../../data/models/maintenance_item_model.dart';
import '../../../../data/models/maintenance_record_model.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../../domain/services/expense_calculation_service.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

import 'package:my_cars/features/settings/presentation/controllers/currency_controller.dart';

import '../controllers/maintenance_controller.dart';
import '../widgets/additional_maintenance_item_card.dart';
import 'maintenance_details_screen.dart';

/// شاشة إضافة أو تعديل عملية صيانة (SCR-09)
/// مطابقة لمواصفات القسم 9.3 وقاعدة تغيير الزيت في القسم 8.7
class AddEditMaintenanceScreen extends ConsumerStatefulWidget {
  final VehicleModel? vehicle;
  final MaintenanceRecordModel? recordToEdit;
  final String? initialCategory;
  final String? initialPeriodicTypeCode;
  final String? initialTitle;

  const AddEditMaintenanceScreen({
    super.key,
    this.vehicle,
    this.recordToEdit,
    this.initialCategory,
    this.initialPeriodicTypeCode,
    this.initialTitle,
  });

  @override
  ConsumerState<AddEditMaintenanceScreen> createState() =>
      _AddEditMaintenanceScreenState();
}

class _AddEditMaintenanceScreenState
    extends ConsumerState<AddEditMaintenanceScreen> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();
  VehicleModel? _selectedVehicle;

  // أنواع الصيانة الموحدة من المرجع الواحد للمشروع
  static const List<String> _categories = MaintenanceCategories.all;

  late String _selectedCategory;
  late TextEditingController _titleController;
  late TextEditingController _odometerController;
  late TextEditingController _partsCostController;
  late TextEditingController _laborCostController;
  late TextEditingController _totalCostController;
  late TextEditingController _workshopController;
  late TextEditingController _oilTypeController;
  late TextEditingController _oilBrandController;
  late TextEditingController _nextOilIntervalController;
  late TextEditingController _notesController;

  final List<MaintenanceImageModel> _invoiceImages = [];
  int _imageIdCounter = 0;
  late DateTime _serviceDate;
  bool _isLoading = false;
  bool _userManuallyEditedTotal = false;

  // حالة الأعمال الإضافية ضمن الفاتورة
  bool _hasAdditionalItems = false;
  final List<AdditionalMaintenanceItemDraft> _additionalItems = [];
  int _itemIdCounter = 0;

  // لتتبع التغير الفعلي في نصوص القطع والأجور ومنع إعادة الحساب عند مجرد النقر
  String _lastPartsText = '';
  String _lastLaborText = '';

  @override
  void initState() {
    super.initState();
    final edit = widget.recordToEdit;

    // تهيئة فئة الصيانة والتأكد من مطابقتها للقائمة المنسدلة
    final String initialCat = MaintenanceCategories.normalize(
      edit?.category ?? widget.initialCategory ?? MaintenanceCategories.oilChange,
    );
    _selectedCategory = initialCat;
    _serviceDate = edit?.serviceDate ?? DateTime.now();

    // تهيئة صور الفاتورة المرفقة (مع التوافق العكسي للصورة المفردة القديمة)
    if (edit != null) {
      if (edit.images.isNotEmpty) {
        _invoiceImages.addAll(edit.images);
      } else if (edit.invoiceImagePath != null &&
          edit.invoiceImagePath!.trim().isNotEmpty) {
        _invoiceImages.add(
          MaintenanceImageModel(
            id: 'img_legacy_${edit.id}',
            maintenanceRecordId: edit.id,
            imagePath: edit.invoiceImagePath!.trim(),
            sortOrder: 0,
            createdAt: edit.createdAt,
          ),
        );
      }
    }

    _titleController = TextEditingController(
      text: edit?.title ?? widget.initialTitle ?? initialCat,
    );
    _odometerController = TextEditingController(
      text: edit != null ? edit.odometerKm.toString() : '',
    );

    // عند التعديل، نعرض تكلفة العملية الرئيسية وحدها (إجمالي الزيارة - الأعمال الإضافية)
    final initialPartsMinor = edit != null ? edit.primaryPartsCostMinor : 0;
    final initialLaborMinor = edit != null ? edit.primaryLaborCostMinor : 0;
    final initialTotalMinor = edit != null ? edit.primaryTotalCostMinor : 0;

    _partsCostController = TextEditingController(
      text: edit != null
          ? ExpenseCalculationService.formatMinorToInput(
              initialPartsMinor,
              emptyWhenZero: true,
            )
          : '',
    );
    _laborCostController = TextEditingController(
      text: edit != null
          ? ExpenseCalculationService.formatMinorToInput(
              initialLaborMinor,
              emptyWhenZero: true,
            )
          : '',
    );
    _totalCostController = TextEditingController(
      text: edit != null
          ? ExpenseCalculationService.formatMinorToInput(initialTotalMinor)
          : '',
    );

    // تهيئة الأعمال الإضافية إن وجدت في وضع التعديل
    if (edit != null && edit.items.isNotEmpty) {
      _hasAdditionalItems = true;
      for (final item in edit.items) {
        _additionalItems.add(
          AdditionalMaintenanceItemDraft(
            id: item.id,
            createdAt: item.createdAt,
            category: MaintenanceCategories.normalize(item.category),
            isExpanded: false,
            title: item.title,
            description: item.description ?? '',
            partsCost: ExpenseCalculationService.formatMinorToInput(
              item.partsCostMinor,
              emptyWhenZero: true,
            ),
          ),
        );
      }
    }

    // حفظ القيم الابتدائية للنصوص عند فتح الشاشة
    _lastPartsText = _partsCostController.text;
    _lastLaborText = _laborCostController.text;

    _workshopController = TextEditingController(text: edit?.workshopName ?? '');
    _oilTypeController = TextEditingController(
      text: edit?.oilType ?? widget.vehicle?.oilType ?? '5W-30',
    );
    _oilBrandController = TextEditingController(text: edit?.oilBrand ?? '');
    _nextOilIntervalController = TextEditingController(
      text: edit?.nextOilIntervalKm != null
          ? edit!.nextOilIntervalKm.toString()
          : (widget.vehicle?.oilIntervalKm != null
                ? widget.vehicle!.oilIntervalKm.toString()
                : '5000'),
    );
    _notesController = TextEditingController(text: edit?.notes ?? '');

    // الاستماع لتغير نصوص تكلفة القطع وأجرة الفني في وضعي الإضافة والتعديل
    _partsCostController.addListener(_onPartsOrLaborChanged);
    _laborCostController.addListener(_onPartsOrLaborChanged);
  }

  @override
  void dispose() {
    _partsCostController.removeListener(_onPartsOrLaborChanged);
    _laborCostController.removeListener(_onPartsOrLaborChanged);

    _titleController.dispose();
    _odometerController.dispose();
    _partsCostController.dispose();
    _laborCostController.dispose();
    _totalCostController.dispose();
    _workshopController.dispose();
    _oilTypeController.dispose();
    _oilBrandController.dispose();
    _nextOilIntervalController.dispose();
    _notesController.dispose();
    for (final draft in _additionalItems) {
      draft.dispose();
    }
    super.dispose();
  }

  /// يتم استدعاؤها عند تغير نص القطع أو الأجور فعلياً
  void _onPartsOrLaborChanged() {
    final currentParts = _partsCostController.text;
    final currentLabor = _laborCostController.text;

    if (currentParts != _lastPartsText || currentLabor != _lastLaborText) {
      _lastPartsText = currentParts;
      _lastLaborText = currentLabor;
      // إعادة تفعيل الجمع التلقائي بمجرد تعديل القطع أو الأجور
      _userManuallyEditedTotal = false;
      _recalculateTotal();
    }
  }

  /// دالة حساب الإجمالي التلقائي (تعمل في الإضافة والتعديل)
  void _recalculateTotal() {
    if (_userManuallyEditedTotal) return;

    final partsText = _partsCostController.text.trim();
    final laborText = _laborCostController.text.trim();

    if (partsText.isEmpty && laborText.isEmpty) {
      _totalCostController.text = '';
      return;
    }

    final partsMinor =
        ExpenseCalculationService.parseMajorToMinor(partsText);
    final laborMinor =
        ExpenseCalculationService.parseMajorToMinor(laborText);
    final sumMinor = partsMinor + laborMinor;

    final formattedSum = ExpenseCalculationService.formatMinorToInput(sumMinor);

    if (_totalCostController.text != formattedSum) {
      _totalCostController.value = TextEditingValue(
        text: formattedSum,
        selection: TextSelection.collapsed(offset: formattedSum.length),
      );
    }
    if (mounted) {
      setState(() {});
    }
  }

  bool get _isOilChange =>
      MaintenanceCategories.isOilChangeCategory(_selectedCategory);

  int get _primaryPartsMinor =>
      ExpenseCalculationService.parseMajorToMinor(_partsCostController.text);
  int get _primaryLaborMinor =>
      ExpenseCalculationService.parseMajorToMinor(_laborCostController.text);
  int get _primaryTotalMinor =>
      ExpenseCalculationService.parseMajorToMinor(_totalCostController.text);

  void _addAdditionalItem() {
    final now = DateTime.now();
    _itemIdCounter++;
    setState(() {
      _hasAdditionalItems = true;
      _additionalItems.add(
        AdditionalMaintenanceItemDraft(
          id: 'item_${now.millisecondsSinceEpoch}_$_itemIdCounter',
          createdAt: now,
          category: MaintenanceCategories.oilFilter,
          isExpanded: true,
        ),
      );
    });
  }

  Future<void> _onToggleAdditionalItems(bool? value) async {
    final checked = value ?? false;
    if (checked) {
      setState(() {
        _hasAdditionalItems = true;
        if (_additionalItems.isEmpty) {
          final now = DateTime.now();
          _itemIdCounter++;
          _additionalItems.add(
            AdditionalMaintenanceItemDraft(
              id: 'item_${now.millisecondsSinceEpoch}_$_itemIdCounter',
              createdAt: now,
              category: MaintenanceCategories.oilFilter,
              isExpanded: true,
            ),
          );
        }
      });
      return;
    }

    // عند إلغاء التفعيل: نطلب تأكيداً إذا كانت هناك بيانات مدخلة
    final hasEnteredData = _additionalItems.any((d) => d.hasAnyData);
    if (!hasEnteredData) {
      setState(() {
        _hasAdditionalItems = false;
        for (final d in _additionalItems) {
          d.dispose();
        }
        _additionalItems.clear();
      });
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الأعمال الإضافية'),
        content: const Text(
          'توجد بيانات مدخلة في الأعمال الإضافية. هل أنت متأكد من إخفاء هذه الأعمال وإزالتها من الفاتورة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('تراجع'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.statusDanger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إزالة'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      setState(() {
        _hasAdditionalItems = false;
        for (final d in _additionalItems) {
          d.dispose();
        }
        _additionalItems.clear();
      });
    }
  }

  Future<void> _removeAdditionalItem(int index) async {
    final draft = _additionalItems[index];
    if (draft.hasAnyData) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('حذف عمل الصيانة'),
          content: Text(
            'هل أنت متأكد من حذف "${draft.titleController.text.trim().isNotEmpty ? draft.titleController.text.trim() : draft.category}"؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusDanger,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }

    setState(() {
      final removed = _additionalItems.removeAt(index);
      removed.dispose();
      if (_additionalItems.isEmpty) {
        _hasAdditionalItems = false;
      }
    });
  }

  Future<void> _pickServiceDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _serviceDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: const Locale('ar'),
    );

    if (picked != null) {
      setState(() => _serviceDate = picked);
    }
  }

  /// التقاط صورة فاتورة عبر الكاميرا أو المعرض وإضافتها للقائمة مع منع التكرار
  Future<void> _pickInvoiceImage(ImageSource source) async {
    try {
      final pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1800,
        maxHeight: 1800,
        imageQuality: 85,
      );

      if (pickedFile == null) return;
      final newPath = pickedFile.path.trim();
      if (newPath.isEmpty) return;

      final alreadyAdded = _invoiceImages.any(
        (img) => img.imagePath.trim() == newPath,
      );
      if (alreadyAdded) {
        if (mounted) {
          AppTopFeedback.showInfo(context, 'تم إرفاق هذه الصورة مسبقاً');
        }
        return;
      }

      final now = DateTime.now();
      _imageIdCounter++;
      setState(() {
        _invoiceImages.add(
          MaintenanceImageModel(
            id: 'img_${now.millisecondsSinceEpoch}_$_imageIdCounter',
            maintenanceRecordId: widget.recordToEdit?.id ?? '',
            imagePath: newPath,
            sortOrder: _invoiceImages.length,
            createdAt: now,
          ),
        );
      });
      // إنقاص عداد شارة تعدد الصور (تظهر لمرتين للدلالة على إمكانية إرفاق عدة صور)
      ref
          .read(featureBadgesProvider.notifier)
          .dismiss(FeatureBadgeKey.maintenanceAddInvoiceImage);
    } catch (_) {
      if (mounted) {
        AppTopFeedback.showError(
          context,
          'تعذر اختيار صورة الفاتورة، يرجى المحاولة مرة أخرى',
        );
      }
    }
  }

  /// إظهار قائمة خيارات إرفاق صورة فاتورة (كاميرا / معرض)
  void _showInvoicePickerSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'إضافة صورة للفاتورة',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(
                    Icons.camera_alt_rounded,
                    color: AppColors.primary,
                  ),
                  title: const Text('التقاط عبر الكاميرا'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickInvoiceImage(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.photo_library_rounded,
                    color: AppColors.primary,
                  ),
                  title: const Text('اختيار من المعرض'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickInvoiceImage(ImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _saveMaintenance() async {
    if (!_formKey.currentState!.validate()) return;

    VehicleModel? activeVehicle = _selectedVehicle ?? widget.vehicle;
    if (activeVehicle == null && widget.recordToEdit != null) {
      final allVehicles = ref.read(vehiclesNotifierProvider).value;
      activeVehicle = allVehicles
          ?.where((v) => v.id == widget.recordToEdit!.vehicleId)
          .firstOrNull;
    }
    activeVehicle ??= ref.read(activeVehicleProvider);

    final vehicleId = widget.recordToEdit?.vehicleId ?? activeVehicle?.id;
    if (vehicleId == null) {
      AppTopFeedback.showWarning(context, 'يرجى اختيار السيارة أولاً');
      return;
    }

    final odoKm = int.tryParse(_odometerController.text.trim());
    if (odoKm == null || odoKm < 0) {
      AppTopFeedback.showWarning(context, 'يرجى إدخال قراءة عداد صحيحة');
      return;
    }

    final now = DateTime.now();
    final recordId =
        widget.recordToEdit?.id ?? 'maint_${now.millisecondsSinceEpoch}';

    final List<MaintenanceItemModel> savedItems = [];
    if (_hasAdditionalItems) {
      for (int i = 0; i < _additionalItems.length; i++) {
        final draft = _additionalItems[i];
        final itemParts = draft.partsCostMinor;
        savedItems.add(
          MaintenanceItemModel(
            id: draft.id,
            maintenanceRecordId: recordId,
            category: draft.category,
            title: draft.titleController.text.trim(),
            description: draft.descriptionController.text.trim().isNotEmpty
                ? draft.descriptionController.text.trim()
                : null,
            partsCostMinor: itemParts,
            laborCostMinor: 0,
            totalCostMinor: itemParts,
            sortOrder: i,
            createdAt: draft.createdAt,
            updatedAt: now,
          ),
        );
      }
    }

    // إجمالي الفاتورة يعتمد على القسم الرئيسي فقط ولا تُجمع تكاليف الأعمال الإضافية
    final primaryPartsMinor = _primaryPartsMinor;
    final primaryLaborMinor = _primaryLaborMinor;
    final primaryTotalMinor = _primaryTotalMinor;

    final savedImages = List<MaintenanceImageModel>.generate(
      _invoiceImages.length,
      (i) => _invoiceImages[i].copyWith(
        maintenanceRecordId: recordId,
        sortOrder: i,
      ),
    );

    int? nextInterval;
    if (_isOilChange) {
      nextInterval = int.tryParse(_nextOilIntervalController.text.trim());
    }

    final navigator = Navigator.of(context);

    setState(() => _isLoading = true);

    final record = MaintenanceRecordModel(
      id: recordId,
      vehicleId: vehicleId,
      category: _selectedCategory,
      title: _titleController.text.trim(),
      serviceDate: _serviceDate,
      odometerKm: odoKm,
      partsCostMinor: primaryPartsMinor,
      laborCostMinor: primaryLaborMinor,
      totalCostMinor: primaryTotalMinor,
      workshopName: _workshopController.text.trim().isNotEmpty
          ? _workshopController.text.trim()
          : null,
      oilType: _isOilChange && _oilTypeController.text.trim().isNotEmpty
          ? _oilTypeController.text.trim()
          : null,
      oilBrand: _isOilChange && _oilBrandController.text.trim().isNotEmpty
          ? _oilBrandController.text.trim()
          : null,
      nextOilIntervalKm: nextInterval,
      notes: _notesController.text.trim().isNotEmpty
          ? _notesController.text.trim()
          : null,
      invoiceImagePath:
          savedImages.isNotEmpty ? savedImages.first.imagePath : null,
      periodicTypeCode:
          widget.recordToEdit?.periodicTypeCode ??
          widget.initialPeriodicTypeCode,
      createdAt: widget.recordToEdit?.createdAt ?? now,
      updatedAt: now,
      items: savedItems,
      images: savedImages,
    );

    bool success;
    if (widget.recordToEdit != null) {
      success = await ref.read(maintenanceActionsProvider).updateRecord(record);
    } else {
      success = await ref.read(maintenanceActionsProvider).addRecord(record);
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      AppTopFeedback.showSuccess(
        context,
        widget.recordToEdit != null
            ? 'تم تحديث بيانات الصيانة بنجاح'
            : 'تمت إضافة عملية الصيانة بنجاح',
      );
      navigator.pop();
    } else {
      AppTopFeedback.showError(
        context,
        'حدث خطأ أثناء حفظ السجل، يرجى المحاولة ثانية',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final allVehicles = ref.watch(vehiclesNotifierProvider).value;
    VehicleModel? activeVehicle = _selectedVehicle ?? widget.vehicle;
    if (activeVehicle == null && widget.recordToEdit != null) {
      activeVehicle = allVehicles
          ?.where((v) => v.id == widget.recordToEdit!.vehicleId)
          .firstOrNull;
    }
    activeVehicle ??= ref.watch(activeVehicleProvider);

    // ملء قراءة العداد تلقائياً بآخر قراءة مسجلة إذا كان الحقل فارغاً في وضع الإضافة فقط
    if (_odometerController.text.isEmpty &&
        activeVehicle != null &&
        widget.recordToEdit == null) {
      final latestOdo = ref
          .watch(latestOdometerReadingProvider(activeVehicle.id))
          .value;
      if (latestOdo != null) {
        _odometerController.text = latestOdo.readingKm.toString();
      }
    }

    final isEditing = widget.recordToEdit != null;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        title: Text(isEditing ? 'تعديل عملية الصيانة' : 'إضافة صيانة جديدة'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. بطاقة معلومات السيارة الاحترافية
                if (activeVehicle != null)
                  _buildVehicleBadge(activeVehicle, allVehicles),

                const SizedBox(height: 16),

                // 2. بطاقة البيانات الأساسية للصيانة
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
        color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'بيانات العملية الأساسية',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // نوع الصيانة (قائمة منسدلة)
                      DropdownButtonFormField<String>(
                        initialValue: _selectedCategory,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'نوع الصيانة *',
                          prefixIcon: Icon(
                            Icons.category_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                        items: _categories.map((cat) {
                          return DropdownMenuItem<String>(
                            value: cat,
                            child: Text(
                              cat,
                              style: const TextStyle(fontSize: 14),
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _selectedCategory = val;
                              if (!isEditing) {
                                _titleController.text = val;
                              }
                            });
                          }
                        },
                      ),

                      const SizedBox(height: 16),

                      // عنوان العملية / وصف مختصر
                      TextFormField(
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: 'عنوان العملية / وصف مختصر *',
                          hintText: 'مثال: تغيير زيت 10,000 كم مع فلتر أصلي',
                          prefixIcon: Icon(
                            Icons.title_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'يرجى كتابة عنوان أو وصف للعملية';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 16),

                      // تاريخ الصيانة
                      InkWell(
                        onTap: _pickServiceDate,
                        borderRadius: BorderRadius.circular(14),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'تاريخ الصيانة *',
                            prefixIcon: Icon(
                              Icons.calendar_today_rounded,
                              color: AppColors.primary,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                AppDateFormatter.format(_serviceDate),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Icon(
                                Icons.arrow_drop_down_rounded,
                                color: AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // قراءة العداد وقت الصيانة
                      TextFormField(
                        controller: _odometerController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'قراءة العداد وقت الصيانة (كم) *',
                          hintText: 'مثال: 48750',
                          prefixIcon: Icon(
                            Icons.speed_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'يرجى إدخال قراءة العداد وقت إجراء الصيانة';
                          }
                          final parsed = int.tryParse(v.trim());
                          if (parsed == null || parsed < 0) {
                            return 'قراءة العداد يجب أن تكون رقماً موجباً';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),

                // 3. بطاقة خاصة بتغيير الزيت (القاعدة الهندسية الذهبية 8.7)
                if (_isOilChange) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: const [
                            Icon(
                              Icons.water_drop_rounded,
                              color: Color(0xFFD97706),
                              size: 22,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'إعدادات دورة الزيت الجديدة',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'سيتم اعتماد هذه القراءة كنقطة بداية جديدة لحساب استهلاك الزيت',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB45309),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // نوع الزيت
                        TextFormField(
                          controller: _oilTypeController,
                          decoration: const InputDecoration(
                            labelText: 'نوع الزيت المستخدم',
                            hintText: 'مثال: 5W-30 أو تويوتا أصلي',
                            prefixIcon: Icon(
                              Icons.opacity_rounded,
                              color: Color(0xFFD97706),
                            ),
                            fillColor: Colors.white,
                          ),
                        ),

                        const SizedBox(height: 14),

                        // ماركة الزيت (اختياري)
                        TextFormField(
                          controller: _oilBrandController,
                          decoration: const InputDecoration(
                            labelText: 'ماركة الزيت (اختياري)',
                            hintText: 'مثال: بترومين، موبيل، شل',
                            prefixIcon: Icon(
                              Icons.branding_watermark_outlined,
                              color: Color(0xFFD97706),
                            ),
                            fillColor: Colors.white,
                          ),
                        ),

                        const SizedBox(height: 14),

                        // فترة تغيير الزيت القادمة
                        TextFormField(
                          controller: _nextOilIntervalController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'فترة تغيير الزيت القادمة (كم) *',
                            hintText: 'مثال: 5000 أو 10000',
                            prefixIcon: Icon(
                              Icons.timer_outlined,
                              color: Color(0xFFD97706),
                            ),
                            fillColor: Colors.white,
                          ),
                          validator: (v) {
                            if (_isOilChange &&
                                (v == null || v.trim().isEmpty)) {
                              return 'يرجى إدخال فترة تغيير الزيت بالكيلومتر';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                  ),
                ],

                // 3. قسم الأعمال الإضافية (Checkbox وقائمة الأعمال)
                const SizedBox(height: 16),
                _buildAdditionalItemsSection(),

                const SizedBox(height: 16),

                // 4. قسم التكاليف والمصروفات الرئيسية (مصدر إجمالي الفاتورة الوحيد)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
        color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'التكاليف والمصروفات (${ref.watch(currencySymbolProvider)})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),

                      Row(
                        children: [
                          // تكلفة قطع الغيار الرئيسية
                          Expanded(
                            child: TextFormField(
                              controller: _partsCostController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) {
                                _userManuallyEditedTotal = false;
                                _recalculateTotal();
                              },
                              decoration: const InputDecoration(
                                labelText: 'تكلفة القطع',
                                hintText: '0',
                                prefixIcon: Icon(
                                  Icons.shopping_bag_outlined,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // أجرة الفني الرئيسية
                          Expanded(
                            child: TextFormField(
                              controller: _laborCostController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) {
                                _userManuallyEditedTotal = false;
                                _recalculateTotal();
                              },
                              decoration: const InputDecoration(
                                labelText: 'أجرة الفني',
                                hintText: '0',
                                prefixIcon: Icon(
                                  Icons.handyman_outlined,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // إجمالي التكلفة الكلية (للصيانة الرئيسية فقط)
                      TextFormField(
                        controller: _totalCostController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) {
                          _userManuallyEditedTotal = true;
                          setState(() {});
                        },
                        decoration: InputDecoration(
                          labelText:
                              'إجمالي التكلفة الكلية (${ref.watch(currencySymbolProvider)}) *',
                          hintText: 'يُحسب تلقائياً أو أدخله يدوياً',
                          prefixIcon: const Icon(
                            Icons.payments_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'يرجى إدخال إجمالي التكلفة (0 إذا كانت مجانية)';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 5. معلومات إضافية (اختياري): اسم المركز والملاحظات
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
        color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'معلومات إضافية (اختياري)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // مركز الصيانة
                      TextFormField(
                        controller: _workshopController,
                        decoration: const InputDecoration(
                          labelText: 'اسم مركز الصيانة / الورشة',
                          hintText: 'مثال: بترومين، وكالة تويوتا',
                          prefixIcon: Icon(
                            Icons.store_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ملاحظات
                      TextFormField(
                        controller: _notesController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'ملاحظات إضافية',
                          hintText: 'أي تفاصيل أخرى ترغب بتدوينها',
                          prefixIcon: Icon(
                            Icons.notes_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 6. قسم فاتورة الصيانة وإرفاق الصور المتعددة
                _buildInvoiceSection(),

                const SizedBox(height: 24),

                // زر الحفظ
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : _saveMaintenance,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(
                          Icons.check_circle_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                  label: Text(
                    isEditing ? 'حفظ التعديلات' : 'حفظ عملية الصيانة',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    minimumSize: const Size.fromHeight(54),
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// نافذة اختيار السيارة عند وجود أكثر من مركبة
  void _showVehiclePicker(BuildContext context, List<VehicleModel> vehicles) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        decoration: BoxDecoration(
        color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'اختر السيارة المراد تسجيل الصيانة لها',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            ...vehicles.map((v) {
              final logo = ManufacturerConstants.getLogoForManufacturer(v.manufacturer);
              final isSelected = v.id == (_selectedVehicle?.id ?? widget.vehicle?.id);
              return ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: logo != null
                      ? Image.asset(logo, fit: BoxFit.contain)
                      : const Icon(Icons.directions_car_rounded, color: AppColors.primary),
                ),
                title: Text(
                  v.nickname,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${v.manufacturer ?? ''} ${v.year != null ? '• موديل ${v.year}' : ''}',
                ),
                trailing: isSelected
                    ? const Icon(Icons.check_circle_rounded, color: AppColors.primary)
                    : null,
                onTap: () {
                  setState(() {
                    _selectedVehicle = v;
                    if (v.oilType != null && v.oilType!.isNotEmpty) {
                      _oilTypeController.text = v.oilType!;
                    }
                    _nextOilIntervalController.text = v.oilIntervalKm.toString();
                  });
                  Navigator.pop(modalCtx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  /// بطاقة مصغرة واحترافية لمعلومات السيارة
  Widget _buildVehicleBadge(
    VehicleModel vehicle, [
    List<VehicleModel>? allVehicles,
  ]) {
    final manufacturerLogo = ManufacturerConstants.getLogoForManufacturer(
      vehicle.manufacturer,
    );
    final String carDisplayName = vehicle.nickname.isNotEmpty
        ? vehicle.nickname
        : (vehicle.model ?? 'السيارة');
    final String? manufacturerName = vehicle.manufacturer;
    final int? carYear = vehicle.year;
    final String? plateNumber = vehicle.plateNumber;
    final bool canSwitch = (allVehicles != null && allVehicles.length > 1);

    return InkWell(
      onTap: canSwitch ? () => _showVehiclePicker(context, allVehicles) : null,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
        color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            // 1. شعار الشركة المصنعة بحاوية أنيقة وواضحة
            Container(
              width: 52,
              height: 48,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: manufacturerLogo != null
                  ? Image.asset(
                      manufacturerLogo,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => const Icon(
                        Icons.directions_car_rounded,
                        color: AppColors.primary,
                        size: 26,
                      ),
                    )
                  : const Icon(
                      Icons.directions_car_rounded,
                      color: AppColors.primary,
                      size: 26,
                    ),
            ),
            const SizedBox(width: 12),

            // 2. تفاصيل السيارة: الاسم وسنة الصنع والشركة المصنعة
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          carDisplayName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (canSwitch) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Color(0xFF64748B),
                          size: 18,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (manufacturerName != null &&
                          manufacturerName.isNotEmpty) ...[
                        Text(
                          manufacturerName,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (carYear != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 3.5,
                            height: 3.5,
                            decoration: const BoxDecoration(
                              color: Color(0xFF94A3B8),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                      if (carYear != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'موديل $carYear',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // 3. شارة رقم اللوحة
            if (plateNumber != null && plateNumber.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Text(
                  plateNumber,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// قسم أعمال الصيانة الإضافية ضمن نفس الفاتورة (قابل للطي والفتح)
  Widget _buildAdditionalItemsSection() {
    final currency = ref.watch(currencySymbolProvider);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _hasAdditionalItems
              ? AppColors.primary.withValues(alpha: 0.35)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FeatureNewHighlight(
            active: ref
                .watch(featureBadgesProvider)
                .containsKey(FeatureBadgeKey.maintenanceAdditionalItems),
            borderRadius: BorderRadius.circular(14),
            child: Material(
              color: Colors.transparent,
              child: CheckboxListTile(
                value: _hasAdditionalItems,
                onChanged: (value) {
                  ref
                      .read(featureBadgesProvider.notifier)
                      .dismiss(FeatureBadgeKey.maintenanceAdditionalItems);
                  _onToggleAdditionalItems(value);
                },
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: AppColors.primary,
                title: const Text(
                  'هل توجد أعمال صيانة إضافية ضمن هذه الفاتورة؟',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  'سجّل الفلاتر أو الفرامل أو أي أعمال أخرى ضمن نفس الزيارة والفاتورة',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _hasAdditionalItems
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      const Divider(height: 1, color: AppColors.borderLight),
                      const SizedBox(height: 14),
                      ...List.generate(_additionalItems.length, (index) {
                        final draft = _additionalItems[index];
                        return AdditionalMaintenanceItemCard(
                          key: ValueKey(draft.id),
                          index: index,
                          draft: draft,
                          currencySymbol: currency,
                          primaryIsOilChange: _isOilChange,
                          onChanged: () => setState(() {}),
                          onToggleExpand: () {
                            setState(() {
                              draft.isExpanded = !draft.isExpanded;
                            });
                          },
                          onDelete: () => _removeAdditionalItem(index),
                        );
                      }),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _addAdditionalItem,
                          icon: const Icon(
                            Icons.add_circle_outline_rounded,
                            color: AppColors.primary,
                            size: 20,
                          ),
                          label: const Text(
                            'إضافة عمل صيانة آخر',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(46),
                            side: const BorderSide(color: AppColors.primary),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  /// ودجت قسم فاتورة الصيانة وإرفاق عدة صور مع المعاينة والتكبير والحذف
  Widget _buildInvoiceSection() {
    final imageCount = _invoiceImages.length;

    return Container(
      padding: const EdgeInsets.all(18),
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
                'فاتورة الصيانة',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              if (imageCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    imageCount == 1 ? 'صورة واحدة' : '$imageCount صور',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (imageCount > 0) ...[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: imageCount,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1,
              ),
              itemBuilder: (ctx, index) {
                final img = _invoiceImages[index];
                final resolved =
                    ImagePathHelper.resolveSync(img.imagePath) ?? img.imagePath;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    InkWell(
                      onTap: () =>
                          showInvoiceZoomViewer(context, img.imagePath),
                      borderRadius: BorderRadius.circular(12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            border: Border.all(color: AppColors.borderLight),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Image.file(
                            File(resolved),
                            fit: BoxFit.cover,
                            errorBuilder: (c, e, s) => const Icon(
                              Icons.broken_image_rounded,
                              color: AppColors.textSecondary,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 4,
                      left: 4,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _invoiceImages.removeAt(index);
                          });
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: AppColors.statusDanger,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.add_a_photo_rounded,
                    color: AppColors.primary,
                    size: 26,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'يمكنك إرفاق صورة أو أكثر لفاتورة الصيانة (اختياري)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Builder(
            builder: (_) {
              final imgBadgeRem =
                  ref.watch(featureBadgesProvider)[
                      FeatureBadgeKey.maintenanceAddInvoiceImage] ??
                  0;
              final badgeText = imgBadgeRem == 1
                  ? 'جديد · أضف صورة أخرى'
                  : 'جديد · عدة صور';
              return FeatureNewHighlight(
                active: imgBadgeRem > 0,
                borderRadius: BorderRadius.circular(14),
                badgeLabel: badgeText,
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _showInvoicePickerSheet,
                    icon: const Icon(
                      Icons.add_photo_alternate_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                    label: const Text(
                      'إضافة صورة',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      side: const BorderSide(color: AppColors.primary),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
