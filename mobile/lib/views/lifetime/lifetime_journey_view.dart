import '../../theme/app_text.dart';
import 'package:aureli/theme/app_colors.dart';
import '../../widgets/money_text.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/lifetime_provider.dart';
import '../../widgets/glass_card.dart';

class LifetimeJourneyView extends StatefulWidget {
  const LifetimeJourneyView({super.key});

  @override
  State<LifetimeJourneyView> createState() => _LifetimeJourneyViewState();
}

class _LifetimeJourneyViewState extends State<LifetimeJourneyView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<LifetimeProvider>(context, listen: false).fetchLifetimeData();
    });
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Consumer<LifetimeProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading && provider.stats == null) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.errorMessage != null && provider.stats == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    provider.errorMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.red),
                  ),
                  SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () =>
                        provider.fetchLifetimeData(year: provider.selectedYear),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          final stats = provider.stats;
          if (stats == null) {
            return const Center(child: Text("No data available"));
          }

          return SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Lifetime', style: AppText.title1.copyWith(fontSize: 22, color: context.textPrimary)),
                        const SizedBox(height: 24),
                        GlassCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildHeroStat('Total saved', stats.totalSaved, context.tokens.emerald, large: true),
                              const SizedBox(height: 20),
                              const Divider(),
                              const SizedBox(height: 18),
                              Row(children: [
                                Expanded(child: _buildHeroStat('Total earned', stats.totalEarned, context.textPrimary)),
                                const SizedBox(width: 14),
                                Expanded(child: _buildHeroStat('Total spent', stats.totalSpent, context.textPrimary)),
                              ]),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text('Milestones', style: AppText.title2.copyWith(fontSize: 17, color: context.textPrimary)),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final item = provider.achievements[index];
                      final earned = item.isUnlocked;
                      return Column(
                        children: [
                          if (index > 0) const Divider(),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(earned ? Icons.check_circle_rounded : Icons.lock_outline_rounded,
                                    semanticLabel: earned ? 'Unlocked' : 'Locked',
                                    size: 21, color: earned ? context.tokens.emerald : context.textMuted),
                                const SizedBox(width: 14),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.title, style: AppText.title2.copyWith(
                                        fontSize: 15, color: earned ? context.textPrimary : context.textSecondary)),
                                    const SizedBox(height: 4),
                                    Text(item.description, style: AppText.bodySmall.copyWith(color: context.textMuted)),
                                  ],
                                )),
                              ],
                            ),
                          ),
                        ],
                      );
                    }, childCount: provider.achievements.length),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: 40),
                )
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeroStat(String label, double amount, Color color, {bool large = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.bodySmall.copyWith(color: context.textSecondary)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Money(amount, style: large ? AppText.hero : AppText.figure, color: color),
        ),
      ],
    );
  }
}
