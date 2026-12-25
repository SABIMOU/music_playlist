class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.genre,
    required this.durationSeconds,
    this.liked = false,
    this.playCount = 0,
  });

  factory Song.fromJson(Map<String, dynamic> json) => Song(
    id: json['id'],
    title: json['title'],
    artist: json['artist'],
    album: json['album'],
    genre: json['genre'],
    durationSeconds: json['durationSeconds'],
    liked: json['liked'],
    playCount: json['playCount'],
  );

  final int id, durationSeconds, playCount;
  final String title, artist, album, genre;
  final bool liked;

  Song copyWith({bool? liked, int? playCount}) => Song(
    id: id,
    title: title,
    artist: artist,
    album: album,
    genre: genre,
    durationSeconds: durationSeconds,
    liked: liked ?? this.liked,
    playCount: playCount ?? this.playCount,
  );
}

/// 245 secondes donnent « 4:05 », et 3 725 secondes « 1:02:05 ».
String formatDuration(int seconds) {
  String two(int n) => n.toString().padLeft(2, '0');
  final hours = seconds ~/ 3600, minutes = seconds ~/ 60 % 60;
  return hours > 0 ? '$hours:${two(minutes)}:${two(seconds % 60)}' : '$minutes:${two(seconds % 60)}';
}

int totalDuration(Iterable<Song> songs) => songs.fold(0, (sum, song) => sum + song.durationSeconds);

class Recommendation {
  const Recommendation({required this.song, required this.reason});

  factory Recommendation.fromJson(Map<String, dynamic> json) => Recommendation(
    song: Song.fromJson(json['song']),
    reason: _reason(json['reason']['kind'], json['reason']['value'] ?? ''),
  );

  final Song song;
  final String reason;

  static String _reason(String kind, String value) => switch (kind) {
    'artist' => 'Du même artiste : $value',
    'genre' => 'Dans vos goûts : $value',
    'favorite_genre' => 'Genre favori : $value',
    _ => 'À découvrir',
  };
}

class PlaylistSummary {
  const PlaylistSummary({required this.id, required this.name, required this.songCount, required this.durationSeconds});

  factory PlaylistSummary.fromJson(Map<String, dynamic> json) => PlaylistSummary(
    id: json['id'],
    name: json['name'],
    songCount: json['songCount'],
    durationSeconds: json['durationSeconds'],
  );

  final String id, name;
  final int songCount, durationSeconds;
}

class Playlist {
  const Playlist({required this.id, required this.name, required this.songs});

  factory Playlist.fromJson(Map<String, dynamic> json) =>
      Playlist(id: json['id'], name: json['name'], songs: [for (final s in json['songs']) Song.fromJson(s)]);

  final String id, name;
  final List<Song> songs;

  String get shareText => [
    name,
    '',
    for (final song in songs) '• ${song.title} - ${song.artist} (${formatDuration(song.durationSeconds)})',
  ].join('\n');
}

class Profile {
  const Profile({required this.email, required this.displayName, required this.favoriteGenres});

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    email: json['email'],
    displayName: json['displayName'],
    favoriteGenres: [for (final g in json['favoriteGenres']) g as String],
  );

  final String email, displayName;
  final List<String> favoriteGenres;
}

/// Erreur présentable : [code] vient de l'API, ou vaut `network` si elle est injoignable.
class ApiError implements Exception {
  const ApiError(this.code);
  final String code;

  String get message => switch (code) {
    'network' => 'Serveur injoignable. Vérifiez votre connexion, puis réessayez.',
    'bad_credentials' => 'Adresse e-mail ou mot de passe incorrect.',
    'email_taken' => 'Un compte existe déjà avec cette adresse.',
    'email_invalid' => 'Cette adresse e-mail n’est pas valide.',
    'password_invalid' => 'Le mot de passe doit contenir au moins 10 caractères.',
    'name_invalid' => 'Ce nom est vide ou trop long.',
    'too_many_attempts' => 'Trop de tentatives. Réessayez dans une minute.',
    'session_expired' => 'Votre session a expiré. Reconnectez-vous.',
    'not_found' => 'Cet élément n’existe plus.',
    _ => 'Une erreur est survenue. Réessayez.',
  };
}
