import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/services/notification_service.dart';

/// منسق طلب صلاحية الإشعارات الافتراضية من النظام (Android / iOS) عند بداية الاستخدام
class NotificationPermissionCoordinator {
  static const String keyOnboardingSeen = 'notification_onboarding_seen';
  static const String keyPermissionRequested =
      'notification_permission_requested';

  /// يحدد ما إذا كان يجب طلب صلاحية النظام:
  /// - لا يُطلب إذا كانت الصلاحية ممنوحة بالفعل على النظام.
  /// - لا يُطلب إذا سبق الطلب من المستخدم.
  static Future<bool> shouldShowPrompt({
    required NotificationService notificationService,
    SharedPreferences? prefs,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    final systemEnabled =
        await notificationService.areSystemNotificationsEnabled();
    if (systemEnabled) {
      if (sp.getBool(keyOnboardingSeen) != true) {
        await sp.setBool(keyOnboardingSeen, true);
      }
      return false;
    }
    return sp.getBool(keyOnboardingSeen) != true;
  }

  /// تنفيذ طلب صلاحية النظام الافتراضية مباشرة وحفظ حالة التفاعل
  static Future<bool> requestSystemPermission({
    required NotificationService notificationService,
    SharedPreferences? prefs,
  }) async {
    final sp = prefs ?? await SharedPreferences.getInstance();
    await sp.setBool(keyOnboardingSeen, true);
    await sp.setBool(keyPermissionRequested, true);
    return notificationService.requestPermissions();
  }
}
