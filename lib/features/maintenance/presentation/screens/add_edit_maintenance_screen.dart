import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/maintenance_record_model.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

import 'package:my_cars/features/settings/presentation/controllers/currency_controller.dart';

import '../controllers/maintenance_controller.dart';

/// شاشة إضافة أو تعديل عملية صيانة (SCR-09)
/// مطابقة لمواصفات القسم 9.3 وقاعدة تغيير الزيت في القسم 8.7
class AddEditMaintenanceScreen extends ConsumerStatefulWidget {
  final VehicleModel? vehicle;
  final MaintenanceRecordModel? recordToEdit;
  final String? initialCategory;

  const AddEditMaintenanceScreen({
    super.key,
    this.vehicle,
    this.recordToEdit,
    this.initialCategory,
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

  // أنواع الصيانة الافتراضية المحددة في القسم 9.2
  static const List<String> _categories = [
    'تغيير زيت المحرك',
    'تغيير فلتر الزيت',
    'تغيير فلتر الهواء',
    'تغيير فلتر الوقود',
    'تغيير فلتر المكيف',
    'صيانة الفرامل',
    'تغيير الإطارات',
    'صيانة البطارية',
    'صيانة نظام التبريد',
    'صيانة ناقل الحركة',
    'الصيانة الدورية',
    'إصلاح ميكانيكي',
    'إصلاح كهربائي',
    'صيانة أخرى',
  ];

  late String _selectedCategory;
  late TextEditingController _titleController;
  late TextEditingController _odometerController;
  late TextEditingController _partsCostController;
  late TextEditingController _laborCostController;
  late TextEditingController _totalCostController;
  late TextEditingController _workshopController;
  late TextEditingController _oilTypeController;
  late TextEditingController _nextOilIntervalController;
  late TextEditingController _notesController;

  String? _invoiceImagePath;
  late DateTime _serviceDate;
  bool _isLoading = false;
  bool _userManuallyEditedTotal = false;

  // لتتبع التغير الفعلي في نصوص القطع والأجور ومنع إعادة الحساب عند مجرد النقر
  String _lastPartsText = '';
  String _lastLaborText = '';

  @override
  void initState() {
    super.initState();
    final edit = widget.recordToEdit;

    // تهيئة فئة الصيانة والتأكد من مطابقتها للقائمة المنسدلة
    String initialCat = edit?.category ?? widget.initialCategory ?? 'تغيير زيت المحرك';
    if (initialCat == 'oil_change') {
      initialCat = 'تغيير زيت المحرك';
    } else if (!_categories.contains(initialCat)) {
      initialCat = 'صيانة أخرى';
    }
    _selectedCategory = initialCat;
    _serviceDate = edit?.serviceDate ?? DateTime.now();
    _invoiceImagePath = edit?.invoiceImagePath;

    _titleController = TextEditingController(
      text: edit?.title ?? initialCat,
    );
    _odometerController = TextEditingController(
      text: edit != null ? edit.odometerKm.toString() : '',
    );

    // تحويل الوحدات الصغرى (الهللات) إلى الريال مع إزالة الكسور الصفرية الزائدة
    String formatMinorToSAR(int minor) {
      if (minor <= 0) return '';
      final val = minor / 100.0;
      return (val % 1 == 0) ? val.toInt().toString() : val.toString();
    }

    String formatTotalMinorToSAR(int minor) {
      final val = minor / 100.0;
      return (val % 1 == 0) ? val.toInt().toString() : val.toString();
    }

    _partsCostController = TextEditingController(
      text: edit != null ? formatMinorToSAR(edit.partsCostMinor) : '',
    );
    _laborCostController = TextEditingController(
      text: edit != null ? formatMinorToSAR(edit.laborCostMinor) : '',
    );
    _totalCostController = TextEditingController(
      text: edit != null ? formatTotalMinorToSAR(edit.totalCostMinor) : '',
    );

    // حفظ القيم الابتدائية للنصوص عند فتح الشاشة
    _lastPartsText = _partsCostController.text;
    _lastLaborText = _laborCostController.text;

    _workshopController = TextEditingController(text: edit?.workshopName ?? '');
    _oilTypeController = TextEditingController(
      text: edit?.oilType ?? widget.vehicle?.oilType ?? '5W-30',
    );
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
    _nextOilIntervalController.dispose();
    _notesController.dispose();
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

    final parts = double.tryParse(partsText) ?? 0.0;
    final labor = double.tryParse(laborText) ?? 0.0;
    final sum = parts + labor;

    final formattedSum = (sum % 1 == 0)
        ? sum.toInt().toString()
        : sum.toStringAsFixed(2);

    if (_totalCostController.text != formattedSum) {
      _totalCostController.value = TextEditingValue(
        text: formattedSum,
        selection: TextSelection.collapsed(offset: formattedSum.length),
      );
    }
  }

  bool get _isOilChange =>
      _selectedCategory == 'تغيير زيت المحرك' ||
      _selectedCategory == 'oil_change';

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

  /// التقاط صورة الفاتورة عبر الكاميرا أو المعرض وحفظ المسار المحلي
  Future<void> _pickInvoiceImage(ImageSource source) async {
    try {
      final pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1800,
        maxHeight: 1800,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        setState(() {
          _invoiceImagePath = pickedFile.path;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر اختيار صورة الفاتورة، يرجى المحاولة مرة أخرى'),
            backgroundColor: AppColors.statusDanger,
          ),
        );
      }
    }
  }

  /// إظهار قائمة خيارات إرفاق الفاتورة (كاميرا / معرض / حذف)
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
                  'إرفاق صورة الفاتورة',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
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
                if (_invoiceImagePath != null && _invoiceImagePath!.isNotEmpty)
                  ListTile(
                    leading: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.statusDanger,
                    ),
                    title: const Text(
                      'حذف صورة الفاتورة',
                      style: TextStyle(color: AppColors.statusDanger),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _invoiceImagePath = null;
                      });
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى اختيار السيارة أولاً')),
      );
      return;
    }

    final odoKm = int.tryParse(_odometerController.text.trim());
    if (odoKm == null || odoKm < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إدخال قراءة عداد صحيحة')),
      );
      return;
    }

    final totalVal = double.tryParse(_totalCostController.text.trim()) ?? 0.0;
    final partsVal = double.tryParse(_partsCostController.text.trim()) ?? 0.0;
    final laborVal = double.tryParse(_laborCostController.text.trim()) ?? 0.0;

    final totalMinor = (totalVal * 100).round();
    final partsMinor = (partsVal * 100).round();
    final laborMinor = (laborVal * 100).round();

    int? nextInterval;
    if (_isOilChange) {
      nextInterval = int.tryParse(_nextOilIntervalController.text.trim());
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() => _isLoading = true);

    final now = DateTime.now();
    final record = MaintenanceRecordModel(
      id: widget.recordToEdit?.id ?? 'maint_${now.millisecondsSinceEpoch}',
      vehicleId: vehicleId,
      category: _selectedCategory,
      title: _titleController.text.trim(),
      serviceDate: _serviceDate,
      odometerKm: odoKm,
      partsCostMinor: partsMinor,
      laborCostMinor: laborMinor,
      totalCostMinor: totalMinor,
      workshopName: _workshopController.text.trim().isNotEmpty
          ? _workshopController.text.trim()
          : null,
      oilType: _isOilChange && _oilTypeController.text.trim().isNotEmpty
          ? _oilTypeController.text.trim()
          : null,
      nextOilIntervalKm: nextInterval,
      notes: _notesController.text.trim().isNotEmpty
          ? _notesController.text.trim()
          : null,
      invoiceImagePath: _invoiceImagePath,
      createdAt: widget.recordToEdit?.createdAt ?? now,
      updatedAt: now,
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
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.recordToEdit != null
                ? 'تم تحديث بيانات الصيانة بنجاح'
                : 'تمت إضافة عملية الصيانة بنجاح',
          ),
          backgroundColor: AppColors.statusGood,
        ),
      );
      navigator.pop();
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء حفظ السجل، يرجى المحاولة ثانية'),
          backgroundColor: AppColors.statusDanger,
        ),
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
                          color: AppColors.textPrimary,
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

                const SizedBox(height: 16),

                // 4. بطاقة التكاليف المالية (القسم 9.4)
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
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 16),

                      Row(
                        children: [
                          // تكلفة قطع الغيار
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
                          // أجرة العمل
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

                      // إجمالي التكلفة
                      TextFormField(
                        controller: _totalCostController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => _userManuallyEditedTotal = true,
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

                // 5. بطاقة البيانات الاختيارية (اسم المركز والملاحظات)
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
                          color: AppColors.textPrimary,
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

                // 6. بطاقة إرفاق صورة الفاتورة (اختياري)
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
        decoration: const BoxDecoration(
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
                color: AppColors.textPrimary,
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
                            color: AppColors.textPrimary,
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

  /// ودجت قسم إرفاق ومعاينة صورة الفاتورة
  Widget _buildInvoiceSection() {
    final resolvedPath = ImagePathHelper.resolveSync(_invoiceImagePath);
    final hasImage = resolvedPath != null && resolvedPath.isNotEmpty;
    final file = hasImage ? File(resolvedPath) : null;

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
                'إرفاق صورة الفاتورة (اختياري)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (hasImage && file != null) ...[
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
                      width: 80,
                      height: 80,
                      child: Image.file(
                        file,
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, error, stackTrace) => Container(
                          color: AppColors.surfaceVariant,
                          child: const Icon(
                            Icons.broken_image_rounded,
                            color: AppColors.textSecondary,
                            size: 32,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'تم إرفاق فاتورة الصيانة',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          file.path.split(Platform.pathSeparator).last,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8.0, // المسافة الأفقية بين الأزرار
                          runSpacing: 8.0, // المسافة العمودية في حال نزول الزر لسطر جديد
                          children: [
                            InkWell(
                              onTap: _showInvoicePickerSheet,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.edit_rounded,
                                      size: 14,
                                      color: AppColors.primary,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'تغيير الصورة',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _invoiceImagePath = null;
                                });
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.statusDanger.withValues(
                                    alpha: 0.1,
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
                                    SizedBox(width: 4),
                                    Text(
                                      'حذف الصورة',
                                      style: TextStyle(
                                        fontSize: 12,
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
                ],
              ),
            ),
          ] else ...[
            InkWell(
              onTap: _showInvoicePickerSheet,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 24,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.add_a_photo_rounded,
                        color: AppColors.primary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'إرفاق صورة الفاتورة (اختياري)',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'اضغط هنا لاختيار صورة من المعرض أو التقاطها بالكاميرا',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
