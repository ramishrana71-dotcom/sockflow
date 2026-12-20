import 'dart:math';

/// Single source of truth for the dozen <-> pair conversion.
const int pairsPerDozen = 12;

int dozenToPairs(num dozen) => (dozen * pairsPerDozen).round();
double pairsToDozen(num pairs) => pairs / pairsPerDozen;

double? parseNum(String? s) {
  if (s == null) return null;
  return double.tryParse(s.trim().replaceAll(',', ''));
}

String fmtDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _group(String digits) {
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) b.write(',');
    b.write(digits[i]);
  }
  return b.toString();
}

String fmtInt(num n) {
  final neg = n < 0;
  final s = _group(n.abs().round().toString());
  return neg ? '-$s' : s;
}

String fmtMoney(num n) {
  final neg = n < 0;
  final parts = n.abs().toStringAsFixed(2).split('.');
  return '${neg ? '-' : ''}Rs. ${_group(parts[0])}.${parts[1]}';
}

/// 12.0 -> "12", 2.5 -> "2.5"
String trimNum(num n) {
  final s = n.toStringAsFixed(2);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

final Random _rnd = Random.secure();

/// A random UUID (v4). The Supabase tables use `uuid` primary keys, so ids made
/// on the phone / browser must be real UUIDs, not just numbers.
String uid() {
  final b = List<int>.generate(16, (_) => _rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // version 4
  b[8] = (b[8] & 0x3f) | 0x80; // variant
  String h(int from, int to) =>
      b.sublist(from, to).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h(0, 4)}-${h(4, 6)}-${h(6, 8)}-${h(8, 10)}-${h(10, 16)}';
}

String normKey(String s) => s.trim().toLowerCase();

/// 0..4 password strength (length, mixed case, digit, symbol).
int passwordScore(String p) {
  if (p.isEmpty) return 0;
  var score = 0;
  if (p.length >= 6) score++;
  if (p.length >= 10) score++;
  if (RegExp(r'[a-z]').hasMatch(p) && RegExp(r'[A-Z]').hasMatch(p)) score++;
  if (RegExp(r'\d').hasMatch(p) && RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
  return score.clamp(0, 4).toInt();
}

// ----------------------------------------------------------- sign-up fields
final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final RegExp _usernameRe = RegExp(r'^[A-Za-z0-9_.]{3,20}$');

/// Each returns an error message, or null when the value is fine.
String? emailError(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return 'Enter your email';
  return _emailRe.hasMatch(t) ? null : 'Enter a valid email address';
}

String? usernameError(String? v) {
  final t = (v ?? '').trim();
  if (t.isEmpty) return 'Choose a username';
  return _usernameRe.hasMatch(t)
      ? null
      : '3-20 characters: letters, numbers, "_" or "."';
}

/// Phone: optional leading "+", 7-15 digits; spaces, dashes and brackets are ignored.
String? phoneError(String? v) {
  final t = (v ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
  if (t.isEmpty) return 'Enter your phone number';
  return RegExp(r'^\+?\d{7,15}$').hasMatch(t) ? null : 'Enter a valid phone number';
}
