import '../data/api_client.dart';
import '../data/models.dart';

abstract interface class SessionRepository {
  Stream<void> get sessionExpired;
  Future<bool> restore();
  Future<List<String>> genres();
  Future<void> register(String email, String password, String displayName, List<String> favoriteGenres);
  Future<void> login(String email, String password);
  Future<void> logout();
  Future<Profile> profile();
  Future<Profile> updateProfile(String displayName, List<String> favoriteGenres);
  Future<void> deleteAccount(String password);
}

class SessionRepositoryImpl implements SessionRepository {
  SessionRepositoryImpl(this._api);
  final ApiClient _api;

  @override
  Stream<void> get sessionExpired => _api.sessionExpired;

  @override
  Future<bool> restore() => _api.restoreSession();

  @override
  Future<List<String>> genres() async => [for (final g in await _api.call('GET', '/genres')) g as String];

  @override
  Future<void> register(String email, String password, String displayName, List<String> favoriteGenres) =>
      _api.openSession('/auth/register', {
        'email': email,
        'password': password,
        'displayName': displayName,
        'favoriteGenres': favoriteGenres,
      });

  @override
  Future<void> login(String email, String password) =>
      _api.openSession('/auth/login', {'email': email, 'password': password});

  @override
  Future<void> logout() => _api.closeSession();

  @override
  Future<Profile> profile() async => Profile.fromJson(await _api.call('GET', '/me'));

  @override
  Future<Profile> updateProfile(String displayName, List<String> favoriteGenres) async => Profile.fromJson(
    await _api.call('PUT', '/me', body: {'displayName': displayName, 'favoriteGenres': favoriteGenres}),
  );

  @override
  Future<void> deleteAccount(String password) async {
    await _api.call('POST', '/me/delete', body: {'password': password});
    await _api.closeSession();
  }
}
