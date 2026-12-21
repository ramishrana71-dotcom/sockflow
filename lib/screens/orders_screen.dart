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
            for (final g in _byCustomer(s.orders)) _CustomerOrdersCard(orders: g, store: s),
          ]),
      ],
    );
  }
}

/// Groups order rows by customer (newest customer activity first).
List<List<Order>> _byCustomer(List<Order> all) {
  final map = <String, List<Order>>{};
  for (final o in all) {
    map.putIfAbsent(o.customerId, () => []).add(o);
  }
  return map.values.toList();
}

class _CustomerOrdersCard extends StatelessWidget {
  final List<Order> orders;
  final AppStore store;
  const _CustomerOrdersCard({required this.orders, required this.store});

  @override
  Widget build(BuildContext context) {
    final totalPairs = orders.fold<int>(0, (a, o) => a + o.pairs);
    final left = orders.fold<int>(0, (a, o) => a + store.remainingForOrder(o));
    final bill = orders.fold<double>(0, (a, o) => a + o.amount);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(orders.first.customerName,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          Pill(left == 0 ? 'Completed' : '${orders.length} ${orders.length == 1 ? 'article' : 'articles'}',
              color: left == 0 ? AppColors.green : AppColors.blue),
        ]),
        const SizedBox(height: 4),
        Text(
          'Total ${trimNum(pairsToDozen(totalPairs))} Dozen  -  ${fmtMoney(bill)}  -  '
          '${trimNum(pairsToDozen(left))} Dozen still to dispatch',
          style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
        ),
        for (final o in orders) ...[
          const Divider(height: 26),
          _row(context, o),
        ],
      ]),
    );
  }

  Widget _row(BuildContext context, Order o) {
    final done = store.dispatchedForOrder(o.id);
    final remaining = store.remainingForOrder(o);
    final pct = o.pairs == 0 ? 0.0 : (done / o.pairs).clamp(0.0, 1.0).toDouble();
    final status = remaining == 0 ? 'Completed' : (done > 0 ? 'Partial' : 'Pending');
    final color = remaining == 0 ? AppColors.green : (done > 0 ? AppColors.orange : AppColors.purple);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Text(o.article,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
        ),
        Pill(status, color: color),
        IconButton(
          tooltip: 'Delete',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
          onPressed: () async {
            if (!await confirm(context, 'Delete order?', 'Remove ${o.article} from ${o.customerName}\'s order?')) {
              return;
            }
            try {
              await store.deleteOrder(o.id);
              if (context.mounted) toast(context, 'Order deleted');
            } on RuleError catch (e) {
              if (context.mounted) toast(context, e.message, error: true);
            }
          },
        ),
      ]),
      Text(fmtDate(o.date), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
      ByTag(o.by),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _kv('Quantity', '${trimNum(pairsToDozen(o.pairs))} Dozen')),
        Expanded(child: _kv('Pairs', fmtInt(o.pairs))),
        Expanded(child: _kv('Bill', fmtMoney(o.amount))),
      ]),
      const SizedBox(height: 10),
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
    ]);
  }

  Widget _kv(String k, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        ),
      ]);
}

class OrderDialog extends StatefulWidget {
  final AppStore store;
  const OrderDialog({super.key, required this.store});

  @override
  State<OrderDialog> createState() => _OrderDialogState();
}

class _OLine {
  final int id;
  final TextEditingController article = TextEditingController();
  final TextEditingController qty = TextEditingController();
  final TextEditingController amount = TextEditingController();
  String unit = 'Dozen';
  _OLine(this.id);

  int get pairs {
    final q = parseNum(qty.text) ?? 0;
    return unit == 'Dozen' ? dozenToPairs(q) : q.round();
  }

  void dispose() {
    article.dispose();
    qty.dispose();
    amount.dispose();
  }
}

class _OrderDialogState extends State<OrderDialog> {
  final _form = GlobalKey<FormState>();
  final List<_OLine> _lines = [];
  int _nextId = 0;
  String? _customerId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _addLine();
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  void _addLine() {
    final l = _OLine(_nextId++);
    l.qty.addListener(() {
      if (mounted) setState(() {});
    });
    _lines.add(l);
  }

  double get _total => _lines.fold(0.0, (a, l) => a + (parseNum(l.amount.text) ?? 0));
  int get _totalPairs => _lines.fold(0, (a, l) => a + l.pairs);

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.store.addOrderBatch(
        customerId: _customerId ?? '',
        lines: [
          for (final l in _lines)
            OrderLine(article: l.article.text, pairs: l.pairs, amount: parseNum(l.amount.text) ?? 0),
        ],
      );
      if (!mounted) return;
      final n = _lines.length;
      Navigator.pop(context);
      toast(context, 'Order saved ($n ${n == 1 ? 'article' : 'articles'})');
    } on RuleError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, e.message, error: true);
    }
  }

  Widget _lineCard(int index, _OLine l) {
    return Container(
      key: ValueKey('oline-${l.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.blue.withValues(alpha: 0.25)),
        color: AppColors.blue.withValues(alpha: 0.04),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Pill('Article ${index + 1}', color: AppColors.blue),
          const Spacer(),
          if (_lines.length > 1)
            IconButton(
              tooltip: 'Remove this article',
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
              onPressed: () => setState(() {
                _lines.remove(l);
                l.dispose();
              }),
            ),
        ]),
        ArticleInput(controller: l.article, suggestions: widget.store.knownArticles),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            flex: 4,
            child: DropdownButtonFormField<String>(
              initialValue: l.unit,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Unit'),
              items: const [
                DropdownMenuItem(value: 'Dozen', child: Text('Dozen')),
                DropdownMenuItem(value: 'Pairs', child: Text('Pairs')),
              ],
              onChanged: (v) => setState(() => l.unit = v ?? 'Dozen'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: TextFormField(
              controller: l.qty,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Order Quantity'),
              validator: (v) => requiredNum(v),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Text(
            l.pairs > 0
                ? '${trimNum(pairsToDozen(l.pairs))} Dozen = ${fmtInt(l.pairs)} Pairs'
                : '1 Dozen = $pairsPerDozen Pairs',
            style: const TextStyle(color: AppColors.purple, fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
        TextFormField(
          controller: l.amount,
          onChanged: (_) => setState(() {}),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: 'Bill Amount for this article (Rs.)', prefixIcon: Icon(Icons.payments_rounded)),
          validator: (v) => requiredNum(v, allowZero: true),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('Create New Order'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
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
            const SizedBox(height: 16),
            const Text('Articles this customer wants',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink)),
            const SizedBox(height: 8),
            for (var i = 0; i < _lines.length; i++) _lineCard(i, _lines[i]),
            OutlinedButton.icon(
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add another article'),
              onPressed: () => setState(_addLine),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: AppColors.blue.withValues(alpha: 0.10),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    '${_lines.length} ${_lines.length == 1 ? 'article' : 'articles'}  -  '
                    '${trimNum(pairsToDozen(_totalPairs))} Dozen',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text('Total ${fmtMoney(_total)}',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                ],
              ),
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
