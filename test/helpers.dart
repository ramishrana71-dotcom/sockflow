import 'package:sockflow_app/remote.dart';
import 'package:sockflow_app/store.dart';

/// Signs up with the full Sign Up form data (role Admin by default).
/// Returns true when the new account is logged in straight away.
Future<bool> signUpAs(
  AppStore s,
  String username,
  String password, {
  String role = 'Admin',
  String? email,
  String name = 'Test User',
  String phone = '0300 1234567',
  String owner = '',
}) =>
    s.signUp(SignUpData(
      name: name,
      email: email ?? '$username@sockflow.test',
      username: username,
      phone: phone,
      role: role,
      password: password,
      ownerUsername: owner,
    ));

/// Admin adds a GM directly (active at once).
Future<void> addGmAs(
  AppStore s,
  String username,
  String password, {
  String? email,
  String name = 'Test GM',
  String phone = '0321 7654321',
}) =>
    s.addGm(SignUpData(
      name: name,
      email: email ?? '$username@sockflow.test',
      username: username,
      phone: phone,
      role: 'GM',
      password: password,
    ));
