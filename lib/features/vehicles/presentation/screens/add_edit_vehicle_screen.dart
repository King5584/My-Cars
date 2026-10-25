import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../core/validation/input_validators.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../controllers/vehicle_controller.dart';

/// شاشة إضافة أو تعديل بيانات سيارة (SCR-04)
/// تدعم إضافة صورة مخصصة واختيار الشركة المصنعة من قائمة ذكية مدعومة بالشعارات
class AddEditVehicleScreen extends ConsumerStatefulWidget {
  final VehicleModel? vehicleToEdit;

  const AddEditVehicleScreen({super.key, this.vehicleToEdit});

  @override
  ConsumerState<AddEditVehicleScreen> createState() => _AddEditVehicleScreenState();
}

class _AddEditVehicleScreenState extends ConsumerState<AddEditVehicleScreen> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  late final TextEditingController _nicknameController;
  late final TextEditingController _modelController;
  late final TextEditingController _yearController;
  late final TextEditingController _plateNumberController;
  late final TextEditingController _odometerController;
  late final TextEditingController _oilIntervalController;
  late final TextEditingController _oilTypeController;
  late final TextEditingController _notesController;
  late final TextEditingController _customManufacturerController;

  String? _selectedManufacturer;
  bool _showCustomManufacturer = false;
  String? _selectedImagePath;
  bool _clearImage = false;
  bool _isLoading = false;

  bool get _isEditing => widget.vehicleToEdit != null;

  @override
  void initState() {
    super.initState();
    final v = widget.vehicleToEdit;
    _nicknameController = TextEditingController(text: v?.nickname ?? '');
    _modelController = TextEditingController(text: v?.model ?? '');
    _yearController = TextEditingController(text: v?.year != null ? v!.year.toString() : '');
    _plateNumberController = TextEditingController(text: v?.plateNumber ?? '');
    _odometerController = TextEditingController(text: '');
    _oilIntervalController = TextEditingController(text: v?.oilIntervalKm != null ? v!.oilIntervalKm.toString() : '5000');
    _oilTypeController = TextEditingController(text: v?.oilType ?? '');
    _notesController = TextEditingController(text: v?.notes ?? '');

    // إعداد الصورة المخصصة
    _selectedImagePath = v?.imagePath;

    // إعداد الشركة المصنعة
    if (v?.manufacturer != null && v!.manufacturer!.trim().isNotEmpty) {
      final matched = ManufacturerConstants.matchManufacturerName(v.manufacturer);
      _selectedManufacturer = matched;
      final isPreset = ManufacturerConstants.manufacturers.any((m) => m.name == v.manufacturer);
      if (!isPreset && v.manufacturer != 'أخرى') {
        _selectedManufacturer = 'أخرى';
        _showCustomManufacturer = true;
        _customManufacturerController = TextEditingController(text: v.manufacturer);
      } else {
        _showCustomManufacturer = _selectedManufacturer == 'أخرى';
        _customManufacturerController = TextEditingController(text: _showCustomManufacturer ? v.manufacturer : '');
      }
    } else {
      _selectedManufacturer = null;
      _showCustomManufacturer = false;
      _customManufacturerController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _plateNumberController.dispose();
    _odometerController.dispose();
    _oilIntervalController.dispose();
    _oilTypeController.dispose();
    _notesController.dispose();
    _customManufacturerController.dispose();
    super.dispose();
  }

  /// التقاط صورة أو اختيارها من المعرض
  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );

      if (pickedFile != null) {
        setState(() {
          _selectedImagePath = pickedFile.path;
          _clearImage = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر اختيار الصورة، يرجى المحاولة مرة أخرى'),
            backgroundColor: AppColors.statusDanger,
          ),
        );
      }
    }
  }

  /// إظهار قائمة خيارات الصورة (كاميرا / معرض / حذف)
  void _showImagePickerSheet() {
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
                  'صورة السيارة',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.camera_alt_rounded, color: AppColors.primary),
                  title: const Text('التقاط بالكاميرا'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImage(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_rounded, color: AppColors.primary),
                  title: const Text('اختيار من المعرض'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickImage(ImageSource.gallery);
                  },
                ),
                if (_selectedImagePath != null && _selectedImagePath!.isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.delete_outline_rounded, color: AppColors.statusDanger),
                    title: const Text('إزالة الصورة والعودة للافتراضية', style: TextStyle(color: AppColors.statusDanger)),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() {
                        _selectedImagePath = null;
                        _clearImage = true;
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

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    bool success = false;
    final nickname = _nicknameController.text.trim();

    // تحديد الشركة المصنعة النهائية
    String? finalManufacturer;
    if (_selectedManufacturer == 'أخرى') {
      final customName = _customManufacturerController.text.trim();
      finalManufacturer = customName.isNotEmpty ? customName : 'أخرى';
    } else {
      finalManufacturer = _selectedManufacturer;
    }

    final model = _modelController.text.trim();
    final year = int.tryParse(_yearController.text.trim());
    final plateNumber = _plateNumberController.text.trim();
    final oilInterval = int.parse(_oilIntervalController.text.replaceAll(',', '').trim());
    final oilType = _oilTypeController.text.trim();
    final notes = _notesController.text.trim();

    if (_isEditing) {
      final updated = widget.vehicleToEdit!.copyWith(
        nickname: nickname,
        manufacturer: finalManufacturer?.isNotEmpty == true ? finalManufacturer : null,
        model: model.isNotEmpty ? model : null,
        year: year,
        plateNumber: plateNumber.isNotEmpty ? plateNumber : null,
        oilIntervalKm: oilInterval,
        oilType: oilType.isNotEmpty ? oilType : null,
        imagePath: _selectedImagePath,
        clearImagePath: _clearImage,
        notes: notes.isNotEmpty ? notes : null,
        updatedAt: DateTime.now(),
      );
      success = await ref.read(vehiclesNotifierProvider.notifier).updateVehicle(updated);
    } else {
      final initialOdo = int.parse(_odometerController.text.replaceAll(',', '').trim());
      success = await ref.read(vehiclesNotifierProvider.notifier).addVehicle(
            nickname: nickname,
            manufacturer: finalManufacturer?.isNotEmpty == true ? finalManufacturer : null,
            model: model.isNotEmpty ? model : null,
            year: year,
            plateNumber: plateNumber.isNotEmpty ? plateNumber : null,
            initialOdometerKm: initialOdo,
            oilIntervalKm: oilInterval,
            oilType: oilType.isNotEmpty ? oilType : null,
            imagePath: _selectedImagePath,
            notes: notes.isNotEmpty ? notes : null,
          );
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      ref.invalidate(vehiclesNotifierProvider);
      ref.invalidate(activeVehicleProvider);
      ref.invalidate(vehicleOilTrackingProvider);
      ref.invalidate(activeVehicleOilTrackingProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditing ? 'تم تعديل بيانات السيارة بنجاح' : 'تمت إضافة السيارة بنجاح'),
          backgroundColor: AppColors.statusGood,
        ),
      );
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRouter.dashboard,
        (route) => false,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء الحفظ، يرجى المحاولة مرة أخرى'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        title: Text(_isEditing ? 'تعديل بيانات السيارة' : 'إضافة سيارة جديدة'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. بطاقة صورة السيارة المخصصة
                _buildVehicleImageCard(),
                const SizedBox(height: 20),

                _buildSectionTitle('المعلومات الأساسية'),
                const SizedBox(height: 12),

                // اسم السيارة المميز (إلزامي)
                _buildTextField(
                  controller: _nicknameController,
                  label: 'اسم السيارة المميز *',
                  hint: 'مثال: كامري، سيارة الدوام، سيارة العائلة',
                  validator: InputValidators.validateVehicleNickname,
                  prefixIcon: Icons.directions_car_rounded,
                ),
                const SizedBox(height: 14),

                // الشركة المصنعة والطراز
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 6,
                      child: _buildManufacturerDropdown(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 5,
                      child: _buildTextField(
                        controller: _modelController,
                        label: 'الطراز',
                        hint: 'كامري، إلنترا',
                        prefixIcon: Icons.model_training_rounded,
                      ),
                    ),
                  ],
                ),
                if (_showCustomManufacturer) ...[
                  const SizedBox(height: 14),
                  _buildTextField(
                    controller: _customManufacturerController,
                    label: 'اكتب اسم الشركة المصنعة',
                    hint: 'مثال: تسلا، رينو، بيجو...',
                    prefixIcon: Icons.edit_note_rounded,
                  ),
                ],
                const SizedBox(height: 14),

                // سنة الصنع ورقم اللوحة
                Row(
                  children: [
                    Expanded(
                      child: _buildTextField(
                        controller: _yearController,
                        label: 'سنة الصنع',
                        hint: '2020',
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        prefixIcon: Icons.calendar_today_rounded,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildTextField(
                        controller: _plateNumberController,
                        label: 'رقم اللوحة',
                        hint: 'ABC-1234',
                        prefixIcon: Icons.pin_rounded,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),
                _buildSectionTitle('العداد والزيت'),
                const SizedBox(height: 12),

                // قراءة العداد الحالية (إلزامي عند الإضافة)
                if (!_isEditing) ...[
                  _buildTextField(
                    controller: _odometerController,
                    label: 'قراءة العداد الحالية (كم) *',
                    hint: 'مثال: 48750',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: InputValidators.validateOdometer,
                    prefixIcon: Icons.speed_rounded,
                  ),
                  const SizedBox(height: 14),
                ],

                // فترة تغيير الزيت ونوعه
                _buildTextField(
                  controller: _oilIntervalController,
                  label: 'فترة تغيير الزيت (كم) *',
                  hint: 'مثال: 5000 أو 10000',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  validator: InputValidators.validateOilInterval,
                  prefixIcon: Icons.update_rounded,
                ),
                const SizedBox(height: 14),

                _buildTextField(
                  controller: _oilTypeController,
                  label: 'نوع الزيت الموصى به',
                  hint: 'مثال: 5W-30 تخليقي كامل',
                  prefixIcon: Icons.water_drop_rounded,
                ),

                const SizedBox(height: 24),
                _buildSectionTitle('ملاحظات إضافية'),
                const SizedBox(height: 12),

                _buildTextField(
                  controller: _notesController,
                  label: 'ملاحظات',
                  hint: 'أي معلومات إضافية ترغب في حفظها عن السيارة',
                  maxLines: 3,
                  prefixIcon: Icons.notes_rounded,
                ),

                const SizedBox(height: 32),

                // زر الحفظ
                ElevatedButton(
                  onPressed: _isLoading ? null : _handleSave,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : Text(
                          _isEditing ? 'حفظ التعديلات' : 'إضافة السيارة',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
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

  /// بطاقة عرض واختيار صورة السيارة المخصصة
  Widget _buildVehicleImageCard() {
    final resolvedPath = ImagePathHelper.resolveSync(_selectedImagePath);
    final hasCustomImage = resolvedPath != null &&
        File(resolvedPath).existsSync();

    return InkWell(
      onTap: _showImagePickerSheet,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 170,
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hasCustomImage ? AppColors.primary.withValues(alpha: 0.3) : AppColors.border,
            width: hasCustomImage ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasCustomImage)
                Image.file(
                  File(resolvedPath),
                  fit: BoxFit.cover,
                )
              else
                Container(
                  color: const Color(0xFFF1F5F9),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_a_photo_rounded,
                          color: AppColors.primary,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'إضافة صورة للسيارة (اختياري)',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'التقط صورة بالكاميرا أو اختر من المعرض',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),

              // شارة التعديل عند وجود صورة
              if (hasCustomImage)
                Positioned(
                  bottom: 12,
                  left: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_rounded, color: Colors.white, size: 16),
                        SizedBox(width: 8),
                        Text(
                          'اضغط لتغيير أو إزالة الصورة',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// القائمة المنسدلة للشركات المصنعة مع الشعارات
  Widget _buildManufacturerDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedManufacturer,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'الشركة المصنعة',
        hintText: 'اختر الشركة',
        prefixIcon: Icon(Icons.business_rounded, color: AppColors.textSecondary, size: 22),
      ),
      items: ManufacturerConstants.manufacturers.map((m) {
        return DropdownMenuItem<String>(
          value: m.name,
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                padding: const EdgeInsets.all(2),
                child: Image.asset(
                  m.logoAsset,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const Icon(
                    Icons.directions_car_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        m.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (m.name != m.nameEn && m.name != 'أخرى') ...[
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '(${m.nameEn})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary.withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: (val) {
        setState(() {
          _selectedManufacturer = val;
          _showCustomManufacturer = val == 'أخرى';
        });
      },
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: AppColors.textPrimary,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    IconData? prefixIcon,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      validator: validator,
      maxLines: maxLines,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: prefixIcon != null ? Icon(prefixIcon, color: AppColors.textSecondary, size: 22) : null,
      ),
    );
  }
}
