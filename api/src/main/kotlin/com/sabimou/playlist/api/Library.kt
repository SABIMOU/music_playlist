package com.sabimou.playlist.api

import java.sql.Connection
import java.sql.ResultSet
import java.util.UUID

/** Chaque morceau est lu avec le like et le nombre d'écoutes de la personne connectée (deux premiers paramètres). */
private const val SONGS = """
    SELECT s.*,
           EXISTS (SELECT 1 FROM likes l WHERE l.song_id = s.id AND l.user_id = ?) AS liked,
           (SELECT count(*) FROM plays p WHERE p.song_id = s.id AND p.user_id = ?) AS play_count
    FROM songs s"""

private fun ResultSet.toSong() = Song(
    id = getInt("id"),
    title = getString("title"),
    artist = getString("artist"),
    album = getString("album"),
    genre = getString("genre"),
    durationSeconds = getInt("duration_seconds"),
    liked = getBoolean("liked"),
    playCount = getInt("play_count"),
)

/** Catalogue, likes, écoutes, playlists et données lues par le moteur de recommandation. */
class Library(private val db: Db) {

    suspend fun genres(): List<String> = db.tx { query("SELECT DISTINCT genre FROM songs ORDER BY genre") { it.getString(1) } }

    suspend fun songs(user: UUID): List<Song> = db.tx { allSongs(user) }

    suspend fun like(user: UUID, song: Int) = db.tx {
        requireSongs(listOf(song))
        exec("INSERT INTO likes (user_id, song_id) VALUES (?, ?) ON CONFLICT DO NOTHING", user, song)
    }

    suspend fun unlike(user: UUID, song: Int) = db.tx { exec("DELETE FROM likes WHERE user_id = ? AND song_id = ?", user, song) }

    /** Un double appui ne compte qu'une fois : une même écoute est ignorée pendant 30 secondes. */
    suspend fun play(user: UUID, song: Int) = db.tx {
        requireSongs(listOf(song))
        exec(
            """INSERT INTO plays (user_id, song_id) SELECT ?, ? WHERE NOT EXISTS (
                 SELECT 1 FROM plays WHERE user_id = ? AND song_id = ? AND played_at > now() - interval '30 seconds')""",
            user, song, user, song,
        )
    }

    suspend fun playlists(user: UUID): List<PlaylistSummary> = db.tx {
        query(
            """SELECT p.id, p.name, count(s.id) AS songs, coalesce(sum(s.duration_seconds), 0) AS duration
               FROM playlists p
               LEFT JOIN playlist_songs ps ON ps.playlist_id = p.id
               LEFT JOIN songs s ON s.id = ps.song_id
               WHERE p.user_id = ? GROUP BY p.id ORDER BY p.created_at DESC""",
            user,
        ) { PlaylistSummary(it.uuid("id").toString(), it.getString("name"), it.getInt("songs"), it.getInt("duration")) }
    }

    suspend fun playlist(user: UUID, id: UUID): Playlist = db.tx { readPlaylist(user, id) }

    suspend fun createPlaylist(user: UUID, input: PlaylistInput): Playlist = db.tx {
        val id = UUID.randomUUID()
        exec("INSERT INTO playlists (id, user_id, name) VALUES (?, ?, ?)", id, user, playlistName(input))
        fill(id, input.songIds)
        readPlaylist(user, id)
    }

    suspend fun updatePlaylist(user: UUID, id: UUID, input: PlaylistInput): Playlist = db.tx {
        // La condition sur user_id protège la playlist : celle d'un autre compte répond « introuvable ».
        val updated = exec("UPDATE playlists SET name = ? WHERE id = ? AND user_id = ?", playlistName(input), id, user)
        if (updated == 0) notFound()
        exec("DELETE FROM playlist_songs WHERE playlist_id = ?", id)
        fill(id, input.songIds)
        readPlaylist(user, id)
    }

    suspend fun deletePlaylist(user: UUID, id: UUID) = db.tx {
        if (exec("DELETE FROM playlists WHERE id = ? AND user_id = ?", id, user) == 0) notFound()
    }

    suspend fun recommendations(user: UUID, limit: Int): List<Recommendation> = db.tx {
        val inPlaylists = query(
            "SELECT DISTINCT ps.song_id FROM playlist_songs ps JOIN playlists p ON p.id = ps.playlist_id WHERE p.user_id = ?",
            user,
        ) { it.getInt(1) }.toSet()
        // Une écoute perd de son poids avec le temps : environ un tiers au bout de 30 jours.
        val recentPlays = query(
            """SELECT song_id, sum(exp(-extract(epoch FROM now() - played_at) / (30 * 86400))) AS weight
               FROM plays WHERE user_id = ? GROUP BY song_id""",
            user,
        ) { it.getInt("song_id") to it.getDouble("weight") }.toMap()
        val totalLikes = query("SELECT song_id, count(*) FROM likes GROUP BY song_id") { it.getInt(1) to it.getInt(2) }.toMap()

        Recommender.recommend(
            songs = allSongs(user),
            taste = Taste(favoriteGenres(user).toSet(), inPlaylists, recentPlays),
            totalLikes = totalLikes,
            limit = limit,
        )
    }

    private fun Connection.allSongs(user: UUID) = query("$SONGS ORDER BY s.title", user, user) { it.toSong() }

    private fun Connection.readPlaylist(user: UUID, id: UUID): Playlist {
        val name = query("SELECT name FROM playlists WHERE id = ? AND user_id = ?", id, user) { it.getString(1) }
            .firstOrNull() ?: notFound()
        val songs = query(
            "$SONGS JOIN playlist_songs ps ON ps.song_id = s.id WHERE ps.playlist_id = ? ORDER BY ps.position",
            user, user, id,
        ) { it.toSong() }
        return Playlist(id.toString(), name, songs)
    }

    private fun Connection.fill(playlist: UUID, songIds: List<Int>) {
        if (songIds.isEmpty() || songIds.size > 200 || songIds.distinct().size != songIds.size) invalid("songs_invalid")
        requireSongs(songIds)
        songIds.forEachIndexed { position, song ->
            exec("INSERT INTO playlist_songs (playlist_id, song_id, position) VALUES (?, ?, ?)", playlist, song, position)
        }
    }

    private fun Connection.requireSongs(ids: List<Int>) {
        val known = query("SELECT id FROM songs") { it.getInt(1) }.toSet()
        if (!known.containsAll(ids)) notFound()
    }

    private fun playlistName(input: PlaylistInput) =
        input.name.trim().also { if (it.length !in 1..80) invalid("name_invalid") }
}
