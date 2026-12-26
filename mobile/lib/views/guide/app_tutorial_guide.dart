import '../../theme/app_tokens.dart';
import '../../widgets/status_pill.dart';
import '../../theme/app_text.dart';
import 'package:aureli/theme/app_colors.dart';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../providers/auth_provider.dart';

/// Interactive Educated Guide showcasing the exact workflow to perform tasks in Aureli.
/// Automatically shown to newly registered users on first launch, with a transparent "Skip Tutorial" button.
class AppTutorialGuide extends StatefulWidget {
  final bool isManualTrigger;

  const AppTutorialGuide({
    super.key,
    this.isManualTrigger = false,
  });

  /// Static helper to display the tutorial dialog anywhere in the app.
  static Future<void> show(BuildContext context, {bool isManualTrigger = false}) async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Theme.of(context).extension<AureliTokens>()?.scrim ?? Colors.black54,
      builder: (ctx) => AppTutorialGuide(isManualTrigger: isManualTrigger),
    );
  }

  @override
  State<AppTutorialGuide> createState() => _AppTutorialGuideState();
}

class _AppTutorialGuideState extends State<AppTutorialGuide> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  static const int _totalPages = 5;

  Future<void> _markTutorialCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final authProv = Provider.of<AuthProvider>(context, listen: false);
      final uid = authProv.firebaseUser?.uid ?? 'guest';
      await prefs.setBool('has_seen_tutorial_$uid', true);
    } catch (e) {
      if (kDebugMode) debugPrint("Error saving tutorial completion: $e");
    }
  }

  void _skipTutorial() {
    _markTutorialCompleted();
    Navigator.of(context, rootNavigator: true).pop();
  }

  void _nextPage() {
    if (_currentPage < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOut,
      );
    } else {
      _skipTutorial(); // Finished all steps
    }
  }

  void _prevPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogBg = context.tokens.panel;
    final cardBorder = context.tokens.hairline;
    final titleColor = context.textPrimary;
    final bodyColor = context.tokens.inkSecondary;

    return PopScope(
      canPop: false, // Force explicit action or skip
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _skipTutorial();
      },
      child: Center(
        child: Container(
          margin: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 680),
          decoration: BoxDecoration(
            color: dialogBg,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: cardBorder),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Material(
                color: Colors.transparent,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(22, 18, 22, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Top Bar: Step Indicator & Transparent "Skip Tutorial" Button
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Step badge
                          StatusPill(
                            label: "Step ${_currentPage + 1} of $_totalPages",
                            color: context.tokens.emerald,
                          ),

                          // Transparent "Skip Tutorial" Button
                          TextButton.icon(
                            onPressed: _skipTutorial,
                            style: TextButton.styleFrom(
                              foregroundColor: context.tokens.inkMuted,
                            ),
                            icon: const Icon(Icons.close_rounded, size: 14),
                            label: const Text('Skip'),
                            iconAlignment: IconAlignment.end,
                          ),
                        ],
                      ),

                      SizedBox(height: 12),

                      // Step Content (PageView)
                      Expanded(
                        child: PageView(
                          controller: _pageController,
                          onPageChanged: (index) {
                            setState(() => _currentPage = index);
                          },
                          children: [
                            _buildStep1(isDark, titleColor, bodyColor),
                            _buildStep2(isDark, titleColor, bodyColor),
                            _buildStep3(isDark, titleColor, bodyColor),
                            _buildStep4(isDark, titleColor, bodyColor),
                            _buildStep5(isDark, titleColor, bodyColor),
                          ],
                        ),
                      ),

                      SizedBox(height: 16),

                      // Bottom Navigation Bar (Previous, Dots, Next)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Previous Button
                          if (_currentPage > 0)
                            TextButton.icon(
                              onPressed: _prevPage,
                              icon: Icon(Icons.arrow_back_rounded, size: 16),
                              label: const Text('Back'),
                              style: TextButton.styleFrom(
                                foregroundColor: context.tokens.inkMuted,
                                backgroundColor: Colors.transparent,
                              ),
                            )
                          else
                            SizedBox(width: 70),

                          // Page Indicator Dots
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(
                              _totalPages,
                              (idx) => AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                margin: EdgeInsets.symmetric(horizontal: 3),
                                width: _currentPage == idx ? 22 : 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: _currentPage == idx
                                      ? context.tokens.emerald
                                      : context.tokens.hairline,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),

                          // Next / Get Started Button
                          ElevatedButton(
                            onPressed: _nextPage,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _currentPage == _totalPages - 1
                                      ? "Finish"
                                      : "Next",
                                  style: AppText.title2.copyWith(fontSize: 14),
                                ),
                                SizedBox(width: 4),
                                Icon(
                                  _currentPage == _totalPages - 1
                                      ? Icons.check_rounded
                                      : Icons.arrow_forward_rounded,
                                  size: 16,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // STEP 1: Wealth Formula (Savings Vault & Spendable Allowance)
  // ===========================================================================
  Widget _buildStep1(bool isDark, Color titleColor, Color bodyColor) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildHeroIcon(
            icon: Icons.account_balance_wallet_rounded,
            accent: context.tokens.emerald,
          ),
          SizedBox(height: 14),
          Text(
            "Your monthly overview",
            textAlign: TextAlign.center,
            style: AppText.title1.copyWith(color: titleColor),
          ),
          SizedBox(height: 6),
          Text(
            "The dashboard opens on the current month.",
            textAlign: TextAlign.center,
            style: AppText.bodySmall.copyWith(color: bodyColor),
          ),
          SizedBox(height: 16),
          _buildWorkflowItem(
            title: "Set money aside",
            description:
                "Choose a savings rate under Total saved. You can change it whenever you need to.",
            icon: Icons.lock_outline_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Available to spend",
            description:
                "This is your income after planned savings and scheduled bills. Check Total spent to see how much you’ve used.",
            icon: Icons.check_circle_outline_rounded,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // STEP 2: Quick Actions & Income Allocation
  // ===========================================================================
  Widget _buildStep2(bool isDark, Color titleColor, Color bodyColor) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildHeroIcon(
            icon: Icons.add_circle_rounded,
            accent: context.tokens.emerald,
          ),
          SizedBox(height: 14),
          Text(
            "Add a transaction",
            textAlign: TextAlign.center,
            style: AppText.title1.copyWith(color: titleColor),
          ),
          SizedBox(height: 6),
          Text(
            "Keep a record of what comes in and goes out.",
            textAlign: TextAlign.center,
            style: AppText.bodySmall.copyWith(color: bodyColor),
          ),
          SizedBox(height: 16),
          _buildWorkflowItem(
            title: "Open the entry form",
            description:
                "Tap + at the top of Transactions. From the dashboard, tap + and choose Log expense or income.",
            icon: Icons.touch_app_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Record income",
            description:
                "Choose whether to set aside a share of this payment for savings.",
            icon: Icons.tune_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Record an expense",
            description:
                "Select the category and payment method, enter the amount and review the details.",
            icon: Icons.receipt_long_rounded,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // STEP 3: Budgets & Spending Limits
  // ===========================================================================
  Widget _buildStep3(bool isDark, Color titleColor, Color bodyColor) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildHeroIcon(
            icon: Icons.pie_chart_rounded,
            accent: context.tokens.emerald,
          ),
          SizedBox(height: 14),
          Text(
            "Category budgets",
            textAlign: TextAlign.center,
            style: AppText.title1.copyWith(color: titleColor),
          ),
          SizedBox(height: 6),
          Text(
            "Set a monthly limit for each area of spending.",
            textAlign: TextAlign.center,
            style: AppText.bodySmall.copyWith(color: bodyColor),
          ),
          SizedBox(height: 16),
          _buildWorkflowItem(
            title: "See your limits",
            description:
                "Open Budgets to compare spending with each category’s limit.",
            icon: Icons.folder_open_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Change a limit",
            description:
                "Tap a category to edit its monthly limit. The amount below the bar shows what’s left or how far you’ve gone over.",
            icon: Icons.linear_scale_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Add a category",
            description:
                "Use + at the top of Budgets to create a category and pick its icon and colour.",
            icon: Icons.category_rounded,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // STEP 4: Scheduled Bills & 1-Tap Payments
  // ===========================================================================
  Widget _buildStep4(bool isDark, Color titleColor, Color bodyColor) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildHeroIcon(
            icon: Icons.event_repeat_rounded,
            accent: context.tokens.emerald,
          ),
          SizedBox(height: 14),
          Text(
            "Bills and loans",
            textAlign: TextAlign.center,
            style: AppText.title1.copyWith(color: titleColor),
          ),
          SizedBox(height: 6),
          Text(
            "Keep track of due dates and repayments.",
            textAlign: TextAlign.center,
            style: AppText.bodySmall.copyWith(color: bodyColor),
          ),
          SizedBox(height: 16),
          _buildWorkflowItem(
            title: "Schedule a payment",
            description:
                "On the dashboard, tap + and choose Schedule a payment. Set a due date and choose whether it repeats.",
            icon: Icons.calendar_month_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Mark a bill as paid",
            description:
                "Tap Pay Now to record the expense. For recurring bills, Aureli also sets the next due date.",
            icon: Icons.payment_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Track a loan",
            description:
                "Choose Loans & debts to record money you borrowed or lent, including partial repayments.",
            icon: Icons.handshake_rounded,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // STEP 5: Analytics & Dual Themes
  // ===========================================================================
  Widget _buildStep5(bool isDark, Color titleColor, Color bodyColor) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildHeroIcon(
            icon: Icons.auto_awesome_rounded,
            accent: context.tokens.emerald,
          ),
          SizedBox(height: 14),
          Text(
            "Reports and settings",
            textAlign: TextAlign.center,
            style: AppText.title1.copyWith(color: titleColor),
          ),
          SizedBox(height: 6),
          Text(
            "Check your spending and choose how Aureli looks.",
            textAlign: TextAlign.center,
            style: AppText.bodySmall.copyWith(color: bodyColor),
          ),
          SizedBox(height: 16),
          _buildWorkflowItem(
            title: "Compare months",
            description:
                "Open Analytics for trends and a breakdown of spending by category.",
            icon: Icons.insights_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Choose a theme",
            description:
                "Tap your profile on the dashboard, then App theme. Choose Dark, Light or Match device.",
            icon: Icons.brightness_6_rounded,
          ),
          SizedBox(height: 8),
          _buildWorkflowItem(
            title: "Open this tour again",
            description:
                "You’ll find App tour in your profile.",
            icon: Icons.menu_book_rounded,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // Helper Widgets
  // ===========================================================================
  Widget _buildHeroIcon({
    required IconData icon,
    required Color accent,
  }) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: context.tokens.soft(accent, brightness: Theme.of(context).brightness),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Icon(icon, color: accent, size: 30),
    );
  }

  Widget _buildWorkflowItem({
    required String title,
    required String description,
    required IconData icon,
  }) {
    final titleColor = context.textPrimary;
    final bodyColor = context.tokens.inkSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.tokens.inkSecondary, size: 20),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.title2.copyWith(fontSize: 14, color: titleColor),
                ),
                SizedBox(height: 3),
                Text(
                  description,
                  style: AppText.label.copyWith(height: 1.35, color: bodyColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
