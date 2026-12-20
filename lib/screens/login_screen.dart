import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../remote.dart' show SignUpData;
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _form = GlobalKey<FormState>();
  // Sign In
  final _loginId = TextEditingController();
  // Sign Up
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _username = TextEditingController();
  final _phone = TextEditingController();
  final _owner = TextEditingController(); // a GM names the owner whose factory they join
  // both
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  late final AnimationController _bg;
  bool _hide = true;
  bool _busy = false;
  bool? _signUp; // null = decide from the store (first run -> Sign Up)
  String? _role; // null = default for the current situation
  String? _error;
  String? _info;
  Timer? _lockTimer;
  int _lockLeft = 0;

  @override
  void initState() {
    super.initState();
    _bg = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _bg.dispose();
    for (final c in [
      _loginId,
      _owner,
      _name,
      _email,
      _username,
      _phone,
      _pass,
      _pass2,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Owners start a factory of their own, so that is the default on a Supabase
  /// connection. A device without Supabase has one owner: after the first
  /// account the only thing left to sign up as is a GM.
  String _defaultRole(AppStore store) =>
      (store.isRemote || store.canCreateAdmin) ? 'Admin' : 'GM';

  void _setMode(bool signUp) {
    _lockTimer?.cancel();
    setState(() {
      _signUp = signUp;
      _error = null;
      _info = null;
      _lockLeft = 0;
      _pass.clear();
      _pass2.clear();
    });
    _form.currentState?.reset();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    final store = StoreScope.of(context);
    final signingUp = _signUp ?? store.canCreateAdmin;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      if (signingUp) {
        final role = _role ?? _defaultRole(store);
        final loggedIn = await store.signUp(
          SignUpData(
            name: _name.text,
            email: _email.text,
            username: _username.text,
            phone: _phone.text,
            role: role,
            password: _pass.text,
            ownerUsername: _owner.text,
          ),
        );
        if (!loggedIn && mounted) {
          // Saved, but not logged in (only old accounts that were still waiting).
          final user = _username.text.trim();
          setState(() {
            _signUp = false;
            _loginId.text = user;
            _info =
                'Account created! You can log in as "$user".';
            for (final c in [_name, _email, _username, _phone, _owner, _pass, _pass2]) {
              c.clear();
            }
            _role = null;
          });
          _form.currentState?.reset();
        }
      } else {
        await store.login(_loginId.text, _pass.text);
      }
    } on RuleError catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
        if (!signingUp) _startLockCountdown(store);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// If this username is locked out, tick a visible countdown once a second.
  void _startLockCountdown(AppStore store) {
    _lockTimer?.cancel();
    final left = store.lockSecondsLeft(_loginId.text);
    if (left <= 0) {
      setState(() => _lockLeft = 0);
      return;
    }
    setState(() => _lockLeft = left);
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final l = store.lockSecondsLeft(_loginId.text);
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        _lockLeft = l;
        if (l <= 0) _error = null;
      });
      if (l <= 0) t.cancel();
    });
  }

  Widget _blob(
    double t,
    double phase,
    Color color,
    double size,
    Alignment base,
  ) {
    final a = (t * 2 * pi) + phase;
    return Align(
      alignment: Alignment(base.x + 0.25 * sin(a), base.y + 0.25 * cos(a)),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withValues(alpha: 0.55), color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final firstRun = store.canCreateAdmin;
    // Before any Admin exists the only sensible thing is "create the Admin".
    final registering = firstRun || (_signUp ?? false);
    final role = _role ?? _defaultRole(store);
    final size = MediaQuery.sizeOf(context);
    // Shrink the header on shorter windows so the form fits without scrolling.
    final compact = size.height < 960;
    // Sign-up fields go two per row on wide windows.
    final wide = registering && size.width >= 760;

    return Scaffold(
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(gradient: AppColors.heroGradient),
          ),
          AnimatedBuilder(
            animation: _bg,
            builder: (context, _) => Stack(
              children: [
                _blob(
                  _bg.value,
                  0,
                  AppColors.violet,
                  420,
                  const Alignment(-0.9, -0.8),
                ),
                _blob(
                  _bg.value,
                  2,
                  AppColors.cyan,
                  360,
                  const Alignment(0.9, 0.2),
                ),
                _blob(
                  _bg.value,
                  4,
                  AppColors.purple,
                  460,
                  const Alignment(-0.3, 0.95),
                ),
              ],
            ),
          ),
          SafeArea(
            child: Center(
              // The page still scrolls on small screens, but without a visible scrollbar.
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context)
                    .copyWith(scrollbars: false),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(compact ? 14 : 20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutCubic,
                    constraints: BoxConstraints(maxWidth: wide ? 720 : 440),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, ch) => Opacity(
                        opacity: v,
                        child: Transform.translate(
                          offset: Offset(0, 40 * (1 - v)),
                          child: ch,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: EdgeInsets.all(compact ? 12 : 18),
                            decoration: BoxDecoration(
                              gradient: AppColors.accentGradient,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.violet.withValues(
                                    alpha: 0.6,
                                  ),
                                  blurRadius: 36,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.layers_rounded,
                              color: Colors.white,
                              size: compact ? 34 : 46,
                            ),
                          ),
                          SizedBox(height: compact ? 10 : 18),
                          ShaderMask(
                            shaderCallback: (r) => const LinearGradient(
                              colors: [Colors.white, Color(0xFFD8B4FE)],
                            ).createShader(r),
                            child: Text(
                              'SockFlow',
                              style: TextStyle(
                                fontSize: compact ? 32 : 40,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.2,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Factory Management System',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 15,
                              letterSpacing: 0.6,
                            ),
                          ),
                          SizedBox(height: compact ? 16 : 26),
                          Container(
                            padding: EdgeInsets.all(compact ? 18 : 24),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  blurRadius: 40,
                                  offset: const Offset(0, 20),
                                ),
                              ],
                            ),
                            child: Form(
                              key: _form,
                              child: AnimatedSize(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeOutCubic,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (!firstRun) ...[
                                      _ModeSwitch(
                                        signUp: registering,
                                        enabled: !_busy,
                                        onChanged: _setMode,
                                      ),
                                      const SizedBox(height: 18),
                                    ],
                                    Text(
                                      firstRun
                                          ? 'Create Admin Account'
                                          : (registering
                                                ? 'Create Account'
                                                : 'Welcome Back'),
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                    if (firstRun)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 4),
                                        child: Text(
                                          'First account becomes the Admin.',
                                          style: TextStyle(
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ),
                                    if (store.notice != null)
                                      Container(
                                        margin: const EdgeInsets.only(top: 12),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: AppColors.orange.withValues(
                                            alpha: 0.12,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: AppColors.orange.withValues(
                                              alpha: 0.4,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.lock_clock_rounded,
                                              color: AppColors.orange,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                store.notice!,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (_info != null)
                                      Container(
                                        margin: const EdgeInsets.only(top: 12),
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: AppColors.teal.withValues(
                                            alpha: 0.12,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: AppColors.teal.withValues(
                                              alpha: 0.4,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.check_circle_rounded,
                                              color: AppColors.teal,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                _info!,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    const SizedBox(height: 18),
                                    if (registering) ...[
                                      _pair(
                                        wide,
                                        TextFormField(
                                          controller: _name,
                                          textInputAction: TextInputAction.next,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          autofillHints: const [
                                            AutofillHints.name,
                                          ],
                                          decoration: const InputDecoration(
                                            labelText: 'Full name',
                                            prefixIcon: Icon(
                                              Icons.badge_outlined,
                                            ),
                                          ),
                                          validator: (v) =>
                                              (v == null || v.trim().length < 2)
                                              ? 'Enter your full name'
                                              : null,
                                        ),
                                        TextFormField(
                                          controller: _email,
                                          textInputAction: TextInputAction.next,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          autofillHints: const [
                                            AutofillHints.email,
                                          ],
                                          decoration: const InputDecoration(
                                            labelText: 'Email',
                                            prefixIcon: Icon(
                                              Icons.alternate_email_rounded,
                                            ),
                                          ),
                                          validator: emailError,
                                        ),
                                      ),
                                      _pair(
                                        wide,
                                        TextFormField(
                                          controller: _username,
                                          textInputAction: TextInputAction.next,
                                          autofillHints: const [
                                            AutofillHints.newUsername,
                                          ],
                                          decoration: InputDecoration(
                                            labelText: wide
                                                ? 'Username (used to log in)'
                                                : 'Username',
                                            helperText: wide
                                                ? null
                                                : 'You will log in with this',
                                            prefixIcon: const Icon(
                                              Icons.person_rounded,
                                            ),
                                          ),
                                          validator: usernameError,
                                        ),
                                        TextFormField(
                                          controller: _phone,
                                          textInputAction: TextInputAction.next,
                                          keyboardType: TextInputType.phone,
                                          autofillHints: const [
                                            AutofillHints.telephoneNumber,
                                          ],
                                          decoration: const InputDecoration(
                                            labelText: 'Phone number',
                                            prefixIcon: Icon(
                                              Icons.phone_rounded,
                                            ),
                                          ),
                                          validator: phoneError,
                                        ),
                                      ),
                                      _pair(
                                        wide,
                                        DropdownButtonFormField<String>(
                                          key: ValueKey('role-$firstRun-$role'),
                                          isExpanded: true,
                                          initialValue: role,
                                          decoration: InputDecoration(
                                            labelText: 'Role',
                                            prefixIcon: const Icon(
                                              Icons.admin_panel_settings_rounded,
                                            ),
                                            helperText: role == 'Admin'
                                                ? 'You get your own separate factory.'
                                                : 'Works in your owner\'s factory.',
                                            helperMaxLines: 2,
                                          ),
                                          items: [
                                            DropdownMenuItem(
                                              value: 'Admin',
                                              enabled: store.isRemote || firstRun,
                                              child: const Text('Admin (owner)'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'GM',
                                              enabled: store.isRemote || !firstRun,
                                              child: const Text('GM'),
                                            ),
                                          ],
                                          onChanged: (v) =>
                                              setState(() => _role = v),
                                        ),
                                        role == 'GM'
                                            ? TextFormField(
                                                controller: _owner,
                                                textInputAction:
                                                    TextInputAction.next,
                                                decoration: const InputDecoration(
                                                  labelText: "Owner's username",
                                                  helperText:
                                                      'Ask your owner for it.',
                                                  prefixIcon: Icon(
                                                    Icons.supervisor_account_rounded,
                                                  ),
                                                ),
                                                validator: (v) =>
                                                    (v == null || v.trim().isEmpty)
                                                    ? "Enter your owner's username"
                                                    : null,
                                              )
                                            : const SizedBox.shrink(),
                                        gap: false,
                                      ),
                                      const SizedBox(height: 14),
                                      _pair(
                                        wide,
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            _passwordField(registering),
                                            const SizedBox(height: 10),
                                            StrengthMeter(password: _pass.text),
                                          ],
                                        ),
                                        TextFormField(
                                          controller: _pass2,
                                          obscureText: _hide,
                                          onFieldSubmitted: (_) => _submit(),
                                          decoration: const InputDecoration(
                                            labelText: 'Confirm password',
                                            prefixIcon: Icon(
                                              Icons.lock_outline_rounded,
                                            ),
                                          ),
                                          validator: (v) => v != _pass.text
                                              ? 'Passwords do not match'
                                              : null,
                                        ),
                                        gap: false,
                                      ),
                                    ] else ...[
                                      TextFormField(
                                        controller: _loginId,
                                        textInputAction: TextInputAction.next,
                                        autofillHints: const [
                                          AutofillHints.username,
                                        ],
                                        decoration: const InputDecoration(
                                          labelText: 'Username or Email',
                                          prefixIcon: Icon(
                                            Icons.person_rounded,
                                          ),
                                        ),
                                        validator: (v) =>
                                            (v == null || v.trim().isEmpty)
                                            ? 'Enter your username'
                                            : null,
                                      ),
                                      const SizedBox(height: 14),
                                      _passwordField(registering),
                                    ],
                                    if (_error != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.error_outline,
                                              color: AppColors.red,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                _error!,
                                                style: const TextStyle(
                                                  color: AppColors.red,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    const SizedBox(height: 20),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: AppColors.heroGradient,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: Colors.transparent,
                                          shadowColor: Colors.transparent,
                                          minimumSize: const Size.fromHeight(
                                            52,
                                          ),
                                        ),
                                        onPressed: (_busy || _lockLeft > 0)
                                            ? null
                                            : _submit,
                                        child: _busy
                                            ? const SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2.5,
                                                      color: Colors.white,
                                                    ),
                                              )
                                            : Text(
                                                _lockLeft > 0
                                                    ? 'Locked - try again in $_lockLeft s'
                                                    : (registering
                                                          ? 'Sign Up'
                                                          : 'Login'),
                                              ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (!firstRun && !registering)
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.verified_user_rounded,
                                            size: 16,
                                            color: AppColors.muted,
                                          ),
                                          const SizedBox(width: 8),
                                          const Expanded(
                                            child: Text(
                                              'A GM joins the owner they name and starts working at once.',
                                              style: TextStyle(
                                                color: AppColors.muted,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    if (!store.isRemote)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 8),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.cloud_off_rounded,
                                              size: 16,
                                              color: AppColors.orange,
                                            ),
                                            SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Local mode: data stays on this device (Supabase not connected).',
                                                style: TextStyle(
                                                  color: AppColors.orange,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Two fields side by side on wide screens, stacked on phones.
  Widget _pair(bool wide, Widget a, Widget b, {bool gap = true}) {
    final tail = SizedBox(height: gap ? 14 : 0);
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          a,
          if (b is! SizedBox) ...[const SizedBox(height: 14), b],
          tail,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: 14),
            Expanded(child: b),
          ],
        ),
        tail,
      ],
    );
  }

  Widget _passwordField(bool registering) => TextFormField(
    controller: _pass,
    obscureText: _hide,
    onChanged: (_) => setState(() {}),
    textInputAction: registering ? TextInputAction.next : TextInputAction.done,
    onFieldSubmitted: (_) => registering ? null : _submit(),
    autofillHints: [
      registering ? AutofillHints.newPassword : AutofillHints.password,
    ],
    decoration: InputDecoration(
      labelText: 'Password',
      prefixIcon: const Icon(Icons.lock_rounded),
      suffixIcon: IconButton(
        tooltip: _hide ? 'Show password' : 'Hide password',
        icon: Icon(
          _hide ? Icons.visibility_rounded : Icons.visibility_off_rounded,
        ),
        onPressed: () => setState(() => _hide = !_hide),
      ),
    ),
    validator: (v) => (v == null || v.isEmpty)
        ? 'Enter password'
        : (registering && v.length < 6 ? 'At least 6 characters' : null),
  );
}

/// Sign In / Sign Up pill switch.
class _ModeSwitch extends StatelessWidget {
  final bool signUp;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  const _ModeSwitch({
    required this.signUp,
    required this.enabled,
    required this.onChanged,
  });

  Widget _tab(String label, IconData icon, bool selected, bool value) =>
      Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled && !selected ? () => onChanged(value) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              gradient: selected ? AppColors.heroGradient : null,
              borderRadius: BorderRadius.circular(14),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: AppColors.violet.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? Colors.white : AppColors.muted,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: const Color(0xFFF1EEFB),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        _tab('Sign In', Icons.login_rounded, !signUp, false),
        const SizedBox(width: 4),
        _tab('Sign Up', Icons.person_add_alt_1_rounded, signUp, true),
      ],
    ),
  );
}
