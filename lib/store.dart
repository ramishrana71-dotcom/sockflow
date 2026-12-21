import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'remote.dart';
import 'util.dart';

/// Thrown for any business-rule violation; message is shown to the user.
class RuleError implements Exception {
  final String message;
  RuleError(this.message);
  @override
  String toString() => message;
}

/// App-wide state + all business rules.
///
/// Two modes with identical behaviour:
///  * **remote** ([Remote] given): data lives in Supabase and is shared by all
///    devices. Every change is written to the server first, then applied here.
///  * **local** (no remote): data lives in this browser / phone only.
class AppStore extends ChangeNotifier {
  AppStore({Remote? remote}) : _remote = remote;

  final Remote? _remote;
  bool get isRemote => _remote != null;

  static const _dataKey = 'sockflow_data_v1';
  static const _sessionKey = 'sockflow_session_v1';

  List<AppUser> users = [];
  List<RawMaterial> materials = [];
  List<Customer> customers = [];
  List<Production> productions = [];
  List<Order> orders = [];
  List<Dispatch> dispatches = [];
  List<StockAdjustment> adjustments = [];
  List<String> activity = [];
  int invoiceSeq = 0;
  String businessName = 'GTA TEXTILES';

  AppUser? current;
  bool loaded = false;

  /// True once an Admin account exists (local mode only needs this: the device
  /// holds ONE factory, so it has one owner).
  bool adminExists = false;

  /// Message for the login screen (e.g. after an inactivity logout).
  String? notice;

  // Brute-force protection: after [maxAttempts] wrong passwords for a username
  // the login is blocked for [lockDuration].
  static const int maxAttempts = 5;
  Duration lockDuration = const Duration(seconds: 30);
  final Map<String, int> _fails = {};
  final Map<String, DateTime> _lockedUntil = {};

  bool get isAdmin => current?.isAdmin ?? false;

  /// Name stamped on every record this user creates.
  String get _me => current?.username ?? '';

  /// Local mode only: the very first account of a fresh device is the Admin.
  /// With Supabase every sign-up can be an owner (each has a separate factory),
  /// so there is no "first run" screen.
  bool get canCreateAdmin => _remote == null && !adminExists;

  /// What a given user (by login name) has entered - shown to the Admin.
  UserStats statsFor(String username, {String email = ''}) {
    final k = normKey(username);
    final e = normKey(email);
    // Older records were stamped with the e-mail, newer ones with the username.
    bool mine(String by) => normKey(by) == k || (e.isNotEmpty && normKey(by) == e);
    return UserStats(
      productions: productions.where((e) => mine(e.by)).toList(),
      orders: orders.where((e) => mine(e.by)).toList(),
      dispatches: dispatches.where((e) => mine(e.by)).toList(),
      adjustments: adjustments.where((e) => mine(e.by)).toList(),
      materials: materials.where((e) => mine(e.by)).length,
      customers: customers.where((e) => mine(e.by)).length,
    );
  }

  // ---------------------------------------------------------------- loading
  Future<void> load() async {
    try {
      if (_remote != null) {
        adminExists = await _remote.adminExists();
        current = await _remote.restoreSession();
        if (current != null) await _loadRemote();
      } else {
        final prefs = await SharedPreferences.getInstance();
        _readFrom(prefs.getString(_dataKey));
        final sid = prefs.getString(_sessionKey);
        current = sid == null ? null : _userById(sid);
        adminExists = users.any((u) => u.isAdmin);
      }
    } on RuleError catch (e) {
      notice = e.message;
    }
    loaded = true;
    notifyListeners();
  }

  /// Re-read everything (used by the Refresh button).
  Future<void> reload() async {
    if (_remote != null) {
      if (current != null) await _loadRemote();
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      _readFrom(prefs.getString(_dataKey));
      if (current != null) current = _userById(current!.id);
    }
    notifyListeners();
  }

