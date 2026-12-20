import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/screens/shell.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';
import 'package:sockflow_app/widgets/vip_nav_bar.dart';
import 'helpers.dart';

Future<AppStore> _pump(WidgetTester t, Size size) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final store = AppStore();
  await signUpAs(store, 'salman', 'secret1');
  await t.pumpWidget(StoreScope(
    store: store,
    child: MaterialApp(theme: buildTheme(), home: const Shell()),
  ));
  await t.pumpAndSettle();
  return store;
}

void main() {
  testWidgets('phone: nav bar sits at the bottom, drawer opens and closes', (t) async {
    await _pump(t, const Size(390, 844));
    final r = t.getRect(find.byType(VipNavBar));
    expect(r.bottom, closeTo(844, 1));
    expect(r.height, lessThan(100));

    // open the drawer from the More button, then close with the X button
    await t.tap(find.byIcon(Icons.grid_view_rounded));
    await t.pumpAndSettle();
    expect(find.text('Inventory'), findsOneWidget);
    await t.tap(find.byIcon(Icons.close_rounded));
    await t.pumpAndSettle();
    expect(find.text('Inventory'), findsNothing);

    // navigate through the bar
    await t.tap(find.byIcon(Icons.precision_manufacturing_outlined));
    await t.pumpAndSettle();
    expect(find.text('SockFlow - Production'), findsOneWidget);
  });

  testWidgets('small phone and desktop render without overflow', (t) async {
    await _pump(t, const Size(320, 640));
    expect(t.takeException(), isNull);
    await _pump(t, const Size(1400, 900));
    expect(t.takeException(), isNull);
    expect(find.byType(NavigationRail), findsOneWidget);
  });

  testWidgets('"Add Stock" shortcut in the side menu and the desktop rail', (t) async {
    await _pump(t, const Size(390, 844));
    t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await t.pumpAndSettle();
    await t.tap(find.text('Add Stock'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Add Stock'), findsWidgets);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();

    await _pump(t, const Size(1400, 900));
    await t.tap(find.widgetWithText(FilledButton, 'Add Stock'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
