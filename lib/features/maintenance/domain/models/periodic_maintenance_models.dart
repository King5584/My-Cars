import 'dart:convert';

import '../../../../core/constants/database_constants.dart';
import '../../../../core/constants/maintenance_categories.dart';

/// نوع استحقاق الصيانة الدورية
enum MaintenanceDueType {
  mileage('mileage', 'حسب المسافة'),
  time('time', 'حسب الوقت'),
  whicheverFirst('whichever_first', 'المسافة أو الوقت أيهما أسبق'),
  nonPeriodic('non_periodic', 'غير دورية / حسب الحاجة');

  final String code;
  final String labelAr;

  const MaintenanceDueType(this.code, this.labelAr);

  static MaintenanceDueType fromCode(String? raw) {
    return MaintenanceDueType.values.firstWhere(
      (e) => e.code == raw,
      orElse: () => MaintenanceDueType.mileage,
    );
  }
}

/// حالات الصيانة الدورية المحسوبة
enum PeriodicMaintenanceStatus {
  noHistory('لم يتم تسجيل تنفيذ سابق'),
  good('جيدة'),
  upcoming('قادمة'),
  warning('اقترب الموعد'),
  urgent('تحذير شديد'),
  due('حان موعد الصيانة'),
  overdue('متجاوزة');

  final String labelAr;
  const PeriodicMaintenanceStatus(this.labelAr);

  int get sortPriority {
    return switch (this) {
      PeriodicMaintenanceStatus.overdue => 0,
      PeriodicMaintenanceStatus.due => 1,
      PeriodicMaintenanceStatus.urgent => 2,
      PeriodicMaintenanceStatus.warning => 3,
      PeriodicMaintenanceStatus.upcoming => 4,
      PeriodicMaintenanceStatus.good => 5,
      PeriodicMaintenanceStatus.noHistory => 6,
    };
  }
}

/// تعريف قياسي لنوع صيانة دورية في الكتالوج
class PeriodicMaintenanceDefinition {
  final String code;
  final String nameAr;
  final String descriptionAr;
  final String iconKey;
  final MaintenanceDueType defaultDueType;
  final int? defaultIntervalKm;
  final int? defaultIntervalMonths;
  final int? defaultIntervalDays;
  final String linkedCategory;
  final bool defaultEnabled;
  final bool requiresIntervalConfig;

  const PeriodicMaintenanceDefinition({
    required this.code,
    required this.nameAr,
    required this.descriptionAr,
    required this.iconKey,
    required this.defaultDueType,
    this.defaultIntervalKm,
    this.defaultIntervalMonths,
    this.defaultIntervalDays,
    required this.linkedCategory,
    this.defaultEnabled = true,
    this.requiresIntervalConfig = false,
  });
}

/// كتالوج الصيانات الدورية المعتمدة في My Cars (22 نوعاً قابلاً للتخصيص لكل سيارة)
class PeriodicMaintenanceCatalog {
  PeriodicMaintenanceCatalog._();

  static const String brakeInspection = 'brake_inspection';
  static const String tireRotation = 'tire_rotation';
  static const String tirePressureCheck = 'tire_pressure_check';
  static const String tireBalancing = 'tire_balancing';
  static const String tireAlignment = 'tire_alignment';
  static const String engineAirFilter = 'engine_air_filter';
  static const String cabinAirFilter = 'cabin_air_filter';
  static const String suspensionInspection = 'suspension_inspection';
  static const String sparkPlugInspection = 'spark_plug_inspection';
  static const String transmissionFluidService = 'transmission_fluid_service';
  static const String brakeFluidInspection = 'brake_fluid_inspection';
  static const String brakeFluidReplacement = 'brake_fluid_replacement';
  static const String coolantInspection = 'coolant_inspection';
  static const String coolantFluidCheck = 'coolant_fluid_check';
  static const String batteryInspection = 'battery_inspection';
  static const String beltInspection = 'belt_inspection';
  static const String exhaustInspection = 'exhaust_inspection';
  static const String acInspection = 'ac_inspection';
  static const String wiperInspection = 'wiper_inspection';
  static const String lightsInspection = 'lights_inspection';
  static const String generalVehicleInspection = 'general_vehicle_inspection';
  static const String fireExtinguisherInspection =
      'fire_extinguisher_inspection';

