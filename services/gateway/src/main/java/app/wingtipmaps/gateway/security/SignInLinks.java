package app.wingtipmaps.gateway.security;

import app.wingtipmaps.gateway.config.AppProperties;
import app.wingtipmaps.gateway.repository.MagicLinkRepository;
import app.wingtipmaps.gateway.service.Mailer;
import app.wingtipmaps.gateway.service.PilotService;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.validation.Validator;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Objects;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.security.authentication.AuthenticationProvider;
import org.springframework.security.authentication.ott.GenerateOneTimeTokenRequest;
import org.springframework.security.authentication.ott.InvalidOneTimeTokenException;
import org.springframework.security.authentication.ott.OneTimeToken;
import org.springframework.security.authentication.ott.OneTimeTokenAuthenticationToken;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.core.Authentication;
import org.springframework.security.web.authentication.ott.GenerateOneTimeTokenFilter;
import org.springframework.security.web.authentication.ott.OneTimeTokenGenerationSuccessHandler;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;
import tools.jackson.databind.json.JsonMapper;

/**
 * The emailed sign-in link, as Spring Security's one-time-token login
 * (oneTimeTokenLogin) at the addresses the apps already use: POST
 * /api/auth/magic-link asks for a link (always 202, known address or not,
 * so nobody can tell who has an account), and POST
 * /api/auth/magic-link/verify with its token signs in. The link itself
 * opens the planner's own dialog (MagicLinkController), which names the
 * account and posts the token only when the pilot presses Sign in.
 *
 * <p>What is this app's own: tokens kept hashed (HashedOneTimeTokens),
 * the throttles (SignInLinkLimits), the email, the pilot made or found
 * only once the link proves the address (PilotService.fromVerifiedEmail),
 * the store reviewers' code (ReviewSignIn), and where a sign-in lands
 * (SignInLanding). The filter chain does the rest as for Google and
 * Apple: CSRF, a new session and a new CSRF token on sign-in, the context
 * saved in the session.
 */
@Component
public class SignInLinks {

    /** How many callers' worth of asks one address takes an hour in all
     *  (SignInLinkLimits); the deletion link is held the same way. */
    public static final int ADDRESS_CALLERS = 6;

    private static final Logger log = LoggerFactory.getLogger(SignInLinks.class);
    private static final String REFUSED =
            "This link has expired or was already used. Ask for a new one from the Pilot menu.";

    private final HashedOneTimeTokens tokens;
    private final PilotService pilots;
    private final Mailer mailer;
    private final ReviewSignIn review;
    private final SignInLinkLimits limits;
    /** Where the emailed link points, e.g. https://planner.example.com.
     *  Never the request's own Host or X-Forwarded-Host: those are the
     *  caller's to set, and a link built from them sends the victim's
     *  token to whichever host the caller named. */
    private final String publicBaseUrl;

    public SignInLinks(
            MagicLinkRepository links,
            PilotService pilots,
            Mailer mailer,
            Optional<ReviewSignIn> review,
            AppProperties app,
            JsonMapper json,
            Validator validator) {
        this.tokens = HashedOneTimeTokens.forSignIn(links);
        this.pilots = pilots;
        this.mailer = mailer;
        this.review = review.orElse(ReviewSignIn.OFF);
        this.limits = new SignInLinkLimits(
                app.magicLink().perAddressPerHour(), app.magicLink().perClientPerHour(), json, validator);
        this.publicBaseUrl = app.publicBaseUrl().replaceAll("/+$", "");
        // A deployment that can send the email must say where the link
        // goes; building it from the request is only for a machine that
        // sends nothing (the link is logged, not mailed).
        if (!app.mail().host().isBlank() && publicBaseUrl.isBlank()) {
            throw new IllegalStateException(
                    "APP_PUBLIC_BASE_URL (app.public-base-url) must be set when MAIL_HOST is: the sign-in link is built from it");
        }
    }

