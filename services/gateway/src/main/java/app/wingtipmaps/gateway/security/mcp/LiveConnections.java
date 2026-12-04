package app.wingtipmaps.gateway.security.mcp;

import com.github.benmanes.caffeine.cache.Cache;
import com.github.benmanes.caffeine.cache.Caffeine;
import com.github.benmanes.caffeine.cache.Expiry;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.HexFormat;
import java.util.concurrent.atomic.AtomicLong;
import org.springframework.stereotype.Component;

/**
 * ConnectorGrants#live's yes for one access token, kept a short while: the planner asks before
 * every MCP tool call, dozens a chat, and each ask read the pilot's
 * connections and parsed each one's whole row.
 *
 * <p>Only a live answer is kept, and never past {@link #KEPT} nor past the
 * moment the token runs out, so a token that
 * expires on its own is never taken as live after its own expiry. Every
 * change this app makes to a pilot's connections forgets the pilot's
 * answers at once: a token saved, rotated or revoked (/oauth2/revoke saves
 * it invalidated), a connection removed for a replayed refresh token
 * (RotatedRefreshTokens), and every connection ended with the account
 * (ConnectorGrants#forget). What {@link #KEPT} bounds is only a change made
 * to the tables behind this process's back -- by hand, or by a second
 * gateway, which the deployment does not run (docs/SECURITY.md).
 */
@Component
public class LiveConnections {

    /** How long a live answer is kept at most. */
    static final Duration KEPT = Duration.ofSeconds(60);

    /** One access token of a pilot's through one client: the pilot's id as
     *  the principal's name, the client's id, and the token's SHA-256 (the
     *  token itself is not held), so a yes for one token is never a yes
     *  for another. */
    private record Key(String principal, String clientId, String token) {

        static Key of(long pilotId, String clientId, String accessToken) {
            try {
                byte[] digest =
                        MessageDigest.getInstance("SHA-256").digest(accessToken.getBytes(StandardCharsets.UTF_8));
                return new Key(Long.toString(pilotId), clientId, HexFormat.of().formatHex(digest));
            } catch (NoSuchAlgorithmException e) {
                throw new IllegalStateException("every JVM has SHA-256", e);
            }
        }
    }

    /** The most answers kept; Caffeine evicts the least recently used past it. */
    private static final int MANY = 10_000;

    /** Each answer lives as long as its own lifetime (KEPT, or the token's
     *  remaining life if shorter): Caffeine drops it then, on this clock. */
    private final Cache<Key, Duration> liveFor;
    /** Raised by every forget: an answer read from the tables while one
     *  happened is not kept, as it may be from before the change. */
    private final AtomicLong changes = new AtomicLong();

    private final Clock clock;

    public LiveConnections() {
        this(Clock.systemUTC());
    }

    LiveConnections(Clock clock) {
        this.clock = clock;
        this.liveFor = Caffeine.newBuilder()
                .maximumSize(MANY)
                .ticker(() -> ChronoUnit.NANOS.between(Instant.EPOCH, clock.instant()))
                .expireAfter(Expiry.<Key, Duration>writing((key, lifetime) -> lifetime))
                .build();
    }

    /** Whether a live answer is kept for this token, still in time. */
    boolean isLive(long pilotId, String clientId, String accessToken) {
        return liveFor.getIfPresent(Key.of(pilotId, clientId, accessToken)) != null;
    }

    /** Taken before the tables are read, and handed to {@link #live}. */
    long changes() {
        return changes.get();
    }

    /** A live answer read from the tables after {@link #changes} gave
     *  {@code seen}, kept until {@code firstExpiry} (the token's own
     *  expiry; null for none) or {@link #KEPT}, the sooner; not kept where
     *  a forget came in between. */
    void live(long pilotId, String clientId, String accessToken, Instant firstExpiry, long seen) {
        Duration lifetime = KEPT;
        if (firstExpiry != null) {
            Duration untilExpiry = Duration.between(clock.instant(), firstExpiry);
            if (untilExpiry.compareTo(lifetime) < 0) {
                lifetime = untilExpiry;
            }
        }
        if (lifetime.isNegative() || lifetime.isZero()) {
            return;
        }
        Key key = Key.of(pilotId, clientId, accessToken);
        liveFor.put(key, lifetime);
        if (changes.get() != seen) {
            liveFor.invalidate(key);
        }
    }

    /** Every answer kept for the principal (the pilot's id) forgotten. */
    void forget(String principal) {
        changes.incrementAndGet();
        liveFor.asMap().keySet().removeIf(k -> k.principal().equals(principal));
    }
}
