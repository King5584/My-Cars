import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../data/repositories/backup_repository.dart';
import '../../../maintenance/presentation/controllers/maintenance_controller.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../onboarding/presentation/controllers/user_controller.dart';
import '../../../reports/presentation/controllers/reports_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';
import '../../../documents/presentation/controllers/documents_controller.dart';
import '../../../settings/presentation/controllers/currency_controller.dart';

/// شاشة النسخ الاحتياطي واستعادة البيانات (SCR-12)
/// مطابقة للشاشة العاشرة في المعرض مع تصدير واستيراد ملف قاعدة البيانات (.db)
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _isExporting = false;
  bool _isRestoring = false;

  /// تصدير ملف قاعدة البيانات SQLite ومشاركتها
  Future<void> _handleExport() async {
    setState(() => _isExporting = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final success = await ref.read(backupRepositoryProvider).exportDatabase();
      if (!mounted) return;

      if (success) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('تم تصدير ملف النسخة الاحتياطية الشاملة (.zip) بنجاح'),
            backgroundColor: AppColors.statusGood,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('تعذر تصدير النسخة الاحتياطية'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  /// استعادة قاعدة البيانات من ملف .zip أو .db أو ملف بدون امتداد
  Future<void> _handleRestore() async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.statusWarning, size: 28),
            SizedBox(width: 8),
            Text('تأكيد الاستعادة'),
          ],
        ),
        content: const Text(
          'تنبيه: سيؤدي استيراد ملف النسخة الاحتياطية إلى استبدال قاعدة البيانات الحالية بالكامل واستعادة كافة السجلات والصور المرفقة.\n\nيدعم التطبيق استعادة كافة الصيغ: ملفات الأرشيف الشاملة الحديثة (.zip) أو ملفات قواعد البيانات السابقة (.db)، وحتى الملفات المستلمة عبر واتساب وتيليجرام بدون امتداد.\n\nهل ترغب في المتابعة واختيار الملف؟',
          style: TextStyle(height: 1.5, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('متابعة واختيار الملف'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isRestoring = true);

    try {
      final success = await ref.read(backupRepositoryProvider).restoreDatabase();
      if (!mounted) return;

      if (success) {
        // تحديث وإعادة تحميل كافة مزودات البيانات في التطبيق فوراً
        _refreshAllProviders();

        messenger.showSnackBar(
          const SnackBar(
            content: Text('تمت استعادة كافة البيانات وقاعدة البيانات والصور بنجاح!'),
            backgroundColor: AppColors.statusGood,
          ),
        );

        // التوجيه فوراً إلى الشاشة الرئيسية وتنظيف مكدس الصفحات
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRouter.dashboard,
          (route) => false,
        );
      } else {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('تم إلغاء الاستعادة أو الملف غير صالح'),
            backgroundColor: AppColors.textSecondary,
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء استعادة النسخة الاحتياطية'),
          backgroundColor: AppColors.statusDanger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  /// إعادة تحميل كامل المزودات بعد نجاح استعادة قاعدة البيانات
  void _refreshAllProviders() {
    ref.invalidate(userProfileNotifierProvider);
    ref.invalidate(vehiclesNotifierProvider);
    ref.invalidate(activeVehicleProvider);
    ref.invalidate(activeVehicleIdProvider);
    ref.invalidate(activeVehicleMaintenanceRecordsProvider);
    ref.invalidate(activeVehicleLatestMaintenanceProvider);
    ref.invalidate(activeVehicleTotalCostProvider);
    ref.invalidate(activeVehicleOilTrackingProvider);
    ref.invalidate(reportsDataProvider);
    ref.invalidate(documentsProvider);
    ref.invalidate(savedDriverNamesProvider);
    ref.invalidate(appCurrencyProvider);
  }

  @override
  Widget build(BuildContext context) {
    final isPushedRoute = ModalRoute.of(context)?.isFirst == false;

    return PopScope(
      canPop: !isPushedRoute,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRouter.dashboard,
          (route) => false,
        );
      },
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        appBar: AppBar(
        title: const Text('النسخ الاحتياطي والاستعادة'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            children: [
              // 1. بطاقة توضيحية لنظام النسخ الاحتياطي الشامل
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.shadow,
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryLight,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.cloud_sync_rounded,
                        size: 38,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'النسخ الاحتياطي الشامل بالبصمة الرقمية',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'يشمل النسخ الاحتياطي الشامل جميع بيانات مركباتك وسجلات الصيانة وقراءات العداد والوثائق وكافة الصور المرفقة في ملف مضغوط (.zip).\n\nكما يدعم محرك الاستعادة الذكي قراءة البصمة الرقمية للملفات لاستعادة النسخ القديمة (.db) والحديثة (.zip) حتى وإن تم استلامها دون امتداد.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.55,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // 2. بطاقة تصدير النسخة الاحتياطية الشاملة
              _buildActionCard(
                icon: Icons.upload_file_rounded,
                iconColor: AppColors.primary,
                iconBg: AppColors.primaryLight,
                title: 'تصدير نسخة احتياطية شاملة (.zip)',
                subtitle: 'حفظ ومشاركة ملف أرشيف مضغوط يضم قاعدة البيانات وكافة الصور المرفقة لحفظه بأمان أو نقله لجهاز آخر.',
                buttonText: 'تصدير ومشاركة النسخة الشاملة',
                buttonColor: AppColors.primary,
                isLoading: _isExporting,
                onTap: _isExporting || _isRestoring ? null : _handleExport,
              ),

              const SizedBox(height: 16),

              // 3. بطاقة استعادة النسخة الاحتياطية
              _buildActionCard(
                icon: Icons.settings_backup_restore_rounded,
                iconColor: const Color(0xFF059669),
                iconBg: const Color(0xFFD1FAE5),
                title: 'استعادة نسخة احتياطية (.zip / .db)',
                subtitle: 'اختيار ملف نسخة احتياطية (سواء كان أرشيفاً حديثاً .zip أو قاعدة بيانات سابقة .db) واسترجاع كافة البيانات والصور فوراً.',
                buttonText: 'اختيار ملف واستعادة البيانات',
                buttonColor: const Color(0xFF059669),
                isLoading: _isRestoring,
                onTap: _isExporting || _isRestoring ? null : _handleRestore,
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    ),
    );
  }

  Widget _buildActionCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required String buttonText,
    required Color buttonColor,
    required bool isLoading,
    required VoidCallback? onTap,
  }) {
    return Container(
      width: double.infinity,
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
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: buttonColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : Text(
                      buttonText,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
