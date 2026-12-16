import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_config.dart';
import 'remote.dart';
import 'supabase_remote.dart';

import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  Remote? remote;
  if (AppConfig.hasSupabase) {
    await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
    remote = SupabaseRemote(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
  }
  runApp(SockFlowApp(remote: remote));
}

class SockFlowApp extends StatefulWidget {
  final Remote? remote;
  const SockFlowApp({super.key, this.remote});

  @override
  State<SockFlowApp> createState() => _SockFlowAppState();
}

class _SockFlowAppState extends State<SockFlowApp> {
  late final AppStore _store = AppStore(remote: widget.remote);

  @override
  void initState() {
    super.initState();
    _store.load();
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: _store,
      child: MaterialApp(
        title: 'SockFlow',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const _Gate(),
      ),
    );
  }
}

/// Splash -> Login -> Shell, with a cross-fade between them.
class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final Widget page;
    if (!s.loaded) {
      page = const _Splash(key: ValueKey('splash'));
    } else if (s.current == null) {
      page = const LoginScreen(key: ValueKey('login'));
    } else {
      page = const Shell(key: ValueKey('shell'));
    }
    return AnimatedSwitcher(duration: const Duration(milliseconds: 450), child: page);
  }
}

class _Splash extends StatelessWidget {
  const _Splash({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.heroGradient),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (context, v, ch) => Transform.scale(scale: 0.5 + 0.5 * v, child: Opacity(opacity: v.clamp(0.0, 1.0).toDouble(), child: ch)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: AppColors.accentGradient,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: AppColors.violet.withValues(alpha: 0.6), blurRadius: 40, spreadRadius: 4)],
                ),
                child: const Icon(Icons.layers_rounded, color: Colors.white, size: 52),
              ),
              const SizedBox(height: 20),
              const Text('SockFlow',
                  style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
              const SizedBox(height: 18),
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white70),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
