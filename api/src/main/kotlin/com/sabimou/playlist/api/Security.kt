package com.sabimou.playlist.api

import com.auth0.jwt.JWT
import com.auth0.jwt.JWTVerifier
import com.auth0.jwt.algorithms.Algorithm
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.bouncycastle.crypto.generators.Argon2BytesGenerator
import org.bouncycastle.crypto.params.Argon2Parameters
import java.security.MessageDigest
import java.security.SecureRandom
import java.time.Duration
import java.time.Instant
import java.util.Base64
import java.util.UUID

private val random = SecureRandom()
private fun randomBytes(size: Int) = ByteArray(size).also(random::nextBytes)

/** Hachage Argon2id : 19 Mio de mémoire, 2 passes, 1 fil. */
object Passwords {
    private const val MEMORY_KIB = 19_456
    private const val ITERATIONS = 2
    private val b64 = Base64.getEncoder().withoutPadding()

    /** Haché comparé quand l'adresse est inconnue, pour que la réponse prenne le même temps. */
    private val decoy by lazy { hashNow("mot-de-passe-factice") }

    suspend fun hash(password: String): String = withContext(Dispatchers.Default) { hashNow(password) }

    suspend fun verify(password: String, stored: String?): Boolean = withContext(Dispatchers.Default) {
        val (salt, expected) = (stored ?: decoy).split('$').map { Base64.getDecoder().decode(it) }
        MessageDigest.isEqual(derive(password, salt), expected) && stored != null
    }

    private fun hashNow(password: String): String {
        val salt = randomBytes(16)
        return b64.encodeToString(salt) + "$" + b64.encodeToString(derive(password, salt))
    }

    private fun derive(password: String, salt: ByteArray): ByteArray {
        val params = Argon2Parameters.Builder(Argon2Parameters.ARGON2_id)
            .withMemoryAsKB(MEMORY_KIB).withIterations(ITERATIONS).withParallelism(1).withSalt(salt).build()
        return ByteArray(32).also { Argon2BytesGenerator().apply { init(params) }.generateBytes(password.toCharArray(), it) }
    }
}

class Tokens(secret: String) {
    private val algorithm = Algorithm.HMAC256(secret)
    val verifier: JWTVerifier = JWT.require(algorithm).withIssuer(ISSUER).build()

    fun access(userId: UUID): String = JWT.create()
        .withIssuer(ISSUER)
        .withSubject(userId.toString())
        .withJWTId(UUID.randomUUID().toString())
        .withExpiresAt(Instant.now().plus(ACCESS_LIFETIME))
        .sign(algorithm)

    /** Jeton opaque. Seule son empreinte est stockée, donc une fuite de la base ne donne pas de session. */
    fun newRefresh(): String = Base64.getUrlEncoder().withoutPadding().encodeToString(randomBytes(32))

    fun fingerprint(token: String): String =
        MessageDigest.getInstance("SHA-256").digest(token.encodeToByteArray()).toHexString()

    companion object {
        const val ISSUER = "playlist"
        val ACCESS_LIFETIME: Duration = Duration.ofMinutes(15)
        val REFRESH_LIFETIME: Duration = Duration.ofDays(30)
    }
}
