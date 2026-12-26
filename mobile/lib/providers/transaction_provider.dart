import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../services/api_service.dart';
import '../services/network_failure.dart';
import '../services/offline_queue_service.dart';
import '../services/snapshot_cache_service.dart';

enum TransactionCreateResult { success, failed, networkError }

class TransactionProvider with ChangeNotifier {
  final ApiService _apiService;

  static const String _categoriesCacheResource = 'categories';
  static const String _transactionsCacheResource = 'transactions';
  static const Duration _categoryFreshness = Duration(minutes: 5);

  /// What the screens show: pending (not yet synced) items on top of [_serverTransactions].
  List<TransactionModel> _transactions = [];

  /// Transactions as last reported by the server (or the snapshot cache).
  List<TransactionModel> _serverTransactions = [];

  // Keep a separate unfiltered copy so an offline search never destroys
  // the user's history or returns a previous search's results.
  List<TransactionModel> _monthRows = [];
  Future<void>? _monthLoad;

  void _startMonthLoad() {
    final read = _loadCachedMonth();
    _monthLoad = read;
    read.whenComplete(() {
      if (identical(_monthLoad, read)) _monthLoad = null;
    });
  }

  Future<void> _waitForSnapshot() async {
    // A slow keystore must not stall reads or prevent queue reconciliation.
    // The snapshot loader independently guards against newer network data.
    final pending = _monthLoad;
    if (pending != null) {
      await pending.timeout(const Duration(milliseconds: 700), onTimeout: () {});
    }
  }
  DateTime? _lastNetworkRead;
  String? _listNotice;
  String? get listNotice => _listNotice;

  Iterable<TransactionModel> get recentTransactions sync* {
    for (final entry in _pendingEntries.reversed) {
      try {
        yield _pendingFromEntry(entry);
      } catch (_) {
        // A malformed pending record cannot be displayed.
      }
    }
    yield* _monthRows;
  }

  /// Raw offline-queue entries, mirrored from encrypted storage.
  List<Map<String, dynamic>> _pendingEntries = [];
  List<CategoryModel> _categories = [];
  bool _isLoading = false;
  bool _isCategoriesLoading = false;
  bool _isActionLoading = false;
  Future<bool>? _syncInFlight;
  bool _disposed = false;
  bool? _networkAvailable;
  bool _storageUnavailable = false;
  bool _syncRequestedAgain = false;
  bool _syncAgainIgnoresBackoff = false;
  bool _isOffline = false;
  Timer? _retryTimer;
  StreamSubscription<bool>? _connectivitySubscription;
  StreamSubscription<void>? _serverSubscription;

  /// Called after the server accepted a change to transactions made here (queued items
  /// synced, or a transaction edited / deleted), so dependent data (budget / debt
  /// summaries) can refresh.
  VoidCallback? onFinancialDataChanged;

  /// How long to wait before one more sync attempt after a connection-level failure.
  final Duration retryDelay;
  int _transactionRequestGeneration = 0;
  Map<String, dynamic>? _unconfirmedCreate;
  String? _unconfirmedOwner;
  String? _errorMessage;
  String? _actionErrorMessage;
  DateTime? _lastUpdatedAt;
  DateTime? _categoriesFetchedAt;

  // Pagination & Filtering state
  int _currentPage = 0;
  int _pageSize = 50;
  bool _hasMore = true;

  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  TransactionType? selectedType;
  int? selectedCategoryId;
  DateTime? startDate;
  DateTime? endDate;
  double? minAmount;
  double? maxAmount;
  String searchQuery = "";

  List<TransactionModel> get transactions => _transactions;
  List<CategoryModel> get categories => _categories;
  bool get isLoading => _isLoading;
  bool get isCategoriesLoading => _isCategoriesLoading;
  bool get isActionLoading => _isActionLoading;
  String? get errorMessage => _errorMessage;
  int get currentPage => _currentPage;
  bool get hasMore => _hasMore;
  int get selectedYear => _selectedYear;
  int get selectedMonth => _selectedMonth;

  bool get hasActiveFilters =>
      selectedType != null ||
      selectedCategoryId != null ||
      startDate != null ||
      endDate != null ||
      minAmount != null ||
      maxAmount != null ||
      searchQuery.trim().isNotEmpty;

  void changeMonth(int year, int month, {DateTime? registrationDate}) {
    if (registrationDate != null) {
      if (year < registrationDate.year ||
          (year == registrationDate.year && month < registrationDate.month)) {
        return; // Permanently reject out-of-bounds selection
      }
    }
    _selectedYear = year;
    _selectedMonth = month;
    _monthRows = [];
    _serverTransactions = [];
    _lastUpdatedAt = _lastNetworkRead = null;
    _startMonthLoad();
    _currentPage = 0;
    _hasMore = true;
    fetchTransactions(refresh: true);
  }

