class AppUser {
  final String id;

  /// Login name. (Older accounts that were created with only an e-mail use the
  /// e-mail here.)
  String username;
  String hash;
  String salt;
  String role; // 'Admin', 'GM' or 'Pending' (signed up, waiting for the Admin)
  DateTime createdAt;

  /// Profile details given at sign-up.
  String fullName;
  String email;
  String phone;

  /// Role asked for at sign-up ('Admin' or 'GM'); the Admin grants it on approval.
  String requestedRole;

  AppUser({
    required this.id,
    required this.username,
    required this.hash,
    required this.salt,
    required this.role,
    required this.createdAt,
    this.fullName = '',
    this.email = '',
    this.phone = '',
    this.requestedRole = '',
  });

  bool get isAdmin => role == 'Admin';
  bool get isPending => role == 'Pending';

  /// Name to show in lists: the real name when known, else the login name.
  String get displayName => fullName.trim().isEmpty ? username : fullName.trim();

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'hash': hash,
        'salt': salt,
        'role': role,
        'createdAt': createdAt.toIso8601String(),
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'requestedRole': requestedRole,
      };

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'] as String,
        username: j['username'] as String,
        hash: j['hash'] as String,
        salt: j['salt'] as String,
        role: j['role'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        fullName: (j['fullName'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        requestedRole: (j['requestedRole'] ?? '') as String,
      );
}

class RawMaterial {
  /// Who entered this record (login name / email of the Admin or GM).
  String by;
  final String id;
  String name;
  double qtyKg;
  double pricePerKg;

  RawMaterial({
    this.by = '',
    required this.id,
    required this.name,
    required this.qtyKg,
    required this.pricePerKg,
  });

  double get value => qtyKg * pricePerKg;

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'qtyKg': qtyKg, 'pricePerKg': pricePerKg};

  factory RawMaterial.fromJson(Map<String, dynamic> j) => RawMaterial(
        by: (j['by'] ?? '') as String,
        id: j['id'] as String,
        name: j['name'] as String,
        qtyKg: (j['qtyKg'] as num).toDouble(),
        pricePerKg: (j['pricePerKg'] as num).toDouble(),
      );
}

class Customer {
  /// Who entered this record (login name / email of the Admin or GM).
  String by;
  final String id;
  String name;
  String phone;
  String address;

  Customer({
    this.by = '',
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
  });

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'phone': phone, 'address': address};

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(
        by: (j['by'] ?? '') as String,
        id: j['id'] as String,
        name: j['name'] as String,
        phone: (j['phone'] ?? '') as String,
        address: (j['address'] ?? '') as String,
      );
}

class Production {
  /// Who entered this record (login name / email of the Admin or GM).
  String by;
  final String id;
  DateTime date;
  String article;
  String machine;
  int totalPairs;
  int acceptedPairs;
  int defectivePairs;

  /// Accepted pairs are moved to finished stock exactly once, when saved.
  bool transferred;

  Production({
    this.by = '',
    required this.id,
    required this.date,
    required this.article,
    required this.machine,
    required this.totalPairs,
    required this.acceptedPairs,
    required this.defectivePairs,
    this.transferred = true,
  });

  double get qualityRate =>
      totalPairs == 0 ? 0 : acceptedPairs * 100.0 / totalPairs;

  Map<String, dynamic> toJson() => {
        'by': by,
        'id': id,
        'date': date.toIso8601String(),
        'article': article,
        'machine': machine,
        'totalPairs': totalPairs,
        'acceptedPairs': acceptedPairs,
        'defectivePairs': defectivePairs,
        'transferred': transferred,
      };

  factory Production.fromJson(Map<String, dynamic> j) => Production(
        by: (j['by'] ?? '') as String,
        id: j['id'] as String,
        date: DateTime.parse(j['date'] as String),
        article: j['article'] as String,
        machine: j['machine'] as String,
        totalPairs: j['totalPairs'] as int,
        acceptedPairs: j['acceptedPairs'] as int,
        defectivePairs: j['defectivePairs'] as int,
        transferred: (j['transferred'] ?? true) as bool,
      );
}

