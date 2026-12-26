import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import 'api_metrics.dart';

class ApiService {
  final AuthGateway _authService;
  final http.Client _client;
  final ApiMetrics metrics = ApiMetrics();

  // Quota is per account across endpoints, including writes.
  final Map<String?, DateTime> _nextRequestAt = {};
  final Map<String?, int> _throttleLevel = {};

  // A sleeping Render free-tier container can take about a minute and a half to answer
  // its first request, so the wake-up ping gets a longer window than normal requests.
  static const Duration _warmUpTimeout = Duration(seconds: 100);
  bool _serverWarm = false;
  Future<void>? _warmUp;
  final _serverReady = StreamController<void>.broadcast();
  Stream<void> get serverReady => _serverReady.stream;

  // In-flight GET request deduplication cache to minimize redundant mobile bandwidth consumption
  final Map<String, Future<http.Response>> _inFlightGetRequests = {};

  // Base URL pointing to Render Spring Boot backend.
  // Override at build time: flutter run --dart-define=BASE_URL=https://your-server.com/api/v1
  static const String _defaultBaseUrl = 'https://aureli-9twx.onrender.com/api/v1';
  static String get baseUrl => const String.fromEnvironment('BASE_URL', defaultValue: _defaultBaseUrl);
  static String get _rootUrl => baseUrl.replaceAll('/api/v1', '/api');

  ApiService(this._authService, {http.Client? client})
      : _client = client ?? http.Client();

  String? get currentUserId => _authService.currentUser?.uid;

  /// Pings the health endpoint so a sleeping Render free-tier container starts waking up.
  /// Only one ping is in flight. Requests share a brief wait and a late
  /// health response lets the app recover after a cold-start timeout.
  void wakeUpServer() {
    if (_serverWarm || _warmUp != null) return;
    try {
      final uri = Uri.parse('$_rootUrl/health');
      _warmUp = _client.get(uri).timeout(_warmUpTimeout).then((response) {
        _serverWarm = response.statusCode < 500;
        if (response.statusCode == 200) _serverReady.add(null);
        if (kDebugMode) debugPrint("ApiService: Server warm-up responded with ${response.statusCode}");
      }).catchError((e) {
        if (kDebugMode) debugPrint("ApiService: Server warm-up ping: $e");
      }).whenComplete(() {
        // A failed ping must not block later requests; the next one tries again.
        _warmUp = null;
      });
    } catch (_) {
      _warmUp = null;
    }
  }

  /// The server may have gone back to sleep (timeout or gateway error): forget that it
  /// was warm and ping again.
  void _markServerCold() {
    _serverWarm = false;
    wakeUpServer();
  }

  /// Waits for the wake-up ping before sending a request, so requests made during a cold
  /// start all queue behind one ping rather than each timing out separately.
  Future<void> _awaitServer() async {
    if (_serverWarm) return;
    wakeUpServer();
    // Take the future now: it is cleared once a failed ping completes, but every request
    // already waiting keeps its own reference. It is only null if no ping could be started,
    // in which case there is nothing to wait for.
    final pending = _warmUp;
    if (pending != null) {
      // Health can lag behind the API. Do not add its entire timeout to
      // the request timeout. The shared ping can finish in the background.
      await pending.timeout(const Duration(seconds: 1), onTimeout: () {});
    }
  }

