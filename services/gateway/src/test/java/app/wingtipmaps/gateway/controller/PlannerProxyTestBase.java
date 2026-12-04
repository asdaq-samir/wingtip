package app.wingtipmaps.gateway.controller;

import static com.github.tomakehurst.wiremock.client.WireMock.aResponse;
import static com.github.tomakehurst.wiremock.client.WireMock.any;
import static com.github.tomakehurst.wiremock.client.WireMock.anyRequestedFor;
import static com.github.tomakehurst.wiremock.client.WireMock.anyUrl;
import static java.nio.charset.StandardCharsets.UTF_8;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;

import app.wingtipmaps.gateway.service.PilotService;
import com.github.tomakehurst.wiremock.WireMockServer;
import com.github.tomakehurst.wiremock.verification.LoggedRequest;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.wiremock.spring.ConfigureWireMock;
import org.wiremock.spring.EnableWireMock;
import org.wiremock.spring.InjectWireMock;

/**
 * The front door, against a real upstream: the fake planner and the
 * MockMvc PlannerProxyControllerTest and PlannerProxyCachingTest share.
 *
 * <p>Every browser-reachable planner path arrives here. The behaviours the
 * two classes test were arrived at the hard way and are easy to lose in a
 * refactor: the path rewrite, the caching rule that applies to what is the
 * same for every pilot and nothing else, the streamed body, and the error
 * shape for an upstream that is not answering.
 *
 * <p>The upstream is a WireMock server on a real socket (@EnableWireMock)
 * rather than a mock, because what is being tested is HTTP: a header
 * carried or not carried, a status passed through, a body piped. A mocked
 * client would only assert that this class calls the method it calls.
 */
@WebMvcTest(PlannerProxyController.class)
@Import(StreamingProxy.class)
@AutoConfigureMockMvc(addFilters = false)
@EnableWireMock(@ConfigureWireMock(name = "planner", baseUrlProperties = "app.planner.base-url"))
abstract class PlannerProxyTestBase {

    @InjectWireMock("planner")
    WireMockServer planner;

    /** What the fake planner answers with next: set by answerStatus, answerHeader and answerBody. */
    private int responseStatus;

    private final Map<String, String> responseHeaders = new LinkedHashMap<>();
    private String responseBody;

    @Autowired
    MockMvc mockMvc;

    @MockitoBean
    PilotService pilotService;

    /** WireMock forgets its stubs and requests before each test; a plain 200 and {} until a test says more. */
    @BeforeEach
    void reset() {
        responseStatus = 200;
        responseHeaders.clear();
        responseBody = "{}";
        answer();
    }

    void answerStatus(int status) {
        responseStatus = status;
        answer();
    }

    void answerHeader(String name, String value) {
        responseHeaders.put(name, value);
        answer();
    }

    void answerBody(String body) {
        responseBody = body;
        answer();
    }

    private void answer() {
        // Content-Length stated, as the planner's uvicorn sends it: WireMock otherwise chunks the body.
        var response = aResponse()
                .withStatus(responseStatus)
                .withBody(responseBody)
                .withHeader("Content-Length", Integer.toString(responseBody.getBytes(UTF_8).length));
        responseHeaders.forEach(response::withHeader);
        planner.stubFor(any(anyUrl()).willReturn(response));
    }

    /** What the fake planner was asked, in order: each request's line
     *  ("GET /api/course?dep=C81"), its body, and the pilot and range
     *  headers where it had them. */
    List<String> received() {
        List<String> lines = new java.util.ArrayList<>();
        for (LoggedRequest request : planner.findAll(anyRequestedFor(anyUrl()))) {
            lines.add(request.getMethod() + " " + request.getUrl());
            lines.add("body=" + request.getBodyAsString());
            if (request.getHeader("X-Pilot-Id") != null) {
                lines.add("pilot=" + request.getHeader("X-Pilot-Id"));
            }
            if (request.getHeader("Range") != null) {
                lines.add("range=" + request.getHeader("Range"));
            }
        }
        return lines;
    }

    /** Runs the async dispatch a StreamingResponseBody requires, and
     *  gives back the finished result. */
    MvcResult finish(MvcResult started) throws Exception {
        return mockMvc.perform(asyncDispatch(started)).andReturn();
    }

    /** Whether the proxy forwards a method and an upstream path: a route
     *  the planner's document marks. */
    static boolean forwarded(String method, String upstreamPath) {
        return UpstreamRoutes.shipped().find(method, upstreamPath).isPresent();
    }
}
