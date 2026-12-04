package app.wingtipmaps.gateway.security;

import io.swagger.v3.oas.models.Operation;
import io.swagger.v3.oas.models.PathItem;
import io.swagger.v3.oas.models.media.Content;
import io.swagger.v3.oas.models.media.MediaType;
import io.swagger.v3.oas.models.media.Schema;
import io.swagger.v3.oas.models.parameters.RequestBody;
import io.swagger.v3.oas.models.responses.ApiResponse;
import io.swagger.v3.oas.models.responses.ApiResponses;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springdoc.core.customizers.OpenApiCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * The sign-in link's two POSTs in the API's document. They are Spring
 * Security's filters (SignInLinks), which springdoc does not see, and the
 * apps' generated clients call them by these operations, so they are
 * written here as the controller that once answered them declared them:
 * the document, and every client generated from it, is unchanged.
 */
@Configuration
public class SignInLinkDocs {

    private static final String TAG = "magic-link-controller";

    @Bean
    OpenApiCustomizer signInLinkOperations() {
        return openApi -> {
            openApi.getComponents().addSchemas("MagicLinkRequest", askSchema());
            openApi.path(
                    SignInLinkLimits.ASK,
                    new PathItem()
                            .post(new Operation()
                                    .operationId("request")
                                    .summary("Start a magic-link sign-in")
                                    .description("Always 202 -- the response never reveals whether the address has "
                                            + "signed in before.")
                                    .tags(List.of(TAG))
                                    .requestBody(
                                            new RequestBody()
                                                    .required(true)
                                                    .content(
                                                            new Content()
                                                                    .addMediaType(
                                                                            "application/json",
                                                                            new MediaType()
                                                                                    .schema(
                                                                                            new Schema<>()
                                                                                                    .$ref(
                                                                                                            "#/components/schemas/MagicLinkRequest")))))
                                    .responses(new ApiResponses()
                                            .addApiResponse("200", new ApiResponse().description("OK")))));
            Content form = new Content()
                    .addMediaType(
                            "application/x-www-form-urlencoded",
                            new MediaType().schema(object(Map.of("token", string()), "token")));
            Content text = new Content().addMediaType("*/*", new MediaType().schema(string()));
            PathItem verify = openApi.getPaths().computeIfAbsent(SignInLinkLimits.VERIFY, path -> new PathItem());
            verify.post(new Operation()
                    .operationId("verify")
                    .summary("Sign in from a magic link")
                    .description("302 into the app, now signed in -- a developer to dev mode, anyone else to the "
                            + "planner -- on success; 400 for an expired, already-used or unrecognized token.")
                    .tags(List.of(TAG))
                    .requestBody(new RequestBody().content(form))
                    .responses(new ApiResponses()
                            .addApiResponse(
                                    "200", new ApiResponse().description("OK").content(text))));
        };
    }

    /** MagicLinkRequest's own constraints, as SignInLinkLimits checks them. */
    private static Schema<Object> askSchema() {
        Schema<String> email = string();
        email.setFormat("email");
        email.setMinLength(0);
        email.setMaxLength(320);
        return object(Map.of("email", email), "email");
    }

    private static Schema<Object> object(Map<String, Schema<?>> properties, String required) {
        Schema<Object> object = new Schema<>();
        object.setTypes(Set.of("object"));
        properties.forEach(object::addProperty);
        object.setRequired(List.of(required));
        return object;
    }

    private static Schema<String> string() {
        Schema<String> string = new Schema<>();
        string.setTypes(Set.of("string"));
        return string;
    }
}