  /// [connectivityChanges] emits `true` when a network interface comes up and `false`
  /// when the last one goes away (see ConnectivityService); when omitted the provider
  /// simply does not react to connectivity changes.
  TransactionProvider(
    this._apiService, {
    Stream<bool>? connectivityChanges,
    Stream<void>? serverReady,
    this.onFinancialDataChanged,
    this.retryDelay = const Duration(seconds: 30),
  }) {
    _startMonthLoad();
    _loadCachedData();
    _loadPendingFromQueue();
    // A sleeping backend can wake up without any Wi-Fi/mobile change.
    // A normal startup ping must never trigger another request burst.
    _serverSubscription = serverReady?.listen((_) {
      if (!_disposed && _isOffline && !_isLoading &&
          _networkAvailable != false && _syncInFlight == null) {
        unawaited(onConnectivityRestored());
      }
    });
    _connectivitySubscription = connectivityChanges?.listen((online) {
      final recovering = _networkAvailable == false || _isOffline;
      _networkAvailable = online;
      if (online) {
        // The initial online event is not a reconnection. The dashboard
        // already loads its data and the shell flushes the queue at launch.
        if (recovering || _pendingEntries.isNotEmpty) onConnectivityRestored();
      } else {
        _isOffline = true;
        notifyListeners();
      }
    });
  }

  /// When the transaction data on screen was last confirmed by the server (or, right
  /// after a restart, when the cached snapshot was saved). Null until anything loaded.
  DateTime? get lastUpdatedAt => _lastUpdatedAt;

  /// Number of transactions saved on this device that still wait to be synced.
  int get pendingCount => _pendingEntries.length;
  bool get storageUnavailable => _storageUnavailable;

  // The list may be filtered or paginated. Monthly pending amounts must use
  // the complete local queue, and must never be written into a server snapshot.
  ({double income, double expenses}) pendingForMonth(int year, int month) {
    double income = 0, expenses = 0;
    for (final item in _pendingEntries) {
      final day = DateTime.tryParse(item['transactionDate']?.toString() ?? '');
      if (day == null || day.year != year || day.month != month) continue;
      final amount = (item['amount'] as num?)?.toDouble() ?? 0;
      if (item['type'] == 'INCOME') {
        income += amount;
      } else {
        expenses += amount;
      }
    }
    return (income: income, expenses: expenses);
  }

  /// True when the last attempt to reach the server failed at connection level (or the
  /// device reported no network). Cleared by the next successful response.
  bool get isOffline => _isOffline;

  /// Re-reads the persisted offline queue so pending items survive app restarts and
  /// stay in step with what the sync loop has removed.
  Future<void> _loadPendingFromQueue() async {
    final owner = _apiService.currentUserId;
    final entries = await _readQueueSafely();
    if (_disposed || owner != _apiService.currentUserId) return;
    _pendingEntries = entries;
    _rebuildDisplay();
    if (_transactions.isNotEmpty) _errorMessage = null;
    notifyListeners();
  }

  Future<List<Map<String, dynamic>>> _readQueue() async {
    final owner = _apiService.currentUserId;
    if (owner == null) return [];
    final entries = await OfflineQueueService.getPendingTransactions();
    _storageUnavailable = false;
    // Legacy rows predate ownerUid. The existing logout flow wipes this store.
    return entries.where((e) =>
        e['ownerUid'] == null || e['ownerUid'] == owner).toList();
  }

  Future<List<Map<String, dynamic>>> _readQueueSafely() async {
    try {
      return await _readQueue();
    } on OfflineStorageException {
      _storageUnavailable = true;
      return _pendingEntries;
    }
  }

  void _rebuildDisplay() {
    final pending = <TransactionModel>[];
    // Newest queued entry first, matching how fresh transactions are listed.
    for (final entry in _pendingEntries.reversed) {
      try {
        final tx = _pendingFromEntry(entry);
        if (_matchesCurrentView(tx)) pending.add(tx);
      } catch (e) {
        if (kDebugMode) debugPrint("Skipping unreadable queued transaction: $e");
      }
    }
    _transactions = [...pending, ..._serverTransactions];
  }

  TransactionModel _pendingFromEntry(Map<String, dynamic> entry) {
    final type =
        entry['type'] == 'INCOME' ? TransactionType.INCOME : TransactionType.EXPENSE;
    final categoryId = (entry['categoryId'] as num).toInt();
    return TransactionModel(
      id: (entry['id'] as num).toInt(),
      type: type,
      amount: (entry['amount'] as num).toDouble(),
      transactionDate: DateTime.parse(entry['transactionDate'] as String),
      paymentMethod: entry['paymentMethod'] == 'BANK_TRANSFER'
          ? PaymentMethod.BANK_TRANSFER
          : PaymentMethod.CASH,
      category: _categories.firstWhere(
        (c) => c.id == categoryId,
        orElse: () => CategoryModel(id: categoryId, name: "Pending", type: type),
      ),
      note: entry['note'] as String?,
      isSavingsEnabled: entry['isSavingsEnabled'] as bool?,
      savingsRate: (entry['savingsRate'] as num?)?.toDouble(),
      createdAt:
          DateTime.tryParse(entry['queuedAt'] as String? ?? '')?.toLocal() ??
              DateTime.now(),
      isPending: true,
      syncAttempts: (entry['attempts'] as num?)?.toInt() ?? 0,
    );
  }

