package app.wingtipmaps.gateway.controller;

import com.github.benmanes.caffeine.cache.Cache;
import com.github.benmanes.caffeine.cache.Caffeine;
import io.github.bucket4j.Bandwidth;
import io.github.bucket4j.Bucket;
import jakarta.servlet.http.HttpServletRequest;
import java.net.Inet6Address;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.time.Duration;
import java.util.Arrays;

/**
 * How many times a key has asked within a window, and whether one more
 * fits: the magic-link throttle and the paid calls' daily allowance both
 * count this way. One Bucket4j bucket a key, held in a Caffeine cache.
 *
 * <p>Each bucket holds `limit` tokens and refills all of them once per
 * window ({@code refillIntervally}), so a key gets `limit` asks a window
 * and a refused one waits out the window, as the sliding log it replaces
 * made it. The log counted exactly in any window; a bucket counts from
 * its first ask, so a burst across a refill can reach twice the limit.
 *
 * <p>In memory, so a restart forgets what it counted. That is the right
 * trade for a limit that only has to hold back a burst or a runaway day,
 * not account for every call.
 */
public final class SlidingWindowLimiter {

    /** The most keys held; Caffeine evicts the least recently asked past it. */
    static final int MOST_KEYS = 100_000;

    private final Duration window;
    /** A key idle for a window has a full bucket again, so it is let go. */
    private final Cache<String, Bucket> buckets;

    public SlidingWindowLimiter(Duration window) {
        this.window = window;
        this.buckets = Caffeine.newBuilder()
                .maximumSize(MOST_KEYS)
                .expireAfterAccess(window)
                .build();
    }

    /** Whether one more request for `key` fits within the window, and if
     *  so, count it. A key's limit is the one it was first asked with. */
    public boolean allow(String key, int limit) {
        return buckets.get(key, k -> newBucket(limit)).tryConsume(1);
    }

    private Bucket newBucket(int limit) {
        return Bucket.builder()
                .addLimit(Bandwidth.builder()
                        .capacity(limit)
                        .refillIntervally(limit, window)
                        .build())
                .build();
    }

    /**
     * Who is asking, for the per-client limits: the connection's address,
     * an IPv6 caller by its /64.
     *
     * <p>{@code getRemoteAddr()} is the caller here, not a header it
     * wrote: Tomcat's RemoteIpValve ({@code forward-headers-strategy:
     * native}) puts X-Forwarded-For's address in its place only where the
     * connection came from a trusted proxy ({@code
     * server.tomcat.remoteip.internal-proxies}, GATEWAY_TRUSTED_PROXIES;
     * loopback alone where unset), so a phone-mode LAN client cannot
     * rotate the header to dodge a limit. This class once walked the header by
     * hand.
     *
     * <p>An IPv6 caller is counted by its /64, the block one subscriber
     * line or one cloud host is given: keyed per address, one /64 held
     * 2^64 callers, and 30 asks from as many addresses -- the lockout the
     * limits are set against -- took 30 requests.
     */
    public static String clientOf(HttpServletRequest request) {
        return keyOf(request.getRemoteAddr());
    }

    /** An address as the limits count it: IPv4 as it is, IPv6 by its /64. */
    static String keyOf(String address) {
        if (address == null || address.indexOf(':') < 0) {
            return String.valueOf(address);
        }
        try {
            // ofLiteral parses without a DNS lookup, and gives an IPv4
            // address for an IPv4-mapped one (::ffff:192.0.2.1).
            InetAddress parsed = InetAddress.ofLiteral(address);
            if (!(parsed instanceof Inet6Address)) {
                return parsed.getHostAddress();
            }
            byte[] network = Arrays.copyOf(parsed.getAddress(), 16);
            Arrays.fill(network, 8, 16, (byte) 0);
            return InetAddress.getByAddress(network).getHostAddress() + "/64";
        } catch (IllegalArgumentException | UnknownHostException notAnAddress) {
            return address;
        }
    }

    /**
     * An emailed link asked for an address by a caller, counted as the
     * sign-in and deletion links both are: per caller, per address from
     * that caller, and per address from everyone at `addressCallers`
     * times that. The caller is counted first, so a caller already
     * refused spends no address's count; and a stranger spends only their
     * own share of an address, so locking its pilot out takes that many
     * callers.
     */
    public boolean allowLink(String address, String client, int perClient, int perAddress, int addressCallers) {
        return allow("client:" + client, perClient)
                && allow(address + " from " + client, perAddress)
                && allow(address, perAddress * addressCallers);
    }
}
