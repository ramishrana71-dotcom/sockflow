import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _form = GlobalKey<FormState>();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  late final AnimationController _bg;
  bool _hide = true;
  bool _busy = false;
  String? _error;
  Timer? _lockTimer;
  int _lockLeft = 0;

  @override
  void initState() {
    super.initState();
    _bg = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _bg.dispose();
    _user.dispose();
    _pass.dispose();
    _pass2.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) return;
    final store = StoreScope.of(context);
    // Before any Admin exists the form always means "create the Admin".
    final creating = store.canCreateAdmin;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (creating) {
        await store.register(_user.text, _pass.text);
      } else {
        await store.login(_user.text, _pass.text);
      }
    } on RuleError catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
        _startLockCountdown(store);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// If this username is locked out, tick a visible countdown once a second.
  void _startLockCountdown(AppStore store) {
    _lockTimer?.cancel();
    final left = store.lockSecondsLeft(_user.text);
    if (left <= 0) {
      setState(() => _lockLeft = 0);
      return;
    }
    setState(() => _lockLeft = left);
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      final l = store.lockSecondsLeft(_user.text);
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

  Widget _blob(double t, double phase, Color color, double size, Alignment base) {
    final a = (t * 2 * pi) + phase;
    return Align(
      alignment: Alignment(base.x + 0.25 * sin(a), base.y + 0.25 * cos(a)),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color.withValues(alpha: 0.55), color.withValues(alpha: 0)]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final firstRun = store.canCreateAdmin;
    final registering = firstRun;

    return Scaffold(
      body: Stack(children: [
        Container(decoration: const BoxDecoration(gradient: AppColors.heroGradient)),
        AnimatedBuilder(
          animation: _bg,
          builder: (context, _) => Stack(children: [
            _blob(_bg.value, 0, AppColors.violet, 420, const Alignment(-0.9, -0.8)),
            _blob(_bg.value, 2, AppColors.cyan, 360, const Alignment(0.9, 0.2)),
            _blob(_bg.value, 4, AppColors.purple, 460, const Alignment(-0.3, 0.95)),
          ]),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, ch) => Opacity(
                    opacity: v,
                    child: Transform.translate(offset: Offset(0, 40 * (1 - v)), child: ch),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: AppColors.accentGradient,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.violet.withValues(alpha: 0.6),
                            blurRadius: 36,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Icon(Icons.layers_rounded, color: Colors.white, size: 46),
                    ),
                    const SizedBox(height: 18),
                    ShaderMask(
                      shaderCallback: (r) => const LinearGradient(
                        colors: [Colors.white, Color(0xFFD8B4FE)],
                      ).createShader(r),
                      child: const Text(
                        'SockFlow',
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text('Factory Management System',
                        style: TextStyle(color: Colors.white70, fontSize: 15, letterSpacing: 0.6)),
                    const SizedBox(height: 26),
                    Container(
                      padding: const EdgeInsets.all(22),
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
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text(
                              firstRun
                                  ? 'Create Admin Account'
                                  : (registering ? 'Create Account' : 'Welcome Back'),
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ink),
                            ),
                            if (firstRun)
                              const Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Text('First account becomes the Admin.',
                                    style: TextStyle(color: AppColors.muted)),
                              ),
                            if (store.notice != null)
                              Container(
                                margin: const EdgeInsets.only(top: 12),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.orange.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.orange.withValues(alpha: 0.4)),
                                ),
                                child: Row(children: [
                                  const Icon(Icons.lock_clock_rounded, color: AppColors.orange),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(store.notice!, style: const TextStyle(fontSize: 13))),
                                ]),
                              ),
                            const SizedBox(height: 18),
                            TextFormField(
                              controller: _user,
                              textInputAction: TextInputAction.next,
                              keyboardType: store.isRemote ? TextInputType.emailAddress : TextInputType.text,
                              autofillHints: const [AutofillHints.username],
                              decoration: InputDecoration(
                                labelText: store.isRemote ? 'Email' : 'Username',
                                prefixIcon: Icon(store.isRemote ? Icons.alternate_email_rounded : Icons.person_rounded),
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty) ? (store.isRemote ? 'Enter email' : 'Enter username') : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _pass,
                              obscureText: _hide,
                              onChanged: (_) => setState(() {}),
                              textInputAction: registering ? TextInputAction.next : TextInputAction.done,
                              onFieldSubmitted: (_) => registering ? null : _submit(),
                              autofillHints: const [AutofillHints.password],
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_rounded),
                                suffixIcon: IconButton(
                                  tooltip: _hide ? 'Show password' : 'Hide password',
                                  icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                                  onPressed: () => setState(() => _hide = !_hide),
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.isEmpty) ? 'Enter password' : null,
                            ),
                            if (registering) ...[
                              const SizedBox(height: 10),
                              StrengthMeter(password: _pass.text),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _pass2,
                                obscureText: _hide,
                                onFieldSubmitted: (_) => _submit(),
                                decoration: const InputDecoration(
                                  labelText: 'Confirm password',
                                  prefixIcon: Icon(Icons.lock_outline_rounded),
                                ),
                                validator: (v) => v != _pass.text ? 'Passwords do not match' : null,
                              ),
                            ],
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Row(children: [
                                  const Icon(Icons.error_outline, color: AppColors.red, size: 18),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(_error!, style: const TextStyle(color: AppColors.red)),
                                  ),
                                ]),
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
                                  minimumSize: const Size.fromHeight(52),
                                ),
                                onPressed: (_busy || _lockLeft > 0) ? null : _submit,
                                child: _busy
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                                      )
                                    : Text(_lockLeft > 0
                                        ? 'Locked - try again in $_lockLeft s'
                                        : (registering ? 'Create Account' : 'Login')),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (!firstRun)
                              Row(children: [
                                const Icon(Icons.verified_user_rounded, size: 16, color: AppColors.muted),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'The Admin account already exists. GM accounts are created by the Admin.',
                                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                                  ),
                                ),
                              ]),
                            if (!store.isRemote)
                              const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Row(children: [
                                  Icon(Icons.cloud_off_rounded, size: 16, color: AppColors.orange),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Local mode: data stays on this device (Supabase not connected).',
                                      style: TextStyle(color: AppColors.orange, fontSize: 12.5),
                                    ),
                                  ),
                                ]),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
