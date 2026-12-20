import 'package:flutter/material.dart';

import '../models.dart';
import '../remote.dart' show SignUpData;
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class UsersScreen extends StatelessWidget {
  const UsersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final pending = s.users.where((u) => u.isPending).toList();
    final gms = s.users.where((u) => !u.isAdmin && !u.isPending).toList();
    return ScreenBody(
      fab: GradientFab(
        icon: Icons.person_add_alt_1_rounded,
        label: 'Add GM',
        onPressed: () => showDialog(context: context, builder: (_) => _GmDialog(store: s)),
      ),
      children: [
        const ModuleBanner(
          icon: Icons.admin_panel_settings_rounded,
          title: 'User Management',
          subtitle: 'Your GM accounts. Only the owner can change these.',
          color: AppColors.indigo,
        ),
        const SectionTitle('Owner'),
        for (final u in s.users.where((u) => u.isAdmin))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _UserCard(userId: u.id, store: s),
          ),
        if (pending.isNotEmpty) ...[
          SectionTitle('Waiting for approval (${pending.length})'),
          ResponsiveGrid(minTileWidth: 320, children: [
            for (final u in pending) _UserCard(userId: u.id, store: s),
          ]),
        ],
        const SectionTitle('GM Accounts'),
        if (gms.isEmpty)
          const AppCard(
            child: EmptyState(
              icon: Icons.manage_accounts_outlined,
              title: 'No GM accounts found',
              hint: 'Tap "Add GM" to create one.',
            ),
          )
        else
          ResponsiveGrid(minTileWidth: 320, children: [
            for (final u in gms) _UserCard(userId: u.id, store: s),
          ]),
      ],
    );
  }
}

class _UserCard extends StatelessWidget {
  final String userId;
  final AppStore store;
  const _UserCard({required this.userId, required this.store});

  Widget _count(IconData icon, String label, int n, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: c),
          const SizedBox(width: 5),
          Text('$n $label', style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 12)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final u = store.users.firstWhere((e) => e.id == userId);
    final me = store.current?.id == u.id;
    final color = u.isAdmin ? AppColors.purple : (u.isPending ? AppColors.orange : AppColors.cyan);
    final stats = (u.isAdmin || u.isPending) ? null : store.statsFor(u.username, email: u.email);
    return AppCard(
      onTap: stats == null
          ? null
          : () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => _GmActivitySheet(user: u, stats: stats),
              ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: color.withValues(alpha: 0.15),
            child: Icon(u.isAdmin ? Icons.shield_rounded : (u.isPending ? Icons.hourglass_top_rounded : Icons.badge_rounded),
                color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(me ? '${u.displayName} (you)' : u.displayName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink)),
              Text(
                  [
                    if (u.username.isNotEmpty) '@${u.username}',
                    if (u.phone.isNotEmpty) u.phone,
                    u.isAdmin ? 'Owner' : (u.isPending ? 'Waiting for your approval' : fmtDate(u.createdAt)),
                  ].join('  -  '),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              if (u.email.isNotEmpty && u.email != u.username)
                Text(u.email,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ]),
          ),
          Pill(u.role, color: color),
          if (u.isPending)
            IconButton(
              tooltip: 'Approve as GM',
              icon: const Icon(Icons.check_circle_rounded, color: AppColors.teal),
              onPressed: () async {
                try {
                  await store.approveUser(u.id);
                  if (context.mounted) toast(context, '${u.displayName} approved as GM');
                } on RuleError catch (e) {
                  if (context.mounted) toast(context, e.message, error: true);
                }
              },
            ),
          if (!me && !u.isAdmin)
            IconButton(
              tooltip: u.isPending ? 'Reject' : 'Remove',
              icon: Icon(u.isPending ? Icons.cancel_outlined : Icons.delete_outline_rounded, color: AppColors.red),
              onPressed: () async {
                final what = u.isPending ? 'Reject request?' : 'Remove account?';
                final msg = u.isPending
                    ? 'Reject ${u.displayName}? Their sign-up will be deleted.'
                    : 'Remove ${u.displayName}? Their entered records stay in the system.';
                if (!await confirm(context, what, msg)) return;
                try {
                  await store.deleteUser(u.id);
                  if (context.mounted) toast(context, u.isPending ? 'Request rejected' : 'Account removed');
                } on RuleError catch (e) {
                  if (context.mounted) toast(context, e.message, error: true);
                }
              },
            ),
        ]),
        if (stats != null) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _count(Icons.precision_manufacturing_rounded, 'production', stats.productions.length, AppColors.violet),
            _count(Icons.assignment_rounded, 'orders', stats.orders.length, AppColors.blue),
            _count(Icons.local_shipping_rounded, 'dispatch', stats.dispatches.length, AppColors.cyan),
            _count(Icons.inventory_2_rounded, 'stock', stats.adjustments.length, AppColors.teal),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.touch_app_rounded, size: 14, color: AppColors.muted),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                  stats.total == 0 ? 'No entries yet' : 'Tap to see everything ${u.username.split('@').first} entered',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
          ]),
        ],
      ]),
    );
  }
}