class Order {
  /// Who entered this record (login name / email of the Admin or GM).
  String by;
  final String id;
  String customerId;
  String customerName;
  String article;
  int pairs;
  double amount;
  DateTime date;

  Order({
    this.by = '',
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.article,
    required this.pairs,
    required this.amount,
    required this.date,
  });

  Map<String, dynamic> toJson() => {
        'by': by,
        'id': id,
        'customerId': customerId,
        'customerName': customerName,
        'article': article,
        'pairs': pairs,
        'amount': amount,
        'date': date.toIso8601String(),
      };

  factory Order.fromJson(Map<String, dynamic> j) => Order(
        by: (j['by'] ?? '') as String,
        id: j['id'] as String,
        customerId: j['customerId'] as String,
        customerName: j['customerName'] as String,
        article: j['article'] as String,
        pairs: j['pairs'] as int,
        amount: (j['amount'] as num).toDouble(),
        date: DateTime.parse(j['date'] as String),
      );
}

class Dispatch {
  /// Who entered this record (login name / email of the Admin or GM).
  String by;
  final String id;
  String invoiceNo;
  String tracking;
  DateTime date;
  String customerId;
  String customerName;
  String article;
  int pairs;
  double amount;
  String? orderId;

  Dispatch({
    this.by = '',
    required this.id,
    required this.invoiceNo,
    required this.tracking,
    required this.date,
    required this.customerId,
    required this.customerName,
    required this.article,
    required this.pairs,
    required this.amount,
    this.orderId,
  });

  Map<String, dynamic> toJson() => {
        'by': by,
        'id': id,
        'invoiceNo': invoiceNo,
        'tracking': tracking,
        'date': date.toIso8601String(),
        'customerId': customerId,
        'customerName': customerName,
        'article': article,
        'pairs': pairs,
        'amount': amount,
        'orderId': orderId,
      };

  factory Dispatch.fromJson(Map<String, dynamic> j) => Dispatch(
        by: (j['by'] ?? '') as String,
        id: j['id'] as String,
        invoiceNo: j['invoiceNo'] as String,
        tracking: j['tracking'] as String,
        date: DateTime.parse(j['date'] as String),
        customerId: j['customerId'] as String,
        customerName: j['customerName'] as String,
        article: j['article'] as String,
        pairs: j['pairs'] as int,
        amount: (j['amount'] as num).toDouble(),
        orderId: j['orderId'] as String?,
      );
}

/// One article on a multi-article order.
class OrderLine {
  final String article;
  final int pairs;
  final double amount;
  const OrderLine({required this.article, required this.pairs, required this.amount});
}

/// One item (product line) on a multi-item invoice.
class DispatchLine {
  final String article;
  final int pairs;
  final double amount;
  final String? orderId;
  const DispatchLine({required this.article, required this.pairs, required this.amount, this.orderId});
}

/// Manual finished-stock change (opening stock, correction, damage...).
/// [pairs] is signed: positive adds stock, negative removes it.
class StockAdjustment {
  /// Who entered this record (login name / email of the Admin or GM).
  String by;
  final String id;
  String article;
  int pairs;
  String note;
  DateTime date;

  StockAdjustment({
    this.by = '',
    required this.id,
    required this.article,
    required this.pairs,
    this.note = '',
    required this.date,
  });

  Map<String, dynamic> toJson() => {
        'by': by,
        'id': id,
        'article': article,
        'pairs': pairs,
        'note': note,
        'date': date.toIso8601String(),
      };

  factory StockAdjustment.fromJson(Map<String, dynamic> j) => StockAdjustment(
        by: (j['by'] ?? '') as String,
        id: j['id'] as String,
        article: j['article'] as String,
        pairs: j['pairs'] as int,
        note: (j['note'] ?? '') as String,
        date: DateTime.parse(j['date'] as String),
      );
}

class StockItem {
  final String name;
  final int pairs; // available now
  final int produced; // accepted pairs from production
  final int adjusted; // manual +/-
  final int dispatched;
  const StockItem(this.name, this.pairs,
      {this.produced = 0, this.adjusted = 0, this.dispatched = 0});
}
