# Aureli for Android

The [project README](../README.md) covers monthly budgeting, the API and the Android beta. This guide covers the Flutter client, including how to exercise offline saves and reproduce the screenshots.

## Run the app

The [build workflow](../.github/workflows/deploy.yml) uses Flutter 3.32.5. The [package manifest](pubspec.yaml) specifies Dart `>=3.5.0 <4.0.0`. Install the Android SDK, connect a device or start an emulator, and place the matching Firebase Android configuration at `android/app/google-services.json`. Keep this file out of Git.

Run these commands from `mobile/`.

```bash
flutter pub get
flutter run
```

By default the client calls `https://aureli-9twx.onrender.com/api/v1`. To use the [local Docker stack](../README.md#local-development), start the stack first. For a USB-connected Android phone, run the following commands from `mobile/`.

```bash
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=BASE_URL=http://localhost:8080/api/v1
```

The debug build allows local HTTP. Firebase still handles sign-in, so the client and local backend must use the same Firebase project.

## Find your way around

**Dark** is the initial theme on a new installation. Open **Profile → App theme** to select **Dark**, **Light** or **Match device**. The [theme provider](lib/providers/theme_provider.dart) restores a saved choice at startup.

| Tab | What to look for |
| --- | --- |
| Dashboard | Monthly spending, income, cash flow and recent expenses. Tap **+** in the header for quick actions or the avatar for Profile. |
| Transactions | Use **+** to add an expense or income. Search notes and filter the list. Dates with multiple entries show totals by payment method. |
| Budgets | See the monthly allowance, scheduled payments, category limits and unallocated amount. Tap a category to adjust it or **+** to add one. |
| Analytics | Switch between monthly and weekly views and compare expenses across categories. |
| Lifetime | Review total savings, income, expenses and milestones. |

The profile also contains the notification inbox, optional biometric lock and **App tour**. Firebase Cloud Messaging registers a token for each installation. The [authentication provider](lib/providers/auth_provider.dart) unregisters the [device token](lib/services/push_token_service.dart) during sign-out.

## Follow a transaction through the app

1. The [entry form](lib/views/dashboard/dashboard_view.dart) submits a new transaction to [TransactionProvider](lib/providers/transaction_provider.dart). The provider creates the request ID before sending the POST.
2. When a connection failure leaves the result uncertain, the form calls `queueLastCreate()`. The [offline queue](lib/services/offline_queue_service.dart) preserves the request ID and account owner in secure storage. If storage fails, the form stays open so the user can retry.
3. The transaction list combines confirmed rows with pending entries. The [snapshot cache](lib/services/snapshot_cache_service.dart) stores the last known server data separately. Pending rows survive a restart.
4. The [offline shell](lib/widgets/offline_aware_shell.dart) requests sync at startup and on resume. The provider also listens for connectivity changes. Concurrent sync triggers share a single replay process.
5. When the server returns 201, the provider removes the queued request, applies the receipt and refreshes the affected views. A temporary failure keeps the entry queued. A server rejection records a failure for that entry.

Only new income and expense entries use this queue. Edits, deletions, scheduled payments, repayments, categories, budget limits, savings preferences and onboarding completion require a connection.

### Try it on a phone

Sign in online and load the month and categories first. Use a test account.

- Enable airplane mode, add a small expense and check that it appears as pending.
- Close and reopen the app while offline. Check that the pending entry remains visible.
- Reconnect with the app open. Check that the pending indicator clears and only one entry appears after a refresh.

Airplane mode tests an unreachable server. The [lost-response test](test/offline_sync_test.dart#L255-L286) covers a different failure by letting the simulated server save the expense before it drops the response.

## Startup and request handling

[HomeNavigationScaffold](lib/views/home_navigation_scaffold.dart) builds each tab on its first visit. A returning user can see cached data during refresh. [ApiService](lib/services/api_service.dart) shares matching in-flight GET requests and uses a per-account cooldown after a 429 response. It observes `Retry-After`, limits the wait for reads and lets the transaction form preserve unconfirmed writes.

## Code map

| Location | Responsibility |
| --- | --- |
| [lib/main.dart](lib/main.dart) | Providers, authentication, theme selection and app lifecycle |
| [lib/theme](lib/theme/) | Light and dark palettes, spacing, shape, typography and Material components |
| [lib/models](lib/models/) | Transaction, budget, category, debt and notification data |
| [lib/providers](lib/providers/) | Screen state, account changes, refreshes and queue replay |
| [lib/services](lib/services/) | HTTP, Firebase, connectivity, storage and caching |
| [lib/views](lib/views/) | Authentication, setup, the five tabs and supporting screens |
| [lib/widgets](lib/widgets/) | Navigation, panels, amount formatting, meters and sync feedback |
| [test](test/) | Unit tests, widget tests, fake APIs and visual renders |

### Shared design components

Use [theme tokens](lib/theme/app_tokens.dart) and [Manrope text styles](lib/theme/app_text.dart) for both themes. [Money](lib/widgets/money_text.dart) formats signed amounts with tabular digits. [MonthHeading](lib/widgets/month_heading.dart) provides common calendar controls. The same file defines the header add button so it stays clear of amounts when lists scroll. [SpendingHero](lib/widgets/spending_hero.dart) combines the budget meter with a text label for each state.

## Tests and previews

Run the standard Flutter suite from `mobile/`.

```bash
flutter test
```

To focus on offline behaviour and the visual foundations, run these groups separately.

```bash
flutter test test/offline_sync_test.dart test/transaction_recovery_test.dart test/restart_cache_test.dart
flutter test test/design_foundations_test.dart test/spending_hero_test.dart test/animated_nav_bar_test.dart
```

The [visual suite](test/visual/screens_visual_test.dart) uses demo data. It runs separately and writes PNGs to `build/screens/`. It covers both themes and includes the dashboard, loans and scheduled payments at 320 logical pixels with text scaled to 130%.

```bash
flutter test --dart-define=SCREENSHOTS=true test/visual/screens_visual_test.dart
```

The workflow publishes these images as `aureli-ui-preview`. Physical-device checks are still useful for biometric unlock, push delivery and reconnecting on a mobile network.
