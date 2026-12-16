import 'package:flutter/material.dart';

import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class DashboardScreen extends StatelessWidget {
  /// Navigates the shell to a module by its key (e.g. 'orders').
  final void Function(String key) onOpen;
  const DashboardScreen({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final user = s.current?.username ?? '';
    final pendingOrders = s.orders.where((o) => s.remainingForOrder(o) > 0).length;

    Widget pairsCard(String label, int value, IconData icon, List<Color> colors, String go) {
      return AppCard(
        onTap: () => onOpen(go),
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: Colors.white70, size: 28),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: CountUp(
              value: value,
              format: (v) => '${fmtInt(v)} Pairs',
              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
        ]),
      );
    }

    Widget quick(String key, IconData icon, String label, Color c) => AppCard(
          onTap: () => onOpen(key),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.withValues(alpha: 0.13), shape: BoxShape.circle),
              child: Icon(icon, color: c),
            ),
            const SizedBox(height: 8),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink, fontSize: 13)),
          ]),
        );

    return ScreenBody(children: [
      // Hero
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.35),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Welcome back,', style: TextStyle(color: Colors.white70, fontSize: 14)),
              const SizedBox(height: 2),
              ShaderMask(
                shaderCallback: (r) => const LinearGradient(
                  colors: [Colors.white, Color(0xFFE9D5FF)],
                ).createShader(r),
                child: Text(user,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(height: 8),
              Pill(s.current?.role ?? '', color: Colors.white),
            ]),
          ),
          const Icon(Icons.waving_hand_rounded, color: Color(0xFFFCD34D), size: 44),
        ]),
      ),
      const SizedBox(height: 16),
      ResponsiveGrid(minTileWidth: 150, children: [
        pairsCard('Total Produced', s.totalProducedPairs, Icons.precision_manufacturing_rounded,
            [AppColors.navy2, AppColors.purple], 'production'),
        pairsCard('Available Stock', s.totalStockPairs, Icons.inventory_2_rounded,
            [const Color(0xFF0F766E), AppColors.teal], 'stock'),
      ]),
      const SizedBox(height: 14),
      ResponsiveGrid(minTileWidth: 150, children: [
        StatTile(
          icon: Icons.scale_rounded,
          label: 'Raw Material',
          onTap: () => onOpen('inventory'),
          color: AppColors.orange,
          value: CountUp(value: s.totalMaterialKg, format: (v) => '${v.toStringAsFixed(1)} KG'),
        ),
        StatTile(
          icon: Icons.verified_rounded,
          label: 'Quality Rate',
          onTap: () => onOpen('quality'),
          color: AppColors.green,
          value: CountUp(value: s.overallQualityRate, format: (v) => '${v.toStringAsFixed(1)}%'),
        ),
        StatTile(
          icon: Icons.assignment_rounded,
          label: 'Open Orders',
          onTap: () => onOpen('orders'),
          color: AppColors.purple,
          value: CountUp(value: pendingOrders, format: (v) => v.round().toString()),
        ),
        StatTile(
          icon: Icons.local_shipping_rounded,
          label: 'Dispatched',
          onTap: () => onOpen('dispatch'),
          color: AppColors.cyan,
          value: CountUp(value: s.totalDispatchedPairs, format: (v) => '${fmtInt(v)} Pairs'),
        ),
      ]),
      const SizedBox(height: 14),
      AppCard(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: AppColors.accentGradient,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.factory_rounded, color: Colors.white),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Factory Management',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
              SizedBox(height: 4),
              Text(
                'Manage production, inventory, quality, customers, orders and dispatch records in one place.',
                style: TextStyle(color: AppColors.muted, height: 1.35),
              ),
            ]),
          ),
        ]),
      ),
      const SectionTitle('Quick Actions'),
      ResponsiveGrid(minTileWidth: 100, spacing: 12, children: [
        quick('inventory', Icons.scale_rounded, 'Raw Material', AppColors.orange),
        quick('production', Icons.precision_manufacturing_rounded, 'Production', AppColors.purple),
        quick('stock', Icons.inventory_2_rounded, 'Stock', AppColors.teal),
        quick('quality', Icons.verified_rounded, 'Quality', AppColors.green),
        quick('orders', Icons.assignment_rounded, 'Orders', AppColors.navy2),
        quick('dispatch', Icons.local_shipping_rounded, 'Dispatch', AppColors.cyan),
        quick('customers', Icons.groups_rounded, 'Customers', AppColors.red),
      ]),
      const SectionTitle('Stock by Article'),
      if (s.stockItems.isEmpty)
        const AppCard(
          child: EmptyState(
            icon: Icons.inventory_2_outlined,
            title: 'No stock yet',
            hint: 'Accepted production pairs appear here automatically.',
          ),
        )
      else
        AppCard(
          child: Column(children: [
            for (final it in s.stockItems)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.checkroom_rounded, color: AppColors.purple),
                title: Text(it.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: Text('${fmtInt(it.pairs)} pairs  (${trimNum(pairsToDozen(it.pairs))} dz)',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: it.pairs > 0 ? AppColors.green : AppColors.red)),
              ),
          ]),
        ),
      const SectionTitle('Recent Activity'),
      if (s.activity.isEmpty)
        const AppCard(child: EmptyState(icon: Icons.history_rounded, title: 'No activity yet'))
      else
        AppCard(
          child: Column(children: [
            for (final a in s.activity.take(8))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Icon(Icons.circle, size: 8, color: AppColors.violet),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(a, style: const TextStyle(fontSize: 13.5))),
                ]),
              ),
          ]),
        ),
    ]);
  }
}
