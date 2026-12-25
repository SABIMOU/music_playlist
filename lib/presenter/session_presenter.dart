import 'dart:async';

import 'package:flutter/foundation.dart';

import '../repository/session_repository.dart';

enum SessionStatus { loading, signedOut, signedIn }

/// Décide quel espace afficher : connexion ou application.
class SessionPresenter extends ChangeNotifier {
  SessionPresenter(this._repository) {
    _subscription = _repository.sessionExpired.listen((_) => _set(SessionStatus.signedOut));
  }

  final SessionRepository _repository;
  late final StreamSubscription<void> _subscription;
  SessionStatus status = SessionStatus.loading;

  Future<void> restore() async {
    var signedIn = false;
    try {
      signedIn = await _repository.restore();
    } catch (_) {
      // Stockage sécurisé illisible, par exemple après une restauration du téléphone : on repart de la connexion.
    }
    _set(signedIn ? SessionStatus.signedIn : SessionStatus.signedOut);
  }

  Future<void> login(String email, String password) async {
    await _repository.login(email, password);
    _set(SessionStatus.signedIn);
  }

  Future<void> register(String email, String password, String displayName, List<String> genres) async {
    await _repository.register(email, password, displayName, genres);
    _set(SessionStatus.signedIn);
  }

  Future<void> logout() async {
    await _repository.logout();
    _set(SessionStatus.signedOut);
  }

  Future<void> deleteAccount(String password) async {
    await _repository.deleteAccount(password);
    _set(SessionStatus.signedOut);
  }

  void _set(SessionStatus value) {
    status = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