  /// A pending item is only listed where the server would list it: inside the selected
  /// month (or custom date range) and matching every active filter.
  bool _matchesCurrentView(TransactionModel tx) {
    DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
    final from = dateOnly(startDate ?? DateTime(_selectedYear, _selectedMonth, 1));
    final to = dateOnly(endDate ?? DateTime(_selectedYear, _selectedMonth + 1, 0));
    final day = dateOnly(tx.transactionDate);
    if (day.isBefore(from) || day.isAfter(to)) return false;
    if (selectedType != null && tx.type != selectedType) return false;
    if (selectedCategoryId != null && tx.category.id != selectedCategoryId) {
      return false;
    }
    if (minAmount != null && tx.amount < minAmount!) return false;
    if (maxAmount != null && tx.amount > maxAmount!) return false;
    final query = searchQuery.trim().toLowerCase();
    if (query.isNotEmpty && !(tx.note ?? '').toLowerCase().contains(query)) {
      return false;
    }
    return true;
  }

  Future<void> _loadCachedData() async {
    try {
      final userId = _apiService.currentUserId;
      if (userId == null) return;
      final categorySnapshot = await SnapshotCacheService.read(
        userId: userId,
        resource: _categoriesCacheResource,
      );
      if (_disposed || userId != _apiService.currentUserId) return;
      if (_categoriesFetchedAt == null && categorySnapshot != null &&
          categorySnapshot.schemaVersion == SnapshotCacheService.currentSchemaVersion) {
        final List raw = categorySnapshot.data as List? ?? [];
        _categories = raw
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
        _categoriesFetchedAt = categorySnapshot.savedAt;
      }
      _rebuildDisplay();
      if (_categories.isNotEmpty || _transactions.isNotEmpty) {
        notifyListeners();
      }
    } catch (e) {
      if (kDebugMode) debugPrint("Error loading cached transaction data: $e");
    }
  }

