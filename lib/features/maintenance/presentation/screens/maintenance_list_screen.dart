import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/manufacturer_constants.dart';
import '../../../../core/services/feature_discovery_badges.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../data/models/maintenance_record_model.dart';
import '../../../../data/models/vehicle_model.dart';
import '../../../../domain/services/oil_tracking_service.dart';
import '../../../odometer/presentation/controllers/odometer_controller.dart';
import '../../../vehicles/presentation/controllers/vehicle_controller.dart';

import 'package:my_cars/features/settings/presentation/controllers/currency_controller.dart';

import '../../../../shared/widgets/app_drawer.dart';
import '../../../../shared/widgets/app_top_feedback.dart';
import '../../../../shared/widgets/custom_curved_header.dart';
import '../controllers/maintenance_controller.dart';
import '../controllers/periodic_maintenance_controller.dart';
import '../../domain/models/periodic_maintenance_models.dart';
import '../widgets/periodic_maintenance_card.dart';
import '../widgets/periodic_maintenance_settings_sheet.dart';
import 'maintenance_details_screen.dart';

/// شاشة سجل الصيانة (SCR-08)
/// مطابقة للشاشة الثامنة في المعرض الهندسي مع التبويبات وإجمالي التكاليف
class MaintenanceListScreen extends ConsumerStatefulWidget {
  final VehicleModel? vehicle;
  final int? initialTabIndex;

  const MaintenanceListScreen({
    super.key,
    this.vehicle,
    this.initialTabIndex,
  });

  @override
  ConsumerState<MaintenanceListScreen> createState() =>
      _MaintenanceListScreenState();
}

