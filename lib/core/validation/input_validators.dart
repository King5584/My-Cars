/// أدوات التحقق من المدخلات وصحتها وفق قواعد العمل (Business Rules)
class InputValidators {
  InputValidators._();

  /// التحقق من اسم المستخدم
  static String? validateUserName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'يرجى إدخال اسم المستخدم للبدء';
    }
    if (value.trim().length < 2) {
      return 'يجب أن يتكون الاسم من حرفين على الأقل';
    }
    return null;
  }

  /// التحقق من اسم السيارة
  static String? validateVehicleNickname(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'يرجى إدخال اسم مميز للسيارة';
    }
    return null;
  }

  /// التحقق من قراءة العداد
  static String? validateOdometer(String? value, {int? previousReading}) {
    if (value == null || value.trim().isEmpty) {
      return 'يرجى إدخال قراءة العداد';
    }
    final number = int.tryParse(value.replaceAll(',', '').trim());
    if (number == null || number < 0) {
      return 'يرجى إدخال رقم صحيح غير سالب';
    }
    if (previousReading != null && number < previousReading) {
      return 'القراءة المدخلة أقل من القراءة المسجلة سابقاً ($previousReading كم)';
    }
    return null;
  }

  /// التحقق من فترة تغيير الزيت
  static String? validateOilInterval(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'يرجى إدخال فترة تغيير الزيت بالكيلومترات';
    }
    final number = int.tryParse(value.replaceAll(',', '').trim());
    if (number == null || number <= 0) {
      return 'يجب أن تكون الفترة أكبر من الصفر (مثلاً: 5000 أو 10000)';
    }
    return null;
  }
}
