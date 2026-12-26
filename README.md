# Aureli

Aureli is a personal finance app for Android. Plan a month around your income, savings and bills, then track what you actually spend. You can record an expense without a connection and see when it syncs.

[Try the Android beta](#try-the-android-beta) · [Offline sync](#how-aureli-handles-a-lost-response) · [Run locally](#local-development) · [API reference](#api-reference)

<p align="center">
  <img src="docs/screenshots/dashboard-dark.png" alt="Dark dashboard with monthly spending, a budget meter and recent expenses" width="31%">
  <img src="docs/screenshots/transactions-dark.png" alt="Dark transaction history grouped by date with signed rupee amounts" width="31%">
  <img src="docs/screenshots/budgets-light.png" alt="Light budget view showing the monthly allowance and category limits" width="31%">
</p>

<p align="center"><em>Dashboard, Transactions and Budgets. Flutter renders with demo data in Sri Lankan rupees.</em></p>

**Dark** is the default on first launch. Choose **Dark**, **Light** or **Match device** in **Profile → App theme**. Aureli remembers your choice on that phone.

## How Aureli handles a lost response

Consider a bus fare of **Rs. 80**. The server saves the expense, but the phone loses signal before the confirmation arrives. If the phone sends the same entry again, the ledger should still show just **Rs. 80**.

1. The [Flutter client](mobile/lib/providers/transaction_provider.dart) assigns a `clientRequestId` before sending the transaction. If a network failure leaves the save unconfirmed, it keeps the entry and its original ID in the [local queue](mobile/lib/services/offline_queue_service.dart).
2. Once stored, the entry is visible as pending. The queue survives an app restart and retries when connectivity returns or the app resumes. **Sync now** starts a manual retry.
3. The [Spring Boot service](backend/src/main/java/com/manager/money_manager/service/TransactionService.java) looks up the ID for the signed-in user. If that entry already exists, it returns the saved transaction.
4. A [PostgreSQL unique index](backend/src/main/resources/db/migration/V6__add_transaction_idempotency.sql) on `(user_id, client_request_id)` covers concurrent requests with the same non-null ID. The [controller](backend/src/main/java/com/manager/money_manager/controller/TransactionController.java) handles that conflict by looking up the saved row.

Two separate Rs. 80 fares each get their own ID. Only a retry of the same entry reuses its ID.

**See the tests.** The [Flutter test](mobile/test/offline_sync_test.dart#L255-L286) uses a simulated server that saves Rs. 80 and drops the response. After replay, it checks for one saved expense and an empty queue. A separate [Java service test](backend/src/test/java/com/manager/money_manager/service/TransactionServiceTest.java#L139-L160) verifies that a repeat ID returns the original transaction without a second save.

### What works offline

| Action | Behaviour |
| --- | --- |
| Record new income or an expense | Aureli stores the entry on the phone and marks it pending until the API confirms it. A failed local save leaves the form open. |
| Review previous activity | A returning user can see cached data where available. The cache may contain only part of the month’s history. |
| Edit or delete a synced transaction, change a budget or category, manage a debt, or pay a scheduled bill | These actions need a connection. The app queues only new income and expense entries. |

The client [shares matching GET requests](mobile/lib/services/api_service.dart) while they are in progress. It honours `Retry-After` on HTTP 429 responses and limits automatic read retries. The [navigation shell](mobile/lib/views/home_navigation_scaffold.dart) loads tabs on first visit to reduce startup requests.

## Planning a month

The figures below match the **Budgets** screenshot. With income of Rs. 210,000 and Rs. 42,000 reserved for savings, you start with Rs. 168,000 to allocate.

| Figure | Calculation | Amount (LKR) |
| --- | --- | ---: |
| Monthly allowance | Income minus reserved savings | 168,000 |
| Scheduled payments | Pending expenses due this month | 63,500 |
| Category budgets | Sum of the month’s category limits | 90,000 |
| **Unallocated** | **168,000 − 63,500 − 90,000** | **14,500** |

The [budget service](backend/src/main/java/com/manager/money_manager/service/BudgetService.java) sets either result to zero if the calculation is negative. **Unallocated** tells you how much you can still assign. **Total spent** on the dashboard measures recorded expenses. For example, recording a fare counts toward **Transport** spending without changing the limit you allocated to Transport.

## Everyday use

- **Dashboard.** Review spending, income, net cash flow and recent expenses. Tap **+** in the header to record a transaction, schedule a payment, create a category or open loans and debts.
- **Income and savings.** Set a default savings rate, adjust it for a particular payment or skip the reservation. Track a savings goal on the dashboard.
- **Transactions.** Search notes, filter by category or date, and review edits before saving. Days with multiple entries show totals by payment method.
- **Budgets.** Set a monthly limit for each category. The backend can send alerts when spending reaches 90% of a limit or exceeds it.
- **Bills and loans.** Schedule one-time or recurring payments, get reminders and use **Pay now** to record an expense. Track money borrowed or lent and log partial or full repayments.
- **Analytics and Lifetime.** Compare monthly or weekly spending, review the category breakdown and track cumulative savings and milestones.
- **Profile.** Manage appearance, optional biometric locking and notifications. Reopen the five-step app tour at any time.

## Architecture

| Component | Implementation |
| --- | --- |
| [Android client](mobile/README.md) | Flutter and Dart, Provider, Material 3, Manrope and `fl_chart` |
| [On-device data](mobile/lib/services/) | `flutter_secure_storage` for the transaction queue and cached snapshots, plus local preferences for appearance |
| [REST API](backend/src/main/java/com/manager/money_manager/) | Java 21, Spring Boot 4, Spring Data JPA and Bucket4j |
| [Database](backend/src/main/resources/db/migration/) | PostgreSQL on Supabase with Flyway migrations |
| Identity and reminders | Firebase Authentication, Spring scheduled jobs and Firebase Cloud Messaging (FCM) |
| Build and deployment | [GitHub Actions](.github/workflows/deploy.yml) for tests, screenshots and the beta APK. [Render](render.yaml) runs the [Docker image](Dockerfile). |

The app sends a Firebase ID token with API calls. Each installation registers its own FCM token, so signing out on one phone leaves other phones registered. [Bill reminders](backend/src/main/java/com/manager/money_manager/service/ScheduledPaymentReminderScheduler.java) and [debt reminders](backend/src/main/java/com/manager/money_manager/service/DebtReminderScheduler.java) run on the server.

## Try the Android beta

1. Open a successful [build on the main branch](https://github.com/ashmax77/Aureli/actions/workflows/deploy.yml?query=branch%3Amain) while signed in to GitHub. Download the `aureli-beta-release-apk` artifact, extract it and open the APK on Android. The [shared download folder](https://drive.google.com/drive/folders/1OTwGT3gSSXr88C7w3BFZ7BmCxCS5ybGS) is another distribution channel and may contain an older build.
2. Sign in online and finish setup. Choose a savings rate and set category limits.
3. To try offline sync, load the current month, switch on airplane mode and add an expense with **Transactions → +**. Check the pending entry, reconnect and confirm it appears only once after syncing.

> **Before reinstalling a beta**, check that every pending entry has synced. Android may require an uninstall if two builds use different signing certificates. Uninstalling removes the local queue.

For a visual tour without installation, download `aureli-ui-preview` from the same workflow. Each run retains the demo screenshots for 7 days and the beta APK for 14 days.

## Local development

### Start the API and PostgreSQL

Install Docker with Compose. Set `FIREBASE_KEY_FILE` to the absolute path of a Firebase Admin service account JSON file outside the repository. Use a Firebase project that matches the Android client.

```bash
cd backend
export FIREBASE_KEY_FILE=/absolute/path/to/firebase-admin.json
docker compose up --build -d
docker compose logs -f api
```

[Compose](backend/docker-compose.yml) mounts the key read-only. It runs a separate PostgreSQL 16 database at `127.0.0.1:55441` and the API at `http://127.0.0.1:8080`. Check `GET /api/health` once the API starts. Run `docker compose down` from `backend/` to stop the stack and keep its database volume.

### Run the Android app

From the repository root, put the matching Firebase Android configuration in `mobile/android/app/google-services.json`. Connect an Android device with USB debugging enabled, then run the following commands.

```bash
cd mobile
flutter pub get
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=BASE_URL=http://localhost:8080/api/v1
```

Omit the `BASE_URL` override to use the hosted API. See the [mobile guide](mobile/README.md) for Flutter versions, theme components and screenshot generation.

### Reproduce the retry tests

Run each block from the repository root. The Java test uses JDK 21 and the Maven wrapper. Both tests use simulated dependencies.

```bash
cd mobile
flutter pub get
flutter test test/offline_sync_test.dart --plain-name "a response lost after the server committed does not create a duplicate"
```

```bash
cd backend
sh mvnw -Dtest=TransactionServiceTest#createTransaction_replayWithSameClientRequestId_returnsExistingTransaction test
```

## API reference

Requests under `/api/v1` use `Authorization: Bearer <FIREBASE_ID_TOKEN>`. The [rate limiter](backend/src/main/java/com/manager/money_manager/filter/RateLimitFilter.java) uses a 60-request bucket per user with a refill rate of 60 per minute and falls back to the client IP. On `429 Too Many Requests`, check the `Retry-After` header before retrying.

`GET /api/health` is public and exempt from the rate limit.

<details>
<summary>View endpoints grouped by feature</summary>

All paths below are relative to `/api/v1`. See the [controllers](backend/src/main/java/com/manager/money_manager/controller/) for request and response types.

### Account and notifications

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/me` | Load the signed-in user’s profile and settings. |
| PATCH | `/me/savings-rate` | Set the default savings rate from 5% to 20%. |
| PATCH | `/me/onboarding` | Mark setup complete. |
| PATCH | `/me/fcm-token` | Register or refresh a device’s push token. |
| POST | `/me/fcm-token/unregister` | Remove that device’s token on sign-out. Returns 204. |
| GET | `/notifications` | Read the notification inbox. |
| GET | `/notifications/unread-count` | Get the unread count. |
| POST | `/notifications/mark-read` | Mark notifications as read. |

### Transactions

The list and CSV export support `type`, `categoryId`, `startDate`, `endDate`, `minAmount`, `maxAmount` and `search`.

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/transactions` | Read a filtered page of transactions. |
| POST | `/transactions` | Create an entry. Reuse its `clientRequestId` for retries. A successful create or replay returns 201 with the saved row. |
| GET | `/transactions/export` | Export up to 5,000 filtered rows as CSV. Larger results return 413. |
| GET | `/transactions/{id}` | Get one entry. |
| PUT | `/transactions/{id}` | Edit an entry. |
| DELETE | `/transactions/{id}` | Delete an entry. |

### Categories and budgets

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/categories` | List categories. |
| POST | `/categories` | Create a category using `name`, `type`, `colorKey` and `iconKey`. |
| GET | `/categories/{id}` | Get one category. |
| PUT | `/categories/{id}` | Update a category. |
| DELETE | `/categories/{id}` | Delete a category. |
| GET | `/budgets/summary` | Read monthly limits, spending, savings, scheduled payments and allocations. |
| GET | `/budgets/dashboard-summary` | Read the dashboard totals, month comparison and payment-method breakdown. |
| POST | `/budgets` | Set or update a category limit. |

### Scheduled payments and debts

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/scheduled-transactions` | List payments, optionally filtered by `status`. |
| POST | `/scheduled-transactions` | Schedule a one-time, weekly, monthly or yearly payment. |
| PUT | `/scheduled-transactions/{id}` | Edit a scheduled payment. |
| DELETE | `/scheduled-transactions/{id}` | Remove a scheduled payment. |
| POST | `/scheduled-transactions/{id}/pay` | Record a payment and advance a recurring schedule. |
| GET | `/debts/summary` | Get totals lent and borrowed, net position, active counts and overdue count. |
| GET | `/debts` | List loans and debts, optionally filtered by `type` or `status`. |
| POST | `/debts` | Record money borrowed or lent. |
| GET | `/debts/{id}` | View details and repayment history. |
| PUT | `/debts/{id}` | Update a loan or debt. |
| POST | `/debts/{id}/repayments` | Record a repayment. |
| DELETE | `/debts/{id}` | Delete a loan or debt. |

### Analytics and milestones

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/lifetime/stats` | Read account totals with an optional `year` filter. |
| GET | `/lifetime/achievements` | List milestones and unlock dates. |
| GET | `/charts/monthly-trends` | Compare recent months. The default `limit` is six. |
| GET | `/charts/category-breakdown` | Compare categories for a chosen `month` and `year`. |

</details>
