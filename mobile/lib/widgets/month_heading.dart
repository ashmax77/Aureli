import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// One calendar control across spending, history, budgets and charts.
class MonthHeading extends StatelessWidget {
  const MonthHeading({
    super.key,
    required this.label,
    required this.previous,
    required this.next,
  });

  final String label;
  final VoidCallback? previous;
  final VoidCallback next;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Expanded(
          child: Text(label, style: AppText.title2.copyWith(
            fontSize: 16, fontWeight: FontWeight.w600, color: t.inkSecondary,
          )),
        ),
        IconButton(
          tooltip: 'Previous month',
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: previous,
        ),
        IconButton(
          tooltip: 'Next month',
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: next,
        ),
      ],
    );
  }
}
