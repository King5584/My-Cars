import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'app_database.dart';

/// موفر كائن مدير قاعدة البيانات عبر Riverpod
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase.instance;
});

/// موفر كائن الـ Database المهيأ للعمليات المباشرة
final databaseProvider = FutureProvider<Database>((ref) async {
  return ref.watch(appDatabaseProvider).database;
});
