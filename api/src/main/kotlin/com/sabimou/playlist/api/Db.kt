package com.sabimou.playlist.api

import com.zaxxer.hikari.HikariConfig
import com.zaxxer.hikari.HikariDataSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.flywaydb.core.Flyway
import java.sql.Connection
import java.sql.PreparedStatement
import java.sql.ResultSet
import java.util.UUID

/** Accès SQL : une transaction par appel à [tx], annulée si le bloc lève une exception. */
class Db(url: String, user: String, password: String) : AutoCloseable {
    private val pool = HikariDataSource(
        HikariConfig().apply {
            jdbcUrl = url
            username = user
            this.password = password
            maximumPoolSize = 10
            isAutoCommit = false
        },
    )

    fun migrate() {
        Flyway.configure().dataSource(pool).load().migrate()
    }

    suspend fun <T> tx(block: Connection.() -> T): T = withContext(Dispatchers.IO) {
        pool.connection.use { connection ->
            try {
                connection.block().also { connection.commit() }
            } catch (e: Throwable) {
                connection.rollback()
                throw e
            }
        }
    }

    override fun close() = pool.close()
}

private fun PreparedStatement.bind(params: Array<out Any?>) =
    params.forEachIndexed { i, value -> setObject(i + 1, value) }

/** Les valeurs passent toujours en paramètres, jamais par concaténation dans la requête. */
fun <T> Connection.query(sql: String, vararg params: Any?, map: (ResultSet) -> T): List<T> =
    prepareStatement(sql).use { statement ->
        statement.bind(params)
        statement.executeQuery().use { rows -> buildList { while (rows.next()) add(map(rows)) } }
    }

fun Connection.exec(sql: String, vararg params: Any?): Int =
    prepareStatement(sql).use { statement ->
        statement.bind(params)
        statement.executeUpdate()
    }

fun ResultSet.uuid(column: String): UUID = getObject(column, UUID::class.java)
