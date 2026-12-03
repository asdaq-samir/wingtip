package app.wingtipmaps.gateway.security;

import static org.assertj.core.api.Assertions.assertThat;

import app.wingtipmaps.gateway.config.TestAppProperties;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.security.config.oauth2.client.CommonOAuth2Provider;
import org.springframework.security.oauth2.client.registration.InMemoryClientRegistrationRepository;

/** The providers the sign-in dialog offers are the ones registered, and
 *  only those: a button for one that is not opened a blank 401. */
class SignInOptionsTest {

    @Test
    void theProvidersAreTheRegisteredOnes() {
        var google = CommonOAuth2Provider.GOOGLE
                .getBuilder("google")
                .clientId("id")
                .clientSecret("secret")
                .build();
        var config = new SecurityConfig(
                Optional.of(new InMemoryClientRegistrationRepository(google)), TestAppProperties.with());
        assertThat(config.signInOptions().providers()).containsExactly("google");
        assertThat(config.signInOptions().access()).isEqualTo(SignInOptions.Access.SIGN_IN);
    }

    @Test
    void noneWhereOnlyTheEmailedLinkSignsIn() {
        var config = new SecurityConfig(Optional.empty(), TestAppProperties.with("spring.mail.host", "mailpit"));
        assertThat(config.signInOptions().providers()).isEmpty();
        assertThat(config.signInOptions().access()).isEqualTo(SignInOptions.Access.SIGN_IN);
    }

    /** With no sign-in, open writes say OPEN, and nothing said is CLOSED
     *  (SecurityRulesTest reads it from /api/auth/capabilities). */
    @Test
    void withNoSignInOpenWritesAreOpenAndNothingSaidIsClosed() {
        var open = new SecurityConfig(Optional.empty(), TestAppProperties.with("app.open-writes", "true"));
        assertThat(open.signInOptions().access()).isEqualTo(SignInOptions.Access.OPEN);
        assertThat(open.signInOptions().providers()).isEmpty();
        var closed = new SecurityConfig(Optional.empty(), TestAppProperties.with());
        assertThat(closed.signInOptions().access()).isEqualTo(SignInOptions.Access.CLOSED);
    }
}
