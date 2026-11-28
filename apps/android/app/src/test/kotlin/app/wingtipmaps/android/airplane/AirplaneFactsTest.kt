package app.wingtipmaps.android.airplane

import app.wingtipmaps.android.api.generated.AircraftModel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The airplane fact strip's words and the flight sketch's rule, held to
 *  the web's AirplaneFacts and sketchSays. */
class AirplaneFactsTest {
    @Test
    fun trafficTypeIsSplitAtItsFirstSpaceIntoMakerAndModel() {
        val said = AirplaneFactsSaid.of(null, type = "Airbus A321", address = "a1b2c3")
        assertEquals("Airbus", said.maker)
        assertEquals("A321", said.made)
        assertEquals("A1B2C3", said.address)
        assertFalse(said.empty)
    }

    @Test
    fun aBareTypeCodeIsTheModelAlone() {
        val said = AirplaneFactsSaid.of(null, type = "C172")
        assertNull(said.maker)
        assertEquals("C172", said.made)
    }

    @Test
    fun nothingKnownSaysNothing() {
        assertTrue(AirplaneFactsSaid.of(null, null).empty)
    }

    @Test
    fun theWeightClassIsWrittenShort() {
        assertEquals("≤12,499 lb", AirplaneFactsSaid.shortWeight("Up to 12,499 lb"))
        assertEquals("≥255,000 lb", AirplaneFactsSaid.shortWeight("255,000 lb and over"))
        assertEquals("12,500–19,999 lb", AirplaneFactsSaid.shortWeight("12,500 to 19,999 lb"))
        assertNull(AirplaneFactsSaid.shortWeight(null))
        assertEquals("≤12,499 lb", AirplaneFactsSaid.of(null, AircraftModel(code = "172", weightClass = "Up to 12,499 lb"), type = "Cessna 172").weight)
    }

    @Test
    fun aSketchIsWorthDrawingForAnEndKnownOrTwentyMilesFlown() {
        val far = { _: Double, _: Double, _: Double, lon: Double -> if (lon > 1.0) 25.0 else 2.0 }
        val lats = listOf(41.0, 41.0, 41.0)
        assertFalse(SketchSays.worth(listOf(41.0), listOf(-88.0), endKnown = true, distanceNm = far))
        assertTrue(SketchSays.worth(lats, listOf(-88.0, -87.9, -87.8), endKnown = true, distanceNm = far))
        assertFalse(SketchSays.worth(lats, listOf(0.0, 0.5, 0.9), endKnown = false, distanceNm = far))
        assertTrue(SketchSays.worth(lats, listOf(0.0, 0.5, 2.0), endKnown = false, distanceNm = far))
    }
}
