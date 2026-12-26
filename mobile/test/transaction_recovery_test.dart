import 'dart:async';
import 'dart:convert';

import 'package:aureli/models/category_model.dart';
import 'package:aureli/models/transaction_model.dart';
import 'package:aureli/providers/budget_provider.dart';
import 'package:aureli/providers/transaction_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers/fake_server_api.dart';
import 'offline_pending_test.dart' show listAppForTest;

class _Server extends FakeServerApi {
  bool busy = false;
  bool throttlePosts = false;
  String? firstRequest;
  String? replay;

  @override
  Future<http.Response> get(String path, {Map<String, String>? queryParams}) async {
    if (busy) return http.Response('Too many requests', 429);
    if (online && path == '/budgets/summary') {
      return http.Response(jsonEncode({
        'totalIncome': 1000,
        'totalExpenses': int.parse(queryParams!['month']!) * 10,
        'previousMonthExpenses': 0,
        'categoryBudgets': [],
      }), 200);
    }
    return super.get(path, queryParams: queryParams);
  }

  @override
  Future<http.Response> post(String path, Map<String, dynamic> body) async {
    if (throttlePosts) {
      firstRequest = body['clientRequestId'] as String?;
      return http.Response('', 429);
    }
    replay = body['clientRequestId'] as String?;
    return super.post(path, body);
  }
}

Future<TransactionCreateResult> _submit(TransactionProvider p) =>
    p.createTransaction(
      type: TransactionType.EXPENSE,
      categoryId: 1,
      amount: 42,
      date: DateTime.now(),
      paymentMethod: PaymentMethod.CASH,
      note: 'bus',
    );

