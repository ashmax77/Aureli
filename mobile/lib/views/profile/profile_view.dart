import '../../widgets/status_pill.dart' show InlineNotice;
import 'package:aureli/theme/app_colors.dart';
import 'package:aureli/theme/app_text.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/transaction_provider.dart';
import '../../services/offline_queue_service.dart';
import '../../providers/notification_provider.dart';
import '../../providers/security_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/glass_card.dart';
import '../notifications/notification_views.dart';
import '../guide/app_tutorial_guide.dart';

/// Reusable user profile avatar icon for AppBars.
/// Tapping it directs the user to the Profile page.
class UserProfileAvatarIcon extends StatelessWidget {
  const UserProfileAvatarIcon({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final notifProvider = Provider.of<NotificationProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = authProvider.firebaseUser;
    final photoUrl = user?.photoURL;
    final name = _getUserDisplayName(authProvider);
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'U';

    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: IconButton(
        tooltip: 'Profile',
        padding: const EdgeInsets.all(6),
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProfileView()),
          );
        },
        icon: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: context.tokens.hairline,
                    width: 1.5),
              ),
              child: CircleAvatar(
                radius: 17,
                backgroundColor: context.tokens.inputFill,
                backgroundImage: (photoUrl != null && photoUrl.isNotEmpty)
                    ? NetworkImage(photoUrl)
                    : null,
                child: (photoUrl == null || photoUrl.isEmpty)
                    ? Text(
                        initial,
                        style: AppText.title2.copyWith(fontSize: 14, color: context.tokens.emerald),
                      )
                    : null,
              ),
            ),
            if (notifProvider.unreadCount > 0)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: context.tokens.coral,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark
                          ? context.tokens.panel
                          : context.tokens.inputFill,
                      width: 1.5,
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

String _getUserDisplayName(AuthProvider auth) {
  final user = auth.firebaseUser;
  if (user?.displayName != null && user!.displayName!.trim().isNotEmpty) {
    return user.displayName!;
  }
  final email = auth.userModel?.email ?? user?.email ?? '';
  if (email.isNotEmpty) {
    final prefix = email.split('@').first;
    final parts = prefix.split(RegExp(r'[._]'));
    return parts
        .map(
            (p) => p.isNotEmpty ? '${p[0].toUpperCase()}${p.substring(1)}' : '')
        .join(' ');
  }
  return "Aureli User";
}

