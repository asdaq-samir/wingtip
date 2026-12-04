package app.wingtipmaps.gateway.controller;

import io.swagger.v3.oas.annotations.Operation;
import java.net.URI;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Where an emailed sign-in link opens. Asking for the link and spending
 * its token are Spring Security's one-time-token filters, at POST
 * /api/auth/magic-link and POST /api/auth/magic-link/verify
 * (security.SignInLinks); this page is the step between them that spends
 * nothing.
 */
@RestController
@RequestMapping("/api/auth/magic-link")
public class MagicLinkController {

    @Operation(
            summary = "Where a magic link opens",
            description = "Sends the browser to the planner, which asks the pilot to confirm with its own sign-in "
                    + "dialog and then POSTs the token. Opening the link uses nothing up, so a mail scanner that "
                    + "fetches it before the pilot does cannot spend their token.")
    @GetMapping("/verify")
    public ResponseEntity<Void> confirm(@RequestParam String token) {
        // The token rides in the fragment, which the browser keeps to
        // itself: it is not sent with the page request, logged, or passed
        // on as a Referer. The planner reads it (LinkSignIn), names the
        // account it is for, and signs in only when the pilot presses
        // Sign in -- the button a scanner never presses.
        String fragment = "signin=" + URLEncoder.encode(token, StandardCharsets.UTF_8);
        return ResponseEntity.status(HttpStatus.FOUND)
                .location(URI.create("/app/plan#" + fragment))
                .build();
    }
}
