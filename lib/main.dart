import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';

import 'core/services/notification_service.dart';
import 'core/utils/image_path_helper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ImagePathHelper.init();
  await NotificationService.init();
  runApp(const ProviderScope(child: MyCarsApp()));
}
