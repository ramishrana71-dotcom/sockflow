import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';

class CustomersScreen extends StatelessWidget {
  const CustomersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    return ScreenBody(
      fab: GradientFab(
        icon: Icons.person_add_alt_1_rounded,
        label: 'Add Customer',
        onPressed: () => showDialog(context: context, builder: (_) => CustomerDialog(store: s)),
      ),
      children: [
        const ModuleBanner(
          icon: Icons.groups_rounded,
          title: 'Customers & Traders',
          subtitle: 'Everyone you sell to, ready for orders and dispatch.',
          color: AppColors.pink,
        ),
        const SectionTitle('Customers / Traders'),
        if (s.customers.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.groups_outlined,
              title: 'No customers yet',
              hint: 'Add customers to create orders and dispatches.',
            ),
          )
        else
          ResponsiveGrid(minTileWidth: 300, children: [
            for (final c in s.customers)
              AppCard(
                child: Row(children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppColors.purple.withValues(alpha: 0.14),
                    child: Text(c.name.characters.first.toUpperCase(),
                        style: const TextStyle(color: AppColors.purple, fontWeight: FontWeight.w900, fontSize: 18)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.name,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
                      if (c.phone.isNotEmpty)
                        Text(c.phone, style: const TextStyle(color: AppColors.muted)),
                      if (c.address.isNotEmpty)
                        Text(c.address,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                      ByTag(c.by),
                    ]),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'edit') {
                        showDialog(context: context, builder: (_) => CustomerDialog(store: s, existing: c));
                      } else {
                        if (!await confirm(context, 'Delete customer?', 'Remove ${c.name}?')) return;
                        try {
                          s.deleteCustomer(c.id);
                          if (context.mounted) toast(context, 'Customer deleted');
                        } on RuleError catch (e) {
                          if (context.mounted) toast(context, e.message, error: true);
                        }
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ]),
              ),
          ]),
      ],
    );
  }
}

class CustomerDialog extends StatefulWidget {
  final AppStore store;
  final Customer? existing;
  const CustomerDialog({super.key, required this.store, this.existing});

  @override
  State<CustomerDialog> createState() => _CustomerDialogState();
}

class _CustomerDialogState extends State<CustomerDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late final _address = TextEditingController(text: widget.existing?.address ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.store.saveCustomer(
        id: widget.existing?.id,
        name: _name.text,
        phone: _phone.text,
        address: _address.text,
      );
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Customer saved');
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
      title: Text(widget.existing == null ? 'Add Customer' : 'Edit Customer'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Customer / Trader Name', prefixIcon: Icon(Icons.person_rounded)),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone (optional)', prefixIcon: Icon(Icons.phone_rounded)),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _address,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Address (optional)', prefixIcon: Icon(Icons.location_on_rounded)),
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
