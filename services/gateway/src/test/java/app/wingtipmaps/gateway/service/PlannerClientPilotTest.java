package app.wingtipmaps.gateway.service;

import static com.github.tomakehurst.wiremock.client.WireMock.aResponse;
import static com.github.tomakehurst.wiremock.client.WireMock.any;
import static com.github.tomakehurst.wiremock.client.WireMock.anyRequestedFor;
import static com.github.tomakehurst.wiremock.client.WireMock.urlPathMatching;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import app.wingtipmaps.gateway.domain.LogbookEntry;
import app.wingtipmaps.gateway.domain.Pilot;
import app.wingtipmaps.gateway.dto.CurrencyDto;
import app.wingtipmaps.gateway.dto.EndorsementKindDto;
import app.wingtipmaps.gateway.dto.ExperienceItemDto;
import app.wingtipmaps.gateway.upstream.Upstreams;
import com.github.tomakehurst.wiremock.http.Fault;
import com.github.tomakehurst.wiremock.junit5.WireMockExtension;
import com.github.tomakehurst.wiremock.stubbing.Scenario;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.RegisterExtension;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/** The gateway asks the planner for a pilot's currency and a student's
 *  61.109 experience (the engine works them out, tested there): the
 *  logbook goes as the planner's LogbookEntry, and its answer is read
 *  into the gateway's own records. */
class PlannerClientPilotTest {

    /** The planner, a WireMock server of its own for each test. */
    @RegisterExtension
    final WireMockExtension planner = WireMockExtension.newInstance().build();

    @BeforeEach
    void plannerAnswers() {
        answer(200, "{}");
    }

    /** As FastAPI answers: JSON, since without it Spring reads the body as octet-stream. */
    private void answer(int status, String body) {
        planner.stubFor(any(urlPathMatching("/api/pilot/.*"))
                .willReturn(aResponse()
                        .withStatus(status)
                        .withHeader("Content-Type", "application/json")
                        .withBody(body)));
    }

    /** The bodies the planner was asked with, in order. */
    private List<JsonNode> asked() {
        return planner.findAll(anyRequestedFor(urlPathMatching("/api/pilot/.*"))).stream()
                .map(request -> JsonMapper.shared().readTree(request.getBodyAsString()))
                .toList();
    }

    private PlannerClient client() {
        return Upstreams.plannerClient(planner.baseUrl());
    }

    private static List<LogbookEntry> logbook() {
        Pilot pilot = new Pilot("pilot@example.com", "A. Pilot", "sub-1");
        return List.of(new LogbookEntry(pilot)
                .set(LocalDate.of(2026, 9, 20), "N12345", "C172", null, 1.5, 0, 0, 3, 1, null)
                .instrument(6, true, false));
    }

    /** A connection the planner closed while it sat in the pool (uvicorn
     *  keeps one 5 s) is asked again once, not reported unreachable; two
     *  in a row are. */
    @Test
    void aRuleAskedOnAClosedConnectionIsAskedAgainOnce() {
        answer(200, "[]");
        // The first ask meets a closed connection, the second is answered.
        planner.stubFor(any(urlPathMatching("/api/pilot/.*"))
                .inScenario("closed")
                .whenScenarioStateIs(Scenario.STARTED)
                .willReturn(aResponse().withFault(Fault.EMPTY_RESPONSE))
                .willSetStateTo("reopened"));
        assertThat(client().experience(logbook(), LocalDate.of(2026, 10, 11))).isEmpty();
        assertThat(asked()).hasSize(2);
        planner.resetAll();
        planner.stubFor(
                any(urlPathMatching("/api/pilot/.*")).willReturn(aResponse().withFault(Fault.EMPTY_RESPONSE)));
        assertThatThrownBy(() -> client().experience(logbook(), LocalDate.of(2026, 10, 11)))
                .isInstanceOf(PlannerUnavailableException.class)
                .hasMessageContaining("could not be reached");
    }