class _Entry {
  final DateTime date;
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  _Entry(this.date, this.icon, this.color, this.title, this.subtitle);
}

/// Everything one GM entered, newest first (for the Admin).
class _GmActivitySheet extends StatelessWidget {
  final AppUser user;
  final UserStats stats;
  const _GmActivitySheet({required this.user, required this.stats});

  @override
  Widget build(BuildContext context) {
    final entries = <_Entry>[
      for (final p in stats.productions)
        _Entry(p.date, Icons.precision_manufacturing_rounded, AppColors.violet, 'Production: ${p.article}',
            '${fmtInt(p.totalPairs)} pairs (${fmtInt(p.acceptedPairs)} accepted) - Machine ${p.machine}'),
      for (final o in stats.orders)
        _Entry(o.date, Icons.assignment_rounded, AppColors.blue, 'Order: ${o.customerName}',
            '${o.article} - ${fmtInt(o.pairs)} pairs - ${fmtMoney(o.amount)}'),
      for (final d in stats.dispatches)
        _Entry(d.date, Icons.local_shipping_rounded, AppColors.cyan, 'Dispatch ${d.invoiceNo}',
            '${d.customerName} - ${d.article} - ${fmtInt(d.pairs)} pairs - ${fmtMoney(d.amount)}'),
      for (final a in stats.adjustments)
        _Entry(a.date, Icons.inventory_2_rounded, AppColors.teal,
            'Stock ${a.pairs > 0 ? 'added' : 'removed'}: ${a.article}',
            '${fmtInt(a.pairs.abs())} pairs${a.note.isEmpty ? '' : ' - ${a.note}'}'),
    ]..sort((a, b) => b.date.compareTo(a.date));

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, controller) => Container(
        decoration: const BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(4)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
            child: Row(children: [
              CircleAvatar(
                backgroundColor: AppColors.cyan.withValues(alpha: 0.15),
                child: const Icon(Icons.badge_rounded, color: AppColors.cyan),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(user.displayName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.ink)),
                  Text('${stats.total} records entered',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                ]),
              ),
              IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
            ]),
          ),
          Expanded(
            child: entries.isEmpty
                ? const Center(child: EmptyState(icon: Icons.history_toggle_off_rounded, title: 'Nothing entered yet'))
                : ListView.separated(
                    controller: controller,
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final e = entries[i];
                      return AppCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: e.color.withValues(alpha: 0.13),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(e.icon, color: e.color, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(e.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text(e.subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                            ]),
                          ),
                          Text(fmtDate(e.date), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                        ]),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

class _GmDialog extends StatefulWidget {
  final AppStore store;
  const _GmDialog({required this.store});

  @override
  State<_GmDialog> createState() => _GmDialogState();
}

class _GmDialogState extends State<_GmDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _user = TextEditingController();
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  bool _hide = true;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _user, _phone, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.store.addGm(SignUpData(
        name: _name.text,
        email: _email.text,
        username: _user.text,
        phone: _phone.text,
        role: 'GM',
        password: _pass.text,
      ));
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'GM account added');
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
      title: const Text('Add GM'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Full name',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              validator: (v) => (v == null || v.trim().length < 2) ? 'Enter the full name' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.alternate_email_rounded),
              ),
              validator: emailError,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _user,
              decoration: const InputDecoration(
                labelText: 'Username',
                helperText: 'The GM logs in with this',
                prefixIcon: Icon(Icons.person_rounded),
              ),
              validator: usernameError,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone number',
                prefixIcon: Icon(Icons.phone_rounded),
              ),
              validator: phoneError,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _pass,
              obscureText: _hide,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_rounded),
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
              validator: (v) => (v == null || v.length < 6) ? 'At least 6 characters' : null,
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Add GM')),
      ],
    );
  }
}