    /** The sign-in link's filters on the app's chain (SecurityConfig). */
    public void configure(HttpSecurity http) {
        http.addFilterBefore(limits, GenerateOneTimeTokenFilter.class);
        http.oneTimeTokenLogin(ott -> ott.tokenService(tokens)
                .tokenGeneratingUrl(SignInLinkLimits.ASK)
                .generateRequestResolver(request -> {
                    Object address = request.getAttribute(SignInLinkLimits.ADDRESS);
                    return address == null
                            ? null
                            : new GenerateOneTimeTokenRequest(address.toString(), HashedOneTimeTokens.LIFETIME);
                })
                .tokenGenerationSuccessHandler(emailed())
                .loginProcessingUrl(SignInLinkLimits.VERIFY)
                // A missing token is refused as a bad one is, not let through.
                .authenticationConverter(request -> new OneTimeTokenAuthenticationToken(
                        Objects.requireNonNullElse(request.getParameter("token"), "")))
                .authenticationProvider(provider())
                .successHandler(
                        (request, response, authentication) -> response.sendRedirect(pilots.current(authentication)
                                .map(pilot -> SignInLanding.after(pilot, request))
                                .orElse("/app/plan")))
                .failureHandler((request, response, failed) -> refuse(response))
                // The planner's dialog is the page a link opens, so neither
                // Spring's submit page nor its /login page is served.
                .showDefaultSubmitPage(false)
                .loginPage("/app/plan"));
    }

    /** The link's token, or the review account's code, to the pilot it signs in. */
    private AuthenticationProvider provider() {
        return new AuthenticationProvider() {
            @Override
            public Authentication authenticate(Authentication authentication) {
                OneTimeTokenAuthenticationToken asked = (OneTimeTokenAuthenticationToken) authentication;
                // The review account's fixed code, where the owner turned it on
                // for a store review (ReviewSignIn): that account alone, no link used up.
                String address = review.accountFor(asked.getTokenValue())
                        .or(() -> Optional.ofNullable(tokens.consume(asked)).map(OneTimeToken::getUsername))
                        .orElseThrow(() -> new InvalidOneTimeTokenException("No usable link"));
                return new MagicLinkAuthenticationToken(
                        pilots.fromVerifiedEmail(address).getEmail());
            }

            @Override
            public boolean supports(Class<?> authentication) {
                return OneTimeTokenAuthenticationToken.class.isAssignableFrom(authentication);
            }
        };
    }

    /** The link emailed, then the same answer for every address. */
    private OneTimeTokenGenerationSuccessHandler emailed() {
        return (request, response, token) -> {
            send(token.getUsername(), base(request) + SignInLinkLimits.VERIFY + "?token=" + token.getTokenValue());
            if (fromForm(request)) {
                response.setStatus(HttpStatus.SEE_OTHER.value());
                response.setHeader("Location", "/connect?sent=1");
            } else {
                response.setStatus(HttpStatus.ACCEPTED.value());
            }
        };
    }

    /** Whether the ask came from the /connect page's form, answered with that page again. */
    static boolean fromForm(HttpServletRequest request) {
        String type = request.getContentType();
        return type != null && type.startsWith(MediaType.APPLICATION_FORM_URLENCODED_VALUE);
    }

    private String base(HttpServletRequest request) {
        return publicBaseUrl.isBlank()
                ? ServletUriComponentsBuilder.fromRequestUri(request)
                        .replacePath("")
                        .replaceQuery(null)
                        .build()
                        .toUriString()
                : publicBaseUrl;
    }

    private void send(String to, String link) {
        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setTo(to);
            message.setSubject("Sign in to Wingtip Maps");
            // The link last, alone on its line: what reads the email for it
            // (the tests, the e2e sign-in) takes it from there to the end.
            message.setText("Sign in to Wingtip Maps with this link. It works once, for 15 minutes. "
                    + "If you did not ask to sign in, you can ignore this email.\n\n" + link);
            mailer.send(message);
        } catch (RuntimeException e) {
            // An unreachable or unset mail server is an expected state
            // here: logged, not thrown, so asking for a link is never a 500.
            // Neither the address nor the exception's text, which names
            // the addresses it failed on: the logs are kept 30 days and
            // outlive a deleted account (docs/privacy-inventory.md, "Logs").
            log.warn("Could not send a magic-link email: {}", e.getClass().getSimpleName());
        }
    }

    private static void refuse(HttpServletResponse response) throws IOException {
        response.setStatus(HttpStatus.BAD_REQUEST.value());
        response.setContentType(MediaType.TEXT_PLAIN_VALUE);
        response.setCharacterEncoding(StandardCharsets.UTF_8);
        response.getWriter().write(REFUSED);
    }
}
