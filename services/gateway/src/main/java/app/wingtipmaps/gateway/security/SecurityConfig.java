package app.wingtipmaps.gateway.security;

import app.wingtipmaps.gateway.config.AppProperties;
import app.wingtipmaps.gateway.controller.UpstreamRoutes;
import app.wingtipmaps.gateway.service.PilotService;
import jakarta.servlet.Filter;
import java.net.URI;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.security.authorization.AuthorizationDecision;
import org.springframework.security.authorization.AuthorizationManager;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configuration.EnableWebSecurity;
import org.springframework.security.core.Authentication;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClient;
import org.springframework.security.oauth2.client.OAuth2AuthorizedClientService;
import org.springframework.security.oauth2.client.authentication.OAuth2AuthenticationToken;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.security.oauth2.client.registration.InMemoryClientRegistrationRepository;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.access.intercept.RequestAuthorizationContext;
import org.springframework.security.web.authentication.HttpStatusEntryPoint;
import org.springframework.security.web.authentication.logout.HttpStatusReturningLogoutSuccessHandler;
import org.springframework.security.web.header.HeaderWriterFilter;
import org.springframework.security.web.header.writers.ReferrerPolicyHeaderWriter.ReferrerPolicy;
import org.springframework.security.web.savedrequest.NullRequestCache;

/**
 * Who may call what.
 *
 * <p>Two kinds of resource, split on whether the answer depends on who is
 * asking. A planned route is the same for everyone who plans that corridor
 * and stays public. A pilot's aeroplanes and filed flights are theirs,
 * and require a session. Writes through the planner (checkpoint notes,
 * corridor builds) and the billed narrative sit in between: open where
 * nobody can sign in, a session's job as soon as somebody can.
 *
 * <p>Work on the model rather than on a flight -- rating detections,
 * starting a retrain or a chart refresh, the stack's own status and its
 * services -- is the developer's, and once anyone can sign in it needs
 * {@link app.wingtipmaps.gateway.domain.PilotRole#DEVELOPER} (see
 * {@link DeveloperOnly}), not just a session. The page hides that work
 * from a plain pilot as well, but the page is not what refuses it.
 *
 * <p>Sign-in is Google, Apple, or a magic link, and the session is the
 * servlet container's -- there is no token minting, refreshing or
 * revocation of our own here, which is the point of choosing OIDC (and,
 * for email, a one-time link rather than a password) over rolling it.
 * {@code oauth2Login} is registered only when {@link OAuthClientsConfig}
 * actually produced a {@link ClientRegistrationRepository} -- i.e. at
 * least one of Google/Apple has real credentials -- and the failure mode
 * when neither does is that protected endpoints return 401 with no OIDC
 * way to log in (the magic-link endpoints below are separate from this
 * and work independently). That is deliberate: an unconfigured
 * deployment should refuse callers, not admit them.
 */
@Configuration
@EnableWebSecurity
public class SecurityConfig {

    private final boolean oauthConfigured;
    private final String contentSecurityPolicy;
    // HSTS is right behind a TLS-terminating load balancer and wrong on
    // the local HTTPS port (HttpsConnectorConfig): a browser that once
    // opened https://localhost:8443 would remember to upgrade every
    // http://localhost:8080 after it, and the plain port is the one
    // everything on this machine uses. Off locally (docker-compose.yml),
    // on by default.
    private final boolean hsts;
    /** The public address's host where that address is https, else null:
     *  see the redirect at the end of the filter chain. */
    private final String httpsHost;

    private final SignInOptions signIn;

