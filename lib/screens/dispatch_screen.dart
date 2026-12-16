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
          subtitle: 'Ship stock, then preview, print or share the invoice.',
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
              hint: 'Tap "New Dispatch" to ship stock and create an invoice.',
            ),
          )
        else
          ResponsiveGrid(minTileWidth: 340, children: [
            for (final d in s.dispatches) _DispatchCard(d: d, store: s),
          ]),
      ],
    );
  }
}

class _DispatchCard extends StatelessWidget {
  final Dispatch d;
  final AppStore store;
  const _DispatchCard({required this.d, required this.store});

  Customer? get _customer {
    for (final c in store.customers) {
      if (c.id == d.customerId) return c;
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
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(d.customerName,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          Pill(d.invoiceNo, color: AppColors.purple),
        ]),
        const SizedBox(height: 4),
        Text('${d.article}  -  ${fmtDate(d.date)}', style: const TextStyle(color: AppColors.muted)),
        ByTag(d.by),
        const SizedBox(height: 12),
        Wrap(spacing: 18, runSpacing: 8, children: [
          _kv('Quantity', '${trimNum(pairsToDozen(d.pairs))} Dozen'),
          _kv('Stock Deducted', '${fmtInt(d.pairs)} pairs'),
          _kv('Bill', fmtMoney(d.amount)),
          _kv('Tracking', d.tracking),
        ]),
        const Divider(height: 24),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.print_rounded),
              label: const Text('Preview'),
              onPressed: () => _run(context, () => previewInvoice(store.businessName, d, _customer)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              icon: const Icon(Icons.share_rounded),
              label: const Text('Share'),
              onPressed: () => _run(context, () => shareInvoice(store.businessName, d, _customer)),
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

class DispatchDialog extends StatefulWidget {
  final AppStore store;
  const DispatchDialog({super.key, required this.store});

  @override
  State<DispatchDialog> createState() => _DispatchDialogState();
}

class _DispatchDialogState extends State<DispatchDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _qty = TextEditingController();
  final _amount = TextEditingController();
  late final TextEditingController _tracking =
      TextEditingController(text: widget.store.suggestTracking());
  String? _customerId;
  String? _orderId;
  String? _article;
  String _unit = 'Dozen';
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _qty.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _qty.dispose();
    _amount.dispose();
    _tracking.dispose();
    super.dispose();
  }

  int get _pairs {
    final q = parseNum(_qty.text) ?? 0;
    return _unit == 'Dozen' ? dozenToPairs(q) : q.round();
  }

  String _fmtQty(int pairs) => _unit == 'Dozen' ? trimNum(pairsToDozen(pairs)) : '$pairs';

  Order? get _order {
    if (_orderId == null) return null;
    for (final o in widget.store.orders) {
      if (o.id == _orderId) return o;
    }
    return null;
  }

  void _pickOrder(String? id) {
    setState(() {
      _orderId = id;
      final o = _order;
      if (o != null) {
        _article = o.article;
        final rem = widget.store.remainingForOrder(o);
        _qty.text = _fmtQty(rem);
        _amount.text = trimNum(o.pairs == 0 ? 0 : o.amount * rem / o.pairs);
      }
    });
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final d = await widget.store.addDispatch(
        customerId: _customerId ?? '',
        article: _article ?? '',
        pairs: _pairs,
        amount: parseNum(_amount.text)!,
        tracking: _tracking.text,
        date: _date,
        orderId: _orderId,
      );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Dispatched. Invoice ${d.invoiceNo} created.');
    } on RuleError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final stock = _article == null ? null : store.stockOf(_article!);
    final names = [
      for (final i in store.stockItems)
        if (i.pairs > 0 || i.name == _article) i.name,
    ];
    final openOrders = _customerId == null ? <Order>[] : store.openOrdersFor(_customerId!);

    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('New Dispatch'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: _customerId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Customer / Trader', prefixIcon: Icon(Icons.person_rounded)),
              items: [for (final c in store.customers) DropdownMenuItem(value: c.id, child: Text(c.name))],
              onChanged: (v) => setState(() {
                _customerId = v;
                _orderId = null;
              }),
              validator: (v) => v == null ? 'Select a customer' : null,
            ),
            if (openOrders.isNotEmpty) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                key: ValueKey('order-$_customerId'),
                initialValue: _orderId,
                isExpanded: true,
                decoration: const InputDecoration(
                    labelText: 'Fulfil order (optional)', prefixIcon: Icon(Icons.assignment_rounded)),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('No order - direct dispatch')),
                  for (final o in openOrders)
                    DropdownMenuItem<String?>(
                      value: o.id,
                      child: Text(
                        '${o.article} - ${fmtInt(store.remainingForOrder(o))} pairs left',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _pickOrder,
              ),
            ],
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: ValueKey('article-$_article-$_orderId'),
              initialValue: _article,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Product / Article', prefixIcon: Icon(Icons.checkroom_rounded)),
              items: [
                for (final n in names)
                  DropdownMenuItem(
                    value: n,
                    child: Text('$n  (${fmtInt(store.stockOf(n))} pairs in stock)', overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _orderId != null ? null : (v) => setState(() => _article = v),
              validator: (v) => v == null ? 'Select a product' : null,
            ),
            if (stock != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Available: ${fmtInt(stock)} pairs (${trimNum(pairsToDozen(stock))} Dozen)',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: _pairs > stock ? AppColors.red : AppColors.green,
                    ),
                  ),
                ),
              ),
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
                  decoration: const InputDecoration(labelText: 'Quantity'),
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
                      ? 'Stock deduction: ${fmtInt(_pairs)} pairs'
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
                  labelText: 'Bill Amount (Rs.)', prefixIcon: Icon(Icons.payments_rounded)),
              validator: (v) => requiredNum(v, allowZero: true),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _tracking,
              decoration: const InputDecoration(
                  labelText: 'Tracking Number', prefixIcon: Icon(Icons.qr_code_2_rounded)),
            ),
            const SizedBox(height: 14),
            DateField(label: 'Dispatch Date', value: _date, onChanged: (d) => setState(() => _date = d)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Dispatch')),
      ],
    );
  }
}