  static const List<PeriodicMaintenanceDefinition> defaults = [
    PeriodicMaintenanceDefinition(
      code: brakeInspection,
      nameAr: 'فحص منظومة الفرامل والأقمشة',
      descriptionAr: 'فحص الفحمات والهوبات لضمان أقصى سلامة',
      iconKey: 'brakes',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 10000,
      linkedCategory: MaintenanceCategories.brakes,
      defaultEnabled: true,
    ),
    PeriodicMaintenanceDefinition(
      code: tireRotation,
      nameAr: 'تدوير الإطارات',
      descriptionAr: 'تبديل مواضع الإطارات للحفاظ على توازن التآكل',
      iconKey: 'tires',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 10000,
      linkedCategory: MaintenanceCategories.tires,
      defaultEnabled: true,
    ),
    PeriodicMaintenanceDefinition(
      code: tirePressureCheck,
      nameAr: 'فحص ضغط الإطارات',
      descriptionAr: 'التحقق من ضغط الهواء الموصى به شهرياً أو كل 1,000 كم',
      iconKey: 'tire_pressure',
      defaultDueType: MaintenanceDueType.whicheverFirst,
      defaultIntervalKm: 1000,
      defaultIntervalMonths: 1,
      linkedCategory: MaintenanceCategories.tires,
      defaultEnabled: true,
    ),
    PeriodicMaintenanceDefinition(
      code: tireBalancing,
      nameAr: 'ترصيص الإطارات',
      descriptionAr: 'توازن العجلات لتقليل الاهتزاز وتآكل الإطارات',
      iconKey: 'tires',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 10000,
      linkedCategory: MaintenanceCategories.tires,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: tireAlignment,
      nameAr: 'فحص وضبط زوايا العجلات',
      descriptionAr: 'ضبط الميزان كل 10,000 كم أو حسب الحاجة',
      iconKey: 'alignment',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 10000,
      linkedCategory: MaintenanceCategories.tires,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: engineAirFilter,
      nameAr: 'تغيير فلتر هواء المحرك',
      descriptionAr: 'استبدال فلتر هواء المحرك للحفاظ على كفاءة الاحتراق',
      iconKey: 'air_filter',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 15000,
      linkedCategory: MaintenanceCategories.airFilter,
      defaultEnabled: true,
    ),
    PeriodicMaintenanceDefinition(
      code: cabinAirFilter,
      nameAr: 'تغيير فلتر المكيف',
      descriptionAr: 'تغيير فلتر المكيف كل 15,000 كم أو 12 شهراً',
      iconKey: 'ac_filter',
      defaultDueType: MaintenanceDueType.whicheverFirst,
      defaultIntervalKm: 15000,
      defaultIntervalMonths: 12,
      linkedCategory: MaintenanceCategories.acFilter,
      defaultEnabled: true,
    ),
    PeriodicMaintenanceDefinition(
      code: suspensionInspection,
      nameAr: 'فحص نظام التعليق والمساعدات',
      descriptionAr: 'فحص المساعدات والمقصات وثبات المركبة',
      iconKey: 'suspension',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 20000,
      linkedCategory: MaintenanceCategories.mechanical,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: sparkPlugInspection,
      nameAr: 'فحص البواجي',
      descriptionAr: 'حسب نوع البواجي وتوصيات الشركة المصنعة (قابل للتخصيص)',
      iconKey: 'spark_plug',
      defaultDueType: MaintenanceDueType.mileage,
      linkedCategory: MaintenanceCategories.electrical,
      defaultEnabled: false,
      requiresIntervalConfig: true,
    ),
    PeriodicMaintenanceDefinition(
      code: transmissionFluidService,
      nameAr: 'خدمة زيت ناقل الحركة',
      descriptionAr: 'وفق توصيات الشركة المصنعة لنوع القير (قابل للتخصيص)',
      iconKey: 'transmission',
      defaultDueType: MaintenanceDueType.mileage,
      linkedCategory: MaintenanceCategories.transmission,
      defaultEnabled: false,
      requiresIntervalConfig: true,
    ),
    PeriodicMaintenanceDefinition(
      code: brakeFluidInspection,
      nameAr: 'فحص سائل الفرامل',
      descriptionAr: 'فحص مستوى وجودة سائل الفرامل كل 12 شهراً',
      iconKey: 'brake_fluid',
      defaultDueType: MaintenanceDueType.time,
      defaultIntervalMonths: 12,
      linkedCategory: MaintenanceCategories.brakes,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: brakeFluidReplacement,
      nameAr: 'تغيير سائل الفرامل',
      descriptionAr: 'وفق توصيات الشركة المصنعة (قابل للتخصيص)',
      iconKey: 'brake_fluid',
      defaultDueType: MaintenanceDueType.time,
      linkedCategory: MaintenanceCategories.brakes,
      defaultEnabled: false,
      requiresIntervalConfig: true,
    ),
    PeriodicMaintenanceDefinition(
      code: coolantInspection,
      nameAr: 'فحص نظام التبريد',
      descriptionAr: 'فحص الرديتر والخراطيم والمراوح كل 10,000 كم',
      iconKey: 'cooling',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 10000,
      linkedCategory: MaintenanceCategories.cooling,
      defaultEnabled: true,
    ),
    PeriodicMaintenanceDefinition(
      code: coolantFluidCheck,
      nameAr: 'فحص سائل التبريد',
      descriptionAr: 'التحقق من مستوى وتركيز سائل التبريد كل 6 أشهر',
      iconKey: 'cooling',
      defaultDueType: MaintenanceDueType.time,
      defaultIntervalMonths: 6,
      linkedCategory: MaintenanceCategories.cooling,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: batteryInspection,
      nameAr: 'فحص البطارية ونظام الشحن',
      descriptionAr: 'فحص جهد البطارية والدينمو كل 10,000 كم أو 6 أشهر',
      iconKey: 'battery',
      defaultDueType: MaintenanceDueType.whicheverFirst,
      defaultIntervalKm: 10000,
      defaultIntervalMonths: 6,
      linkedCategory: MaintenanceCategories.battery,
      defaultEnabled: true,
    ),
    PeriodicMaintenanceDefinition(
      code: beltInspection,
      nameAr: 'فحص السيور والخراطيم',
      descriptionAr: 'فحص السيور والخراطيم للتأكد من عدم وجود تشققات',
      iconKey: 'belts',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 20000,
      linkedCategory: MaintenanceCategories.mechanical,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: exhaustInspection,
      nameAr: 'فحص العادم',
      descriptionAr: 'فحص منظومة العادم والتأكد من عدم وجود تسريب',
      iconKey: 'exhaust',
      defaultDueType: MaintenanceDueType.mileage,
      defaultIntervalKm: 20000,
      linkedCategory: MaintenanceCategories.mechanical,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: acInspection,
      nameAr: 'فحص نظام التكييف',
      descriptionAr: 'فحص كفاءة التبريد والغاز سنوياً',
      iconKey: 'ac',
      defaultDueType: MaintenanceDueType.time,
      defaultIntervalMonths: 12,
      linkedCategory: MaintenanceCategories.acFilter,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: wiperInspection,
      nameAr: 'فحص المساحات',
      descriptionAr: 'فحص شفرات المساحات وسائل الزجاج كل 6 أشهر',
      iconKey: 'wipers',
      defaultDueType: MaintenanceDueType.time,
      defaultIntervalMonths: 6,
      linkedCategory: MaintenanceCategories.periodicService,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: lightsInspection,
      nameAr: 'فحص الأنوار',
      descriptionAr: 'فحص الإضاءة الأمامية والخلفية والإشارات شهرياً',
      iconKey: 'lights',
      defaultDueType: MaintenanceDueType.time,
      defaultIntervalMonths: 1,
      linkedCategory: MaintenanceCategories.electrical,
      defaultEnabled: false,
    ),
    PeriodicMaintenanceDefinition(
      code: generalVehicleInspection,
      nameAr: 'الفحص الشامل للمركبة',
      descriptionAr: 'فحص دوري شامل لأنظمة السلامة والمحرك سنوياً',
      iconKey: 'general_inspection',
      defaultDueType: MaintenanceDueType.time,
      defaultIntervalMonths: 12,
      linkedCategory: MaintenanceCategories.periodicService,
      defaultEnabled: true,
    ),
    PeriodicMaintenanceDefinition(
      code: fireExtinguisherInspection,
      nameAr: 'فحص طفاية الحريق',
      descriptionAr: 'حسب تعليمات وتاريخ صلاحية الطفاية (قابل للتخصيص)',
      iconKey: 'fire_extinguisher',
      defaultDueType: MaintenanceDueType.time,
      linkedCategory: MaintenanceCategories.other,
      defaultEnabled: false,
      requiresIntervalConfig: true,
    ),
  ];

