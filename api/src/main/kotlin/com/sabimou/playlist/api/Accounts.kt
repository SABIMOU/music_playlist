package com.sabimou.playlist.api

import io.ktor.http.HttpStatusCode
import java.sql.Connection
import java.time.OffsetDateTime
import java.util.UUID

private val EMAIL = Regex("""[^\s@]+@[^\s@]+\.[^\s@]+""")

class Accounts(private val db: Db, private val tokens: Tokens) {

    suspend fun register(request: RegisterRequest): TokenPair {
        val email = request.email.trim()
        if (email.length > 254 || !EMAIL.matches(email)) invalid("email_invalid")
        if (request.password.length !in 10..128) invalid("password_invalid")
        val name = displayName(request.displayName)
        val hash = Passwords.hash(request.password)
        return db.tx {
            val id = UUID.randomUUID()
            val created = exec(
                "INSERT INTO users (id, email, password_hash, display_name) VALUES (?, ?, ?, ?) ON CONFLICT DO NOTHING",
                id, email, hash, name,
            )
            if (created == 0) throw ApiException(HttpStatusCode.Conflict, "email_taken")
            saveGenres(id, request.favoriteGenres)
            openSession(id)
        }
    }

    suspend fun login(request: LoginRequest): TokenPair {
        val found = db.tx {
            query("SELECT id, password_hash FROM users WHERE lower(email) = ?", request.email.trim().lowercase()) {
                it.uuid("id") to it.getString("password_hash")
            }.firstOrNull()
        }
        // Même réponse et même durée pour une adresse inconnue et un mauvais mot de passe.
        if (!Passwords.verify(request.password, found?.second)) unauthorized("bad_credentials")
        return db.tx { openSession(found!!.first) }
    }

    /**
     * Rotation : chaque jeton de renouvellement sert une seule fois. S'il est présenté à nouveau,
     * il a pu être volé, donc toutes les sessions issues de la même connexion sont révoquées.
     */
    suspend fun refresh(token: String): TokenPair {
        val fingerprint = tokens.fingerprint(token)
        val pair = db.tx {
            val session = query(
                """UPDATE refresh_tokens SET used_at = now()
                   WHERE token_hash = ? AND used_at IS NULL AND revoked_at IS NULL AND expires_at > now()
                   RETURNING user_id, family_id""",
                fingerprint,
            ) { it.uuid("user_id") to it.uuid("family_id") }.firstOrNull()
            if (session == null) {
                revokeFamily(fingerprint)
                null
            } else {
                openSession(session.first, session.second)
            }
        }
        return pair ?: unauthorized("session_expired")
    }

    suspend fun logout(token: String) = db.tx { revokeFamily(tokens.fingerprint(token)) }

    suspend fun exists(id: UUID): Boolean = db.tx { query("SELECT 1 FROM users WHERE id = ?", id) { true }.isNotEmpty() }

    suspend fun profile(id: UUID): Profile = db.tx {
        val genres = favoriteGenres(id)
        query("SELECT email, display_name FROM users WHERE id = ?", id) {
            Profile(it.getString("email"), it.getString("display_name"), genres)
        }.firstOrNull() ?: notFound()
    }

    suspend fun update(id: UUID, input: ProfileInput): Profile {
        val name = displayName(input.displayName)
        db.tx {
            exec("UPDATE users SET display_name = ? WHERE id = ?", name, id)
            saveGenres(id, input.favoriteGenres)
        }
        return profile(id)
    }

    /** Suppression réelle : les clés étrangères effacent aussi playlists, likes, écoutes et sessions. */
    suspend fun delete(id: UUID, password: String) {
        val hash = db.tx { query("SELECT password_hash FROM users WHERE id = ?", id) { it.getString(1) }.firstOrNull() }
        if (!Passwords.verify(password, hash)) throw ApiException(HttpStatusCode.Forbidden, "bad_credentials")
        db.tx { exec("DELETE FROM users WHERE id = ?", id) }
    }

    private fun displayName(raw: String) = raw.trim().also { if (it.length !in 1..50) invalid("name_invalid") }

    private fun Connection.saveGenres(user: UUID, genres: List<String>) {
        val known = query("SELECT DISTINCT genre FROM songs") { it.getString(1) }
        if (!known.containsAll(genres)) invalid("genre_unknown")
        exec("DELETE FROM favorite_genres WHERE user_id = ?", user)
        genres.distinct().forEach { exec("INSERT INTO favorite_genres (user_id, genre) VALUES (?, ?)", user, it) }
    }

    private fun Connection.revokeFamily(fingerprint: String) = exec(
        """UPDATE refresh_tokens SET revoked_at = now() WHERE revoked_at IS NULL
           AND family_id = (SELECT family_id FROM refresh_tokens WHERE token_hash = ?)""",
        fingerprint,
    )

    private fun Connection.openSession(user: UUID, family: UUID = UUID.randomUUID()): TokenPair {
        val refresh = tokens.newRefresh()
        exec(
            "INSERT INTO refresh_tokens (id, user_id, family_id, token_hash, expires_at) VALUES (?, ?, ?, ?, ?)",
            UUID.randomUUID(), user, family, tokens.fingerprint(refresh), OffsetDateTime.now().plus(Tokens.REFRESH_LIFETIME),
        )
        return TokenPair(tokens.access(user), refresh)
    }
}

fun Connection.favoriteGenres(user: UUID): List<String> =
    query("SELECT genre FROM favorite_genres WHERE user_id = ? ORDER BY genre", user) { it.getString(1) }