  /// Optimized headers with explicit gzip/deflate compression support
  Future<Map<String, String>> _getHeaders() async {
    final token = await _authService.getIdToken().timeout(const Duration(seconds: 8));
    return {
      'Content-Type': 'application/json; charset=UTF-8',
      'Accept': 'application/json',
      'Accept-Encoding': 'gzip, deflate',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  void _throttle(String? owner, http.Response response) {
    final now = DateTime.now();
    // Some HTTP clients preserve the server's original header casing.
    String? value;
    for (final header in response.headers.entries) {
      if (header.key.toLowerCase() == 'retry-after') {
        value = header.value.trim();
        break;
      }
    }
    final seconds = int.tryParse(value ?? '');
    DateTime? until;
    if (seconds != null && seconds >= 0) {
      until = now.add(Duration(seconds: seconds.clamp(1, 86400).toInt()));
    } else if (value != null) {
      try {
        until = HttpDate.parse(value);
      } on HttpException {
        // Missing or malformed hints use the same bounded backoff.
      }
    }
    final level = _throttleLevel[owner] ?? 0;
    if (until == null || !until.isAfter(now)) {
      until = now.add(Duration(seconds: 2 << level));
    }
    // Concurrent 429s belong to one window, not separate failed attempts.
    final previous = _nextRequestAt[owner];
    if (previous == null || !previous.isAfter(now)) {
      _throttleLevel[owner] = level < 4 ? level + 1 : level;
    }
    if (previous == null || previous.isBefore(until)) {
      _nextRequestAt[owner] = until;
    }
  }

  Future<http.Response> _executeWithRetry(
    Future<http.Response> Function(Map<String, String> headers) requestFn, {
    String methodName = 'REQUEST',
    Uri? uri,
  }) async {
    final owner = currentUserId;
    final path = uri?.path ?? '';
    final read = methodName == 'GET' && !path.endsWith('/export');
    final timeout = path.endsWith('/me')
        ? const Duration(seconds: 90)
        : methodName == 'POST' && path.endsWith('/transactions')
            ? const Duration(seconds: 10)
            : read ? const Duration(seconds: 18) : const Duration(seconds: 45);
    final waitUntil = DateTime.now().add(const Duration(seconds: 5));
    var refreshedToken = false;
    var retried = false;
    try {
      await _awaitServer();
      var headers = await _getHeaders();
      while (true) {
        if (owner != currentUserId) return http.Response('', 401);
        // Only short waits for reads. Fail writes promptly so the transaction
        // form can persist them with their original idempotency key.
        final next = _nextRequestAt[owner];
        if (next != null) {
          final wait = next.difference(DateTime.now());
          if (wait > Duration.zero) {
            if (!read || next.isAfter(waitUntil)) {
              return http.Response('{"message":"Please try again shortly."}', 429,
                  headers: {'retry-after': '${(wait.inMilliseconds ~/ 1000) + 1}'});
            }
            await Future<void>.delayed(wait);
            continue; // Recheck the account and any newer server deadline.
          }
          // Stagger simultaneous requests as the bucket starts refilling.
          if (wait > const Duration(seconds: -1)) {
            _nextRequestAt[owner] = DateTime.now().add(const Duration(seconds: 1));
          } else {
            _nextRequestAt.remove(owner);
          }
        }
        metrics.recordRequestAttempt();
        final response = await requestFn(headers).timeout(timeout);
        _logResponse(response);
        if (owner != currentUserId) return http.Response('', 401);
        if (response.statusCode == 401 && !refreshedToken) {
          refreshedToken = true;
          final token = await _authService.getIdToken(true)
              .timeout(const Duration(seconds: 8));
          if (token == null) return response;
          headers = {...headers, 'Authorization': 'Bearer $token'};
          metrics.recordRetry();
          continue;
        }
        if (response.statusCode == 429) {
          _throttle(owner, response);
          if (!read || retried || _nextRequestAt[owner]!.isAfter(waitUntil)) {
            return response;
          }
        } else if (read && !retried &&
            const {502, 503, 504}.contains(response.statusCode)) {
          _markServerCold();
          await Future<void>.delayed(const Duration(seconds: 2));
        } else {
          if (response.statusCode >= 200 && response.statusCode < 300) {
            _throttleLevel.remove(owner);
            // Never join a GET started before a successful write.
            if (methodName != 'GET') _inFlightGetRequests.clear();
          }
          return response;
        }
        retried = true;
        metrics.recordRetry();
      }
    } on TimeoutException {
      return http.Response(jsonEncode({'isTimeout': true}), 504);
    } on http.ClientException {
      return http.Response(jsonEncode({'isOffline': true}), 503);
    } on SocketException {
      return http.Response(jsonEncode({'isOffline': true}), 503);
    }
  }

  // GET Request helper with in-flight deduplication
  Future<http.Response> get(
    String path, {
    Map<String, String>? queryParams,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: queryParams);
    final requestKey = '${currentUserId ?? ''}:$uri';

    // If an identical GET request is currently traversing the network, coalesce to save bandwidth
    if (_inFlightGetRequests.containsKey(requestKey)) {
      metrics.recordInFlightGetHit();
      if (kDebugMode) debugPrint("ApiService: Coalescing redundant GET $uri");
      return _inFlightGetRequests[requestKey]!;
    }

    if (kDebugMode) debugPrint("ApiService GET $uri");
    final future = _executeWithRetry(
      (headers) => _client.get(uri, headers: headers),
      methodName: 'GET',
      uri: uri,
    );

    _inFlightGetRequests[requestKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightGetRequests[requestKey], future)) {
        _inFlightGetRequests.remove(requestKey);
      }
    }
  }

  // POST Request helper
  Future<http.Response> post(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse('$baseUrl$path');
    final jsonBody = jsonEncode(body);
    if (kDebugMode) debugPrint("ApiService POST $uri");
    return _executeWithRetry(
      (headers) => _client.post(uri, headers: headers, body: jsonBody),
      methodName: 'POST',
      uri: uri,
    );
  }

  // PUT Request helper
  Future<http.Response> put(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse('$baseUrl$path');
    final jsonBody = jsonEncode(body);
    if (kDebugMode) debugPrint("ApiService PUT $uri");
    return _executeWithRetry(
      (headers) => _client.put(uri, headers: headers, body: jsonBody),
      methodName: 'PUT',
      uri: uri,
    );
  }

  // PATCH Request helper
  Future<http.Response> patch(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse('$baseUrl$path');
    final jsonBody = jsonEncode(body);
    if (kDebugMode) debugPrint("ApiService PATCH $uri");
    return _executeWithRetry(
      (headers) => _client.patch(uri, headers: headers, body: jsonBody),
      methodName: 'PATCH',
      uri: uri,
    );
  }

  // DELETE Request helper
  Future<http.Response> delete(String path) async {
    final uri = Uri.parse('$baseUrl$path');
    if (kDebugMode) debugPrint("ApiService DELETE $uri");
    return _executeWithRetry(
      (headers) => _client.delete(uri, headers: headers),
      methodName: 'DELETE',
      uri: uri,
    );
  }

  void _logResponse(http.Response response) {
    metrics.recordResponseBytes(response.bodyBytes.length);
    if (kDebugMode) {
      debugPrint("ApiService Response ${response.statusCode} | Content-Length: ${response.body.length}");
    }
  }
}
