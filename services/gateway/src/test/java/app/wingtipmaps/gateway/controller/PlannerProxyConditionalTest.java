package app.wingtipmaps.gateway.controller;

import static com.github.tomakehurst.wiremock.client.WireMock.aResponse;
import static com.github.tomakehurst.wiremock.client.WireMock.any;
import static com.github.tomakehurst.wiremock.client.WireMock.anyRequestedFor;
import static com.github.tomakehurst.wiremock.client.WireMock.anyUrl;
import static com.github.tomakehurst.wiremock.client.WireMock.equalTo;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import app.wingtipmaps.gateway.service.PilotService;
import com.github.tomakehurst.wiremock.WireMockServer;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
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
 * The browser's copy named through the front door: a route the same for
 * every pilot (x-gateway's cache) passes If-None-Match up and its ETag and
 * a 304 back, as the planner's /api/tfrs answers them; any other route
 * passes neither, as no request header but Content-Type is forwarded.
 * Against a WireMock upstream on a socket, as PlannerProxyControllerTest is,
 * since what is tested is HTTP.
 */
@WebMvcTest(PlannerProxyController.class)
@Import(StreamingProxy.class)
@AutoConfigureMockMvc(addFilters = false)
@EnableWireMock(@ConfigureWireMock(name = "planner", baseUrlProperties = "app.planner.base-url"))
class PlannerProxyConditionalTest {

    private static final String ETAG = "\"0f3a\"";

    @InjectWireMock("planner")
    private WireMockServer planner;

    @Autowired
    private MockMvc mockMvc;

    @MockitoBean
    private PilotService pilotService;

    /** A planner that answers as /api/tfrs does: a 304 for the list held,
     *  the list with its ETag otherwise. */
    @BeforeEach
    void plannerAnswers() {
        planner.stubFor(any(anyUrl())
                .willReturn(aResponse()
                        .withHeader("ETag", ETAG)
                        .withHeader("Cache-Control", "public, max-age=60")
                        .withHeader("Content-Type", "application/json")
                        .withBody("{\"tfrs\":[]}")));
        planner.stubFor(any(anyUrl())
                .withHeader("If-None-Match", equalTo(ETAG))
                .willReturn(aResponse()
                        .withStatus(304)
                        .withHeader("ETag", ETAG)
                        .withHeader("Cache-Control", "public, max-age=60")));
    }

    /** The If-None-Match each upstream request carried ("none" without). */
    private List<String> asked() {
        return planner.findAll(anyRequestedFor(anyUrl())).stream()
                .map(request -> request.containsHeader("If-None-Match") ? request.getHeader("If-None-Match") : "none")
                .toList();
    }

    @Test
    void theTfrsListHeldComesBackA304WithItsETag() throws Exception {
        MvcResult started = mockMvc.perform(get("/api/planner/tfrs").header("If-None-Match", ETAG))
                .andExpect(request().asyncStarted())
                .andReturn();

        mockMvc.perform(asyncDispatch(started))
                .andExpect(status().isNotModified())
                .andExpect(header().string("ETag", ETAG))
                .andExpect(header().string("Cache-Control", "public, max-age=60"));
        assertThat(asked()).containsExactly(ETAG);
    }

    @Test
    void theTfrsListAskedAfreshComesWholeWithTheETagToNameNextTime() throws Exception {
        MvcResult started = mockMvc.perform(get("/api/planner/tfrs"))
                .andExpect(request().asyncStarted())
                .andReturn();

        mockMvc.perform(asyncDispatch(started)).andExpect(status().isOk()).andExpect(header().string("ETag", ETAG));
        assertThat(asked()).containsExactly("none");
    }

    @Test
    void aCachedRouteThatDoesNotListETagStillPassesItAndThe304() throws Exception {
        // The airport search is `cache` with no headers of its own: the
        // ETag and the 304 come with the cache, not with a header list.
        MvcResult started = mockMvc.perform(
                        get("/api/planner/airports/search?q=KPAO").header("If-None-Match", ETAG))
                .andExpect(request().asyncStarted())
                .andReturn();

        mockMvc.perform(asyncDispatch(started))
                .andExpect(status().isNotModified())
                .andExpect(header().string("ETag", ETAG));
        assertThat(asked()).containsExactly(ETAG);
    }

    @Test
    void aRouteForOnePilotNamesNoCopyAndGetsNoETag() throws Exception {
        // The course depends on the request, so the browser's copy of it
        // is not the planner's to judge: nothing passes either way.
        MvcResult started = mockMvc.perform(
                        get("/api/planner/course?dep=KPAO&dest=KSQL").header("If-None-Match", ETAG))
                .andExpect(request().asyncStarted())
                .andReturn();

        mockMvc.perform(asyncDispatch(started)).andExpect(status().isOk()).andExpect(header().doesNotExist("ETag"));
        assertThat(asked()).containsExactly("none");
    }
}
