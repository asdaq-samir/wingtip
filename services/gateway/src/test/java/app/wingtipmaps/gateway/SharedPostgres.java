package app.wingtipmaps.gateway;

import java.sql.DriverManager;
import java.sql.SQLException;
import java.util.concurrent.atomic.AtomicInteger;
import org.testcontainers.postgresql.PostgreSQLContainer;

/**
 * One Postgres for the whole test run (Testcontainers' singleton pattern),
 * started on first use and stopped by Ryuk when the JVM ends, instead of one
 * container, about three seconds of start, per test class. Each class still
 * gets a database of its own on it, so no class sees another's rows and a
 * Spring context keyed by its URL is never shared across classes, as before.
 */
public final class SharedPostgres {

    // Each class's Spring context stays cached with its own pool (Hikari's
    // ten connections) until the JVM ends, so the 21 classes on one server
    // need more than Postgres's default 100 connections: main's run after
    // #594 failed "FATAL: sorry, too many clients already" at the twelfth.
    private static final PostgreSQLContainer SERVER =
            new PostgreSQLContainer("postgres:18").withCommand("postgres", "-c", "max_connections=400");
    private static final AtomicInteger NEXT = new AtomicInteger();

    static {
        SERVER.start();
    }

    private SharedPostgres() {}

    /** A fresh, empty database on the shared server, as a container Spring's
     *  @ServiceConnection reads its URL and login from; it is never started. */
    public static PostgreSQLContainer database() {
        var name = "t" + NEXT.incrementAndGet();
        try (var connection =
                        DriverManager.getConnection(SERVER.getJdbcUrl(), SERVER.getUsername(), SERVER.getPassword());
                var statement = connection.createStatement()) {
            statement.execute("CREATE DATABASE " + name);
        } catch (SQLException e) {
            throw new IllegalStateException("No database " + name + " on the shared Postgres", e);
        }
        return new PostgreSQLContainer("postgres:18") {
            @Override
            public String getJdbcUrl() {
                return SERVER.getJdbcUrl().replaceFirst("/[^/?]+(\\?|$)", "/" + name + "$1");
            }

            @Override
            public String getDatabaseName() {
                return name;
            }

            @Override
            public String getUsername() {
                return SERVER.getUsername();
            }

            @Override
            public String getPassword() {
                return SERVER.getPassword();
            }
        };
    }
}
