package com.sabimou.playlist.api

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class RecommenderTest {
    private fun song(id: Int, artist: String, genre: String, liked: Boolean = false) =
        Song(id, "Titre $id", artist, "Album", genre, 200, liked, 0)

    private fun ids(songs: List<Song>, taste: Taste = Taste(), likes: Map<Int, Int> = emptyMap()) =
        Recommender.recommend(songs, taste, likes, 10).map { it.song.id }

    @Test
    fun `un like fait remonter l'artiste puis le genre`() {
        val songs = listOf(song(1, "A", "Rock", liked = true), song(2, "C", "Jazz"), song(3, "B", "Rock"), song(4, "A", "Pop"), song(5, "A", "Rock"))
        val result = Recommender.recommend(songs, Taste(), emptyMap(), 10)
        assertEquals(listOf(5, 3, 4, 2), result.map { it.song.id })
        assertEquals(listOf("artist", "genre", "artist", "popular"), result.map { it.reason.kind })
    }

    @Test
    fun `les morceaux aimes ou deja en playlist ne sont pas proposes`() {
        val songs = listOf(song(1, "A", "Rock", liked = true), song(2, "B", "Rock"), song(3, "C", "Rock"))
        assertEquals(listOf(3), ids(songs, Taste(inPlaylists = setOf(2))))
    }

    @Test
    fun `les ecoutes orientent le genre et un morceau tres ecoute recule`() {
        val songs = listOf(song(1, "A", "Jazz"), song(2, "B", "Rock"), song(3, "C", "Jazz"))
        val result = Recommender.recommend(songs, Taste(recentPlays = mapOf(1 to 4.0)), emptyMap(), 10)
        assertEquals(listOf(3, 1, 2), result.map { it.song.id })
        // Seule l'écoute de ce morceau est connue : l'artiste n'est donc pas la raison affichée.
        assertEquals(Reason("genre", "Jazz"), result[1].reason)
    }

    @Test
    fun `sans historique les genres favoris puis la popularite decident`() {
        val songs = listOf(song(1, "A", "Rock"), song(2, "B", "Soul"), song(3, "C", "Rock"))
        assertEquals(listOf(2, 3, 1), ids(songs, Taste(favoriteGenres = setOf("Soul")), mapOf(3 to 5)))
        assertEquals(listOf(3, 1, 2), ids(songs, likes = mapOf(3 to 5)))
    }

    @Test
    fun `un artiste occupe deux places au maximum`() {
        val songs = (1..5).map { song(it, "A", "Rock") } + song(6, "B", "Jazz")
        val result = ids(songs, Taste(favoriteGenres = setOf("Rock")))
        assertEquals(listOf(1, 2, 6), result)
        assertFalse(result.isEmpty())
        assertTrue(ids(emptyList()).isEmpty())
    }
}
