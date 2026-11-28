package app.wingtipmaps.android.search

import app.wingtipmaps.android.api.generated.TrafficAircraft
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The airplanes the map hears, found by callsign, registration or ICAO
 *  address in the one search, as the web's useHeardHits finds them. */
class HeardHitsTest {
    private fun plane(hex: String, callsign: String?, registration: String? = null) =
        TrafficAircraft(hex = hex, lat = 41.0, lon = -88.0, callsign = callsign, registration = registration)

    private val planes = listOf(plane("a1b2c3", "UAL123 "), plane("a1b2c4", "UAL1234", "N123UA"), plane("abcdef", null, "N172SP"))

    @Test
    fun threeLettersAtLeastAreNeeded() {
        assertTrue(SearchGroups.heard("UA", planes).isEmpty())
    }

    @Test
    fun aWholeNameComesFirstAndSpacesAndDashesAreLeftOut() {
        assertEquals(listOf("a1b2c3", "a1b2c4"), SearchGroups.heard("ual 123", planes).map { it.plane.hex })
        assertEquals(listOf("abcdef"), SearchGroups.heard("n-172sp", planes).map { it.plane.hex })
    }

    @Test
    fun anAddressFindsItsAirplane() {
        assertEquals(listOf("abcdef"), SearchGroups.heard("ABCDEF", planes).map { it.plane.hex })
    }
}
