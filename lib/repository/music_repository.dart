import '../data/api_client.dart';
import '../data/models.dart';

/// Contrat d'accès aux morceaux. Les écrans et les présentateurs ne connaissent que lui.
abstract interface class MusicRepository {
  Future<List<Song>> songs();
  Future<List<Recommendation>> recommendations();
  Future<void> setLiked(int songId, bool liked);
  Future<void> recordPlay(int songId);
  Future<List<PlaylistSummary>> playlists();
  Future<Playlist> playlist(String id);

  /// Crée la playlist si [id] est nul, sinon remplace son nom et son contenu.
  Future<Playlist> savePlaylist(String? id, String name, List<int> songIds);
  Future<void> deletePlaylist(String id);
}

class MusicRepositoryImpl implements MusicRepository {
  MusicRepositoryImpl(this._api);
  final ApiClient _api;

  @override
  Future<List<Song>> songs() async => [for (final s in await _api.call('GET', '/songs')) Song.fromJson(s)];

  @override
  Future<List<Recommendation>> recommendations() async => [
    for (final r in await _api.call('GET', '/recommendations')) Recommendation.fromJson(r),
  ];

  @override
  Future<void> setLiked(int songId, bool liked) => _api.call(liked ? 'PUT' : 'DELETE', '/songs/$songId/like');

  @override
  Future<void> recordPlay(int songId) => _api.call('POST', '/songs/$songId/plays');

  @override
  Future<List<PlaylistSummary>> playlists() async => [
    for (final p in await _api.call('GET', '/playlists')) PlaylistSummary.fromJson(p),
  ];

  @override
  Future<Playlist> playlist(String id) async => Playlist.fromJson(await _api.call('GET', '/playlists/$id'));

  @override
  Future<Playlist> savePlaylist(String? id, String name, List<int> songIds) async {
    final body = {'name': name, 'songIds': songIds};
    return Playlist.fromJson(
      id == null
          ? await _api.call('POST', '/playlists', body: body)
          : await _api.call('PUT', '/playlists/$id', body: body),
    );
  }

  @override
  Future<void> deletePlaylist(String id) => _api.call('DELETE', '/playlists/$id');
}
