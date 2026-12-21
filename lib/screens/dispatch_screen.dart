import 'package:flutter/material.dart';

import '../models.dart';
import '../services/invoice.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class DispatchScreen extends StatelessWidget {
  const DispatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    return ScreenBody(
      fab: GradientFab(
        icon: Icons.local_shipping_rounded,
        label: 'New Dispatch',
        onPressed: () {
          if (s.customers.isEmpty) {
            toast(context, 'Add a customer first (Customers tab).', error: true);
            return;
          }
          if (s.stockItems.every((e) => e.pairs <= 0)) {
            toast(context, 'No finished stock available to dispatch.', error: true);
            return;
          }
          showDialog(context: context, builder: (_) => DispatchDialog(store: s));
        },
      ),
      children: [
        const ModuleBanner(
          icon: Icons.local_shipping_rounded,
          title: 'Dispatch & Invoices',
          subtitle: 'Ship many items on ONE invoice, then print or share it.',
          color: AppColors.cyan,
        ),
        const SectionTitle('Dispatch Summary'),
        ResponsiveGrid(minTileWidth: 150, children: [
          StatTile(
            icon: Icons.local_shipping_rounded,
            label: 'Total Dispatched Pairs',
            color: AppColors.cyan,
            value: CountUp(value: s.totalDispatchedPairs, format: (v) => fmtInt(v)),
          ),
          StatTile(
            icon: Icons.receipt_long_rounded,
            label: 'Total Dispatch Bill',
            color: AppColors.green,
            value: CountUp(value: s.totalDispatchBill, format: fmtMoney),
          ),
        ]),
        const SectionTitle('Dispatch History'),
        if (s.dispatches.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.local_shipping_outlined,
              title: 'No dispatches yet',
              hint: 'Tap "New Dispatch" to ship one or many items on a single invoice.',
            ),
          )
        else
          ResponsiveGrid(minTileWidth: 340, children: [
            for (final g in s.invoices) _InvoiceCard(items: g, store: s),
          ]),
      ],
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  final List<Dispatch> items;
  final AppStore store;
  const _InvoiceCard({required this.items, required this.store});

  Dispatch get _first => items.first;

  Customer? get _customer {
    for (final c in store.customers) {
      if (c.id == _first.customerId) return c;
    }
    return null;
  }

  Future<void> _run(BuildContext context, Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (context.mounted) toast(context, 'Could not open invoice: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pairs = items.fold<int>(0, (a, d) => a + d.pairs);
    final bill = items.fold<double>(0, (a, d) => a + d.amount);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(_first.customerName,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          Pill(_first.invoiceNo, color: AppColors.purple),
        ]),
        const SizedBox(height: 4),
        Text('${items.length} ${items.length == 1 ? 'item' : 'items'}  -  ${fmtDate(_first.date)}',
            style: const TextStyle(color: AppColors.muted)),
        ByTag(_first.by),
        const SizedBox(height: 10),
        for (final d in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              const Icon(Icons.circle, size: 6, color: AppColors.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(d.article, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${trimNum(pairsToDozen(d.pairs))} doz  -  ${fmtMoney(d.amount)}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ),
            ]),
          ),
        const SizedBox(height: 12),
        Wrap(spacing: 18, runSpacing: 8, children: [
          _kv('Total Quantity', '${trimNum(pairsToDozen(pairs))} Dozen'),
          _kv('Stock Deducted', '${fmtInt(pairs)} pairs'),
          _kv('Invoice Total', fmtMoney(bill)),
          _kv('Tracking', _first.tracking),
        ]),
        const Divider(height: 24),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.print_rounded),
              label: const Text('Preview'),
              onPressed: () => _run(context, () => previewInvoice(store.businessName, items, _customer)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              icon: const Icon(Icons.share_rounded),
              label: const Text('Share'),
              onPressed: () => _run(context, () => shareInvoice(store.businessName, items, _customer)),
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _kv(String k, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
      ]);
}

/// Editable state of one item row inside the dispatch dialog.
class _Line {
  final int id;
  final TextEditingController qty = TextEditingController();
  final TextEditingController amount = TextEditingController();
  String? article;
  String? orderId;
  String unit = 'Dozen';
  _Line(this.id);

  int get pairs {
    final q = parseNum(qty.text) ?? 0;
    return unit == 'Dozen' ? dozenToPairs(q) : q.round();
  }

  void dispose() {
    qty.dispose();
    amount.dispose();
  }
}

class DispatchDialog extends StatefulWidget {
  final AppStore store;
  const DispatchDialog({super.key, required this.store});

  @override
  State<DispatchDialog> createState() => _DispatchDialogState();
}