  Future<void> _loadCachedMonth() async {
    final owner = _apiService.currentUserId;
    if (owner == null) return;
    final year = _selectedYear, month = _selectedMonth;
    try {
      final snapshot = await SnapshotCacheService.readMonth(
        userId: owner,
        resource: _transactionsCacheResource,
        year: year,
        month: month,
      );
      if (_disposed || owner != _apiService.currentUserId ||
          year != _selectedYear || month != _selectedMonth ||
          _lastUpdatedAt != null || snapshot == null) return;
      final raw = snapshot.data['transactions'] as List;
      _monthRows = raw.map((e) =>
          TransactionModel.fromJson(e as Map<String, dynamic>)).toList();
      _lastUpdatedAt = snapshot.savedAt;
      _showSavedRows();
      // Only a successful first page should enable pagination.
      if (!_isLoading) _hasMore = false;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) debugPrint('Unable to read saved month: $e');
    }
  }

  void _showSavedRows() {
    _serverTransactions = _monthRows.where(_matchesCurrentView).toList();
    _rebuildDisplay();
    if (_transactions.isNotEmpty) _errorMessage = null;
  }

  Future<void> _saveCachedCategories() async {
    try {
      final userId = _apiService.currentUserId;
      if (userId == null) return;
      await SnapshotCacheService.write(
        userId: userId,
        resource: _categoriesCacheResource,
        data: _categories.map((c) => c.toJson()).toList(),
      );
    } catch (e) {
      if (kDebugMode) debugPrint("Error saving cached categories: $e");
    }
  }

  Future<void> _saveCachedTransactions() =>
      _writeMonth(_selectedYear, _selectedMonth, _monthRows, _lastUpdatedAt);

  Future<void> _writeMonth(int year, int month, List<TransactionModel> rows,
      DateTime? confirmedAt) async {
    try {
      final userId = _apiService.currentUserId;
      if (_disposed || userId == null) return;
      await SnapshotCacheService.write(
        userId: userId,
        resource: SnapshotCacheService.monthKey(_transactionsCacheResource, year, month),
        savedAt: confirmedAt,
        data: {
          'year': year,
          'month': month,
          // A queued item must never become a confirmed snapshot row.
          'transactions': rows.map((t) => t.toJson()).toList(),
        },
      );
    } catch (e) {
      if (kDebugMode) debugPrint("Error saving cached transactions: $e");
    }
  }

  // Clear filters
  void clearFilters() {
    selectedType = null;
    selectedCategoryId = null;
    startDate = null;
    endDate = null;
    minAmount = null;
    maxAmount = null;
    searchQuery = "";
    _currentPage = 0;
    _hasMore = true;
    notifyListeners();
  }

  // Fetch categories list (for selection drop-downs)
  Future<void> fetchCategories({bool force = false}) async {
    if (_isCategoriesLoading || _disposed) return;
    final owner = _apiService.currentUserId;
    if (!force &&
        _categories.isNotEmpty &&
        _categoriesFetchedAt != null &&
        DateTime.now().difference(_categoriesFetchedAt!) < _categoryFreshness) {
      return;
    }
    _isCategoriesLoading = true;
    notifyListeners();
    try {
      final response = await _apiService.get('/categories');
      if (_disposed || owner != _apiService.currentUserId) return;
      if (response.statusCode == 200) {
        final List raw = jsonDecode(response.body) as List? ?? [];
        _categories = raw
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
        _categoriesFetchedAt = DateTime.now();
        await _saveCachedCategories();
      } else {
        bool isOfflineFallback = false;
        if (response.statusCode >= 500) {
          try {
            final errBody = jsonDecode(response.body) as Map<String, dynamic>;
            if (errBody['isOffline'] == true || errBody['isTimeout'] == true) {
              isOfflineFallback = true;
            }
          } catch (_) {}
        }
        if (isOfflineFallback && _categories.isNotEmpty) {
          if (kDebugMode) {
            debugPrint(
                "Using cached categories due to network timeout/offline");
          }
        } else {
          if (kDebugMode) {
            debugPrint("Failed to fetch categories: ${response.statusCode}");
          }
        }
      }
    } catch (e) {
      if (_categories.isNotEmpty) {
        if (kDebugMode) {
          debugPrint(
              "Network error fetching categories (fallback to cache): $e");
        }
      } else {
        if (kDebugMode) debugPrint("Error fetching categories: $e");
      }
    } finally {
      _isCategoriesLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  // Create Category
  Future<bool> createCategory(String name, TransactionType type,
      {String? iconKey, String? colorKey}) async {
    _actionErrorMessage = null;
    try {
      final body = <String, dynamic>{
        'name': name,
        'type': type.toString().split('.').last,
      };
      if (iconKey != null) body['iconKey'] = iconKey;
      if (colorKey != null) body['colorKey'] = colorKey;

      final response = await _apiService.post('/categories', body);
      if (response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final newCategory = CategoryModel.fromJson(data);
        _categories.removeWhere((c) => c.id == newCategory.id);
        _categories.add(newCategory);
        notifyListeners();
        await _saveCachedCategories();
        return true;
      }
      _actionErrorMessage = _serverMessage(response, "Could not create the category");
    } catch (e) {
      _actionErrorMessage = "Could not create the category: $e";
      if (kDebugMode) debugPrint("Error creating category: $e");
    }
    notifyListeners();
    return false;
  }

  // Update Category
  Future<bool> updateCategory(int id, String name, TransactionType type,
      {String? iconKey, String? colorKey}) async {
    _actionErrorMessage = null;
    try {
      final body = <String, dynamic>{
        'name': name,
        'type': type.toString().split('.').last,
      };
      if (iconKey != null) body['iconKey'] = iconKey;
      if (colorKey != null) body['colorKey'] = colorKey;

      final response = await _apiService.put('/categories/$id', body);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final updatedCategory = CategoryModel.fromJson(data);
        final index = _categories.indexWhere((c) => c.id == id);
        if (index != -1) {
          _categories[index] = updatedCategory;
        }
        notifyListeners();
        await _saveCachedCategories();
        return true;
      }
      _actionErrorMessage = _serverMessage(response, "Could not update the category");
    } catch (e) {
      _actionErrorMessage = "Could not update the category: $e";
      if (kDebugMode) debugPrint("Error updating category: $e");
    }
    notifyListeners();
    return false;
  }

  // Delete Category
  Future<bool> deleteCategory(int id) async {
    _actionErrorMessage = null;
    try {
      final response = await _apiService.delete('/categories/$id');
      if (response.statusCode == 204) {
        _categories.removeWhere((c) => c.id == id);
        notifyListeners();
        await _saveCachedCategories();
        return true;
      }
      _actionErrorMessage = _serverMessage(response, "Could not delete the category");
    } catch (e) {
      _actionErrorMessage = "Could not delete the category: $e";
      if (kDebugMode) debugPrint("Error deleting category: $e");
    }
    notifyListeners();
    return false;
  }

  Future<void> ensureTransactions() async {
    if (_isLoading || _disposed) return;
    final last = _lastNetworkRead;
    if (last != null && _listNotice == null && !_isOffline &&
        DateTime.now().difference(last) < const Duration(seconds: 30)) return;
    await fetchTransactions(refresh: true);
  }

  void _listUnavailable({bool offline = false, bool busy = false}) {
    _hasMore = false;
    if (offline) _isOffline = true;
    if (_currentPage == 0) _showSavedRows();
    if (busy) {
      _listNotice = 'Aureli is busy. Try again shortly.';
    } else if (offline) {
      _listNotice = _lastUpdatedAt == null
          ? 'Connect to download this month’s transactions.'
          : 'Offline · Only downloaded transactions are available.';
    } else {
      _listNotice = 'Couldn’t refresh transactions. Please try again.';
    }
    _errorMessage = _transactions.isEmpty ? _listNotice : null;
  }

  // Fetch transactions with pagination
  Future<void> fetchTransactions({bool refresh = false}) async {
    // A refresh supersedes any in-flight request (its response is discarded below via
    // the generation check); only pagination requests are dropped while loading.
    if (_isLoading && !refresh) return;
    if (refresh) {
      _currentPage = 0;
      _hasMore = true;
    }
    if (!_hasMore) return;

    if (_disposed) return;
    _isLoading = true;
    final requestGeneration = ++_transactionRequestGeneration;
    final owner = _apiService.currentUserId;
    bool active() => !_disposed && requestGeneration == _transactionRequestGeneration &&
        owner == _apiService.currentUserId;
    _errorMessage = _listNotice = null;
    if (refresh) _showSavedRows();
    notifyListeners();

    try {
      if (owner != null) await _waitForSnapshot();
      if (!active()) return;
      if (_networkAvailable == false) {
        _listUnavailable(offline: true);
        return;
      }
      if (refresh) {
        // Reconcile the previously downloaded depth in one request. Keep
        // the page size fixed for subsequent pages of this query.
        _pageSize = hasActiveFilters ? 50 : _monthRows.length.clamp(50, 2000).toInt();
      }
      final queryParams = _buildQueryParams();
      final response =
          await _apiService.get('/transactions', queryParams: queryParams);

      // Ignore responses (including errors) from requests superseded by a newer one.
      if (!active()) return;

      if (response.statusCode == 200) {
        final Map<String, dynamic> data =
            jsonDecode(response.body) as Map<String, dynamic>;
        final List content = data['content'] as List? ?? [];
        final bool lastPage = data['last'] as bool? ?? true;

        final newTransactions = content
            .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
            .toList();

        // Re-read the queue so not-yet-synced items are layered on top of the fresh list.
        // Read before assigning, then re-check the generation: no await may sit between
        // the check and the assignment or a superseded response could overwrite newer data.
        final queued = await _readQueueSafely();
        if (!active()) return;

        if (_currentPage == 0) {
          _serverTransactions = newTransactions;
        } else {
          _serverTransactions.addAll(newTransactions);
        }
        _pendingEntries = queued;
        _rebuildDisplay();
        _isOffline = false;
        _lastNetworkRead = DateTime.now();
        if (!hasActiveFilters) {
          _lastUpdatedAt = _lastNetworkRead;
          _monthRows = List.of(_serverTransactions);
        }
        _hasMore = !lastPage;
        _currentPage++;

        if (!hasActiveFilters) {
          await _saveCachedTransactions();
          if (refresh && _syncInFlight == null && queued.isNotEmpty) {
            unawaited(syncOfflineQueue());
          }
        }
      } else {
        _listUnavailable(
          offline: isConnectivityFailure(response),
          busy: response.statusCode == 429,
        );
      }
    } catch (_) {
      if (active()) _listUnavailable();
    } finally {
      if (!_disposed && requestGeneration == _transactionRequestGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _refreshAfterCreate() async {
    try {
      await fetchTransactions(refresh: true);
    } catch (e) {
      if (kDebugMode) debugPrint('Refresh after save failed: $e');
    }
  }

  // Create transaction
  Future<TransactionCreateResult> createTransaction({
    required TransactionType type,
    required int categoryId,
    required double amount,
    required DateTime date,
    required PaymentMethod paymentMethod,
    String? note,
    bool? isSavingsEnabled,
    double? savingsRate,
  }) async {
    _isActionLoading = true;
    _actionErrorMessage = null;
    notifyListeners();
    try {
      final body = <String, dynamic>{
        'type': type.toString().split('.').last,
        'categoryId': categoryId,
        'amount': amount,
        'transactionDate':
            "${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}",
        'paymentMethod': paymentMethod.toString().split('.').last,
        'note': note,
      };
      if (isSavingsEnabled != null) body['isSavingsEnabled'] = isSavingsEnabled;
      if (savingsRate != null) body['savingsRate'] = savingsRate;

      final owner = _apiService.currentUserId;
      // Retain the exact request on ambiguous failures, including a retry
      // from the same form after a failed secure-storage write.
      final previous = _unconfirmedCreate;
      if (owner == _unconfirmedOwner && previous != null &&
          mapEquals(body, Map<String, dynamic>.of(previous)..remove('clientRequestId'))) {
        body['clientRequestId'] = previous['clientRequestId'];
      } else {
        body['clientRequestId'] = _generateClientRequestId();
      }
      _unconfirmedCreate = body;
      _unconfirmedOwner = owner;
      if (_networkAvailable == false) {
        _isOffline = true;
        return TransactionCreateResult.networkError;
      }
      final response = await _apiService.post('/transactions', body);
      if (_disposed || owner != _apiService.currentUserId) {
        return TransactionCreateResult.failed;
      }
      if (response.statusCode == 201) {
        _isOffline = false;
        _unconfirmedCreate = null;
        // A 201 is final. Keep its receipt visible even if the list refresh
        // fails, and do not hold the form open for a second network trip.
        await _waitForSnapshot();
        if (_disposed || owner != _apiService.currentUserId) {
          return TransactionCreateResult.success;
        }
        final received = await _applyReceipt(null, response);
        if (_disposed || owner != _apiService.currentUserId) {
          return TransactionCreateResult.success;
        }
        if (received) {
          unawaited(_refreshAfterCreate());
        } else {
          // Legacy responses without the saved row need a read to display it.
          await _refreshAfterCreate();
        }
        try {
          onFinancialDataChanged?.call();
        } catch (e) {
          if (kDebugMode) debugPrint("Summary refresh after create failed: $e");
        }
        return TransactionCreateResult.success;
      }

      if (isConnectivityFailure(response) ||
          const {408, 429, 502, 503, 504}.contains(response.statusCode)) {
        _isOffline = isConnectivityFailure(response);
        return TransactionCreateResult.networkError;
      }
      _unconfirmedCreate = null;
      _actionErrorMessage = _serverMessage(response, 'Could not save this transaction');
    } catch (e) {
      _isOffline = true;
      return TransactionCreateResult.networkError;
    } finally {
      _isActionLoading = false;
      if (!_disposed) notifyListeners();
    }
    return TransactionCreateResult.failed;
  }

  Future<void> saveTransactionOffline({
    required TransactionType type,
    required int categoryId,
    required double amount,
    required DateTime date,
    required PaymentMethod paymentMethod,
    String? note,
    bool? isSavingsEnabled,
    double? savingsRate,
  }) async {
    final body = <String, dynamic>{
      'type': type.toString().split('.').last,
      'categoryId': categoryId,
      'amount': amount,
      'transactionDate':
          "${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}",
      'paymentMethod': paymentMethod.toString().split('.').last,
      'note': note,
    };
    if (isSavingsEnabled != null) body['isSavingsEnabled'] = isSavingsEnabled;
    if (savingsRate != null) body['savingsRate'] = savingsRate;

    final owner = _apiService.currentUserId;
    final previous = _unconfirmedCreate;
    if (owner == null || (previous != null && owner != _unconfirmedOwner)) {
      throw const OfflineStorageException();
    }
    final requestId = previous != null &&
            mapEquals(body, Map<String, dynamic>.of(previous)..remove('clientRequestId'))
        ? previous['clientRequestId']
        : _generateClientRequestId();
    body['clientRequestId'] = requestId;
    _unconfirmedCreate = Map.of(body);
    _unconfirmedOwner = owner;
    await queueLastCreate();
  }

  /// Persist exactly what was submitted, including its original request ID.
  /// Never rebuild it from form fields that may have changed during the POST.
  Future<void> queueLastCreate() async {
    final owner = _apiService.currentUserId;
    final request = _unconfirmedCreate;
    if (owner == null || owner != _unconfirmedOwner || request == null || _disposed) {
      throw const OfflineStorageException();
    }
    final body = {...request, 'ownerUid': owner};
    try {
      await OfflineQueueService.enqueueTransaction(body);
    } on OfflineStorageException {
      _storageUnavailable = true;
      if (!_disposed) notifyListeners();
      rethrow;
    }
    _unconfirmedCreate = null;
    await _loadPendingFromQueue();
    // Connectivity can return during the storage write, or
    // without an interface change (e.g. Wi-Fi regains internet access).
    if (_disposed || _apiService.currentUserId != owner) return;
    if (_networkAvailable == true) {
      unawaited(syncNow());
    } else {
      _scheduleRetry();
    }
  }

  /// Drops a not-yet-synced transaction from the offline queue (e.g. one the server keeps
  /// rejecting). Only pending items (negative local ids) can be discarded this way.
  Future<void> discardPendingTransaction(int localId) async {
    if (!_pendingEntries.any((e) => e['id'] == localId)) return;
    try {
      await OfflineQueueService.removeTransaction(localId);
    } on OfflineStorageException {
      _storageUnavailable = true;
      if (!_disposed) notifyListeners();
      return;
    }
    await _loadPendingFromQueue();
    if (!_storageUnavailable && _pendingEntries.isEmpty) _retryTimer?.cancel();
  }

  // One worker owns both replay and reconciliation. A second trigger waits
  // for the same worker instead of starting a concurrent, possibly stale GET.
  Future<bool> syncOfflineQueue({bool ignoreBackoff = false}) {
    if (_disposed || _apiService.currentUserId == null) return Future.value(false);
    final active = _syncInFlight;
    if (active != null) {
      _syncRequestedAgain = true;
      _syncAgainIgnoresBackoff |= ignoreBackoff;
      return active;
    }
    // A refresh during backoff must not move the retry deadline. Keep a
    // single timer until the queue drains, even across repeated refreshes.
    return _syncInFlight = _runSync(ignoreBackoff).whenComplete(() {
      _syncInFlight = null;
      if (_syncRequestedAgain && !_disposed) {
        final force = _syncAgainIgnoresBackoff;
        _syncRequestedAgain = _syncAgainIgnoresBackoff = false;
        unawaited(syncOfflineQueue(ignoreBackoff: force));
      }
    });
  }

  Future<bool> _runSync(bool force) async {
    final owner = _apiService.currentUserId;
    bool active() => !_disposed && owner == _apiService.currentUserId;
    var synced = false;
    var transient = false;
    final attempted = <int>{};
    try {
      while (active()) {
        final queue = await _readQueue();
        var progressed = false;
        for (final tx in queue) {
          if (!active()) return false;
          final id = (tx['id'] as num?)?.toInt();
          if (id == null || attempted.contains(id)) continue;
          final next = DateTime.tryParse(tx['nextAttemptAt'] as String? ?? '');
          if (!force && next != null && next.isAfter(DateTime.now())) continue;
          attempted.add(id);
          final body = Map<String, dynamic>.of(tx)
            ..removeWhere((key, _) => const {
              'id', 'isPendingOffline', 'queueId', 'attempts', 'nextAttemptAt',
              'queuedAt', 'ownerUid',
            }.contains(key));

          final http.Response response;
          try {
            response = await _apiService.post('/transactions', body);
          } catch (_) {
            // A transport exception is not a server rejection.
            transient = _isOffline = true;
            break;
          }
          if (!active()) return false;
          if (response.statusCode == 201) {
            await OfflineQueueService.removeTransaction(id);
            if (!active()) return false;
            await _waitForSnapshot();
            if (!active()) return false;
            await _applyReceipt(id, response);
            synced = progressed = true;
            _isOffline = false;
          } else if (_isTransientFailure(response)) {
            transient = true;
            if (isConnectivityFailure(response)) _isOffline = true;
            break;
          } else {
            await OfflineQueueService.recordFailure(id);
          }
        }

        if (_syncRequestedAgain) {
          force |= _syncAgainIgnoresBackoff;
          _syncRequestedAgain = _syncAgainIgnoresBackoff = false;
          attempted.clear();
          transient = false;
          continue;
        }
        if (transient || !progressed) break;
      }
      if (!active()) return false;
      await _loadPendingFromQueue();
    } on OfflineStorageException {
      _storageUnavailable = true;
      if (active()) notifyListeners();
    }
    if (!active()) return false;
    if (transient || _storageUnavailable || _pendingEntries.isNotEmpty) {
      _scheduleRetry();
    } else {
      _retryTimer?.cancel();
    }
    if (synced) {
      onFinancialDataChanged?.call();
      await fetchTransactions(refresh: true);
      if (_pendingEntries.isNotEmpty && active()) _scheduleRetry();
    }
    return synced;
  }

  // A receipt belongs to its transaction date, even if the user is
  // browsing a different month when a queued save finishes.
  Future<bool> _applyReceipt(int? localId, http.Response response) async {
    var received = false;
    if (localId != null) _pendingEntries.removeWhere((row) => row['id'] == localId);
    try {
      final saved = TransactionModel.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>);
      await _recordChange(saved.id, saved: saved);
      received = true;
    } catch (_) {
      // Older servers may omit the response body. Refresh below in that case.
    }
    _rebuildDisplay();
    _errorMessage = null;
    return received;
  }

  Future<void> _recordChange(int id, {TransactionModel? saved}) async {
    final owner = _apiService.currentUserId;
    final dates = <DateTime>{
      for (final t in [..._monthRows, ..._serverTransactions])
        if (t.id == id) DateTime(t.transactionDate.year, t.transactionDate.month),
      if (saved != null) DateTime(saved.transactionDate.year, saved.transactionDate.month),
    };
    // Supersede a list read issued before the server committed this change.
    _transactionRequestGeneration++;
    _isLoading = false;
    _serverTransactions.removeWhere((t) => t.id == id);
    if (saved != null && _matchesCurrentView(saved)) _serverTransactions.insert(0, saved);
    _rebuildDisplay();
    if (owner == null) return;
    for (final date in dates) {
      if (_disposed || _apiService.currentUserId != owner) return;
      final year = date.year, month = date.month;
      final visible = _selectedYear == year && _selectedMonth == month;
      final other = visible ? null : await SnapshotCacheService.readMonth(
        userId: owner,
        resource: _transactionsCacheResource,
        year: year,
        month: month,
      );
      if (_disposed || _apiService.currentUserId != owner) return;
      final rows = visible ? _monthRows :
          ((other?.data['transactions'] as List?) ?? [])
              .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>)).toList();
      rows.removeWhere((t) => t.id == id);
      if (saved != null && saved.transactionDate.year == year &&
          saved.transactionDate.month == month) {
        final index = rows.indexWhere((t) => !t.transactionDate.isAfter(saved.transactionDate));
        rows.insert(index < 0 ? rows.length : index, saved);
      }
      // Changing one row does not make an older snapshot fully current.
      await _writeMonth(year, month, rows, visible ? _lastUpdatedAt : other?.savedAt);
    }
  }

  /// Connection dropped, timed out, or a gateway/rate-limit/auth hiccup: nothing is wrong
  /// with the queued transaction itself.
  bool _isTransientFailure(http.Response response) {
    const transientStatuses = {401, 408, 429, 502, 503, 504};
    return transientStatuses.contains(response.statusCode) ||
        isConnectivityFailure(response);
  }

  void _scheduleRetry() {
    if (_disposed || (_retryTimer?.isActive ?? false)) return;
    _retryTimer = Timer(retryDelay, () {
      // A running pass schedules its own follow-up if it still has work.
      if (_syncInFlight == null) unawaited(syncOfflineQueue());
    });
  }

  /// The network came back: replay the queue, and if that did not already refresh the
  /// list, refresh it so stale cached data is replaced.
  Future<void> onConnectivityRestored() async {
    final refreshed = await syncOfflineQueue(ignoreBackoff: true);
    if (!refreshed && !_disposed && _pendingEntries.isEmpty) {
      await Future.wait([fetchTransactions(refresh: true), fetchCategories()]);
      if (!_disposed && !_isOffline && _listNotice == null) onFinancialDataChanged?.call();
    }
  }

  /// Sync right now, ignoring retry backoff (e.g. the user tapped "Sync now").
  Future<void> syncNow() => syncOfflineQueue(ignoreBackoff: true);

  /// The app returned to the foreground: flush anything still queued.
  Future<void> onAppResumed() async {
    if (_isOffline && _networkAvailable != false && !_isLoading) {
      await onConnectivityRestored();
    } else {
      await syncNow();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivitySubscription?.cancel();
    _serverSubscription?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }

  String _generateClientRequestId() {
    final random = Random.secure();
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final suffix = List<String>.generate(
      16,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    return '$timestamp-$suffix';
  }

  /// Why the last edit/delete failed. Kept apart from [errorMessage] because that one
  /// replaces the whole transaction list on screen.
  String? get actionErrorMessage => _actionErrorMessage;

  String _serverMessage(http.Response response, String fallback) {
    if (response.statusCode == 429) return 'Aureli is busy. Try again shortly.';
    final connectivity = connectivityFailureMessage(response);
    if (connectivity != null) return connectivity;
    try {
      final body = jsonDecode(response.body);
      if (body is Map && body['message'] is String) {
        return body['message'] as String;
      }
    } catch (_) {}
    return "$fallback (code ${response.statusCode})";
  }

  /// Edits a transaction that already exists on the server. This is a full replacement
  /// on the backend, so every field is sent; for income the savings settings must be
  /// passed too or the server would silently re-enable savings.
  ///
  /// Needs the server (not queued offline): a failure leaves the transaction untouched
  /// and explains why in [actionErrorMessage].
  Future<bool> updateTransaction(
    int id, {
    required TransactionType type,
    required int categoryId,
    required double amount,
    required DateTime date,
    required PaymentMethod paymentMethod,
    String? note,
    bool? isSavingsEnabled,
    double? savingsRate,
  }) async {
    _actionErrorMessage = null;
    if (id <= 0) {
      _actionErrorMessage =
          "This transaction hasn't synced yet. Wait for it to sync, or discard it and add it again.";
      notifyListeners();
      return false;
    }
    _isActionLoading = true;
    notifyListeners();
    try {
      final body = <String, dynamic>{
        'type': type.toString().split('.').last,
        'categoryId': categoryId,
        'amount': amount,
        'transactionDate':
            "${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}",
        'paymentMethod': paymentMethod.toString().split('.').last,
        'note': note,
      };
      if (type == TransactionType.INCOME) {
        if (isSavingsEnabled != null) body['isSavingsEnabled'] = isSavingsEnabled;
        if (savingsRate != null && isSavingsEnabled != false) {
          body['savingsRate'] = savingsRate;
        }
      }
      final response = await _apiService.put('/transactions/$id', body);

      if (response.statusCode == 200) {
        _isOffline = false;
        await _applyReceipt(null, response);
        await fetchTransactions(refresh: true);
        onFinancialDataChanged?.call();
        return true;
      }
      if (isConnectivityFailure(response)) _isOffline = true;
      _actionErrorMessage = _serverMessage(response, "Update failed");
    } catch (e) {
      _actionErrorMessage = "Update failed: $e";
    } finally {
      _isActionLoading = false;
      if (!_disposed) notifyListeners();
    }
    return false;
  }

  /// Deletes a transaction that exists on the server. Needs the server; a failure leaves
  /// it in place and explains why in [actionErrorMessage]. (Pending items are removed
  /// with [discardPendingTransaction].)
  Future<bool> deleteTransaction(int id) async {
    _actionErrorMessage = null;
    if (id <= 0) {
      _actionErrorMessage =
          "This transaction hasn't synced yet. Discard it instead.";
      notifyListeners();
      return false;
    }
    _isActionLoading = true;
    notifyListeners();
    try {
      final response = await _apiService.delete('/transactions/$id');
      // 404: it is already gone (e.g. deleted on another device) - the goal is met.
      if (response.statusCode == 204 ||
          response.statusCode == 200 ||
          response.statusCode == 404) {
        _isOffline = false;
        try {
          await _recordChange(id);
        } catch (_) {
          // The server has already confirmed the deletion.
        }
        await fetchTransactions(refresh: true);
        onFinancialDataChanged?.call();
        return true;
      }
      if (isConnectivityFailure(response)) _isOffline = true;
      _actionErrorMessage = _serverMessage(response, "Delete failed");
    } catch (e) {
      _actionErrorMessage = "Delete failed: $e";
    } finally {
      _isActionLoading = false;
      if (!_disposed) notifyListeners();
    }
    return false;
  }

  // Fetch CSV export text
  Future<String?> exportCsv() async {
    try {
      final queryParams = _buildQueryParams();
      // Remove page params for full export
      queryParams.remove('page');
      queryParams.remove('size');
      queryParams.remove('sort');

      final response = await _apiService.get('/transactions/export',
          queryParams: queryParams);
      if (response.statusCode == 200) {
        return response.body;
      }
    } catch (e) {
      if (kDebugMode) debugPrint("CSV Export error: $e");
    }
    return null;
  }

  Map<String, String> _buildQueryParams() {
    final Map<String, String> params = {
      'page': _currentPage.toString(),
      'size': _pageSize.toString(),
      'sort': 'transactionDate,desc',
    };

    if (selectedType != null) {
      params['type'] = selectedType.toString().split('.').last;
    }
    if (selectedCategoryId != null) {
      params['categoryId'] = selectedCategoryId.toString();
    }

    if (startDate != null) {
      params['startDate'] =
          "${startDate!.year.toString().padLeft(4, '0')}-${startDate!.month.toString().padLeft(2, '0')}-${startDate!.day.toString().padLeft(2, '0')}";
    } else {
      final start = DateTime(_selectedYear, _selectedMonth, 1);
      params['startDate'] =
          "${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}";
    }

    if (endDate != null) {
      params['endDate'] =
          "${endDate!.year.toString().padLeft(4, '0')}-${endDate!.month.toString().padLeft(2, '0')}-${endDate!.day.toString().padLeft(2, '0')}";
    } else {
      final end = DateTime(_selectedYear, _selectedMonth + 1, 0);
      params['endDate'] =
          "${end.year.toString().padLeft(4, '0')}-${end.month.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}";
    }

    if (minAmount != null) {
      params['minAmount'] = minAmount.toString();
    }
    if (maxAmount != null) {
      params['maxAmount'] = maxAmount.toString();
    }
    if (searchQuery.isNotEmpty) {
      params['search'] = searchQuery;
    }

    return params;
  }
}
