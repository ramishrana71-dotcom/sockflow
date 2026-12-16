import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/screens/users_screen.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';

void main() {
  testWidgets('Admin sees each GM\'s entries on the Users screen', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final s = AppStore();
    await s.register('boss', 'secret1');
    await s.addGm('manager', 'secret2');
    await s.logout();
    await s.login('manager', 'secret2');
    await s.addProduction(date: DateTime(2026, 12, 14), article: 'Ankle', machine: '02', totalPairs: 600, acceptedPairs: 540, defectivePairs: 60);
    expect(s.productions.single.by, 'manager');
    await s.logout();
    await s.login('boss', 'secret1');

    await t.pumpWidget(StoreScope(
      store: s,
      child: MaterialApp(theme: buildTheme(), home: const Scaffold(body: UsersScreen())),
    ));
    await t.pumpAndSettle();

    expect(find.text('1 production'), findsOneWidget);
    await t.tap(find.text('manager'));
    await t.pumpAndSettle();
    expect(find.text('Production: Ankle'), findsOneWidget);
    expect(find.textContaining('1 records entered'), findsOneWidget);
  });
}
