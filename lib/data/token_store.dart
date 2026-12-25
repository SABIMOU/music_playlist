import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef Tokens = ({String access, String refresh});

abstract interface class TokenStore {
  Future<Tokens?> read();
  Future<void> write(Tokens? tokens);
}

/// Trousseau iOS ou Keystore Android : les jetons ne sont jamais écrits en clair.
class SecureTokenStore implements TokenStore {
  static const _key = 'session';
  final _storage = const FlutterSecureStorage();

  @override
  Future<Tokens?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    final json = jsonDecode(raw);
    return (access: json['access'] as String, refresh: json['refresh'] as String);
  }

  @override
  Future<void> write(Tokens? tokens) => tokens == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: jsonEncode({'access': tokens.access, 'refresh': tokens.refresh}));
}
