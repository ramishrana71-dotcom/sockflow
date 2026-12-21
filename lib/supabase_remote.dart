import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'remote.dart';
import 'store.dart' show RuleError;
import 'util.dart';

/// Real backend: Supabase Auth + Postgres (see supabase/schema.sql).
class SupabaseRemote implements Remote {
  /// [client] is only for tests; the app uses the shared Supabase.instance client.
  SupabaseRemote({required String url, required String anonKey, SupabaseClient? client})
      : _url = url,
        _key = anonKey,
        _c = client ?? Supabase.instance.client;

  final String _url;
  final String _key;
  final SupabaseClient _c;

  // ----------------------------------------------------------------- helpers
  Future<T> _run<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on RuleError {
      rethrow;
    } on AuthException catch (e) {
      throw RuleError(_authMessage(e));
    } on PostgrestException catch (e) {
      throw RuleError(_dbMessage(e));
    } catch (e) {
      throw RuleError('Network problem. Check your internet and try again. ($e)');
    }
  }

  String _authMessage(AuthException e) {
    final m = e.message;
    if (m.toLowerCase().contains('already registered')) {
      return 'This email is already registered.';
    }
    if (m.toLowerCase().contains('email not confirmed')) {
      return 'Email not confirmed. In Supabase turn OFF "Confirm email" '
          '(Authentication > Providers > Email).';
    }
    return m;
  }

  String _dbMessage(PostgrestException e) {
    final m = e.message;
    if (m.contains('create_dispatch') && m.contains('schema cache')) {
      return 'Database update pending: in Supabase open SQL Editor and run '
          'supabase/update_multi_item_invoice.sql once (then retry).';
    }
    if (e.code == '23505' && m.contains('profiles_username_unique')) {
      return 'This username is already taken.';
    }
    if (e.code == '23505' && m.contains('customers_owner_name_unique')) {
      return 'A customer with this name already exists.';
    }
    if (e.code == '23503') {
      return 'This record is in use and cannot be deleted.';
    }
    if (e.code == '42501') return 'You do not have permission to do that.';
    return m;
  }

  AppUser _user(Map<String, dynamic> r) => AppUser(
        id: r['id'] as String,
        // Accounts made before usernames existed log in with their e-mail.
        username: _text(r['username']).isNotEmpty ? _text(r['username']) : r['email'] as String,
        hash: '',
        salt: '',
        role: r['role'] as String,
        createdAt: DateTime.parse(r['created_at'] as String),
        fullName: _text(r['full_name']),
        email: _text(r['email']),
        phone: _text(r['phone']),
        requestedRole: _text(r['requested_role']),
      );

  static String _text(Object? v) => v == null ? '' : '$v';

  Future<AppUser?> _profile(String id) async {
    final row = await _c.from('profiles').select().eq('id', id).maybeSingle();
    return row == null ? null : _user(row);
  }

  static String _d(DateTime d) => fmtDate(d);

  // -------------------------------------------------------------------- auth
  @override
  Future<AppUser?> restoreSession() => _run(() async {
        final u = _c.auth.currentUser;
        if (u == null) return null;
        try {
          final p = await _profile(u.id);
          if (p == null || p.role == 'Pending') {
            await _c.auth.signOut();
            return null;
          }
          return p;
        } catch (_) {
          await _c.auth.signOut();
          return null;
        }
      });

  @override
  Future<bool> adminExists() => _run(() async {
        final r = await _c.rpc('admin_exists');
        return r == true;
      });

  @override
  Future<bool> usernameAvailable(String username) => _run(() async {
        final r = await _c.rpc('username_available', params: {'p_username': username});
        return r == true;
      });

  @override
  Future<bool> ownerExists(String key) => _run(() async {
        final r = await _c.rpc('owner_exists', params: {'p_key': key});
        return r == true;
      });

  @override
  Future<AppUser> signIn(String login, String password) => _run(() async {
        var email = login.trim();
        if (!email.contains('@')) {
          // Supabase signs in with an e-mail, so find the one behind this username.
          final r = await _c.rpc('email_for_username', params: {'p_username': email});
          if (r is! String || r.isEmpty) throw AuthFailed('Invalid username or password.');
          email = r;
        }
        try {
          await _c.auth.signInWithPassword(email: email, password: password);
        } on AuthException catch (e) {
          if (e.message.toLowerCase().contains('invalid login credentials')) {
            throw AuthFailed('Invalid username or password.');
          }
          rethrow;
        }
        final u = _c.auth.currentUser;
        if (u == null) throw RuleError('Login failed. Please try again.');
        final p = await _profile(u.id);
        if (p == null || p.role == 'Pending') {
          await _c.auth.signOut();
          throw RuleError('Your account is waiting for your owner\'s approval.');
        }
        return p;
      });

  @override
  Future<AppUser> signUp(SignUpData d) => _run(() async {
        final res = await _c.auth.signUp(
          email: d.email,
          password: d.password,
          // Read by the handle_new_user() trigger. The role is NOT trusted from
          // here: the database decides it (owners start a new factory, GMs are
          // Pending until their owner approves).
          data: {
            'full_name': d.name,
            'username': d.username,
            'phone': d.phone,
            'requested_role': d.role,
            'owner_username': d.ownerUsername,
          },
        );
        if (res.session == null || res.user == null) {
          throw RuleError('Supabase has "Confirm email" turned ON. Turn it OFF in '
              'Authentication > Providers > Email, then try again.');
        }
        final p = await _profile(res.user!.id);
        if (p == null) {
          await _c.auth.signOut();
          throw RuleError('Could not create the account. Please try again.');
        }
        if (p.role == 'Pending') await _c.auth.signOut();
        return p;
      });

  @override
  Future<void> signOut() => _run(() => _c.auth.signOut());

  @override
  Future<void> createStaff(SignUpData d) => _run(() async {
        // Create the GM with a plain HTTP call to the sign-up endpoint, NOT with a
        // second Supabase client: in a browser every client shares one
        // BroadcastChannel, so a second client signing in would silently replace
        // the Admin's own session (and the approval below would run as the GM).
        final res = await http.post(
          Uri.parse('$_url/auth/v1/signup'),
          headers: {'apikey': _key, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': d.email,
            'password': d.password,
            'data': {
              'full_name': d.name,
              'username': d.username,
              'phone': d.phone,
              'requested_role': 'GM',
              'owner_username': d.ownerUsername,
            },
          }),
        );
        Map<String, dynamic> body;
        try {
          body = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
        } catch (_) {
          body = {};
        }
        if (res.statusCode >= 400) {
          final m = '${body['msg'] ?? body['message'] ?? body['error_description'] ?? 'Could not create the account.'}';
          throw RuleError(_authMessage(AuthException(m)));
        }
        final id = (body['user'] is Map ? (body['user'] as Map)['id'] : body['id']) as String?;
        if (id == null) throw RuleError('Could not create the account.');
        if (body['access_token'] == null) {
          throw RuleError('Supabase has "Confirm email" turned ON. Turn it OFF in '
              'Authentication > Providers > Email, then try again.');
        }
        await _c.rpc('set_user_role', params: {'p_id': id, 'p_role': 'GM'});
      });

  @override
  Future<void> approveUser(String id) =>
      _run(() => _c.rpc('set_user_role', params: {'p_id': id, 'p_role': 'GM'}));

  @override
  Future<void> removeUser(String id) =>
      _run(() => _c.rpc('remove_user', params: {'p_id': id}));

  // -------------------------------------------------------------------- load
  @override
  Future<RemoteData> loadAll({required bool includeUsers}) => _run(() async {
        Future<List<Map<String, dynamic>>> rows(String t, {String? order, bool asc = false}) async {
          final q = _c.from(t).select();
          final r = order == null ? await q : await q.order(order, ascending: asc);
          return List<Map<String, dynamic>>.from(r);
        }

        final materials = await rows('raw_materials', order: 'created_at', asc: true);
        final customers = await rows('customers', order: 'created_at', asc: true);
        final productions = await rows('productions', order: 'created_at');
        final orders = await rows('orders', order: 'created_at');
        final dispatches = await rows('dispatches', order: 'created_at');
        final adj = await rows('stock_adjustments', order: 'created_at');
        final act = List<Map<String, dynamic>>.from(
            await _c.from('activity').select().order('id', ascending: false).limit(60));
        final users = includeUsers ? await rows('profiles', order: 'created_at', asc: true) : <Map<String, dynamic>>[];
        final biz = await _c.from('settings').select().eq('key', 'business_name').maybeSingle();

        return RemoteData(
          users: users.map(_user).toList(),
          materials: materials
              .map((r) => RawMaterial(
                    id: r['id'] as String,
                    name: r['name'] as String,
                    qtyKg: (r['qty_kg'] as num).toDouble(),
                    pricePerKg: (r['price_per_kg'] as num).toDouble(),
                    by: (r['created_by_name'] ?? '') as String,
                  ))
              .toList(),
          customers: customers
              .map((r) => Customer(
                    id: r['id'] as String,
                    name: r['name'] as String,
                    phone: (r['phone'] ?? '') as String,
                    address: (r['address'] ?? '') as String,
                    by: (r['created_by_name'] ?? '') as String,
                  ))
              .toList(),
          productions: productions
              .map((r) => Production(
                    id: r['id'] as String,
                    date: DateTime.parse(r['prod_date'] as String),
                    article: r['article'] as String,
                    machine: r['machine'] as String,
                    totalPairs: r['total_pairs'] as int,
                    acceptedPairs: r['accepted_pairs'] as int,
                    defectivePairs: r['defective_pairs'] as int,
                    transferred: (r['transferred'] ?? true) as bool,
                    by: (r['created_by_name'] ?? '') as String,
                  ))
              .toList(),
          orders: orders.map(_order).toList(),
          dispatches: dispatches.map(_dispatch).toList(),
          adjustments: adj
              .map((r) => StockAdjustment(
                    id: r['id'] as String,
                    article: r['article'] as String,
                    pairs: r['pairs'] as int,
                    note: (r['note'] ?? '') as String,
                    date: DateTime.parse(r['adj_date'] as String),
                    by: (r['created_by_name'] ?? '') as String,
                  ))
              .toList(),
          activity: act
              .map((r) =>
                  '${fmtDate(DateTime.parse(r['created_at'] as String).toLocal())}  ${r['message']}')
              .toList(),
          businessName: (biz?['value'] as String?) ?? 'GTA TEXTILES',
        );
      });

  Order _order(Map<String, dynamic> r) => Order(
        id: r['id'] as String,
        customerId: r['customer_id'] as String,
        customerName: r['customer_name'] as String,
        article: r['article'] as String,
        pairs: r['pairs'] as int,
        amount: (r['amount'] as num).toDouble(),
        date: DateTime.parse(r['order_date'] as String),
        by: (r['created_by_name'] ?? '') as String,
      );

  Dispatch _dispatch(Map<String, dynamic> r) => Dispatch(
        id: r['id'] as String,
        invoiceNo: r['invoice_no'] as String,
        tracking: (r['tracking'] ?? '') as String,
        date: DateTime.parse(r['dispatch_date'] as String),
        customerId: r['customer_id'] as String,
        customerName: r['customer_name'] as String,
        article: r['article'] as String,
        pairs: r['pairs'] as int,
        amount: (r['amount'] as num).toDouble(),
        orderId: r['order_id'] as String?,
        by: (r['created_by_name'] ?? '') as String,
      );

  // ------------------------------------------------------------------- write
  @override
  Future<void> saveMaterial(RawMaterial m) => _run(() => _c.from('raw_materials').upsert({
        'id': m.id,
        'name': m.name,
        'qty_kg': m.qtyKg,
        'price_per_kg': m.pricePerKg,
      }));

  @override
  Future<void> deleteMaterial(String id) =>
      _run(() => _c.from('raw_materials').delete().eq('id', id));

  @override
  Future<void> saveCustomer(Customer c) => _run(() => _c.from('customers').upsert({
        'id': c.id,
        'name': c.name,
        'phone': c.phone,
        'address': c.address,
      }));

  @override
  Future<void> deleteCustomer(String id) =>
      _run(() => _c.from('customers').delete().eq('id', id));

  @override
  Future<void> saveProduction(Production p) => _run(() => _c.from('productions').upsert({
        'id': p.id,
        'prod_date': _d(p.date),
        'article': p.article,
        'machine': p.machine,
        'total_pairs': p.totalPairs,
        'accepted_pairs': p.acceptedPairs,
        'defective_pairs': p.defectivePairs,
        'transferred': p.transferred,
      }));

  @override
  Future<void> deleteProduction(String id) =>
      _run(() => _c.from('productions').delete().eq('id', id));

  @override
  Future<void> saveOrder(Order o) => _run(() => _c.from('orders').upsert({
        'id': o.id,
        'customer_id': o.customerId,
        'customer_name': o.customerName,
        'article': o.article,
        'pairs': o.pairs,
        'amount': o.amount,
        'order_date': _d(o.date),
      }));

  @override
  Future<void> deleteOrder(String id) =>
      _run(() => _c.from('orders').delete().eq('id', id));

  @override
  Future<void> saveAdjustment(StockAdjustment a) => _run(() => _c.from('stock_adjustments').upsert({
        'id': a.id,
        'article': a.article,
        'pairs': a.pairs,
        'note': a.note,
        'adj_date': _d(a.date),
      }));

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
  }) =>
      _run(() async {
        final r = await _c.rpc('create_dispatch', params: {
          // Only sent when adding to an existing invoice, so a first/single item
          // still works even on a database that has not been updated yet.
          if (invoiceNo != null) 'p_invoice_no': invoiceNo,
          'p_customer_id': customerId,
          'p_article': article,
          'p_pairs': pairs,
          'p_amount': amount,
          'p_tracking': tracking,
          'p_date': _d(date),
          'p_order_id': orderId,
        });
        final m = r is List ? r.first : r;
        return _dispatch(Map<String, dynamic>.from(m as Map));
      });

  @override
  Future<void> setBusinessName(String name) => _run(
      () => _c.from('settings').upsert({'key': 'business_name', 'value': name}));

  @override
  Future<void> log(String message) =>
      _run(() => _c.from('activity').insert({'message': message}));
}
