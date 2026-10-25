import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/database/database_provider.dart';
import '../../../maintenance/presentation/controllers/maintenance_controller.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../onboarding/presentation/controllers/user_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

/// شاشة تعديل الملف الشخصي وحذف الحساب (SCR-14)
class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  final ImagePicker _picker = ImagePicker();

  String? _selectedImagePath;
  bool _clearImage = false;
  bool _isLoading = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final user = ref.read(userProfileNotifierProvider).value;
      _nameController.text = user?.displayName ?? '';
      _selectedImagePath = user?.profileImagePath;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  /// اختيار صورة عبر الكاميرا أو المعرض
  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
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

  /// إظهار خيارات تعديل الصورة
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
                  'تغيير الصورة الشخصية',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.camera_alt_rounded, color: AppColors.primary),
                  title: const Text('التقاط من الكاميرا'),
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
                if (_selectedImagePath != null)
                  ListTile(
                    leading: const Icon(Icons.delete_outline_rounded, color: AppColors.statusDanger),
                    title: const Text(
                      'إزالة الصورة الحالية',
                      style: TextStyle(color: AppColors.statusDanger),
                    ),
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

  /// حفظ التعديلات على الاسم والصورة
  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final success = await ref.read(userProfileNotifierProvider.notifier).updateProfile(
          displayName: _nameController.text.trim(),
          profileImagePath: _selectedImagePath,
          clearImage: _clearImage,
        );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ بيانات الملف الشخصي بنجاح'),
          backgroundColor: AppColors.statusGood,
        ),
      );
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء حفظ البيانات، يرجى المحاولة ثانية'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    }
  }

  /// مربع حوار تأكيد حذف الحساب والبيانات
  void _confirmDeleteAccount() {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: const [
              Icon(Icons.warning_amber_rounded, color: AppColors.statusDanger, size: 28),
              SizedBox(width: 8),
              Text(
                'تأكيد حذف الحساب',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.statusDanger,
                ),
              ),
            ],
          ),
          content: const Text(
            'هل أنت متأكد من حذف الحساب؟ سيتم مسح جميع سياراتك وسجلات الصيانة وقراءات العداد ولا يمكن التراجع عن هذا الإجراء نهائياً.',
            style: TextStyle(fontSize: 14, color: AppColors.textPrimary, height: 1.5),
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text(
                'إلغاء',
                style: TextStyle(fontSize: 15, color: AppColors.textSecondary, fontWeight: FontWeight.bold),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusDanger,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                await _performAccountDeletion();
              },
              child: const Text(
                'تأكيد الحذف',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
              ),
            ),
          ],
        );
      },
    );
  }

  /// تنفيذ عملية مسح كافة الجداول وإعادة التوجيه للبداية
  Future<void> _performAccountDeletion() async {
    setState(() => _isLoading = true);

    try {
      // 1. مسح جميع البيانات من قاعدة البيانات
      await ref.read(appDatabaseProvider).clearAllData();

      // 2. تصفير وإعادة تعيين كافة حالات Riverpod
      ref.invalidate(userProfileNotifierProvider);
      ref.invalidate(vehiclesNotifierProvider);
      ref.invalidate(activeVehicleIdProvider);
      ref.invalidate(activeVehicleOilTrackingProvider);
      ref.invalidate(activeVehicleLatestMaintenanceProvider);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف الحساب وجميع البيانات بنجاح'),
          backgroundColor: AppColors.statusGood,
        ),
      );

      // 3. التوجيه لشاشة البداية ومسح سجل التوجيه بالكامل
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRouter.welcome,
        (route) => false,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء حذف الحساب، يرجى المحاولة مرة أخرى'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehiclesAsync = ref.watch(vehiclesNotifierProvider);
    final vehiclesList = vehiclesAsync.asData?.value ?? [];

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        title: const Text('تعديل الملف الشخصي'),
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                // 1. قسم الصورة الشخصية
                Center(
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        width: 110,
                        height: 110,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.primary, width: 2.5),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primary.withValues(alpha: 0.2),
                              blurRadius: 12,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: () {
                            final resolved = ImagePathHelper.resolveSync(_selectedImagePath);
                            if (resolved != null && File(resolved).existsSync()) {
                              return Image.file(
                                File(resolved),
                                width: 104,
                                height: 104,
                                fit: BoxFit.cover,
                              );
                            }
                            return Container(
                              color: AppColors.primaryLight,
                              child: const Icon(
                                Icons.person_rounded,
                                size: 60,
                                color: AppColors.primary,
                              ),
                            );
                          }(),
                        ),
                      ),
                      InkWell(
                        onTap: _showImagePickerSheet,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.15),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                TextButton.icon(
                  onPressed: _showImagePickerSheet,
                  icon: const Icon(Icons.edit_rounded, size: 16, color: AppColors.primary),
                  label: const Text(
                    'تغيير الصورة الشخصية',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // 2. بطاقة تعديل اسم المستخدم
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'اسم المستخدم',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          hintText: 'أدخل اسمك',
                          prefixIcon: const Icon(Icons.person_outline_rounded, color: AppColors.primary),
                          filled: true,
                          fillColor: AppColors.scaffoldBackground,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'يرجى إدخال اسم المستخدم';
                          }
                          if (val.trim().length < 2) {
                            return 'يجب أن يتكون الاسم من حرفين على الأقل';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _isLoading ? null : _handleSave,
                        icon: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.check_rounded, color: Colors.white, size: 20),
                        label: const Text(
                          'حفظ التعديلات',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // 3. بطاقة المركبات المسجلة باسم المستخدم
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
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
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.directions_car_filled_rounded,
                              color: AppColors.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'المركبات المسجلة باسمك',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${vehiclesList.length} سيارات',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (vehiclesList.isEmpty)
                        const Text(
                          'لم تقم بإضافة أي مركبة بعد.',
                          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: vehiclesList.map((v) {
                            return Chip(
                              backgroundColor: AppColors.scaffoldBackground,
                              side: const BorderSide(color: AppColors.border),
                              avatar: const Icon(Icons.car_repair_rounded, size: 16, color: AppColors.primary),
                              label: Text(
                                v.nickname,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 32),

                // 4. منطقة الخطر: حذف الحساب والبيانات
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.warning_rounded, color: AppColors.statusDanger, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'منطقة الخطر',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppColors.statusDanger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'عند حذف الحساب سيتم مسح كافة السيارات وسجلات الصيانة والعداد بالكامل من هذا الجهاز نهائياً، ولن تتمكن من استرجاعها.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF991B1B),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _isLoading ? null : _confirmDeleteAccount,
                        icon: const Icon(Icons.delete_forever_rounded, color: Colors.white, size: 20),
                        label: const Text(
                          'حذف الحساب والبيانات',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.statusDanger,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          minimumSize: const Size.fromHeight(48),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
