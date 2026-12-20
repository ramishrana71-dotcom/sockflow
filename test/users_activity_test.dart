import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/screens/users_screen.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';
import 'helpers.dart';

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
    await signUpAs(s, 'boss', 'secret1');
    await addGmAs(s, 'manager', 'secret2');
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
    await t.tap(find.text('Test GM'));
    await t.pumpAndSettle();
    expect(find.text('Production: Ankle'), findsOneWidget);
    expect(find.textContaining('1 records entered'), findsOneWidget);
  });

  testWidgets('Admin sees a sign-up request and approves it', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final s = AppStore();
    await signUpAs(s, 'boss', 'secret1');
    await s.logout();
    await signUpAs(s, 'sara_gm', 'secret2', role: 'GM', name: 'Sara Khan', phone: '03211234567');
    await s.login('boss', 'secret1');

    await t.pumpWidget(StoreScope(
      store: s,
      child: MaterialApp(theme: buildTheme(), home: const Scaffold(body: UsersScreen())),
    ));
    await t.pumpAndSettle();

    expect(find.textContaining('Waiting for approval (1)'), findsOneWidget);
    expect(find.text('Sara Khan'), findsOneWidget);
    expect(find.textContaining('03211234567'), findsOneWidget);
    await t.tap(find.byTooltip('Approve as GM'));
    await t.pumpAndSettle();
    expect(find.textContaining('Waiting for approval'), findsNothing);
    expect(s.users.firstWhere((u) => u.username == 'sara_gm').role, 'GM');
  });

  testWidgets('Admin adds a GM from the Add GM dialog', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final s = AppStore();
    await signUpAs(s, 'boss', 'secret1');
    await t.pumpWidget(StoreScope(
      store: s,
      child: MaterialApp(theme: buildTheme(), home: const Scaffold(body: UsersScreen())),
    ));
    await t.pumpAndSettle();

    await t.tap(find.text('Add GM'));
    await t.pumpAndSettle();
    final f = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
    expect(f, findsNWidgets(5));
    await t.enterText(f.at(0), 'Hamza Ali');
    await t.enterText(f.at(1), 'hamza@example.com');
    await t.enterText(f.at(2), 'hamza_gm');
    await t.enterText(f.at(3), '03001112233');
    await t.enterText(f.at(4), 'hamzapass');
    await t.tap(find.widgetWithText(FilledButton, 'Add GM'));
    await t.pumpAndSettle();

    final gm = s.users.firstWhere((u) => u.username == 'hamza_gm');
    expect(gm.role, 'GM');
    expect(gm.fullName, 'Hamza Ali');
    expect(find.text('Hamza Ali'), findsOneWidget);
    await s.logout();
    await s.login('hamza_gm', 'hamzapass'); // active at once, logs in with the username
    expect(s.current!.role, 'GM');
  });
}
