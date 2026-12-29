import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

class Formatters {
  static final NumberFormat _inr = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final NumberFormat _inrCompact = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  static String money(num value, {bool decimals = true}) =>
      decimals ? _inr.format(value) : _inrCompact.format(value);

  static String date(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    try {
      final dt = DateTime.parse(raw);
      return DateFormat('dd MMM yyyy').format(dt);
    } catch (_) {
      return raw;
    }
  }

  static String monthLabel(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    try {
      final normalized = raw.length == 7 ? '$raw-01' : raw;
      return DateFormat('MMM yyyy').format(DateTime.parse(normalized));
    } catch (_) {
      return raw;
    }
  }

  static String time12h(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    try {
      final parts = raw.split(':');
      final hour = int.parse(parts[0]);
      final minute = int.parse(parts[1]);
      final dt = DateTime(2026, 1, 1, hour, minute);
      return DateFormat('hh:mm a').format(dt);
    } catch (_) {
      return raw;
    }
  }

  static String dateTime(String? raw) {
    if (raw == null || raw.isEmpty) return '—';
    try {
      return DateFormat('dd MMM, hh:mm a').format(DateTime.parse(raw));
    } catch (_) {
      return raw;
    }
  }

  static String ymd(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);
  static String ym(DateTime dt) => DateFormat('yyyy-MM').format(dt);

  static Future<bool> callPhone(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri(scheme: 'tel', path: clean);
    if (await canLaunchUrl(uri)) {
      return launchUrl(uri);
    }
    return false;
  }

  static Future<bool> openWhatsApp(String phone, String message) async {
    var digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) digits = '91$digits';
    final uri = Uri.parse(
      'https://wa.me/$digits?text=${Uri.encodeComponent(message)}',
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
