/// ثوابت وقائمة الشركات المصنعة للسيارات وشعاراتها
class CarManufacturer {
  final String name;
  final String nameEn;
  final String logoAsset;
  final List<String> aliases;

  const CarManufacturer({
    required this.name,
    required this.nameEn,
    required this.logoAsset,
    this.aliases = const [],
  });
}

class ManufacturerConstants {
  ManufacturerConstants._();

  static const String defaultLogoAsset = 'assets/images/logos/other.png';

  static const List<CarManufacturer> manufacturers = [
    // 1. العلامات الأكثر انتشاراً
    CarManufacturer(
      name: 'تويوتا',
      nameEn: 'Toyota',
      logoAsset: 'assets/images/logos/toyota.png',
      aliases: ['toyota', 'تويوتا', 'كامري', 'كورولا', 'لاندكروزر', 'يارس'],
    ),
    CarManufacturer(
      name: 'هيونداي',
      nameEn: 'Hyundai',
      logoAsset: 'assets/images/logos/hyundai.png',
      aliases: ['hyundai', 'هيونداي', 'هيونداى', 'سوناتا', 'النترا', 'توسان', 'أكسنت'],
    ),
    CarManufacturer(
      name: 'فورد',
      nameEn: 'Ford',
      logoAsset: 'assets/images/logos/ford.png',
      aliases: ['ford', 'فورد', 'اكسبلورر', 'تورس', 'f150', 'f-150', 'موستنج'],
    ),
    CarManufacturer(
      name: 'شفروليه',
      nameEn: 'Chevrolet',
      logoAsset: 'assets/images/logos/chevrolet.png',
      aliases: ['chevrolet', 'chevy', 'شفروليه', 'شيفروليه', 'شفر', 'تاهو', 'كابرس', 'سلفرادو', 'ماليبو'],
    ),
    CarManufacturer(
      name: 'نيسان',
      nameEn: 'Nissan',
      logoAsset: 'assets/images/logos/nissan.png',
      aliases: ['nissan', 'نيسان', 'باترول', 'صني', 'التيما', 'ماكسيما'],
    ),
    CarManufacturer(
      name: 'كيا',
      nameEn: 'Kia',
      logoAsset: 'assets/images/logos/kia.png',
      aliases: ['kia', 'كيا', 'سبورتاج', 'سيراتو', 'كي5', 'k5', 'سورينتو'],
    ),
    CarManufacturer(
      name: 'هوندا',
      nameEn: 'Honda',
      logoAsset: 'assets/images/logos/honda.png',
      aliases: ['honda', 'هوندا', 'اكورد', 'أكورد', 'سيفيك', 'cr-v', 'crv'],
    ),
    CarManufacturer(
      name: 'مرسيدس',
      nameEn: 'Mercedes-Benz',
      logoAsset: 'assets/images/logos/mercedes.png',
      aliases: ['mercedes', 'mercedes-benz', 'مرسيدس', 'مرسيدس بنز', 'مرسيدس-بنز', 'amg', 'اي ام جي'],
    ),
    CarManufacturer(
      name: 'بي إم دبليو',
      nameEn: 'BMW',
      logoAsset: 'assets/images/logos/bmw.png',
      aliases: ['bmw', 'بي إم دبليو', 'بي ام دبليو', 'بي ام', 'بي إم'],
    ),
    CarManufacturer(
      name: 'لكزس',
      nameEn: 'Lexus',
      logoAsset: 'assets/images/logos/lexus.png',
      aliases: ['lexus', 'لكزس', 'لكسز', 'ال اس', 'es350', 'lx600', 'lx570'],
    ),
    CarManufacturer(
      name: 'جي إم سي',
      nameEn: 'GMC',
      logoAsset: 'assets/images/logos/gmc.png',
      aliases: ['gmc', 'جي إم سي', 'جي ام سي', 'جمس', 'يوكن', 'سييرا'],
    ),
    CarManufacturer(
      name: 'مازدا',
      nameEn: 'Mazda',
      logoAsset: 'assets/images/logos/mazda.png',
      aliases: ['mazda', 'مازدا', 'cx9', 'cx5', 'cx30', 'مازدا 6'],
    ),
    CarManufacturer(
      name: 'ميتسوبيشي',
      nameEn: 'Mitsubishi',
      logoAsset: 'assets/images/logos/mitsubishi.png',
      aliases: ['mitsubishi', 'ميتسوبيشي', 'متسوبيشي', 'باجيرو', 'لانسر', 'اوتلاندر'],
    ),
    CarManufacturer(
      name: 'جيب',
      nameEn: 'Jeep',
      logoAsset: 'assets/images/logos/jeep.png',
      aliases: ['jeep', 'جيب', 'رانجلر', 'جراند شيروكي', 'شيروكي'],
    ),
    CarManufacturer(
      name: 'دودج',
      nameEn: 'Dodge',
      logoAsset: 'assets/images/logos/dodge.png',
      aliases: ['dodge', 'دودج', 'دوج', 'تشارجر', 'تشالنجر', 'دورانجو'],
    ),
    CarManufacturer(
      name: 'رام',
      nameEn: 'RAM',
      logoAsset: 'assets/images/logos/ram.png',
      aliases: ['ram', 'رام', 'دودج رام', 'dodge ram', 'ram 1500'],
    ),
    CarManufacturer(
      name: 'كاديلاك',
      nameEn: 'Cadillac',
      logoAsset: 'assets/images/logos/cadillac.png',
      aliases: ['cadillac', 'كاديلاك', 'كادلك', 'اسكاليد', 'ct5', 'xt5'],
    ),
    CarManufacturer(
      name: 'لاند روفر',
      nameEn: 'Land Rover',
      logoAsset: 'assets/images/logos/land-rover.png',
      aliases: ['land rover', 'land-rover', 'range rover', 'لاند روفر', 'لاندروفر', 'رنج روفر', 'رينج روفر', 'ديفندر', 'defender'],
    ),
    CarManufacturer(
      name: 'بورشه',
      nameEn: 'Porsche',
      logoAsset: 'assets/images/logos/porsche.png',
      aliases: ['porsche', 'بورشه', 'بورش', 'كايين', 'باناميرا', 'ماكان', '911'],
    ),
    CarManufacturer(
      name: 'أودي',
      nameEn: 'Audi',
      logoAsset: 'assets/images/logos/audi.png',
      aliases: ['audi', 'أودي', 'اودي', 'a6', 'a8', 'q7', 'q8'],
    ),
    CarManufacturer(
      name: 'فولكسواجن',
      nameEn: 'Volkswagen',
      logoAsset: 'assets/images/logos/volkswagen.png',
      aliases: ['volkswagen', 'vw', 'فولكسواجن', 'فولكس فاجن', 'فولكسفاغن', 'فولكس', 'طوارق', 'تيجوان', 'جولف'],
    ),
    CarManufacturer(
      name: 'جينيسيس',
      nameEn: 'Genesis',
      logoAsset: 'assets/images/logos/genesis.png',
      aliases: ['genesis', 'جينيسيس', 'جنسيس', 'g80', 'gv80', 'g70'],
    ),
    CarManufacturer(
      name: 'إنفينيتي',
      nameEn: 'Infiniti',
      logoAsset: 'assets/images/logos/infiniti.png',
      aliases: ['infiniti', 'إنفينيتي', 'انفينيتي', 'qx80', 'qx60', 'q50'],
    ),
    CarManufacturer(
      name: 'شانجان',
      nameEn: 'Changan',
      logoAsset: 'assets/images/logos/changan.png',
      aliases: ['changan', 'شانجان', 'تشانجان', 'cs95', 'cs85', 'cs75', 'uni-k', 'uni-v'],
    ),
    CarManufacturer(
      name: 'هافال',
      nameEn: 'Haval',
      logoAsset: 'assets/images/logos/haval.png',
      aliases: ['haval', 'هافال', 'h6', 'h9', 'جوليان', 'دارجو'],
    ),
    CarManufacturer(
      name: 'جيلي',
      nameEn: 'Geely',
      logoAsset: 'assets/images/logos/geely.png',
      aliases: ['geely', 'جيلي', 'كولراي', 'مونجارو', 'ازكارا', 'توغيلا'],
    ),
    CarManufacturer(
      name: 'شيري',
      nameEn: 'Chery',
      logoAsset: 'assets/images/logos/chery.png',
      aliases: ['chery', 'شيري', 'تيجو', 'اريزو', 'tiggo', 'arrizo'],
    ),
    CarManufacturer(
      name: 'إم جي',
      nameEn: 'MG',
      logoAsset: 'assets/images/logos/mg.png',
      aliases: ['mg', 'إم جي', 'ام جي', 'امجي', 'mg6', 'rx8', 'zs'],
    ),
    CarManufacturer(
      name: 'بي واي دي',
      nameEn: 'BYD',
      logoAsset: 'assets/images/logos/byd.png',
      aliases: ['byd', 'بي واي دي', 'بي واى دي', 'هان', 'تانغ', 'اتلانتس'],
    ),
    CarManufacturer(
      name: 'سوزوكي',
      nameEn: 'Suzuki',
      logoAsset: 'assets/images/logos/suzuki.png',
      aliases: ['suzuki', 'سوزوكي', 'جيميني', 'سويفت', 'ديزاير', 'فيتارا'],
    ),
    CarManufacturer(
      name: 'إيسوزو',
      nameEn: 'Isuzu',
      logoAsset: 'assets/images/logos/isuzu.png',
      aliases: ['isuzu', 'إيسوزو', 'ايسوزو', 'ديماكس', 'd-max', 'dmax', 'ام يو اكس'],
    ),
    CarManufacturer(
      name: 'سوبارو',
      nameEn: 'Subaru',
      logoAsset: 'assets/images/logos/subaru.png',
      aliases: ['subaru', 'سوبارو', 'امبريزا', 'فورستر', 'outback', 'wrx'],
    ),
    CarManufacturer(
      name: 'تسلا',
      nameEn: 'Tesla',
      logoAsset: 'assets/images/logos/tesla.png',
      aliases: ['tesla', 'تسلا', 'تيسلا', 'model 3', 'model y', 'model s', 'model x'],
    ),
    CarManufacturer(
      name: 'فولفو',
      nameEn: 'Volvo',
      logoAsset: 'assets/images/logos/volvo.png',
      aliases: ['volvo', 'فولفو', 'xc90', 'xc60', 'xc40'],
    ),
    CarManufacturer(
      name: 'جاكوار',
      nameEn: 'Jaguar',
      logoAsset: 'assets/images/logos/jaguar.png',
      aliases: ['jaguar', 'جاكوار', 'جاغوار', 'f-pace', 'f pace', 'xe', 'xf'],
    ),
    CarManufacturer(
      name: 'لينكولن',
      nameEn: 'Lincoln',
      logoAsset: 'assets/images/logos/lincoln.png',
      aliases: ['lincoln', 'لينكولن', 'لينكون', 'نافيجيتور', 'navigator', 'أفياتور'],
    ),
    CarManufacturer(
      name: 'كرايسلر',
      nameEn: 'Chrysler',
      logoAsset: 'assets/images/logos/chrysler.png',
      aliases: ['chrysler', 'كرايسلر', 'كريسلر', 'c300', '300c'],
    ),
    CarManufacturer(
      name: 'رينو',
      nameEn: 'Renault',
      logoAsset: 'assets/images/logos/renault.png',
      aliases: ['renault', 'رينو', 'داستر', 'ميغان', 'كوليوس'],
    ),
    CarManufacturer(
      name: 'بيجو',
      nameEn: 'Peugeot',
      logoAsset: 'assets/images/logos/peugeot.png',
      aliases: ['peugeot', 'بيجو', '3008', '5008', '508', '208'],
    ),
    CarManufacturer(
      name: 'سكودا',
      nameEn: 'Skoda',
      logoAsset: 'assets/images/logos/skoda.png',
      aliases: ['skoda', 'škoda', 'سكودا', 'اوكتافيا', 'كودياك'],
    ),
    CarManufacturer(
      name: 'فيات',
      nameEn: 'Fiat',
      logoAsset: 'assets/images/logos/fiat.png',
      aliases: ['fiat', 'فيات', '500', 'تيبو'],
    ),
    CarManufacturer(
      name: 'أخرى',
      nameEn: 'Other',
      logoAsset: 'assets/images/logos/other.png',
      aliases: ['أخرى', 'اخرى', 'other', 'custom', 'مخصص'],
    ),
  ];

