import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/app_tokens.dart';
import 'glass_card.dart';
import 'money_text.dart';

/// Where this month's spending stands against the budget.
enum BudgetState {
  /// No budget has been set, so there is nothing to compare with.
  none,
  onTrack,

  /// At or past 90 % of the budget (the same threshold the server alerts at).
  nearing,
  over;

  static BudgetState of({required double spent, required double? budget}) {
    if (budget == null || budget <= 0) return none;
    if (spent > budget) return over;
    if (spent / budget >= 0.9) return nearing;
    return onTrack;
  }

  String get label => switch (this) {
        none => 'No limit set',
        onTrack => 'On track',
        nearing => 'Nearing limit',
        over => 'Over budget',
      };

  IconData get icon => switch (this) {
        none => Icons.info_outline_rounded,
        onTrack => Icons.check_circle_outline_rounded,
        nearing => Icons.trending_up_rounded,
        over => Icons.error_outline_rounded,
      };

  Color color(AureliTokens t) => switch (this) {
        none => t.inkSecondary,
        onTrack => t.emerald,
        nearing => t.amber,
        over => t.coral,
      };
}

/// Spending, budget usage and cash flow for the selected month.
class SpendingHero extends StatelessWidget {
  const SpendingHero({
    super.key,
    required this.monthLabel,
    required this.spent,
    required this.income,
    required this.netCashFlow,
    required this.cashSpent,
    required this.bankSpent,
    this.budget,
    this.spendable,
    this.previousSpent = 0,
    this.previousMonthLabel,
    this.onTap,
  });

  /// Opens the budgets screen.
  final VoidCallback? onTap;

  /// E.g. "November".
  final String monthLabel;
  final double spent;
  final double income;
  final double netCashFlow;
  final double cashSpent;
  final double bankSpent;

  /// The total of the category budgets, if any are set.
  final double? budget;
  final double? spendable;

  /// Last month's spending, for the comparison line (hidden when zero).
  final double previousSpent;
  final String? previousMonthLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final state = BudgetState.of(spent: spent, budget: budget);
    final accent = state.color(t);
    final statusLabel = state == BudgetState.nearing && spent == budget
        ? 'At limit'
        : state.label;
    final hasBudget = state != BudgetState.none;
    final ratio = hasBudget ? spent / budget! : 0.0;
    final left = hasBudget ? budget! - spent : 0.0;

    final semantics =
        StringBuffer('Spent in $monthLabel: LKR ${formatAmount(spent)}');
    if (hasBudget) {
      semantics.write(
          ', ${(ratio * 100).round()} percent of the budget, $statusLabel');
    }

    semantics.write('. Cash LKR ${formatAmount(cashSpent)}. Bank LKR ${formatAmount(bankSpent)}');
    semantics.write('. Income LKR ${formatAmount(income)}. Net cash flow LKR ${formatAmount(netCashFlow)}.');
    if (spendable != null) semantics.write(' Monthly allowance LKR ${formatAmount(spendable!)}.');

