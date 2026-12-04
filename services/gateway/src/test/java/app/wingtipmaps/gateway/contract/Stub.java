package app.wingtipmaps.gateway.contract;

import static com.github.tomakehurst.wiremock.client.WireMock.aResponse;
import static com.github.tomakehurst.wiremock.client.WireMock.any;
import static com.github.tomakehurst.wiremock.client.WireMock.anyRequestedFor;
import static com.github.tomakehurst.wiremock.client.WireMock.anyUrl;
import static com.github.tomakehurst.wiremock.core.WireMockConfiguration.wireMockConfig;

import com.github.tomakehurst.wiremock.WireMockServer;
import com.github.tomakehurst.wiremock.client.ResponseDefinitionBuilder;
import com.github.tomakehurst.wiremock.extension.ResponseDefinitionTransformerV2;
import com.github.tomakehurst.wiremock.http.HttpHeader;
import com.github.tomakehurst.wiremock.http.ResponseDefinition;
import com.github.tomakehurst.wiremock.stubbing.ServeEvent;
import com.github.tomakehurst.wiremock.verification.LoggedRequest;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * A service as its OpenAPI document says it is, as a WireMock server:
 * every operation the document has answers 200 with a sample of its
 * answer, anything else 404, and every request is kept as it was sent.
 */
final class Stub implements AutoCloseable {

    private static final ObjectMapper JSON = new ObjectMapper();

    /** A briefing as the planner's document says one is, for the calls
     *  that pass one on (set before they are made). */
    static volatile String briefing = "{}";

    /** One request as it came. */
    record Asked(
            Stub stub,
            String method,
            String path,
            Map<String, String> query,
            Map<String, String> headers,
            String body) {}

    final String service;
    final OpenApiContract contract;
    private final WireMockServer server;

    Stub(String service, OpenApiContract contract) {
        this.service = service;
        this.contract = contract;
        server = new WireMockServer(wireMockConfig().dynamicPort().extensions(new Answers()));
        server.start();
        server.stubFor(any(anyUrl()).willReturn(aResponse().withTransformers(Answers.NAME)));
    }

    String url() {
        return server.baseUrl();
    }

    /** What was asked since the last {@link #forget}, in order. */
    List<Asked> asked() {
        return server.findAll(anyRequestedFor(anyUrl())).stream()
                .map(this::asked)
                .toList();
    }

    void forget() {
        server.resetRequests();
    }

    private Asked asked(LoggedRequest request) {
        String url = request.getUrl();
        int mark = url.indexOf('?');
        Map<String, String> headers = new LinkedHashMap<>();
        for (HttpHeader header : request.getHeaders().all()) {
            headers.put(header.key(), header.firstValue());
        }
        return new Asked(
                this,
                request.getMethod().getName(),
                mark < 0 ? url : url.substring(0, mark),
                query(mark < 0 ? null : url.substring(mark + 1)),
                headers,
                request.getBodyAsString());
    }

    /** The sample of the operation's answer the document gives, or a 404. */
    private final class Answers implements ResponseDefinitionTransformerV2 {

        static final String NAME = "openapi-answers";

        @Override
        public String getName() {
            return NAME;
        }

        @Override
        public boolean applyGlobally() {
            return false;
        }

        @Override
        public ResponseDefinition transform(ServeEvent serveEvent) {
            LoggedRequest request = serveEvent.getRequest();
            String path = request.getUrl().replaceFirst("\\?.*", "");
            return contract.operation(request.getMethod().getName(), path)
                    .map(op -> OpenApiContract.answerSchema(op)
                            .map(s -> new AnswerContract(contract).sample(s).toString())
                            .orElse("{}"))
                    .map(sample -> ResponseDefinitionBuilder.responseDefinition()
                            .withStatus(200)
                            .withHeader("Content-Type", "application/json")
                            .withBody(sample)
                            .build())
                    .orElseGet(() -> ResponseDefinitionBuilder.responseDefinition()
                            .withStatus(404)
                            .build());
        }
    }

    private static Map<String, String> query(String raw) {
        Map<String, String> out = new LinkedHashMap<>();
        if (raw != null && !raw.isEmpty()) {
            for (String pair : raw.split("&")) {
                int eq = pair.indexOf('=');
                String name = URLDecoder.decode(eq < 0 ? pair : pair.substring(0, eq), StandardCharsets.UTF_8);
                out.put(name, eq < 0 ? "" : URLDecoder.decode(pair.substring(eq + 1), StandardCharsets.UTF_8));
            }
        }
        return out;
    }

    static JsonNode parse(String body) {
        try {
            return JSON.readTree(body);
        } catch (JacksonException e) {
            throw new IllegalArgumentException("the body sent is not JSON: " + body, e);
        }
    }

    @Override
    public void close() {
        server.stop();
    }
}
