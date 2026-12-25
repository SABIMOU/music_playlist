import 'package:flutter_test/flutter_test.dart';
import 'package:playlist_app/data/models.dart';
import 'package:playlist_app/presenter/music_presenter.dart';

import 'fakes.dart';

void main() {
  late FakeMusicRepository repository;
  late List<Uri> opened;
  late bool canOpen;
  late MusicPresenter music;

  setUp(() async {
    repository = FakeMusicRepository();
    opened = [];
    canOpen = true;
    music = MusicPresenter(repository, (uri) async {
      opened.add(uri);
      return canOpen;
    });
    await music.load();
  });

  List<int> visible() => [for (final s in music.visibleSongs) s.id];

  test('trie, filtre et recherche sans tenir compte de la casse', () {
    expect(visible(), [3, 2, 1]);
    music.setSort(SongSort.artist);
    expect(visible(), [2, 1, 3]);
    music.setSort(SongSort.duration);
    expect(visible(), [3, 1, 2]);
    music.setGenre('Jazz');
    expect(visible(), [3, 2]);
    music.setSearch(' MILES ');
    expect(visible(), [2]);
  });

  test('un like met à jour les suggestions', () async {
    await music.toggleLike(1);
    expect(music.song(1).liked, isTrue);
    expect(music.recommendations.map((r) => r.song.id), [2, 3]);
  });

  test('un like refusé par le serveur revient en arrière', () async {
    repository.failure = const ApiError('network');
    await expectLater(music.toggleLike(1), throwsA(isA<ApiError>()));
    expect(music.song(1).liked, isFalse);
  });

  test('une écoute compte seulement si le lien s’est ouvert', () async {
    canOpen = false;
    expect(await music.listen(1), isFalse);
    expect(repository.plays, isEmpty);

    canOpen = true;
    expect(await music.listen(1), isTrue);
    expect(opened.last.queryParameters['search_query'], 'Time Pink Floyd');
    expect(music.song(1).playCount, 1);
  });

  test('un chargement échoué expose l’erreur, puis un nouvel essai réussit', () async {
    repository.failure = const ApiError('network');
    final failed = MusicPresenter(repository, (_) async => true);
    await failed.load();
    expect(failed.error?.code, 'network');
    repository.failure = null;
    await failed.load();
    expect(failed.error, isNull);
    expect(failed.songs, hasLength(3));
  });

  test('formate les durées', () {
    expect(formatDuration(245), '4:05');
    expect(formatDuration(3725), '1:02:05');
  });
}