    SecurityConfig(Optional<ClientRegistrationRepository> clientRegistrations, AppProperties app) {
        String mailHost = app.mail().host();
        String chartTilesOrigin = app.chartTilesOrigin();
        boolean hsts = app.hsts();
        boolean openWrites = app.openWrites();
        String publicBaseUrl = app.publicBaseUrl();
        this.hsts = hsts;
        this.httpsHost =
                publicBaseUrl.startsWith("https://") ? URI.create(publicBaseUrl).getHost() : null;
        // A session can be obtained through OIDC, or through the magic
        // link -- which only ever sends when a mail host is configured.
        // Where nobody can sign in, writes are open to every caller only
        // where the deployment says so (the local stack, bound to this
        // machine, in docker-compose.yml), and refused anywhere that did
        // not -- a deployment that forgot its sign-in settings.
        this.oauthConfigured = clientRegistrations.isPresent();
        boolean signInPossible = oauthConfigured || !mailHost.isBlank();
        List<String> providers = new ArrayList<>();
        clientRegistrations.ifPresent(registrations -> {
            if (registrations instanceof InMemoryClientRegistrationRepository registered) {
                registered.forEach(registration -> providers.add(registration.getRegistrationId()));
            }
        });
        this.signIn = new SignInOptions(List.copyOf(providers), SignInOptions.accessFor(signInPossible, openWrites));
        this.contentSecurityPolicy = ContentSecurityPolicy.directives(chartTilesOrigin);
    }

    /** Published so SignInCapabilitiesController can answer the same
     *  question this class asks, without working it out a second time.
     *  A @WebMvcTest slice includes this configuration, so the bean
     *  comes with it. */
    @Bean
    SignInOptions signInOptions() {
        return signIn;
    }