class _DispatchDialogState extends State<DispatchDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _tracking =
      TextEditingController(text: widget.store.suggestTracking());
  final List<_Line> _lines = [];
  int _nextId = 0;
  String? _customerId;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _addLine();
  }

  @override
  void dispose() {
    _tracking.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  _Line _newLine() {
    final l = _Line(_nextId++);
    l.qty.addListener(() {
      if (mounted) setState(() {});
    });
    return l;
  }

  void _addLine() => _lines.add(_newLine());

  Order? _order(String? id) {
    if (id == null) return null;
    for (final o in widget.store.orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  /// Puts [pairs] into the line, in Dozen when it is a whole number of dozens.
  void _setQty(_Line l, int pairs) {
    if (pairs % pairsPerDozen == 0) {
      l.unit = 'Dozen';
      l.qty.text = trimNum(pairsToDozen(pairs));
    } else {
      l.unit = 'Pairs';
      l.qty.text = '$pairs';
    }
  }

  void _pickOrder(_Line l, String? id) {
    setState(() {
      l.orderId = id;
      final o = _order(id);
      if (o != null) {
        l.article = o.article;
        final rem = widget.store.remainingForOrder(o);
        final avail = (widget.store.stockOf(o.article) - _usedElsewhere(l, o.article)).clamp(0, rem).toInt();
        final q = avail > 0 ? avail : rem;
        _setQty(l, q);
        l.amount.text = trimNum(o.pairs == 0 ? 0 : o.amount * q / o.pairs);
      }
    });
  }

  /// Fills the invoice with ALL of this customer's pending order items that
  /// are in stock (as much as stock allows). Editable afterwards.
  void _loadPending() {
    final store = widget.store;
    final cid = _customerId;
    for (final l in _lines) {
      l.dispose();
    }
    _lines.clear();
    if (cid != null) {
      final used = <String, int>{};
      for (final o in store.openOrdersFor(cid)) {
        final k = normKey(o.article);
        final rem = store.remainingForOrder(o);
        final avail = store.stockOf(o.article) - (used[k] ?? 0);
        final q = avail < rem ? avail : rem;
        if (q <= 0) continue;
        used[k] = (used[k] ?? 0) + q;
        final l = _newLine();
        l.article = o.article;
        l.orderId = o.id;
        _setQty(l, q);
        l.amount.text = trimNum(o.pairs == 0 ? 0 : o.amount * q / o.pairs);
        _lines.add(l);
      }
    }
    if (_lines.isEmpty) _lines.add(_newLine());
  }

  Widget _pendingBanner(String customerId) {
    final store = widget.store;
    final open = store.openOrdersFor(customerId);
    if (open.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: AppColors.muted.withValues(alpha: 0.10),
        ),
        child: const Text('No pending order for this customer. Choose items below for a direct dispatch.',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      );
    }
    final used = <String, int>{};
    final rows = <Widget>[];
    for (final o in open) {
      final k = normKey(o.article);
      final rem = store.remainingForOrder(o);
      final avail = store.stockOf(o.article) - (used[k] ?? 0);
      final can = avail < rem ? (avail < 0 ? 0 : avail) : rem;
      used[k] = (used[k] ?? 0) + can;
      final Color c = can >= rem ? AppColors.green : (can > 0 ? AppColors.orange : AppColors.red);
      final String st = can >= rem ? 'Ready' : (can > 0 ? 'Only ${trimNum(pairsToDozen(can))} doz' : 'No stock');
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
            child: Text(
              '${o.article}\nOrdered: ${trimNum(pairsToDozen(rem))} doz left  -  '
              'Stock: ${trimNum(pairsToDozen(store.stockOf(o.article)))} doz',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Pill(st, color: c),
        ]),
      ));
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: AppColors.blue.withValues(alpha: 0.08),
        border: Border.all(color: AppColors.blue.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Pending order of this customer',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        const SizedBox(height: 4),
        ...rows,
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
            label: const Text('Fill invoice from order'),
            onPressed: () => setState(_loadPending),
          ),
        ),
      ]),
    );
  }

  /// Pairs of [article] already used by the OTHER item rows.
  int _usedElsewhere(_Line me, String article) {
    final k = normKey(article);
    var n = 0;
    for (final l in _lines) {
      if (!identical(l, me) && l.article != null && normKey(l.article!) == k) n += l.pairs;
    }
    return n;
  }

  double get _total => _lines.fold(0.0, (a, l) => a + (parseNum(l.amount.text) ?? 0));
  int get _totalPairs => _lines.fold(0, (a, l) => a + l.pairs);

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final created = await widget.store.addDispatchBatch(
        customerId: _customerId ?? '',
        tracking: _tracking.text,
        date: _date,
        lines: [
          for (final l in _lines)
            DispatchLine(
              article: l.article ?? '',
              pairs: l.pairs,
              amount: parseNum(l.amount.text) ?? 0,
              orderId: l.orderId,
            ),
        ],
      );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Dispatched ${created.length} ${created.length == 1 ? 'item' : 'items'}. '
          'One invoice ${created.first.invoiceNo} created.');
    } on RuleError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, e.message, error: true);
    }
  }

  Widget _lineCard(int index, _Line l, List<Order> openOrders, List<String> names) {
    final store = widget.store;
    final stock = l.article == null ? null : store.stockOf(l.article!) - _usedElsewhere(l, l.article!);
    return Container(
      key: ValueKey('line-${l.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.purple.withValues(alpha: 0.25)),
        color: AppColors.purple.withValues(alpha: 0.04),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Pill('Item ${index + 1}', color: AppColors.purple),
          const Spacer(),
          if (_lines.length > 1)
            IconButton(
              tooltip: 'Remove this item',
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
              onPressed: () => setState(() {
                _lines.remove(l);
                l.dispose();
              }),
            ),
        ]),
        if (openOrders.isNotEmpty) ...[
          DropdownButtonFormField<String?>(
            key: ValueKey('order-${l.id}-$_customerId'),
            initialValue: l.orderId,
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'Fulfil order (optional)', prefixIcon: Icon(Icons.assignment_rounded)),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('No order - direct dispatch')),
              for (final o in openOrders)
                DropdownMenuItem<String?>(
                  value: o.id,
                  child: Text('${o.article} - ${fmtInt(store.remainingForOrder(o))} pairs left',
                      overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => _pickOrder(l, v),
          ),
          const SizedBox(height: 12),
        ],
        DropdownButtonFormField<String>(
          key: ValueKey('article-${l.id}-${l.article}-${l.orderId}'),
          initialValue: l.article,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Product / Article', prefixIcon: Icon(Icons.checkroom_rounded)),
          items: [
            for (final n in names)
              DropdownMenuItem(
                value: n,
                child: Text('$n  (${fmtInt(store.stockOf(n))} pairs in stock)', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: l.orderId != null ? null : (v) => setState(() => l.article = v),
          validator: (v) => v == null ? 'Select a product' : null,
        ),
        if (stock != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Available: ${fmtInt(stock)} pairs (${trimNum(pairsToDozen(stock))} Dozen)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: l.pairs > stock ? AppColors.red : AppColors.green,
              ),
            ),
          ),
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
              decoration: const InputDecoration(labelText: 'Quantity'),
              validator: (v) => requiredNum(v),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Text(
            l.pairs > 0 ? 'Stock deduction: ${fmtInt(l.pairs)} pairs' : '1 Dozen = $pairsPerDozen Pairs',
            style: const TextStyle(color: AppColors.purple, fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
        TextFormField(
          controller: l.amount,
          onChanged: (_) => setState(() {}),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: 'Amount for this item (Rs.)', prefixIcon: Icon(Icons.payments_rounded)),
          validator: (v) => requiredNum(v, allowZero: true),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final names = [
      for (final i in store.stockItems)
        if (i.pairs > 0 || _lines.any((l) => l.article == i.name)) i.name,
    ];
    final openOrders = _customerId == null ? <Order>[] : [...store.openOrdersFor(_customerId!)];
    // Keep an order selectable while a line still points at it, even once it is
    // fully dispatched (the store refreshes the dialog while it is closing).
    for (final l in _lines) {
      final o = _order(l.orderId);
      if (o != null && !openOrders.any((x) => x.id == o.id)) openOrders.add(o);
    }

    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('New Dispatch'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<String>(
              initialValue: _customerId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Customer / Trader', prefixIcon: Icon(Icons.person_rounded)),
              items: [for (final c in store.customers) DropdownMenuItem(value: c.id, child: Text(c.name))],
              onChanged: (v) => setState(() {
                _customerId = v;
                _loadPending();
              }),
              validator: (v) => v == null ? 'Select a customer' : null,
            ),
            if (_customerId != null) ...[
              const SizedBox(height: 12),
              _pendingBanner(_customerId!),
            ],
            const SizedBox(height: 14),
            TextFormField(
              controller: _tracking,
              decoration: const InputDecoration(
                  labelText: 'Tracking Number', prefixIcon: Icon(Icons.qr_code_2_rounded)),
            ),
            const SizedBox(height: 14),
            DateField(label: 'Dispatch Date', value: _date, onChanged: (d) => setState(() => _date = d)),
            const SizedBox(height: 18),
            const Text('Items on this invoice',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink)),
            const SizedBox(height: 8),
            for (var i = 0; i < _lines.length; i++) _lineCard(i, _lines[i], openOrders, names),
            OutlinedButton.icon(
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add another item'),
              onPressed: () => setState(_addLine),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: AppColors.green.withValues(alpha: 0.10),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    '${_lines.length} ${_lines.length == 1 ? 'item' : 'items'}  -  '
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
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Create Invoice')),
      ],
    );
  }
}
