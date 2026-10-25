import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../core/constants/database_constants.dart';

/// أنواع الوثائق المدعومة في التطبيق
enum DocumentType {
  driverLicense,
  registration,
  insurance,
  inspection,
  custom;

  /// الاسم المعروض لنوع الوثيقة بالعربية
  String get displayName {
    switch (this) {
      case DocumentType.driverLicense:
        return 'رخصة القيادة';
      case DocumentType.registration:
        return 'استمارة السيارة';
      case DocumentType.insurance:
        return 'تأمين المركبة';
      case DocumentType.inspection:
        return 'الفحص الدوري';
      case DocumentType.custom:
        return 'أخرى';
    }
  }

  /// تحويل آمن من نص إلى enum
  static DocumentType fromString(String? val) {
    if (val == null) return DocumentType.custom;
    for (final t in DocumentType.values) {
      if (t.name == val) return t;
    }
    if (val.contains('driver') ||
        val.contains('قيادة') ||
        val.contains('رخصة')) {
      return DocumentType.driverLicense;
    }
    if (val.contains('reg') || val.contains('استمارة')) {
      return DocumentType.registration;
    }
    if (val.contains('ins') || val.contains('تأمين')) {
      return DocumentType.insurance;
    }
    if (val.contains('insp') || val.contains('فحص')) {
      return DocumentType.inspection;
    }
    return DocumentType.custom;
  }
}

/// نموذج بيانات الوثيقة لمحفظة الوثائق (Database Document Model)
class DocumentModel {
  final String id;
  final String? vehicleId; // null لوثائق السائق الشخصية
  final DocumentType documentType;
  final String? customTitle; // العنوان المخصص في حال اختار المستخدم "أخرى"
  final String driverName; // اسم السائق (إلزامي)
  final DateTime? issueDate; // تاريخ الإصدار/الإنشاء (اختياري)
  final DateTime expiryDate; // تاريخ الانتهاء (إلزامي)
  final String? imagePath; // مسار صورة الوثيقة (اختياري)
  final String? issuer; // الجهة المصدرة أو شركة التأمين (اختياري)
  final String? metadata; // حقل نصي JSON للتفاصيل الإضافية
  final DateTime createdAt;
  final DateTime updatedAt;

  const DocumentModel({
    required this.id,
    this.vehicleId,
    required this.documentType,
    this.customTitle,
    required this.driverName,
    this.issueDate,
    required this.expiryDate,
    this.imagePath,
    this.issuer,
    this.metadata,
    required this.createdAt,
    required this.updatedAt,
  });

  /// العنوان المعروض للوثيقة في البطاقة
  String get title {
    if (documentType == DocumentType.custom &&
        customTitle != null &&
        customTitle!.trim().isNotEmpty) {
      return customTitle!.trim();
    }
    return documentType.displayName;
  }

  /// توافقية مع الكود السابق
  DocumentType get type => documentType;

  /// الجهة أو المالك للظهور في المعاينة
  String? get holderOrIssuer => (documentType == DocumentType.driverLicense)
      ? driverName
      : (issuer ?? driverName);

  /// حساب عدد الأيام المتبقية حتى تاريخ الانتهاء
  int get daysRemaining {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiry = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    return expiry.difference(today).inDays;
  }

  /// هل الوثيقة منتهية الصلاحية
  bool get isExpired => daysRemaining < 0;

  /// هل الوثيقة تنتهي قريباً (خلال 30 يوماً)
  bool get isExpiringSoon => daysRemaining >= 0 && daysRemaining <= 30;

  /// نص حالة الوثيقة
  String get statusText {
    if (isExpired) return 'منتهي';
    if (isExpiringSoon) return 'تنتهي قريباً';
    return (documentType == DocumentType.driverLicense) ? 'سارية' : 'سارية';
  }

  /// لون حالة الوثيقة
  Color get statusColor {
    if (isExpired) return AppColors.statusDanger;
    if (isExpiringSoon) return AppColors.statusWarning;
    return AppColors.statusGood;
  }

