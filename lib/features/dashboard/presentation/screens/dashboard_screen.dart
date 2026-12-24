import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_cars/app/router.dart';
import 'package:my_cars/app/theme/app_colors.dart';
import 'package:my_cars/core/utils/date_formatter.dart';
import 'package:my_cars/core/utils/image_path_helper.dart';
import 'package:my_cars/data/models/maintenance_record_model.dart';
import 'package:my_cars/domain/services/oil_tracking_service.dart';
import 'package:my_cars/features/onboarding/presentation/controllers/user_controller.dart';
import 'package:my_cars/features/vehicles/presentation/controllers/vehicle_controller.dart';
import 'package:my_cars/features/odometer/presentation/controllers/odometer_controller.dart';
import 'package:my_cars/features/maintenance/presentation/controllers/maintenance_controller.dart';
import 'package:my_cars/core/constants/manufacturer_constants.dart';
import 'package:my_cars/features/settings/presentation/controllers/currency_controller.dart';
import 'package:my_cars/features/documents/presentation/controllers/documents_controller.dart';
import 'package:my_cars/features/notifications/presentation/controllers/notifications_controller.dart';
import 'package:my_cars/features/notifications/presentation/widgets/notification_permission_prompt.dart';
import 'package:my_cars/core/services/feature_discovery_badges.dart';
import 'package:my_cars/core/services/notification_service.dart';
import 'package:my_cars/shared/widgets/app_top_feedback.dart';

import '../controllers/bottom_nav_controller.dart';
import '../widgets/whats_new_dialog.dart';
import '../../../../shared/widgets/app_bottom_nav_bar.dart';
import '../../../../shared/widgets/app_drawer.dart';

import '../../../vehicles/presentation/screens/vehicles_list_screen.dart';
import '../../../maintenance/presentation/screens/maintenance_list_screen.dart';
import '../../../reports/presentation/screens/reports_screen.dart';
import '../../../settings/presentation/screens/settings_screen.dart';

/// لوحة التحكم الرئيسية (SCR-02 - Dashboard)
/// مطابقة للتصميم مع دعم كامل للاتجاه العربي RTL وربط السيارة النشطة والقائمة الجانبية
/// تحديد ما إذا كان الوقت الحالي صباحياً (من 06:00 إلى 16:59)
bool isMorningGreeting(DateTime now) => now.hour >= 6 && now.hour < 17;

