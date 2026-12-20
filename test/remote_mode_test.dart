import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/store.dart';

import 'fake_remote.dart';
import 'helpers.dart';

/// Same business rules, but with data on a (fake) shared server.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<AppStore> device(FakeServer srv) async {
    final s = AppStore(remote: FakeRemote(srv));
    await s.load();
    return s;
  }

  test('anyone can sign up as an owner; every owner gets a separate factory', () async {
    final srv = FakeServer();
    final a = await device(srv);
    await signUpAs(a, 'boss', 'Secret12', email: 'boss@sockflow.com');
    expect(a.current!.isAdmin, isTrue);
    await a.saveCustomer(name: 'ZAS');
    await a.addStockAdjustment(article: 'Ankle', pairs: 50, note: 'opening');

    // another phone: a second owner signs up and is logged in at once, no approval
    final b = await device(srv);
    expect(await signUpAs(b, 'partner', 'Secret12', email: 'partner@x.com'), isTrue);
    expect(b.current!.isAdmin, isTrue);
    // ... and sees an EMPTY factory (not boss's data)
    expect(b.customers, isEmpty);
    expect(b.stockOf('Ankle'), 0);
    await b.saveCustomer(name: 'ZAS'); // same name as boss's customer is fine: different factory
    await b.saveCustomer(name: 'Only Partner');

    final c = await device(srv);
    await signUpAs(c, 'third', 'Secret12', email: 'third@x.com');
    expect(c.customers, isEmpty);

    // each owner still has just their own data
    await a.reload();
    await b.reload();
    expect(a.customers.map((x) => x.name), ['ZAS']);
    expect(b.customers.map((x) => x.name).toSet(), {'ZAS', 'Only Partner'});
    expect(a.stockOf('Ankle'), 50);
    expect(b.stockOf('Ankle'), 0);
    // owner B cannot dispatch owner A's stock
    await expectLater(
        b.addDispatch(customerId: b.customers.first.id, article: 'Ankle', pairs: 10, amount: 1, tracking: '', date: DateTime.now()),
        throwsA(isA<RuleError>()));
    // users lists are separate too
    expect(a.users.map((u) => u.username), ['boss']);
    expect(srv.accounts.values.where((x) => x.role == 'Admin').length, 3);
    // duplicate email / username still refused
    final d = await device(srv);
    await expectLater(signUpAs(d, 'other', 'Secret12', email: 'boss@sockflow.com'), throwsA(isA<RuleError>()));
    await expectLater(signUpAs(d, 'boss', 'Secret12', email: 'x@x.com'), throwsA(isA<RuleError>()));
  });

  test('a GM joins the owner they name at once (no approval) and works only in that factory', () async {
    final srv = FakeServer();
    final a = await device(srv);
    await signUpAs(a, 'boss', 'Secret12', email: 'boss@sockflow.com');
    await a.saveCustomer(name: 'ZAS');
    final b = await device(srv);
    await signUpAs(b, 'partner', 'Secret12', email: 'partner@x.com');

    final g = await device(srv);
    // unknown or missing owner is refused
    await expectLater(signUpAs(g, 'gmali', 'Secret34', role: 'GM', owner: 'nobody', email: 'gm@x.com'), throwsA(isA<RuleError>()));
    await expectLater(signUpAs(g, 'gmali', 'Secret34', role: 'GM', email: 'gm@x.com'), throwsA(isA<RuleError>()));
    // the owner can be named by username (any case) or e-mail; the GM is in straight away
    expect(await signUpAs(g, 'gmali', 'Secret34', role: 'GM', owner: 'BOSS', email: 'gm@x.com'), isTrue);
    expect(g.current?.role, 'GM');
    expect(g.isAdmin, isFalse);
    expect(g.customers.map((x) => x.name), ['ZAS']); // boss's factory, not partner's
    await g.logout();
    await g.login('gmali', 'Secret34');
    expect(g.current?.role, 'GM');

    // the owner sees him; the other owner does not
    await a.reload();
    expect(a.users.any((u) => u.username == 'gmali'), isTrue);
    await b.reload();
    expect(b.users.any((u) => u.username == 'gmali'), isFalse);
  });

  test('the same username + password logs in again from any device', () async {
    final srv = FakeServer();
    final a = await device(srv);
    await signUpAs(a, 'boss', 'Secret12', email: 'boss@sockflow.com');
    await a.logout();

    final b = await device(srv);
    await expectLater(b.login('boss', 'wrong'), throwsA(isA<RuleError>()));
    await expectLater(b.login('nobody', 'Secret12'), throwsA(isA<RuleError>()));
    await b.login('boss', 'Secret12');
    expect(b.current!.username, 'boss');
    expect(b.current!.email, 'boss@sockflow.com');
    expect(b.isAdmin, isTrue);
  });

  test('data is shared between devices and stock rules hold', () async {
    final srv = FakeServer();
    final a = await device(srv);
    await signUpAs(a, 'boss', 'Secret12', email: 'boss@sockflow.com');
    await a.saveCustomer(name: 'ZAS');
    await a.addProduction(date: DateTime.now(), article: 'Ankle', machine: '1', totalPairs: 600, acceptedPairs: 600, defectivePairs: 0);
    await a.addStockAdjustment(article: 'Ankle', pairs: 100, note: 'opening');
    expect(a.stockOf('Ankle'), 700);

    // second phone sees the same data after logging in
    await addGmAs(a, 'gmone', 'Secret34', email: 'gm@sockflow.com');
    final b = await device(srv);
    await b.login('gmone', 'Secret34');
    expect(b.isAdmin, isFalse);
    expect(b.customers.single.name, 'ZAS');
    expect(b.stockOf('Ankle'), 700);

    // the GM dispatches; the Admin refreshes and sees reduced stock
    final d = await b.addDispatch(customerId: b.customers.first.id, article: 'Ankle', pairs: 500, amount: 99, tracking: '', date: DateTime.now());
    expect(d.invoiceNo, startsWith('INV-SRV'));
    await a.reload();
    expect(a.stockOf('Ankle'), 200);
    await expectLater(a.addDispatch(customerId: a.customers.first.id, article: 'Ankle', pairs: 201, amount: 1, tracking: '', date: DateTime.now()), throwsA(isA<RuleError>()));

    // a GM cannot create accounts
    await expectLater(addGmAs(b, 'xuser', 'Secret56', email: 'x@x.com'), throwsA(isA<RuleError>()));
  });

  test('session restore keeps the user signed in on the same device', () async {
    final srv = FakeServer();
    final remote = FakeRemote(srv);
    final a = AppStore(remote: remote);
    await a.load();
    await signUpAs(a, 'boss', 'Secret12', email: 'boss@sockflow.com');

    final again = AppStore(remote: remote); // app restarted, same device session
    await again.load();
    expect(again.current?.username, 'boss');
  });

  test('logout clears business data from memory', () async {
    final srv = FakeServer();
    final a = await device(srv);
    await signUpAs(a, 'boss', 'Secret12', email: 'boss@sockflow.com');
    await a.saveCustomer(name: 'ZAS');
    await a.logout();
    expect(a.customers, isEmpty);
    expect(a.current, isNull);
  });

  test('Admin sees everything a GM enters, stamped with the GM name', () async {
    final srv = FakeServer();
    final admin = await device(srv);
    await signUpAs(admin, 'boss', 'Secret12', email: 'boss@sockflow.com');
    await admin.saveCustomer(name: 'ZAS');

    // the GM signs up on his own phone (naming the owner) and is in at once
    final gm = await device(srv);
    expect(await signUpAs(gm, 'gmali', 'Secret34', role: 'GM', owner: 'boss', email: 'gm@sockflow.com'), isTrue);
    expect(gm.current?.role, 'GM');
    await gm.addProduction(date: DateTime.now(), article: 'Ankle', machine: '1', totalPairs: 120, acceptedPairs: 100, defectivePairs: 20);
    await gm.addOrder(customerId: gm.customers.first.id, article: 'Ankle', pairs: 60, amount: 900);
    await gm.addStockAdjustment(article: 'Ankle', pairs: 12, note: 'opening');

    await admin.reload(); // Admin pulls the latest from the server
    expect(admin.productions.single.by, 'gmali');
    expect(admin.orders.single.by, 'gmali');
    expect(admin.adjustments.single.by, 'gmali');
    expect(admin.customers.single.by, 'boss');

    final st = admin.statsFor('gmali');
    expect(st.productions.length, 1);
    expect(st.orders.length, 1);
    expect(st.adjustments.length, 1);
    expect(st.total, 3);
    expect(admin.statsFor('boss').customers, 1);
    expect(srv.activity.any((a) => a.startsWith('gmali: ')), isTrue);
  });
}