  /// معالجة وتوحيد النصوص العربية والإنجليزية للمقارنة الدقيقة
  static String _normalize(String text) {
    var s = text.trim().toLowerCase();
    // إزالة علامات التشكيل
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    // توحيد الألفات والهمزات
    s = s.replaceAll(RegExp(r'[أإآ]'), 'ا');
    s = s.replaceAll('ة', 'ه');
    s = s.replaceAll('ى', 'ي');
    // إزالة الفواصل والشرطات لتسهيل التطابق
    s = s.replaceAll(RegExp(r'[-_\s]+'), ' ');
    return s.trim();
  }

  /// البحث عن شعار الشركة المصنعة بناءً على الاسم المدخل (عربي أو إنجليزي أو مرادفات)
  static String? getLogoForManufacturer(String? manufacturer) {
    if (manufacturer == null || manufacturer.trim().isEmpty) return null;
    final query = _normalize(manufacturer);

    // 1. التطابق التام مع الاسم العربي أو الإنجليزي أو المرادفات
    for (final m in manufacturers) {
      if (_normalize(m.name) == query ||
          _normalize(m.nameEn) == query ||
          m.aliases.any((alias) => _normalize(alias) == query)) {
        return m.logoAsset;
      }
    }

    // 2. التطابق الجزئي (إذا احتوى الاسم على اسم الشركة أو أحد مرادفاتها)
    for (final m in manufacturers) {
      if (m.name == 'أخرى') continue;
      final normName = _normalize(m.name);
      final normEn = _normalize(m.nameEn);

      if (query.contains(normName) ||
          query.contains(normEn) ||
          m.aliases.any((alias) {
            final normAlias = _normalize(alias);
            return normAlias.length >= 3 && query.contains(normAlias);
          })) {
        return m.logoAsset;
      }
    }

    return defaultLogoAsset;
  }

  /// إيجاد اسم الشركة المصنعة من القائمة أو إرجاع 'أخرى'
  static String? matchManufacturerName(String? manufacturer) {
    if (manufacturer == null || manufacturer.trim().isEmpty) return null;
    final query = _normalize(manufacturer);

    // 1. تطابق تام
    for (final m in manufacturers) {
      if (_normalize(m.name) == query ||
          _normalize(m.nameEn) == query ||
          m.aliases.any((alias) => _normalize(alias) == query)) {
        return m.name;
      }
    }

    // 2. تطابق جزئي
    for (final m in manufacturers) {
      if (m.name == 'أخرى') continue;
      final normName = _normalize(m.name);
      final normEn = _normalize(m.nameEn);

      if (query.contains(normName) ||
          query.contains(normEn) ||
          m.aliases.any((alias) {
            final normAlias = _normalize(alias);
            return normAlias.length >= 3 && query.contains(normAlias);
          })) {
        return m.name;
      }
    }

    return 'أخرى';
  }
}
