package com.sabimou.playlist.api

import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.http.Url
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.Application
import io.ktor.server.application.ApplicationCall
import io.ktor.server.application.install
import io.ktor.server.application.log
import io.ktor.server.auth.Authentication
import io.ktor.server.auth.authenticate
import io.ktor.server.auth.jwt.JWTPrincipal
import io.ktor.server.auth.jwt.jwt
import io.ktor.server.auth.principal
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.plugins.BadRequestException
import io.ktor.server.plugins.calllogging.CallLogging
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.plugins.cors.routing.CORS
import io.ktor.server.plugins.origin
import io.ktor.server.plugins.ratelimit.RateLimit
import io.ktor.server.plugins.ratelimit.RateLimitName
import io.ktor.server.plugins.ratelimit.rateLimit
import io.ktor.server.plugins.statuspages.StatusPages
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.delete
import io.ktor.server.routing.get
import io.ktor.server.routing.post
import io.ktor.server.routing.put
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import kotlinx.serialization.json.Json
import java.util.UUID
import kotlin.time.Duration.Companion.minutes

fun main() {
    val config = Config.fromEnv()
    val db = Db(config.dbUrl, config.dbUser, config.dbPassword)
    db.migrate()
    embeddedServer(Netty, port = config.port) { api(config, db) }.start(wait = true)
}

private fun ApplicationCall.userId(): UUID = UUID.fromString(principal<JWTPrincipal>()!!.subject)

private fun ApplicationCall.songId(): Int = parameters["id"]?.toIntOrNull() ?: notFound()

private fun ApplicationCall.playlistId(): UUID = try {
    UUID.fromString(parameters["id"])
} catch (_: IllegalArgumentException) {
    notFound()
}

fun Application.api(config: Config, db: Db) {
    val tokens = Tokens(config.jwtSecret)
    val accounts = Accounts(db, tokens)
    val library = Library(db)

    install(ContentNegotiation) { json(Json { ignoreUnknownKeys = true }) }
    // Le format par défaut journalise méthode, chemin et statut : ni jeton, ni corps de requête.
    install(CallLogging)
    install(CORS) {
        if (!config.production) allowOrigins { Url(it).host == "localhost" }
        allowOrigins { it in config.allowedOrigins }
        allowHeader(HttpHeaders.Authorization)
        allowHeader(HttpHeaders.ContentType)
        allowMethod(HttpMethod.Put)
        allowMethod(HttpMethod.Delete)
    }
    install(RateLimit) {
        register(RateLimitName("auth")) {
            rateLimiter(limit = config.authAttemptsPerMinute, refillPeriod = 1.minutes)
            requestKey { it.request.origin.remoteHost }
        }
    }
    install(StatusPages) {
        exception<ApiException> { call, e -> call.respond(e.status, ErrorBody(e.code)) }
        exception<BadRequestException> { call, _ -> call.respond(HttpStatusCode.BadRequest, ErrorBody("bad_request")) }
        exception<Throwable> { call, e ->
            // Le détail reste dans les journaux, jamais dans la réponse.
            call.application.log.error("Erreur non prévue", e)
            call.respond(HttpStatusCode.InternalServerError, ErrorBody("server_error"))
        }
        status(HttpStatusCode.TooManyRequests) { call, status -> call.respond(status, ErrorBody("too_many_attempts")) }
    }
    install(Authentication) {
        jwt {
            verifier(tokens.verifier)
            // Le compte est relu à chaque appel : un jeton encore valide ne survit pas à une suppression.
            validate { credential ->
                credential.subject?.let(UUID::fromString)?.takeIf { accounts.exists(it) }?.let { JWTPrincipal(credential.payload) }
            }
            challenge { _, _ -> call.respond(HttpStatusCode.Unauthorized, ErrorBody("unauthorized")) }
        }
    }

    routing {
        get("/health") {
            db.tx { query("SELECT 1") { } }
            call.respond(mapOf("status" to "ok"))
        }

        route("/v1") {
            get("/genres") { call.respond(library.genres()) }

            rateLimit(RateLimitName("auth")) {
                post("/auth/register") { call.respond(HttpStatusCode.Created, accounts.register(call.receive())) }
                post("/auth/login") { call.respond(accounts.login(call.receive())) }
            }
            post("/auth/refresh") { call.respond(accounts.refresh(call.receive<RefreshRequest>().refreshToken)) }
            post("/auth/logout") {
                accounts.logout(call.receive<RefreshRequest>().refreshToken)
                call.respond(HttpStatusCode.NoContent)
            }

            authenticate {
                get("/me") { call.respond(accounts.profile(call.userId())) }
                put("/me") { call.respond(accounts.update(call.userId(), call.receive())) }
                post("/me/delete") {
                    accounts.delete(call.userId(), call.receive<PasswordRequest>().password)
                    call.respond(HttpStatusCode.NoContent)
                }

                get("/songs") { call.respond(library.songs(call.userId())) }
                put("/songs/{id}/like") {
                    library.like(call.userId(), call.songId())
                    call.respond(HttpStatusCode.NoContent)
                }
                delete("/songs/{id}/like") {
                    library.unlike(call.userId(), call.songId())
                    call.respond(HttpStatusCode.NoContent)
                }
                post("/songs/{id}/plays") {
                    library.play(call.userId(), call.songId())
                    call.respond(HttpStatusCode.NoContent)
                }

                get("/playlists") { call.respond(library.playlists(call.userId())) }
                post("/playlists") {
                    call.respond(HttpStatusCode.Created, library.createPlaylist(call.userId(), call.receive()))
                }
                get("/playlists/{id}") { call.respond(library.playlist(call.userId(), call.playlistId())) }
                put("/playlists/{id}") {
                    call.respond(library.updatePlaylist(call.userId(), call.playlistId(), call.receive()))
                }
                delete("/playlists/{id}") {
                    library.deletePlaylist(call.userId(), call.playlistId())
                    call.respond(HttpStatusCode.NoContent)
                }

                get("/recommendations") {
                    val limit = call.request.queryParameters["limit"]?.toIntOrNull() ?: 10
                    call.respond(library.recommendations(call.userId(), limit.coerceIn(1, 30)))
                }
            }
        }
    }
}
