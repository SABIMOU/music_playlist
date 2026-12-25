package com.sabimou.playlist.api

import kotlin.math.ln

/** Ce que l'on sait des goûts d'une personne, en plus des likes portés par chaque [Song]. */
data class Taste(
    val favoriteGenres: Set<String> = emptySet(),
    val inPlaylists: Set<Int> = emptySet(),
    /** Écoutes par morceau, les plus anciennes comptant moins. */
    val recentPlays: Map<Int, Double> = emptyMap(),
)

/**
 * Recommandation fondée sur le contenu : les morceaux connus dessinent un goût par genre et par artiste,
 * puis chaque morceau inconnu est noté selon sa proximité avec ce goût. Aucune dépendance technique.
 */
object Recommender {
    private const val LIKE = 3.0
    private const val PLAYLIST = 2.0
    private const val PLAY = 1.5
    private const val FAVORITE_GENRE = 2.0

    private const val GENRE_SHARE = 0.6
    private const val ARTIST_SHARE = 0.3
    private const val POPULARITY_SHARE = 0.1

    /** Évite une liste remplie par un seul artiste. */
    private const val MAX_PER_ARTIST = 2

    fun recommend(songs: List<Song>, taste: Taste, totalLikes: Map<Int, Int>, limit: Int): List<Recommendation> {
        val genres = mutableMapOf<String, Double>()
        val artists = mutableMapOf<String, Double>()
        for (song in songs) {
            val weight = weight(song, taste)
            if (weight > 0) {
                genres.merge(song.genre, weight, Double::plus)
                artists.merge(song.artist, weight, Double::plus)
            }
        }
        val listenedGenres = genres.keys.toSet()
        taste.favoriteGenres.forEach { genres.merge(it, FAVORITE_GENRE, Double::plus) }
        val genreTotal = genres.values.sum()
        val artistTotal = artists.values.sum()
        val maxLikes = totalLikes.values.maxOrNull() ?: 0

        fun score(song: Song): Double {
            val genre = share(genres[song.genre], genreTotal)
            val artist = share(artists[song.artist], artistTotal)
            val popularity = share(totalLikes[song.id]?.toDouble(), maxLikes.toDouble())
            val affinity = GENRE_SHARE * genre + ARTIST_SHARE * artist + POPULARITY_SHARE * popularity
            // Un morceau déjà beaucoup écouté n'est plus une découverte.
            return affinity / (1 + (taste.recentPlays[song.id] ?: 0.0))
        }

        fun reason(song: Song) = when {
            // L'écoute du morceau lui-même ne suffit pas à justifier « parce que vous aimez cet artiste ».
            (artists[song.artist] ?: 0.0) > weight(song, taste) -> Reason("artist", song.artist)
            song.genre in listenedGenres -> Reason("genre", song.genre)
            song.genre in taste.favoriteGenres -> Reason("favorite_genre", song.genre)
            else -> Reason("popular")
        }

        val perArtist = mutableMapOf<String, Int>()
        return songs
            .filterNot { it.liked || it.id in taste.inPlaylists }
            .sortedWith(compareByDescending<Song> { score(it) }.thenBy { it.id })
            .filter { perArtist.merge(it.artist, 1, Int::plus)!! <= MAX_PER_ARTIST }
            .take(limit)
            .map { Recommendation(it, reason(it)) }
    }

    /** Le logarithme empêche un morceau écouté en boucle d'écraser tous les autres signaux. */
    private fun weight(song: Song, taste: Taste): Double =
        (if (song.liked) LIKE else 0.0) +
            (if (song.id in taste.inPlaylists) PLAYLIST else 0.0) +
            PLAY * ln(1 + (taste.recentPlays[song.id] ?: 0.0))

    private fun share(value: Double?, total: Double) = if (value == null || total == 0.0) 0.0 else value / total
}
