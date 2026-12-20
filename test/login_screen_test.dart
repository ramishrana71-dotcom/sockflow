import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/screens/login_screen.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';

import 'helpers.dart';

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

/// The form is taller than a phone screen (it scrolls), so scroll the button into view first.
Future<void> _tapButton(WidgetTester t, String label) async {
  final b = find.widgetWithText(FilledButton, label);
  await t.ensureVisible(b);
  await t.pump();
  await t.tap(b);
}

void main() {
  testWidgets('first run: Sign Up form creates the Admin with every field', (t) async {
    final s = await _open(t);
    expect(find.text('Create Admin Account'), findsOneWidget);
    final fields = find.byType(TextFormField);
    // name, email, username, phone, password, confirm
    expect(fields, findsNWidgets(6));
    await t.enterText(fields.at(0), 'Ramish Farooq');
    await t.enterText(fields.at(1), 'ramish@example.com');
    await t.enterText(fields.at(2), 'ramish');
    await t.enterText(fields.at(3), '0300 1234567');
    await t.enterText(fields.at(4), 'Rana6768');
    await t.pump();
    expect(find.text('Fair'), findsOneWidget); // strength meter reacts
    await t.enterText(fields.at(5), 'Rana6768');
    await _tapButton(t, 'Sign Up');
    await t.pump(const Duration(seconds: 1));
    expect(s.users.length, 1);
    expect(s.current!.isAdmin, isTrue);
    expect(s.current!.username, 'ramish');
    expect(s.current!.fullName, 'Ramish Farooq');
    expect(s.current!.phone, '0300 1234567');
  });

  testWidgets('desktop: Sign In and Sign Up fit the window without scrolling or a scrollbar', (t) async {
    final store = AppStore();
    SharedPreferences.setMockInitialValues({});
    await signUpAs(store, 'boss', 'Secret12');
    await store.logout();
    await _open(t, store: store);
    t.view.physicalSize = const Size(1920, 890);
    await t.pump();

    double overflow() => t.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent;
    expect(overflow(), 0, reason: 'Sign In must fit');
    expect(find.byType(Scrollbar), findsNothing);

    await t.tap(find.text('Sign Up').first);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(TextFormField), findsNWidgets(6));
    expect(overflow(), 0, reason: 'two-column Sign Up must fit');
    expect(t.takeException(), isNull);
  });

  testWidgets('sign up shows field errors and rejects mismatching passwords', (t) async {
    final s = await _open(t);
    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), 'R');
    await t.enterText(fields.at(1), 'nope');
    await t.enterText(fields.at(2), 'a b');
    await t.enterText(fields.at(3), 'abc');
    await t.enterText(fields.at(4), 'Rana6768');
    await t.enterText(fields.at(5), 'different');
    await _tapButton(t, 'Sign Up');
    await t.pump();
    expect(find.text('Enter your full name'), findsOneWidget);
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.textContaining('3-20 characters'), findsOneWidget);
    expect(find.text('Enter a valid phone number'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(s.users, isEmpty);
  });

  testWidgets('GM signs up on the Sign Up tab, waits for approval, then logs in with the same username + password', (t) async {
    final store = AppStore();
    SharedPreferences.setMockInitialValues({});
    await signUpAs(store, 'boss', 'Secret12');
    await store.logout();
    await _open(t, store: store);

    // default tab is Sign In; switch to Sign Up
    expect(find.text('Welcome Back'), findsOneWidget);
    await t.tap(find.text('Sign Up').first);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400)); // AnimatedSize starts on the first frame
    expect(find.text('Create Account'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await t.enterText(fields.at(0), 'Ali Raza');
    await t.enterText(fields.at(1), 'ali@example.com');
    await t.enterText(fields.at(2), 'ali_gm');
    await t.enterText(fields.at(3), '03211234567');
    await t.enterText(fields.at(4), 'gmpass1');
    await t.enterText(fields.at(5), 'gmpass1');
    await _tapButton(t, 'Sign Up');
    await t.pump(const Duration(seconds: 1));

    // back on Sign In with the username filled in and a confirmation note
    expect(store.current, isNull);
    expect(store.users.firstWhere((u) => u.username == 'ali_gm').isPending, isTrue);
    expect(find.textContaining('Admin approves'), findsOneWidget);
    expect(find.text('ali_gm'), findsOneWidget);

    // not approved yet -> login refused
    await t.enterText(find.byType(TextFormField).at(1), 'gmpass1');
    await _tapButton(t, 'Login');
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('waiting for Admin approval'), findsOneWidget);

    // the Admin approves (on his own login) ...
    await store.login('boss', 'Secret12');
    await store.approveUser(store.users.firstWhere((u) => u.username == 'ali_gm').id);
    await store.logout();
    await t.pump();

    // ... and now the same username + password gets in
    await t.enterText(find.byType(TextFormField).at(1), 'gmpass1');
    await _tapButton(t, 'Login');
    await t.pump(const Duration(seconds: 1));
    expect(store.current?.username, 'ali_gm');
    expect(store.current?.role, 'GM');
  });

  testWidgets('wrong password shows attempts left, 5th shows locked countdown', (t) async {
    final pre = AppStore();
    SharedPreferences.setMockInitialValues({});
    await signUpAs(pre, 'ramish', 'Rana6768');
    await pre.logout(notice: 'You were logged out after 5 min of inactivity.');
    await _open(t, store: pre);
    expect(find.textContaining('inactivity'), findsOneWidget);

    final fields = find.byType(TextFormField);
    for (var i = 0; i < 5; i++) {
      await t.enterText(fields.at(0), 'ramish');
      await t.enterText(fields.at(1), 'wrong$i');
      await _tapButton(t, 'Login');
      await t.pump(const Duration(milliseconds: 100));
      if (i == 0) expect(find.textContaining('4 attempts left'), findsOneWidget);
      if (i < 4) continue;
    }
    expect(find.textContaining('Locked - try again in'), findsOneWidget);
    // let the countdown finish so no timer is left pending
    await t.pump(const Duration(seconds: 31));
  });
}
