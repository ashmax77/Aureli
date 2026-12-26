import 'dart:async';

import 'package:aureli/models/category_model.dart';
import 'package:aureli/models/transaction_model.dart';
import 'package:aureli/providers/transaction_provider.dart';
import 'package:aureli/services/api_service.dart';
import 'package:aureli/services/auth_service.dart';
import 'package:aureli/services/offline_queue_service.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/fake_server_api.dart';

const _storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

Future<void> _queue(TransactionProvider provider, {DateTime? date}) =>
    provider.saveTransactionOffline(
      type: TransactionType.EXPENSE,
      categoryId: 1,
      amount: 80,
      date: date ?? DateTime.now(),
      paymentMethod: PaymentMethod.CASH,
      note: 'bus',
    );

Future<TransactionCreateResult> _create(TransactionProvider provider) =>
    provider.createTransaction(
      type: TransactionType.EXPENSE,
      categoryId: 1,
      amount: 80,
      date: DateTime.now(),
      paymentMethod: PaymentMethod.CASH,
      note: 'bus',
    );

class _Auth implements AuthGateway {
  @override
  User? get currentUser => null;
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DropList extends FakeServerApi {
  @override
  Future<http.Response> get(String path, {Map<String, String>? queryParams}) async {
    if (path == '/transactions') return http.Response('{"isOffline":true}', 503);
    return super.get(path, queryParams: queryParams);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, String> store;
  setUp(() => store = installFakeSecureStorage());

  test('failed keystore writes are not reported as a saved transaction', () async {
    final p = TransactionProvider(FakeServerApi());
    addTearDown(p.dispose);
    await settle();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_storage, (call) async {
      if (call.method == 'write') throw PlatformException(code: 'write_failed');
      return null;
    });
    await expectLater(_queue(p), throwsA(isA<OfflineStorageException>()));
    expect(p.storageUnavailable, isTrue);
    expect(p.pendingCount, 0);
  });

  test('a silent no-op write fails read-back verification', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_storage, (_) async => null);
    await expectLater(
      OfflineQueueService.enqueueTransaction({'amount': 80}),
      throwsA(isA<OfflineStorageException>()),
    );
  });

  test('a corrupt queue is preserved instead of being overwritten', () async {
    await OfflineQueueService.enqueueTransaction({'amount': 20});
    final key = store.keys.single;
    store[key] = '[broken';
    await expectLater(
      OfflineQueueService.enqueueTransaction({'amount': 80}),
      throwsA(isA<OfflineStorageException>()),
    );
    expect(store[key], '[broken');
  });

  test('saving offline clears a previous empty-list error and schedules replay '
      'even when no reconnect event fires', () async {
    final api = FakeServerApi()..online = false;
    final p = TransactionProvider(api, retryDelay: const Duration(milliseconds: 80));
    addTearDown(p.dispose);
    await settle();
    await p.fetchTransactions(refresh: true);
    expect(p.errorMessage, isNotNull);
    expect(await _create(p), TransactionCreateResult.networkError);
    await _queue(p);
    expect(p.errorMessage, isNull);
    expect(p.transactions.single.isPending, isTrue);
    api.online = true;
    await settle(300);
    expect(api.serverTransactions, hasLength(1));
    expect(p.pendingCount, 0);
    expect(p.transactions.single.isPending, isFalse);
  });

  test('network restored while the Save Offline dialog is open', () async {
    final api = FakeServerApi()..online = false;
    final online = StreamController<bool>();
    addTearDown(online.close);
    final p = TransactionProvider(api, connectivityChanges: online.stream);
    addTearDown(p.dispose);
    online.add(false);
    await settle();
    expect(await _create(p), TransactionCreateResult.networkError);
    expect(api.postCount, 0);
    api.online = true;
    online.add(true);
    await settle();
    await _queue(p);
    await settle(150);
    expect(api.postCount, 1);
    expect(p.pendingCount, 0);
  });

  test('a thrown connection error retries without counting a rejected row', () async {
    final api = FakeServerApi();
    final p = TransactionProvider(api, retryDelay: const Duration(milliseconds: 80));
    addTearDown(p.dispose);
    await settle();
    await _queue(p);
    api.beforePost = () async => throw http.ClientException('lost connection');
    await p.syncNow();
    expect(p.transactions.single.syncAttempts, 0);
    api.beforePost = null;
    await settle(300);
    expect(p.pendingCount, 0);
    expect(api.serverTransactions, hasLength(1));
  });

  test('overlapping triggers share one replay and one successful receipt', () async {
    final api = FakeServerApi();
    final p = TransactionProvider(api);
    addTearDown(p.dispose);
    await settle();
    await _queue(p);
    final started = Completer<void>();
    final release = Completer<void>();
    api.beforePost = () async {
      if (!started.isCompleted) started.complete();
      await release.future;
    };
    final first = p.syncNow();
    await started.future;
    final second = p.onAppResumed();
    release.complete();
    await Future.wait([first, second]);
    expect(api.postCount, 1);
    expect(p.pendingCount, 0);
    expect(p.transactions, hasLength(1));
  });

  test('a failed GET after a successful POST cannot leave a ghost pending row',
      () async {
    final api = _DropList();
    final p = TransactionProvider(api);
    addTearDown(p.dispose);
    await settle();
    await _queue(p);
    await p.syncNow();
    expect(p.pendingCount, 0);
    expect(p.transactions.single.isPending, isFalse);
    expect(p.transactions.single.amount, 80);
    expect(p.errorMessage, isNull);
    final afterRestart = TransactionProvider(api);
    addTearDown(afterRestart.dispose);
    await settle();
    expect(afterRestart.transactions.single.isPending, isFalse);
  });

  test('monthly pending amounts ignore list filters and exclude other months', () async {
    final p = TransactionProvider(FakeServerApi());
    addTearDown(p.dispose);
    await settle();
    final now = DateTime.now();
    p.searchQuery = 'train';
    await _queue(p);
    await _queue(p, date: DateTime(now.year, now.month - 1, 1));
    expect(p.transactions, isEmpty);
    final pending = p.pendingForMonth(now.year, now.month);
    expect(pending.expenses, 80);
    expect(pending.income, 0);
    await p.syncNow();
    expect(p.pendingForMonth(now.year, now.month).expenses, 0);
  });

  test('a different signed-in user cannot see or replay a new queued expense', () async {
    final owner = TransactionProvider(FakeServerApi());
    await settle();
    await _queue(owner);
    owner.dispose();
    final other = FakeServerApi(userId: 'other');
    final p = TransactionProvider(other);
    addTearDown(p.dispose);
    await settle();
    await p.syncNow();
    expect(other.postCount, 0);
    expect(p.transactions, isEmpty);
    expect(await OfflineQueueService.getPendingTransactions(), hasLength(1));
  });

  test('a post-write GET never joins a pre-write GET for the same URL', () async {
    final old = Completer<http.Response>();
    final started = Completer<void>();
    final fresh = Completer<http.Response>();
    var gets = 0;
    final api = ApiService(_Auth(), client: MockClient((request) async {
      if (request.url.path.endsWith('/health')) return http.Response('', 200);
      if (request.method == 'POST') return http.Response('{}', 201);
      if (++gets == 1) {
        started.complete();
        return old.future;
      }
      return fresh.future;
    }));
    final before = api.get('/budgets/summary');
    await started.future;
    await api.post('/transactions', {'amount': 80});
    final after = api.get('/budgets/summary');
    old.complete(http.Response('old', 200));
    expect((await before).body, 'old');
    final another = api.get('/budgets/summary');
    fresh.complete(http.Response('fresh', 200));
    expect((await after).body, 'fresh');
    expect((await another).body, 'fresh');
    expect(gets, 2);
  });
}
