/// التصنيفات الموحدة لأعمال الصيانة في تطبيق My Cars
/// تُستخدم كمرجع واحد في نموذج الإضافة/التعديل والأعمال الإضافية والتقارير
class MaintenanceCategories {
  MaintenanceCategories._();

  static const String oilChange = 'تغيير زيت المحرك';
  static const String oilFilter = 'تغيير فلتر الزيت';
  static const String airFilter = 'تغيير فلتر الهواء';
  static const String fuelFilter = 'تغيير فلتر الوقود';
  static const String acFilter = 'تغيير فلتر المكيف';
  static const String brakes = 'صيانة الفرامل';
  static const String tires = 'تغيير الإطارات';
  static const String battery = 'صيانة البطارية';
  static const String cooling = 'صيانة نظام التبريد';
  static const String transmission = 'صيانة ناقل الحركة';
  static const String periodicService = 'الصيانة الدورية';
  static const String mechanical = 'إصلاح ميكانيكي';
  static const String electrical = 'إصلاح كهربائي';
  static const String other = 'صيانة أخرى';

  static const List<String> all = [
    oilChange,
    oilFilter,
    airFilter,
    fuelFilter,
    acFilter,
    brakes,
    tires,
    battery,
    cooling,
    transmission,
    periodicService,
    mechanical,
    electrical,
    other,
  ];

  /// تطبيع اسم التصنيف القديم أو الإنجليزي إلى الاسم العربي المعتمد
  static String normalize(String? rawCategory) {
    if (rawCategory == null || rawCategory.trim().isEmpty) return other;
    final trimmed = rawCategory.trim();
    if (trimmed == 'oil_change') return oilChange;
    if (trimmed == 'oil_filter') return oilFilter;
    if (trimmed == 'air_filter') return airFilter;
    if (trimmed == 'ac_filter') return acFilter;
    if (trimmed == 'brakes') return brakes;
    if (trimmed == 'tires') return tires;
    if (trimmed == 'battery') return battery;
    if (trimmed == 'periodic_service') return periodicService;
    if (all.contains(trimmed)) return trimmed;
    return other;
  }

  /// التحقق مما إذا كان التصنيف أو العنوان يمثل تغيير زيت المحرك
  static bool isOilChangeCategory(String category, {String? title}) {
    return category == 'oil_change' ||
        category == oilChange ||
        (title != null && title.contains('تغيير زيت'));
  }
}