  static PeriodicMaintenanceDefinition? byCode(String? code) {
    if (code == null || code.isEmpty) return null;
    for (final def in defaults) {
      if (def.code == code) return def;
    }
    return null;
  }

  /// استخراج معرف الصيانة الدورية من extra_data (JSON) إن وُجد
  static String? extractTypeCodeFromExtraData(String? extraData) {
    if (extraData == null || extraData.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(extraData);
      if (decoded is Map<String, dynamic>) {
        final code = decoded['periodic_type_code']?.toString().trim();
        if (code != null && code.isNotEmpty) return code;
      }
    } catch (_) {}
    return null;
  }

  /// ربط آمن ودقيق للفئات التاريخية المعروفة دون تخمين عشوائي (يمنع التحديث الخاطئ)
  static String? resolveTypeCode({
    String? explicitTypeCode,
    String? extraData,
    required String category,
    String? title,
  }) {
    final direct = explicitTypeCode?.trim();
    if (direct != null && direct.isNotEmpty) return direct;

    final fromExtra = extractTypeCodeFromExtraData(extraData);
    if (fromExtra != null) return fromExtra;

    final normalizedCat = MaintenanceCategories.normalize(category);
    final t = (title ?? '').trim();

    // لا نربط تغيير الزيت أو الإصلاحات العامة غير المحددة بدورات أخرى
    if (MaintenanceCategories.isOilChangeCategory(category, title: title)) {
      return null;
    }

    switch (normalizedCat) {
      case MaintenanceCategories.brakes:
        if (t.contains('سائل الفرامل') && t.contains('تغيير')) {
          return brakeFluidReplacement;
        }
        if (t.contains('سائل الفرامل')) return brakeFluidInspection;
        return brakeInspection;
      case MaintenanceCategories.tires:
        if (t.contains('ضغط')) return tirePressureCheck;
        if (t.contains('ترصيص')) return tireBalancing;
        if (t.contains('زوايا') || t.contains('ميزان')) return tireAlignment;
        return tireRotation;
      case MaintenanceCategories.airFilter:
        return engineAirFilter;
      case MaintenanceCategories.acFilter:
        if (t.contains('فحص نظام التكييف')) return acInspection;
        return cabinAirFilter;
      case MaintenanceCategories.battery:
        return batteryInspection;
      case MaintenanceCategories.cooling:
        if (t.contains('سائل التبريد')) return coolantFluidCheck;
        return coolantInspection;
      case MaintenanceCategories.transmission:
        return transmissionFluidService;
      case MaintenanceCategories.periodicService:
        if (t.contains('مساحات')) return wiperInspection;
        return generalVehicleInspection;
      default:
        // مطابقة صريحة فقط إذا كان العنوان يطابق اسماً معيارياً معروفاً
        for (final def in defaults) {
          if (t.isNotEmpty && t == def.nameAr) return def.code;
        }
        return null;
    }
  }
}

