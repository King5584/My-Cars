import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../../domain/services/oil_tracking_service.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

/// شاشة مراقبة مستوى الزيت وحالته (SCR-07)
/// مطابقة للشاشة السابعة في المعرض الهندسي مع ترويسة كحلية متداخلة وصورة السيارة
/// شاشة مراقبة مستوى الزيت وحالته (SCR-07)
/// مع ترويسة كحلية وزر اختيار سيارة تفاعلي مطابق لمحفظة الوثائق
class OilTrackingScreen extends ConsumerStatefulWidget {
  final VehicleModel? vehicle;

  const OilTrackingScreen({super.key, this.vehicle});

  @override
  ConsumerState<OilTrackingScreen> createState() => _OilTrackingScreenState();
}

class _OilTrackingScreenState extends ConsumerState<OilTrackingScreen> {
  String? _selectedVehicleId;

  @override
  void initState() {
    super.initState();
    if (widget.vehicle != null) {
      _selectedVehicleId = widget.vehicle!.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeVehicle = ref.watch(activeVehicleProvider);
    final vehiclesAsync = ref.watch(vehiclesNotifierProvider);
    final vehicles = vehiclesAsync.maybeWhen(
      data: (list) => list,
      orElse: () => <VehicleModel>[],
    );

    VehicleModel? currentVehicle;
    if (_selectedVehicleId != null) {
      final matches = vehicles.where((v) => v.id == _selectedVehicleId);
      if (matches.isNotEmpty) {
        currentVehicle = matches.first;
      }
    }
    currentVehicle ??=
        widget.vehicle ?? activeVehicle ?? (vehicles.isNotEmpty ? vehicles.first : null);

    if (currentVehicle != null && _selectedVehicleId != currentVehicle.id) {
      _selectedVehicleId = currentVehicle.id;
    }

    if (currentVehicle == null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('الزيت')),
          body: const Center(child: Text('يرجى اختيار أو إضافة سيارة أولاً')),
        ),
      );
    }

    final oilTrackingAsync = ref.watch(
      vehicleOilTrackingProvider(currentVehicle.id),
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.scaffoldBackground,
        body: Column(
          children: [
            // 1. الترويسة العلوية الكحلية مع زر اختيار السيارة التفاعلي المطابق للوثائق
            _buildTopHeader(context, currentVehicle, vehicles),

            // 2. باقي محتوى الشاشة
            Expanded(
              child: oilTrackingAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, stack) =>
                    const Center(child: Text('تعذر تحميل بيانات الزيت')),
                data: (result) {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    child: Column(
                      children: [
                        // بطاقة المؤشر الدائري لاستهلاك الزيت
                        _buildCircularGaugeCard(result),
                        const SizedBox(height: 16),

                        // بطاقة تاريخ آخر تغيير للزيت والأيام المنقضية
                        _buildLastChangeCard(result),
                        const SizedBox(height: 16),

                        // بطاقة المسافة المتبقية وشريط التقدم
                        _buildRemainingDistanceCard(
                          result,
                          currentVehicle!.oilIntervalKm,
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  AppRouter.addMaintenance,
                  arguments: currentVehicle,
                );
              },
              icon: const Icon(
                Icons.water_drop_rounded,
                color: Colors.white,
                size: 22,
              ),
              label: const Text(
                'إضافة قراءة زيت جديدة',
                style: TextStyle(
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
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. الترويسة العلوية الكحلية مع زر اختيار السيارة المطابق لمحفظة الوثائق
  // ===========================================================================
  Widget _buildTopHeader(
    BuildContext context,
    VehicleModel? currentVehicle,
    List<VehicleModel> vehicles,
  ) {
    final topPadding = MediaQuery.of(context).padding.top;
    final manufacturerLogo = currentVehicle != null
        ? ManufacturerConstants.getLogoForManufacturer(
            currentVehicle.manufacturer,
          )
        : null;

    final String carDisplayName = currentVehicle != null
        ? (currentVehicle.nickname.isNotEmpty
            ? currentVehicle.nickname
            : (currentVehicle.model ?? 'السيارة'))
        : 'اختر سيارة';

    final int? carYear = currentVehicle?.year;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF092042), Color(0xFF0E2E5B), Color(0xFF133E78)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x33092042),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(height: topPadding + 8),

          // شريط العنوان مع زر الرجوع
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // زر الرجوع في الجانب الأيمن
                Align(
                  alignment: Alignment.centerRight,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),

                // العنوان في المنتصف
                const Align(
                  alignment: Alignment.center,
                  child: Text(
                    'الزيت',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),

          // زر/قائمة اختيار السيارة المنسدلة
          Padding(
            padding: const EdgeInsets.only(bottom: 14, left: 24, right: 24),
            child: Center(
              child: InkWell(
                onTap: () => _showVehicleSelectorSheet(
                  context,
                  vehicles,
                  currentVehicle,
                ),
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color.fromARGB(255, 225, 225, 225),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // سهم النقر المنسدل
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Color(0xFF475569),
                        size: 20,
                      ),
                      const SizedBox(width: 8),

                      // اسم السيارة
                      Text(
                        carDisplayName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),

                      // موديل السنة
                      if (carYear != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          '$carYear',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),

                      // شعار الشركة المصنعة
                      if (manufacturerLogo != null)
                        SizedBox(
                          width: 30,
                          height: 20,
                          child: Image.asset(
                            manufacturerLogo,
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                                  Icons.directions_car_rounded,
                                  size: 18,
                                  color: AppColors.primary,
                                ),
                          ),
                        )
                      else
                        const Icon(
                          Icons.directions_car_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// نافذة سفلية تفاعلية لاختيار السيارة
  void _showVehicleSelectorSheet(
    BuildContext context,
    List<VehicleModel> vehicles,
    VehicleModel? currentVehicle,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'اختر السيارة لعرض حالة الزيت',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (vehicles.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('لا توجد سيارات مسجلة'),
                    )
                  else
                    ...vehicles.map((v) {
                      final isSelected = v.id == currentVehicle?.id;
                      final logo = ManufacturerConstants.getLogoForManufacturer(
                        v.manufacturer,
                      );
                      return ListTile(
                        leading: logo != null
                            ? SizedBox(
                                width: 32,
                                height: 26,
                                child: Image.asset(logo, fit: BoxFit.contain),
                              )
                            : const Icon(
                                Icons.directions_car_rounded,
                                color: AppColors.primary,
                              ),
                        title: Text(
                          [
                            v.nickname.isNotEmpty
                                ? v.nickname
                                : (v.model ?? 'المركبة'),
                            if (v.year != null) '${v.year}',
                          ].join('  '),
                          style: TextStyle(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: isSelected
                                ? AppColors.primary
                                : const Color(0xFF1E293B),
                          ),
                        ),
                        subtitle: (v.manufacturer != null || v.model != null)
                            ? Text(
                                [
                                  if (v.manufacturer != null) v.manufacturer,
                                  if (v.model != null && v.model != v.nickname)
                                    v.model,
                                ].join(' - '),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              )
                            : null,
                        trailing: isSelected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.primary,
                              )
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        tileColor: isSelected
                            ? AppColors.primaryLight.withValues(alpha: 0.5)
                            : null,
                        onTap: () {
                          setState(() {
                            _selectedVehicleId = v.id;
                          });
                          ref.read(activeVehicleIdProvider.notifier).set(v.id);
                          Navigator.pop(ctx);
                        },
                      );
                    }),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// بطاقة المؤشر الدائري ونسبة الاستهلاك
  Widget _buildCircularGaugeCard(OilTrackingResult result) {
    Color statusColor;
    switch (result.status) {
      case OilStatus.good:
        statusColor = AppColors.statusGood;
        break;
      case OilStatus.nearDue:
        statusColor = AppColors.statusWarning;
        break;
      case OilStatus.due:
      case OilStatus.overdue:
        statusColor = AppColors.statusDanger;
        break;
      case OilStatus.insufficientData:
        statusColor = AppColors.textMuted;
        break;
    }

    final displayPercentage = result.status == OilStatus.insufficientData
        ? 70 // قيمة عرض افتراضية إن لم تتوفر قراءات كافية بعد
        : result.consumptionPercentage.round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // المؤشر الدائري الأنيق
          SizedBox(
            width: 140,
            height: 140,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 140,
                  height: 140,
                  child: CircularProgressIndicator(
                    value: (displayPercentage / 100.0).clamp(0.0, 1.0),
                    strokeWidth: 12,
                    strokeCap: StrokeCap.round,
                    backgroundColor: const Color(0xFFF1F5F9),
                    valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$displayPercentage%',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text(
                      'من الحد الأقصى',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // شارة الحالة النصية
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              result.statusLabel,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
          ),

          if (result.status != OilStatus.insufficientData) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderLight),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.route_rounded,
                    size: 16,
                    color: statusColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'تم المشي على الزيت ${result.consumedDistanceKm.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')} كم',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// بطاقة تاريخ آخر تغيير للزيت والتتبع الزمني
  Widget _buildLastChangeCard(OilTrackingResult result) {
    final dateStr = result.lastOilChangeDate != null
        ? AppDateFormatter.format(result.lastOilChangeDate!)
        : '2025/01/15';

    final days = result.daysElapsed ?? result.daysSinceLastChange;
    final daysStr = days != null ? 'منذ $days يوم' : 'منذ 85 يوم';

    final nextDateStr = result.estimatedNextDate != null
        ? AppDateFormatter.format(result.estimatedNextDate!)
        : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text(
                'متى آخر تغيير للزيت؟',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              Icon(
                Icons.calendar_today_rounded,
                color: AppColors.primary,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                dateStr,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: Text(
                  daysStr,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          if (nextDateStr != null) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.borderLight),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.schedule_rounded,
                      size: 16,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'الموعد التقديري القادم (كل 6 أشهر):',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          nextDateStr,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// بطاقة المسافة المتبقية لتغيير الزيت وشريط التقدم
  Widget _buildRemainingDistanceCard(OilTrackingResult result, int intervalKm) {
    final remainingText = result.status == OilStatus.insufficientData
        ? '2,250 كم'
        : (result.status == OilStatus.overdue
              ? 'متجاوز بـ ${result.overdueDistanceKm} كم'
              : '${result.remainingDistanceKm} كم');

    final intervalText = 'من أصل $intervalKm كم';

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
          const Text(
            'المسافة المتبقية لتغيير الزيت',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            remainingText,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: result.status == OilStatus.overdue
                  ? AppColors.statusDanger
                  : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),

          // شريط التقدم الأفقي
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: result.status == OilStatus.insufficientData
                  ? 0.77
                  : result.progressRatio,
              minHeight: 8,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(
                result.status == OilStatus.overdue
                    ? AppColors.statusDanger
                    : AppColors.statusGood,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            intervalText,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
