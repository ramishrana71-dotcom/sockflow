import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/models.dart';
import 'package:sockflow_app/screens/dispatch_screen.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';
import 'helpers.dart';

void main() {
  testWidgets('choosing a customer fills the invoice from their pending order', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final s = AppStore();
    await signUpAs(s, 'salman', 'secret1');
    await s.saveCustomer(name: 'ZAS Textile');
    for (final a in ['Ankle', 'Lofer']) {
      await s.addProduction(date: DateTime(2026, 12, 14), article: a, machine: '1', totalPairs: 600, acceptedPairs: 600, defectivePairs: 0);
    }
    await s.addOrderBatch(customerId: s.customers.first.id, lines: const [
      OrderLine(article: 'Ankle', pairs: 240, amount: 2400),
      OrderLine(article: 'Lofer', pairs: 1200, amount: 6000), // only 600 in stock
    ]);

    await t.pumpWidget(StoreScope(
      store: s,
      child: MaterialApp(theme: buildTheme(), home: Scaffold(body: DispatchDialog(store: s))),
    ));
    await t.pumpAndSettle();

    await t.tap(find.text('Customer / Trader'));
    await t.pumpAndSettle();
    await t.tap(find.text('ZAS Textile').last);
    await t.pumpAndSettle();

    expect(find.text('Pending order of this customer'), findsOneWidget);
    expect(find.text('Item 1'), findsOneWidget);
    expect(find.text('Item 2'), findsOneWidget); // both articles were loaded
    expect(t.takeException(), isNull);

    await t.tap(find.text('Create Invoice'));
    await t.pumpAndSettle();
    expect(s.invoices.length, 1);
    expect(s.invoices.first.length, 2);
    expect(s.stockOf('Lofer'), 0); // as much as stock allowed
    expect(s.stockOf('Ankle'), 360);
  });
}