/// Profile screen matching the design mockup.
class ProfileView extends StatefulWidget {
  const ProfileView({super.key});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<NotificationProvider>(context, listen: false)
          .fetchUnreadCount();
    });
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final notifProvider = Provider.of<NotificationProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = authProvider.firebaseUser;
    final photoUrl = user?.photoURL;
    final displayName = _getUserDisplayName(authProvider);
    final email =
        authProvider.userModel?.email ?? user?.email ?? 'user@example.com';
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';

    final primaryTextColor = context.textPrimary;
    final secondaryTextColor =
        context.tokens.inkMuted;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text("Profile"),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.iconSecondary),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
        child: Column(
          children: [
            SizedBox(height: 10),

            Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: context.tokens.inputFill,
                  backgroundImage: (photoUrl != null && photoUrl.isNotEmpty)
                      ? NetworkImage(photoUrl) : null,
                  child: (photoUrl == null || photoUrl.isEmpty)
                      ? Text(initial, style: AppText.title1.copyWith(color: context.tokens.emerald))
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName, style: AppText.title1.copyWith(color: primaryTextColor)),
                    const SizedBox(height: 4),
                    Text(email, style: AppText.bodySmall.copyWith(color: secondaryTextColor)),
                  ],
                )),
              ],
            ),
            SizedBox(height: 32),

            // 2. ACCOUNT & SECURITY Section
            _buildSectionHeader("Account & security", isDark),
            SizedBox(height: 8),
            GlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _buildMenuItem(
                    context: context,
                    icon: Icons.account_balance_rounded,
                    title: "Linked accounts",
                    onTap: () {
                      _showComingSoonDialog(context, "Linked accounts",
                          "Multi-bank synchronization and account linking is coming in an upcoming release.");
                    },
                  ),
                  Divider(
                      color: context.tokens.hairline,
                      height: 1),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.security_rounded,
                    title: "Security & privacy",
                    onTap: () {
                      _showSecurityDialog(context);
                    },
                  ),
                ],
              ),
            ),
            SizedBox(height: 22),

            // 3. PREFERENCES Section
            _buildSectionHeader("Preferences", isDark),
            SizedBox(height: 8),
            GlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _buildMenuItem(
                    context: context,
                    icon: Icons.payments_rounded,
                    title: "Base currency",
                    trailingText: "LKR",
                    onTap: () {
                      _showCurrencyDialog(context);
                    },
                  ),
                  Divider(
                      color: context.tokens.hairline,
                      height: 1),
                  _buildMenuItem(
                    context: context,
                    icon: _themeIcon(
                        themeProvider.themeMode, Theme.of(context).brightness),
                    title: "App theme",
                    trailingText: _themeLabel(themeProvider.themeMode),
                    onTap: () {
                      _showThemeSelectionDialog(context, themeProvider);
                    },
                  ),
                  Divider(
                      color: context.tokens.hairline,
                      height: 1),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.notifications_rounded,
                    title: "Notifications",
                    badgeCount: notifProvider.unreadCount,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const NotificationHistoryScreen()),
                      ).then((_) {
                        if (context.mounted) {
                          Provider.of<NotificationProvider>(context,
                                  listen: false)
                              .fetchUnreadCount();
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
            SizedBox(height: 22),

            // 4. SUPPORT Section
            _buildSectionHeader("Support", isDark),
            SizedBox(height: 8),
            GlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _buildMenuItem(
                    context: context,
                    icon: Icons.school_rounded,
                    title: "App tour",
                    onTap: () {
                      AppTutorialGuide.show(context, isManualTrigger: true);
                    },
                  ),
                  Divider(
                      color: context.tokens.hairline,
                      height: 1),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.help_outline_rounded,
                    title: "Help & support",
                    onTap: () {
                      _showHelpDialog(context);
                    },
                  ),
                  Divider(
                      color: context.tokens.hairline,
                      height: 1),
                  _buildMenuItem(
                    context: context,
                    icon: Icons.info_outline_rounded,
                    title: "About Aureli",
                    onTap: () {
                      _showAboutDialog(context);
                    },
                  ),
                ],
              ),
            ),
            SizedBox(height: 32),

            // 5. Log Out Button
            InkWell(
              onTap: () => _confirmLogout(context, authProvider),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: context.tokens.coral.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: context.tokens.coral.withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.logout_rounded,
                        color: context.tokens.coral, size: 20),
                    SizedBox(width: 8),
                    Text(
                      "Log out",
                      style: AppText.body.copyWith(fontSize: 15, fontWeight: FontWeight.bold, color: context.tokens.coral),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        style: AppText.label.copyWith(fontWeight: FontWeight.bold, color: context.tokens.inkMuted),
      ),
    );
  }

  Widget _buildMenuItem({
    required BuildContext context,
    required IconData icon,
    required String title,
    String? trailingText,
    int? badgeCount,
    required VoidCallback onTap,
  }) {
    final itemTextColor = context.textPrimary;
    final itemSubColor =
        context.tokens.inkMuted;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
        child: Row(
          children: [
            Icon(icon, color: context.iconSecondary, size: 21),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: AppText.body.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: itemTextColor),
              ),
            ),
            if (trailingText != null) ...[
              Text(
                trailingText,
                style: AppText.title2.copyWith(fontSize: 13, color: itemSubColor),
              ),
              SizedBox(width: 6),
            ],
            if (badgeCount != null && badgeCount > 0) ...[
              Container(
                padding: EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: context.tokens.coral,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  "$badgeCount",
                  style: AppText.caption.copyWith(fontWeight: FontWeight.bold, color: context.isDark ? context.tokens.canvas : Colors.white),
                ),
              ),
              SizedBox(width: 6),
            ],
            Icon(Icons.chevron_right_rounded,
                color: context.tokens.inkMuted,
                size: 20),
          ],
        ),
      ),
    );
  }

  static String _themeLabel(ThemeMode mode) => switch (mode) {
        ThemeMode.system => 'Match device',
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
      };

  static IconData _themeIcon(ThemeMode mode, Brightness current) =>
      switch (mode) {
        ThemeMode.light => Icons.light_mode_rounded,
        ThemeMode.dark => Icons.dark_mode_rounded,
        ThemeMode.system => current == Brightness.dark
            ? Icons.dark_mode_rounded
            : Icons.light_mode_rounded,
      };

  void _showThemeSelectionDialog(
      BuildContext context, ThemeProvider themeProvider) {
    const options = [
      (ThemeMode.dark, 'Dark'),
      (ThemeMode.light, 'Light'),
      (ThemeMode.system, 'Match device'),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Container(
                height: 4, width: 34,
                decoration: BoxDecoration(color: ctx.divider, borderRadius: BorderRadius.circular(2)),
              )),
              const SizedBox(height: 20),
              Text('App theme', style: AppText.title1.copyWith(color: ctx.textPrimary)),
              const SizedBox(height: 10),
              for (final (mode, title) in options)
                ListTile(
                  key: ValueKey('theme-option-${mode.name}'),
                  selected: themeProvider.themeMode == mode,
                  selectedColor: ctx.tokens.emerald,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                  leading: Icon(mode == ThemeMode.system ? Icons.brightness_auto_outlined :
                      _themeIcon(mode, Theme.of(ctx).brightness)),
                  title: Text(title),
                  trailing: themeProvider.themeMode == mode
                      ? Icon(Icons.check_rounded, color: ctx.tokens.emerald) : null,
                  onTap: () {
                    themeProvider.setThemeMode(mode);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, AuthProvider authProvider) async {
    final transactions = context.read<TransactionProvider>();
    // Logout erases this device's encrypted store. Check the durable queue,
    // even if the provider has not finished loading its initial count.
    bool atRisk;
    try {
      atRisk = (await OfflineQueueService.getPendingTransactions()).isNotEmpty;
    } on OfflineStorageException {
      atRisk = true;
    }
    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(atRisk ? 'Unsynced transactions' : 'Log out'),
        content: Text(atRisk
            ? 'Logging out clears this phone’s saved data. Any unsynced '
              'transactions will be lost. Sync first to keep them.'
            : 'Are you sure you want to log out of Aureli?'),
        actions: [
          if (atRisk)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                transactions.syncNow();
              },
              child: const Text('Sync now'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Cancel",
                style: TextStyle(
                    color: context.tokens.inkMuted)),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context); // Exit profile screen
              authProvider.logout();
            },
            style: FilledButton.styleFrom(
                backgroundColor: context.tokens.coral,
                foregroundColor: Colors.white),
            child: Text(atRisk ? 'Log out and clear data' : 'Log out'),
          ),
        ],
      ),
    );
  }

  void _showComingSoonDialog(
      BuildContext context, String feature, String description) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(feature,),
        content: Text(description,),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("Got it",
                style: TextStyle(color: context.tokens.emerald)),
          ),
        ],
      ),
    );
  }

  void _showSecurityDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer<SecurityProvider>(
          builder: (context, secProvider, child) {
            final mediaQuery = MediaQuery.of(context);
            final systemBottomPadding = mediaQuery.viewPadding.bottom > 0
                ? mediaQuery.viewPadding.bottom
                : mediaQuery.padding.bottom;
            final effectiveBottomPadding =
                (systemBottomPadding > 0 ? systemBottomPadding : 16.0) + 24.0;

            final textPrimary = context.textPrimary;
            final textSecondary = context.tokens.inkMuted;

            return Padding(
              padding: EdgeInsets.only(
                left: 24.0,
                right: 24.0,
                top: 20.0,
                bottom: effectiveBottomPadding,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.tokens.hairline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  SizedBox(height: 20),
                  Row(
                    children: [
                      Icon(Icons.shield_rounded,
                          color: context.tokens.emerald, size: 24),
                      SizedBox(width: 10),
                      Text(
                        "Security & privacy",
                        style: AppText.title1.copyWith(fontSize: 18, color: textPrimary),
                      ),
                    ],
                  ),
                  SizedBox(height: 20),

                  // 1. Biometric Lock Setting
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: context.tokens.brand,
                    title: Text(
                      "Biometric app lock",
                    ),
                    subtitle: Text(
                      secProvider.isBiometricsAvailable
                          ? "Require Fingerprint or Face ID when launching or resuming Aureli."
                          : "Biometrics hardware not available or unconfigured on this device.",
                      style: AppText.label.copyWith(color: textSecondary),
                    ),
                    value: secProvider.isBiometricsEnabled,
                    onChanged: secProvider.isBiometricsAvailable
                        ? (bool value) async {
                            final success =
                                await secProvider.toggleBiometrics(value);
                            if (!success && value && ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      "Biometric verification failed. Lock setting unchanged."),
                                  backgroundColor: context.tokens.coral,
                                ),
                              );
                            }
                          }
                        : null,
                  ),
                  Divider(color: context.tokens.hairline),

                  // 2. Task Switcher Privacy Protection (FLAG_SECURE)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: context.tokens.brand,
                    title: Text(
                      "Task switcher privacy",
                    ),
                    subtitle: Text(
                      "Obscure application screens in recent apps switcher and block unauthorized screenshots.",
                      style: AppText.label.copyWith(color: textSecondary),
                    ),
                    value: secProvider.isScreenSecurityEnabled,
                    onChanged: (bool value) {
                      secProvider.toggleScreenSecurity(value);
                    },
                  ),
                  Divider(color: context.tokens.hairline),
                  SizedBox(height: 12),

                  // 3. Encrypted transit notice
                  InlineNotice(
                    icon: Icons.lock_outline_rounded,
                    color: context.tokens.cobalt,
                    message:
                        'All API requests are authenticated with Firebase tokens, and the session is revoked automatically if the server rejects it.',
                  ),
                  SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showCurrencyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Base currency",),
        content: Text(
          "Current currency is Sri Lankan Rupee (LKR). Multi-currency conversions will be supported in future versions.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                Text("Close", style: TextStyle(color: context.tokens.emerald)),
          ),
        ],
      ),
    );
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Help & support",),
        content: Text(
          "For feedback or support inquiries, contact support@aureli.app.\n\nTips:\n• Set monthly limits in Budgets tab\n• Add notes to easily search transactions",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text("OK", style: TextStyle(color: context.tokens.emerald)),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("About Aureli",),
        content: Text(
          "Aureli — Smart Expense Tracker & Financial Manager.\nVersion 1.0.0\nBuilt with Flutter & Spring Boot.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                Text("Close", style: TextStyle(color: context.tokens.emerald)),
          ),
        ],
      ),
    );
  }
}
