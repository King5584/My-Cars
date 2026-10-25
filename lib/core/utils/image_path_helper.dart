import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// أداة مساعدة لإدارة وحفظ مسارات الصور المحلية (Relative Image Paths)
/// تضمن تنظيم الصور في مجلدات فرعية وعملها عبر مختلف الأجهزة والنسخ الاحتياطي
class ImagePathHelper {
  ImagePathHelper._();

  static const String mediaDirectoryName = 'app_media';

  // المجلدات الفرعية المعتمدة
  static const String folderProfiles = 'profiles';
  static const String folderVehicles = 'vehicles';
  static const String folderInvoices = 'invoices';
  static const String folderDocuments = 'documents';

  static String? _baseDocumentsPath;

  /// تهيئة المسار الأساسي وإنشاء المجلدات الفرعية عند تشغيل التطبيق
  static Future<void> init() async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      _baseDocumentsPath = appDir.path;
      final dir = Directory(p.join(_baseDocumentsPath!, mediaDirectoryName));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      // إنشاء المجلدات الفرعية المعتمدة مسبقاً
      for (final folder in [
        folderProfiles,
        folderVehicles,
        folderInvoices,
        folderDocuments,
      ]) {
        final subDir = Directory(p.join(dir.path, folder));
        if (!await subDir.exists()) {
          await subDir.create(recursive: true);
        }
      }
    } catch (_) {}
  }

  /// الحصول على الدليل المخصص للوسائط داخل مجلد المستندات المحلي للتطبيق
  static Future<Directory> get mediaDirectory async {
    if (_baseDocumentsPath != null) {
      final dir = Directory(p.join(_baseDocumentsPath!, mediaDirectoryName));
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }
    final appDir = await getApplicationDocumentsDirectory();
    _baseDocumentsPath = appDir.path;
    final dir = Directory(p.join(appDir.path, mediaDirectoryName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// نسخ الصورة المحددة إلى المجلد الفرعي المناسب وتخزين مسار نسبي فريد دائماً
  /// يمنع تماماً ثغرة كاش الصور في Flutter عبر توليد اسم فريد بالطابع الزمني الدقيق
  ///
  /// [sourcePath]: المسار الأصلي للصورة الملتقطة أو المختارة من المعرض
  /// [categoryFolderName]: اسم المجلد الفرعي (profiles, vehicles, invoices, documents)
  /// [prefix]: بادئة مميزة لاسم الملف (مثلاً: profile, veh, invoice, doc)
  static Future<String?> saveImage(
    String? sourcePath, {
    required String categoryFolderName,
    String prefix = 'img',
  }) async {
    if (sourcePath == null || sourcePath.trim().isEmpty) return null;

    final cleanSource = sourcePath.trim();

    // إذا كان المسار نسبياً ومخزناً بالفعل داخل المجلد الفرعي المطلوب فلا حاجة لإعادة نسخه
    final expectedPrefix = '$mediaDirectoryName/$categoryFolderName/';
    final expectedPrefixWin = '$mediaDirectoryName\\$categoryFolderName\\';
    if (cleanSource.startsWith(expectedPrefix) ||
        cleanSource.startsWith(expectedPrefixWin)) {
      return cleanSource.replaceAll('\\', '/');
    }

    final sourceFile = File(cleanSource);
    if (!await sourceFile.exists()) return null;

    final baseMediaDir = await mediaDirectory;
    final categoryDir = Directory(p.join(baseMediaDir.path, categoryFolderName));
    if (!await categoryDir.exists()) {
      await categoryDir.create(recursive: true);
    }

    // إذا كانت الصورة محفوظة بالفعل داخل نفس المجلد الفرعي المطلوب فلا داعي لإعادة نسخها
    if (p.isWithin(categoryDir.path, sourceFile.path)) {
      return '$mediaDirectoryName/$categoryFolderName/${p.basename(sourceFile.path)}';
    }

    final extension = p.extension(cleanSource).isNotEmpty
        ? p.extension(cleanSource)
        : '.jpg';

    // توليد اسم ملف فريد جداً دائماً باستخدام الطابع الزمني بالميكروثانية لمنع Flutter Image Cache من عرض الصورة القديمة
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final newFileName = '${prefix}_$timestamp$extension';
    final destinationFile = File(p.join(categoryDir.path, newFileName));

    await sourceFile.copy(destinationFile.path);

    // تخزين المسار النسبي المنظم داخل المجلد الفرعي
    return '$mediaDirectoryName/$categoryFolderName/$newFileName';
  }

  /// تحويل المسار المخزن (نسبياً أو مطلقاً) إلى مسار كامل فورياً ومتزامناً
  /// يدعم التوافق العكسي التام مع المسارات القديمة والمسارات المنظمة بالمجلدات الفرعية
  static String? resolveSync(String? storedPath) {
    if (storedPath == null || storedPath.trim().isEmpty) return null;
    final cleanPath = storedPath.trim().replaceAll('\\', '/');

    final directFile = File(cleanPath);
    if (directFile.isAbsolute && directFile.existsSync()) {
      return directFile.path;
    }

    if (_baseDocumentsPath != null) {
      if (cleanPath.startsWith('$mediaDirectoryName/')) {
        final fullPath = p.join(_baseDocumentsPath!, cleanPath);
        if (File(fullPath).existsSync()) {
          return fullPath;
        }

        // في حال كان المسار قديماً في المجلد الرئيسي، أو نُقل لمجلد فرعي
        final fileName = p.basename(cleanPath);
        for (final sub in [
          folderProfiles,
          folderVehicles,
          folderInvoices,
          folderDocuments,
        ]) {
          final candidate = p.join(
            _baseDocumentsPath!,
            mediaDirectoryName,
            sub,
            fileName,
          );
          if (File(candidate).existsSync()) {
            return candidate;
          }
        }
        return fullPath;
      }

      // مسار يحتوي على اسم الملف فقط
      final fileName = p.basename(cleanPath);
      final flatPath = p.join(
        _baseDocumentsPath!,
        mediaDirectoryName,
        fileName,
      );
      if (File(flatPath).existsSync()) return flatPath;

      for (final sub in [
        folderProfiles,
        folderVehicles,
        folderInvoices,
        folderDocuments,
      ]) {
        final subCandidate = p.join(
          _baseDocumentsPath!,
          mediaDirectoryName,
          sub,
          fileName,
        );
        if (File(subCandidate).existsSync()) {
          return subCandidate;
        }
      }

      return flatPath;
    }

    return cleanPath;
  }

  /// تحويل المسار المخزن (نسبياً أو مطلقاً) إلى مسار مطلق صالح للعرض
  /// يدعم التوافق العكسي التام مع المسارات المطلقة والمجلدات الفرعية
  static Future<String?> resolveAbsolutePath(String? storedPath) async {
    if (storedPath == null || storedPath.trim().isEmpty) return null;

    final cleanPath = storedPath.trim().replaceAll('\\', '/');

    // 1. فحص إذا كان المسار مساراً مطلقاً موجوداً بالفعل
    final directFile = File(cleanPath);
    if (directFile.isAbsolute && await directFile.exists()) {
      return directFile.path;
    }

    // 2. حل المسار النسبي بالنسبة لدليل المستندات المحلي
    final appDir = _baseDocumentsPath != null
        ? Directory(_baseDocumentsPath!)
        : await getApplicationDocumentsDirectory();
    _baseDocumentsPath ??= appDir.path;

    if (cleanPath.startsWith('$mediaDirectoryName/')) {
      final resolved = File(p.join(appDir.path, cleanPath));
      if (await resolved.exists()) {
        return resolved.path;
      }

      // فحص المجلدات الفرعية
      final fileName = p.basename(cleanPath);
      for (final sub in [
        folderProfiles,
        folderVehicles,
        folderInvoices,
        folderDocuments,
      ]) {
        final candidate = File(
          p.join(appDir.path, mediaDirectoryName, sub, fileName),
        );
        if (await candidate.exists()) {
          return candidate.path;
        }
      }
      return resolved.path;
    }

    // إذا كان المسار يحتوي على اسم الملف فقط
    final fileName = p.basename(cleanPath);
    final inFlat = File(p.join(appDir.path, mediaDirectoryName, fileName));
    if (await inFlat.exists()) {
      return inFlat.path;
    }

    for (final sub in [
      folderProfiles,
      folderVehicles,
      folderInvoices,
      folderDocuments,
    ]) {
      final inSub = File(p.join(appDir.path, mediaDirectoryName, sub, fileName));
      if (await inSub.exists()) {
        return inSub.path;
      }
    }

    return inFlat.path;
  }

  /// حذف الصورة من دليل الوسائط المحلي عند حذف السجل أو استبدال الصورة
  static Future<void> deleteImageIfExists(String? storedPath) async {
    if (storedPath == null || storedPath.trim().isEmpty) return;
    try {
      final absolutePath = await resolveAbsolutePath(storedPath);
      if (absolutePath != null) {
        final file = File(absolutePath);
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (_) {}
  }
}