  Future<void> _loadRemote() async {
    final d = await _remote!.loadAll(includeUsers: current?.isAdmin ?? false);
    users = d.users;
    materials = d.materials;
    customers = d.customers;
    productions = d.productions;
    orders = d.orders;
    dispatches = d.dispatches;
    adjustments = d.adjustments;
    activity = d.activity;
    businessName = d.businessName;
  }

  AppUser? _userById(String id) {
    for (final u in users) {
      if (u.id == id) return u;
    }
    return null;
  }

  void _readFrom(String? raw) {
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      List<T> list<T>(String k, T Function(Map<String, dynamic>) f) =>
          ((j[k] ?? []) as List)
              .map((e) => f(Map<String, dynamic>.from(e as Map)))
              .toList();
      users = list('users', AppUser.fromJson);
      materials = list('materials', RawMaterial.fromJson);
      customers = list('customers', Customer.fromJson);
      productions = list('productions', Production.fromJson);
      orders = list('orders', Order.fromJson);
      dispatches = list('dispatches', Dispatch.fromJson);
      adjustments = list('adjustments', StockAdjustment.fromJson);
      activity = ((j['activity'] ?? []) as List).map((e) => '$e').toList();
      invoiceSeq = (j['invoiceSeq'] ?? 0) as int;
      businessName = (j['businessName'] ?? 'GTA TEXTILES') as String;
    } catch (_) {
      // Corrupt data: keep whatever is in memory rather than crash.
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _dataKey,
      jsonEncode({
        'users': users.map((e) => e.toJson()).toList(),
        'materials': materials.map((e) => e.toJson()).toList(),
        'customers': customers.map((e) => e.toJson()).toList(),
        'productions': productions.map((e) => e.toJson()).toList(),
        'orders': orders.map((e) => e.toJson()).toList(),
        'dispatches': dispatches.map((e) => e.toJson()).toList(),
        'adjustments': adjustments.map((e) => e.toJson()).toList(),
        'activity': activity,
        'invoiceSeq': invoiceSeq,
        'businessName': businessName,
      }),
    );
  }

  /// Applies a finished change: log it, refresh the UI, persist (local mode).
  void _commit([String? log]) {
    if (log != null) {
      final who = _me.isEmpty ? '' : '$_me: ';
      activity.insert(0, '${fmtDate(DateTime.now())}  $who$log');
      if (activity.length > 60) activity = activity.sublist(0, 60);
      if (_remote != null) {
        unawaited(_remote.log('$_me: $log').catchError((_) {}));
      }
    }
    notifyListeners();
    if (_remote == null) _save();
  }

  // ------------------------------------------------------------------- auth
  String _hash(String salt, String password) =>
      sha256.convert(utf8.encode('$salt:$password')).toString();

  String _newSalt() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
  }

  Future<void> _setSession(AppUser? u) async {
    current = u;
    if (_remote == null) {
      final prefs = await SharedPreferences.getInstance();
      if (u == null) {
        await prefs.remove(_sessionKey);
      } else {
        await prefs.setString(_sessionKey, u.id);
      }
    }
    notifyListeners();
  }

  /// Seconds left before [username] may try to log in again (0 = not locked).
  int lockSecondsLeft(String username) {
    final until = _lockedUntil[normKey(username)];
    if (until == null) return 0;
    final left = until.difference(DateTime.now()).inMilliseconds;
    if (left <= 0) {
      _lockedUntil.remove(normKey(username));
      return 0;
    }
    return (left / 1000).ceil();
  }

  /// [login] is the username (or the e-mail address) chosen at sign-up.
  Future<void> login(String login, String password) async {
    final key = normKey(login);
    final locked = lockSecondsLeft(login);
    if (locked > 0) {
      throw RuleError('Too many failed attempts. Try again in $locked s.');
    }
    AppUser user;
    try {
      if (_remote != null) {
        user = await _remote.signIn(login.trim(), password);
      } else {
        AppUser? found;
        for (final u in users) {
          if (normKey(u.username) == key || (u.email.isNotEmpty && normKey(u.email) == key)) {
            found = u;
          }
        }
        if (found == null || found.hash != _hash(found.salt, password)) {
          throw AuthFailed('Invalid username or password.');
        }
        if (found.isPending) throw RuleError('Your account is waiting for your owner\'s approval.');
        user = found;
      }
    } on AuthFailed {
      final n = (_fails[key] ?? 0) + 1;
      if (n >= maxAttempts) {
        _fails.remove(key);
        _lockedUntil[key] = DateTime.now().add(lockDuration);
        throw RuleError(
            'Too many failed attempts. Login locked for ${lockDuration.inSeconds} seconds.');
      }
      _fails[key] = n;
      final left = maxAttempts - n;
      throw RuleError(
          'Invalid username or password. $left ${left == 1 ? 'attempt' : 'attempts'} left.');
    }
    _fails.remove(key);
    _lockedUntil.remove(key);
    notice = null;
    current = user;
    if (_remote != null) await _loadRemote();
    await _setSession(user);
  }

  AppUser _makeUser(String username, String password, String role,
      {String fullName = '', String email = '', String phone = '', String requestedRole = ''}) {
    final salt = _newSalt();
    return AppUser(
      id: uid(),
      username: username.trim(),
      salt: salt,
      hash: _hash(salt, password),
      role: role,
      createdAt: DateTime.now(),
      fullName: fullName.trim(),
      email: email.trim(),
      phone: phone.trim(),
      requestedRole: requestedRole,
    );
  }

  /// Name / email / username / phone / password rules (shared by Sign Up and Add GM).
  void _validateFields(SignUpData d) {
    if (d.name.trim().length < 2) throw RuleError('Enter your full name.');
    final problem = emailError(d.email) ?? usernameError(d.username) ?? phoneError(d.phone);
    if (problem != null) throw RuleError(problem);
    if (d.password.length < 6) throw RuleError('Password must be at least 6 characters.');
  }

  void _checkUnique(SignUpData d) {
    final dup = users.any((x) =>
        normKey(x.username) == normKey(d.username) ||
        (x.email.isNotEmpty && normKey(x.email) == normKey(d.email)));
    if (dup) throw RuleError('This username or email is already registered.');
  }

  void _validateSignUp(SignUpData d) {
    _validateFields(d);
    if (d.role != 'Admin' && d.role != 'GM') throw RuleError('Choose a role.');
    if (d.role == 'GM' && d.ownerUsername.trim().isEmpty) {
      throw RuleError("Enter your owner's username (ask your owner).");
    }
    if (_remote == null) {
      // A device without Supabase holds one factory, so it can only have one owner.
      if (d.role == 'Admin' && adminExists) {
        throw RuleError('This device already has an owner. Connect Supabase to give every owner a separate factory.');
      }
      if (d.role == 'GM' && !adminExists) {
        throw RuleError('The first account must be the Admin. Please choose Admin.');
      }
    }
  }

  /// Sign Up.
  ///  * **Admin (owner):** gets a brand-new factory of their own (separate from
  ///    every other owner's) and is logged in straight away (returns true).
  ///    Any number of owners can sign up.
  ///  * **GM:** must name the owner whose factory they join. They are a GM of
  ///    that owner at once and are logged in straight away (no approval).
  Future<bool> signUp(SignUpData d) async {
    if (_remote != null) {
      adminExists = await _remote.adminExists();
    }
    final data = SignUpData(
      name: d.name.trim(),
      email: d.email.trim(),
      username: d.username.trim(),
      phone: d.phone.trim(),
      role: d.role,
      password: d.password,
      ownerUsername: d.ownerUsername.trim(),
    );
    _validateSignUp(data);
    final AppUser u;
    if (_remote != null) {
      if (!await _remote.usernameAvailable(data.username)) {
        throw RuleError('This username is already taken.');
      }
      if (data.role == 'GM' && !await _remote.ownerExists(data.ownerUsername)) {
        throw RuleError('No owner found with the username "${data.ownerUsername}". Check it with your owner.');
      }
      u = await _remote.signUp(data);
    } else {
      _checkUnique(data);
      if (data.role == 'GM') {
        final owner = users.where((x) => x.isAdmin && (normKey(x.username) == normKey(data.ownerUsername) || normKey(x.email) == normKey(data.ownerUsername)));
        if (owner.isEmpty) {
          throw RuleError('No owner found with the username "${data.ownerUsername}". Check it with your owner.');
        }
      }
      u = _makeUser(data.username, data.password, data.role == 'Admin' ? 'Admin' : 'GM',
          fullName: data.name, email: data.email, phone: data.phone, requestedRole: data.role);
      users.add(u);
    }
    if (u.isPending) {
      _commit(); // local mode: persist the request
      return false;
    }
    adminExists = true;
    notice = null;
    current = u;
    if (_remote != null) await _loadRemote();
    _commit(u.isAdmin ? 'Owner account created: ${u.username}' : 'GM joined: ${u.username}');
    await _setSession(u);
    return true;
  }

  /// Admin adds a GM account (active immediately, no approval needed). Same
  /// details as Sign Up; the GM then logs in with that username + password.
  Future<void> addGm(SignUpData d) async {
    if (!isAdmin) throw RuleError('Only an Admin can add GM accounts.');
    final data = SignUpData(
      name: d.name.trim(),
      email: d.email.trim(),
      username: d.username.trim(),
      phone: d.phone.trim(),
      role: 'GM',
      password: d.password,
      // the new GM joins THIS owner's factory
      ownerUsername: current?.username ?? '',
    );
    _validateFields(data);
    if (_remote != null) {
      if (!await _remote.usernameAvailable(data.username)) {
        throw RuleError('This username is already taken.');
      }
      await _remote.createStaff(data);
      users = (await _remote.loadAll(includeUsers: true)).users;
    } else {
      _checkUnique(data);
      users.add(_makeUser(data.username, data.password, 'GM',
          fullName: data.name, email: data.email, phone: data.phone));
    }
    _commit('GM added: ${data.username}');
  }

  /// The owner approves a GM request of their own factory; the GM can log in
  /// from then on.
  Future<void> approveUser(String id) async {
    if (!isAdmin) throw RuleError('Only an Admin can approve accounts.');
    final u = _userById(id);
    if (u == null || !u.isPending) return;
    if (_remote != null) await _remote.approveUser(id);
    u.role = 'GM';
    _commit('GM approved: ${u.username}');
  }

  Future<void> deleteUser(String id) async {
    if (!isAdmin) throw RuleError('Only an Admin can remove accounts.');
    if (current?.id == id) throw RuleError('You cannot remove your own account.');
    final u = _userById(id);
    if (u == null) return;
    if (u.isAdmin) throw RuleError('The Admin account cannot be removed.');
    if (_remote != null) await _remote.removeUser(id);
    users.remove(u);
    _commit(u.isPending ? 'Request rejected: ${u.username}' : 'Account removed: ${u.username}');
  }

  Future<void> logout({String? notice}) async {
    this.notice = notice;
    if (_remote != null) {
      try {
        await _remote.signOut();
      } catch (_) {}
      materials = [];
      customers = [];
      productions = [];
      orders = [];
      dispatches = [];
      adjustments = [];
      users = [];
      activity = [];
    }
    await _setSession(null);
  }

  Future<void> setBusinessName(String name) async {
    final n = name.trim();
    if (n.isEmpty) throw RuleError('Business name cannot be empty.');
    if (!isAdmin) throw RuleError('Only an Admin can change the business name.');
    await _remote?.setBusinessName(n);
    businessName = n;
    _commit('Business name changed to $n');
  }

  // -------------------------------------------------------------- inventory
  double get totalMaterialKg => materials.fold(0.0, (a, m) => a + m.qtyKg);
  double get totalMaterialValue => materials.fold(0.0, (a, m) => a + m.value);

  Future<void> saveMaterial({String? id, required String name, required double qtyKg, required double pricePerKg}) async {
    if (name.trim().isEmpty) throw RuleError('Material name is required.');
    if (qtyKg < 0 || pricePerKg < 0) throw RuleError('Quantity and price cannot be negative.');
    if (id == null) {
      final m = RawMaterial(id: uid(), name: name.trim(), qtyKg: qtyKg, pricePerKg: pricePerKg, by: _me);
      await _remote?.saveMaterial(m);
      materials.add(m);
      _commit('Material added: ${m.name} (${trimNum(qtyKg)} KG)');
    } else {
      final m = materials.firstWhere((e) => e.id == id);
      final updated = RawMaterial(id: id, name: name.trim(), qtyKg: qtyKg, pricePerKg: pricePerKg);
      await _remote?.saveMaterial(updated);
      m.name = updated.name;
      m.qtyKg = qtyKg;
      m.pricePerKg = pricePerKg;
      _commit('Material updated: ${m.name}');
    }
  }

  Future<void> deleteMaterial(String id) async {
    final m = materials.firstWhere((e) => e.id == id);
    await _remote?.deleteMaterial(id);
    materials.remove(m);
    _commit('Material removed: ${m.name}');
  }

  // -------------------------------------------------------------- customers
  Future<void> saveCustomer({String? id, required String name, String phone = '', String address = ''}) async {
    if (name.trim().isEmpty) throw RuleError('Customer name is required.');
    final dup = customers.any((c) => c.id != id && normKey(c.name) == normKey(name));
    if (dup) throw RuleError('A customer with this name already exists.');
    if (id == null) {
      final c = Customer(id: uid(), name: name.trim(), phone: phone.trim(), address: address.trim(), by: _me);
      await _remote?.saveCustomer(c);
      customers.add(c);
      _commit('Customer added: ${c.name}');
    } else {
      final c = customers.firstWhere((e) => e.id == id);
      final updated = Customer(id: id, name: name.trim(), phone: phone.trim(), address: address.trim());
      await _remote?.saveCustomer(updated);
      c.name = updated.name;
      c.phone = updated.phone;
      c.address = updated.address;
      _commit('Customer updated: ${c.name}');
    }
  }

  Future<void> deleteCustomer(String id) async {
    final c = customers.firstWhere((e) => e.id == id);
    if (orders.any((o) => o.customerId == id) || dispatches.any((d) => d.customerId == id)) {
      throw RuleError('${c.name} has orders or dispatches and cannot be deleted.');
    }
    await _remote?.deleteCustomer(id);
    customers.remove(c);
    _commit('Customer removed: ${c.name}');
  }

  // ------------------------------------------------------------ stock/derived
  int get totalProducedPairs => productions.fold(0, (a, p) => a + p.totalPairs);
  int get totalAcceptedPairs => productions.fold(0, (a, p) => a + p.acceptedPairs);
  int get totalDefectivePairs => productions.fold(0, (a, p) => a + p.defectivePairs);
  int get totalDispatchedPairs => dispatches.fold(0, (a, d) => a + d.pairs);
  double get totalDispatchBill => dispatches.fold(0.0, (a, d) => a + d.amount);
  double get overallQualityRate =>
      totalProducedPairs == 0 ? 0 : totalAcceptedPairs * 100.0 / totalProducedPairs;

  /// Finished goods stock per article:
  /// accepted production + manual adjustments - dispatched.
  List<StockItem> get stockItems {
    final names = <String, String>{};
    final produced = <String, int>{};
    final adjusted = <String, int>{};
    final sent = <String, int>{};
    for (final p in productions) {
      final k = normKey(p.article);
      names.putIfAbsent(k, () => p.article.trim());
      if (p.transferred) produced[k] = (produced[k] ?? 0) + p.acceptedPairs;
    }
    for (final a in adjustments) {
      final k = normKey(a.article);
      names.putIfAbsent(k, () => a.article.trim());
      adjusted[k] = (adjusted[k] ?? 0) + a.pairs;
    }
    for (final d in dispatches) {
      final k = normKey(d.article);
      names.putIfAbsent(k, () => d.article.trim());
      sent[k] = (sent[k] ?? 0) + d.pairs;
    }
    final list = names.entries.map((e) {
      final pr = produced[e.key] ?? 0, ad = adjusted[e.key] ?? 0, se = sent[e.key] ?? 0;
      return StockItem(e.value, pr + ad - se, produced: pr, adjusted: ad, dispatched: se);
    }).toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  int stockOf(String article) {
    final k = normKey(article);
    for (final s in stockItems) {
      if (normKey(s.name) == k) return s.pairs;
    }
    return 0;
  }

  int get totalStockPairs => stockItems.fold(0, (a, s) => a + s.pairs);

  /// Every article name the factory has used (for quick-pick chips).
  List<String> get knownArticles {
    final seen = <String, String>{};
    for (final p in productions) {
      seen.putIfAbsent(normKey(p.article), () => p.article.trim());
    }
    for (final a in adjustments) {
      seen.putIfAbsent(normKey(a.article), () => a.article.trim());
    }
    for (final o in orders) {
      seen.putIfAbsent(normKey(o.article), () => o.article.trim());
    }
    final l = seen.values.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return l;
  }

  String _canonicalArticle(String article) {
    final existing = knownArticles.where((a) => normKey(a) == normKey(article));
    return existing.isNotEmpty ? existing.first : article.trim();
  }

  // ---------------------------------------------------------- manual stock
  /// Adds ([pairs] > 0) or removes ([pairs] < 0) finished stock by hand.
  Future<void> addStockAdjustment({
    required String article,
    required int pairs,
    String note = '',
    DateTime? date,
  }) async {
    if (article.trim().isEmpty) throw RuleError('Product / article is required.');
    if (pairs == 0) throw RuleError('Quantity must not be zero.');
    final name = _canonicalArticle(article);
    if (pairs < 0 && stockOf(name) + pairs < 0) {
      throw RuleError('Cannot remove ${-pairs} pairs: only ${stockOf(name)} pairs of $name in stock.');
    }
    final a = StockAdjustment(
      id: uid(),
      article: name,
      pairs: pairs,
      note: note.trim(),
      date: date ?? DateTime.now(),
      by: _me,
    );
    await _remote?.saveAdjustment(a);
    adjustments.insert(0, a);
    _commit('Stock ${pairs > 0 ? 'added' : 'removed'}: $name ${pairs.abs()} pairs');
  }

  // ------------------------------------------------------------- production
  Future<void> addProduction({
    required DateTime date,
    required String article,
    required String machine,
    required int totalPairs,
    required int acceptedPairs,
    required int defectivePairs,
  }) async {
    if (article.trim().isEmpty) throw RuleError('Product / article is required.');
    if (machine.trim().isEmpty) throw RuleError('Machine name is required.');
    if (totalPairs <= 0) throw RuleError('Total quantity must be greater than zero.');
    if (acceptedPairs < 0 || defectivePairs < 0) {
      throw RuleError('Accepted and defective cannot be negative.');
    }
    if (acceptedPairs + defectivePairs != totalPairs) {
      throw RuleError(
          'Accepted ($acceptedPairs) + Defective ($defectivePairs) must equal Total ($totalPairs pairs).');
    }
    final name = _canonicalArticle(article);
    final p = Production(
      id: uid(),
      date: date,
      article: name,
      machine: machine.trim(),
      totalPairs: totalPairs,
      acceptedPairs: acceptedPairs,
      defectivePairs: defectivePairs,
      transferred: true,
      by: _me,
    );
    await _remote?.saveProduction(p);
    productions.insert(0, p);
    _commit('Production: $name $totalPairs pairs ($acceptedPairs accepted moved to stock)');
  }

  Future<void> deleteProduction(String id) async {
    final p = productions.firstWhere((e) => e.id == id);
    if (stockOf(p.article) - (p.transferred ? p.acceptedPairs : 0) < 0) {
      throw RuleError(
          'Cannot delete: ${p.acceptedPairs} pairs of ${p.article} were already dispatched or removed.');
    }
    await _remote?.deleteProduction(id);
    productions.remove(p);
    _commit('Production removed: ${p.article} (${p.totalPairs} pairs)');
  }

  // ----------------------------------------------------------------- orders
  int dispatchedForOrder(String orderId) =>
      dispatches.where((d) => d.orderId == orderId).fold(0, (a, d) => a + d.pairs);

  int remainingForOrder(Order o) => max(0, o.pairs - dispatchedForOrder(o.id));

  List<Order> openOrdersFor(String customerId) =>
      orders.where((o) => o.customerId == customerId && remainingForOrder(o) > 0).toList();

  Future<void> addOrder({
    required String customerId,
    required String article,
    required int pairs,
    required double amount,
  }) async {
    final c = customers.where((e) => e.id == customerId);
    if (c.isEmpty) throw RuleError('Please select a customer.');
    if (article.trim().isEmpty) throw RuleError('Product / article is required.');
    if (pairs <= 0) throw RuleError('Order quantity must be greater than zero.');
    if (amount < 0) throw RuleError('Bill amount cannot be negative.');
    final name = _canonicalArticle(article);
    final o = Order(
      id: uid(),
      customerId: customerId,
      customerName: c.first.name,
      article: name,
      pairs: pairs,
      amount: amount,
      date: DateTime.now(),
      by: _me,
    );
    await _remote?.saveOrder(o);
    orders.insert(0, o);
    _commit('Order: ${c.first.name} - $name $pairs pairs');
  }

  /// Saves SEVERAL articles for one customer in one go (one order row each).
  /// Everything is validated first so a typo in item 3 saves nothing.
  Future<void> addOrderBatch({
    required String customerId,
    required List<OrderLine> lines,
  }) async {
    if (lines.isEmpty) throw RuleError('Add at least one item to the order.');
    for (final l in lines) {
      if (l.article.trim().isEmpty) throw RuleError('Product / article is required.');
      if (l.pairs <= 0) throw RuleError('Order quantity must be greater than zero.');
      if (l.amount < 0) throw RuleError('Bill amount cannot be negative.');
    }
    if (!customers.any((e) => e.id == customerId)) throw RuleError('Please select a customer.');
    var saved = 0;
    for (final l in lines) {
      try {
        await addOrder(customerId: customerId, article: l.article, pairs: l.pairs, amount: l.amount);
        saved++;
      } on RuleError catch (e) {
        if (saved == 0) rethrow;
        throw RuleError('Only $saved of ${lines.length} items were saved. ${e.message}');
      }
    }
  }

  Future<void> deleteOrder(String id) async {
    final o = orders.firstWhere((e) => e.id == id);
    if (dispatchedForOrder(id) > 0) {
      throw RuleError('This order already has dispatches and cannot be deleted.');
    }
    await _remote?.deleteOrder(id);
    orders.remove(o);
    _commit('Order removed: ${o.customerName} - ${o.article}');
  }

  // --------------------------------------------------------------- dispatch
  String suggestTracking() {
    final r = Random();
    return 'TRK${DateTime.now().millisecondsSinceEpoch % 100000000}${r.nextInt(90) + 10}';
  }

  String _nextInvoiceNo(DateTime date) {
    String candidate;
    do {
      invoiceSeq++;
      candidate =
          'INV-${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}-${invoiceSeq.toString().padLeft(4, '0')}';
    } while (dispatches.any((d) => d.invoiceNo == candidate));
    return candidate;
  }

  /// Dispatches ONE item (kept for convenience; see [addDispatchBatch]).
  Future<Dispatch> addDispatch({
    required String customerId,
    required String article,
    required int pairs,
    required double amount,
    required String tracking,
    required DateTime date,
    String? orderId,
  }) async {
    final r = await addDispatchBatch(
      customerId: customerId,
      tracking: tracking,
      date: date,
      lines: [DispatchLine(article: article, pairs: pairs, amount: amount, orderId: orderId)],
    );
    return r.first;
  }

  /// Dispatches MANY items to one customer on ONE invoice.
  /// Every item is validated together first (stock and order balance are
  /// counted across all lines), then saved under a single invoice number.
  Future<List<Dispatch>> addDispatchBatch({
    required String customerId,
    required String tracking,
    required DateTime date,
    required List<DispatchLine> lines,
  }) async {
    final cs = customers.where((e) => e.id == customerId);
    if (cs.isEmpty) throw RuleError('Please select a customer.');
    if (lines.isEmpty) throw RuleError('Add at least one item to the invoice.');

    final stockUsed = <String, int>{};
    final orderUsed = <String, int>{};
    for (final l in lines) {
      if (l.article.trim().isEmpty) throw RuleError('Please select a product.');
      if (l.pairs <= 0) throw RuleError('Dispatch quantity must be greater than zero.');
      if (l.amount < 0) throw RuleError('Bill amount cannot be negative.');
      final k = normKey(l.article);
      final wanted = (stockUsed[k] ?? 0) + l.pairs;
      final available = stockOf(l.article);
      if (wanted > available) {
        throw RuleError('Insufficient stock: only $available pairs of ${l.article.trim()} available.');
      }
      stockUsed[k] = wanted;
      final oid = l.orderId;
      if (oid != null) {
        final os = orders.where((o) => o.id == oid);
        if (os.isEmpty) throw RuleError('Selected order no longer exists.');
        final o = os.first;
        if (normKey(o.article) != k) throw RuleError('Product does not match the selected order.');
        final used = (orderUsed[oid] ?? 0) + l.pairs;
        if (used > remainingForOrder(o)) {
          throw RuleError('Order only has ${remainingForOrder(o)} pairs remaining.');
        }
        orderUsed[oid] = used;
      }
    }

    final trk = tracking.trim().isEmpty ? suggestTracking() : tracking.trim();
    String? invoice = _remote == null ? _nextInvoiceNo(date) : null;
    final created = <Dispatch>[];
    for (final l in lines) {
      try {
        final Dispatch d;
        if (_remote != null) {
          // The server re-checks stock + order balance atomically; the first
          // item gets the invoice number, the rest are attached to it.
          d = await _remote.createDispatch(
            customerId: customerId,
            article: l.article.trim(),
            pairs: l.pairs,
            amount: l.amount,
            tracking: trk,
            date: date,
            orderId: l.orderId,
            invoiceNo: invoice,
          );
        } else {
          d = Dispatch(
            id: uid(),
            invoiceNo: invoice!,
            tracking: trk,
            date: date,
            customerId: customerId,
            customerName: cs.first.name,
            article: l.article.trim(),
            pairs: l.pairs,
            amount: l.amount,
            orderId: l.orderId,
            by: _me,
          );
        }
        invoice ??= d.invoiceNo;
        created.add(d);
      } on RuleError catch (e) {
        if (created.isEmpty) rethrow;
        dispatches.insertAll(0, created);
        _commit('Dispatch ${created.first.invoiceNo}: ${cs.first.name} - ${created.length} item(s)');
        throw RuleError(
            'Only ${created.length} of ${lines.length} items were saved on invoice ${created.first.invoiceNo}. ${e.message}');
      }
    }
    dispatches.insertAll(0, created);
    final totalPairs = created.fold(0, (a, d) => a + d.pairs);
    _commit('Dispatch ${created.first.invoiceNo}: ${cs.first.name} - ${created.length} item(s), $totalPairs pairs');
    return created;
  }

  /// Dispatch rows grouped by invoice number (newest invoice first).
  List<List<Dispatch>> get invoices {
    final map = <String, List<Dispatch>>{};
    for (final d in dispatches) {
      map.putIfAbsent(d.invoiceNo, () => []).add(d);
    }
    return map.values.toList();
  }
}

/// Gives every widget access to the store and rebuilds on change.
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child})
      : super(notifier: store);

  static AppStore of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<StoreScope>();
    assert(scope != null, 'StoreScope missing');
    return scope!.notifier!;
  }
}

class UserStats {
  final List<Production> productions;
  final List<Order> orders;
  final List<Dispatch> dispatches;
  final List<StockAdjustment> adjustments;
  final int materials;
  final int customers;
  const UserStats({
    required this.productions,
    required this.orders,
    required this.dispatches,
    required this.adjustments,
    required this.materials,
    required this.customers,
  });

  int get total =>
      productions.length + orders.length + dispatches.length + adjustments.length + materials + customers;
}
