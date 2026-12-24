import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../../domain/services/oil_tracking_service.dart';
import '../../../../shared/widgets/app_blue_app_bar.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../controllers/vehicle_controller.dart';

/// شاشة تفاصيل السيارة (SCR-05)
/// مطابقة للتصميم الخامس في المعرض الهندسي مع علامات التبويب ومعلومات العداد والزيت
class VehicleDetailsScreen extends ConsumerStatefulWidget {
  final VehicleModel vehicle;

  const VehicleDetailsScreen({super.key, required this.vehicle});

  @override
  ConsumerState<VehicleDetailsScreen> createState() =>
      _VehicleDetailsScreenState();
}

class _VehicleDetailsScreenState extends ConsumerState<VehicleDetailsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late VehicleModel _currentVehicle;

  @override
  void initState() {
    super.initState();
    _currentVehicle = widget.vehicle;
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showDeleteConfirmation() {
    final navigator = Navigator.of(context);

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: AppColors.statusDanger,
              size: 28,
            ),
            SizedBox(width: 8),
            Text('تأكيد حذف السيارة'),
          ],
        ),
        content: Text(
          'هل أنت متأكد من حذف "${_currentVehicle.nickname}"؟\n\nتنبيه: سيؤدي حذف السيارة إلى حذف جميع قراءات العداد وسجلات الصيانة المرتبطة بها نهائياً ولا يمكن التراجع عن هذا الإجراء.',
          style: const TextStyle(height: 1.4, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              final success = await ref
                  .read(vehiclesNotifierProvider.notifier)
                  .deleteVehicle(_currentVehicle.id);

              if (!mounted) return;
              if (success) {
                AppTopFeedback.showSuccess(context, 'تم حذف السيارة بنجاح');
                navigator.pop();
              } else {
                AppTopFeedback.showError(context, 'تعذر حذف السيارة');
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.statusDanger,
              foregroundColor: Colors.white,
              minimumSize: const Size(100, 44),
            ),
            child: const Text('تأكيد الحذف'),
          ),
        ],
      ),
    );
  }

  String _formatKm(int km) {
    return km.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  @override
  Widget build(BuildContext context) {
    // مراقبة تحديثات السيارة من المزود في حال تم تعديلها
    final vehiclesAsync = ref.watch(vehiclesNotifierProvider);
    vehiclesAsync.whenData((list) {
      final updated = list.where((v) => v.id == _currentVehicle.id);
      if (updated.isNotEmpty) {
        _currentVehicle = updated.first;
      }
    });

    final latestOdoAsync = ref.watch(
      vehicleLatestOdometerProvider(_currentVehicle.id),
    );
    final odometerStr = latestOdoAsync.maybeWhen(
      data: (odo) => odo != null ? '${_formatKm(odo)} كم' : 'غير مسجل',
      orElse: () => '...',
    );

    final readingsAsync = ref.watch(
      vehicleOdometerReadingsProvider(_currentVehicle.id),
    );
    final initialOdoStr = readingsAsync.maybeWhen(
      data: (readings) {
        if (readings.isEmpty) return 'غير مسجل';
        final earliest = readings.reduce((a, b) {
          final cmp = a.readingDate.compareTo(b.readingDate);
          if (cmp != 0) return cmp <= 0 ? a : b;
          return a.readingKm <= b.readingKm ? a : b;
        });
        return '${_formatKm(earliest.readingKm)} كم';
      },
      orElse: () => '...',
    );

    final oilTrackingAsync = ref.watch(
      vehicleOilTrackingProvider(_currentVehicle.id),
    );

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBlueAppBar(
        title: 'تفاصيل السيارة',
        actions: [
          IconButton(
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFFCA5A5),
            ),
            tooltip: 'حذف السيارة',
            onPressed: _showDeleteConfirmation,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // بطاقة رأس الصفحة: صورة السيارة واسمها ولوحتها
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              color: Colors.white,
              child: Column(
                children: [
                  // صورة السيارة أو الأيقونة بحجم بارز
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: () {
                      final resolved = ImagePathHelper.resolveSync(_currentVehicle.imagePath);
                      if (resolved != null && File(resolved).existsSync()) {
                        return Image.file(
                          File(resolved),
                          width: 140,
                          height: 90,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => _buildFallbackDetailImage(),
                        );
                      }
                      return _buildFallbackDetailImage();
                    }(),
                  ),
                  const SizedBox(height: 12),

                  // الاسم البارز وشعار الشركة المصنعة
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (ManufacturerConstants.getLogoForManufacturer(_currentVehicle.manufacturer) != null) ...[
                        Image.asset(
                          ManufacturerConstants.getLogoForManufacturer(_currentVehicle.manufacturer)!,
                          width: 22,
                          height: 22,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        _currentVehicle.nickname,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),

                  // رقم اللوحة
                  if (_currentVehicle.plateNumber != null &&
                      _currentVehicle.plateNumber!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      _currentVehicle.plateNumber!,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // شريط علامات التبويب (Tabs) كما في التصميم
            Container(
              color: Colors.white,
              child: TabBar(
                controller: _tabController,
                indicatorColor: AppColors.primary,
                indicatorWeight: 3,
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textSecondary,
                labelStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
                unselectedLabelStyle: const TextStyle(fontSize: 15),
                tabs: const [
                  Tab(text: 'معلومات عامة'),
                  Tab(text: 'العداد والزيت'),
                ],
              ),
            ),

            const SizedBox(height: 1),

            // محتوى علامات التبويب
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // 1. تبويب: معلومات عامة
                  _buildGeneralInfoTab(initialOdoStr),

                  // 2. تبويب: العداد والزيت
                  _buildOdometerAndOilTab(odometerStr, oilTrackingAsync),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // زر تعديل البيانات
              ElevatedButton(
                onPressed: () {
                  Navigator.pushNamed(
                    context,
                    AppRouter.addVehicle,
                    arguments: _currentVehicle,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  minimumSize: const Size.fromHeight(54),
                ),
                child: const Text(
                  'تعديل البيانات',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // زر تم للانتقال للشاشة الرئيسية
              ElevatedButton(
                onPressed: () {
                  ref
                      .read(activeVehicleIdProvider.notifier)
                      .set(_currentVehicle.id);
                  Navigator.pushNamedAndRemoveUntil(
                    context,
                    AppRouter.dashboard,
                    (route) => false,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  minimumSize: const Size.fromHeight(54),
                ),
                child: const Text(
                  'تم',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// محتوى تبويب المعلومات العامة
  Widget _buildGeneralInfoTab(String initialOdoStr) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
        color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              _buildInfoRow(
                icon: Icons.calendar_today_rounded,
                label: 'سنة الصنع',
                value: _currentVehicle.year != null
                    ? _currentVehicle.year.toString()
                    : 'غير محدد',
              ),

              const Divider(height: 1, color: AppColors.borderLight),
              _buildInfoRow(
                icon: Icons.business_rounded,
                label: 'الشركة المصنعة',
                value: _currentVehicle.manufacturer ?? 'غير محدد',
              ),
              const Divider(height: 1, color: AppColors.borderLight),
              _buildInfoRow(
                icon: Icons.model_training_rounded,
                label: 'الطراز',
                value: _currentVehicle.model ?? 'غير محدد',
              ),
              const Divider(height: 1, color: AppColors.borderLight),
              _buildInfoRow(
                icon: Icons.speed_rounded,
                label: 'ممشى السيارة الأول',
                value: initialOdoStr,
              ),
              const Divider(height: 1, color: AppColors.borderLight),
              _buildInfoRow(
                icon: Icons.access_time_rounded,
                label: 'تاريخ الإضافة',
                value: AppDateFormatter.format(_currentVehicle.createdAt),
              ),
              if (_currentVehicle.notes != null &&
                  _currentVehicle.notes!.isNotEmpty) ...[
                const Divider(height: 1, color: AppColors.borderLight),
                _buildInfoRow(
                  icon: Icons.notes_rounded,
                  label: 'ملاحظات',
                  value: _currentVehicle.notes!,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// محتوى تبويب العداد والزيت
  Widget _buildOdometerAndOilTab(
    String odometerStr,
    AsyncValue<OilTrackingResult> oilTrackingAsync,
  ) {
    final oilResult = oilTrackingAsync.asData?.value;

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        // 1. بطاقة قراءة العداد الحالية (قابلة للنقر لتحديث العداد)
        InkWell(
          onTap: () {
            Navigator.pushNamed(
              context,
              AppRouter.odometerUpdate,
              arguments: _currentVehicle,
            );
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
        color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.speed_rounded,
                    color: AppColors.primary,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'قراءة العداد الحالية (انقر للتحديث)',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        odometerStr,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 14),

        // 2. بطاقة متابعة الزيت (قابلة للنقر للانتقال لشاشة الزيت)
        InkWell(
          onTap: () {
            Navigator.pushNamed(
              context,
              AppRouter.oilTracking,
              arguments: _currentVehicle,
            );
          },
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
        color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.statusGoodLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.water_drop_rounded,
                    color: AppColors.statusGood,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'متابعة حالة الزيت (انقر للتفاصيل)',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        oilResult != null &&
                                oilResult.status != OilStatus.insufficientData
                            ? '${oilResult.remainingDistanceKm} كم متبقية'
                            : 'حالة الزيت: جيد',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 14),

        // 3. بطاقة فترة ونوع الزيت
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
        color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              _buildInfoRow(
                icon: Icons.timer_outlined,
                label: 'فترة تغيير الزيت',
                value: '${_currentVehicle.oilIntervalKm} كم',
              ),
              if (_currentVehicle.oilType != null &&
                  _currentVehicle.oilType!.isNotEmpty) ...[
                const Divider(height: 1, color: AppColors.borderLight),
                _buildInfoRow(
                  icon: Icons.opacity_rounded,
                  label: 'نوع الزيت المعتمد',
                  value: _currentVehicle.oilType!,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// بناء صف تفاصيل فردي
  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 12),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFallbackDetailImage() {
    return Container(
      width: 140,
      height: 90,
      decoration: BoxDecoration(
        color: AppColors.primaryLight.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Image.asset(
        'images/active_car.jpg',
        width: 140,
        height: 90,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => const Center(
          child: Icon(
            Icons.directions_car_filled_rounded,
            size: 55,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
