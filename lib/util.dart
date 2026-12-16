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

final Random _rnd = Random();
String uid() =>
    '${DateTime.now().microsecondsSinceEpoch}${_rnd.nextInt(9999).toString().padLeft(4, '0')}';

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
