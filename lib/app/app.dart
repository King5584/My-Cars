import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database/app_database.dart';
import '../data/repositories/backup_repository.dart';
import 'router.dart';
import 'theme/app_theme.dart';

/// التطبيق الرئيسي My Cars مع ضبط الاتجاه العربي RTL ومراقبة دورة حياة التطبيق للنسخ التلقائي
class MyCarsApp extends ConsumerStatefulWidget {
  const MyCarsApp({super.key});

  @override
  ConsumerState<MyCarsApp> createState() => _MyCarsAppState();
}

class _MyCarsAppState extends ConsumerState<MyCarsApp>
    with WidgetsBindingObserver {
  static const String _lastAutoBackupKey = 'last_auto_backup_date';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // مراقبة حالات مغادرة أو تجميد التطبيق لتنفيذ النسخ الاحتياطي التلقائي
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _checkAndPerformAutoBackup();
    }
  }

  /// التحقق من مرور 24 ساعة أو بدء يوم جديد، واستدعاء النسخ التلقائي بصمت
  Future<void> _checkAndPerformAutoBackup() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastBackupStr = prefs.getString(_lastAutoBackupKey);
      final now = DateTime.now();

      bool shouldBackup = false;
      if (lastBackupStr == null) {
        shouldBackup = true;
      } else {
        final lastBackup = DateTime.tryParse(lastBackupStr);
        if (lastBackup == null) {
          shouldBackup = true;
        } else {
          final isDifferentDay =
              now.year != lastBackup.year ||
              now.month != lastBackup.month ||
              now.day != lastBackup.day;
          final is24HoursPassed = now.difference(lastBackup).inHours >= 24;

          if (isDifferentDay || is24HoursPassed) {
            shouldBackup = true;
          }
        }
      }

      if (shouldBackup) {
        // تفريغ كافة معاملات الـ WAL إلى القرص قبل بدء الضغط لضمان سلامة النسخة التلقائية
        await AppDatabase.instance.checkpoint();

        final backupRepo = ref.read(backupRepositoryProvider);
        final file = await backupRepo.createAutoBackup();
        if (file != null) {
          await prefs.setString(_lastAutoBackupKey, now.toIso8601String());
        }
      }
    } catch (_) {
      // تنفيذ صامت لحماية سلاسة التطبيق دون إزعاج المستخدم
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My Cars - إدارة وصيانة السيارات',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,

      // التوجيه الإجباري للواجهة باللغة العربية (RTL)
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      // مسار البداية وموجه التنقل
      initialRoute: AppRouter.initial,
      onGenerateRoute: AppRouter.onGenerateRoute,
    );
  }
}

/// توافقية عكسية مع الاسم البرمجي السابق
typedef CarCareApp = MyCarsApp;
