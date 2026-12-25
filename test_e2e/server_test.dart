// À lancer avec l'API démarrée :
// flutter test test_e2e --dart-define=API_URL=http://localhost:8080
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playlist_app/data/api_client.dart';
import 'package:playlist_app/repository/music_repository.dart';
import 'package:playlist_app/repository/session_repository.dart';

import '../test/fakes.dart';

void main() {
  // flutter_test remplace le client HTTP par un faux : on rétablit le vrai.
  setUpAll(() => HttpOverrides.global = null);

  test('parcours complet entre l’application et le serveur', () async {
    const url = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:8080');
    final api = ApiClient(url, MemoryTokenStore());
    final session = SessionRepositoryImpl(api);
    final music = MusicRepositoryImpl(api);
    final email = 'e2e-${DateTime.now().microsecondsSinceEpoch}@test.invalid';
    const password = 'mot-de-passe-e2e';

    await session.register(email, password, 'E2E', ['Jazz']);
    expect((await music.recommendations()).first.reason, 'Genre favori : Jazz');

    final didi = (await music.songs()).firstWhere((s) => s.title == 'Didi');
    await music.setLiked(didi.id, true);
    await music.recordPlay(didi.id);
    final after = (await music.songs()).firstWhere((s) => s.id == didi.id);
    expect((after.liked, after.playCount), (true, 1));
    expect((await music.recommendations()).map((r) => r.reason), contains('Du même artiste : Khaled'));

    final playlist = await music.savePlaylist(null, 'E2E', [didi.id, 1]);
    expect((await music.playlist(playlist.id)).songs.map((s) => s.id), [didi.id, 1]);
    await music.deletePlaylist(playlist.id);
    expect(await music.playlists(), isEmpty);

    expect((await session.updateProfile('Nouveau nom', ['Soul'])).displayName, 'Nouveau nom');
    await session.logout();
    await session.login(email, password);
    await session.deleteAccount(password);
  });
}
