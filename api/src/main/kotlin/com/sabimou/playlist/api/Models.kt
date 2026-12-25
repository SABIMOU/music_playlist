package com.sabimou.playlist.api

import io.ktor.http.HttpStatusCode
import kotlinx.serialization.Serializable

@Serializable data class RegisterRequest(
    val email: String,
    val password: String,
    val displayName: String,
    val favoriteGenres: List<String> = emptyList(),
)
@Serializable data class LoginRequest(val email: String, val password: String)
@Serializable data class RefreshRequest(val refreshToken: String)
@Serializable data class PasswordRequest(val password: String)
@Serializable data class TokenPair(val accessToken: String, val refreshToken: String)

@Serializable data class ProfileInput(val displayName: String, val favoriteGenres: List<String> = emptyList())
@Serializable data class Profile(val email: String, val displayName: String, val favoriteGenres: List<String>)

@Serializable data class Song(
    val id: Int,
    val title: String,
    val artist: String,
    val album: String,
    val genre: String,
    val durationSeconds: Int,
    val liked: Boolean,
    val playCount: Int,
)

@Serializable data class PlaylistInput(val name: String, val songIds: List<Int>)
@Serializable data class PlaylistSummary(val id: String, val name: String, val songCount: Int, val durationSeconds: Int)
@Serializable data class Playlist(val id: String, val name: String, val songs: List<Song>)

/** [kind] vaut `artist`, `genre`, `favorite_genre` ou `popular` ; [value] est l'artiste ou le genre concerné. */
@Serializable data class Reason(val kind: String, val value: String = "")
@Serializable data class Recommendation(val song: Song, val reason: Reason)

@Serializable data class ErrorBody(val code: String)

class ApiException(val status: HttpStatusCode, val code: String) : RuntimeException(code)

fun invalid(code: String): Nothing = throw ApiException(HttpStatusCode.UnprocessableEntity, code)
fun unauthorized(code: String): Nothing = throw ApiException(HttpStatusCode.Unauthorized, code)
fun notFound(): Nothing = throw ApiException(HttpStatusCode.NotFound, "not_found")
