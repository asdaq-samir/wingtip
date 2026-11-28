package app.wingtipmaps.android.ui

import app.wingtipmaps.android.api.generated.Tfr
import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

/** A TFR's card's words (TfrWords), as the web's tfrTimes and TfrCard write them. */
class TfrWordsTest {
    private val chicago = ZoneId.of("America/Chicago")
    private val now = Instant.parse("2026-11-28T12:00:00Z")
    private fun tfr(effective: String?, expires: String?, kind: String? = null) =
        Tfr(effective = effective, expires = expires, geometry = JsonObject(emptyMap()), kind = kind, notamId = "6/4116")

    @Test
    fun aDaysWindowIsSaidOnceWithEachEndsZoneAndUtc() {
        val said = TfrWords.times(tfr("2026-11-14T18:00:00Z", "2026-11-14T22:00:00Z"), now, chicago)
        assertEquals("Sat 14 Nov, 12:00 CST (1800Z) – 16:00 CST (2200Z)", said)
    }

    /** The year on both ends where either is not this year's, each end in its own zone (CDT to CST). */
    @Test
    fun theYearIsSaidWhereEitherEndIsNotThisYears() {
        val said = TfrWords.times(tfr("2026-10-31T16:00:00Z", "2027-03-14T18:00:00Z"), now, chicago)!!
        assertEquals("Sat 31 Oct 2026, 11:00 CDT (1600Z) – Sun 14 Mar 2027, 13:00 CDT (1800Z)", said)
        assertFalse(TfrWords.times(tfr("2026-11-14T18:00:00Z", "2026-11-15T18:00:00Z"), now, chicago)!!.contains("2026"))
    }

    @Test
    fun anOpenEndIsSaidAsSuch() {
        assertEquals("From Sat 14 Nov, 12:00 CST (1800Z) until further notice", TfrWords.times(tfr("2026-11-14T18:00:00Z", null), now, chicago))
        assertTrue(TfrWords.times(tfr(null, "2026-11-14T18:00:00Z"), now, chicago)!!.startsWith("Until Sat 14 Nov"))
        assertNull(TfrWords.times(tfr(null, null), now, chicago))
    }

    @Test
    fun itsKindPageAndLink() {
        assertEquals("TFR · Security", TfrWords.kind(tfr(null, null, "Security")))
        assertEquals("TFR", TfrWords.kind(tfr(null, null)))
        assertEquals("https://tfr.faa.gov/tfr3/?page=detail_6_4116", TfrWords.page("6/4116"))
        assertEquals("https://wingtipmaps.app/app/plan?tfr=6%2F4116", TfrWords.link("6/4116", "https://wingtipmaps.app"))
    }
}
