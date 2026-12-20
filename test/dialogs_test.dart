import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/screens/shell.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';
import 'helpers.dart';

void main() {
  testWidgets('all form dialogs fit a 320x560 phone', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(320, 560);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final s = AppStore();
    await signUpAs(s, 'salman', 'secret1');
    await s.saveCustomer(name: 'ZAS Textile');
    await s.addProduction(date: DateTime(2026, 12, 14), article: 'Ankle', machine: '1', totalPairs: 1200, acceptedPairs: 1200, defectivePairs: 0);
    await s.addOrder(customerId: s.customers.first.id, article: 'Ankle', pairs: 600, amount: 5000);

    await t.pumpWidget(StoreScope(store: s, child: MaterialApp(theme: buildTheme(), home: const Shell())));
    await t.pumpAndSettle();

    final tabs = {
      'Inventory': 'Add Material',
      'Production': 'Add Production',
      'Stock': 'Add Stock',
      'Orders': 'New Order',
      'Dispatch': 'New Dispatch',
      'Customers': 'Add Customer',
      'User Management': 'Add GM',
    };
    for (final e in tabs.entries) {
      t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await t.pumpAndSettle();
      final item = find.descendant(of: find.byType(Drawer), matching: find.text(e.key));
      await t.scrollUntilVisible(item, 60,
          scrollable: find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)).first);
      await t.ensureVisible(item);
      await t.pumpAndSettle();
      await t.tap(item);
      await t.pumpAndSettle();
      await t.tap(find.text(e.value));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget, reason: e.value);
      expect(t.takeException(), isNull, reason: 'dialog ${e.value}');
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
    }
  });
}