    @Test
    void theCurrencyGoesAsTheLogbookAndComesBackAsCurrencyDto() {
        answer(200, """
                {"dayPassengersUntil": "2026-12-19", "nightPassengersUntil": null, "flightReviewOn": "2025-06-14",
                 "flightReviewUntil": "2027-06-30", "medicalExpiresOn": null, "totalHours": 1.5, "nightHours": 0.0,
                 "crossCountryHours": 0.0, "landings": 4, "flights": 1, "instrumentCurrentUntil": null, "ipcOn": null,
                 "ipcNeededAfter": null, "approachesInWindow": 6, "holdingInWindow": true, "trackingInWindow": false}
                """);
        CurrencyDto c = client().currency(logbook(), LocalDate.of(2025, 6, 14), null, null, LocalDate.of(2026, 10, 11));
        assertThat(c.dayPassengersUntil()).isEqualTo(LocalDate.of(2026, 12, 19));
        assertThat(c.flightReviewUntil()).isEqualTo(LocalDate.of(2027, 6, 30));
        assertThat(c.landings()).isEqualTo(4);
        assertThat(c.holdingInWindow()).isTrue();

        JsonNode sent = asked().get(0);
        assertThat(sent.get("today").asString()).isEqualTo("2026-10-11");
        assertThat(sent.get("flightReviewOn").asString()).isEqualTo("2025-06-14");
        assertThat(sent.get("medicalExpiresOn").isNull()).isTrue();
        JsonNode entry = sent.get("entries").get(0);
        assertThat(entry.get("flownOn").asString()).isEqualTo("2026-09-20");
        assertThat(entry.get("dayLandings").asInt()).isEqualTo(3);
        assertThat(entry.get("nightLandings").asInt()).isEqualTo(1);
        assertThat(entry.get("approaches").asInt()).isEqualTo(6);
        assertThat(entry.get("holding").asBoolean()).isTrue();
    }

    @Test
    void theExperienceComesBackItemByItem() {
        answer(200, """
                [{"key": "total", "rule": "61.109(a)", "label": "Flight time", "have": 1.5, "need": 40.0, "unit": "h", "met": false}]
                """);
        List<ExperienceItemDto> items = client().experience(logbook(), LocalDate.of(2026, 10, 15));
        assertThat(items).singleElement().satisfies(i -> {
            assertThat(i.rule()).isEqualTo("61.109(a)");
            assertThat(i.have()).isEqualTo(1.5);
            assertThat(i.met()).isFalse();
        });
        assertThat(asked().get(0).get("today").asString()).isEqualTo("2026-10-15");
    }

    /** The generated types read a field left out as null; one the planner
     *  always sends is then not its answer, rather than a 0 or a crash. */
    @Test
    void anAnswerMissingAFieldItAlwaysSendsIsUnavailable() {
        answer(200, """
                [{"key": "total", "rule": "61.109(a)", "label": "Flight time", "need": 40.0, "unit": "h", "met": false}]
                """);
        assertThatThrownBy(() -> client().experience(logbook(), LocalDate.of(2026, 10, 15)))
                .isInstanceOf(PlannerUnavailableException.class)
                .hasMessageContaining("was not its answer");
    }

    @Test
    void aPlannerThatRefusesIsUnavailable() {
        answer(422, "{}");
        assertThatThrownBy(() -> client().experience(logbook(), LocalDate.of(2026, 10, 15)))
                .isInstanceOf(PlannerUnavailableException.class);
    }

    /** AC 61-65K's catalogue is the engine's and changes only with the
     *  planner's build: asked once and kept, not asked again for every
     *  page, signature and record that reads it. */
    @Test
    void theEndorsementsCatalogueIsAskedOnceAndKept() {
        answer(
                200,
                "[{\"code\":\"solo-first\",\"paragraph\":\"A.6\",\"rule\":\"61.87(n)\","
                        + "\"label\":\"Solo flight\",\"template\":\"I certify ...\",\"fields\":[]}]");
        PlannerClient client = client();
        assertThat(client.endorsementKinds())
                .extracting(EndorsementKindDto::code)
                .containsExactly("solo-first");
        assertThat(client.endorsementKind("solo-first")).isPresent();
        assertThat(client.endorsementKind("nothing")).isEmpty();
        assertThat(asked()).hasSize(1);
    }
}
