import 'dart:async';

import 'package:playlist_app/data/models.dart';
import 'package:playlist_app/data/token_store.dart';
import 'package:playlist_app/repository/music_repository.dart';
import 'package:playlist_app/repository/session_repository.dart';

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore([this.tokens]);
  Tokens? tokens;

  @override
  Future<Tokens?> read() async => tokens;

  @override
  Future<void> write(Tokens? value) async => tokens = value;
}

class FakeSessionRepository implements SessionRepository {
  FakeSessionRepository({this.signedIn = false});
  bool signedIn;
  final expired = StreamController<void>.broadcast();
  Profile current = const Profile(email: 'sara@test.invalid', displayName: 'Sara', favoriteGenres: ['Jazz']);

  @override
  Stream<void> get sessionExpired => expired.stream;

  @override
  Future<bool> restore() async => signedIn;

  @override
  Future<List<String>> genres() async => ['Jazz', 'Rock'];

  @override
  Future<void> register(String email, String password, String displayName, List<String> favoriteGenres) async =>
      current = Profile(email: email, displayName: displayName, favoriteGenres: favoriteGenres);

  @override
  Future<void> login(String email, String password) async {
    if (password != 'bon-mot-de-passe') throw const ApiError('bad_credentials');
  }

  @override
  Future<void> logout() async {}

  @override
  Future<Profile> profile() async => current;

  @override
  Future<Profile> updateProfile(String displayName, List<String> favoriteGenres) async =>
      current = Profile(email: current.email, displayName: displayName, favoriteGenres: favoriteGenres);

  @override
  Future<void> deleteAccount(String password) async {}
}

class FakeMusicRepository implements MusicRepository {
  var catalog = const [
    Song(id: 1, title: 'Time', artist: 'Pink Floyd', album: 'Dark Side', genre: 'Rock', durationSeconds: 413),
    Song(id: 2, title: 'So What', artist: 'Miles Davis', album: 'Kind of Blue', genre: 'Jazz', durationSeconds: 562),
    Song(id: 3, title: 'aube', artist: 'Zed', album: 'Matin', genre: 'Jazz', durationSeconds: 60),
  ];
  final saved = <Playlist>[];
  final plays = <int>[];
  ApiError? failure;

  void _check() {
    if (failure != null) throw failure!;
  }

  @override
  Future<List<Song>> songs() async {
    _check();
    return catalog;
  }

  @override
  Future<List<Recommendation>> recommendations() async {
    _check();
    return [
      for (final s in catalog)
        if (!s.liked) Recommendation(song: s, reason: 'Dans vos goûts : ${s.genre}'),
    ];
  }

  @override
  Future<void> setLiked(int songId, bool liked) async {
    _check();
    catalog = [for (final s in catalog) s.id == songId ? s.copyWith(liked: liked) : s];
  }

  @override
  Future<void> recordPlay(int songId) async {
    _check();
    plays.add(songId);
    catalog = [for (final s in catalog) s.id == songId ? s.copyWith(playCount: s.playCount + 1) : s];
  }

  @override
  Future<List<PlaylistSummary>> playlists() async => [
    for (final p in saved)
      PlaylistSummary(id: p.id, name: p.name, songCount: p.songs.length, durationSeconds: totalDuration(p.songs)),
  ];

  @override
  Future<Playlist> playlist(String id) async => saved.firstWhere((p) => p.id == id);

  @override
  Future<Playlist> savePlaylist(String? id, String name, List<int> songIds) async {
    _check();
    final playlist = Playlist(
      id: id ?? 'p${saved.length}',
      name: name,
      songs: [for (final songId in songIds) catalog.firstWhere((s) => s.id == songId)],
    );
    saved
      ..removeWhere((p) => p.id == id)
      ..add(playlist);
    return playlist;
  }

  @override
  Future<void> deletePlaylist(String id) async => saved.removeWhere((p) => p.id == id);
}