class _MaintenanceListScreenState extends ConsumerState<MaintenanceListScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  bool _showAllUpcomingPeriodic = false;

  @override
  void initState() {
    super.initState();
    final int rawTab =
        widget.initialTabIndex ?? ref.read(maintenanceTabIndexProvider);
    final startTab = rawTab.clamp(0, 1);
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: startTab,
    );
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (mounted) {
      setState(() {});
    }
    if (_tabController.index == 0) {
      ref
          .read(featureBadgesProvider.notifier)
          .dismiss(FeatureBadgeKey.maintenanceHistoryTab);
    }
    if (_tabController.indexIsChanging) return;
    final currentProviderTab = ref.read(maintenanceTabIndexProvider);
    if (currentProviderTab != _tabController.index) {
      ref.read(maintenanceTabIndexProvider.notifier).setTab(_tabController.index);
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  /// حذف سجل صيانة مع التأكيد
  void _confirmDelete(BuildContext context, MaintenanceRecordModel record) {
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
            Text('تأكيد حذف السجل'),
          ],
        ),
        content: Text(
          'هل أنت متأكد من حذف سجل "${record.title}"؟\n\nتنبيه: إذا كان هذا آخر تغيير للزيت، فسيؤثر حذفه على حسابات دورة وممشى الزيت.',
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
                  .read(maintenanceActionsProvider)
                  .deleteRecord(record.id, record.vehicleId);

              if (!context.mounted) return;
              if (success) {
                AppTopFeedback.showSuccess(
                  context,
                  'تم حذف سجل الصيانة بنجاح',
                );
              } else {
                AppTopFeedback.showError(
                  context,
                  'تعذر حذف سجل الصيانة',
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.statusDanger,
              foregroundColor: Colors.white,
            ),
            child: const Text('تأكيد الحذف'),
          ),
        ],
      ),
    );
  }

  /// عرض نافذة تفاصيل سجل الصيانة
  void _showRecordDetails(BuildContext context, MaintenanceRecordModel record) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalCtx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(modalCtx).size.height * 0.85,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _getCategoryColor(record.category)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _getCategoryIcon(record.category),
                                color: _getCategoryColor(record.category),
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    record.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    record.category,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(modalCtx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: AppColors.borderLight),
                  const SizedBox(height: 16),

                  _buildDetailItem(
                    'تاريخ الإجراء',
                    AppDateFormatter.format(record.serviceDate),
                    Icons.calendar_today_rounded,
                  ),
                  _buildDetailItem(
                    'قراءة العداد',
                    '${record.odometerKm.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')} كم',
                    Icons.speed_rounded,
                  ),

                  if (record.workshopName != null &&
                      record.workshopName!.isNotEmpty)
                    _buildDetailItem(
                      'مركز الصيانة / الورشة',
                      record.workshopName!,
                      Icons.store_rounded,
                    ),
                  if (record.oilType != null && record.oilType!.isNotEmpty)
                    _buildDetailItem(
                      'نوع الزيت المستخدم',
                      record.oilType!,
                      Icons.opacity_rounded,
                    ),
                  if (record.oilBrand != null && record.oilBrand!.isNotEmpty)
                    _buildDetailItem(
                      'ماركة الزيت',
                      record.oilBrand!,
                      Icons.branding_watermark_outlined,
                    ),
                  if (record.nextOilIntervalKm != null)
                    _buildDetailItem(
                      'فترة الزيت المحددة',
                      '${record.nextOilIntervalKm} كم',
                      Icons.timer_outlined,
                    ),
                  if (record.hasAdditionalItems) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderLight),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الأعمال الإضافية (${record.additionalItemsCount})',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ...record.items.map(
                            (sub) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      '• ${sub.title}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${(sub.totalCostMinor / 100.0).toStringAsFixed(0)} ${ref.read(currencySymbolProvider)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (record.partsCostMinor > 0)
                    _buildDetailItem(
                      'تكلفة قطع الغيار',
                      '${(record.partsCostMinor / 100.0).toStringAsFixed(0)} ${ref.read(currencySymbolProvider)}',
                      Icons.shopping_bag_outlined,
                    ),
                  if (record.laborCostMinor > 0)
                    _buildDetailItem(
                      'أجرة العمل / الفني',
                      '${(record.laborCostMinor / 100.0).toStringAsFixed(0)} ${ref.read(currencySymbolProvider)}',
                      Icons.handyman_outlined,
                    ),
                  _buildDetailItem(
                    'إجمالي التكلفة',
                    '${(record.totalCostMinor / 100.0).toStringAsFixed(0)} ${ref.read(currencySymbolProvider)}',
                    Icons.payments_rounded,
                    valueColor: AppColors.primary,
                  ),
                  if (record.notes != null && record.notes!.isNotEmpty)
                    _buildDetailItem(
                      'ملاحظات إضافية',
                      record.notes!,
                      Icons.notes_rounded,
                    ),

                  if (record.hasInvoiceImages) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.receipt_long_rounded,
                                color: AppColors.primary,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                record.allInvoiceImagePaths.length == 1
                                    ? 'فاتورة صيانة مرفقة'
                                    : 'فواتير صيانة مرفقة (${record.allInvoiceImagePaths.length})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                showInvoiceGalleryViewer(
                                  context,
                                  record.allInvoiceImagePaths,
                                );
                              },
                              icon: const Icon(
                                Icons.receipt_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                              label: Text(
                                record.allInvoiceImagePaths.length == 1
                                    ? 'عرض صورة الفاتورة'
                                    : 'عرض الفواتير (${record.allInvoiceImagePaths.length})',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(modalCtx);
                      Navigator.pushNamed(
                        context,
                        AppRouter.maintenanceDetails,
                        arguments: record,
                      );
                    },
                    icon: const Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    label: const Text(
                      'عرض صفحة التفاصيل الكاملة',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      side: const BorderSide(color: AppColors.primary),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(modalCtx);
                            Navigator.pushNamed(
                              context,
                              AppRouter.addMaintenance,
                              arguments: record,
                            );
                          },
                          icon: const Icon(
                            Icons.edit_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          label: const Text(
                            'تعديل السجل',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(modalCtx);
                            _confirmDelete(context, record);
                          },
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.statusDanger,
                            size: 20,
                          ),
                          label: const Text(
                            'حذف السجل',
                            style: TextStyle(
                              color: AppColors.statusDanger,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(
                              color: AppColors.statusDanger,
                            ),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailItem(
    String label,
    String value,
    IconData icon, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(maintenanceTabIndexProvider, (previous, next) {
      if (_tabController.index != next) {
        _tabController.animateTo(next);
      }
    });

    final activeVehicle = widget.vehicle ?? ref.watch(activeVehicleProvider);

    if (activeVehicle == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('الصيانة')),
        body: const Center(child: Text('يرجى اختيار أو إضافة سيارة أولاً')),
      );
    }

    final recordsAsync = ref.watch(
      vehicleMaintenanceRecordsProvider(activeVehicle.id),
    );
    final totalCostAsync = ref.watch(
      vehicleTotalCostProvider(activeVehicle.id),
    );
    final oilTrackingAsync = ref.watch(
      vehicleOilTrackingProvider(activeVehicle.id),
    );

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
        drawer: const AppDrawer(),
        body: Column(
          children: [
            // 1. الترويسة العلوية الكحلية المنحنية مع التبويبات (بدون زر رجوع)
            CustomCurvedHeader(
              title: 'الصيانة',
              bottomWidget: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.all(4),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  labelColor: const Color(0xFF092042),
                  unselectedLabelColor: Colors.white.withValues(alpha: 0.8),
                  labelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: [
                    Tab(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('سجل الصيانة'),
                          if (ref
                              .watch(featureBadgesProvider)
                              .containsKey(
                                FeatureBadgeKey.maintenanceHistoryTab,
                              )) ...[
                            const SizedBox(width: 6),
                            const FeatureNewBadge(),
                          ],
                        ],
                      ),
                    ),
                    const Tab(text: 'الصيانة القادمة'),
                  ],
                ),
              ),
            ),

            // 2. محتوى التبويبات
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // 1. تبويب: سجل الصيانة
                  _buildAllMaintenanceTab(
                    recordsAsync,
                    totalCostAsync,
                    activeVehicle,
                  ),

                  // 2. تبويب: الصيانة القادمة والتذكيرات
                  _buildUpcomingMaintenanceTab(
                    oilTrackingAsync,
                    activeVehicle,
                    recordsAsync,
                  ),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: _tabController.index == 0
            ? FeatureNewHighlight(
                active: ref
                    .watch(featureBadgesProvider)
                    .containsKey(FeatureBadgeKey.maintenanceAddButton),
                borderRadius: BorderRadius.circular(16),
                child: FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: () {
                    ref
                        .read(featureBadgesProvider.notifier)
                        .dismiss(FeatureBadgeKey.maintenanceAddButton);
                    Navigator.pushNamed(
                      context,
                      AppRouter.addMaintenance,
                      arguments: activeVehicle,
                    );
                  },
                  backgroundColor: AppColors.primary,
                  icon: const Icon(Icons.add_rounded, color: Colors.white),
                  label: const Text(
                    'إضافة صيانة',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  /// بطاقة معلومات السيارة الاحترافية
  Widget _buildVehicleHeaderCard(VehicleModel vehicle) {
    final manufacturerLogo = ManufacturerConstants.getLogoForManufacturer(
      vehicle.manufacturer,
    );
    final String carDisplayName = vehicle.nickname.isNotEmpty
        ? vehicle.nickname
        : (vehicle.model ?? 'السيارة');
    final String? manufacturerName = vehicle.manufacturer;
    final int? carYear = vehicle.year;
    final String? plateNumber = vehicle.plateNumber;

    return Container(
      width: double.infinity,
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
                Text(
                  carDisplayName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
    );
  }

  /// تبويب جميع الصيانات مع بطاقة الملخص المالي
  Widget _buildAllMaintenanceTab(
    AsyncValue<List<MaintenanceRecordModel>> recordsAsync,
    AsyncValue<int> totalCostAsync,
    VehicleModel vehicle,
  ) {
    return recordsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) =>
          const Center(child: Text('تعذر تحميل سجل الصيانة')),
      data: (records) {
        final totalMinor = totalCostAsync.value ?? 0;
        final totalSAR = (totalMinor / 100.0)
            .toStringAsFixed(0)
            .replaceAllMapped(
              RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
              (m) => '${m[1]},',
            );

        return ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          children: [
            // 1. بطاقة معلومات السيارة الاحترافية
            _buildVehicleHeaderCard(vehicle),
            const SizedBox(height: 14),

            // 2. بطاقة ملخص إجمالي المصاريف وعدد العمليات
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, Color(0xFF1E40AF)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'إجمالي تكاليف الصيانة',
                        style: TextStyle(fontSize: 13, color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$totalSAR ${ref.watch(currencySymbolProvider)}',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${records.length} عمليات',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            if (records.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Column(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.build_circle_outlined,
                        size: 44,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'لا توجد سجلات صيانة بعد',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'أضف أول عملية صيانة لتوثيق أعمال ومصروفات سيارتك',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: records.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final item = records[index];
                  final costFormatted = (item.totalCostMinor / 100.0)
                      .toStringAsFixed(0)
                      .replaceAllMapped(
                        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                        (m) => '${m[1]},',
                      );

                  final categoryColor = _getCategoryColor(item.category);
                  final categoryIcon = _getCategoryIcon(item.category);

                  return InkWell(
                    onTap: () => _showRecordDetails(context, item),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadow,
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          // أيقونة فئة الصيانة
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: categoryColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: categoryColor.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Icon(
                              categoryIcon,
                              color: categoryColor,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 14),

                          // التفاصيل النصية
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_formatKm(item.odometerKm)} كم',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  AppDateFormatter.format(item.serviceDate),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // المجموعة اليسرى: السعر وشارتا عدد الأعمال والفاتورة بأقصى اليسار
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '$costFormatted ${ref.watch(currencySymbolProvider)}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (item.hasAdditionalItems) ...[
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(
                                      alpha: 0.1,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${item.totalWorkItemsCount} أعمال صيانة',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                              if (item.hasInvoiceImages) ...[
                                const SizedBox(height: 5),
                                InkWell(
                                  onTap: () => showInvoiceGalleryViewer(
                                    context,
                                    item.allInvoiceImagePaths,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.receipt_rounded,
                                          size: 12,
                                          color: AppColors.primary,
                                        ),
                                        SizedBox(width: 3),
                                        Text(
                                          'فاتورة',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  /// تبويب الصيانة القادمة والتذكيرات مع شريط التقدم وزر تسجيل التنفيذ
  Widget _buildUpcomingMaintenanceTab(
    AsyncValue<OilTrackingResult> oilTrackingAsync,
    VehicleModel vehicle,
    AsyncValue<List<MaintenanceRecordModel>> recordsAsync,
  ) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        // 1. بطاقة موعد تغيير الزيت القادم
        oilTrackingAsync.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (err, stack) => const SizedBox(),
          data: (result) {
            final serviceOdoText = result.lastOilChangeOdometerKm != null
                ? '${_formatKm(result.lastOilChangeOdometerKm!)} كم'
                : 'غير مسجل';

            final serviceDateText = result.lastOilChangeDate != null
                ? AppDateFormatter.format(result.lastOilChangeDate!)
                : 'غير مسجل';

            final currentOdoText = result.currentOdometerKm != null
                ? '${_formatKm(result.currentOdometerKm!)} كم'
                : 'غير مسجل';

            final remainingKm = result.status == OilStatus.overdue
                ? 'متجاوز بـ ${_formatKm(result.overdueDistanceKm)} كم'
                : '${_formatKm(result.remainingDistanceKm)} كم متبقية';

            final progress = (result.oilIntervalKm != null && result.oilIntervalKm! > 0)
                ? (result.consumedDistanceKm / result.oilIntervalKm!).clamp(0.0, 1.0)
                : 0.0;

            Color statusColor = AppColors.statusGood;
            if (result.status == OilStatus.overdue || result.status == OilStatus.due) {
              statusColor = AppColors.statusDanger;
            } else if (result.status == OilStatus.nearDue) {
              statusColor = const Color(0xFFF59E0B);
            }

            return Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
        color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadow.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.water_drop_rounded,
                              color: Color(0xFFD97706),
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تغيير زيت المحرك القادم',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'بناءً على دورة الزيت المعتمدة',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          result.statusLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: AppColors.borderLight),
                  const SizedBox(height: 14),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'قراءة وقت الصيانة',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        serviceOdoText,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'تاريخ الصيانة',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        serviceDateText,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'القراءة الحالية',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        currentOdoText,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'المسافة المتبقية',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        remainingKm,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // شريط التقدم البصري لاستهلاك الزيت
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'نسبة استهلاك دورة الزيت',
                            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          ),
                          Text(
                            '${(progress * 100).toInt()}%',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: statusColor.withValues(alpha: 0.15),
                          valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // زر تسجيل التنفيذ
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pushNamed(
                          context,
                          AppRouter.addMaintenance,
                          arguments: {
                            'vehicle': vehicle,
                            'category': 'تغيير زيت المحرك',
                          },
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                      label: const Text(
                        'تسجيل التنفيذ',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),

        // 2. بطاقات الصيانات المجدولة الأخرى (المستندة إلى next_oil_interval_km من سجلات سابقة)
        ..._buildScheduledMaintenanceCards(recordsAsync, vehicle),

        const SizedBox(height: 16),

        // 3. قسم الصيانات الدورية المرتبط فعلياً بسجل الصيانة والعداد وقابل للتخصيص لكل سيارة
        _buildPeriodicMaintenanceSection(vehicle),
      ],
    );
  }

  Widget _buildPeriodicMaintenanceSection(VehicleModel vehicle) {
    final periodicAsync = ref.watch(
      vehiclePeriodicMaintenanceProvider(vehicle.id),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'الصيانات الدورية',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            TextButton.icon(
              onPressed: () => showPeriodicMaintenanceSettingsSheet(
                context,
                vehicle: vehicle,
              ),
              icon: const Icon(Icons.tune_rounded, size: 17),
              label: const Text(
                'إعدادات الصيانة',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        periodicAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('تعذر تحميل بيانات الصيانات الدورية'),
          ),
          data: (evaluations) {
            if (evaluations.isEmpty) {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Text(
                  'لا توجد صيانات دورية مفعلة لهذه السيارة، يمكنك تفعيلها أو إضافة صيانة مخصصة من «إعدادات الصيانة».',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              );
            }

            final dueNow = evaluations
                .where(
                  (e) =>
                      e.status == PeriodicMaintenanceStatus.overdue ||
                      e.status == PeriodicMaintenanceStatus.due,
                )
                .toList();
            final nearDue = evaluations
                .where(
                  (e) =>
                      e.status == PeriodicMaintenanceStatus.urgent ||
                      e.status == PeriodicMaintenanceStatus.warning,
                )
                .toList();
            final others = evaluations
                .where(
                  (e) =>
                      e.status == PeriodicMaintenanceStatus.upcoming ||
                      e.status == PeriodicMaintenanceStatus.good ||
                      e.status == PeriodicMaintenanceStatus.noHistory,
                )
                .toList();

            final visibleOthers = _showAllUpcomingPeriodic
                ? others
                : others.take(3).toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (dueNow.isNotEmpty) ...[
                  _buildPeriodicGroupHeader(
                    'مستحقة الآن (${dueNow.length})',
                    AppColors.statusDanger,
                  ),
                  ...dueNow.map(
                    (e) => PeriodicMaintenanceCard(
                      evaluation: e,
                      vehicle: vehicle,
                    ),
                  ),
                ],
                if (nearDue.isNotEmpty) ...[
                  _buildPeriodicGroupHeader(
                    'اقترب موعدها (${nearDue.length})',
                    AppColors.statusWarning,
                  ),
                  ...nearDue.map(
                    (e) => PeriodicMaintenanceCard(
                      evaluation: e,
                      vehicle: vehicle,
                    ),
                  ),
                ],
                if (others.isNotEmpty) ...[
                  _buildPeriodicGroupHeader(
                    'الصيانات القادمة والمتابعة (${others.length})',
                    AppColors.primary,
                  ),
                  ...visibleOthers.map(
                    (e) => PeriodicMaintenanceCard(
                      evaluation: e,
                      vehicle: vehicle,
                    ),
                  ),
                  if (others.length > 3)
                    Align(
                      alignment: Alignment.center,
                      child: TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _showAllUpcomingPeriodic =
                                !_showAllUpcomingPeriodic;
                          });
                        },
                        icon: Icon(
                          _showAllUpcomingPeriodic
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                        ),
                        label: Text(
                          _showAllUpcomingPeriodic
                              ? 'عرض أقل'
                              : 'عرض المزيد (${others.length - 3})',
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildPeriodicGroupHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8, right: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  /// بناء بطاقات الصيانة المجدولة الإضافية بناءً على next_oil_interval_km
  List<Widget> _buildScheduledMaintenanceCards(
    AsyncValue<List<MaintenanceRecordModel>> recordsAsync,
    VehicleModel vehicle,
  ) {
    return recordsAsync.maybeWhen(
      data: (records) {
        final scheduled = records.where((r) =>
            r.nextOilIntervalKm != null &&
            r.nextOilIntervalKm! > 0 &&
            r.category != 'تغيير زيت المحرك' &&
            r.category != 'oil_change').toList();

        if (scheduled.isEmpty) return [];

        return scheduled.map((record) {
          final categoryColor = _getCategoryColor(record.category);
          final categoryIcon = _getCategoryIcon(record.category);

          return Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
        color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: AppColors.shadow.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: categoryColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(categoryIcon, color: categoryColor, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'صيانة مجدولة: ${record.title}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'الموعد القادم بعد ${record.nextOilIntervalKm} كم من آخر خدمة',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1, color: AppColors.borderLight),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'قراءة وقت الصيانة',
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                    Text(
                      '${_formatKm(record.odometerKm)} كم',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'تاريخ الصيانة',
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                    Text(
                      AppDateFormatter.format(record.serviceDate),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pushNamed(
                        context,
                        AppRouter.addMaintenance,
                        arguments: {
                          'vehicle': vehicle,
                          'category': record.category,
                        },
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: categoryColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                    label: const Text(
                      'تسجيل التنفيذ',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList();
      },
      orElse: () => [],
    );
  }

  String _formatKm(int km) {
    return km.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'oil_change':
      case 'تغيير زيت المحرك':
        return const Color(0xFFD97706);
      case 'brakes':
      case 'صيانة الفرامل':
        return const Color(0xFFDC2626);
      case 'tires':
      case 'تغيير الإطارات':
        return const Color(0xFF4B5563);
      case 'battery':
      case 'صيانة البطارية':
        return const Color(0xFF2563EB);
      default:
        return AppColors.primary;
    }
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'oil_change':
      case 'تغيير زيت المحرك':
        return Icons.water_drop_rounded;
      case 'oil_filter':
      case 'تغيير فلتر الزيت':
        return Icons.filter_alt_rounded;
      case 'air_filter':
      case 'تغيير فلتر الهواء':
      case 'ac_filter':
      case 'تغيير فلتر المكيف':
        return Icons.air_rounded;
      case 'brakes':
      case 'صيانة الفرامل':
        return Icons.disc_full_rounded;
      case 'tires':
      case 'تغيير الإطارات':
        return Icons.trip_origin_rounded;
      case 'battery':
      case 'صيانة البطارية':
        return Icons.battery_charging_full_rounded;
      case 'periodic_service':
      case 'الصيانة الدورية':
        return Icons.build_circle_rounded;
      default:
        return Icons.build_rounded;
    }
  }
}
