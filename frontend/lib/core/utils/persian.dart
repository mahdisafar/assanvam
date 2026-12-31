import 'package:intl/intl.dart';

abstract final class Persian {
  static const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
  static const englishDigits = '0123456789';
  static const arabicDigits = '٠١٢٣٤٥٦٧٨٩';

  static String digits(Object? value) {
    final input = value?.toString() ?? '';
    return input
        .replaceAllMapped(RegExp(r'[0-9٠-٩]'), (match) {
          final character = match.group(0)!;
          final englishIndex = englishDigits.indexOf(character);
          if (englishIndex >= 0) return persianDigits[englishIndex];
          return persianDigits[arabicDigits.indexOf(character)];
        })
        .replaceAll(',', '٬')
        .replaceAll('٫', '٫');
  }

  static String number(num? value) {
    if (value == null) return '—';
    return digits(NumberFormat.decimalPattern('fa_IR').format(value));
  }

  static String money(num? amount, {bool withUnit = true}) {
    final formatted = number(amount);
    return withUnit ? '$formatted تومان' : formatted;
  }

  static String date(DateTime? value) {
    if (value == null) return 'ثبت نشده';
    final local = value.toLocal();
    return digits(DateFormat('yyyy/MM/dd', 'fa_IR').format(local));
  }

  static String dateTime(DateTime? value) {
    if (value == null) return 'ثبت نشده';
    final local = value.toLocal();
    return digits(DateFormat('yyyy/MM/dd، HH:mm', 'fa_IR').format(local));
  }

  static String monthDate(DateTime? value) {
    if (value == null) return 'بدون سررسید';
    final local = value.toLocal();
    return digits(DateFormat('d MMMM yyyy', 'fa_IR').format(local));
  }

  static String normalizeDigits(Object? value) {
    final input = value?.toString() ?? '';
    return input.replaceAllMapped(RegExp(r'[0-9٠-٩]'), (match) {
      final character = match.group(0)!;
      final englishIndex = englishDigits.indexOf(character);
      if (englishIndex >= 0) return englishDigits[englishIndex];
      return englishDigits[arabicDigits.indexOf(character)];
    });
  }

  static int? parseInteger(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final normalized = normalizeDigits(value).replaceAll(RegExp(r'[,٬\s]'), '');
    return int.tryParse(normalized);
  }

  static String roleLabel(String? role) {
    return switch (role) {
      'applicant' => 'متقاضی',
      'officer' => 'کارشناس اعتبار',
      'manager' => 'مدیر اعتبارات',
      'reporter' => 'گزارش‌گر',
      _ => 'کاربر',
    };
  }

  static String loanId(int? id) => id == null ? '—' : digits(id);
}
