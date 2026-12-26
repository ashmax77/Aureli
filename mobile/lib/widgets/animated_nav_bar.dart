import '../theme/app_colors.dart';
import '../theme/app_text.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One tab of [AnimatedNavBar]: an outline icon when idle and a filled one when selected.
class NavBarDestination {
  const NavBarDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// A short moving underline marks the active tab. Labels stay visible.
class AnimatedNavBar extends StatelessWidget {
  const AnimatedNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.destinations,
  }) : assert(destinations.length >= 2);

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<NavBarDestination> destinations;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Material(
      color: t.panel,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth / destinations.length;
            final position = Directionality.of(context) == TextDirection.rtl
                ? destinations.length - currentIndex - 1
                : currentIndex;
            return Stack(
              children: [
                Divider(color: t.hairline, height: 1),
                AnimatedPositioned(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  top: 0,
                  left: width * (position + .5) - 14,
                  width: 28,
                  height: 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: t.emerald,
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < destinations.length; i++)
                      Expanded(child: _item(context, i)),
                  ],
                ),
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int index) {
    final item = destinations[index];
    final selected = index == currentIndex;
    final color = selected ? context.tokens.emerald : context.tokens.inkMuted;
    void select() {
      if (!selected) HapticFeedback.selectionClick();
      onTap(index);
    }

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      onTap: select,
      excludeSemantics: true,
      child: InkResponse(
        onTap: select,
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? item.selectedIcon : item.icon, size: 22, color: color),
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  softWrap: false,
                  style: AppText.label.copyWith(
                    fontSize: 11.5,
                    letterSpacing: 0,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
