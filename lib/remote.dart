import 'models.dart';
import 'store.dart' show RuleError;

/// Wrong e-mail / password (counts towards the login lock).
class AuthFailed extends RuleError {
  AuthFailed(super.message);
}

/// What the Sign Up form collects.
class SignUpData {
  final String name;
  final String email;
  final String username;
  final String phone;

  /// Role the person asks for: 'Admin' (only while no Admin exists) or 'GM'.
  final String role;
  final String password;
  const SignUpData({
    required this.name,
    required this.email,
    required this.username,
    required this.phone,
    required this.role,
    required this.password,
  });
}

/// Everything the app needs after a successful login.
class RemoteData {
  final List<AppUser> users; // only filled for Admins
  final List<RawMaterial> materials;
  final List<Customer> customers;
  final List<Production> productions;
  final List<Order> orders;
  final List<Dispatch> dispatches;
  final List<StockAdjustment> adjustments;
  final List<String> activity;
  final String businessName;
  const RemoteData({
    this.users = const [],
    this.materials = const [],
    this.customers = const [],
    this.productions = const [],
    this.orders = const [],
    this.dispatches = const [],
    this.adjustments = const [],
    this.activity = const [],
    this.businessName = 'GTA TEXTILES',
  });
}

/// The server side of SockFlow. [SupabaseRemote] is the real implementation;
/// every method throws [RuleError] with a readable message on failure.
abstract class Remote {
  // auth
  Future<AppUser?> restoreSession();
  Future<bool> adminExists();
  Future<bool> usernameAvailable(String username);

  /// [login] is a username or an e-mail address.
  Future<AppUser> signIn(String login, String password);

  /// Creates the account. The first account ever becomes the Admin; every
  /// later one comes back with role 'Pending' (and is signed out again) until
  /// the Admin approves it.
  Future<AppUser> signUp(SignUpData d);
  Future<void> signOut();
  /// Admin creates a GM directly (active at once, no approval needed).
  Future<void> createStaff(SignUpData d);

  /// Admin approves a Pending account (becomes GM).
  Future<void> approveUser(String id);
  Future<void> removeUser(String id);

  // data
  Future<RemoteData> loadAll({required bool includeUsers});
  Future<void> saveMaterial(RawMaterial m);
  Future<void> deleteMaterial(String id);
  Future<void> saveCustomer(Customer c);
  Future<void> deleteCustomer(String id);
  Future<void> saveProduction(Production p);
  Future<void> deleteProduction(String id);
  Future<void> saveOrder(Order o);
  Future<void> deleteOrder(String id);
  Future<void> saveAdjustment(StockAdjustment a);

  /// Atomic on the server: re-checks stock and order balance, numbers the invoice.
  Future<Dispatch> createDispatch({
    required String customerId,
    required String article,
    required int pairs,
    required double amount,
    required String tracking,
    required DateTime date,
    String? orderId,
  });

  Future<void> setBusinessName(String name);
  Future<void> log(String message);
}
