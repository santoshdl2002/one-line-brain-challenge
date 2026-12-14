import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'store.dart';

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

/// Thin REST client for the Django backend (/api/v1). All online features are
/// optional: callers catch [ApiException] and fall back to offline behaviour.
class Api {
  final AppStore store;
  Api(this.store);
  static const _timeout = Duration(seconds: 8);

  Future<void> ensureAuth() async {
    if (store.token != null) return;
    final r = await _send('POST', '/auth/guest/', {'device_id': store.deviceId, 'nickname': store.nickname}, auth: false);
    await store.setAuth(r['token'] as String, (r['profile'] as Map)['nickname'] as String);
  }

  Future<dynamic> get(String path) async {
    await ensureAuth();
    return _send('GET', path, null);
  }

  Future<dynamic> post(String path, Object body) async {
    await ensureAuth();
    return _send('POST', path, body);
  }

  Future<dynamic> patch(String path, Object body) async {
    await ensureAuth();
    return _send('PATCH', path, body);
  }

  Future<dynamic> _send(String method, String path, Object? body, {bool auth = true, bool retried = false}) async {
    final uri = Uri.parse('${store.apiUrl}$path');
    final headers = {
      'Content-Type': 'application/json',
      if (auth && store.token != null) 'Authorization': 'Token ${store.token}',
    };
    http.Response res;
    try {
      final req = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) req.body = jsonEncode(body);
      res = await http.Response.fromStream(await req.send().timeout(_timeout));
    } on TimeoutException {
      throw ApiException('Server timed out');
    } catch (_) {
      throw ApiException('You are offline or the server is unreachable');
    }
    if (res.statusCode == 401 && auth && !retried) {
      store.token = null;
      await ensureAuth();
      return _send(method, path, body, retried: true);
    }
    final data = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode >= 400 && res.statusCode != 422) {
      final msg = data is Map && data['error'] is Map ? data['error']['message'] : 'Server error ${res.statusCode}';
      throw ApiException('$msg');
    }
    return data;
  }

  /// Upload queued completion events with their idempotency keys. Accepted and
  /// rejected events are both final and leave the queue; failures are retried later.
  Future<int> syncPending() async {
    if (store.pending.isEmpty) return 0;
    final batch = store.pending.take(100).toList();
    final r = await post('/progress/sync/', {'events': batch});
    final done = <String>{for (final e in (r['results'] as List)) e['event_id'] as String};
    await store.removePending(done);
    return done.length;
  }
}
