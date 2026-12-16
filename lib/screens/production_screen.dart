import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class ProductionScreen extends StatelessWidget {
  const ProductionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    return ScreenBody(
      fab: GradientFab(
        icon: Icons.add_rounded,
        label: 'Add Production',
        onPressed: () => showDialog(context: context, builder: (_) => ProductionDialog(store: s)),
      ),
      children: [
        const ModuleBanner(
          icon: Icons.precision_manufacturing_rounded,
          title: 'Production Floor',
          subtitle: 'Log machine runs - dozens turn into pairs automatically.',
          color: AppColors.violet,
        ),
        const SectionTitle('Production Summary'),
        ResponsiveGrid(minTileWidth: 150, children: [
          StatTile(
            icon: Icons.precision_manufacturing_rounded,
            label: 'Total Produced',
            color: AppColors.purple,
            value: CountUp(value: s.totalProducedPairs, format: (v) => '${fmtInt(v)} pairs'),
          ),
          StatTile(
            icon: Icons.check_circle_rounded,
            label: 'Accepted',
            color: AppColors.green,
            value: CountUp(value: s.totalAcceptedPairs, format: (v) => '${fmtInt(v)} pairs'),
          ),
          StatTile(
            icon: Icons.cancel_rounded,
            label: 'Defective',
            color: AppColors.red,
            value: CountUp(value: s.totalDefectivePairs, format: (v) => '${fmtInt(v)} pairs'),
          ),
        ]),
        const SectionTitle('Production Records'),
        if (s.productions.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.precision_manufacturing_outlined,
              title: 'No production recorded',
              hint: 'Tap "Add Production" to log a machine run.',
            ),
          )
        else
          ResponsiveGrid(minTileWidth: 330, children: [
            for (final p in s.productions) _ProductionCard(p: p, store: s),
          ]),
      ],
    );
  }
}

class _ProductionCard extends StatelessWidget {
  final Production p;
  final AppStore store;
  const _ProductionCard({required this.p, required this.store});

  Widget _num(String label, int v, Color c) => Expanded(
        child: Column(children: [
          Text(fmtInt(v), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: c)),
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final pct = p.totalPairs == 0 ? 0.0 : p.acceptedPairs / p.totalPairs;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(p.article,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          Pill('Machine ${p.machine}', color: AppColors.purple),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
            onPressed: () async {
              if (!await confirm(context, 'Delete production?',
                  'Remove this ${p.article} run? Its accepted pairs leave stock.')) {
                return;
              }
              try {
                await store.deleteProduction(p.id);
                if (context.mounted) toast(context, 'Production deleted');
              } on RuleError catch (e) {
                if (context.mounted) toast(context, e.message, error: true);
              }
            },
          ),
        ]),
        Row(children: [
          const Icon(Icons.event_rounded, size: 15, color: AppColors.muted),
          const SizedBox(width: 4),
          Text(fmtDate(p.date), style: const TextStyle(color: AppColors.muted)),
        ]),
        ByTag(p.by),
        const SizedBox(height: 14),
        Row(children: [
          _num('Total Pairs', p.totalPairs, AppColors.navy2),
          _num('Accepted', p.acceptedPairs, AppColors.green),
          _num('Defective', p.defectivePairs, AppColors.red),
        ]),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Stock Transfer', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          Text(p.transferred ? '100%' : '0%',
              style: TextStyle(
                  fontWeight: FontWeight.w800, color: p.transferred ? AppColors.green : AppColors.orange)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: p.transferred ? pct : 0),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => LinearProgressIndicator(
              value: v,
              minHeight: 9,
              backgroundColor: AppColors.red.withValues(alpha: 0.18),
              color: AppColors.green,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Icon(p.transferred ? Icons.check_circle_rounded : Icons.hourglass_bottom_rounded,
              size: 16, color: p.transferred ? AppColors.green : AppColors.orange),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              p.transferred
                  ? '${fmtInt(p.acceptedPairs)} accepted pairs transferred to stock'
                  : 'Awaiting stock transfer',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ),
        ]),
      ]),
    );
  }
}

class ProductionDialog extends StatefulWidget {
  final AppStore store;
  const ProductionDialog({super.key, required this.store});

  @override
  State<ProductionDialog> createState() => _ProductionDialogState();
}

class _ProductionDialogState extends State<ProductionDialog> {
  final _form = GlobalKey<FormState>();
  final _machine = TextEditingController();
  final _article = TextEditingController();
  final _total = TextEditingController();
  final _accepted = TextEditingController();
  final _defective = TextEditingController(text: '0');
  DateTime _date = DateTime.now();
  bool _saving = false;
  bool _acceptedTouched = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_total, _accepted, _defective]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_machine, _article, _total, _accepted, _defective]) {
      c.dispose();
    }
    super.dispose();
  }

  int _pairs(TextEditingController c) => dozenToPairs(parseNum(c.text) ?? 0);

  /// Accepted follows (Total - Defective) until the user edits it by hand.
  void _autoAccepted() {
    if (_acceptedTouched) return;
    final t = parseNum(_total.text) ?? 0;
    final d = parseNum(_defective.text) ?? 0;
    final a = t - d;
    final text = a < 0 ? '' : trimNum(a);
    if (_accepted.text != text) {
      _accepted.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.store.addProduction(
        date: _date,
        article: _article.text,
        machine: _machine.text,
        totalPairs: _pairs(_total),
        acceptedPairs: _pairs(_accepted),
        defectivePairs: _pairs(_defective),
      );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Production saved - accepted pairs moved to stock');
    } on RuleError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tp = _pairs(_total), ap = _pairs(_accepted), dp = _pairs(_defective);
    final ok = tp > 0 && ap + dp == tp;

    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('Add Production'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DateField(label: 'Production Date', value: _date, onChanged: (d) => setState(() => _date = d)),
            const SizedBox(height: 14),
            TextFormField(
              controller: _machine,
              decoration: const InputDecoration(
                  labelText: 'Machine Name / No.', prefixIcon: Icon(Icons.settings_rounded)),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 14),
            ArticleInput(
              controller: _article,
              suggestions: widget.store.knownArticles,
              label: 'Pair (Product / Article)',
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _total,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => _autoAccepted(),
              decoration: const InputDecoration(labelText: 'Total Dozen', prefixIcon: Icon(Icons.inventory_2_rounded)),
              validator: (v) => requiredNum(v),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _accepted,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => _acceptedTouched = true,
                  decoration: const InputDecoration(labelText: 'Accepted Dozen'),
                  validator: (v) => requiredNum(v, allowZero: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _defective,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => _autoAccepted(),
                  decoration: const InputDecoration(labelText: 'Defective Dozen'),
                  validator: (v) => requiredNum(v, allowZero: true),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (ok ? AppColors.green : AppColors.orange).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: (ok ? AppColors.green : AppColors.orange).withValues(alpha: 0.4)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.calculate_rounded, color: ok ? AppColors.green : AppColors.orange, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('Automatic Pairs Calculation',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ]),
                const SizedBox(height: 8),
                Text('Total: ${fmtInt(tp)} pairs', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('Accepted: ${fmtInt(ap)} pairs', style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700)),
                Text('Defective: ${fmtInt(dp)} pairs', style: const TextStyle(color: AppColors.red, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  ok
                      ? '1 Dozen = $pairsPerDozen Pairs (e.g. 5 Dozen = ${5 * pairsPerDozen} Pairs)'
                      : 'Accepted + Defective must equal Total.',
                  style: TextStyle(fontSize: 12.5, color: ok ? AppColors.muted : AppColors.orange),
                ),
              ]),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save')),
      ],
    );
  }
}
