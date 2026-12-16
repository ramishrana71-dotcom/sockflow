import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/screens/login_screen.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';

Future<AppStore> _open(WidgetTester t, {AppStore? store}) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(420, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final s = store ?? AppStore();
  await t.pumpWidget(StoreScope(store: s, child: MaterialApp(theme: buildTheme(), home: const LoginScreen())));
  await t.pump(const Duration(seconds: 1));
  return s;
}

void main() {
  testWidgets('first run: Create Account really creates the Admin (regression)', (t) async {
    final s = await _open(t);
    expect(find.text('Create Admin Account'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), 'ramish');
    await t.enterText(fields.at(1), 'Rana6768');
    await t.pump();
    expect(find.text('Fair'), findsOneWidget); // strength meter reacts
    await t.enterText(fields.at(2), 'Rana6768');
    await t.tap(find.widgetWithText(FilledButton, 'Create Account'));
    await t.pump(const Duration(seconds: 1));
    expect(s.users.length, 1);
    expect(s.current!.isAdmin, isTrue);
    expect(find.text('Invalid username or password.'), findsNothing);
  });

  testWidgets('wrong password shows attempts left, 5th shows locked countdown', (t) async {
    final pre = AppStore();
    SharedPreferences.setMockInitialValues({});
    await pre.register('ramish', 'Rana6768');
    await pre.logout(notice: 'You were logged out after 5 min of inactivity.');
    await _open(t, store: pre);
    expect(find.textContaining('inactivity'), findsOneWidget);

    final fields = find.byType(TextFormField);
    for (var i = 0; i < 5; i++) {
      await t.enterText(fields.at(0), 'ramish');
      await t.enterText(fields.at(1), 'wrong$i');
      await t.tap(find.widgetWithText(FilledButton, 'Login'));
      await t.pump(const Duration(milliseconds: 100));
      if (i == 0) expect(find.textContaining('4 attempts left'), findsOneWidget);
      if (i < 4) continue;
    }
    expect(find.textContaining('Locked - try again in'), findsOneWidget);
    // let the countdown finish so no timer is left pending
    await t.pump(const Duration(seconds: 31));
  });
}
