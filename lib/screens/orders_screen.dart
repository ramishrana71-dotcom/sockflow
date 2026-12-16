import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final open = s.orders.where((o) => s.remainingForOrder(o) > 0).length;
    final value = s.orders.fold<double>(0, (a, o) => a + o.amount);
    return ScreenBody(
      fab: GradientFab(
        icon: Icons.add_rounded,
        label: 'New Order',
        onPressed: () {
          if (s.customers.isEmpty) {
            toast(context, 'Add a customer first (Customers tab).', error: true);
            return;
          }
          showDialog(context: context, builder: (_) => OrderDialog(store: s));
        },
      ),
      children: [
        const ModuleBanner(
          icon: Icons.assignment_rounded,
          title: 'Customer Orders',
          subtitle: 'Demand, bills and fulfilment progress in one view.',
          color: AppColors.blue,
        ),
        const SectionTitle('Orders Summary'),
        ResponsiveGrid(minTileWidth: 150, children: [
          StatTile(
            icon: Icons.assignment_rounded,
            label: 'Total Orders',
            color: AppColors.purple,
            value: CountUp(value: s.orders.length, format: (v) => v.round().toString()),
          ),
          StatTile(
            icon: Icons.pending_actions_rounded,
            label: 'Open Orders',
            color: AppColors.orange,
            value: CountUp(value: open, format: (v) => v.round().toString()),
          ),
          StatTile(
            icon: Icons.payments_rounded,
            label: 'Order Value',
            color: AppColors.green,
            value: CountUp(value: value, format: fmtMoney),
          ),
        ]),
        const SectionTitle('Order List'),
        if (s.orders.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.assignment_outlined,
              title: 'No orders yet',
              hint: 'Tap "New Order" to record customer demand.',
            ),
          )
        else
          ResponsiveGrid(minTileWidth: 330, children: [
            for (final o in s.orders) _OrderCard(o: o, store: s),
          ]),
      ],
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Order o;
  final AppStore store;
  const _OrderCard({required this.o, required this.store});

  @override
  Widget build(BuildContext context) {
    final done = store.dispatchedForOrder(o.id);
    final remaining = store.remainingForOrder(o);
    final pct = o.pairs == 0 ? 0.0 : (done / o.pairs).clamp(0.0, 1.0).toDouble();
    final status = remaining == 0 ? 'Completed' : (done > 0 ? 'Partial' : 'Pending');
    final color = remaining == 0 ? AppColors.green : (done > 0 ? AppColors.orange : AppColors.purple);

    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(o.customerName,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          Pill(status, color: color),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
            onPressed: () async {
              if (!await confirm(context, 'Delete order?', 'Remove this order for ${o.customerName}?')) return;
              try {
                await store.deleteOrder(o.id);
                if (context.mounted) toast(context, 'Order deleted');
              } on RuleError catch (e) {
                if (context.mounted) toast(context, e.message, error: true);
              }
            },
          ),
        ]),
        Text('${o.article}  -  ${fmtDate(o.date)}', style: const TextStyle(color: AppColors.muted)),
        ByTag(o.by),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _kv('Quantity', '${trimNum(pairsToDozen(o.pairs))} Dozen')),
          Expanded(child: _kv('Pairs', fmtInt(o.pairs))),
          Expanded(child: _kv('Bill', fmtMoney(o.amount))),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: pct),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 8,
              backgroundColor: color.withValues(alpha: 0.15),
              color: color,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text('Dispatched ${fmtInt(done)} of ${fmtInt(o.pairs)} pairs  -  ${fmtInt(remaining)} remaining',
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
      ]),
    );
  }

  Widget _kv(String k, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      ]);
}

class OrderDialog extends StatefulWidget {
  final AppStore store;
  const OrderDialog({super.key, required this.store});

  @override
  State<OrderDialog> createState() => _OrderDialogState();
}

class _OrderDialogState extends State<OrderDialog> {
  final _form = GlobalKey<FormState>();
  final _article = TextEditingController();
  final _qty = TextEditingController();
  final _amount = TextEditingController();
  String? _customerId;
  String _unit = 'Dozen';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _qty.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _article.dispose();
    _qty.dispose();
    _amount.dispose();
    super.dispose();
  }

  int get _pairs {
    final q = parseNum(_qty.text) ?? 0;
    return _unit == 'Dozen' ? dozenToPairs(q) : q.round();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.store.addOrder(
        customerId: _customerId ?? '',
        article: _article.text,
        pairs: _pairs,
        amount: parseNum(_amount.text)!,
      );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Order saved');
    } on RuleError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('Create New Order'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: _customerId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Select Customer', prefixIcon: Icon(Icons.person_rounded)),
              items: [
                for (final c in widget.store.customers) DropdownMenuItem(value: c.id, child: Text(c.name)),
              ],
              onChanged: (v) => setState(() => _customerId = v),
              validator: (v) => v == null ? 'Select a customer' : null,
            ),
            const SizedBox(height: 14),
            ArticleInput(controller: _article, suggestions: widget.store.knownArticles),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                flex: 4,
                child: DropdownButtonFormField<String>(
                  initialValue: _unit,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Unit'),
                  items: const [
                    DropdownMenuItem(value: 'Dozen', child: Text('Dozen')),
                    DropdownMenuItem(value: 'Pairs', child: Text('Pairs')),
                  ],
                  onChanged: (v) => setState(() => _unit = v ?? 'Dozen'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 5,
                child: TextFormField(
                  controller: _qty,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Order Quantity'),
                  validator: (v) => requiredNum(v),
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _pairs > 0
                      ? '${trimNum(pairsToDozen(_pairs))} Dozen = ${fmtInt(_pairs)} Pairs'
                      : '1 Dozen = $pairsPerDozen Pairs',
                  style: const TextStyle(color: AppColors.purple, fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Total Bill Amount (Rs.)', prefixIcon: Icon(Icons.payments_rounded)),
              validator: (v) => requiredNum(v, allowZero: true),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save Order')),
      ],
    );
  }
}
