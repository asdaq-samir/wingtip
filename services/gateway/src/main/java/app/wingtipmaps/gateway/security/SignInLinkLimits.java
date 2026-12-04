package app.wingtipmaps.gateway.security;

import app.wingtipmaps.gateway.controller.SlidingWindowLimiter;
import app.wingtipmaps.gateway.dto.MagicLinkRequest;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Validator;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Locale;
import org.jspecify.annotations.Nullable;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.web.servlet.util.matcher.PathPatternRequestMatcher;
import org.springframework.security.web.util.matcher.RequestMatcher;
import org.springframework.web.filter.OncePerRequestFilter;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.json.JsonMapper;

/**
 * What comes before Spring Security's one-time-token filters on the two
 * sign-in-link POSTs (SignInLinks): the address read and checked, and
 * each throttled. After the CSRF filter, so a forged request spends no
 * one's count.
 *
 * <p>Asking for a link is counted per caller, per address from that
 * caller, and per address from everyone at {@link SignInLinks#ADDRESS_CALLERS} times
 * that (SlidingWindowLimiter.allowLink), whether or not the address has an
 * account, so the answer still says nothing about who does -- but nobody
 * can fill a stranger's inbox from here, nor lock its pilot out of
 * signing in (Android has no other way in). Using a link is counted per
 * caller, a good link's use too, so neither the review code nor a link's
 * token can be guessed at speed: a pilot presses a link once or twice.
 *
 * <p>Not a bean: Boot would register a Filter bean for every request,
 * outside the security chain.
 */
final class SignInLinkLimits extends OncePerRequestFilter {

    /** The checked address, for SignInLinks' generate-request resolver. */
    static final String ADDRESS = SignInLinkLimits.class.getName() + ".address";

    static final String ASK = "/api/auth/magic-link";
    static final String VERIFY = "/api/auth/magic-link/verify";

    private static final RequestMatcher ASKING =
            PathPatternRequestMatcher.withDefaults().matcher(HttpMethod.POST, ASK);
    private static final RequestMatcher USING =
            PathPatternRequestMatcher.withDefaults().matcher(HttpMethod.POST, VERIFY);

    private final SlidingWindowLimiter recent = new SlidingWindowLimiter(Duration.ofHours(1));
    private final int perAddressPerHour;
    private final int perClientPerHour;
    private final JsonMapper json;
    private final Validator validator;

    SignInLinkLimits(int perAddressPerHour, int perClientPerHour, JsonMapper json, Validator validator) {
        this.perAddressPerHour = perAddressPerHour;
        this.perClientPerHour = perClientPerHour;
        this.json = json;
        this.validator = validator;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String client = SlidingWindowLimiter.clientOf(request);
        if (USING.matches(request) && !recent.allow("verify:" + client, perClientPerHour)) {
            response.setStatus(HttpStatus.TOO_MANY_REQUESTS.value());
            response.setContentType(MediaType.TEXT_PLAIN_VALUE);
            response.setCharacterEncoding(StandardCharsets.UTF_8);
            response.getWriter().write("Too many sign-in links were tried from here. Try again in an hour.");
            return;
        }
        if (ASKING.matches(request)) {
            MagicLinkRequest asked = read(request);
            if (asked == null || !validator.validate(asked).isEmpty()) {
                response.setStatus(HttpStatus.BAD_REQUEST.value());
                return;
            }
            if (!recent.allowLink(
                    "email:" + asked.email().toLowerCase(Locale.ROOT),
                    client,
                    perClientPerHour,
                    perAddressPerHour,
                    SignInLinks.ADDRESS_CALLERS)) {
                answerThrottled(request, response);
                return;
            }
            request.setAttribute(ADDRESS, asked.email());
        }
        chain.doFilter(request, response);
    }

    /** The JSON body the apps send, or the /connect page's form, which runs no script. */
    private @Nullable MagicLinkRequest read(HttpServletRequest request) throws IOException {
        if (SignInLinks.fromForm(request)) {
            return new MagicLinkRequest(request.getParameter("email"));
        }
        try {
            return json.readValue(request.getInputStream(), MagicLinkRequest.class);
        } catch (JacksonException notJson) {
            return null;
        }
    }

    private static void answerThrottled(HttpServletRequest request, HttpServletResponse response) {
        if (SignInLinks.fromForm(request)) {
            response.setStatus(HttpStatus.SEE_OTHER.value());
            response.setHeader("Location", "/connect?throttled=1");
        } else {
            response.setStatus(HttpStatus.TOO_MANY_REQUESTS.value());
        }
    }
}
