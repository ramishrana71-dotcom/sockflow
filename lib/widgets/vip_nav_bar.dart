import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

class NavDest {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String title;
  final Color color;
  const NavDest(this.icon, this.activeIcon, this.label, this.title, [this.color = AppColors.purple]);
}

/// Floating "VIP" bottom navigation: glossy navy capsule, the selected item
/// expands into a glowing purple pill with its label, the bar auto-scrolls to
/// keep the selected item in view, and it works for any number of items.
class VipNavBar extends StatefulWidget {
  final List<NavDest> items;
  final int index;
  final ValueChanged<int> onChanged;
  const VipNavBar({super.key, required this.items, required this.index, required this.onChanged});

  @override
  State<VipNavBar> createState() => _VipNavBarState();
}

class _VipNavBarState extends State<VipNavBar> {
  final ScrollController _sc = ScrollController();
  late List<GlobalKey> _keys;

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.items.length, (_) => GlobalKey());
  }

  @override
  void didUpdateWidget(covariant VipNavBar old) {
    super.didUpdateWidget(old);
    if (old.items.length != widget.items.length) {
      _keys = List.generate(widget.items.length, (_) => GlobalKey());
    }
    if (old.index != widget.index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.index >= _keys.length) return;
        final ctx = _keys[widget.index].currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.5,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        // heightFactor: 1 keeps the bar at its own height (a plain Center would
        // grow to the whole screen inside Scaffold.bottomNavigationBar).
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Container(
              height: 70,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.navy, AppColors.navy2],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(36),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.45),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                  BoxShadow(
                    color: AppColors.purple.withValues(alpha: 0.25),
                    blurRadius: 40,
                    spreadRadius: -6,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(36),
                child: LayoutBuilder(builder: (context, c) {
                  return SingleChildScrollView(
                    controller: _sc,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Container(
                      constraints: BoxConstraints(minWidth: c.maxWidth),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < widget.items.length; i++)
                            _Item(
                              key: _keys[i],
                              dest: widget.items[i],
                              selected: i == widget.index,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.onChanged(i);
                              },
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  final NavDest dest;
  final bool selected;
  final VoidCallback onTap;
  const _Item({super.key, required this.dest, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: dest.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
          padding: EdgeInsets.symmetric(horizontal: selected ? 14 : 10, vertical: 0),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(colors: [
                    dest.color,
                    Color.lerp(dest.color, Colors.white, 0.28)!,
                  ])
                : null,
            borderRadius: BorderRadius.circular(28),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: dest.color.withValues(alpha: 0.6),
                      blurRadius: 20,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : const [],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (w, a) => ScaleTransition(scale: a, child: w),
              child: Icon(
                selected ? dest.activeIcon : dest.icon,
                key: ValueKey(selected),
                size: 24,
                color: selected ? Colors.white : Colors.white60,
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutCubic,
              child: selected
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        dest.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ]),
        ),
      ),
    );
  }
}
