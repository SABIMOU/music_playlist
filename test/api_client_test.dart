import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:playlist_app/data/api_client.dart';
import 'package:playlist_app/data/models.dart';

import 'fakes.dart';

void main() {
  /// Serveur simulé : le jeton « vieux » est expiré, le renouvellement donne « neuf ».
  Future<(ApiClient, MemoryTokenStore, List<String>)> client({int refreshStatus = 200}) async {
    final store = MemoryTokenStore((access: 'vieux', refresh: 'r1'));
    final calls = <String>[];
    final api = ApiClient(
      'http://api.test',
      store,
      client: MockClient((request) async {
        calls.add(request.url.path);
        if (request.url.path == '/v1/auth/refresh') {
          if (refreshStatus == 0) throw http.ClientException('coupure');
          return http.Response(jsonEncode({'accessToken': 'neuf', 'refreshToken': 'r2'}), refreshStatus);
        }
        return request.headers['Authorization'] == 'Bearer neuf'
            ? http.Response.bytes(utf8.encode('["Électro"]'), 200)
            : http.Response('{"code":"unauthorized"}', 401);
      }),
    );
    await api.restoreSession();
    return (api, store, calls);
  }

  test('des appels simultanés partagent un seul renouvellement', () async {
    final (api, store, calls) = await client();
    final results = await Future.wait([api.call('GET', '/genres'), api.call('GET', '/genres')]);
    expect(results, [
      ['Électro'],
      ['Électro'],
    ]);
    expect(calls.where((c) => c == '/v1/auth/refresh'), hasLength(1));
    expect(store.tokens, (access: 'neuf', refresh: 'r2'));
  });

  test('un renouvellement refusé ferme la session', () async {
    final (api, store, _) = await client(refreshStatus: 401);
    final expired = expectLater(api.sessionExpired, emits(null));
    await expectLater(
      api.call('GET', '/me'),
      throwsA(isA<ApiError>().having((e) => e.code, 'code', 'session_expired')),
    );
    await expired;
    expect(store.tokens, isNull);
  });

  test('une coupure réseau garde la session', () async {
    final (api, store, _) = await client(refreshStatus: 0);
    await expectLater(api.call('GET', '/me'), throwsA(isA<ApiError>().having((e) => e.code, 'code', 'network')));
    expect(store.tokens?.refresh, 'r1');
  });
}
