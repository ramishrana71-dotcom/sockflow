import 'package:sockflow_app/models.dart';
import 'package:sockflow_app/remote.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/util.dart';

/// One owner's factory data.
class FactoryData {
  final materials = <RawMaterial>[];
  final customers = <Customer>[];
  final productions = <Production>[];
  final orders = <Order>[];
  final dispatches = <Dispatch>[];
  final adjustments = <StockAdjustment>[];
  final activity = <String>[];
  String businessName = 'GTA TEXTILES';
}

/// The "server": shared by every device (FakeRemote) that connects to it.
/// Every owner has a separate [FactoryData], like the real database.
class FakeServer {
  final accounts = <String, _Acct>{}; // email -> account
  final _data = <String, FactoryData>{}; // owner id -> factory
  int seq = 0;
  int calls = 0;

  FactoryData factoryOf(String ownerId) => _data.putIfAbsent(ownerId, FactoryData.new);

  /// The factory of the owner with this username.
  FactoryData factoryOfOwner(String username) => factoryOf(
      accounts.values.firstWhere((a) => a.role == 'Admin' && normKey(a.username) == normKey(username)).id);

  List<String> get activity => [for (final d in _data.values) ...d.activity];
}

class _Acct {
  final String id;
  final String password;
  String role;
  final String name;
  final String username;
  final String phone;
  final String requested;
  String ownerId; // whose factory this login works in
  _Acct(this.id, this.password, this.role,
      {this.name = '', this.username = '', this.phone = '', this.requested = '', this.ownerId = ''});
}

/// One device talking to [FakeServer] (mimics SupabaseRemote + the SQL rules).
class FakeRemote implements Remote {
  final FakeServer s;
  String? _email;
  FakeRemote(this.s);

  _Acct get _me => s.accounts[_email]!;
  FactoryData get _d => s.factoryOf(_me.ownerId);

  AppUser _u(String email) {
    final a = s.accounts[email]!;
    return AppUser(
        id: a.id,
        username: a.username.isEmpty ? email : a.username,
        hash: '',
        salt: '',
        role: a.role,
        createdAt: DateTime(2026, 12, 16),
        fullName: a.name,
        email: email,
        phone: a.phone,
        requestedRole: a.requested);
  }

  String? _ownerIdOf(String key) {
    for (final e in s.accounts.entries) {
      if (e.value.role == 'Admin' &&
          (normKey(e.value.username) == normKey(key) || normKey(e.key) == normKey(key))) {
        return e.value.id;
      }
    }
    return null;
  }

  @override
  Future<AppUser?> restoreSession() async => _email == null ? null : _u(_email!);

  @override
  Future<bool> adminExists() async => s.accounts.values.any((a) => a.role == 'Admin');

  @override
  Future<bool> usernameAvailable(String username) async =>
      !s.accounts.values.any((a) => normKey(a.username) == normKey(username));

