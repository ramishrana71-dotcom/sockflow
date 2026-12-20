import 'package:sockflow_app/models.dart';
import 'package:sockflow_app/remote.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/util.dart';

/// The "server": shared by every device (FakeRemote) that connects to it.
class FakeServer {
  final accounts = <String, _Acct>{}; // email -> account
  final materials = <RawMaterial>[];
  final customers = <Customer>[];
  final productions = <Production>[];
  final orders = <Order>[];
  final dispatches = <Dispatch>[];
  final adjustments = <StockAdjustment>[];
  final activity = <String>[];
  String businessName = 'GTA TEXTILES';
  int seq = 0;
  int calls = 0;
}

class _Acct {
  final String id;
  final String password;
  String role;
  final String name;
  final String username;
  final String phone;
  _Acct(this.id, this.password, this.role, {this.name = '', this.username = '', this.phone = ''});
}

/// One device talking to [FakeServer] (mimics SupabaseRemote's rules).
class FakeRemote implements Remote {
  final FakeServer s;
  String? _email;
  FakeRemote(this.s);

  AppUser _u(String email) => AppUser(
      id: s.accounts[email]!.id,
      username: s.accounts[email]!.username.isEmpty ? email : s.accounts[email]!.username,
      hash: '',
      salt: '',
      role: s.accounts[email]!.role,
      createdAt: DateTime(2026, 12, 16),
      fullName: s.accounts[email]!.name,
      email: email,
      phone: s.accounts[email]!.phone);

  @override
  Future<AppUser?> restoreSession() async => _email == null ? null : _u(_email!);

  @override
  Future<bool> adminExists() async => s.accounts.values.any((a) => a.role == 'Admin');

  @override
  Future<bool> usernameAvailable(String username) async =>
      !s.accounts.values.any((a) => normKey(a.username) == normKey(username));

  @override
  Future<AppUser> signIn(String login, String password) async {
    var email = login;
    if (!login.contains('@')) {
      final hit = s.accounts.entries.where((e) => normKey(e.value.username) == normKey(login));
      if (hit.isEmpty) throw AuthFailed('Invalid username or password.');
      email = hit.first.key;
    }
    final a = s.accounts[email];
    if (a == null || a.password != password) throw AuthFailed('Invalid username or password.');
    if (a.role == 'Pending') throw RuleError('Your account is waiting for Admin approval.');
    _email = email;
    return _u(email);
  }

  @override
  Future<AppUser> signUp(SignUpData d) async {
    if (s.accounts.containsKey(d.email)) throw RuleError('This email is already registered.');
    final first = !s.accounts.values.any((a) => a.role == 'Admin');
    s.accounts[d.email] = _Acct(uid(), d.password, first ? 'Admin' : 'Pending',
        name: d.name, username: d.username, phone: d.phone);
    if (first) _email = d.email; // Pending accounts are signed out again
    return _u(d.email);
  }

  @override
  Future<void> approveUser(String id) async {
    if (s.accounts[_email]?.role != 'Admin') throw RuleError('Only the Admin can do this.');
    for (final a in s.accounts.values) {
      if (a.id == id && a.role == 'Pending') a.role = 'GM';
    }
  }

  @override
  Future<void> signOut() async => _email = null;

  @override
  Future<void> createStaff(SignUpData d) async {
    if (s.accounts[_email]?.role != 'Admin') throw RuleError('Only the Admin can do this.');
    if (s.accounts.containsKey(d.email)) throw RuleError('This email is already registered.');
    s.accounts[d.email] = _Acct(uid(), d.password, 'GM', name: d.name, username: d.username, phone: d.phone);
  }

  @override
  Future<void> removeUser(String id) async =>
      s.accounts.removeWhere((_, a) => a.id == id && a.role != 'Admin');

  @override
  Future<RemoteData> loadAll({required bool includeUsers}) async {
    s.calls++;
    return RemoteData(
      users: includeUsers ? [for (final e in s.accounts.keys) _u(e)] : [],
      materials: List.of(s.materials),
      customers: List.of(s.customers),
      productions: List.of(s.productions),
      orders: List.of(s.orders),
      dispatches: List.of(s.dispatches),
      adjustments: List.of(s.adjustments),
      activity: List.of(s.activity),
      businessName: s.businessName,
    );
  }

  void _up<T>(List<T> l, T x, String Function(T) id) {
    l.removeWhere((e) => id(e) == id(x));
    l.insert(0, x);
  }

  @override
  Future<void> saveMaterial(RawMaterial m) async => _up(s.materials, m, (e) => e.id);
  @override
  Future<void> deleteMaterial(String id) async => s.materials.removeWhere((e) => e.id == id);
  @override
  Future<void> saveCustomer(Customer c) async => _up(s.customers, c, (e) => e.id);
  @override
  Future<void> deleteCustomer(String id) async => s.customers.removeWhere((e) => e.id == id);
  @override
  Future<void> saveProduction(Production p) async => _up(s.productions, p, (e) => e.id);
  @override
  Future<void> deleteProduction(String id) async => s.productions.removeWhere((e) => e.id == id);
  @override
  Future<void> saveOrder(Order o) async => _up(s.orders, o, (e) => e.id);
  @override
  Future<void> deleteOrder(String id) async => s.orders.removeWhere((e) => e.id == id);
  @override
  Future<void> saveAdjustment(StockAdjustment a) async => _up(s.adjustments, a, (e) => e.id);

  @override
  Future<Dispatch> createDispatch({
    required String customerId,
    required String article,
    required int pairs,
    required double amount,
    required String tracking,
    required DateTime date,
    String? orderId,
  }) async {
    // Authoritative stock check, like the SQL function.
    final k = normKey(article);
    final stock = s.productions.where((p) => normKey(p.article) == k).fold(0, (a, p) => a + p.acceptedPairs) +
        s.adjustments.where((x) => normKey(x.article) == k).fold(0, (a, x) => a + x.pairs) -
        s.dispatches.where((d) => normKey(d.article) == k).fold(0, (a, d) => a + d.pairs);
    if (pairs > stock) throw RuleError('Insufficient stock: only $stock pairs of $article available.');
    final c = s.customers.firstWhere((c) => c.id == customerId);
    final d = Dispatch(
      id: uid(),
      invoiceNo: 'INV-SRV-${(++s.seq).toString().padLeft(4, '0')}',
      tracking: tracking,
      date: date,
      customerId: customerId,
      customerName: c.name,
      article: article,
      pairs: pairs,
      amount: amount,
      orderId: orderId,
    );
    s.dispatches.insert(0, d);
    return d;
  }

  @override
  Future<void> setBusinessName(String name) async => s.businessName = name;

  @override
  Future<void> log(String message) async => s.activity.insert(0, message);
}