/// إعدادات صيانة دورية مستقلة لكل سيارة (مخزنة في SQLite: vehicle_maintenance_configs)
class VehicleMaintenanceConfigModel {
  final String id;
  final String vehicleId;
  final String typeCode;
  final String nameAr;
  final String descriptionAr;
  final String iconKey;
  final MaintenanceDueType dueType;
  final int? intervalKm;
  final int? intervalMonths;
  final int? intervalDays;
  final bool isEnabled;
  final bool isCustom;
  final String linkedCategory;
  final DateTime updatedAt;

  const VehicleMaintenanceConfigModel({
    required this.id,
    required this.vehicleId,
    required this.typeCode,
    required this.nameAr,
    this.descriptionAr = '',
    this.iconKey = 'general',
    required this.dueType,
    this.intervalKm,
    this.intervalMonths,
    this.intervalDays,
    this.isEnabled = true,
    this.isCustom = false,
    required this.linkedCategory,
    required this.updatedAt,
  });

  bool get hasConfiguredInterval =>
      (intervalKm != null && intervalKm! > 0) ||
      (intervalMonths != null && intervalMonths! > 0) ||
      (intervalDays != null && intervalDays! > 0);

  VehicleMaintenanceConfigModel copyWith({
    String? id,
    String? vehicleId,
    String? typeCode,
    String? nameAr,
    String? descriptionAr,
    String? iconKey,
    MaintenanceDueType? dueType,
    int? intervalKm,
    bool clearIntervalKm = false,
    int? intervalMonths,
    bool clearIntervalMonths = false,
    int? intervalDays,
    bool clearIntervalDays = false,
    bool? isEnabled,
    bool? isCustom,
    String? linkedCategory,
    DateTime? updatedAt,
  }) {
    return VehicleMaintenanceConfigModel(
      id: id ?? this.id,
      vehicleId: vehicleId ?? this.vehicleId,
      typeCode: typeCode ?? this.typeCode,
      nameAr: nameAr ?? this.nameAr,
      descriptionAr: descriptionAr ?? this.descriptionAr,
      iconKey: iconKey ?? this.iconKey,
      dueType: dueType ?? this.dueType,
      intervalKm: clearIntervalKm ? null : (intervalKm ?? this.intervalKm),
      intervalMonths: clearIntervalMonths
          ? null
          : (intervalMonths ?? this.intervalMonths),
      intervalDays:
          clearIntervalDays ? null : (intervalDays ?? this.intervalDays),
      isEnabled: isEnabled ?? this.isEnabled,
      isCustom: isCustom ?? this.isCustom,
      linkedCategory: linkedCategory ?? this.linkedCategory,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
    DatabaseConstants.colVmcId: id,
    DatabaseConstants.colVmcVehicleId: vehicleId,
    DatabaseConstants.colVmcTypeCode: typeCode,
    DatabaseConstants.colVmcNameAr: nameAr,
    DatabaseConstants.colVmcDescriptionAr: descriptionAr,
    DatabaseConstants.colVmcIconKey: iconKey,
    DatabaseConstants.colVmcDueType: dueType.code,
    DatabaseConstants.colVmcIntervalKm: intervalKm,
    DatabaseConstants.colVmcIntervalMonths: intervalMonths,
    DatabaseConstants.colVmcIntervalDays: intervalDays,
    DatabaseConstants.colVmcIsEnabled: isEnabled ? 1 : 0,
    DatabaseConstants.colVmcIsCustom: isCustom ? 1 : 0,
    DatabaseConstants.colVmcLinkedCategory: linkedCategory,
    DatabaseConstants.colVmcUpdatedAt: updatedAt.toIso8601String(),
  };

  factory VehicleMaintenanceConfigModel.fromMap(Map<String, dynamic> map) {
    return VehicleMaintenanceConfigModel(
      id: map[DatabaseConstants.colVmcId] as String,
      vehicleId: map[DatabaseConstants.colVmcVehicleId] as String,
      typeCode: map[DatabaseConstants.colVmcTypeCode] as String,
      nameAr: map[DatabaseConstants.colVmcNameAr] as String,
      descriptionAr:
          (map[DatabaseConstants.colVmcDescriptionAr] as String?) ?? '',
      iconKey: (map[DatabaseConstants.colVmcIconKey] as String?) ?? 'general',
      dueType: MaintenanceDueType.fromCode(
        map[DatabaseConstants.colVmcDueType] as String?,
      ),
      intervalKm: map[DatabaseConstants.colVmcIntervalKm] as int?,
      intervalMonths: map[DatabaseConstants.colVmcIntervalMonths] as int?,
      intervalDays: map[DatabaseConstants.colVmcIntervalDays] as int?,
      isEnabled: (map[DatabaseConstants.colVmcIsEnabled] as int? ?? 1) == 1,
      isCustom: (map[DatabaseConstants.colVmcIsCustom] as int? ?? 0) == 1,
      linkedCategory:
          (map[DatabaseConstants.colVmcLinkedCategory] as String?) ??
          MaintenanceCategories.periodicService,
      updatedAt:
          DateTime.tryParse(
            map[DatabaseConstants.colVmcUpdatedAt] as String? ?? '',
          ) ??
          DateTime.now(),
    );
  }
}

/// أحدث تنفيذ فعلي مسجل في سجل الصيانة لنوع صيانة دورية محدد
class PeriodicMaintenanceExecution {
  final String recordId;
  final DateTime date;
  final int odometerKm;

