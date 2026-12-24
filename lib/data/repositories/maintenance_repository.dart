import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/constants/database_constants.dart';
import '../../core/services/backup_metadata_store.dart';
import '../../core/constants/maintenance_categories.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/maintenance_image_model.dart';
import '../models/maintenance_item_model.dart';
import '../models/maintenance_record_model.dart';
import '../models/odometer_reading_model.dart';

/// موفر مستودع سجلات الصيانة
final maintenanceRepositoryProvider = Provider<MaintenanceRepository>((ref) {
  return MaintenanceRepository(ref.watch(appDatabaseProvider));
});

/// مستودع إدارة سجلات الصيانة والأعمال الفرعية وصور الفواتير والتكاليف
class MaintenanceRepository {
  final AppDatabase _appDatabase;

  MaintenanceRepository(this._appDatabase);

  /// جلب الأعمال الفرعية لمجموعة من السجلات باستعلام واحد (تجنب N+1)
  Future<Map<String, List<MaintenanceItemModel>>> _fetchItemsForRecordIds(
    DatabaseExecutor db,
    List<String> recordIds,
  ) async {
    if (recordIds.isEmpty) return {};

    final placeholders = List.filled(recordIds.length, '?').join(',');
    final rows = await db.query(
      DatabaseConstants.tableMaintenanceItems,
      where: '${DatabaseConstants.colMaintItemRecordId} IN ($placeholders)',
      whereArgs: recordIds,
      orderBy:
          '${DatabaseConstants.colMaintItemSortOrder} ASC, ${DatabaseConstants.colMaintItemCreatedAt} ASC',
    );

    final Map<String, List<MaintenanceItemModel>> grouped = {};
    for (final row in rows) {
      final item = MaintenanceItemModel.fromMap(row);
      grouped.putIfAbsent(item.maintenanceRecordId, () => []).add(item);
    }
    return grouped;
  }

  /// جلب صور الفواتير لمجموعة من السجلات باستعلام واحد (تجنب N+1)
  Future<Map<String, List<MaintenanceImageModel>>> _fetchImagesForRecordIds(
    DatabaseExecutor db,
    List<String> recordIds,
  ) async {
    if (recordIds.isEmpty) return {};

    final placeholders = List.filled(recordIds.length, '?').join(',');
    final rows = await db.query(
      DatabaseConstants.tableMaintenanceImages,
      where: '${DatabaseConstants.colMaintImageRecordId} IN ($placeholders)',
      whereArgs: recordIds,
      orderBy:
          '${DatabaseConstants.colMaintImageSortOrder} ASC, ${DatabaseConstants.colMaintImageCreatedAt} ASC',
    );

    final Map<String, List<MaintenanceImageModel>> grouped = {};
    for (final row in rows) {
      final img = MaintenanceImageModel.fromMap(row);
      grouped.putIfAbsent(img.maintenanceRecordId, () => []).add(img);
    }
    return grouped;
  }

  /// إرفاق الأعمال الفرعية وصور الفواتير بقائمة سجلات الصيانة
  Future<List<MaintenanceRecordModel>> _attachRelations(
    DatabaseExecutor db,
    List<Map<String, dynamic>> recordRows,
  ) async {
    if (recordRows.isEmpty) return [];

    final records = recordRows.map(MaintenanceRecordModel.fromMap).toList();
    final ids = records.map((r) => r.id).toList();
    final itemsByRecord = await _fetchItemsForRecordIds(db, ids);
    final imagesByRecord = await _fetchImagesForRecordIds(db, ids);

    return records
        .map(
          (r) => r.copyWith(
            items: itemsByRecord[r.id] ?? const [],
            images: imagesByRecord[r.id] ?? const [],
          ),
        )
        .toList();
  }

