import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/screens/shell.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';
import 'helpers.dart';

void main() {
  for (final size in const [Size(320, 640), Size(390, 844), Size(768, 1024), Size(1400, 900)]) {
    testWidgets('every module renders with data at ${size.width.toInt()}px', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

      final s = AppStore();
      await signUpAs(s, 'salman', 'secret1');
      await addGmAs(s, 'manager', 'secret2');
      await s.saveMaterial(name: 'Lycra very long material name for testing', qtyKg: 1234567.5, pricePerKg: 0);
      await s.saveCustomer(name: 'ZAS Textile International Traders Pvt Ltd', phone: '0300', address: 'Some long address line, Faisalabad, Pakistan');
      await s.addStockAdjustment(article: 'Manual Opening Stock Article', pairs: 24000, note: 'opening stock from the old register');
      final c = s.customers.first;
      await s.addProduction(date: DateTime(2026, 12, 14), article: 'Ankle Premium Cotton Sports', machine: '02', totalPairs: 60000, acceptedPairs: 54000, defectivePairs: 6000);
      await s.addOrder(customerId: c.id, article: 'Ankle Premium Cotton Sports', pairs: 12000, amount: 5000000);
      await s.addDispatch(customerId: c.id, article: 'Ankle Premium Cotton Sports', pairs: 3000, amount: 145000, tracking: 'TRK123456', date: DateTime(2026, 12, 15), orderId: s.orders.first.id);

      await t.pumpWidget(StoreScope(store: s, child: MaterialApp(theme: buildTheme(), home: const Shell())));
      await t.pumpAndSettle();

      final wide = size.width >= 900;
      final titles = ['Dashboard', 'Inventory', 'Production', 'Stock', 'Quality Control', 'Orders', 'Dispatch', 'Customers', 'User Management'];
      final labels = ['Home', 'Inventory', 'Production', 'Stock', 'Quality', 'Orders', 'Dispatch', 'Customers', 'Users'];
      for (var i = 0; i < titles.length; i++) {
        if (wide) {
          await t.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text(labels[i])).first);
        } else {
          t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
          await t.pumpAndSettle();
          final item = find.descendant(of: find.byType(Drawer), matching: find.text(titles[i]));
          await t.scrollUntilVisible(item, 60,
              scrollable: find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)).first);
          await t.ensureVisible(item);
          await t.pumpAndSettle();
          await t.tap(item);
        }
        await t.pumpAndSettle();
        expect(find.text('SockFlow - ${titles[i]}'), findsOneWidget, reason: titles[i]);
        expect(t.takeException(), isNull, reason: 'overflow/exception on ${titles[i]} @ ${size.width}');
      }
    });
  }
}