  /// لون خلفية شارة الحالة
  Color get statusBackgroundColor {
    if (isExpired) return const Color(0xFFFFEBEE);
    if (isExpiringSoon) return const Color(0xFFFFF3E0);
    return const Color(0xFFE8F5E9);
  }

  /// نص الأيام المتبقية أو المنقضية
  String get remainingDaysText {
    final days = daysRemaining;
    if (days < 0) {
      return 'متجاوز منذ ${days.abs()} يوم';
    } else {
      return 'باقي $days يوم';
    }
  }

  /// تحويل كائن الوثيقة إلى Map للتخزين في جدول documents
  Map<String, dynamic> toMap() {
    return {
      DatabaseConstants.colDocumentId: id,
      DatabaseConstants.colDocumentVehicleId: vehicleId,
      DatabaseConstants.colDocumentType: documentType.name,
      DatabaseConstants.colDocumentCustomTitle: customTitle,
      DatabaseConstants.colDocumentDriverName: driverName,
      DatabaseConstants.colDocumentIssueDate: issueDate?.toIso8601String(),
      DatabaseConstants.colDocumentExpiryDate: expiryDate.toIso8601String(),
      DatabaseConstants.colDocumentImagePath: imagePath,
      DatabaseConstants.colDocumentIssuer: issuer,
      DatabaseConstants.colDocumentMetadata: metadata,
      DatabaseConstants.colDocumentCreatedAt: createdAt.toIso8601String(),
      DatabaseConstants.colDocumentUpdatedAt: updatedAt.toIso8601String(),
    };
  }

  /// بناء كائن الوثيقة من نتائج SQLite
  factory DocumentModel.fromMap(Map<String, dynamic> map) {
    final issueDateStr = map[DatabaseConstants.colDocumentIssueDate] as String?;
    final expiryDateStr =
        map[DatabaseConstants.colDocumentExpiryDate] as String?;
    final createdAtStr = map[DatabaseConstants.colDocumentCreatedAt] as String?;
    final updatedAtStr = map[DatabaseConstants.colDocumentUpdatedAt] as String?;

    return DocumentModel(
      id: map[DatabaseConstants.colDocumentId] as String,
      vehicleId: map[DatabaseConstants.colDocumentVehicleId] as String?,
      documentType: DocumentType.fromString(
        map[DatabaseConstants.colDocumentType] as String?,
      ),
      customTitle: map[DatabaseConstants.colDocumentCustomTitle] as String?,
      driverName:
          (map[DatabaseConstants.colDocumentDriverName] as String?) ??
          'سائق غير محدد',
      issueDate: issueDateStr != null ? DateTime.tryParse(issueDateStr) : null,
      expiryDate: expiryDateStr != null
          ? (DateTime.tryParse(expiryDateStr) ?? DateTime.now())
          : DateTime.now(),
      imagePath: map[DatabaseConstants.colDocumentImagePath] as String?,
      issuer: map[DatabaseConstants.colDocumentIssuer] as String?,
      metadata: map[DatabaseConstants.colDocumentMetadata] as String?,
      createdAt: createdAtStr != null
          ? (DateTime.tryParse(createdAtStr) ?? DateTime.now())
          : DateTime.now(),
      updatedAt: updatedAtStr != null
          ? (DateTime.tryParse(updatedAtStr) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  /// إنشاء نسخة معدلة
  DocumentModel copyWith({
    String? id,
    String? vehicleId,
    DocumentType? documentType,
    String? customTitle,
    String? driverName,
    DateTime? issueDate,
    bool clearIssueDate = false,
    DateTime? expiryDate,
    String? imagePath,
    bool clearImagePath = false,
    String? issuer,
    String? metadata,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DocumentModel(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      documentType: documentType ?? this.documentType,
      customTitle: customTitle ?? this.customTitle,
      driverName: driverName ?? this.driverName,
      issueDate: clearIssueDate ? null : (issueDate ?? this.issueDate),
      expiryDate: expiryDate ?? this.expiryDate,
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      issuer: issuer ?? this.issuer,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
