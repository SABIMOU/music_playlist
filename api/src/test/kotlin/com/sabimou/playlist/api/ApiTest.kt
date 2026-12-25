package com.sabimou.playlist.api

import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.client.request.bearerAuth
import io.ktor.client.request.request
import io.ktor.client.request.setBody
import io.ktor.client.statement.HttpResponse
import io.ktor.http.ContentType
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.testing.testApplication
import kotlinx.coroutines.runBlocking
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

private const val PASSWORD = "mot-de-passe-test"

/** Parcours complets contre un vrai PostgreSQL : contraintes et suppressions en cascade font partie du comportement. */
class ApiTest {
    private val env = System.getenv()
    private val config = Config.fromEnv(
        env + ("DB_URL" to (env["TEST_DB_URL"] ?: "jdbc:postgresql://localhost:5432/playlist_test")),
    ).copy(authAttemptsPerMinute = 1000)
    private lateinit var db: Db

    @BeforeTest
    fun prepare() {
        db = Db(config.dbUrl, config.dbUser, config.dbPassword)
        db.migrate()
        runBlocking { db.tx { exec("TRUNCATE users CASCADE") } }
    }

    @AfterTest
    fun close() = db.close()

    private class Person(val client: HttpClient, val tokens: TokenPair) {
        suspend fun call(method: HttpMethod, path: String, body: Any? = null) = client.send(method, path, body, tokens.accessToken)
        suspend fun get(path: String) = call(HttpMethod.Get, path)
        suspend fun post(path: String, body: Any? = null) = call(HttpMethod.Post, path, body)
        suspend fun put(path: String, body: Any? = null) = call(HttpMethod.Put, path, body)
        suspend fun delete(path: String) = call(HttpMethod.Delete, path)
        suspend fun song(id: Int) = get("/songs").body<List<Song>>().single { it.id == id }
        suspend fun recommendations() = get("/recommendations").body<List<Recommendation>>()
    }

    private fun scenario(config: Config = this.config, block: suspend (HttpClient) -> Unit) = testApplication {
        application { api(config, db) }
        block(createClient { install(ContentNegotiation) { json() } })
    }

    private suspend fun HttpClient.join(name: String, vararg genres: String): Person {
        val response = send(HttpMethod.Post, "/auth/register", RegisterRequest("$name@test.invalid", PASSWORD, name, genres.toList()))
        assertEquals(HttpStatusCode.Created, response.status)
        return Person(this, response.body())
    }

    private suspend fun HttpResponse.code() = body<ErrorBody>().code

    @Test
    fun `l'inscription controle les donnees et l'unicite de l'adresse`() = scenario { client ->
        suspend fun code(request: RegisterRequest) = client.send(HttpMethod.Post, "/auth/register", request).code()
        assertEquals("email_invalid", code(RegisterRequest("pas-une-adresse", PASSWORD, "X")))
        assertEquals("password_invalid", code(RegisterRequest("x@test.invalid", "court", "X")))
        assertEquals("name_invalid", code(RegisterRequest("x@test.invalid", PASSWORD, "  ")))
        assertEquals("genre_unknown", code(RegisterRequest("x@test.invalid", PASSWORD, "X", listOf("Inconnu"))))
        client.join("sara")
        assertEquals("email_taken", code(RegisterRequest("SARA@test.invalid", PASSWORD, "Autre")))
    }

    @Test
    fun `la connexion donne la meme erreur pour adresse inconnue et mauvais mot de passe`() = scenario { client ->
        client.join("sara")
        val wrong = client.send(HttpMethod.Post, "/auth/login", LoginRequest("sara@test.invalid", "mauvais-mot-de-passe"))
        val unknown = client.send(HttpMethod.Post, "/auth/login", LoginRequest("inconnu@test.invalid", "mauvais-mot-de-passe"))
        assertEquals(wrong.status to wrong.code(), unknown.status to unknown.code())
        val ok = client.send(HttpMethod.Post, "/auth/login", LoginRequest("Sara@Test.invalid", PASSWORD))
        assertEquals(HttpStatusCode.OK, ok.status)
    }

    @Test
    fun `trop de tentatives de connexion sont bloquees`() = scenario(config.copy(authAttemptsPerMinute = 2)) { client ->
        val statuses = List(3) { client.send(HttpMethod.Post, "/auth/login", LoginRequest("a@test.invalid", "x")).status }
        assertEquals(HttpStatusCode.TooManyRequests, statuses.last())
    }

    @Test
    fun `un jeton de renouvellement reutilise revoque la session`() = scenario { client ->
        val first = client.join("sara").tokens
        val second = client.send(HttpMethod.Post, "/auth/refresh", RefreshRequest(first.refreshToken)).body<TokenPair>()
        assertNotEquals(first.refreshToken, second.refreshToken)
        assertEquals("session_expired", client.send(HttpMethod.Post, "/auth/refresh", RefreshRequest(first.refreshToken)).code())
        assertEquals("session_expired", client.send(HttpMethod.Post, "/auth/refresh", RefreshRequest(second.refreshToken)).code())
    }

