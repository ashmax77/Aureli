# Aureli — Mobile App

[![Frontend](https://img.shields.io/badge/Flutter-3.32.5-02569B.svg?style=flat&logo=flutter)](https://flutter.dev)
[![Language](https://img.shields.io/badge/Dart-3.5%2B-0175C2.svg?style=flat&logo=dart)](https://dart.dev)
[![State](https://img.shields.io/badge/State-Provider-5C2D91.svg?style=flat)](https://pub.dev/packages/provider)
[![Auth](https://img.shields.io/badge/Auth-Firebase-FFCA28.svg?style=flat&logo=firebase)](https://firebase.google.com)

The Android client for **Aureli**. It signs in with Firebase, talks to the Spring Boot API, and keeps a local copy of the ledger so the app stays usable offline. The product, the API, and the hosted backend are described in the [project README](../README.md).

Release builds call the API on Render. A debug build can be pointed at the local Docker stack instead.

---

## 🌟 What the App Does

* **Five tabs**: Dashboard, Transactions, Budgets, Analytics, and Lifetime. Profile, loans and debts, scheduled payments, and the notification inbox open from there.
* **Quick actions**: The add button offers log expense or income, schedule a payment, create a category, and loans and debts.
* **System, Light, and Dark**: System is the default and follows the phone. The choice is stored on the device.
* **Ledger-style money**: Amounts share one widget. Sign and colour say whether a figure is income, an expense, or a net.
* **Day totals**: Each day on the transactions list shows that day’s net in the same format as the rows.
* **Debts and scheduled payments**: A net-position card, status pills, progress against what is still owed, and due badges (`Due today`, `Due in 4d`, `Overdue 1d`).
* **Analytics**: Month header, a Monthly / Weekly switch, a category donut, and budget-versus-actual bars.
* **Email reminder**: After sign-up the account is already signed in. A banner asks the user to open the verification link, can be dismissed for the session, and clears itself once the address is verified. Returning to the app rechecks.
* **This phone’s alerts**: The installation registers its own push token. Signing out asks the API to forget that token, so the other phones on the account keep their alerts. A message that arrives while the app is open is shown as a card: red when a limit was passed, amber for a warning, blue otherwise.
* **Guided tour**: A five-step dialog from Profile, on the same panel, type, and buttons as the rest of the app.
* **Offline ledger**: New transactions can wait in an encrypted queue and sync when the connection returns. Edits, deletes, debts, scheduled payments, categories, and budget limits need the server.

---

## 🚀 Run It

Flutter **3.32.5** (the version the CI workflow builds with) and the Dart SDK `>=3.5.0 <4.0.0`. A `google-services.json` for the Firebase project belongs in `android/app/` and is gitignored.

```bash
cd mobile
flutter pub get
flutter run
```

That build uses `https://aureli-9twx.onrender.com/api/v1`. To use the local API from [`backend/docker-compose.yml`](../backend/docker-compose.yml) (start that stack first; it is a throwaway database):

```bash
flutter run --dart-define=BASE_URL=http://localhost:8080/api/v1
```

On a phone attached over USB, forward the port so `localhost` on the phone is the computer:

```bash
adb reverse tcp:8080 tcp:8080
```

Sign-in still goes through the real Firebase project. The local API only checks those tokens.

---

## 🎨 Design System

Colours, spacing, radii, and type live in `lib/theme/`. Screens read them from the theme (`context.tokens`, `AppText`, `AppSpace`, `AppRadius`) so a screen does not invent its own palette.

| Piece | Where | What it is |
| :--- | :--- | :--- |
| **Tokens** | `app_tokens.dart` | Light and dark `AureliTokens`: canvas, panel, hairline, ink tiers, brand, emerald, coral, amber, cobalt. |
| **Type** | `app_text.dart` | Manrope, bundled under `assets/fonts/`. Hero 34, titles 20 and 16, body 14, captions 11. Figures use tabular numbers. |
| **Space** | `AppSpace` | A 4-point grid. Screen padding is 20. |
| **Radius** | `AppRadius` | 8 for inputs and chips, 14 for cards and buttons, 24 for the hero, sheets, and dialogs, pill for toggles. |
| **Surfaces** | `glass_card.dart` | **Canvas** is the screen, **panel** is lists and charts, **glass** is sheets and overlays. |
| **Money** | `money_text.dart` | One amount widget. Tone follows the sign, or stays neutral. |
| **Bars** | `meter_bar.dart` | Progress for budgets, debts, and budget versus actual. |
| **Pills & notices** | `status_pill.dart` | Status chips and the short tinted notices on cards. |
| **Switch** | `segment_toggle.dart` | Two or more choices, as on expense / income and Monthly / Weekly. |
| **In-app alert** | `in_app_alert.dart` | The card for a push that arrives while the app is open. |

Labels are sentence case (`Scheduled payments`, `Log out`, `Record loan or debt`).

---

## 📁 Layout

| Path | Contents |
| :--- | :--- |
| `lib/main.dart` | App start, theme, biometric lock, and the email-verification check when the app resumes. |
| `lib/theme/` | Tokens, type scale, and the light and dark `ThemeData`. |
| `lib/models/` | Transactions, categories, budgets, debts, scheduled payments, lifetime stats, notifications. |
| `lib/providers/` | Provider state for auth, transactions, budgets, debts, scheduled payments, notifications, lifetime, theme, and security. |
| `lib/services/` | HTTP API, Firebase auth, push-token identity, offline queue, snapshot cache, secure storage. |
| `lib/views/` | Screens: auth, onboarding, dashboard, transactions, budgets, analytics, lifetime, debts, scheduled payments, profile, notifications, guided tour. |
| `lib/widgets/` | Shared surfaces, the nav bar, money, banners, and the in-app alert. |
| `assets/fonts/` | Manrope, from Regular through ExtraBold. |
| `test/` | Widget and provider tests, plus `test/visual/` for rendered screens. |

`ApiService.baseUrl` is the compile-time `BASE_URL`, falling back to the Render host. Requests send `Authorization: Bearer <Firebase ID token>`.

---

## 🧪 Tests

```bash
cd mobile
flutter test
```

Rendered screens (light and dark, including a narrow phone at 1.3× text) are skipped in that run. To write them out:

```bash
flutter test test/visual --dart-define=SCREENSHOTS=true
```

PNGs are written to `build/screens/`. The phone blocks screenshots, so this is the way to review layout without a device.