    return Semantics(
      container: true,
      button: onTap != null,
      onTap: onTap,
      label: semantics.toString(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: GlassCard(
          variant: GlassVariant.hero,
          padding: const EdgeInsets.all(AppSpace.xl),
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text('Total spent', style: AppText.body.copyWith(color: t.inkSecondary)),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(statusLabel, style: AppText.label.copyWith(color: accent)),
                        if (onTap != null) Icon(Icons.chevron_right_rounded, color: accent, size: 17),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Money(spent, style: AppText.hero),
                ),
                if (previousSpent > 0 && previousMonthLabel != null) ...[
                  const SizedBox(height: AppSpace.xs),
                  _Comparison(
                    spent: spent,
                    previous: previousSpent,
                    previousMonthLabel: previousMonthLabel!,
                  ),
                ],
                if (hasBudget) ...[
                  const SizedBox(height: AppSpace.lg),
                  SizedBox(
                    width: double.infinity,
                    height: 23,
                    child: CustomPaint(painter: _BudgetScale(
                      ratio, t.emerald, t.hairline, accent,
                    )),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: AppSpace.sm,
                    runSpacing: 2,
                    children: [
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: 'LKR ${formatAmount(left.abs())}',
                            style: AppText.tabular(AppText.label)
                                .copyWith(color: left < 0 ? t.coral : t.ink),
                          ),
                          TextSpan(
                            text: left < 0 ? ' over' : ' left',
                            style:
                                AppText.label.copyWith(color: t.inkSecondary),
                          ),
                        ]),
                      ),
                      Text(
                        'of LKR ${formatAmount(budget!)}',
                        style: AppText.tabular(AppText.caption)
                            .copyWith(color: t.inkSecondary),
                      ),
                    ],
                  ),
                ],
                if (!hasBudget && onTap != null) ...[
                  const SizedBox(height: AppSpace.md),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Set budgets to track your progress',
                          style: AppText.label.copyWith(color: t.cobalt),
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded,
                          size: 18, color: t.cobalt),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpace.lg),
                Divider(height: 1, color: t.hairline),
                const SizedBox(height: AppSpace.lg),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Stat(
                        label: 'Income',
                        amount: income,
                        tone: MoneyTone.positive,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _Stat(
                        label: 'Net cash flow',
                        amount: netCashFlow,
                        tone: MoneyTone.bySign,
                        showPlus: true,
                      ),
                    ),
                  ],
                ),
                if (spendable != null) ...[
                  const SizedBox(height: 15),
                  const Divider(),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text('Monthly allowance', style: AppText.bodySmall.copyWith(color: t.inkSecondary)),
                      Money(spendable!, tone: spendable! < 0 ? MoneyTone.negative : MoneyTone.neutral),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Each tick is the same share of the larger of spending and budget.
/// Only the portion beyond the limit turns red.
class _BudgetScale extends CustomPainter {
  const _BudgetScale(this.ratio, this.normal, this.track, this.status);
  final double ratio;
  final Color normal;
  final Color track;
  final Color status;

  @override
  void paint(Canvas canvas, Size size) {
    final count = (size.width / 6).round().clamp(24, 90);
    final pitch = size.width / count;
    final limit = ratio > 1 ? 1 / ratio : 1.0;
    final paint = Paint()
      ..strokeWidth = pitch * .5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final fraction = (i + .5) / count;
      final x = fraction * size.width;
      final inset = i % 5 == 0 ? 2.0 : 5.0;
      paint.color = ratio > 1
          ? (fraction > limit ? status : normal)
          : (fraction <= ratio ? status : track);
      canvas.drawLine(Offset(x, inset), Offset(x, size.height - 2), paint);
    }
  }

  @override
  bool shouldRepaint(_BudgetScale old) =>
      ratio != old.ratio || normal != old.normal || track != old.track || status != old.status;
}

class _Comparison extends StatelessWidget {
  const _Comparison({
    required this.spent,
    required this.previous,
    required this.previousMonthLabel,
  });

  final double spent;
  final double previous;
  final String previousMonthLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final diff = (spent - previous) / previous * 100;
    final up = diff > 0.05;
    final down = diff < -0.05;
    final color = t.inkSecondary;
    final icon = up
        ? Icons.trending_up_rounded
        : (down ? Icons.trending_down_rounded : Icons.trending_flat_rounded);
    final text = up
        ? '${diff.abs().toStringAsFixed(1)}% more than $previousMonthLabel'
        : down
            ? '${diff.abs().toStringAsFixed(1)}% less than $previousMonthLabel'
            : 'Same as $previousMonthLabel';

    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: AppText.label.copyWith(color: color),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.amount,
    this.tone = MoneyTone.neutral,
    this.showPlus = false,
  });

  final String label;
  final double amount;
  final MoneyTone tone;
  final bool showPlus;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.caption.copyWith(color: t.inkSecondary)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Money(amount,
              style: AppText.figure.copyWith(fontSize: 16), tone: tone, showPlus: showPlus),
        ),
      ],
    );
  }
}
