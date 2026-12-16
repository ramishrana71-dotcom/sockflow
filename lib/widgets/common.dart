import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import '../util.dart';

bool isWide(BuildContext c) => MediaQuery.of(c).size.width >= 900;

void toast(BuildContext context, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Row(children: [
      Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white),
      const SizedBox(width: 10),
      Expanded(child: Text(msg)),
    ]),
    backgroundColor: error ? AppColors.red : AppColors.navy,
  ));
}

Future<bool> confirm(BuildContext context, String title, String message) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.red),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Fade + slide-up entrance. Higher [index] enters slightly later (stagger).
class Reveal extends StatelessWidget {
  final Widget child;
  final int index;
  const Reveal({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final ms = 380 + index.clamp(0, 10).toInt() * 70;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      builder: (context, v, ch) => Opacity(
        opacity: v.clamp(0.0, 1.0).toDouble(),
        child: Transform.translate(offset: Offset(0, 26 * (1 - v)), child: ch),
      ),
      child: child,
    );
  }
}

/// Number that counts up when it appears or changes.
class CountUp extends StatelessWidget {
  final num value;
  final String Function(num) format;
  final TextStyle? style;
  const CountUp({super.key, required this.value, required this.format, this.style});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(format(v), style: style),
    );
  }
}

class AppCard extends StatefulWidget {
  final Widget child;
  final EdgeInsets padding;
  final Gradient? gradient;
  final VoidCallback? onTap;
  final Color? color;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.gradient,
    this.onTap,
    this.color,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    final tappable = widget.onTap != null;
    final lifted = tappable && _hover;
    return MouseRegion(
      cursor: tappable ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: tappable ? (_) => setState(() => _hover = true) : null,
      onExit: tappable ? (_) => setState(() => _hover = false) : null,
      child: AnimatedScale(
        scale: _down ? 0.97 : (lifted ? 1.02 : 1.0),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          decoration: BoxDecoration(
            color: widget.gradient == null ? (widget.color ?? Colors.white) : null,
            gradient: widget.gradient,
            borderRadius: radius,
            border: widget.gradient == null
                ? Border.all(color: AppColors.navy.withValues(alpha: 0.05))
                : null,
            boxShadow: [
              BoxShadow(
                color: (lifted ? AppColors.purple : AppColors.navy).withValues(alpha: lifted ? 0.22 : 0.08),
                blurRadius: lifted ? 30 : 22,
                offset: Offset(0, lifted ? 14 : 8),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: widget.onTap,
              onHighlightChanged: tappable ? (v) => setState(() => _down = v) : null,
              child: Padding(padding: widget.padding, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget value;
  final Color color;
  final VoidCallback? onTap;
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color = AppColors.purple,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final compact = c.maxWidth < 220;
      final chip = Container(
        padding: EdgeInsets.all(compact ? 9 : 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.08),
          ]),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, color: color, size: compact ? 20 : 24),
      );
      final labelW = Text(label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: AppColors.muted, fontSize: compact ? 11.5 : 12.5, fontWeight: FontWeight.w600));
      final valueW = FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: DefaultTextStyle.merge(
          style: TextStyle(
              color: AppColors.ink, fontSize: compact ? 17 : 20, fontWeight: FontWeight.w800),
          child: value,
        ),
      );
      return AppCard(
        onTap: onTap,
        padding: EdgeInsets.all(compact ? 12 : 16),
        child: compact
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                chip,
                const SizedBox(height: 10),
                labelW,
                const SizedBox(height: 2),
                valueW,
              ])
            : Row(children: [
                chip,
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    labelW,
                    const SizedBox(height: 2),
                    valueW,
                  ]),
                ),
              ]),
      );
    });
  }
}

/// Lays children out in a responsive grid (1 col phone, 2 tablet, 3+ desktop).
class ResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final double minTileWidth;
  final double spacing;
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minTileWidth = 280,
    this.spacing = 14,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = (c.maxWidth / minTileWidth).floor().clamp(1, 4).toInt();
      final w = (c.maxWidth - spacing * (cols - 1)) / cols;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    });
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String hint;
  const EmptyState({super.key, required this.icon, required this.title, this.hint = ''});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (context, v, ch) => Transform.scale(scale: v, child: ch),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.purple.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 44, color: AppColors.purple),
          ),
        ),
        const SizedBox(height: 16),
        Text(title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
        if (hint.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(hint, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
        ],
      ]),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
      child: Row(children: [
        Container(
          width: 5,
          height: 20,
          decoration: BoxDecoration(
            gradient: AppColors.accentGradient,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  const Pill(this.text, {super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
    );
  }
}

class GradientFab extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  const GradientFab({super.key, required this.icon, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: Curves.elasticOut,
      builder: (context, v, ch) => Transform.scale(scale: v.clamp(0.0, 1.2).toDouble(), child: ch),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.accentGradient,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: AppColors.purple.withValues(alpha: 0.45),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(30),
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, color: Colors.white),
                const SizedBox(width: 8),
                Text(label,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Standard module page: centered max-width list + floating action button
/// that clears the floating nav bar on phones.
class ScreenBody extends StatelessWidget {
  final List<Widget> children;
  final Widget? fab;
  const ScreenBody({super.key, required this.children, this.fab});

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return Stack(children: [
      Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, wide ? 110 : 190),
            children: [
              for (var i = 0; i < children.length; i++) Reveal(index: i, child: children[i]),
            ],
          ),
        ),
      ),
      if (fab != null)
        Positioned(right: 18, bottom: wide ? 24 : 98, child: fab!),
    ]);
  }
}

class DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  const DateField({super.key, required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
        );
        if (d != null) onChanged(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_month_rounded, color: AppColors.purple),
        ),
        child: Text(fmtDate(value)),
      ),
    );
  }
}

/// Text field + tappable chips of previously used articles.
class ArticleInput extends StatelessWidget {
  final TextEditingController controller;
  final List<String> suggestions;
  final String label;
  const ArticleInput({
    super.key,
    required this.controller,
    required this.suggestions,
    this.label = 'Product / Article',
  });

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextFormField(
        controller: controller,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.checkroom_rounded),
        ),
        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
      if (suggestions.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final s in suggestions)
            ActionChip(
              label: Text(s),
              onPressed: () => controller.text = s,
            ),
        ]),
      ],
    ]);
  }
}

String? requiredNum(String? v, {bool allowZero = false}) {
  final n = parseNum(v);
  if (n == null) return 'Enter a number';
  if (n < 0 || (!allowZero && n == 0)) return allowZero ? 'Cannot be negative' : 'Must be greater than 0';
  return null;
}

/// Big coloured header shown at the top of every module screen.
class ModuleBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  const ModuleBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final light = Color.lerp(color, Colors.white, 0.25)!;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color.lerp(AppColors.navy, color, 0.25)!, color, light],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 28, offset: const Offset(0, 14)),
        ],
      ),
      child: Stack(children: [
        Positioned(
          right: -30,
          top: -40,
          child: Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.10)),
          ),
        ),
        Positioned(
          right: 40,
          bottom: -50,
          child: Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.3, end: 1),
              duration: const Duration(milliseconds: 800),
              curve: Curves.elasticOut,
              builder: (context, v, ch) => Transform.scale(scale: v, child: ch),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                ),
                child: Icon(icon, color: Colors.white, size: 30),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
                const SizedBox(height: 3),
                Text(subtitle,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, height: 1.3)),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Slow-moving soft colour glow behind the page content. Respects the
/// "reduce motion" accessibility setting (stays still).
class AuroraBackground extends StatefulWidget {
  final Color color;
  const AuroraBackground({super.key, required this.color});

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 20));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _blob(double t, double phase, Color color, double size, Alignment base) {
    final a = t * 2 * math.pi + phase;
    return Align(
      alignment: Alignment(base.x + 0.3 * math.sin(a), base.y + 0.2 * math.cos(a)),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0)]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Stack(children: [
            _blob(_c.value, 0, widget.color, 380, const Alignment(-1, -0.9)),
            _blob(_c.value, 2.1, AppColors.cyan, 320, const Alignment(1.1, -0.1)),
            _blob(_c.value, 4.2, AppColors.violet, 360, const Alignment(-0.2, 1.1)),
          ]),
        ),
      ),
    );
  }
}

/// 4-segment password strength meter.
class StrengthMeter extends StatelessWidget {
  final String password;
  const StrengthMeter({super.key, required this.password});

  @override
  Widget build(BuildContext context) {
    final score = passwordScore(password);
    const labels = ['Too short', 'Weak', 'Fair', 'Good', 'Strong'];
    final colors = [AppColors.red, AppColors.red, AppColors.orange, AppColors.cyan, AppColors.green];
    final c = colors[score];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 6,
              margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
              decoration: BoxDecoration(
                color: i < score ? c : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 4),
      Text(password.isEmpty ? 'Use 6+ characters, mix upper/lower case, digits & symbols' : labels[score],
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w700, color: password.isEmpty ? AppColors.muted : c)),
    ]);
  }
}

/// Small "entered by" chip shown on records (hidden when the author is unknown).
class ByTag extends StatelessWidget {
  final String by;
  const ByTag(this.by, {super.key});

  @override
  Widget build(BuildContext context) {
    if (by.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.indigo.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.person_outline_rounded, size: 13, color: AppColors.indigo),
            const SizedBox(width: 4),
            Flexible(
              child: Text('Entered by $by',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.indigo, fontSize: 11.5, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    );
  }
}
