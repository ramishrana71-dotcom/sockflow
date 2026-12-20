import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sockflow_app/screens/shell.dart';
import 'package:sockflow_app/store.dart';
import 'package:sockflow_app/theme.dart';
import 'helpers.dart';

void main() {
  testWidgets('inactivity logs the user out; touching resets the timer', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);

    final s = AppStore();
    await signUpAs(s, 'salman', 'secret1');
    await t.pumpWidget(StoreScope(
      store: s,
      child: MaterialApp(theme: buildTheme(), home: const Shell(idleTimeout: Duration(minutes: 2))),
    ));
    await t.pump(const Duration(minutes: 1));
    expect(s.current, isNotNull);

    // activity restarts the countdown
    await t.tapAt(const Offset(200, 400));
    await t.pump(const Duration(minutes: 1, seconds: 30));
    expect(s.current, isNotNull);

    await t.pump(const Duration(minutes: 1));
    expect(s.current, isNull);
    expect(s.notice, contains('inactivity'));
  });
}
