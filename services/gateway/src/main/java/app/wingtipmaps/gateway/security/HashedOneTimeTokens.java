package app.wingtipmaps.gateway.security;

import app.wingtipmaps.gateway.domain.MagicLink;
import app.wingtipmaps.gateway.repository.MagicLinkRepository;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.Optional;
import java.util.regex.Pattern;
import org.jspecify.annotations.Nullable;
import org.springframework.security.authentication.ott.DefaultOneTimeToken;
import org.springframework.security.authentication.ott.GenerateOneTimeTokenRequest;
import org.springframework.security.authentication.ott.OneTimeToken;
import org.springframework.security.authentication.ott.OneTimeTokenAuthenticationToken;
import org.springframework.security.authentication.ott.OneTimeTokenService;

/**
 * Spring Security's one-time tokens (oneTimeTokenLogin), kept in the
 * magic_links table as a SHA-256 of the token rather than the token.
 * Spring's own JdbcOneTimeTokenService stores the token itself, and a row
 * is a bearer credential for the address it names: hashed, nothing that
 * can sign someone in sits in the database, a backup or a slow query log
 * in cleartext, as a password column holds a hash (MagicLink).
 *
 * <p>One instance a purpose: the emailed sign-in link, and the link that
 * deletes an account without the app (DeleteAccountController). The hash
 * is taken over the purpose and the token, so a sign-in link's row can
 * never delete an account and a deletion link's can never sign anyone in.
 *
 * <p>A token is 32 random bytes, base64url without padding (256 bits;
 * Spring's own services use a UUID's 122). Using one is a single
 * UPDATE ... WHERE unused and unexpired (MagicLinkRepository
 * .consumeIfUsable), so two requests racing one token cannot both win.
 */
public final class HashedOneTimeTokens implements OneTimeTokenService {

    /** How long an emailed link works, sign-in or deletion. */
    public static final Duration LIFETIME = Duration.ofMinutes(15);

    private static final Pattern SHAPE = Pattern.compile("[A-Za-z0-9_-]{43}");
    private static final String DELETION = "delete-account:";

    private final MagicLinkRepository links;
    private final String purpose;
    private final SecureRandom random = new SecureRandom();

    private HashedOneTimeTokens(MagicLinkRepository links, String purpose) {
        this.links = links;
        this.purpose = purpose;
    }

    /** The emailed sign-in link's tokens. */
    public static HashedOneTimeTokens forSignIn(MagicLinkRepository links) {
        return new HashedOneTimeTokens(links, "");
    }

    /** The account-deletion link's tokens: good for deletion alone. */
    public static HashedOneTimeTokens forDeletion(MagicLinkRepository links) {
        return new HashedOneTimeTokens(links, DELETION);
    }

    @Override
    public OneTimeToken generate(GenerateOneTimeTokenRequest request) {
        Instant now = Instant.now();
        // A row past its expiry signs nobody in; keeping it only grows the table.
        links.deleteExpiredBefore(now.minus(Duration.ofDays(1)));
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
        Instant expires = now.plus(request.getExpiresIn());
        links.save(new MagicLink(request.getUsername(), hashOf(token), expires));
        return new DefaultOneTimeToken(token, request.getUsername(), expires);
    }

    /** The token used up and the address it was for; null when it was
     *  used before, expired or never made, three cases kept alike. */
    @Override
    public @Nullable OneTimeToken consume(OneTimeTokenAuthenticationToken authentication) {
        String token = authentication.getTokenValue();
        if (!isToken(token)) {
            return null;
        }
        String hash = hashOf(token);
        if (links.consumeIfUsable(hash, Instant.now()) == 0) {
            return null;
        }
        MagicLink link = links.findByTokenHash(hash).orElseThrow();
        return new DefaultOneTimeToken(token, link.getEmail(), link.getExpiresAt());
    }

    /** The address a still-usable token is for, nothing used up: what the
     *  page a link opens shows before the pilot presses its button. */
    public Optional<String> addressFor(@Nullable String token) {
        if (!isToken(token)) {
            return Optional.empty();
        }
        Instant now = Instant.now();
        return links.findByTokenHash(hashOf(token))
                .filter(link ->
                        link.getConsumedAt() == null && link.getExpiresAt().isAfter(now))
                .map(MagicLink::getEmail);
    }

    /** Only a token of the shape {@link #generate} makes: anything else is
     *  no link's, whichever row its hash might match. A deletion link's
     *  "delete-account:" and token, sent as a sign-in token, once matched
     *  that row and signed its holder in. */
    private static boolean isToken(@Nullable String token) {
        return token != null && SHAPE.matcher(token).matches();
    }

    private String hashOf(String token) {
        return hash(purpose + token);
    }

    /** SHA-256, as hex: what a row's token_hash holds. */
    public static String hash(String value) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException e) {
            // Every JVM has SHA-256 (the JCA's baseline).
            throw new IllegalStateException(e);
        }
    }
}
