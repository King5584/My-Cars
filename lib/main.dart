import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app/app.dart';
import 'core/services/notification_service.dart';
import 'core/utils/image_path_helper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // تهيئة قاعدة البيانات لتعمل بشكل صحيح على أنظمة ويندوز وسطح المكتب
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  await ImagePathHelper.init();
  await NotificationService.init();
  runApp(const ProviderScope(child: MyCarsApp()));
}
