import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'token_store.dart';

/// Appels HTTP et session. Le jeton d'accès expiré est renouvelé sans que les écrans le voient.
class ApiClient {
  ApiClient(this.baseUrl, this._store, {http.Client? client}) : _http = client ?? http.Client();

  final String baseUrl;
  final TokenStore _store;
  final http.Client _http;
  final _expired = StreamController<void>.broadcast();
  Tokens? _tokens;
  Future<void>? _refreshing;

  /// Émis quand le serveur refuse définitivement la session.
  Stream<void> get sessionExpired => _expired.stream;

  Future<bool> restoreSession() async => (_tokens = await _store.read()) != null;

  Future<void> openSession(String path, Map<String, dynamic> body) async =>
      _save(_parse(_unwrap(await _request('POST', path, body, null))));

  Future<void> closeSession() async {
    final tokens = _tokens;
    await _save(null);
    if (tokens == null) return;
    try {
      await _request('POST', '/auth/logout', {'refreshToken': tokens.refresh}, null);
    } on ApiError {
      // Hors ligne, oublier le jeton suffit : il expirera côté serveur.
    }
  }

  Future<dynamic> call(String method, String path, {Object? body}) async {
    final used = _tokens;
    var response = await _request(method, path, body, used?.access);
    if (response.statusCode == 401 && used != null) {
      // Un autre appel a peut-être déjà renouvelé le jeton pendant que celui-ci attendait.
      if (_tokens == used) await _refresh();
      response = await _request(method, path, body, _tokens?.access);
    }
    return _unwrap(response);
  }

  /// Un jeton de renouvellement ne sert qu'une fois : les appels simultanés partagent le même renouvellement,
  /// sinon le serveur croirait à un vol et fermerait la session.
  Future<void> _refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<void> _doRefresh() async {
    final response = await _request('POST', '/auth/refresh', {'refreshToken': _tokens!.refresh}, null);
    if (response.statusCode == 401) {
      // Seul un refus du serveur déconnecte. Une coupure réseau garde la session.
      await _save(null);
      _expired.add(null);
      throw const ApiError('session_expired');
    }
    await _save(_parse(_unwrap(response)));
  }

  Future<http.Response> _request(String method, String path, Object? body, String? token) async {
    final request = http.Request(method, Uri.parse('$baseUrl/v1$path'));
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      return await http.Response.fromStream(await _http.send(request)).timeout(const Duration(seconds: 15));
    } on Exception {
      throw const ApiError('network');
    }
  }

  dynamic _unwrap(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    if (response.statusCode < 300) return text.isEmpty ? null : jsonDecode(text);
    var code = 'generic';
    try {
      code = jsonDecode(text)['code'];
    } catch (_) {
      // Réponse d'un proxy ou page d'erreur : pas de code exploitable.
    }
    throw ApiError(code);
  }

  Tokens _parse(dynamic json) => (access: json['accessToken'] as String, refresh: json['refreshToken'] as String);

  Future<void> _save(Tokens? tokens) {
    _tokens = tokens;
    return _store.write(tokens);
  }
}
