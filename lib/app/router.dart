import 'package:flutter/material.dart';

import '../data/models/maintenance_record_model.dart';
import '../data/models/vehicle_model.dart';
import '../features/backup/presentation/screens/backup_screen.dart';
import '../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../features/maintenance/presentation/screens/add_edit_maintenance_screen.dart';
import '../features/maintenance/presentation/screens/maintenance_details_screen.dart';
import '../features/maintenance/presentation/screens/maintenance_list_screen.dart';
import '../features/odometer/presentation/screens/odometer_update_screen.dart';
import '../features/oil_tracking/presentation/screens/oil_tracking_screen.dart';
import '../features/onboarding/presentation/screens/app_intro_screen.dart';
import '../features/onboarding/presentation/screens/onboarding_screen.dart';
import '../features/reports/presentation/screens/reports_screen.dart';
import '../features/settings/presentation/screens/profile_edit_screen.dart';
import '../features/settings/presentation/screens/settings_screen.dart';
import '../features/vehicles/presentation/screens/add_edit_vehicle_screen.dart';
import '../features/vehicles/presentation/screens/vehicle_details_screen.dart';
import '../features/vehicles/presentation/screens/vehicles_list_screen.dart';

import 'package:my_cars/features/onboarding/presentation/screens/welcome_screen.dart';

import '../features/documents/presentation/screens/documents_wallet_screen.dart';
import '../features/notifications/presentation/screens/notifications_screen.dart';
import 'app_startup_screen.dart';

/// مدير وموجّه المسارات والتنقل في تطبيق My Cars
class AppRouter {
  AppRouter._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  // المسارات الأساسية
  static const String initial = '/';
  static const String appIntro = '/app-intro';
  static const String welcome = '/welcome';
  static const String onboarding = '/onboarding';
  static const String dashboard = '/dashboard';

  // مسارات إدارة السيارات
  static const String vehiclesList = '/vehicles';
  static const String addVehicle = '/add-vehicle';
  static const String vehicleDetails = '/vehicle-details';

  // مسارات العداد ومتابعة الزيت
  static const String odometerUpdate = '/odometer-update';
  static const String oilTracking = '/oil-tracking';

  // مسارات سجل الصيانة
  static const String maintenanceList = '/maintenance';
  static const String addMaintenance = '/add-maintenance';
  static const String maintenanceDetails = '/maintenance-details';

  // مسارات التقارير والإعدادات والنسخ الاحتياطي والملف الشخصي
  static const String reports = '/reports';
  static const String backup = '/backup';
  static const String settings = '/settings';
  static const String profileEdit = '/profile-edit';
  static const String documentsWallet = '/documents-wallet';
  static const String notifications = '/notifications';

  /// توليد المسارات والانتقالات السلسة
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case initial:
        return MaterialPageRoute(
          builder: (_) => const AppStartupScreen(),
          settings: settings,
        );

      case appIntro:
        return MaterialPageRoute(
          builder: (_) => const AppIntroScreen(),
          settings: settings,
        );

      case welcome:
        return MaterialPageRoute(
          builder: (_) => const WelcomeScreen(),
          settings: settings,
        );

      case onboarding:
        return MaterialPageRoute(
          builder: (_) => const OnboardingScreen(),
          settings: settings,
        );

      case dashboard:
        return MaterialPageRoute(
          builder: (_) => const DashboardScreen(),
          settings: settings,
        );

      case vehiclesList:
        return MaterialPageRoute(
          builder: (_) => const VehiclesListScreen(),
          settings: settings,
        );

      case addVehicle:
        final vehicleToEdit = settings.arguments as VehicleModel?;
        return MaterialPageRoute(
          builder: (_) => AddEditVehicleScreen(vehicleToEdit: vehicleToEdit),
          settings: settings,
        );

      case vehicleDetails:
        final vehicle = settings.arguments as VehicleModel;
        return MaterialPageRoute(
          builder: (_) => VehicleDetailsScreen(vehicle: vehicle),
          settings: settings,
        );

      case odometerUpdate:
        final vehicle = settings.arguments as VehicleModel?;
        return MaterialPageRoute(
          builder: (_) => OdometerUpdateScreen(vehicle: vehicle),
          settings: settings,
        );

      case oilTracking:
        final vehicle = settings.arguments as VehicleModel?;
        return MaterialPageRoute(
          builder: (_) => OilTrackingScreen(vehicle: vehicle),
          settings: settings,
        );

      case maintenanceList:
        final vehicle = settings.arguments as VehicleModel?;
        return MaterialPageRoute(
          builder: (_) => MaintenanceListScreen(vehicle: vehicle),
          settings: settings,
        );

      case addMaintenance:
        final args = settings.arguments;
        VehicleModel? veh;
        MaintenanceRecordModel? record;
        String? category;
        String? periodicTypeCode;
        String? suggestedTitle;
        if (args is VehicleModel) {
          veh = args;
        } else if (args is MaintenanceRecordModel) {
          record = args;
        } else if (args is Map) {
          if (args['vehicle'] is VehicleModel) {
            veh = args['vehicle'] as VehicleModel;
          }
          if (args['record'] is MaintenanceRecordModel) {
            record = args['record'] as MaintenanceRecordModel;
          } else if (args['recordToEdit'] is MaintenanceRecordModel) {
            record = args['recordToEdit'] as MaintenanceRecordModel;
          }
          if (args['category'] is String) {
            category = args['category'] as String;
          }
          if (args['periodicTypeCode'] is String) {
            periodicTypeCode = args['periodicTypeCode'] as String;
          }
          if (args['title'] is String) {
            suggestedTitle = args['title'] as String;
          }
        }
        return MaterialPageRoute(
          builder: (_) => AddEditMaintenanceScreen(
            vehicle: veh,
            recordToEdit: record,
            initialCategory: category,
            initialPeriodicTypeCode: periodicTypeCode,
            initialTitle: suggestedTitle,
          ),
          settings: settings,
        );

      case maintenanceDetails:
        final record = settings.arguments as MaintenanceRecordModel;
        return MaterialPageRoute(
          builder: (_) => MaintenanceDetailsScreen(record: record),
          settings: settings,
        );

      case reports:
        return MaterialPageRoute(
          builder: (_) => const ReportsScreen(),
          settings: settings,
        );

      case backup:
        return MaterialPageRoute(
          builder: (_) => const BackupScreen(),
          settings: settings,
        );

      case AppRouter.settings:
        return MaterialPageRoute(
          builder: (_) => const SettingsScreen(),
          settings: settings,
        );

      case profileEdit:
        return MaterialPageRoute(
          builder: (_) => const ProfileEditScreen(),
          settings: settings,
        );

      case documentsWallet:
        return MaterialPageRoute(
          builder: (_) => const DocumentsWalletScreen(),
          settings: settings,
        );

      case notifications:
        return MaterialPageRoute(
          builder: (_) => const NotificationsScreen(),
          settings: settings,
        );

      default:
        return MaterialPageRoute(
          builder: (_) => const AppStartupScreen(),
          settings: settings,
        );
    }
  }
}
