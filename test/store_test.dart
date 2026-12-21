import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/models.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/util.dart';
import 'package:sockflow_app/remote.dart' show SignUpData;
import 'helpers.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('dozen <-> pair conversion', () async {
    expect(dozenToPairs(5), 60);
    expect(dozenToPairs(100), 1200);
    expect(dozenToPairs(2.5), 30);
    expect(pairsToDozen(120), 10);
  });

  Future<AppStore> seeded() async {
    final s = AppStore();
    await s.saveCustomer(name: 'ZAS Textile');
    await s.addProduction(
      date: DateTime(2026, 12, 14),
      article: 'Ankle',
      machine: '01',
      totalPairs: 600,
      acceptedPairs: 540,
      defectivePairs: 60,
    );
    return s;
  }

  test('production requires accepted + defective == total', () async {
    final s = AppStore();
    await expectLater(s.addProduction(
        date: DateTime.now(),
        article: 'Ankle',
        machine: '1',
        totalPairs: 100,
        acceptedPairs: 50,
        defectivePairs: 10,
      ),
      throwsA(isA<RuleError>()),
    );
  });

  test('accepted pairs enter stock once', () async {
    final s = await seeded();
    expect(s.stockOf('ankle'), 540);
    expect(s.totalStockPairs, 540);
  });

  test('dispatch deducts stock and rejects over-dispatch', () async {
    final s = await seeded();
    final c = s.customers.first;
    await s.addDispatch(
      customerId: c.id,
      article: 'Ankle',
      pairs: 240,
      amount: 1000,
      tracking: 'T1',
      date: DateTime.now(),
    );
    expect(s.stockOf('Ankle'), 300);
    await expectLater(s.addDispatch(
        customerId: c.id,
        article: 'Ankle',
        pairs: 301,
        amount: 1,
        tracking: 'T2',
        date: DateTime.now(),
      ),
      throwsA(isA<RuleError>()),
    );
    expect(s.stockOf('Ankle'), 300);
  });

  test('invoice numbers are unique', () async {
    final s = await seeded();
    final c = s.customers.first;
    final a = await s.addDispatch(customerId: c.id, article: 'Ankle', pairs: 12, amount: 1, tracking: '', date: DateTime.now());
    final b = await s.addDispatch(customerId: c.id, article: 'Ankle', pairs: 12, amount: 1, tracking: '', date: DateTime.now());
    expect(a.invoiceNo == b.invoiceNo, isFalse);
  });

  test('many items go on ONE invoice', () async {
    final s = await seeded();
    await s.addProduction(
        date: DateTime(2026, 12, 14), article: 'Lofer', machine: '02', totalPairs: 240, acceptedPairs: 240, defectivePairs: 0);
    final c = s.customers.first;
    final rows = await s.addDispatchBatch(
      customerId: c.id,
      tracking: 'T1',
      date: DateTime.now(),
      lines: const [
        DispatchLine(article: 'Ankle', pairs: 120, amount: 1000),
        DispatchLine(article: 'Lofer', pairs: 60, amount: 500),
      ],
    );
    expect(rows.map((r) => r.invoiceNo).toSet().length, 1);
    expect(s.invoices.length, 1);
    expect(s.invoices.first.length, 2);
    expect(s.stockOf('Ankle'), 420);
    expect(s.stockOf('Lofer'), 180);
    // stock is counted across the lines of one invoice: 540 - 120 = 420 left
    await expectLater(
      s.addDispatchBatch(customerId: c.id, tracking: '', date: DateTime.now(), lines: const [
        DispatchLine(article: 'Ankle', pairs: 300, amount: 1),
        DispatchLine(article: 'Ankle', pairs: 200, amount: 1),
      ]),
      throwsA(isA<RuleError>()),
    );
    expect(s.stockOf('Ankle'), 420); // nothing saved
  });

  test('one order can hold several articles', () async {
    final s = await seeded();
    final c = s.customers.first;
    await s.addOrderBatch(customerId: c.id, lines: const [
      OrderLine(article: 'Ankle', pairs: 120, amount: 1000),
      OrderLine(article: 'Lofer', pairs: 240, amount: 2000),
    ]);
    expect(s.openOrdersFor(c.id).length, 2);
    await expectLater(
      s.addOrderBatch(customerId: c.id, lines: const [
        OrderLine(article: 'Sports', pairs: 12, amount: 1),
        OrderLine(article: '', pairs: 12, amount: 1),
      ]),
      throwsA(isA<RuleError>()),
    );
    expect(s.openOrdersFor(c.id).length, 2); // the bad batch saved nothing
  });

  test('order partial fulfilment', () async {
    final s = await seeded();
    final c = s.customers.first;
    await s.addOrder(customerId: c.id, article: 'Ankle', pairs: 360, amount: 3600);
    final o = s.orders.first;
    await s.addDispatch(customerId: c.id, article: 'Ankle', pairs: 120, amount: 1200, tracking: 'x', date: DateTime.now(), orderId: o.id);
    expect(s.remainingForOrder(o), 240);
    await expectLater(s.addDispatch(customerId: c.id, article: 'Ankle', pairs: 300, amount: 1, tracking: 'x', date: DateTime.now(), orderId: o.id),
      throwsA(isA<RuleError>()),
    );
  });

  test('production cannot be deleted once its stock was dispatched', () async {
    final s = await seeded();
    final c = s.customers.first;
    await s.addDispatch(customerId: c.id, article: 'Ankle', pairs: 500, amount: 1, tracking: 'x', date: DateTime.now());
    await expectLater(s.deleteProduction(s.productions.first.id), throwsA(isA<RuleError>()));
  });

  test('first account is Admin, next is GM; login checks password', () async {
    final s = AppStore();
    await signUpAs(s, 'salman', 'secret1');
    expect(s.current!.isAdmin, isTrue);
    await addGmAs(s, 'manager', 'secret2');
    expect(s.users.last.role, 'GM');
    await s.logout();
    await expectLater(s.login('salman', 'wrong'), throwsA(isA<RuleError>()));
    await s.login('salman', 'secret1');
    expect(s.current!.username, 'salman');
  });

  test('login locks after 5 wrong passwords, even for the right password', () async {
    final s = AppStore();
    await signUpAs(s, 'salman', 'secret1');
    await s.logout();
    for (var i = 0; i < 4; i++) {
      await expectLater(s.login('salman', 'bad$i'), throwsA(isA<RuleError>()));
    }
    // 5th wrong attempt triggers the lock
    await expectLater(s.login('salman', 'bad'), throwsA(isA<RuleError>()));
    expect(s.lockSecondsLeft('salman'), greaterThan(0));
    await expectLater(s.login('salman', 'secret1'), throwsA(isA<RuleError>()));
    expect(s.current, isNull);
  });

  test('lock expires and a correct password works again', () async {
    final s = AppStore()..lockDuration = const Duration(milliseconds: 50);
    await signUpAs(s, 'salman', 'secret1');
    await s.logout();
    for (var i = 0; i < 5; i++) {
      await expectLater(s.login('salman', 'bad'), throwsA(isA<RuleError>()));
    }
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(s.lockSecondsLeft('salman'), 0);
    await s.login('salman', 'secret1');
    expect(s.current, isNotNull);
  });

  test('password strength score', () async {
    expect(passwordScore(''), 0);
    expect(passwordScore('abc'), 0);
    expect(passwordScore('abcdef'), 1);
    expect(passwordScore('Abcdef1234!'), 4);
  });

  test('manual stock: add, remove, and never below zero', () async {
    final s = AppStore();
    await s.addStockAdjustment(article: 'Sports', pairs: 1200, note: 'opening stock');
    expect(s.stockOf('sports'), 1200);
    await s.addStockAdjustment(article: 'sports', pairs: -200, note: 'damaged');
    expect(s.stockOf('Sports'), 1000);
    expect(s.stockItems.single.adjusted, 1000);
    await expectLater(s.addStockAdjustment(article: 'Sports', pairs: -1001), throwsA(isA<RuleError>()));
    await expectLater(s.addStockAdjustment(article: 'Sports', pairs: 0), throwsA(isA<RuleError>()));
    expect(s.stockOf('Sports'), 1000);
  });

  test('manually added stock can be dispatched', () async {
    final s = AppStore();
    await s.saveCustomer(name: 'ZAS');
    await s.addStockAdjustment(article: 'Lofer', pairs: 600);
    await s.addDispatch(customerId: s.customers.first.id, article: 'Lofer', pairs: 600, amount: 10, tracking: '', date: DateTime.now());
    expect(s.stockOf('Lofer'), 0);
  });

  test('local mode: one owner per device; a GM needs that owner\'s username and joins at once', () async {
    final s = AppStore();
    expect(s.canCreateAdmin, isTrue);
    await signUpAs(s, 'first', 'secret1');
    expect(s.canCreateAdmin, isFalse);
    await s.logout();
    // a second owner is not possible without Supabase (it would share the data)
    await expectLater(signUpAs(s, 'second', 'secret2'), throwsA(isA<RuleError>()));
    // a GM must name an existing owner
    await expectLater(signUpAs(s, 'gmx', 'secret4', role: 'GM'), throwsA(isA<RuleError>()));
    await expectLater(signUpAs(s, 'gmx', 'secret4', role: 'GM', owner: 'nobody'), throwsA(isA<RuleError>()));
    // no approval: the GM is in straight away
    expect(await signUpAs(s, 'gmx', 'secret4', role: 'GM', owner: 'first'), isTrue);
    expect(s.current!.role, 'GM');
    expect(s.users.firstWhere((x) => x.username == 'gmx').role, 'GM');
  });

  test('sign up: Admin first, then GM requests wait for approval, then log in with username + password', () async {
    final s = AppStore();
    // the very first account must be the Admin
    await expectLater(signUpAs(s, 'sara', 'secret1', role: 'GM'), throwsA(isA<RuleError>()));
    expect(await signUpAs(s, 'boss', 'Secret12', name: 'Boss Khan', phone: '+92 300 1234567'), isTrue);
    expect(s.current!.fullName, 'Boss Khan');
    expect(s.current!.phone, '+92 300 1234567');
    await s.logout();

    // a GM signs up: active and logged in at once, no approval
    expect(await signUpAs(s, 'Ali_GM', 'gmpass1', role: 'GM', owner: 'boss'), isTrue);
    expect(s.current!.role, 'GM');
    final ali = s.users.firstWhere((u) => u.username == 'Ali_GM');
    expect(ali.isPending, isFalse);
    await s.logout();

    // now the GM logs in with exactly what was typed at sign-up (username is not case sensitive)
    await s.login('ali_gm', 'gmpass1');
    expect(s.current!.role, 'GM');
    await expectLater(s.approveUser(ali.id), throwsA(isA<RuleError>())); // GMs cannot approve
    await s.logout();
    await expectLater(s.login('ali_gm', 'Gmpass1'), throwsA(isA<RuleError>())); // password is case sensitive
    await s.login('ali_gm@sockflow.test', 'gmpass1'); // e-mail works too
  });

  test('sign up checks every field', () async {
    final s = AppStore();
    Future<void> bad({String name = 'Boss', String email = 'b@x.com', String user = 'boss', String phone = '03001234567', String pass = 'secret1'}) =>
        expectLater(
            s.signUp(SignUpData(name: name, email: email, username: user, phone: phone, role: 'Admin', password: pass)),
            throwsA(isA<RuleError>()));
    await bad(name: ' ');
    await bad(email: 'not-an-email');
    await bad(user: 'ab');
    await bad(user: 'has space');
    await bad(phone: 'abc');
    await bad(phone: '123');
    await bad(pass: '12345');
    expect(s.users, isEmpty);
    await signUpAs(s, 'boss', 'secret1', email: 'boss@x.com');
    await s.logout();
    // duplicate username / email are refused
    await expectLater(signUpAs(s, 'BOSS', 'secret1', role: 'GM', owner: 'boss', email: 'other@x.com'), throwsA(isA<RuleError>()));
    await expectLater(signUpAs(s, 'other', 'secret1', role: 'GM', owner: 'boss', email: 'boss@x.com'), throwsA(isA<RuleError>()));
    expect(s.users.length, 1);
  });

  test('Admin can remove a GM who signed up', () async {
    final s = AppStore();
    await signUpAs(s, 'boss', 'secret1');
    await signUpAs(s, 'temp', 'secret2', role: 'GM', owner: 'boss');
    await s.logout();
    await s.login('boss', 'secret1');
    final gm = s.users.firstWhere((u) => u.username == 'temp');
    await s.deleteUser(gm.id);
    expect(s.users.any((u) => u.username == 'temp'), isFalse);
  });

  test('record ids are real UUIDs (Supabase uuid columns reject anything else)', () {
    final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final ids = {for (var i = 0; i < 500; i++) uid()};
    expect(ids.length, 500); // no duplicates
    expect(ids.every(uuid.hasMatch), isTrue);
  });
}