    @Test
    fun `les donnees exigent une connexion`() = scenario { client ->
        for (path in listOf("/me", "/songs", "/playlists", "/recommendations")) {
            assertEquals(HttpStatusCode.Unauthorized, client.send(HttpMethod.Get, path).status, path)
        }
    }

    @Test
    fun `likes et ecoutes restent propres a chaque personne`() = scenario { client ->
        val sara = client.join("sara")
        val adam = client.join("adam")
        sara.put("/songs/1/like")
        sara.put("/songs/1/like")
        sara.post("/songs/1/plays")
        sara.post("/songs/1/plays") // Double appui : ignoré.
        assertEquals(true to 1, sara.song(1).let { it.liked to it.playCount })
        assertEquals(false to 0, adam.song(1).let { it.liked to it.playCount })
        sara.delete("/songs/1/like")
        assertEquals(false, sara.song(1).liked)
        assertEquals(HttpStatusCode.NotFound, sara.put("/songs/9999/like").status)
    }

    @Test
    fun `une playlist garde l'ordre et reste invisible aux autres`() = scenario { client ->
        val sara = client.join("sara")
        val adam = client.join("adam")
        val created = sara.post("/playlists", PlaylistInput(" Route ", listOf(3, 1, 2))).body<Playlist>()
        assertEquals("Route" to listOf(3, 1, 2), created.name to created.songs.map { it.id })
        assertEquals(PlaylistSummary(created.id, "Route", 3, 259 + 330 + 271), sara.get("/playlists").body<List<PlaylistSummary>>().single())

        val path = "/playlists/${created.id}"
        assertEquals(HttpStatusCode.NotFound, adam.get(path).status)
        assertEquals(HttpStatusCode.NotFound, adam.put(path, PlaylistInput("Vol", listOf(1))).status)
        assertEquals(HttpStatusCode.NotFound, adam.delete(path).status)

        assertEquals(listOf(2, 3), sara.put(path, PlaylistInput("Route", listOf(2, 3))).body<Playlist>().songs.map { it.id })
        assertEquals("songs_invalid", sara.put(path, PlaylistInput("Route", listOf(2, 2))).code())
        // La modification refusée est annulée en entier : la playlist n'est pas vidée.
        assertEquals(2, sara.get(path).body<Playlist>().songs.size)
        assertEquals(HttpStatusCode.NoContent, sara.delete(path).status)
        assertEquals(HttpStatusCode.NotFound, sara.get(path).status)
    }

    @Test
    fun `les recommandations suivent genres favoris, likes et ecoutes`() = scenario { client ->
        val sara = client.join("sara", "Jazz")
        assertEquals(Reason("favorite_genre", "Jazz"), sara.recommendations().first().reason)

        sara.put("/songs/1/like") // Pink Floyd
        val afterLike = sara.recommendations()
        assertEquals("Time" to Reason("artist", "Pink Floyd"), afterLike.first().let { it.song.title to it.reason })
        assertTrue(afterLike.none { it.song.id == 1 })

        val adam = client.join("adam")
        adam.post("/songs/32/plays") // Khaled, « Didi »
        assertEquals("Aïcha", adam.recommendations().first().song.title)
    }

    @Test
    fun `le profil se modifie et la suppression du compte est complete`() = scenario { client ->
        val sara = client.join("sara", "Rock")
        val updated = sara.put("/me", ProfileInput("Sara B.", listOf("Soul", "Jazz"))).body<Profile>()
        assertEquals(Profile("sara@test.invalid", "Sara B.", listOf("Jazz", "Soul")), updated)
        sara.put("/songs/1/like")
        sara.post("/playlists", PlaylistInput("P", listOf(1)))

        assertEquals(HttpStatusCode.Forbidden, sara.post("/me/delete", PasswordRequest("mauvais")).status)
        assertEquals(HttpStatusCode.NoContent, sara.post("/me/delete", PasswordRequest(PASSWORD)).status)
        assertEquals(HttpStatusCode.Unauthorized, sara.get("/me").status)
        for (table in listOf("likes", "playlists", "playlist_songs", "favorite_genres", "refresh_tokens")) {
            assertEquals(0, db.tx { query("SELECT count(*) FROM $table") { it.getInt(1) } }.single(), table)
        }
    }

    @Test
    fun `la production refuse de demarrer sans ses secrets`() {
        assertFailsWith<IllegalStateException> { Config.fromEnv(mapOf("APP_ENV" to "production")) }
    }
}

private suspend fun HttpClient.send(method: HttpMethod, path: String, body: Any? = null, token: String? = null): HttpResponse =
    request("/v1$path") {
        this.method = method
        token?.let { bearerAuth(it) }
        if (body != null) {
            contentType(ContentType.Application.Json)
            setBody(body)
        }
    }
