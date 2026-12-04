package app.wingtipmaps.gateway;

import com.github.tomakehurst.wiremock.client.ResponseDefinitionBuilder;
import com.github.tomakehurst.wiremock.extension.ResponseDefinitionTransformerV2;
import com.github.tomakehurst.wiremock.http.ResponseDefinition;
import com.github.tomakehurst.wiremock.stubbing.ServeEvent;
import java.net.URI;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * The planner's batch answers, one answer an ask as the engine gives them,
 * for a WireMock stub that names this extension: the pilot's records and
 * endorsements and an airplane's inspections, with nothing due or ending.
 * Shared by the tests that stand a planner up (@ConfigureWireMock's
 * extensions).
 */
public class PlannerBatches implements ResponseDefinitionTransformerV2 {

    public static final String NAME = "planner-batches";

    private static final JsonMapper JSON = JsonMapper.builder().build();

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
        String path = URI.create(serveEvent.getRequest().getUrl()).getPath();
        String asks = serveEvent.getRequest().getBodyAsString();
        String body = switch (path) {
            // One last good day for each endorsement asked of, in order (endorsement_records): none runs out.
            case "/api/pilot/endorsements" ->
                "{\"checks\":[],\"soloUntil\":null,\"until\":["
                        + String.join(",", Collections.nCopies(asks.split("\"code\"", -1).length - 1, "null"))
                        + "]}";
            case "/api/pilot/records-batch" -> recordsBatch(asks);
            case "/api/aircraft/inspections-batch" -> inspectionsBatch(asks);
            default -> throw new IllegalArgumentException("no batch answer for " + path);
        };
        return ResponseDefinitionBuilder.like(serveEvent.getResponseDefinition())
                .but()
                .withBody(body)
                .build();
    }

    /** The batch of records, one answer an ask in order (POST /api/pilot/records-batch): no
     *  experience, and a last good day (none) for each endorsement each ask holds. */
    static String recordsBatch(String asks) {
        JsonNode ask = JSON.readTree(asks);
        List<String> experience = new ArrayList<>();
        ask.path("experience").forEach(e -> experience.add("[]"));
        List<String> endorsements = new ArrayList<>();
        ask.path("endorsements")
                .forEach(e -> endorsements.add("{\"checks\":[],\"soloUntil\":null,\"until\":["
                        + String.join(",", Collections.nCopies(e.path("held").size(), "null")) + "]}"));
        return "{\"experience\":[" + String.join(",", experience) + "],\"endorsements\":["
                + String.join(",", endorsements) + "]}";
    }

    /** One airplane's inspections a POST /api/aircraft/inspections-batch ask, nothing due. */
    static String inspectionsBatch(String asks) {
        String none = "{\"annualUntil\":null,\"eltUntil\":null,\"staticCheckUntil\":null,"
                + "\"transponderCheckUntil\":null,\"hundredHourDueAtHours\":null,\"vorCheck\":null,\"due\":[]}";
        return "[" + String.join(",", Collections.nCopies(JSON.readTree(asks).size(), none)) + "]";
    }
}