  /// جلب جميع سجلات الصيانة (الزيارات) لسيارة معينة مرتبة من الأحدث إلى الأقدم مع أعمالها وصورها
  Future<List<MaintenanceRecordModel>> getMaintenanceRecords(
    String vehicleId,
  ) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableMaintenanceRecords,
      where: '${DatabaseConstants.colMaintenanceVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy:
          '${DatabaseConstants.colMaintenanceServiceDate} DESC, ${DatabaseConstants.colMaintenanceCreatedAt} DESC',
    );
    return _attachRelations(db, results);
  }

  /// جلب جميع أعمال الصيانة الفرعية لسجل محدد
  Future<List<MaintenanceItemModel>> getMaintenanceItemsForRecord(
    String recordId,
  ) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableMaintenanceItems,
      where: '${DatabaseConstants.colMaintItemRecordId} = ?',
      whereArgs: [recordId],
      orderBy:
          '${DatabaseConstants.colMaintItemSortOrder} ASC, ${DatabaseConstants.colMaintItemCreatedAt} ASC',
    );
    return rows.map(MaintenanceItemModel.fromMap).toList();
  }

  /// جلب جميع صور الفاتورة المرفقة لسجل محدد
  Future<List<MaintenanceImageModel>> getMaintenanceImagesForRecord(
    String recordId,
  ) async {
    final db = await _appDatabase.database;
    final rows = await db.query(
      DatabaseConstants.tableMaintenanceImages,
      where: '${DatabaseConstants.colMaintImageRecordId} = ?',
      whereArgs: [recordId],
      orderBy:
          '${DatabaseConstants.colMaintImageSortOrder} ASC, ${DatabaseConstants.colMaintImageCreatedAt} ASC',
    );
    return rows.map(MaintenanceImageModel.fromMap).toList();
  }

  /// جلب أحدث سجل صيانة مسجل للسيارة مع أعماله وصوره
  Future<MaintenanceRecordModel?> getLatestMaintenanceRecord(
    String vehicleId,
  ) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableMaintenanceRecords,
      where: '${DatabaseConstants.colMaintenanceVehicleId} = ?',
      whereArgs: [vehicleId],
      orderBy:
          '${DatabaseConstants.colMaintenanceServiceDate} DESC, ${DatabaseConstants.colMaintenanceCreatedAt} DESC',
      limit: 1,
    );
    if (results.isEmpty) return null;
    final attached = await _attachRelations(db, results);
    return attached.first;
  }

  /// جلب سجل صيانة محدد بواسطة المعرف مع أعماله وصوره
  Future<MaintenanceRecordModel?> getMaintenanceRecordById(String id) async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableMaintenanceRecords,
      where: '${DatabaseConstants.colMaintenanceId} = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (results.isEmpty) return null;
    final attached = await _attachRelations(db, results);
    return attached.first;
  }

  /// حساب إجمالي تكاليف الصيانة لسيارة معينة بالوحدات الصغرى (هللات/فلوس)
  /// يعتمد على إجمالي الصيانة الرئيسية في maintenance_records فقط دون تكرار الأعمال الإضافية
  Future<int> getTotalMaintenanceCostMinor(String vehicleId) async {
    final db = await _appDatabase.database;
    final result = await db.rawQuery(
      'SELECT SUM(${DatabaseConstants.colMaintenanceTotalCostMinor}) as total '
      'FROM ${DatabaseConstants.tableMaintenanceRecords} '
      'WHERE ${DatabaseConstants.colMaintenanceVehicleId} = ?',
      [vehicleId],
    );

    if (result.isNotEmpty && result.first['total'] != null) {
      return (result.first['total'] as num).toInt();
    }
    return 0;
  }

  /// مزامنة قراءة العداد مرة واحدة فقط لكل زيارة صيانة
  Future<void> _syncOdometerOnce(
    Transaction txn,
    MaintenanceRecordModel record,
  ) async {
    final maxOdoResult = await txn.rawQuery(
      'SELECT MAX(${DatabaseConstants.colOdometerReadingKm}) as max_km '
      'FROM ${DatabaseConstants.tableOdometerReadings} '
      'WHERE ${DatabaseConstants.colOdometerVehicleId} = ?',
      [record.vehicleId],
    );

    final int? maxOdo =
        maxOdoResult.isNotEmpty && maxOdoResult.first['max_km'] != null
            ? (maxOdoResult.first['max_km'] as num).toInt()
            : null;

    if (maxOdo == null || record.odometerKm > maxOdo) {
      final now = DateTime.now();
      final odoReading = OdometerReadingModel(
        id: 'odo_${now.millisecondsSinceEpoch}',
        vehicleId: record.vehicleId,
        readingKm: record.odometerKm,
        readingDate: record.serviceDate,
        recordedAt: now,
        notes: 'تحديث تلقائي من سجل صيانة',
      );

      await txn.insert(
        DatabaseConstants.tableOdometerReadings,
        odoReading.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  /// تحديث دورة الزيت مرة واحدة فقط إذا كانت العملية الرئيسية هي تغيير زيت المحرك
  Future<void> _syncOilCycleIfPrimaryOilChange(
    Transaction txn,
    MaintenanceRecordModel record,
  ) async {
    final isPrimaryOilChange = MaintenanceCategories.isOilChangeCategory(
      record.category,
      title: record.title,
    );

    if (isPrimaryOilChange &&
        record.nextOilIntervalKm != null &&
        record.nextOilIntervalKm! > 0) {
      final Map<String, dynamic> vehicleUpdate = {
        DatabaseConstants.colVehicleOilIntervalKm: record.nextOilIntervalKm,
        DatabaseConstants.colVehicleUpdatedAt: DateTime.now().toIso8601String(),
      };

      if (record.oilType != null && record.oilType!.isNotEmpty) {
        vehicleUpdate[DatabaseConstants.colVehicleOilType] = record.oilType;
      }

      await txn.update(
        DatabaseConstants.tableVehicles,
        vehicleUpdate,
        where: '${DatabaseConstants.colVehicleId} = ?',
        whereArgs: [record.vehicleId],
      );
    }
  }

  /// حفظ قائمة الأعمال الفرعية التابعة للزيارة داخل نفس المعاملة
  Future<void> _insertItems(
    Transaction txn,
    String recordId,
    List<MaintenanceItemModel> items,
  ) async {
    for (int i = 0; i < items.length; i++) {
      final item = items[i].copyWith(
        maintenanceRecordId: recordId,
        sortOrder: i,
      );
      await txn.insert(
        DatabaseConstants.tableMaintenanceItems,
        item.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  /// حفظ قائمة صور الفواتير المرفقة بالزيارة داخل نفس المعاملة (مع منع التكرار)
  Future<void> _insertImages(
    Transaction txn,
    String recordId,
    List<MaintenanceImageModel> images,
  ) async {
    final seenPaths = <String>{};
    int order = 0;
    for (final rawImg in images) {
      final normalizedPath = rawImg.imagePath.trim();
      if (normalizedPath.isEmpty || seenPaths.contains(normalizedPath)) {
        continue;
      }
      seenPaths.add(normalizedPath);
      final img = rawImg.copyWith(
        maintenanceRecordId: recordId,
        imagePath: normalizedPath,
        sortOrder: order++,
      );
      await txn.insert(
        DatabaseConstants.tableMaintenanceImages,
        img.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  /// مزامنة عمود invoice_image_path القديم مع أول صورة مرفقة للتوافق العكسي
  MaintenanceRecordModel _syncPrimaryInvoicePath(MaintenanceRecordModel record) {
    final firstPath = record.images.isNotEmpty
        ? record.images.first.imagePath.trim()
        : (record.invoiceImagePath?.trim().isNotEmpty == true
            ? record.invoiceImagePath!.trim()
            : null);

    return record.copyWith(
      invoiceImagePath: firstPath,
      clearInvoiceImagePath: firstPath == null,
    );
  }

  /// إضافة زيارة صيانة جديدة (مع أعمالها الفرعية وصور الفاتورة) ضمن معاملة ذرية Transaction
  Future<void> addMaintenanceRecord(MaintenanceRecordModel record) async {
    final db = await _appDatabase.database;
    final syncedRecord = _syncPrimaryInvoicePath(record);

    await db.transaction((txn) async {
      // 1. إدراج السجل الرئيسي للزيارة
      await txn.insert(
        DatabaseConstants.tableMaintenanceRecords,
        syncedRecord.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // 2. إدراج الأعمال الفرعية المرتبطة بنفس السجل الرئيسي
      if (syncedRecord.items.isNotEmpty) {
        await _insertItems(txn, syncedRecord.id, syncedRecord.items);
      }

      // 3. إدراج صور الفاتورة المرفقة
      if (syncedRecord.images.isNotEmpty) {
        await _insertImages(txn, syncedRecord.id, syncedRecord.images);
      } else if (syncedRecord.invoiceImagePath != null &&
          syncedRecord.invoiceImagePath!.trim().isNotEmpty) {
        await _insertImages(txn, syncedRecord.id, [
          MaintenanceImageModel(
            id: 'img_legacy_${syncedRecord.id}',
            maintenanceRecordId: syncedRecord.id,
            imagePath: syncedRecord.invoiceImagePath!.trim(),
            sortOrder: 0,
            createdAt: syncedRecord.createdAt,
          ),
        ]);
      }

      // 4. تحديث قراءة العداد مرة واحدة فقط للزيارة
      await _syncOdometerOnce(txn, syncedRecord);

      // 5. تحديث دورة الزيت مرة واحدة فقط إذا كانت العملية الرئيسية تغيير زيت
      await _syncOilCycleIfPrimaryOilChange(txn, syncedRecord);
    });
    await BackupMetadataStore.markDataChanged();
  }

  /// تحديث زيارة صيانة موجودة ومزامنة أعمالها الفرعية وصور الفاتورة ضمن معاملة ذرية Transaction
  Future<void> updateMaintenanceRecord(MaintenanceRecordModel record) async {
    final db = await _appDatabase.database;
    final syncedRecord = _syncPrimaryInvoicePath(record);

    await db.transaction((txn) async {
      // 1. تحديث بيانات السجل الرئيسي للزيارة
      await txn.update(
        DatabaseConstants.tableMaintenanceRecords,
        syncedRecord.toMap(),
        where: '${DatabaseConstants.colMaintenanceId} = ?',
        whereArgs: [syncedRecord.id],
      );

      // 2. مزامنة الأعمال الفرعية دون إنشاء سجل رئيسي جديد
      await txn.delete(
        DatabaseConstants.tableMaintenanceItems,
        where: '${DatabaseConstants.colMaintItemRecordId} = ?',
        whereArgs: [syncedRecord.id],
      );
      if (syncedRecord.items.isNotEmpty) {
        await _insertItems(txn, syncedRecord.id, syncedRecord.items);
      }

      // 3. مزامنة صور الفاتورة
      await txn.delete(
        DatabaseConstants.tableMaintenanceImages,
        where: '${DatabaseConstants.colMaintImageRecordId} = ?',
        whereArgs: [syncedRecord.id],
      );
      if (syncedRecord.images.isNotEmpty) {
        await _insertImages(txn, syncedRecord.id, syncedRecord.images);
      } else if (syncedRecord.invoiceImagePath != null &&
          syncedRecord.invoiceImagePath!.trim().isNotEmpty) {
        await _insertImages(txn, syncedRecord.id, [
          MaintenanceImageModel(
            id: 'img_legacy_${syncedRecord.id}',
            maintenanceRecordId: syncedRecord.id,
            imagePath: syncedRecord.invoiceImagePath!.trim(),
            sortOrder: 0,
            createdAt: syncedRecord.updatedAt,
          ),
        ]);
      }

      // 4. تحديث قراءة العداد مرة واحدة فقط للزيارة
      await _syncOdometerOnce(txn, syncedRecord);

      // 5. تحديث دورة الزيت مرة واحدة فقط إذا كانت العملية الرئيسية تغيير زيت
      await _syncOilCycleIfPrimaryOilChange(txn, syncedRecord);
    });
    await BackupMetadataStore.markDataChanged();
  }

  /// حذف عمل صيانة فرعي واحد فقط دون حذف الزيارة الرئيسية ودون تغيير إجمالي الفاتورة الرئيسي
  Future<bool> deleteMaintenanceItem({
    required String recordId,
    required String itemId,
  }) async {
    final db = await _appDatabase.database;

    final deleted = await db.transaction((txn) async {
      final deletedCount = await txn.delete(
        DatabaseConstants.tableMaintenanceItems,
        where:
            '${DatabaseConstants.colMaintItemId} = ? AND ${DatabaseConstants.colMaintItemRecordId} = ?',
        whereArgs: [itemId, recordId],
      );

      if (deletedCount == 0) return false;

      await txn.update(
        DatabaseConstants.tableMaintenanceRecords,
        {
          DatabaseConstants.colMaintenanceUpdatedAt:
              DateTime.now().toIso8601String(),
        },
        where: '${DatabaseConstants.colMaintenanceId} = ?',
        whereArgs: [recordId],
      );

      return true;
    });
    if (deleted) {
      await BackupMetadataStore.markDataChanged();
    }
    return deleted;
  }

  /// حذف زيارة صيانة بالكامل مع جميع أعمالها الفرعية وصورها التابعة لها
  Future<void> deleteMaintenanceRecord(String id) async {
    final db = await _appDatabase.database;
    await db.transaction((txn) async {
      await txn.delete(
        DatabaseConstants.tableMaintenanceImages,
        where: '${DatabaseConstants.colMaintImageRecordId} = ?',
        whereArgs: [id],
      );
      await txn.delete(
        DatabaseConstants.tableMaintenanceItems,
        where: '${DatabaseConstants.colMaintItemRecordId} = ?',
        whereArgs: [id],
      );
      await txn.delete(
        DatabaseConstants.tableMaintenanceRecords,
        where: '${DatabaseConstants.colMaintenanceId} = ?',
        whereArgs: [id],
      );
    });
    await BackupMetadataStore.markDataChanged();
  }
}