    @Bean
    SecurityFilterChain securityFilterChain(
            HttpSecurity http,
            PilotService pilots,
            Optional<OAuth2AuthorizedClientService> authorizedClients,
            Optional<SignInLinks> signInLinks)
            throws Exception {
        http.authorizeHttpRequests(auth -> {
                    auth
                            // Health and docs: an orchestrator and a reader,
                            // neither of which can hold a session.
                            .requestMatchers("/actuator/health", "/actuator/health/**", "/actuator/info")
                            .permitAll()
                            .requestMatchers("/v3/api-docs/**", "/swagger-ui/**", "/swagger-ui.html")
                            .permitAll()
                            // The front end itself.
                            .requestMatchers("/app", "/app/**")
                            .permitAll();
                    // The developer's work: the role where a session can
                    // hold one; nobody where none can and nothing opened them.
                    AuthorizationManager<RequestAuthorizationContext> developer = switch (signIn.access()) {
                        case SIGN_IN -> new DeveloperOnly(pilots);
                        case OPEN -> (authentication, context) -> new AuthorizationDecision(true);
                        case CLOSED -> (authentication, context) -> new AuthorizationDecision(false);
                    };
                    // Which of the planner's routes are whose, as it marks
                    // each in its OpenAPI document (UpstreamRoutes,
                    // x-gateway's access): the developer's first, so the
                    // stack's status and its services are not read by
                    // anyone who asks. Picks are the model's training
                    // labels, so writing one is training the next model;
                    // the training page's chart reads are chart-vision
                    // jobs the planner runs and keeps.
                    UpstreamRoutes upstream = UpstreamRoutes.shipped();
                    auth.requestMatchers(upstream.matcher(UpstreamRoutes.Access.DEVELOPER))
                            .access(developer)
                            // The apps' speed over time and faults, and both by build (SpeedController,
                            // DiagnosticsController, AppHealthController).
                            .requestMatchers(
                                    HttpMethod.GET, "/api/speed", "/api/diagnostics", "/api/diagnostics/versions")
                            .access(developer);
                    // Reading from the planner: planning a route needs no
                    // account. The Go / No-Go, the debrief, lost comms and a
                    // clearance's places are reads too, though POSTs: the
                    // pilot's own inputs ride in the body, and nothing on
                    // the planner changes.
                    auth.requestMatchers(upstream.matcher(UpstreamRoutes.Access.PUBLIC))
                            .permitAll();
                    // A download manager asks for a file's size first:
                    // ForeFlight's, for the checkpoints' pack.
                    auth.requestMatchers(HttpMethod.HEAD, "/api/planner/foreflight-pack/**")
                            .permitAll();
                    // Writing through the planner -- a checkpoint note, a
                    // proficiency plan -- and any address no document marks (a 404 from the proxy) need a session
                    // as soon as this deployment offers any way to get one.
                    //
                    // Where nothing does, they are open only when the
                    // deployment says so (app.open-writes): a machine of
                    // one's own, its ports on loopback, with no inbox to
                    // sign in from. The local stack used to be that; it has
                    // its own inbox now (mailpit, docker-compose.yml) and
                    // signs in like anywhere else. Anything else is
                    // refused: open by default made every write public on
                    // any host that simply had no sign-in configured.
                    switch (signIn.access()) {
                        case SIGN_IN -> auth.requestMatchers("/api/planner/**").authenticated();
                        case OPEN -> auth.requestMatchers("/api/planner/**").permitAll();
                        case CLOSED -> auth.requestMatchers("/api/planner/**").denyAll();
                    }
                    auth
                            // The emailed link's own steps -- ask, open, whose
                            // account, verify -- come before any session exists,
                            // as /oauth2/authorization/** and /login/oauth2/code/**
                            // (Spring Security's own routes for Google/Apple) do.
                            .requestMatchers("/api/auth/magic-link/**")
                            .permitAll()
                            // The iOS app's native Apple sheet, before any
                            // session exists, and its nonce (AppleNativeSignInController).
                            .requestMatchers(HttpMethod.POST, "/api/auth/apple/native/**")
                            .permitAll()
                            // Who is signed in, asked by every page as it opens: signed out is an
                            // answer (204), not a refusal -- a 401 here was an error in the browser's
                            // console on every signed-out visit, which Lighthouse's best practices
                            // count (PilotController).
                            .requestMatchers(HttpMethod.GET, "/api/me")
                            .permitAll()
                            // Asked before any session exists, to decide
                            // whether a sign-in button is worth showing
                            // at all (SignInCapabilitiesController).
                            .requestMatchers(HttpMethod.GET, "/api/auth/capabilities")
                            .permitAll()
                            // A device's faults, before sign-in as after (DiagnosticsController);
                            // the legal pages, read before any account exists (WebMvcConfig).
                            .requestMatchers(HttpMethod.POST, "/api/diagnostics")
                            .permitAll()
                            .requestMatchers(HttpMethod.GET, "/privacy", "/terms", "/support")
                            .permitAll()
                            // A page's speed from a pilot's browser, signed in
                            // or not, and the nightly lab run's, which carries
                            // its own token (SpeedController).
                            .requestMatchers(HttpMethod.POST, "/api/speed/field", "/api/speed/lab")
                            .permitAll()
                            .requestMatchers(HttpMethod.GET, "/", "/error")
                            .permitAll()
                            // What iOS and Android read to open this site's links in the app
                            // (AppSiteAssociationController, AssetLinksController), and a flight
                            // shared by link, read by whoever has it (FlightShareController).
                            .requestMatchers(
                                    HttpMethod.GET,
                                    "/.well-known/apple-app-site-association",
                                    "/.well-known/assetlinks.json",
                                    "/api/shared-flights/*",
                                    "/api/shared-flights/*/image.png")
                            .permitAll()
                            // Everything else that exists is pilot-scoped.
                            .anyRequest()
                            .authenticated();
                })

                // Cookie-based CSRF tokens, readable by script so the
                // front end can echo them back in a header. Session
                // authentication means the browser attaches credentials
                // automatically, which is exactly the condition CSRF
                // exploits, so this stays on. Spring Security 7's own
                // single-page setup: the XSRF-TOKEN cookie written on every
                // request (no filter of ours forcing it any more), the
                // header read as sent and a form's field as masked.
                .csrf(csrf -> csrf.spa()
                        // sendBeacon carries no header, and a forged report only adds a row the
                        // owner reads (DiagnosticsController) or a sample to the speed trend; the
                        // lab run has no session to forge, only its token (SpeedController).
                        // The Go / No-Go changes nothing, so a forged one
                        // gains nothing; the native app holds no cookie to
                        // echo. The debrief, lost comms and a clearance's
                        // places change nothing either: each route the
                        // planner marks so (x-gateway's csrf: false).
                        .ignoringRequestMatchers("/api/diagnostics", "/api/speed/field", "/api/speed/lab")
                        .ignoringRequestMatchers(UpstreamRoutes.shipped().csrfExempt()))

                // An API answers an unauthenticated call with 401. The
                // default is a 302 to a login page, which a fetch() sees
                // as a confusing 200 for the wrong document. Spring
                // Security's own entry point for exactly this, in place
                // of the one this project wrote: the only difference is
                // that the 401 carries no body, and nothing read it --
                // the browser client treats /api/me, which is open and
                // answers 204 when signed out, as the ordinary
                // signed-out answer, and every other call
                // falls back to the status text.
                .exceptionHandling(handling ->
                        handling.authenticationEntryPoint(new HttpStatusEntryPoint(HttpStatus.UNAUTHORIZED)))

                // Spring Security already writes X-Content-Type-Options
                // and a frame-options header by default; this makes both
                // explicit and adds a CSP (ContentSecurityPolicy). HSTS is
                // a no-op locally (Spring Security only sends it over a
                // request it sees as secure) and only takes effect once
                // behind a TLS-terminating ALB with
                // server.forward-headers-strategy: framework set.
                .headers(headers -> headers.frameOptions(frame -> frame.deny())
                        .httpStrictTransportSecurity(strict -> {
                            if (!hsts) strict.disable();
                        })
                        // A magic-link verify URL carries its one-time
                        // token as a query param (?token=...) -- default
                        // browser behaviour would otherwise forward the
                        // full URL, token included, as the Referer header
                        // on the very first outbound request the planner
                        // makes after that redirect. no-referrer drops it
                        // (and every other page's query string) entirely.
                        .referrerPolicy(referrer -> referrer.policy(ReferrerPolicy.NO_REFERRER))
                        .contentSecurityPolicy(csp -> csp.policyDirectives(contentSecurityPolicy)));

        // logout() is unconditional -- it is plain session invalidation,
        // not specific to OIDC, and a magic-link sign-in (which needs no
        // ClientRegistrationRepository at all) still needs the same
        // /logout endpoint the front end always calls. oauth2Login()
        // alone requires a real registration to exist, which is what
        // stays conditional. It answers 204: the default redirect went to
        // /login?logout, a page this app does not have, whose 401 the
        // page's fetch followed and read as the logout failing, so the
        // page stayed signed in until it was reloaded.
        http.logout(logout ->
                logout.logoutSuccessHandler(new HttpStatusReturningLogoutSuccessHandler(HttpStatus.NO_CONTENT)));
        // A sign-in gets a new session rather than the old one renamed:
        // with sessions in Postgres, a request still running on the old
        // session saves its copy when it ends and writes the old id back
        // over a renamed row, signing the pilot straight out again. The
        // emailed link's one-time-token login (SignInLinks) gets it too.
        http.sessionManagement(session -> session.sessionFixation(fixation -> fixation.migrateSession()));
        // No request is saved for a redirect back after sign-in: this app
        // never makes one (a sign-in lands by SignInLanding), and saving
        // it made a session for every refused request -- with sessions in
        // Postgres for 30 days, a row per signed-out visit (94 of 145).
        http.requestCache(cache -> cache.requestCache(new NullRequestCache()));
        if (httpsHost != null) {
            // The public address's host over plain http goes to https, the
            // port mapped as Spring's PortMapper maps it (8080 to 8443).
            // On the phone's LAN address both ports answer, and the emailed
            // link always lands on https, whose cookies are Secure: back on
            // http the session was never sent, and the http page's own
            // XSRF-TOKEN could not replace the Secure one, so every POST --
            // asking for a sign-in link included -- failed CSRF. Anything
            // else (localhost, host.docker.internal, the tests) is left on
            // http; behind the load balancer a request is already secure.
            // The ForeFlight pack stays on plain http: ForeFlight fetches it
            // itself, and on the phone's LAN address would not take the https
            // port's certificate (the Mac's own authority) -- it came to that
            // port in plain HTTP, which a TLS port refuses. The pack holds a
            // route and its checkpoints, nothing of the pilot's.
            http.redirectToHttps(
                    https -> https.requestMatchers(request -> httpsHost.equalsIgnoreCase(request.getServerName())
                            && !request.getRequestURI().startsWith("/api/planner/foreflight-pack/")));
        }
        // The emailed link (SignInLinks): absent only in a test slice
        // without it, where its two POSTs then answer nothing.
        signInLinks.ifPresent(links -> links.configure(http));
        if (oauthConfigured) {
            // The pilot is resolved at sign-in (PilotOidcUserService), and
            // a sign-in it refuses lands here -- Spring's default
            // /login?error is a page this app does not have.
            http.oauth2Login(login -> login.userInfoEndpoint(
                            userInfo -> userInfo.oidcUserService(new PilotOidcUserService(pilots)))
                    .successHandler((request, response, authentication) -> {
                        keepAppleRefreshToken(pilots, authorizedClients, authentication);
                        response.sendRedirect(pilots.current(authentication)
                                .map(pilot -> SignInLanding.after(pilot, request))
                                .orElse("/app/plan"));
                    })
                    .failureUrl("/app/plan?signin=refused"));
        }
        SecurityFilterChain chain = http.build();
        // The security headers (CSP, Referrer-Policy, no-store, ...) are
        // written as each request comes in, not as its response is
        // committed. A planner answer is piped on a thread of its own
        // (StreamingProxy), which committed the response while the
        // request's thread, leaving the filter chain, wrote the headers it
        // had not seen written: two threads in Tomcat's header table at
        // once, which is not safe -- a NullPointerException in
        // MimeHeaders.setValue, and the answer's connection closed with
        // nothing sent (a briefing, with three routes planned at once,
        // 2026-10-10). Written first, nothing is left to write after.
        // An answer the same for every pilot replaces the no-store with
        // the planner's own Cache-Control (PlannerProxyController), as
        // Spring's static resources replace it with theirs.
        for (Filter filter : chain.getFilters()) {
            if (filter instanceof HeaderWriterFilter headers) {
                headers.setShouldWriteHeadersEagerly(true);
            }
        }
        return chain;
    }

    /** Apple issues a refresh token at every sign-in; it is kept so that
     *  deleting the account can revoke it (App Review 5.1.1(v)). Then the
     *  provider's tokens are let go of: Boot's store keeps them in memory
     *  for as long as the app runs, past the account's deletion, and
     *  nothing here calls Google or Apple with them again. */
    private static void keepAppleRefreshToken(
            PilotService pilots,
            Optional<OAuth2AuthorizedClientService> authorizedClients,
            Authentication authentication) {
        if (!(authentication instanceof OAuth2AuthenticationToken oauth) || authorizedClients.isEmpty()) {
            return;
        }
        OAuth2AuthorizedClientService clients = authorizedClients.get();
        String provider = oauth.getAuthorizedClientRegistrationId();
        OAuth2AuthorizedClient client = clients.loadAuthorizedClient(provider, oauth.getName());
        if ("apple".equals(provider) && client != null && client.getRefreshToken() != null) {
            pilots.keepAppleRefreshToken(
                    authentication, client.getRefreshToken().getTokenValue());
        }
        clients.removeAuthorizedClient(provider, oauth.getName());
    }
}
