package com.sabimou.playlist.api

data class Config(
    val port: Int,
    val dbUrl: String,
    val dbUser: String,
    val dbPassword: String,
    val jwtSecret: String,
    val production: Boolean,
    val allowedOrigins: List<String>,
    val authAttemptsPerMinute: Int = 10,
) {
    init {
        require(jwtSecret.length >= 32) { "JWT_SECRET doit contenir au moins 32 caractères" }
    }

    companion object {
        private const val DEV_SECRET = "secret-de-developpement-a-ne-pas-deployer"

        fun fromEnv(env: Map<String, String> = System.getenv()): Config {
            val production = env["APP_ENV"] == "production"

            // En production, l'absence d'un secret arrête le démarrage au lieu d'utiliser une valeur connue.
            fun secret(name: String, devValue: String): String =
                env[name] ?: if (production) error("Variable $name manquante") else devValue

            return Config(
                port = env["PORT"]?.toInt() ?: 8080,
                dbUrl = env["DB_URL"] ?: "jdbc:postgresql://localhost:5432/playlist",
                dbUser = env["DB_USER"] ?: "playlist",
                dbPassword = secret("DB_PASSWORD", "playlist"),
                jwtSecret = secret("JWT_SECRET", DEV_SECRET),
                production = production,
                allowedOrigins = env["ALLOWED_ORIGINS"]?.split(",")?.filter { it.isNotBlank() }.orEmpty(),
            )
        }
    }
}
