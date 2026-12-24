import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../../core/constants/database_constants.dart';
import '../../core/services/backup_metadata_store.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../models/document_model.dart';

/// موفر مستودع الوثائق عبر Riverpod
final documentsRepositoryProvider = Provider<DocumentsRepository>((ref) {
  return DocumentsRepository(ref.watch(appDatabaseProvider));
});

/// موفر متوافق مع التسمية السابقة
final documentRepositoryProvider = documentsRepositoryProvider;

/// مستودع إدارة بيانات الوثائق في قاعدة بيانات SQLite
class DocumentsRepository {
  final AppDatabase _appDatabase;

  DocumentsRepository(this._appDatabase);

  /// جلب جميع الوثائق المخزنة مرتبة حسب تاريخ الانتهاء
  Future<List<DocumentModel>> getAllDocuments() async {
    final db = await _appDatabase.database;
    final results = await db.query(
      DatabaseConstants.tableDocuments,
      orderBy: '${DatabaseConstants.colDocumentExpiryDate} ASC',
    );
    return results.map(DocumentModel.fromMap).toList();
  }

  /// جلب وثائق مركبة محددة أو الوثائق العامة
  Future<List<DocumentModel>> getDocumentsByVehicle(String? vehicleId) async {
    final db = await _appDatabase.database;
    final List<Map<String, dynamic>> results;
    if (vehicleId == null) {
      results = await db.query(
        DatabaseConstants.tableDocuments,
        where: '${DatabaseConstants.colDocumentVehicleId} IS NULL',
        orderBy: '${DatabaseConstants.colDocumentExpiryDate} ASC',
      );
    } else {
      results = await db.query(
        DatabaseConstants.tableDocuments,
        where:
            '${DatabaseConstants.colDocumentVehicleId} = ? OR ${DatabaseConstants.colDocumentVehicleId} IS NULL',
        whereArgs: [vehicleId],
        orderBy: '${DatabaseConstants.colDocumentExpiryDate} ASC',
      );
    }
    return results.map(DocumentModel.fromMap).toList();
  }

  /// إدراج وثيقة جديدة في قاعدة البيانات
  Future<void> insertDocument(DocumentModel document) async {
    final db = await _appDatabase.database;
    await db.insert(
      DatabaseConstants.tableDocuments,
      document.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await BackupMetadataStore.markDataChanged();
  }

  /// تحديث وثيقة قائمة
  Future<void> updateDocument(DocumentModel document) async {
    final db = await _appDatabase.database;
    await db.update(
      DatabaseConstants.tableDocuments,
      document.toMap(),
      where: '${DatabaseConstants.colDocumentId} = ?',
      whereArgs: [document.id],
    );
    await BackupMetadataStore.markDataChanged();
  }

  /// حذف وثيقة
  Future<void> deleteDocument(String id) async {
    final db = await _appDatabase.database;
    await db.delete(
      DatabaseConstants.tableDocuments,
      where: '${DatabaseConstants.colDocumentId} = ?',
      whereArgs: [id],
    );
    await BackupMetadataStore.markDataChanged();
  }

  /// جلب قائمة فريدة بأسماء السائقين المسجلة مسبقاً (مع اسم المستخدم في الملف الشخصي)
  Future<List<String>> getSavedDriverNames() async {
    final db = await _appDatabase.database;
    final Set<String> names = {};

    // 1. جلب اسم المستخدم من جدول الملف الشخصي
    try {
      final userResults = await db.query(
        DatabaseConstants.tableUserProfile,
        columns: [DatabaseConstants.colUserDisplayName],
        limit: 1,
      );
      if (userResults.isNotEmpty) {
        final dName =
            userResults.first[DatabaseConstants.colUserDisplayName] as String?;
        if (dName != null && dName.trim().isNotEmpty) {
          names.add(dName.trim());
        }
      }
    } catch (_) {}

    // 2. جلب أسماء السائقين الفريدة من جدول الوثائق
    try {
      final docResults = await db.rawQuery(
        'SELECT DISTINCT ${DatabaseConstants.colDocumentDriverName} '
        'FROM ${DatabaseConstants.tableDocuments} '
        'WHERE ${DatabaseConstants.colDocumentDriverName} IS NOT NULL '
        'AND TRIM(${DatabaseConstants.colDocumentDriverName}) != ""',
      );
      for (final row in docResults) {
        final name =
            row[DatabaseConstants.colDocumentDriverName] as String?;
        if (name != null && name.trim().isNotEmpty) {
          names.add(name.trim());
        }
      }
    } catch (_) {}

    // قيمة احتياطية افتراضية في حال كانت الجداول خالية تماماً
    if (names.isEmpty) {
      names.add('سعيد (Saeed)');
    }

    return names.toList();
  }
}

/// توافقية مع الاسم المفرد السابق
typedef DocumentRepository = DocumentsRepository;
