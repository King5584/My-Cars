import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/currency_constants.dart';
import '../../../../data/repositories/settings_repository.dart';

/// مخزن حالة العملة المختارة للتطبيق مع الحفظ الدائم في قاعدة البيانات
class AppCurrencyNotifier extends AsyncNotifier<AppCurrency> {
  static const _currencyKey = 'default_currency';

  @override
  Future<AppCurrency> build() async {
    try {
      final settingsRepo = ref.watch(settingsRepositoryProvider);
      final savedCode = await settingsRepo.getSetting(_currencyKey);
      return AppCurrency.fromCode(savedCode);
    } catch (_) {
      return AppCurrency.sar;
    }
  }

  /// تغيير عملة التطبيق وحفظها في قاعدة البيانات المحلية
  Future<void> setCurrency(AppCurrency currency) async {
    state = AsyncValue.data(currency);
    try {
      final settingsRepo = ref.read(settingsRepositoryProvider);
      await settingsRepo.setSetting(_currencyKey, currency.code);
    } catch (_) {}
  }
}

/// موفر حالة العملة الحالية للتطبيق
final appCurrencyProvider =
    AsyncNotifierProvider<AppCurrencyNotifier, AppCurrency>(
  AppCurrencyNotifier.new,
);

/// موفر مباشر لرمز العملة الحالية (مثل "ر.س" أو "ر.ي") للتحديث الفوري في الواجهات
final currencySymbolProvider = Provider<String>((ref) {
  final currencyAsync = ref.watch(appCurrencyProvider);
  return currencyAsync.maybeWhen(
    data: (c) => c.symbol,
    orElse: () => 'ر.س',
  );
});
