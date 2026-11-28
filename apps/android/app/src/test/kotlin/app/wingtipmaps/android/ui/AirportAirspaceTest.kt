package app.wingtipmaps.android.ui

import org.junit.Assert.assertEquals
import org.junit.Test

/** The airport card's Airspace fact keeps its class and its note as the
 *  web's airspaceWords says them (the hours are the engine's, read at the
 *  field's clock, so a JVM test reads none). */
class AirportAirspaceTest {
    @Test
    fun noHoursKnownIsPartTimeAlone() {
        // The words without an engine answer: the surface class stands and the note says Part-time.
        assertEquals(AirportAirspace.Words("D", "Part-time"), AirportAirspace.wordsOf("D", partTime = true, hours = null, partTimeWords = "Part-time"))
        assertEquals(AirportAirspace.Words("D", null), AirportAirspace.wordsOf("D", partTime = false, hours = null, partTimeWords = "Part-time"))
    }
}
