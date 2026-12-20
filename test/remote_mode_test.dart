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

  test('first device creates THE Admin; nobody can create a second one', () async {
    final srv = FakeServer();
    final a = await device(srv);
    expect(a.canCreateAdmin, isTrue);
    await signUpAs(a, 'boss', 'Secret12', email: 'boss@sockflow.com');
    expect(a.current!.isAdmin, isTrue);

    // another phone: the "create admin" option is gone, and forcing it fails
    final b = await device(srv);
    expect(b.canCreateAdmin, isFalse);
    await expectLater(signUpAs(b, 'other', 'Secret12', email: 'other@x.com'), throwsA(isA<RuleError>()));
    await expectLater(signUpAs(b, 'boss2', 'Secret12', role: 'GM', email: 'boss@sockflow.com'), throwsA(isA<RuleError>()));
    expect(srv.accounts.values.where((x) => x.role == 'Admin').length, 1);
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

    // the GM signs up on his own phone, the Admin approves, then he logs in
    final gm = await device(srv);
    expect(await signUpAs(gm, 'gmali', 'Secret34', role: 'GM', email: 'gm@sockflow.com'), isFalse);
    expect(gm.current, isNull);
    await expectLater(gm.login('gmali', 'Secret34'), throwsA(isA<RuleError>())); // not approved yet
    await admin.reload();
    final req = admin.users.firstWhere((u) => u.username == 'gmali');
    expect(req.isPending, isTrue);
    await admin.approveUser(req.id);
    await gm.login('gmali', 'Secret34');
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
