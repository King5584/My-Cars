import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../../domain/services/oil_tracking_service.dart';
import '../../../../shared/widgets/app_drawer.dart';
import '../../../../shared/widgets/custom_curved_header.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../controllers/vehicle_controller.dart';

/// شاشة قائمة السيارات وإدارتها (SCR-03 - سياراتي)
/// تطابق التصميم الرابع في المعرض الهندسي مع ترويسة محفظة الوثائق
class VehiclesListScreen extends ConsumerWidget {
  const VehiclesListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehiclesAsync = ref.watch(vehiclesNotifierProvider);

    final isPushedRoute = ModalRoute.of(context)?.isFirst == false;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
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
        drawer: const AppDrawer(),
        body: Column(
          children: [
            // 1. الترويسة العلوية الكحلية المنحنية الموحدة (بدون زر رجوع)
            CustomCurvedHeader(
              title: 'سياراتي',
              leadingWidget: InkWell(
                onTap: () {
                  Navigator.pushNamed(context, AppRouter.addVehicle);
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),

            // 2. محتوى قائمة السيارات
            Expanded(
              child: vehiclesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, stack) {
                  debugPrint('DEBUG vehiclesAsync error: $err\n$stack');
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            size: 48,
                            color: AppColors.statusDanger,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'حدث خطأ أثناء تحميل السيارات',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$err',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.statusDanger,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: () => ref.refresh(vehiclesNotifierProvider),
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                data: (vehicles) {
                  if (vehicles.isEmpty) {
                    return _buildEmptyState(context);
                  }

                  return RefreshIndicator(
                    onRefresh: () async {
                      await ref
                          .read(vehiclesNotifierProvider.notifier)
                          .refresh();
                    },
                    child: ListView.separated(
                      padding: const EdgeInsets.only(
                        left: 16,
                        right: 16,
                        top: 16,
                        bottom: 85,
                      ),
                      itemCount: vehicles.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 14),
                      itemBuilder: (context, index) {
                        final vehicle = vehicles[index];
                        return _VehicleCard(vehicle: vehicle);
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: null,
          onPressed: () {
            Navigator.pushNamed(context, AppRouter.addVehicle);
          },
          backgroundColor: AppColors.primary,
          icon: const Icon(Icons.add_rounded, color: Colors.white),
          label: const Text(
            'إضافة سيارة',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
      ),
    ),
    );
  }

  /// الحالة الفارغة عند عدم وجود سيارات مضافة بعد
  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.directions_car_filled_rounded,
                size: 64,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'لم تقم بإضافة أي سيارة بعد',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'أضف سيارتك الأولى لمتابعة قراءة العداد ومستوى الزيت وسجلات الصيانة بسهولة.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// بطاقة عرض بيانات السيارة في القائمة
class _VehicleCard extends ConsumerWidget {
  final VehicleModel vehicle;

  const _VehicleCard({required this.vehicle});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // جلب آخر قراءة عداد مسجلة
    final latestOdometerAsync = ref.watch(
      vehicleLatestOdometerProvider(vehicle.id),
    );
    final odometerStr = latestOdometerAsync.maybeWhen(
      data: (odo) {
        if (odo == null) return '0 كم';
        final formatted = odo.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
        );
        return '$formatted كم';
      },
      orElse: () => '0 كم',
    );

    // حساب ومتابعة حالة ونسبة استهلاك الزيت للسيارة ديناميكياً
    final oilTrackingAsync = ref.watch(vehicleOilTrackingProvider(vehicle.id));
    final oilPercentage = oilTrackingAsync.maybeWhen(
      data: (res) => res.status == OilStatus.insufficientData
          ? 0
          : res.consumptionPercentage.round(),
      orElse: () => 0,
    );
    final Color oilColor = oilTrackingAsync.maybeWhen(
      data: (res) {
        switch (res.status) {
          case OilStatus.good:
            return AppColors.statusGood;
          case OilStatus.nearDue:
            return AppColors.statusWarning;
          case OilStatus.due:
          case OilStatus.overdue:
            return AppColors.statusDanger;
          case OilStatus.insufficientData:
            return AppColors.statusGood;
        }
      },
      orElse: () => AppColors.statusGood,
    );
    final Color oilBgColor = oilTrackingAsync.maybeWhen(
      data: (res) {
        switch (res.status) {
          case OilStatus.good:
            return AppColors.statusGoodLight;
          case OilStatus.nearDue:
            return AppColors.statusWarningLight;
          case OilStatus.due:
          case OilStatus.overdue:
            return AppColors.statusDangerLight;
          case OilStatus.insufficientData:
            return AppColors.statusGoodLight;
        }
      },
      orElse: () => AppColors.statusGoodLight,
    );

    // التحقق مما إذا كانت هذه هي السيارة النشطة الحالية
    final activeVehicle = ref.watch(activeVehicleProvider);
    final isActive = activeVehicle?.id == vehicle.id;

    // تجهيز اسم وعنوان السيارة
    final title = vehicle.nickname;
    final subtitle = [
      if (vehicle.manufacturer != null) vehicle.manufacturer,
      if (vehicle.model != null) vehicle.model,
      if (vehicle.year != null) vehicle.year.toString(),
    ].join(' ');

    return InkWell(
      onTap: () {
        // تعيين السيارة كسيارة نشطة
        ref.read(activeVehicleIdProvider.notifier).set(vehicle.id);
        Navigator.pushNamed(
          context,
          AppRouter.vehicleDetails,
          arguments: vehicle,
        );
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isActive ? AppColors.primary : AppColors.border,
            width: isActive ? 1.6 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isActive
                  ? AppColors.primary.withValues(alpha: 0.12)
                  : AppColors.shadow,
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            // القسم العلوي: الصورة + الاسم + اللوحة
            Row(
              children: [
                // صورة أو أيقونة السيارة
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: () {
                    final resolved = ImagePathHelper.resolveSync(vehicle.imagePath);
                    if (resolved != null && File(resolved).existsSync()) {
                      return Image.file(
                        File(resolved),
                        width: 75,
                        height: 60,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            _buildVehiclePlaceholder(),
                      );
                    }
                    return _buildVehiclePlaceholder();
                  }(),
                ),
                const SizedBox(width: 12),

                // اسم السيارة والموديل
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (subtitle.isNotEmpty && subtitle != title) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // شارة السيارة النشطة فقط (تمت إزالة رقم اللوحة حسب الطلب)
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF81C784)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 13,
                          color: AppColors.statusGood,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'النشطة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.statusGood,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 14),
            const Divider(height: 1, color: Color.fromARGB(255, 28, 28, 28)),
            const SizedBox(height: 10),

            // القسم السفلي: شريط الإحصاءات (3 عناصر من اليمين إلى اليسار مع MainAxisAlignment.spaceBetween)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // 1. العنصر الأول (يمين): شعار الشركة المصنعة في حاوية أنيقة
                Container(
                  width: 60,
                  height: 50,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child:
                      ManufacturerConstants.getLogoForManufacturer(
                            vehicle.manufacturer,
                          ) !=
                          null
                      ? Image.asset(
                          ManufacturerConstants.getLogoForManufacturer(
                            vehicle.manufacturer,
                          )!,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.directions_car_rounded,
                                size: 20,
                                color: AppColors.textSecondary,
                              ),
                        )
                      : const Icon(
                          Icons.directions_car_rounded,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                ),

                // 2. العنصر الثاني (المنتصف): بطاقة مستوى الزيت
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: oilBgColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.water_drop_rounded,
                        size: 16,
                        color: oilColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'مستوى الزيت',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '$oilPercentage%',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: oilColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // 3. العنصر الثالث (يسار): بطاقة العداد / الممشى
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.speed_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'العداد',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          odometerStr,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVehiclePlaceholder() {
    return Container(
      width: 68,
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.primaryLight.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Image.asset(
        'images/active_car.jpg',
        width: 68,
        height: 48,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => const Icon(
          Icons.directions_car_filled_rounded,
          color: AppColors.primary,
          size: 28,
        ),
      ),
    );
  }
}
//<FollowUp>
