import '../../widgets/month_heading.dart';
import '../../widgets/meter_bar.dart';
import '../../theme/app_text.dart';
import 'package:aureli/theme/app_colors.dart';
import '../../widgets/money_text.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../providers/budget_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../models/category_model.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/svg_icons.dart';
import '../../providers/auth_provider.dart';

class BudgetsView extends StatefulWidget {
  const BudgetsView({super.key});

  static void showCategoryFormDialog(BuildContext context,
      {CategoryModel? category}) {
    _BudgetsViewState.showCategoryFormDialog(context, category: category);
  }

  @override
  State<BudgetsView> createState() => _BudgetsViewState();
}

class _BudgetsViewState extends State<BudgetsView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<BudgetProvider>(context, listen: false).fetchSummary();
      Provider.of<TransactionProvider>(context, listen: false)
          .fetchCategories();
    });
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'EXCEEDED_100':
      case 'LIMIT_EXCEEDED':
        return context.tokens.coral; // Coral / Red
      case 'NEARING_90':
        return context.tokens.amber; // Amber / Warning
      case 'NORMAL':
      default:
        return context.tokens.emerald; // Emerald / Success
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'EXCEEDED_100':
      case 'LIMIT_EXCEEDED':
        return 'Limit exceeded';
      case 'NEARING_90':
        return 'Nearing limit';
      case 'NORMAL':
      default:
        return 'On track';
    }
  }

  bool _canGoToPreviousMonth() {
    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final registrationDate = authProvider.userModel?.createdAt;
    if (registrationDate == null) return true;

    int prevMonth = budgetProvider.selectedMonth - 1;
    int prevYear = budgetProvider.selectedYear;
    if (prevMonth < 1) {
      prevMonth = 12;
      prevYear--;
    }

    if (prevYear < registrationDate.year) return false;
    if (prevYear == registrationDate.year &&
        prevMonth < registrationDate.month) {
      return false;
    }
    return true;
  }

  void _changeMonth(int delta) {
    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);
    int newMonth = budgetProvider.selectedMonth + delta;
    int newYear = budgetProvider.selectedYear;

    if (newMonth > 12) {
      newMonth = 1;
      newYear++;
    } else if (newMonth < 1) {
      newMonth = 12;
      newYear--;
    }

    budgetProvider.changeMonth(newYear, newMonth);
  }

  IconData _getCategoryIcon(String name) {
    name = name.toLowerCase();
    if (name.contains('food') ||
        name.contains('eat') ||
        name.contains('grocer')) {
      return Icons.restaurant_rounded;
    }
    if (name.contains('rent') ||
        name.contains('home') ||
        name.contains('house')) {
      return Icons.home_work_rounded;
    }
    if (name.contains('utility') ||
        name.contains('bill') ||
        name.contains('water') ||
        name.contains('power')) {
      return Icons.lightbulb_outline_rounded;
    }
    if (name.contains('travel') ||
        name.contains('transport') ||
        name.contains('car') ||
        name.contains('fuel')) {
      return Icons.directions_car_filled_rounded;
    }
    if (name.contains('entertain') ||
        name.contains('movie') ||
        name.contains('fun') ||
        name.contains('game')) {
      return Icons.sports_esports_rounded;
    }
    if (name.contains('salary') ||
        name.contains('work') ||
        name.contains('pay') ||
        name.contains('income')) {
      return Icons.payments_rounded;
    }
    if (name.contains('edu') ||
        name.contains('school') ||
        name.contains('study') ||
        name.contains('book') ||
        name.contains('class')) {
      return Icons.school_rounded;
    }
    if (name.contains('medic') ||
        name.contains('health') ||
        name.contains('pharma') ||
        name.contains('doctor') ||
        name.contains('hospital') ||
        name.contains('pill')) {
      return Icons.medical_services_rounded;
    }
    return Icons.category_rounded;
  }

  static void showCategoryFormDialog(BuildContext context,
      {CategoryModel? category}) {
    final nameController = TextEditingController(text: category?.name ?? "");
    TransactionType type = category?.type ?? TransactionType.EXPENSE;
    final limitController = TextEditingController();
    Color selectedColor = category?.color ?? CategoryModel.defaultPalette[0];
    String selectedIconKey =
        AppSvgIcons.resolveIconKey(category?.iconKey, category?.name ?? "");
    bool isSaving = false;

    // Prefill limit if category has one in the current month summary
    final budgetProvider = Provider.of<BudgetProvider>(context, listen: false);
    double existingCategoryLimit = 0.0;
    if (category != null) {
      final matches = budgetProvider.summary?.categoryBudgets
              .where((b) => b.categoryId == category.id) ??
          [];
      final summaryItem = matches.isNotEmpty ? matches.first : null;
      if (summaryItem != null && summaryItem.amountLimit != null) {
        existingCategoryLimit = summaryItem.amountLimit!;
        limitController.text = existingCategoryLimit.toStringAsFixed(0);
      }
    }

    final summary = budgetProvider.summary;
    final bool hasIncome = summary != null && summary.totalIncome > 0;
    final double availableMargin = hasIncome
        ? (summary.unallocatedAllowance + existingCategoryLimit)
        : 0.0;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final dialogBg = context.cardLightBg;
            final textPrimary = context.textPrimary;

            return AlertDialog(
              backgroundColor: dialogBg,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              title: Text(
                category == null ? "Create Category" : "Edit Category",
                style: TextStyle(
                    color: textPrimary,
                    fontFamily: 'Manrope',
                    fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: nameController,
                      autofocus: category == null,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        labelText: "Category Name",
                        labelStyle: TextStyle(
                            color: context.tokens.inkMuted),
                        enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: context.divider)),
                        focusedBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: context.tokens.emerald)),
                      ),
                      onChanged: (val) {
                        if (category == null) {
                          setDialogState(() {
                            selectedIconKey =
                                AppSvgIcons.resolveIconKey(null, val);
                          });
                        }
                      },
                    ),
                    SizedBox(height: 16),
                    Text("Type",
                        style: TextStyle(
                            color: context.tokens.inkMuted,
                            fontSize: 12)),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: Center(child: Text("Expense")),
                            selected: type == TransactionType.EXPENSE,
                            onSelected: category != null
                                ? null
                                : (selected) {
                                    setDialogState(
                                        () => type = TransactionType.EXPENSE);
                                  },
                            selectedColor: const Color(0xFF0B3B5A),
                            backgroundColor: context.tokens.inputFill,
                            labelStyle: TextStyle(
                                color: type == TransactionType.EXPENSE
                                    ? Colors.white
                                    : (context.tokens.inkMuted)),
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: ChoiceChip(
                            label: Center(child: Text("Income")),
                            selected: type == TransactionType.INCOME,
                            onSelected: category != null
                                ? null
                                : (selected) {
                                    setDialogState(
                                        () => type = TransactionType.INCOME);
                                  },
                            selectedColor: context.tokens.emerald,
                            backgroundColor: context.tokens.inputFill,
                            labelStyle: TextStyle(
                                color: type == TransactionType.INCOME
                                    ? Colors.white
                                    : (context.tokens.inkMuted)),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 16),
                    Text("Category Color",
                        style: TextStyle(
                            color: context.tokens.inkMuted,
                            fontSize: 12)),
                    SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: CategoryModel.defaultPalette.map((color) {
                        final isSelected = selectedColor.value == color.value;
                        return GestureDetector(
                          onTap: () =>
                              setDialogState(() => selectedColor = color),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? Colors.white
                                    : Colors.transparent,
                                width: 2.5,
                              ),
                            ),
                            child: isSelected
                                ? Icon(Icons.check_rounded,
                                    color: context.textPrimary, size: 16)
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                    SizedBox(height: 16),
                    Text("Category Icon",
                        style: TextStyle(
                            color: context.tokens.inkMuted,
                            fontSize: 12)),
                    SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          AppSvgIcons.availableCategoryIconKeys.map((iconKey) {
                        final isSelected = selectedIconKey == iconKey;
                        return GestureDetector(
                          onTap: () =>
                              setDialogState(() => selectedIconKey = iconKey),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? selectedColor.withValues(alpha: 0.3)
                                  : (context.tokens.inputFill),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isSelected
                                    ? selectedColor
                                    : (context.tokens.hairline),
                                width: 1.5,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: AppSvgIcons.getCategorySvg(iconKey, "",
                                size: 18,
                                color: isSelected
                                    ? selectedColor
                                    : (context.textSecondary)),
                          ),
                        );
                      }).toList(),
                    ),
                    if (type == TransactionType.EXPENSE) ...[
                      SizedBox(height: 16),
                      TextField(
                        controller: limitController,
                        keyboardType: TextInputType.number,
                        style: TextStyle(color: context.textPrimary),
                        decoration: InputDecoration(
                          labelText: "Monthly Budget Limit (LKR)",
                          labelStyle: TextStyle(
                              color:
                                  context.tokens.inkMuted),
                          enabledBorder: UnderlineInputBorder(
                              borderSide: BorderSide(color: context.divider)),
                          focusedBorder: UnderlineInputBorder(
                              borderSide: BorderSide(color: context.tokens.emerald)),
                        ),
                      ),
                      if (hasIncome) ...[
                        SizedBox(height: 8),
                        Container(
                          padding:
                              EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color:
                                context.tokens.emerald.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: context.tokens.emerald
                                    .withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.account_balance_wallet_outlined,
                                  size: 16, color: context.tokens.emerald),
                              SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  "Available Unallocated Margin: LKR ${formatAmount(availableMargin)}",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: context.tokens.emerald,
                                    fontFamily: 'Manrope',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text("Cancel",
                      style: TextStyle(
                          color: context.tokens.inkMuted)),
                ),
                isSaving
                    ? Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16.0),
                        child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                color: context.tokens.emerald, strokeWidth: 2)),
                      )
                    : ElevatedButton(
                        onPressed: () async {
                          final name = nameController.text.trim();
                          if (name.isEmpty) return;

                          final limit =
                              double.tryParse(limitController.text) ?? 0.0;
                          if (type == TransactionType.EXPENSE &&
                              limit > 0 &&
                              hasIncome &&
                              limit > availableMargin) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  "Limit of LKR ${formatAmount(limit)} exceeds available unallocated allowance of LKR ${formatAmount(availableMargin)}",
                                ),
                                backgroundColor: context.tokens.coral,
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          final transProvider =
                              Provider.of<TransactionProvider>(context,
                                  listen: false);
                          final budgetProv = Provider.of<BudgetProvider>(
                              context,
                              listen: false);

                          final colorHex =
                              '#${selectedColor.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
                          bool success;
                          int? categoryId = category?.id;
                          if (category == null) {
                            success = await transProvider.createCategory(
                              name,
                              type,
                              colorKey: colorHex,
                              iconKey: selectedIconKey,
                            );
                            if (success &&
                                transProvider.categories.isNotEmpty) {
                              final matches = transProvider.categories.where(
                                  (c) =>
                                      c.name.toLowerCase() ==
                                      name.toLowerCase());
                              categoryId = matches.isNotEmpty
                                  ? matches.last.id
                                  : transProvider.categories.last.id;
                            }
                          } else {
                            success = await transProvider.updateCategory(
                              category.id,
                              name,
                              type,
                              colorKey: colorHex,
                              iconKey: selectedIconKey,
                            );
                          }

                          if (!success) {
                            // Keep the dialog open so the user's input isn't lost, and say why.
                            if (context.mounted) {
                              setDialogState(() => isSaving = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(transProvider.actionErrorMessage ??
                                      "Could not save the category"),
                                  backgroundColor: context.tokens.coral,
                                ),
                              );
                            }
                            return;
                          }

                          bool budgetSuccess = true;
                          if (success &&
                              type == TransactionType.EXPENSE &&
                              categoryId != null) {
                            if (limit > 0) {
                              final res = await budgetProv.setCategoryBudget(
                                categoryId: categoryId,
                                month: DateTime(budgetProv.selectedYear,
                                    budgetProv.selectedMonth, 1),
                                limit: limit,
                              );
                              if (res == null &&
                                  budgetProv.errorMessage != null) {
                                budgetSuccess = false;
                              }
                            }
                          }

                          if (context.mounted) {
                            setDialogState(() => isSaving = false);
                            Navigator.pop(context);
                            if (!budgetSuccess &&
                                budgetProv.errorMessage != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(budgetProv.errorMessage!),
                                  backgroundColor: context.tokens.coral,
                                ),
                              );
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(category == null
                                      ? "Category '$name' created!"
                                      : "Category updated!"),
                                  backgroundColor: context.tokens.brand,
                                ),
                              );
                            }
                            budgetProv.fetchSummary();
                          }
                        },
                        style: ElevatedButton.styleFrom(
                            backgroundColor: context.tokens.brand),
                        child: Text(category == null ? "Create" : "Save",
                            style: TextStyle(color: context.textPrimary)),
                      ),
              ],
            );
          },
        );
      },
    );
  }

  void _confirmDeleteCategory(BuildContext context, CategoryModel category) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: context.cardLightBg,
          title: Text("Delete Category",
              style: TextStyle(
                  color: context.textPrimary,
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.bold)),
          content: Text(
            "Are you sure you want to delete '${category.name}'? This will archive the category.",
            style: TextStyle(color: context.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text("Cancel"),
            ),
            TextButton(
              onPressed: () async {
                final nav = Navigator.of(context);
                final messenger = ScaffoldMessenger.of(context);
                nav.pop();
                try {
                  final provider =
                      Provider.of<TransactionProvider>(context, listen: false);
                  final budgets =
                      Provider.of<BudgetProvider>(context, listen: false);
                  final success = await provider.deleteCategory(category.id);
                  if (success) {
                    await budgets.fetchSummary();
                    messenger.showSnackBar(
                      SnackBar(
                          content:
                              Text("Category '${category.name}' archived")),
                    );
                  } else {
                    messenger.showSnackBar(
                      SnackBar(
                          content: Text(provider.actionErrorMessage ??
                              "Failed to delete category"),
                          backgroundColor: Colors.red),
                    );
                  }
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(
                        content: Text("Error: $e"),
                        backgroundColor: Colors.red),
                  );
                }
              },
              child: Text("Delete", style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  Widget _budgetLine(String label, double amount) => Row(
    children: [
      Expanded(child: Text(label, style: AppText.bodySmall.copyWith(color: context.textSecondary))),
      const SizedBox(width: 10),
      Flexible(child: FittedBox(fit: BoxFit.scaleDown,
          child: Money(amount, style: AppText.figure.copyWith(fontSize: 14)))),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final transactionProvider = Provider.of<TransactionProvider>(context);
    final budgetProvider = Provider.of<BudgetProvider>(context);
    final summary = budgetProvider.summary;

    final activeCategories =
        transactionProvider.categories.where((c) => !c.isArchived).toList();
    final archivedCategories =
        transactionProvider.categories.where((c) => c.isArchived).toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Budgets'),
        actions: [
          AddAction(
            tooltip: 'Add category',
            onPressed: () => showCategoryFormDialog(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            budgetProvider.fetchSummary(force: true),
            transactionProvider.fetchCategories(force: true),
          ]);
        },
        color: context.tokens.emerald,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MonthHeading(
                label: DateFormat('MMMM yyyy').format(DateTime(
                  budgetProvider.selectedYear, budgetProvider.selectedMonth,
                )),
                previous: _canGoToPreviousMonth() ? () => _changeMonth(-1) : null,
                next: () => _changeMonth(1),
              ),
              const SizedBox(height: 8),
              if (budgetProvider.isLoading)
                const LinearProgressIndicator(minHeight: 2),
              if (summary == null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    budgetProvider.isLoading || budgetProvider.errorMessage == null
                        ? 'Loading this month’s summary…'
                        : budgetProvider.errorMessage!,
                    textAlign: TextAlign.center,
                  ),
                )
              else
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Monthly allowance', style: AppText.body.copyWith(color: context.textSecondary)),
                      const SizedBox(height: 6),
                      FittedBox(fit: BoxFit.scaleDown, child: Money(summary.spendableAllowance,
                          style: AppText.hero.copyWith(fontSize: 30))),
                      const SizedBox(height: 4),
                      Text('After LKR ${formatAmount(summary.monthlyReservedSavings)} in savings',
                          style: AppText.bodySmall.copyWith(color: context.textSecondary)),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 14),
                      _budgetLine('Scheduled payments', summary.scheduledPaymentsTotal),
                      const SizedBox(height: 10),
                      _budgetLine('Category budgets', summary.totalAllocatedCategoryBudgets),
                      const SizedBox(height: 10),
                      _budgetLine('Unallocated', summary.unallocatedAllowance),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              Text('Categories', style: AppText.title2.copyWith(fontSize: 17, color: context.textPrimary)),
              const SizedBox(height: 4),
              activeCategories.isEmpty
                  ? GlassCard(
                      padding: EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          "No active categories yet.",
                          style: TextStyle(
                              color: context.tokens.inkMuted),
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: activeCategories.length,
                      itemBuilder: (context, index) {
                        final cat = activeCategories[index];

                        // Find spending summary for this category
                        final matches = summary?.categoryBudgets
                                .where((b) => b.categoryId == cat.id) ??
                            [];
                        final summaryItem =
                            matches.isNotEmpty ? matches.first : null;

                        final double spent = summaryItem?.totalSpent ?? 0.0;
                        final double? limit = summaryItem?.amountLimit;
                        final int count = summaryItem?.transactionCount ?? 0;
                        final String status = summaryItem?.status ?? 'NORMAL';
                        final color = _getStatusColor(status);
                        final isOver = limit != null && spent > limit;
                        final progress = limit != null && limit > 0
                            ? (spent / limit).clamp(0.0, 1.0)
                            : 0.0;

                        return InkWell(
                          onTap: () => showCategoryFormDialog(context, category: cat),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: context.divider)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: AppSvgIcons.getCategorySvg(
                                    cat.iconKey, cat.name, color: cat.color, size: 20),
                                ),
                                const SizedBox(width: 14),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        Text(cat.name, style: AppText.title2.copyWith(
                                          fontSize: 15, color: context.textPrimary)),
                                        if (limit != null)
                                          Text(spent == limit ? 'At limit' : _getStatusText(status),
                                            style: AppText.label.copyWith(color: color)),
                                      ],
                                    ),
                                    if (summary != null) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        limit != null
                                            ? 'LKR ${formatAmount(spent)} of ${formatAmount(limit)}'
                                            : count == 0 ? 'No activity' :
                                                'LKR ${formatAmount(spent)} · $count ${count == 1 ? 'entry' : 'entries'}',
                                        style: AppText.tabular(AppText.bodySmall).copyWith(color: context.textSecondary),
                                      ),
                                    ],
                                    if (limit != null) ...[
                                      const SizedBox(height: 9),
                                      MeterBar(ratio: progress.toDouble(), height: 4, color: color),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        spacing: 6,
                                        children: [
                                          Text(
                                            isOver ? 'LKR ${formatAmount(spent - limit)} over'
                                                : 'LKR ${formatAmount(limit - spent)} left',
                                            style: AppText.caption.copyWith(color: isOver ? context.tokens.coral : context.textMuted),
                                          ),
                                          if (limit > 0)
                                            Text('${(spent / limit * 100).round()}%',
                                                style: AppText.label.copyWith(color: color)),
                                        ],
                                      ),
                                    ],
                                  ],
                                )),
                                PopupMenuButton<String>(
                                  tooltip: 'Manage ${cat.name}',
                                  icon: Icon(Icons.more_horiz, color: context.iconSecondary, size: 21),
                                  onSelected: (value) {
                                    if (value == 'edit') {
                                      showCategoryFormDialog(context, category: cat);
                                    } else {
                                      _confirmDeleteCategory(context, cat);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(value: 'edit', child: Text('Edit category')),
                                    PopupMenuItem(value: 'delete', child: Text('Delete category',
                                        style: TextStyle(color: context.tokens.coral))),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
              SizedBox(height: 24),

              // 3. Archived Section
              if (archivedCategories.isNotEmpty) ...[
                Row(
                  children: [
                    Text(
                      "Archived",
                      style: TextStyle(
                          fontFamily: 'Manrope',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: (context.textSecondary)),
                    ),
                    SizedBox(width: 6),
                    AppSvgIcons.trash(size: 15, color: (context.textSecondary)),
                  ],
                ),
                SizedBox(height: 12),
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: archivedCategories.length,
                  itemBuilder: (context, index) {
                    final cat = archivedCategories[index];
                    return Container(
                      margin: EdgeInsets.only(bottom: 12),
                      child: GlassCard(
                        padding:
                            EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: context.tokens.inputFill,
                              child: Icon(
                                _getCategoryIcon(cat.name),
                                color: context.textLight,
                                size: 16,
                              ),
                            ),
                            SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                cat.name,
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: context.textLight,
                                    fontSize: 14,
                                    fontFamily: 'Manrope'),
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.restore_from_trash_rounded,
                                  color: context.tokens.emerald, size: 20),
                              onPressed: () async {
                                final transProvider =
                                    Provider.of<TransactionProvider>(context,
                                        listen: false);
                                final success = await transProvider
                                    .updateCategory(cat.id, cat.name, cat.type);
                                if (success && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(
                                            "Category '${cat.name}' restored!"),
                                        backgroundColor:
                                            context.tokens.emerald),
                                  );
                                  budgetProvider.fetchSummary();
                                } else if (!success && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(
                                            transProvider.actionErrorMessage ??
                                                "Could not restore the category"),
                                        backgroundColor:
                                            context.tokens.coral),
                                  );
                                }
                              },
                              tooltip: "Restore Category",
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
              SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }
}