  @override
  Future<bool> ownerExists(String key) async => key.trim().isNotEmpty && _ownerIdOf(key) != null;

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
    if (a.role == 'Pending') throw RuleError('Your account is waiting for your owner\'s approval.');
    _email = email;
    return _u(email);
  }

  @override
  Future<AppUser> signUp(SignUpData d) async {
    if (s.accounts.containsKey(d.email)) throw RuleError('This email is already registered.');
    final id = uid();
    if (d.role == 'GM') {
      final owner = _ownerIdOf(d.ownerUsername);
      if (owner == null) throw RuleError('No owner found with that username.');
      s.accounts[d.email] = _Acct(id, d.password, 'GM',
          name: d.name, username: d.username, phone: d.phone, requested: 'GM', ownerId: owner);
      _email = d.email; // a GM works in that owner's factory at once
      return _u(d.email);
    }
    // an owner: brand-new factory of their own, logged in
    s.accounts[d.email] = _Acct(id, d.password, 'Admin',
        name: d.name, username: d.username, phone: d.phone, requested: 'Admin', ownerId: id);
    _email = d.email;
    return _u(d.email);
  }

  @override
  Future<void> approveUser(String id) async {
    if (_me.role != 'Admin') throw RuleError('Only the Admin can do this.');
    final hit = s.accounts.values.where((a) => a.id == id && a.ownerId == _me.ownerId && a.role != 'Admin');
    if (hit.isEmpty) throw RuleError('Account not found.');
    hit.first.role = 'GM';
  }

  @override
  Future<void> signOut() async => _email = null;

  @override
  Future<void> createStaff(SignUpData d) async {
    if (_me.role != 'Admin') throw RuleError('Only the Admin can do this.');
    if (s.accounts.containsKey(d.email)) throw RuleError('This email is already registered.');
    s.accounts[d.email] = _Acct(uid(), d.password, 'GM',
        name: d.name, username: d.username, phone: d.phone, requested: 'GM', ownerId: _me.ownerId);
  }

  @override
  Future<void> removeUser(String id) async {
    if (_me.role != 'Admin') throw RuleError('Only the Admin can do this.');
    final hit = s.accounts.entries.where((e) => e.value.id == id);
    if (hit.isEmpty || hit.first.value.ownerId != _me.ownerId) throw RuleError('Account not found.');
    if (hit.first.value.role == 'Admin') throw RuleError('The Admin account cannot be removed.');
    s.accounts.remove(hit.first.key);
  }

  @override
  Future<RemoteData> loadAll({required bool includeUsers}) async {
    s.calls++;
    final d = _d;
    return RemoteData(
      users: includeUsers
          ? [for (final e in s.accounts.entries) if (e.value.ownerId == _me.ownerId) _u(e.key)]
          : [],
      materials: List.of(d.materials),
      customers: List.of(d.customers),
      productions: List.of(d.productions),
      orders: List.of(d.orders),
      dispatches: List.of(d.dispatches),
      adjustments: List.of(d.adjustments),
      activity: List.of(d.activity),
      businessName: d.businessName,
    );
  }

  void _up<T>(List<T> l, T x, String Function(T) id) {
    l.removeWhere((e) => id(e) == id(x));
    l.insert(0, x);
  }

  @override
  Future<void> saveMaterial(RawMaterial m) async => _up(_d.materials, m, (e) => e.id);
  @override
  Future<void> deleteMaterial(String id) async => _d.materials.removeWhere((e) => e.id == id);
  @override
  Future<void> saveCustomer(Customer c) async => _up(_d.customers, c, (e) => e.id);
  @override
  Future<void> deleteCustomer(String id) async => _d.customers.removeWhere((e) => e.id == id);
  @override
  Future<void> saveProduction(Production p) async => _up(_d.productions, p, (e) => e.id);
  @override
  Future<void> deleteProduction(String id) async => _d.productions.removeWhere((e) => e.id == id);
  @override
  Future<void> saveOrder(Order o) async => _up(_d.orders, o, (e) => e.id);
  @override
  Future<void> deleteOrder(String id) async => _d.orders.removeWhere((e) => e.id == id);
  @override
  Future<void> saveAdjustment(StockAdjustment a) async => _up(_d.adjustments, a, (e) => e.id);

  @override
  Future<Dispatch> createDispatch({
    required String customerId,
    required String article,
    required int pairs,
    required double amount,
    required String tracking,
    required DateTime date,
    String? orderId,
    String? invoiceNo,
  }) async {
    final f = _d;
    // Authoritative stock check, like the SQL function (this factory's data only).
    final k = normKey(article);
    final stock = f.productions.where((p) => normKey(p.article) == k).fold(0, (a, p) => a + p.acceptedPairs) +
        f.adjustments.where((x) => normKey(x.article) == k).fold(0, (a, x) => a + x.pairs) -
        f.dispatches.where((d) => normKey(d.article) == k).fold(0, (a, d) => a + d.pairs);
    if (pairs > stock) throw RuleError('Insufficient stock: only $stock pairs of $article available.');
    final c = f.customers.where((c) => c.id == customerId);
    if (c.isEmpty) throw RuleError('Please select a customer.');
    final d = Dispatch(
      id: uid(),
      invoiceNo: invoiceNo ?? 'INV-SRV-${(++s.seq).toString().padLeft(4, '0')}',
      tracking: tracking,
      date: date,
      customerId: customerId,
      customerName: c.first.name,
      article: article,
      pairs: pairs,
      amount: amount,
      orderId: orderId,
    );
    f.dispatches.insert(0, d);
    return d;
  }

  @override
  Future<void> setBusinessName(String name) async => _d.businessName = name;

  @override
  Future<void> log(String message) async => _d.activity.insert(0, message);
}
