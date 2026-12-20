import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import 'auth.dart';

class ApiError implements Exception {
  ApiError(this.status, this.code);
  final int status;
  final String code;
  bool get offline => status == 0;
  @override
  String toString() => 'ApiError($status, $code)';
}

class Api {
  Api(this.auth, {http.Client? client}) : _http = client ?? http.Client();
  final CognitoAuth auth;
  final http.Client _http;

  Future<dynamic> _send(String method, String path, {Object? body, Duration timeout = const Duration(seconds: 25)}) async {
    final token = await auth.accessToken();
    final req = http.Request(method, Uri.parse('${Config.apiBase}$path'))
      ..headers['authorization'] = 'Bearer $token'
      ..headers['content-type'] = 'application/json';
    if (body != null) req.body = jsonEncode(body);
    http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(req).timeout(timeout));
    } catch (_) {
      throw ApiError(0, 'offline');
    }
    final data = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode >= 400) {
      throw ApiError(res.statusCode, (data is Map ? data['error'] : null)?.toString() ?? 'error');
    }
    return data;
  }

  Future<Map<String, dynamic>> sync() async => (await _send('GET', '/v1/sync')) as Map<String, dynamic>;

  Future<Map<String, dynamic>> putProfile(Map<String, dynamic> p) async =>
      ((await _send('PUT', '/v1/me', body: p)) as Map<String, dynamic>)['profile'] as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> list(String col) async {
    final r = (await _send('GET', '/v1/items/$col')) as Map<String, dynamic>;
    return (r['items'] as List).cast<Map<String, dynamic>>();
  }

  Future<void> put(String col, Map<String, dynamic> item) => _send('PUT', '/v1/items/$col/${item['id']}', body: item);

  Future<void> remove(String col, String id) => _send('DELETE', '/v1/items/$col/$id');

  Future<Map<String, dynamic>> chat(List<Map<String, String>> messages) async =>
      (await _send('POST', '/v1/chat', body: {'messages': messages}, timeout: const Duration(seconds: 115)))
          as Map<String, dynamic>;

  Future<void> deleteAccount() => _send('DELETE', '/v1/me');
}
