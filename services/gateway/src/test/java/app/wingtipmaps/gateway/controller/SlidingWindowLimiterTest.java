package app.wingtipmaps.gateway.controller;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.time.Duration;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;

/** Who a caller is counted as, and the window itself. Which address
 *  Tomcat hands over (X-Forwarded-For from a trusted proxy alone) is
 *  RemoteIpTest's. */
class SlidingWindowLimiterTest {

    private static MockHttpServletRequest from(String remote) {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setRemoteAddr(remote);
        request.addHeader("X-Forwarded-For", "203.0.113.9");
        return request;
    }

    @Test
    void theCallerIsTheConnectionsAddress_neverAHeaderItWrote() {
        assertEquals("192.168.1.50", SlidingWindowLimiter.clientOf(from("192.168.1.50")));
    }

    /** Round 4's security review, M1: one /64 is 2^64 addresses. */
    @Test
    void anIpv6CallerIsCountedByItsSlash64() {
        String one = SlidingWindowLimiter.clientOf(from("2001:db8:1:2:aaaa:bbbb:cccc:dddd"));
        String other = SlidingWindowLimiter.clientOf(from("2001:0db8:0001:0002:0:0:0:1"));
        assertEquals("2001:db8:1:2:0:0:0:0/64", one);
        assertEquals(one, other);
        assertNotEquals(one, SlidingWindowLimiter.clientOf(from("2001:db8:1:3::1")));
        // An IPv4 caller as it is, mapped into IPv6 or not.
        assertEquals("192.0.2.1", SlidingWindowLimiter.clientOf(from("::ffff:192.0.2.1")));
        assertEquals("192.0.2.1", SlidingWindowLimiter.clientOf(from("192.0.2.1")));
    }

    @Test
    void anIpv6SprayFromOneSlash64IsOneCaller() {
        SlidingWindowLimiter limiter = new SlidingWindowLimiter(Duration.ofHours(1));
        for (int i = 0; i < 20; i++) {
            assertTrue(
                    limiter.allow(SlidingWindowLimiter.clientOf(from("2001:db8::" + Integer.toHexString(i + 1))), 20));
        }
        assertFalse(limiter.allow(SlidingWindowLimiter.clientOf(from("2001:db8::ffff")), 20));
    }

    @Test
    void aKeyGetsItsLimitAWindowAndOthersAreUnaffected() {
        SlidingWindowLimiter limiter = new SlidingWindowLimiter(Duration.ofHours(1));
        for (int i = 0; i < 3; i++) {
            assertTrue(limiter.allow("a", 3));
        }
        assertFalse(limiter.allow("a", 3));
        assertTrue(limiter.allow("b", 3));
    }

    @Test
    void anAddressFromManyCallersIsHeldAtItsShareTimesCallers() {
        SlidingWindowLimiter limiter = new SlidingWindowLimiter(Duration.ofHours(1));
        // 2 an address per caller, 3 callers' worth in all: the 7th ask from 4 callers is refused.
        for (int caller = 0; caller < 3; caller++) {
            assertTrue(limiter.allowLink("email:x", "c" + caller, 10, 2, 3));
            assertTrue(limiter.allowLink("email:x", "c" + caller, 10, 2, 3));
        }
        assertFalse(limiter.allowLink("email:x", "c3", 10, 2, 3));
    }
}
