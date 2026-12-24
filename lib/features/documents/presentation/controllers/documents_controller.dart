import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/utils/image_path_helper.dart';
import '../../../../data/models/document_model.dart';
import '../../../../data/repositories/documents_repository.dart';
import '../../../../data/repositories/vehicle_repository.dart';

/// موفر قائمة أسماء السائقين المحفوظة للاقتراح الذكي في الواجهات
final savedDriverNamesProvider = FutureProvider<List<String>>((ref) async {
  final docRepo = ref.watch(documentsRepositoryProvider);
  return await docRepo.getSavedDriverNames();
});

/// مخزن حالة محفظة الوثائق المدعوم كلياً بقاعدة بيانات SQLite دون أي بيانات وهمية
class DocumentsNotifier extends AsyncNotifier<List<DocumentModel>> {
  @override
  Future<List<DocumentModel>> build() async {
    final docRepo = ref.watch(documentsRepositoryProvider);
    // جلب البيانات الفعلية المحفوظة في قاعدة بيانات SQLite
    return await docRepo.getAllDocuments();
  }

  /// تحديث وثيقة حالية
  Future<void> updateDocument(DocumentModel updatedDoc) async {
    final docRepo = ref.read(documentsRepositoryProvider);
    final notifService = ref.read(notificationServiceProvider);
    final current = state.value ?? await docRepo.getAllDocuments();
    final existing = current.where((d) => d.id == updatedDoc.id).firstOrNull;

    String? finalImagePath = updatedDoc.imagePath;
    if (finalImagePath != null && finalImagePath.trim().isNotEmpty) {
      if (finalImagePath != existing?.imagePath) {
        finalImagePath = await ImagePathHelper.saveImage(
          finalImagePath,
          categoryFolderName: ImagePathHelper.folderDocuments,
          prefix: 'doc',
        ) ?? finalImagePath;
        if (existing?.imagePath != null && existing!.imagePath != finalImagePath) {
          await ImagePathHelper.deleteImageIfExists(existing.imagePath);
        }
      }
    } else if (existing?.imagePath != null) {
      await ImagePathHelper.deleteImageIfExists(existing!.imagePath);
    }

    final docWithTimestamp = updatedDoc.copyWith(
      imagePath: finalImagePath,
      updatedAt: DateTime.now(),
    );
    await docRepo.updateDocument(docWithTimestamp);

    // تحديث جدولة إشعارات انتهاء الوثيقة (90، 60، 30، 10 أيام)
    await notifService.cancelDocumentNotifications(docWithTimestamp.id);
    String? vName;
    if (docWithTimestamp.vehicleId != null) {
      final v = await ref
          .read(vehicleRepositoryProvider)
          .getVehicleById(docWithTimestamp.vehicleId!);
      vName = v?.nickname;
    }
    await notifService.scheduleDocumentExpiryNotifications(
      document: docWithTimestamp,
      vehicleName: vName,
    );

    final index = current.indexWhere((d) => d.id == docWithTimestamp.id);
    List<DocumentModel> newList;
    if (index >= 0) {
      newList = List<DocumentModel>.from(current)..[index] = docWithTimestamp;
    } else {
      newList = [...current, docWithTimestamp];
    }
    state = AsyncValue.data(newList);
    ref.invalidate(savedDriverNamesProvider);
  }

  /// إضافة وثيقة جديدة
  Future<void> addDocument(DocumentModel newDoc) async {
    final docRepo = ref.read(documentsRepositoryProvider);
    final notifService = ref.read(notificationServiceProvider);

    DocumentModel docToInsert = newDoc;
    if (newDoc.imagePath != null && newDoc.imagePath!.trim().isNotEmpty) {
      final saved = await ImagePathHelper.saveImage(
        newDoc.imagePath,
        categoryFolderName: ImagePathHelper.folderDocuments,
        prefix: 'doc',
      );
      if (saved != null) {
        docToInsert = newDoc.copyWith(imagePath: saved);
      }
    }

    await docRepo.insertDocument(docToInsert);

    // جدولة إشعارات التنبيه قبل 90 و60 و30 و10 أيام
    String? vName;
    if (docToInsert.vehicleId != null) {
      final v = await ref
          .read(vehicleRepositoryProvider)
          .getVehicleById(docToInsert.vehicleId!);
      vName = v?.nickname;
    }
    await notifService.scheduleDocumentExpiryNotifications(
      document: docToInsert,
      vehicleName: vName,
    );

    final current = state.value ?? [];
    state = AsyncValue.data([...current, docToInsert]);
    ref.invalidate(savedDriverNamesProvider);
  }

  /// حذف وثيقة
  Future<void> deleteDocument(String id) async {
    final docRepo = ref.read(documentsRepositoryProvider);
    final notifService = ref.read(notificationServiceProvider);
    final current = state.value ?? await docRepo.getAllDocuments();
    final target = current.where((d) => d.id == id).firstOrNull;
    if (target?.imagePath != null) {
      await ImagePathHelper.deleteImageIfExists(target!.imagePath);
    }

    // إلغاء أي إشعارات مجدولة لهذه الوثيقة
    await notifService.cancelDocumentNotifications(id);

    await docRepo.deleteDocument(id);

    state = AsyncValue.data(current.where((d) => d.id != id).toList());
    ref.invalidate(savedDriverNamesProvider);
  }

  /// إعادة تحميل الوثائق من قاعدة البيانات
  Future<void> refresh() async {
    final docRepo = ref.read(documentsRepositoryProvider);
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => docRepo.getAllDocuments());
    ref.invalidate(savedDriverNamesProvider);
  }
}

/// موفر حالة محفظة الوثائق
final documentsProvider =
    AsyncNotifierProvider<DocumentsNotifier, List<DocumentModel>>(
  DocumentsNotifier.new,
);