  const PeriodicMaintenanceExecution({
    required this.recordId,
    required this.date,
    required this.odometerKm,
  });
}

/// نتيجة التقييم الكاملة لدورة صيانة دورية واحدة
class PeriodicMaintenanceEvaluation {
  final VehicleMaintenanceConfigModel config;
  final PeriodicMaintenanceExecution? lastExecution;
  final int? currentOdometerKm;
  final int? nextDueKm;
  final DateTime? nextDueDate;
  final int? remainingKm;
  final int overdueKm;
  final int? remainingDays;
  final int overdueDays;

  /// نسبة الاستهلاك المرئية محصورة بين 0.0 و 1.0
  final double visualProgress;

  /// نسبة الاستهلاك الفعلية (قد تتجاوز 100 عند التجاوز)
  final double rawProgressPercent;

  final PeriodicMaintenanceStatus status;

  /// سبب الاستحقاق عند الصيانة المشتركة (المسافة / الوقت / المسافة والوقت)
  final String? dueReason;

  const PeriodicMaintenanceEvaluation({
    required this.config,
    this.lastExecution,
    this.currentOdometerKm,
    this.nextDueKm,
    this.nextDueDate,
    this.remainingKm,
    this.overdueKm = 0,
    this.remainingDays,
    this.overdueDays = 0,
    required this.visualProgress,
    required this.rawProgressPercent,
    required this.status,
    this.dueReason,
  });

  bool get hasHistory => lastExecution != null;

  int get progressPercentInt => (visualProgress * 100).round().clamp(0, 100);

  String get cycleKey =>
      lastExecution != null ? lastExecution!.recordId : 'initial';
}
