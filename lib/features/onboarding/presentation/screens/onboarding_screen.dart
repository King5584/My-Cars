import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/validation/input_validators.dart';
import '../../../../data/repositories/backup_repository.dart';
import '../../../documents/presentation/controllers/documents_controller.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';
import '../controllers/user_controller.dart';

/// شاشة إدخال اسم المستخدم (SCR-01)
/// تطابق التصميم الثاني في المعرض مع حفظ الاسم محلياً في SQLite دون أي اتصال بالإنترنت
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  bool _isLoading = false;
  bool _isRestoring = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final enteredName = _nameController.text.trim();
    setState(() => _isLoading = true);

    final success = await ref
        .read(userProfileNotifierProvider.notifier)
        .saveUserName(enteredName);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (success) {
      final vehicles = await ref.read(vehiclesProvider.future);
      if (!mounted) return;
      if (vehicles.isEmpty) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRouter.addVehicle,
          (route) => false,
        );
      } else {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRouter.dashboard,
          (route) => false,
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء حفظ الاسم، يرجى المحاولة مرة أخرى'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    }
  }

  // --- وظيفة استعادة النسخة الاحتياطية الشاملة باستخدام محرك الاستعادة الذكي ---
  Future<void> _handleRestoreBackup() async {
    setState(() => _isRestoring = true);

    try {
      final result = await FilePickerPlatform.instance.pickFiles(
        type: FileType.any,
      );
      if (result.isNotEmpty && result.first.path != null) {
        final filePath = result.first.path!;
        final backupRepo = ref.read(backupRepositoryProvider);
        final success = await backupRepo.restoreFromFile(File(filePath));

        if (!mounted) return;
        if (success) {
          // تحديث (Invalidate) كافة المزودات الأساسية لضمان قراءة الملف المستعاد
          ref.invalidate(userProfileNotifierProvider);
          ref.invalidate(vehiclesProvider);
          ref.invalidate(vehiclesNotifierProvider);
          ref.invalidate(activeVehicleProvider);
          ref.invalidate(activeVehicleIdProvider);
          ref.invalidate(activeVehicleOilTrackingProvider);
          ref.invalidate(documentsProvider);

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'تمت استعادة كافة البيانات وقاعدة البيانات والصور بنجاح!',
              ),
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
              content: Text('فشلت استعادة النسخة الاحتياطية أو الملف غير صالح'),
              backgroundColor: AppColors.statusDanger,
            ),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشل في استعادة النسخة الاحتياطية: $e'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isRestoring = false);
      }
    }
  }
  // -----------------------------------------------



  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 28.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      const SizedBox(height: 50),

                      // أيقونة المستخدم والسيارة العلوية كما في التصميم
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: const BoxDecoration(
                              color: AppColors.primaryLight,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.person_outline_rounded,
                              size: 46,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 36),

                      // العنوان الرئيسي
                      const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'مرحباً بك في My Cars',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // العنوان الفرعي
                      const Text(
                        'للبدء، أدخل اسم المستخدم فقط',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                        ),
                      ),

                      const SizedBox(height: 40),

                      // حقل إدخال الاسم
                      TextFormField(
                        controller: _nameController,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _handleSubmit(),
                        validator: InputValidators.validateUserName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'اسم المستخدم',
                          prefixIcon: const Icon(
                            Icons.person_outline_rounded,
                            color: AppColors.textSecondary,
                          ),
                          suffixIcon: _nameController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 20),
                                  onPressed: () {
                                    setState(() {
                                      _nameController.clear();
                                    });
                                  },
                                )
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),

                      const SizedBox(height: 24),

                      // زر دخول
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton(
                          onPressed: _isLoading || _isRestoring
                              ? null
                              : _handleSubmit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 3,
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Text(
                                  'دخول',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // العبارة التوضيحية لعدم الحاجة لإنترنت أو حساب
                      const Text(
                        'لا حاجة لتسجيل حساب.\nفقط اسم المستخدم',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),

                      const SizedBox(height: 30),

                      // --- زر استعادة النسخة الاحتياطية الجديد ---
                      TextButton.icon(
                        onPressed: _isLoading || _isRestoring
                            ? null
                            : _handleRestoreBackup,
                        icon: _isRestoring
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.restore,
                                color: AppColors.primary,
                              ),
                        label: Text(
                          _isRestoring
                              ? 'جاري الاستعادة...'
                              : 'استعادة نسخة احتياطية سابقة',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                      // -------------------------------------------

                      const SizedBox(height: 30),
                    ],
                  ),
                ),
              ),
            ),

            // رسمة الطريق والمنظر السفلي التزييني المطابق للتصميم
            SizedBox(
              height: 120,
              width: double.infinity,
              child: CustomPaint(painter: _RoadIllustrationPainter()),
            ),
          ],
        ),
      ),
    );
  }
}

/// رسام زخرفي يعكس منظر الطريق والتلال في أسفل شاشة الدخول
class _RoadIllustrationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // تلال خلفية خفيفة بتدرج أزرق ناعم
    final hillPaint1 = Paint()
      ..color = AppColors.primaryLight.withValues(alpha: 0.45)
      ..style = PaintingStyle.fill;

    final path1 = Path()
      ..moveTo(0, h * 0.45)
      ..quadraticBezierTo(w * 0.25, h * 0.15, w * 0.5, h * 0.35)
      ..quadraticBezierTo(w * 0.75, h * 0.55, w, h * 0.25)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(path1, hillPaint1);

    final hillPaint2 = Paint()
      ..color = AppColors.primaryLight.withValues(alpha: 0.8)
      ..style = PaintingStyle.fill;

    final path2 = Path()
      ..moveTo(0, h * 0.6)
      ..quadraticBezierTo(w * 0.35, h * 0.4, w * 0.65, h * 0.65)
      ..quadraticBezierTo(w * 0.85, h * 0.5, w, h * 0.6)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(path2, hillPaint2);

    // الطريق المنطلق نحو الأفق
    final roadPaint = Paint()
      ..color = const Color(0xFF90CAF9)
      ..style = PaintingStyle.fill;

    final roadPath = Path()
      ..moveTo(w * 0.48, h * 0.5)
      ..lineTo(w * 0.52, h * 0.5)
      ..lineTo(w * 0.68, h)
      ..lineTo(w * 0.32, h)
      ..close();
    canvas.drawPath(roadPath, roadPaint);

    // خط المنتصف للطريق
    final linePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      Offset(w * 0.5, h * 0.58),
      Offset(w * 0.5, h * 0.95),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
