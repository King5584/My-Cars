/// ثوابت العملات المدعومة في تطبيق My Cars
enum AppCurrency {
  sar(
    code: 'SAR',
    symbol: 'ر.س',
    nameAr: 'ريال سعودي',
  ),
  yer(
    code: 'YER',
    symbol: 'ر.ي',
    nameAr: 'ريال يمني',
  );

  final String code;
  final String symbol;
  final String nameAr;

  const AppCurrency({
    required this.code,
    required this.symbol,
    required this.nameAr,
  });

  /// الاسم المعروض كاملاً مع الرمز، مثل: ريال سعودي (ر.س)
  String get displayName => '$nameAr ($symbol)';

  /// الحصول على العملة من الرمز أو الكود
  static AppCurrency fromCode(String? code) {
    if (code == null) return AppCurrency.sar;
    final upper = code.trim().toUpperCase();
    if (upper == 'YER' || upper == 'ر.ي') {
      return AppCurrency.yer;
    }
    return AppCurrency.sar;
  }
}
