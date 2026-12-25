import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../repository/music_repository.dart';

enum SongSort { title, artist, duration }

/// Ouvre un lien hors de l'application et indique si l'ouverture a réussi.
typedef LinkOpener = Future<bool> Function(Uri uri);

/// État musical de la personne connectée. Une nouvelle instance est créée à chaque connexion.
class MusicPresenter extends ChangeNotifier {
  MusicPresenter(this._repository, this._openLink);

  final MusicRepository _repository;
  final LinkOpener _openLink;
  final _pendingLikes = <int>{};
  bool _disposed = false;

  bool loading = true;
  ApiError? error;
  List<Song> songs = const [];
  List<Recommendation> recommendations = const [];
  List<PlaylistSummary> playlists = const [];

  SongSort sort = SongSort.title;
  String? genre;
  String search = '';

  List<String> get genres => songs.map((s) => s.genre).toSet().toList()..sort();

  /// Catalogue après recherche, filtre de genre et tri.
  List<Song> get visibleSongs {
    final words = search.trim().toLowerCase();
    bool matches(Song s) => '${s.title} ${s.artist} ${s.album}'.toLowerCase().contains(words);
    return songs.where((s) => (genre == null || s.genre == genre) && matches(s)).toList()..sort(
      (a, b) => switch (sort) {
        SongSort.title => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        SongSort.artist => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()),
        SongSort.duration => a.durationSeconds.compareTo(b.durationSeconds),
      },
    );
  }

  Song song(int id) => songs.firstWhere((s) => s.id == id);

  Future<void> load() async {
    loading = songs.isEmpty;
    error = null;
    _notify();
    try {
      final (s, r, p) = await (_repository.songs(), _repository.recommendations(), _repository.playlists()).wait;
      songs = s;
      recommendations = r;
      playlists = p;
    } on ParallelWaitError catch (e) {
      final (a, b, c) = e.errors as (AsyncError?, AsyncError?, AsyncError?);
      final cause = (a ?? b ?? c)!.error;
      error = cause is ApiError ? cause : const ApiError('generic');
    }
    loading = false;
    _notify();
  }

  void setSort(SongSort value) {
    sort = value;
    _notify();
  }

  void setGenre(String? value) {
    genre = value;
    _notify();
  }

  void setSearch(String value) {
    search = value;
    _notify();
  }

  /// Le cœur change tout de suite, puis revient en arrière si le serveur refuse.
  Future<void> toggleLike(int id) async {
    if (!_pendingLikes.add(id)) return;
    final liked = !song(id).liked;
    _replace(song(id).copyWith(liked: liked));
    try {
      await _repository.setLiked(id, liked);
    } catch (_) {
      _replace(song(id).copyWith(liked: !liked));
      rethrow;
    } finally {
      _pendingLikes.remove(id);
    }
    await refreshRecommendations();
  }

  /// L'application n'héberge pas de musique : elle ouvre une recherche YouTube et compte l'écoute si elle s'ouvre.
  Future<bool> listen(int id) async {
    final s = song(id);
    final uri = Uri.https('www.youtube.com', '/results', {'search_query': '${s.title} ${s.artist}'});
    if (!await _openLink(uri)) return false;
    await _repository.recordPlay(id);
    songs = await _repository.songs();
    _notify();
    await refreshRecommendations();
    return true;
  }

  /// Un échec garde les suggestions affichées : l'action qui précède a réussi.
  Future<void> refreshRecommendations() async {
    try {
      recommendations = await _repository.recommendations();
      _notify();
    } on ApiError {
      return;
    }
  }

  Future<Playlist> playlist(String id) => _repository.playlist(id);

  Future<Playlist> savePlaylist(String? id, String name, List<int> songIds) async {
    final saved = await _repository.savePlaylist(id, name, songIds);
    await _refreshPlaylists();
    return saved;
  }

  Future<void> deletePlaylist(String id) async {
    await _repository.deletePlaylist(id);
    playlists = playlists.where((p) => p.id != id).toList();
    _notify();
    await refreshRecommendations();
  }

  /// Comme pour les suggestions, un échec ici ne doit pas faire croire que l'enregistrement a échoué.
  Future<void> _refreshPlaylists() async {
    try {
      playlists = await _repository.playlists();
      _notify();
    } on ApiError {
      return;
    }
    await refreshRecommendations();
  }

  void _replace(Song changed) {
    songs = [for (final s in songs) s.id == changed.id ? changed : s];
    _notify();
  }

  void _notify() {
    // Une réponse peut arriver après la déconnexion.
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