void main() {
  setUp(installFakeSecureStorage);

  test('initial connectivity and tab changes share a recent network read', () async {
    final api = _Server();
    final events = StreamController<bool>();
    final p = TransactionProvider(api, connectivityChanges: events.stream);
    addTearDown(events.close);
    addTearDown(p.dispose);
    events.add(true);
    await Future.wait([p.ensureTransactions(), p.ensureTransactions()]);
    await p.ensureTransactions();
    await settle();
    expect(api.getCount, 1);
    await p.fetchTransactions(refresh: true);
    expect(api.getCount, 2, reason: 'explicit refresh still works');
  });

  test('a late health response recovers a failed read without a network switch', () async {
    final api = _Server()..online = false;
    final health = StreamController<void>();
    addTearDown(health.close);
    final p = TransactionProvider(api, serverReady: health.stream);
    addTearDown(p.dispose);
    await p.ensureTransactions();
    expect(p.isOffline, isTrue);
    seedServerTransaction(api, id: 42);
    api.online = true;
    health.add(null);
    await settle();
    expect(p.isOffline, isFalse);
    expect(p.transactions.single.id, 42);
    final calls = api.getCount;
    health.add(null);
    await settle();
    expect(api.getCount, calls, reason: 'healthy startup is already covered');
  });

  test('throttling retains rows, stops pagination and clears after a retry', () async {
    final api = _Server();
    seedServerTransaction(api, id: 1);
    final p = TransactionProvider(api);
    addTearDown(p.dispose);
    await p.ensureTransactions();
    api.busy = true;
    await p.fetchTransactions(refresh: true);
    expect(p.transactions.single.id, 1);
    expect(p.isOffline, isFalse);
    expect(p.errorMessage, isNull);
    expect(p.listNotice, contains('busy'));
    expect(p.hasMore, isFalse);
    api.busy = false;
    await p.fetchTransactions(refresh: true);
    expect(p.listNotice, isNull);
  });

  testWidgets('empty throttled list offers a working retry instead of a code', (tester) async {
    final api = _Server()..busy = true;
    final p = TransactionProvider(api);
    addTearDown(p.dispose);
    await tester.runAsync(() => settle());
    await tester.pumpWidget(listAppForTest(p));
    await tester.pumpAndSettle();
    expect(find.textContaining('429'), findsNothing);
    expect(find.textContaining('busy'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    api.busy = false;
    seedServerTransaction(api, id: 14, note: 'bus ticket');
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('bus ticket'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  test('offline restart preserves more than 15 rows, search and separate months', () async {
    final api = _Server();
    final now = DateTime.now();
    final older = DateTime(now.year, now.month - 1, 1);
    for (var i = 1; i <= 60; i++) {
      seedServerTransaction(api, id: i, note: 'ride $i');
    }
    seedServerTransaction(api, id: 61, note: 'earlier');
    api.serverTransactions.last['transactionDate'] = older.toIso8601String().split('T').first;
    final first = TransactionProvider(api);
    await first.ensureTransactions();
    first.changeMonth(older.year, older.month);
    await settle();
    expect(first.transactions.single.id, 61);
    first.dispose();
    api.online = false;
    final p = TransactionProvider(api);
    addTearDown(p.dispose);
    await p.ensureTransactions();
    expect(p.transactions, hasLength(60));
    p.searchQuery = 'RIDE 55';
    await p.fetchTransactions(refresh: true);
    expect(p.transactions.single.id, 55);
    p.clearFilters();
    await p.fetchTransactions(refresh: true);
    expect(p.transactions, hasLength(60));
    p.changeMonth(older.year, older.month);
    await settle();
    expect(p.transactions.single.note, 'earlier');
    p.changeMonth(older.year - 1, older.month);
    await settle();
    expect(p.transactions, isEmpty);
    expect(p.lastUpdatedAt, isNull);
  });

  test('throttled create survives restart and replays the same ID exactly once', () async {
    final api = _Server()..throttlePosts = true;
    final first = TransactionProvider(api);
    await settle();
    expect(await _submit(first), TransactionCreateResult.networkError);
    expect(first.isOffline, isFalse);
    await first.queueLastCreate();
    expect(first.pendingCount, 1);
    first.dispose();
    api.throttlePosts = false;
    final p = TransactionProvider(api);
    addTearDown(p.dispose);
    await p.onAppResumed();
    await p.syncNow();
    expect(api.firstRequest, isNotNull);
    expect(api.replay, api.firstRequest);
    expect(api.serverTransactions, hasLength(1));
    expect(p.pendingCount, 0);
    expect(p.transactions.single.isPending, isFalse);
  });

  test('a confirmed receipt survives a failed list refresh and restart', () async {
    final api = _Server()..busy = true;
    final first = TransactionProvider(api);
    await settle();
    expect(await _submit(first), TransactionCreateResult.success);
    await settle();
    expect(first.transactions.single.amount, 42);
    first.dispose();
    final p = TransactionProvider(api..online = false);
    addTearDown(p.dispose);
    await settle();
    expect(p.transactions.single.isPending, isFalse);
    expect(api.postCount, 1);
  });

  test('a replay is cached for its own month when the current list is throttled', () async {
    final api = _Server()..busy = true;
    final now = DateTime.now();
    final older = DateTime(now.year, now.month - 1, 1);
    final p = TransactionProvider(api);
    await p.saveTransactionOffline(
      type: TransactionType.EXPENSE, categoryId: 1, amount: 55, date: older,
      paymentMethod: PaymentMethod.CASH, note: 'previous month',
    );
    await p.syncNow();
    expect(p.pendingCount, 0);
    expect(p.transactions, isEmpty);
    p.dispose();
    final restarted = TransactionProvider(api..online = false);
    addTearDown(restarted.dispose);
    restarted.changeMonth(older.year, older.month);
    await settle();
    expect(restarted.transactions.single.note, 'previous month');
    expect(restarted.transactions.single.isPending, isFalse);
  });

  test('a successful delete stays deleted if the next GET fails', () async {
    final api = _Server();
    seedServerTransaction(api, id: 43);
    final p = TransactionProvider(api);
    await p.ensureTransactions();
    api.busy = true;
    expect(await p.deleteTransaction(43), isTrue);
    expect(p.transactions, isEmpty);
    p.dispose();
    final restarted = TransactionProvider(api..online = false);
    addTearDown(restarted.dispose);
    await settle();
    expect(restarted.transactions, isEmpty);
  });

  test('budget month change never shows another month’s totals offline', () async {
    final api = _Server();
    final now = DateTime.now();
    final older = DateTime(now.year, now.month - 1, 1);
    final p = BudgetProvider(api);
    addTearDown(p.dispose);
    await p.fetchSummary();
    p.changeMonth(older.year, older.month);
    await settle();
    api.online = false;
    p.changeMonth(now.year, now.month);
    expect(p.summary, isNull);
    await settle();
    expect(p.dashboardSummary!.totalExpenses, now.month * 10);
    p.changeMonth(older.year, older.month);
    await settle();
    expect(p.summary!.totalExpenses, older.month * 10);
  });
}
