import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class InventoryScreen extends StatelessWidget {
  const InventoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    return ScreenBody(
      fab: GradientFab(
        icon: Icons.add_rounded,
        label: 'Add Material',
        onPressed: () => showDialog(context: context, builder: (_) => MaterialDialog(store: s)),
      ),
      children: [
        const ModuleBanner(
          icon: Icons.scale_rounded,
          title: 'Raw Material Inventory',
          subtitle: 'Track every material, its quantity and value.',
          color: AppColors.orange,
        ),
        const SectionTitle('Inventory Summary'),
        ResponsiveGrid(minTileWidth: 150, children: [
          StatTile(
            icon: Icons.category_rounded,
            label: 'Total Materials',
            color: AppColors.purple,
            value: CountUp(value: s.materials.length, format: (v) => v.round().toString()),
          ),
          StatTile(
            icon: Icons.scale_rounded,
            label: 'Total Quantity',
            color: AppColors.orange,
            value: CountUp(value: s.totalMaterialKg, format: (v) => '${v.toStringAsFixed(2)} KG'),
          ),
          StatTile(
            icon: Icons.payments_rounded,
            label: 'Total Inventory Value',
            color: AppColors.green,
            value: CountUp(value: s.totalMaterialValue, format: fmtMoney),
          ),
        ]),
        const SectionTitle('Material Records'),
        if (s.materials.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.scale_outlined,
              title: 'No raw materials yet',
              hint: 'Tap "Add Material" to record your first material.',
            ),
          )
        else
          ResponsiveGrid(minTileWidth: 300, children: [
            for (final m in s.materials) _MaterialCard(m: m, store: s),
          ]),
      ],
    );
  }
}

class _MaterialCard extends StatelessWidget {
  final RawMaterial m;
  final AppStore store;
  const _MaterialCard({required this.m, required this.store});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.orange.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.inventory_rounded, color: AppColors.orange),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(m.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'edit') {
                showDialog(context: context, builder: (_) => MaterialDialog(store: store, existing: m));
              } else if (v == 'delete') {
                if (await confirm(context, 'Delete material?', 'Remove "${m.name}" from inventory?')) {
                  try {
                    await store.deleteMaterial(m.id);
                    if (context.mounted) toast(context, 'Material deleted');
                  } on RuleError catch (e) {
                    if (context.mounted) toast(context, e.message, error: true);
                  }
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ]),
        ByTag(m.by),
        const Divider(height: 22),
        _row('Quantity', '${m.qtyKg.toStringAsFixed(2)} KG'),
        _row('Price per KG', fmtMoney(m.pricePerKg)),
        _row('Total Value', fmtMoney(m.value), bold: true),
        if (m.pricePerKg == 0)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Row(children: [
              Icon(Icons.info_outline, size: 16, color: AppColors.orange),
              SizedBox(width: 6),
              Expanded(
                child: Text('Price is Rs. 0.00 - edit to set the real price.',
                    style: TextStyle(color: AppColors.orange, fontSize: 12.5)),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _row(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Text(k, style: const TextStyle(color: AppColors.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(v,
                  style: TextStyle(
                      fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
                      color: bold ? AppColors.navy2 : AppColors.ink)),
            ),
          ),
        ]),
      );
}

class MaterialDialog extends StatefulWidget {
  final AppStore store;
  final RawMaterial? existing;
  const MaterialDialog({super.key, required this.store, this.existing});

  @override
  State<MaterialDialog> createState() => _MaterialDialogState();
}

class _MaterialDialogState extends State<MaterialDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _qty = TextEditingController(
      text: widget.existing == null ? '' : trimNum(widget.existing!.qtyKg));
  late final TextEditingController _price = TextEditingController(
      text: widget.existing == null ? '' : trimNum(widget.existing!.pricePerKg));
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.store.saveMaterial(
        id: widget.existing?.id,
        name: _name.text,
        qtyKg: parseNum(_qty.text)!,
        pricePerKg: parseNum(_price.text)!,
      );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, widget.existing == null ? 'Material added' : 'Material updated');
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
      title: Text(widget.existing == null ? 'Add Material' : 'Edit Material'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Material Name', prefixIcon: Icon(Icons.inventory_rounded)),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _qty,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Quantity (KG)', prefixIcon: Icon(Icons.scale_rounded)),
              validator: (v) => requiredNum(v, allowZero: true),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Price per KG (Rs.)', prefixIcon: Icon(Icons.payments_rounded)),
              validator: (v) => requiredNum(v, allowZero: true),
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
