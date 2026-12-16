import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class StockScreen extends StatelessWidget {
  const StockScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final items = s.stockItems;
    return ScreenBody(
      fab: GradientFab(
        icon: Icons.add_box_rounded,
        label: 'Add Stock',
        onPressed: () => showDialog(context: context, builder: (_) => StockDialog(store: s)),
      ),
      children: [
        const ModuleBanner(
          icon: Icons.inventory_2_rounded,
          title: 'Finished Goods Stock',
          subtitle: 'Add opening stock, correct counts and see where every pair came from.',
          color: AppColors.teal,
        ),
        const SectionTitle('Stock Summary'),
        ResponsiveGrid(minTileWidth: 150, children: [
          StatTile(
            icon: Icons.checkroom_rounded,
            label: 'Articles',
            color: AppColors.purple,
            value: CountUp(value: items.length, format: (v) => v.round().toString()),
          ),
          StatTile(
            icon: Icons.inventory_2_rounded,
            label: 'Total Stock',
            color: AppColors.teal,
            value: CountUp(value: s.totalStockPairs, format: (v) => '${fmtInt(v)} pairs'),
          ),
          StatTile(
            icon: Icons.view_in_ar_rounded,
            label: 'In Dozen',
            color: AppColors.orange,
            value: CountUp(value: pairsToDozen(s.totalStockPairs), format: (v) => '${v.toStringAsFixed(1)} dz'),
          ),
        ]),
        const SectionTitle('Stock by Article'),
        if (items.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No stock yet',
              hint: 'Tap "Add Stock" to enter existing stock, or record a production run.',
            ),
          )
        else
          ResponsiveGrid(minTileWidth: 300, children: [
            for (final it in items) _StockCard(item: it, store: s),
          ]),
        const SectionTitle('Manual Stock Movements'),
        if (s.adjustments.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.swap_vert_rounded,
              title: 'No manual movements',
              hint: 'Stock you add or remove by hand is listed here.',
            ),
          )
        else
          AppCard(
            child: Column(children: [
              for (final a in s.adjustments.take(20)) _AdjustmentRow(a: a),
            ]),
          ),
      ],
    );
  }
}

class _StockCard extends StatelessWidget {
  final StockItem item;
  final AppStore store;
  const _StockCard({required this.item, required this.store});

  Widget _kv(String k, String v, Color c) => Expanded(
        child: Column(children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(v, style: TextStyle(fontWeight: FontWeight.w900, color: c, fontSize: 15)),
          ),
          Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final low = item.pairs <= 0;
    final color = low ? AppColors.red : AppColors.teal;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(item.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          Pill(low ? 'Out of stock' : 'In stock', color: color),
        ]),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: CountUp(
            value: item.pairs,
            format: (v) => '${fmtInt(v)} pairs',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: color),
          ),
        ),
        Text('${trimNum(pairsToDozen(item.pairs))} dozen available',
            style: const TextStyle(color: AppColors.muted)),
        const Divider(height: 22),
        Row(children: [
          _kv('Produced', fmtInt(item.produced), AppColors.green),
          _kv('Added / Removed', '${item.adjusted >= 0 ? '+' : ''}${fmtInt(item.adjusted)}', AppColors.blue),
          _kv('Dispatched', fmtInt(item.dispatched), AppColors.orange),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.teal),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
              onPressed: () => showDialog(
                  context: context, builder: (_) => StockDialog(store: store, article: item.name)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.remove_rounded),
              label: const Text('Remove'),
              onPressed: () => showDialog(
                  context: context,
                  builder: (_) => StockDialog(store: store, article: item.name, add: false)),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _AdjustmentRow extends StatelessWidget {
  final StockAdjustment a;
  const _AdjustmentRow({required this.a});

  @override
  Widget build(BuildContext context) {
    final plus = a.pairs > 0;
    final c = plus ? AppColors.green : AppColors.red;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: c.withValues(alpha: 0.14),
        child: Icon(plus ? Icons.add_rounded : Icons.remove_rounded, color: c),
      ),
      title: Text(a.article, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('${fmtDate(a.date)}${a.note.isEmpty ? '' : '  -  ${a.note}'}${a.by.isEmpty ? '' : '  -  by ${a.by}'}'),
      trailing: Text('${plus ? '+' : '-'}${fmtInt(a.pairs.abs())} pairs',
          style: TextStyle(fontWeight: FontWeight.w900, color: c)),
    );
  }
}

class StockDialog extends StatefulWidget {
  final AppStore store;
  final String? article;
  final bool add;
  const StockDialog({super.key, required this.store, this.article, this.add = true});

  @override
  State<StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<StockDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _article = TextEditingController(text: widget.article ?? '');
  final _qty = TextEditingController();
  final _note = TextEditingController();
  late bool _add = widget.add;
  String _unit = 'Dozen';
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _qty.addListener(() => setState(() {}));
    _article.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _article.dispose();
    _qty.dispose();
    _note.dispose();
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
      await widget.store.addStockAdjustment(
        article: _article.text,
        pairs: _add ? _pairs : -_pairs,
        note: _note.text,
        date: _date,
      );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, _add ? 'Stock added' : 'Stock removed');
    } on RuleError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final have = _article.text.trim().isEmpty ? null : widget.store.stockOf(_article.text);
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(_add ? 'Add Stock' : 'Remove Stock'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, icon: Icon(Icons.add_rounded), label: Text('Add')),
                  ButtonSegment(value: false, icon: Icon(Icons.remove_rounded), label: Text('Remove')),
                ],
                selected: {_add},
                onSelectionChanged: (v) => setState(() => _add = v.first),
              ),
            ),
            const SizedBox(height: 14),
            ArticleInput(controller: _article, suggestions: widget.store.knownArticles),
            if (have != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Current stock: ${fmtInt(have)} pairs (${trimNum(pairsToDozen(have))} dozen)',
                      style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w700, fontSize: 13)),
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
                      ? '${_add ? '+' : '-'}${fmtInt(_pairs)} pairs'
                      : '1 Dozen = $pairsPerDozen Pairs',
                  style: TextStyle(
                      color: _add ? AppColors.green : AppColors.red,
                      fontWeight: FontWeight.w700,
                      fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(
                  labelText: 'Note (optional) e.g. opening stock', prefixIcon: Icon(Icons.notes_rounded)),
            ),
            const SizedBox(height: 14),
            DateField(label: 'Date', value: _date, onChanged: (d) => setState(() => _date = d)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_add ? 'Add Stock' : 'Remove Stock')),
      ],
    );
  }
}