/// توليد التحية التفاعلية حسب الوقت المحلي للجهاز
/// - من 06:00 إلى 16:59: صباح الخير
/// - من 17:00 إلى 05:59: مساء الخير
String buildTimeGreeting(DateTime now, {String? userName}) {
  final isMorning = isMorningGreeting(now);
  final base = isMorning ? 'صباح الخير' : 'مساء الخير';
  final hasName = userName != null && userName.trim().isNotEmpty;
  return hasName ? '$base،' : base;
}

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with WidgetsBindingObserver {
  // مفتاح التحكم لفتح القائمة الجانبية (Drawer)
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  Timer? _greetingTimer;
  String _currentGreetingPeriod = '';
  bool _checkedNotificationPrompt = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentGreetingPeriod = _periodKey(DateTime.now());
    _greetingTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _refreshGreetingIfNeeded();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runStartupPrompts();
    });
  }

  Future<void> _runStartupPrompts() async {
    await _checkNotificationPermissionOnboarding();
    if (!mounted) return;
    await _checkWhatsNewDialog();
  }

  Future<void> _checkWhatsNewDialog() async {
    try {
      final shouldShow = await WhatsNewCoordinator.shouldShow();
      if (!shouldShow || !mounted) return;
      await showWhatsNewDialog(context);
      if (!mounted) return;
      await ref
          .read(featureBadgesProvider.notifier)
          .activateForCurrentRelease();
    } catch (_) {}
  }

  Future<void> _checkNotificationPermissionOnboarding() async {
    if (_checkedNotificationPrompt || !mounted) return;
    _checkedNotificationPrompt = true;
    try {
      final service = ref.read(notificationServiceProvider);
      final shouldShow =
          await NotificationPermissionCoordinator.shouldShowPrompt(
            notificationService: service,
          );
      if (!shouldShow || !mounted) return;

      final granted =
          await NotificationPermissionCoordinator.requestSystemPermission(
            notificationService: service,
          );
      if (!mounted) return;
      if (granted) {
        await ref
            .read(notificationPreferencesProvider.notifier)
            .refreshEnabledOilReminders();
        if (!mounted) return;
        AppTopFeedback.showSuccess(context, 'تم تفعيل الإشعارات بنجاح');
      } else {
        AppTopFeedback.showInfo(
          context,
          'يمكنك تفعيل الإشعارات لاحقاً من الإعدادات',
        );
      }
    } catch (_) {
      // تجاهل أي استثناء في التخزين المؤقت دون تعطيل الشاشة الرئيسية
    }
  }

  @override
  void dispose() {
    _greetingTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshGreetingIfNeeded();
    }
  }

  String _periodKey(DateTime now) =>
      isMorningGreeting(now) ? 'morning' : 'evening';

  void _refreshGreetingIfNeeded() {
    final nextPeriod = _periodKey(DateTime.now());
    if (nextPeriod != _currentGreetingPeriod && mounted) {
      setState(() {
        _currentGreetingPeriod = nextPeriod;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final userProfileAsync = ref.watch(userProfileNotifierProvider);
    final userProfile = userProfileAsync.value;
    final String userName = userProfile?.displayName ?? 'المستخدم';
    final String? profileImagePath = userProfile?.profileImagePath;

    final activeVehicle = ref.watch(activeVehicleProvider);
    final currencySymbol = ref.watch(currencySymbolProvider);
    final vehiclesAsync = ref.watch(vehiclesNotifierProvider);
    final vehiclesCount = vehiclesAsync.maybeWhen(
      data: (list) => list.length.toString(),
      orElse: () => '2',
    );

    final documentsAsync = ref.watch(documentsProvider);
    final documentsCount = documentsAsync.maybeWhen(
      data: (list) {
        if (activeVehicle != null) {
          final count = list
              .where(
                (d) => d.vehicleId == null || d.vehicleId == activeVehicle.id,
              )
              .length;
          return count.toString();
        }
        return list.length.toString();
      },
      orElse: () => '0',
    );

    final oilTrackingAsync = ref.watch(activeVehicleOilTrackingProvider);
    final latestOdoAsync = activeVehicle != null
        ? ref.watch(latestOdometerReadingProvider(activeVehicle.id))
        : null;
    final latestMaintenanceAsync = ref.watch(
      activeVehicleLatestMaintenanceProvider,
    );

    // مراقبة التبويب النشط مباشرة من bottomNavIndexProvider لضمان التزامن الكامل
    final currentIndex = ref.watch(bottomNavIndexProvider);

    return PopScope(
      canPop: currentIndex == 2,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (currentIndex != 2) {
          ref.read(bottomNavIndexProvider.notifier).resetToHome();
        }
      },
      child: Scaffold(
        key: _scaffoldKey, // ربط المفتاح بـ Scaffold للتحكم بالقائمة
        backgroundColor: AppColors.scaffoldBackground,
        drawer: const AppDrawer(), // القائمة الجانبية الموحدة
        body: IndexedStack(
          index: currentIndex,
          children: [
            // Index 0: السيارات
            const VehiclesListScreen(),

            // Index 1: الصيانة
            MaintenanceListScreen(vehicle: activeVehicle),

            // Index 2: الرئيسية (لوحة التحكم)
            _buildHomeDashboardBody(
              context,
              userName,
              profileImagePath,
              activeVehicle,
              vehiclesCount,
              documentsCount,
              oilTrackingAsync,
              latestOdoAsync,
              latestMaintenanceAsync,
              currencySymbol,
            ),

            // Index 3: التقارير
            const ReportsScreen(),

            // Index 4: المزيد
            const SettingsScreen(),
          ],
        ),
        bottomNavigationBar: AppBottomNavBar(
          currentIndex: currentIndex,
          onTap: (index) {
            ref.read(bottomNavIndexProvider.notifier).setIndex(index);
          },
        ),
      ),
    );
  }

  /// محتوى شاشة الرئيسية (لوحة التحكم - Dashboard Home Body)
  Widget _buildHomeDashboardBody(
    BuildContext context,
    String userName,
    String? profileImagePath,
    dynamic activeVehicle,
    String vehiclesCount,
    String documentsCount,
    dynamic oilTrackingAsync,
    dynamic latestOdoAsync,
    dynamic latestMaintenanceAsync,
    String currencySymbol,
  ) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. الترويسة العلوية المتداخلة مع بطاقة السيارة
            _buildOverlappingHeader(
              context,
              userName,
              profileImagePath,
              activeVehicle,
            ),

            const SizedBox(height: 8), // مساحة تعويضية للبطاقة المتداخلة

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 2. شبكة بطاقات الإحصاءات السريعة (2x2 Grid)
                  _buildStatsGrid(
                    activeVehicle: activeVehicle,
                    vehiclesCount: vehiclesCount,
                    documentsCount: documentsCount,
                    oilTrackingAsync: oilTrackingAsync,
                    latestOdoAsync: latestOdoAsync,
                  ),

                  const SizedBox(height: 20),

                  // 3. قسم آخر الصيانات (Recent Maintenance)
                  _buildRecentMaintenanceSection(
                    latestMaintenanceAsync,
                    activeVehicle,
                    currencySymbol,
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// الترويسة العلوية المنحنية المتداخلة مع بطاقة السيارة النشطة
  Widget _buildOverlappingHeader(
    BuildContext context,
    String userName,
    String? profileImagePath,
    dynamic activeVehicle,
  ) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.bottomCenter,
      children: [
        // الخلفية الكحلية المنحنية
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 44),
          padding: EdgeInsets.only(
            top: topPadding + 10,
            bottom: 64,
            left: 16,
            right: 16,
          ),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF071B36), Color(0xFF0B2548), Color(0xFF0E2E55)],
            ),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(30),
              bottomRight: Radius.circular(30),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // الصف الأول: شعار التطبيق في أقصى اليسار، وأزرار القائمة والإشعارات في اليمين
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // من اليمين (RTL): زر القائمة وزر الإشعارات
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // زر القائمة لفتح الـ Drawer
                      IconButton(
                        icon: const Icon(
                          Icons.menu_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'القائمة الرئيسية',
                        onPressed: () {
                          // فتح القائمة الجانبية بدلًا من الانتقال المباشر
                          _scaffoldKey.currentState?.openDrawer();
                        },
                      ),
                      const SizedBox(width: 14),

                      // زر الإشعارات (مرتبط بمركز الإشعارات وعدد غير المقروءة الفعلي)
                      Consumer(
                        builder: (ctx, ref, _) {
                          final unreadCount = ref
                                  .watch(unreadNotificationsCountProvider)
                                  .value ??
                              0;
                          return IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            tooltip: 'مركز الإشعارات',
                            onPressed: () {
                              Navigator.pushNamed(
                                context,
                                AppRouter.notifications,
                              );
                            },
                            icon: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Icon(
                                  unreadCount > 0
                                      ? Icons.notifications_active_rounded
                                      : Icons.notifications_none_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                                if (unreadCount > 0)
                                  Positioned(
                                    top: -2,
                                    right: -2,
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      constraints: const BoxConstraints(
                                        minWidth: 16,
                                        minHeight: 16,
                                      ),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFEF4444),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        unreadCount > 9 ? '9+' : '$unreadCount',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),

                  // في أقصى اليسار: شعار My Cars
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              'images/icon1.png',
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'My Cars',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // الصف الثاني: صورة المستخدم والتحية واسمه
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        Navigator.pushNamed(context, AppRouter.profileEdit);
                      },
                      child: Container(
                        width: 48,
                        height: 48,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF38BDF8),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF38BDF8)
                                  .withValues(alpha: 0.45),
                              blurRadius: 10,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: () {
                            final resolved = ImagePathHelper.resolveSync(
                              profileImagePath,
                            );
                            if (resolved != null &&
                                File(resolved).existsSync()) {
                              return Image.file(
                                File(resolved),
                                width: 44,
                                height: 44,
                                fit: BoxFit.cover,
                              );
                            }
                            return Container(
                              decoration: const BoxDecoration(
                                color: Color(0xFF1E88E5),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.person_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            );
                          }(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Builder(
                            builder: (_) {
                              final now = DateTime.now();
                              final isMorning = isMorningGreeting(now);
                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    buildTimeGreeting(now, userName: userName),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFFCBD5E1),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Icon(
                                    isMorning
                                        ? Icons.wb_sunny_rounded
                                        : Icons.nightlight_round,
                                    size: isMorning ? 15 : 14,
                                    color: isMorning
                                        ? const Color(0xFFFBBF24)
                                        : const Color(0xFF93C5FD),
                                  ),
                                ],
                              );
                            },
                          ),
                          if (userName.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              userName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 15),
            ],
          ),
        ),

        // بطاقة السيارة النشطة المتداخلة مع الهيدر
        Positioned(
          bottom: 0,

          left: 22,
          right: 22,
          child: _buildActiveCarCard(activeVehicle),
        ),
      ],
    );
  }

  Widget _buildActiveCarCard(dynamic activeVehicle) {
    final vehicleName = activeVehicle?.nickname ?? 'تويوتا كامري 2020';
    final manufacturerLogo = ManufacturerConstants.getLogoForManufacturer(
      activeVehicle?.manufacturer,
    );
    final String? imagePath = activeVehicle?.imagePath;
    final String? resolvedCarImagePath = ImagePathHelper.resolveSync(imagePath);
    final bool hasCustomCarImage =
        resolvedCarImagePath != null && File(resolvedCarImagePath).existsSync();

    return InkWell(
      onTap: () {
        ref.read(bottomNavIndexProvider.notifier).setIndex(0);
      },
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFE2EAF2),
              Color.fromARGB(255, 172, 199, 231),
              Colors.white,
            ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.14),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 1. في الأعلى: نص "السيارة الحالية" وبجانبه أيقونة السهم المنسدل
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Text(
                              'السيارة الحالية',
                              style: TextStyle(
                                fontSize: 15,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: const Color(0xFF64748B)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: Color(0xFF475569),
                                size: 16,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 6),

                        // 2. في الأسفل: شعار الشركة المصنعة بحجم بارز وبجانبه اسم السيارة
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (manufacturerLogo != null) ...[
                              SizedBox(
                                width: 50,
                                height: 42,
                                child: Image.asset(
                                  manufacturerLogo,
                                  fit: BoxFit.contain,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  vehicleName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: hasCustomCarImage
                  ? Image.file(
                      File(resolvedCarImagePath),
                      key: ValueKey(resolvedCarImagePath),
                      height: 75,
                      width: 110,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          _buildFallbackCarImage(),
                    )
                  : _buildFallbackCarImage(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFallbackCarImage() {
    return Image.asset(
      'images/active_car.jpg',
      height: 60,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => Container(
        width: 70,
        height: 55,
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(
          Icons.directions_car_filled_rounded,
          color: AppColors.primary,
          size: 32,
        ),
      ),
    );
  }

  Widget _buildStatsGrid({
    required dynamic activeVehicle,
    String vehiclesCount = '2',
    String documentsCount = '0',
    required AsyncValue<OilTrackingResult> oilTrackingAsync,
    required AsyncValue<dynamic>? latestOdoAsync,
  }) {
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

    final odoDisplay =
        latestOdoAsync?.maybeWhen(
          data: (reading) => reading != null
              ? reading.readingKm.toString().replaceAllMapped(
                  RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                  (m) => '${m[1]},',
                )
              : '48,750',
          orElse: () => '48,750',
        ) ??
        '48,750';

    final upcomingKm = oilTrackingAsync.maybeWhen(
      data: (res) => res.status == OilStatus.insufficientData
          ? '2,250 كم'
          : (res.status == OilStatus.overdue
                ? 'متجاوز بـ ${res.overdueDistanceKm} كم'
                : '${res.remainingDistanceKm} كم'),
      orElse: () => '2,250 كم',
    );

    final screenWidth = MediaQuery.of(context).size.width;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final double cardAspectRatio = screenWidth < 360 || textScale > 1.15
        ? 0.98
        : (screenWidth < 400 ? 1.05 : 1.12);

    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: cardAspectRatio,
      children: [
        InkWell(
          onTap: () {
            Navigator.pushNamed(
              context,
              AppRouter.oilTracking,
              arguments: activeVehicle,
            );
          },
          borderRadius: BorderRadius.circular(16),
          child: _buildStatCard(
            title: 'مستوى الزيت',
            customContent: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: (oilPercentage / 100.0).clamp(0.0, 1.0),
                            strokeWidth: 5.5,
                            strokeCap: StrokeCap.round,
                            backgroundColor: const Color(0xFFE2E8F0),
                            valueColor: AlwaysStoppedAnimation<Color>(oilColor),
                          ),
                          Text(
                            '$oilPercentage%',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'من الحد الأقصى',
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
        InkWell(
          onTap: () {
            Navigator.pushNamed(
              context,
              AppRouter.odometerUpdate,
              arguments: activeVehicle,
            );
          },
          borderRadius: BorderRadius.circular(16),
          child: _buildStatCard(
            title: 'الممشى /انقر لتحديث ',
            value: odoDisplay,
            unit: 'كم',
            icon: Icons.speed_rounded,
            iconColor: const Color(0xFF00897B),
          ),
        ),
        FeatureNewHighlight(
          active: ref
              .watch(featureBadgesProvider)
              .containsKey(FeatureBadgeKey.dashboardUpcomingMaintenance),
          borderRadius: BorderRadius.circular(16),
          badgeOutsideTop: false,
          child: InkWell(
            onTap: () {
              ref
                  .read(featureBadgesProvider.notifier)
                  .dismiss(FeatureBadgeKey.dashboardUpcomingMaintenance);
              ref.read(maintenanceTabIndexProvider.notifier).setTab(1);
              ref.read(bottomNavIndexProvider.notifier).setIndex(1);
            },
            borderRadius: BorderRadius.circular(16),
            child: _buildStatCard(
              title: 'الصيانة القادمة',
              value: upcomingKm,
              icon: Icons.build_rounded,
              iconColor: AppColors.primary,
            ),
          ),
        ),
        InkWell(
          onTap: () {
            Navigator.pushNamed(context, AppRouter.documentsWallet);
          },
          borderRadius: BorderRadius.circular(16),
          child: _buildStatCard(
            title: 'محفظة الوثائق',
            value: documentsCount,
            unit: 'وثائق',
            icon: Icons.folder_shared_rounded,
            iconColor: const Color(0xFF1565C0),
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required String title,
    String? value,
    String? unit,
    IconData? icon,
    Color? iconColor,
    Widget? customContent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 4),
          if (customContent != null)
            Flexible(child: customContent)
          else ...[
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      value ?? '',
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (unit != null) ...[
                      const SizedBox(width: 4),
                      Text(
                        unit,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (icon != null) ...[
              const SizedBox(height: 4),
              Flexible(
                child: Icon(icon, color: iconColor ?? AppColors.primary, size: 22),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildRecentMaintenanceSection(
    AsyncValue<MaintenanceRecordModel?> latestMaintenanceAsync,
    dynamic activeVehicle,
    String currencySymbol,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white70,
        borderRadius: BorderRadius.circular(18),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'آخر الصيانات',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              InkWell(
                onTap: () {
                  ref.read(maintenanceTabIndexProvider.notifier).setTab(0);
                  ref.read(bottomNavIndexProvider.notifier).setIndex(1);
                },
                child: const Text(
                  'عرض الكل',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.borderLight),
          const SizedBox(height: 12),

          latestMaintenanceAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(12.0),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (err, stack) => const Text('تعذر تحميل بيانات الصيانة'),
            data: (record) {
              if (record == null) {
                return InkWell(
                  onTap: () {
                    Navigator.pushNamed(
                      context,
                      AppRouter.addMaintenance,
                      arguments: activeVehicle,
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.add_circle_outline_rounded,
                            color: AppColors.primary,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'لا توجد صيانات مسجلة بعد',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'انقر لإضافة أول عملية صيانة لسيارتك',
                                style: TextStyle(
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
                );
              }

              final isOil =
                  record.category == 'oil_change' ||
                  record.category == 'تغيير زيت المحرك' ||
                  record.title.contains('زيت');

              final iconColor = isOil
                  ? const Color(0xFFD97706)
                  : AppColors.primary;
              final iconBg = isOil
                  ? const Color(0xFFFFFBEB)
                  : AppColors.primaryLight;
              final iconBorder = isOil
                  ? const Color(0xFFFDE68A)
                  : AppColors.primaryLight;
              final iconData = isOil
                  ? Icons.water_drop_rounded
                  : Icons.build_rounded;

              final costFormatted = (record.totalCostMinor / 100.0)
                  .toStringAsFixed(0)
                  .replaceAllMapped(
                    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
                    (m) => '${m[1]},',
                  );

              return InkWell(
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    AppRouter.maintenanceList,
                    arguments: activeVehicle,
                  );
                },
                borderRadius: BorderRadius.circular(12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: iconBorder),
                      ),
                      child: Icon(iconData, color: iconColor, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record.title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppDateFormatter.format(record.serviceDate),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$costFormatted $currencySymbol',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
