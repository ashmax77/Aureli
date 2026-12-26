import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../theme/app_tokens.dart';
import 'glass_card.dart';
import 'meter_bar.dart';
import 'money_text.dart';

/// A heading with room for an optional action or status.
class CardHeader extends StatelessWidget {
  const CardHeader({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final Color color;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    // A Wrap: when the screen is narrow (or the text large) the trailing widget drops
    // below the title rather than squeezing it.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpace.sm,
      runSpacing: 0,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: t.soft(color, brightness: Theme.of(context).brightness),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(width: AppSpace.md),
            Flexible(
              child: Text(
                title,
                style: AppText.title2.copyWith(color: t.ink),
              ),
            ),
          ],
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Labels and amounts can break onto separate lines on a narrow phone.
class _BalanceLine extends StatelessWidget {
  const _BalanceLine(this.label, this.amount, {this.tone = MoneyTone.neutral});

  final String label;
  final double amount;
  final MoneyTone tone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 2,
        children: [
          Text(label, style: AppText.bodySmall.copyWith(color: context.tokens.inkSecondary)),
          Money(amount, tone: tone, style: AppText.figure.copyWith(fontSize: 15)),
        ],
      ),
    );
  }
}

class SavingsVaultCard extends StatelessWidget {
  const SavingsVaultCard({
    super.key,
    required this.saved,
    required this.reservedThisMonth,
    required this.ratePercent,
    required this.unallocated,
    required this.goalName,
    required this.goalAmount,
    required this.onEditRate,
    required this.onEditGoal,
  });

  final double saved;
  final double reservedThisMonth;
  final double ratePercent;
  final double unallocated;
  final String goalName;
  final double goalAmount;
  final VoidCallback onEditRate;
  final VoidCallback onEditGoal;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasGoal = goalName.isNotEmpty && goalAmount > 0;
    final rate = ratePercent.toStringAsFixed(ratePercent % 1 == 0 ? 0 : 1);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text('Total saved', style: AppText.title2.copyWith(color: t.ink)),
              TextButton(
                onPressed: onEditRate,
                child: Text('$rate% savings rate'),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Money(saved, style: AppText.hero.copyWith(fontSize: 26)),
          ),
          const SizedBox(height: 12),
          _BalanceLine('Saved this month', reservedThisMonth),
          _BalanceLine('Unallocated', unallocated),
          const SizedBox(height: 10),
          const Divider(),
          if (hasGoal) ...[
            const SizedBox(height: 8),
            _BalanceLine(goalName, goalAmount),
            const SizedBox(height: 6),
            MeterBar(ratio: saved / goalAmount, color: t.emerald),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onEditGoal,
              icon: Icon(hasGoal ? Icons.edit_outlined : Icons.add, size: 18),
              label: Text(hasGoal
                  ? 'Edit goal (${(saved / goalAmount * 100).clamp(0, 100).round()}% saved)'
                  : 'Set a savings goal'),
            ),
          ),
        ],
      ),
    );
  }
}

class DebtPositionCard extends StatelessWidget {
  const DebtPositionCard({
    super.key,
    required this.netPosition,
    required this.totalLent,
    required this.totalBorrowed,
    required this.onTap,
  });

  final double netPosition;
  final double totalLent;
  final double totalBorrowed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: GlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Loans & debts', style: AppText.title2.copyWith(color: t.ink))),
                  Icon(Icons.chevron_right_rounded, color: t.inkSecondary),
                ],
              ),
              const SizedBox(height: 10),
              _BalanceLine('Lent', totalLent),
              _BalanceLine('Borrowed', totalBorrowed),
              const Divider(height: 20),
              _BalanceLine('Net position', netPosition, tone: MoneyTone.bySign),
            ],
          ),
        ),
      ),
    );
  }
}

class MethodAllowanceCard extends StatelessWidget {
  const MethodAllowanceCard({
    super.key,
    required this.cashAllowance,
    required this.cashSpent,
    required this.bankAllowance,
    required this.bankSpent,
  });

  final double cashAllowance;
  final double cashSpent;
  final double bankAllowance;
  final double bankSpent;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Payment methods', style: AppText.title2.copyWith(color: t.ink)),
          for (final (name, allowance, spent) in [
            ('Cash', cashAllowance, cashSpent),
            ('Bank transfer', bankAllowance, bankSpent),
          ]) ...[
            if (name != 'Cash') const Divider(height: 20) else const SizedBox(height: 12),
            _BalanceLine('$name left', (allowance - spent).clamp(0.0, double.infinity).toDouble()),
            Text(
              'Spent ${formatAmount(spent)} of ${formatAmount(allowance)}',
              style: AppText.caption.copyWith(color: spent > allowance ? t.coral : t.inkSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
