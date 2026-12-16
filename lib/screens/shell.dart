import 'dart:async';

import 'package:flutter/material.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/vip_nav_bar.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'dispatch_screen.dart';
import 'inventory_screen.dart';
import 'orders_screen.dart';
import 'production_screen.dart';
import 'quality_screen.dart';
import 'stock_screen.dart';
import 'users_screen.dart';

class _Module {
  final String key;
  final NavDest dest;
  final bool adminOnly;
  final bool primary; // shown directly in the bottom bar
  const _Module(this.key, this.dest, {this.adminOnly = false, this.primary = false});
}

const _modules = <_Module>[
  _Module('dashboard', NavDest(Icons.dashboard_outlined, Icons.dashboard_rounded, 'Home', 'Dashboard', Color(0xFF7C3AED)), primary: true),
  _Module('inventory', NavDest(Icons.scale_outlined, Icons.scale_rounded, 'Inventory', 'Inventory', Color(0xFFF59E0B))),
  _Module('production', NavDest(Icons.precision_manufacturing_outlined, Icons.precision_manufacturing_rounded, 'Production', 'Production', Color(0xFFA855F7)), primary: true),
  _Module('stock', NavDest(Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Stock', 'Stock', Color(0xFF14B8A6)), primary: true),
  _Module('quality', NavDest(Icons.verified_outlined, Icons.verified_rounded, 'Quality', 'Quality Control', Color(0xFF10B981))),
  _Module('orders', NavDest(Icons.assignment_outlined, Icons.assignment_rounded, 'Orders', 'Orders', Color(0xFF3B82F6)), primary: true),
  _Module('dispatch', NavDest(Icons.local_shipping_outlined, Icons.local_shipping_rounded, 'Dispatch', 'Dispatch', Color(0xFF06B6D4)), primary: true),
  _Module('customers', NavDest(Icons.groups_outlined, Icons.groups_rounded, 'Customers', 'Customers', Color(0xFFEC4899))),
  _Module('users', NavDest(Icons.admin_panel_settings_outlined, Icons.admin_panel_settings_rounded, 'Users', 'User Management', Color(0xFF6366F1)), adminOnly: true),
];

class Shell extends StatefulWidget {
  /// Logs the user out after this long without any touch / mouse activity.
  final Duration idleTimeout;
  const Shell({super.key, this.idleTimeout = const Duration(minutes: 15)});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  int _index = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  Timer? _idle;

  @override
  void initState() {
    super.initState();
    _poke();
  }

  /// Restarts the inactivity countdown (called on every pointer event).
  void _poke() {
    _idle?.cancel();
    _idle = Timer(widget.idleTimeout, () {
      if (!mounted) return;
      final mins = widget.idleTimeout.inMinutes;
      StoreScope.of(context).logout(
        notice: mins >= 1
            ? 'You were logged out after $mins min of inactivity.'
            : 'You were logged out because of inactivity.',
      );
    });
  }

  @override
  void dispose() {
    _idle?.cancel();
    _spin.dispose();
    super.dispose();
  }

  void _addStock(AppStore s) {
    showDialog(context: context, builder: (_) => StockDialog(store: s));
  }

  Future<void> _confirmLogout(AppStore s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: const Icon(Icons.logout_rounded, color: AppColors.purple, size: 34),
        title: const Text('Log out?'),
        content: const Text('You will need your password to sign in again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Logout')),
        ],
      ),
    );
    if (ok == true) s.logout();
  }

  List<_Module> _visible(AppStore s) => [
        for (final m in _modules)
          if (!m.adminOnly || s.isAdmin) m,
      ];

  Widget _page(String key) {
    switch (key) {
      case 'inventory':
        return const InventoryScreen();
      case 'production':
        return const ProductionScreen();
      case 'stock':
        return const StockScreen();
      case 'quality':
        return const QualityScreen();
      case 'orders':
        return const OrdersScreen();
      case 'dispatch':
        return const DispatchScreen();
      case 'customers':
        return const CustomersScreen();
      case 'users':
        return const UsersScreen();
      default:
        return DashboardScreen(onOpen: _open);
    }
  }

  void _open(String key) {
    final list = _visible(StoreScope.of(context));
    final i = list.indexWhere((m) => m.key == key);
    if (i >= 0) setState(() => _index = i);
  }

  Future<void> _refresh(AppStore s) async {
    _spin.forward(from: 0);
    await s.reload();
    if (mounted) toast(context, 'Refreshed');
  }

  Future<void> _renameBusiness(AppStore s) async {
    final c = TextEditingController(text: s.businessName);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Business name (invoices)'),
        content: TextField(
          controller: c,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Business name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    final name = c.text;
    c.dispose();
    if (ok != true) return;
    try {
      await s.setBusinessName(name);
      if (mounted) toast(context, 'Business name updated');
    } on RuleError catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Widget _drawer(AppStore s, List<_Module> mods, int idx) {
    final compact = MediaQuery.of(context).size.height < 720;
    return Drawer(
      width: 308,
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.navy, Color(0xFF16256B), Color(0xFF3B1E8F)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.horizontal(right: Radius.circular(34)),
        ),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: EdgeInsets.fromLTRB(22, compact ? 12 : 26, 22, compact ? 10 : 18),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: AppColors.accentGradient,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: AppColors.violet.withValues(alpha: 0.6), blurRadius: 22),
                    ],
                  ),
                  child: const Icon(Icons.layers_rounded, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('SockFlow',
                        style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                    Text(s.current?.username ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                    const SizedBox(height: 4),
                    Pill(s.current?.role ?? '', color: Colors.white),
                  ]),
                ),
                IconButton(
                  tooltip: 'Close menu',
                  style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.12)),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ]),
            ),
            Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 22), color: Colors.white12),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(14, compact ? 8 : 14, 14, 8),
                children: [
                  for (var i = 0; i < mods.length; i++)
                    TweenAnimationBuilder<double>(
                      key: ValueKey('drawer-${mods[i].key}'),
                      tween: Tween(begin: 0, end: 1),
                      duration: Duration(milliseconds: 380 + i * 70),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, ch) => Opacity(
                        opacity: v.clamp(0.0, 1.0).toDouble(),
                        child: Transform.translate(offset: Offset(-46 * (1 - v), 0), child: ch),
                      ),
                      child: _drawerItem(mods[i], i == idx, compact, () {
                        Navigator.pop(context);
                        setState(() => _index = i);
                      }),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [AppColors.teal, Color(0xFF2DD4BF)]),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [BoxShadow(color: AppColors.teal.withValues(alpha: 0.5), blurRadius: 18)],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      Navigator.pop(context);
                      _addStock(s);
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(children: [
                        Icon(Icons.add_box_rounded, color: Colors.white),
                        SizedBox(width: 14),
                        Expanded(
                          child: Text('Add Stock',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5)),
                        ),
                        Icon(Icons.bolt_rounded, color: Colors.white70),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, compact ? 8 : 16),
              child: Material(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    Navigator.pop(context);
                    _confirmLogout(s);
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(children: [
                      Icon(Icons.logout_rounded, color: Colors.white70),
                      SizedBox(width: 14),
                      Text('Logout',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _drawerItem(_Module m, bool selected, bool compact, VoidCallback onTap) {
    final c = m.dest.color;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(colors: [c.withValues(alpha: 0.55), c.withValues(alpha: 0.12)])
              : null,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? c.withValues(alpha: 0.7) : Colors.transparent),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 6 : 11),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [c, Color.lerp(c, Colors.white, 0.3)!]),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [BoxShadow(color: c.withValues(alpha: 0.5), blurRadius: 12)],
                  ),
                  child: Icon(m.dest.activeIcon, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(m.dest.title,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      )),
                ),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 250),
                  opacity: selected ? 1 : 0,
                  child: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final mods = _visible(s);
    final idx = _index.clamp(0, mods.length - 1).toInt();
    final current = mods[idx];
    final wide = isWide(context);
    final extended = MediaQuery.of(context).size.width >= 1200;

    final appBar = AppBar(
      toolbarHeight: 64,
      flexibleSpace: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.navy, Color.lerp(AppColors.navy2, current.dest.color, 0.35)!, current.dest.color],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
      ),
      title: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (w, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
            child: w,
          ),
        ),
        child: Align(
          key: ValueKey(current.key),
          alignment: Alignment.centerLeft,
          child: ShaderMask(
            shaderCallback: (r) => const LinearGradient(
              colors: [Colors.white, Color(0xFFE9D5FF)],
            ).createShader(r),
            child: Text(
              'SockFlow - ${current.dest.title}',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: Colors.white),
            ),
          ),
        ),
      ),
      actions: [
        RotationTransition(
          turns: CurvedAnimation(parent: _spin, curve: Curves.easeOutCubic),
          child: IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _refresh(s),
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'Account',
          icon: const Icon(Icons.account_circle_rounded, size: 28),
          onSelected: (v) {
            if (v == 'logout') {
              _confirmLogout(s);
            } else if (v == 'biz') {
              _renameBusiness(s);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              child: Text('${s.current?.username ?? ''}  -  ${s.current?.role ?? ''}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            if (s.isAdmin) const PopupMenuItem(value: 'biz', child: Text('Business name')),
            const PopupMenuItem(value: 'logout', child: Text('Logout')),
          ],
        ),
        const SizedBox(width: 6),
      ],
    );

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color.lerp(const Color(0xFFEFF1FC), current.dest.color, 0.10)!,
            AppColors.bg,
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Stack(children: [
        Positioned.fill(child: AuroraBackground(color: current.dest.color)),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          switchInCurve: Curves.easeOutCubic,
          layoutBuilder: (cur, prev) => Stack(
            fit: StackFit.expand,
            children: [...prev, if (cur != null) cur],
          ),
          transitionBuilder: (w, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(a),
              child: w,
            ),
          ),
          child: KeyedSubtree(key: ValueKey(current.key), child: _page(current.key)),
        ),
      ]),
    );

    Widget guard(Widget child) => Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _poke(),
          onPointerMove: (_) => _poke(),
          onPointerHover: (_) => _poke(),
          onPointerSignal: (_) => _poke(),
          child: child,
        );

    if (wide) {
      return guard(Scaffold(
        appBar: appBar,
        body: Row(children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.navy, AppColors.navy2],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: NavigationRail(
              backgroundColor: Colors.transparent,
              extended: extended,
              minExtendedWidth: 210,
              selectedIndex: idx,
              indicatorColor: AppColors.purple,
              labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.selected,
              selectedIconTheme: const IconThemeData(color: Colors.white),
              unselectedIconTheme: const IconThemeData(color: Colors.white60),
              selectedLabelTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
              unselectedLabelTextStyle: const TextStyle(color: Colors.white70),
              onDestinationSelected: (i) => setState(() => _index = i),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 20, left: 8, right: 8),
                    child: extended
                        ? FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
                            onPressed: () => _addStock(s),
                            icon: const Icon(Icons.add_box_rounded),
                            label: const Text('Add Stock'),
                          )
                        : IconButton.filled(
                            style: IconButton.styleFrom(backgroundColor: AppColors.teal),
                            tooltip: 'Add Stock',
                            onPressed: () => _addStock(s),
                            icon: const Icon(Icons.add_box_rounded),
                          ),
                  ),
                ),
              ),
              destinations: [
                for (final m in mods)
                  NavigationRailDestination(
                    icon: Icon(m.dest.icon),
                    selectedIcon: Icon(m.dest.activeIcon),
                    label: Text(m.dest.label),
                  ),
              ],
            ),
          ),
          Expanded(child: content),
        ]),
      ));
    }

    // Bottom bar: the main tabs + a "More" slot that opens the side drawer.
    final primary = [for (var i = 0; i < mods.length; i++) if (mods[i].primary) i];
    final onPrimary = primary.contains(idx);
    final moreDest = onPrimary
        ? const NavDest(Icons.grid_view_rounded, Icons.grid_view_rounded, 'More', 'More', Color(0xFFEC4899))
        : current.dest;
    final barItems = [for (final i in primary) mods[i].dest, moreDest];
    final barIndex = onPrimary ? primary.indexOf(idx) : primary.length;

    return guard(Scaffold(
      key: _scaffoldKey,
      extendBody: true,
      appBar: appBar,
      drawer: _drawer(s, mods, idx),
      body: content,
      bottomNavigationBar: VipNavBar(
        items: barItems,
        index: barIndex,
        onChanged: (i) {
          if (i == primary.length) {
            _scaffoldKey.currentState?.openDrawer();
          } else {
            setState(() => _index = primary[i]);
          }
        },
      ),
    ));
  }
}
