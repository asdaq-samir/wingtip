package app.wingtipmaps.android

import app.wingtipmaps.android.navigation.generated.Screen
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** A VOR's link, as the web's navaidLink writes it and its parser reads it. */
class LinksNavaidTest {
    private val host = "wingtip.example"

    @Test
    fun aVorsLinkIsItsIdentAndPlaceToFourPlaces() {
        val link = Links.navaidLink("OBK", 42.22143, -87.95172, origin = "https://$host")
        assertEquals("https://$host${Screen.LINK_PATH}?navaid=OBK%4042.2214%2C-87.9517", link)
        assertEquals(Links.Navaid("OBK", 42.2214, -87.9517), Links.parse(link, host))
    }

    @Test
    fun aBadVorLinkOpensNothing() {
        assertNull(Links.parse("https://$host${Screen.LINK_PATH}?navaid=OBK", host))
        assertNull(Links.parse("https://$host${Screen.LINK_PATH}?navaid=OBK%4095%2C10", host))
    }
}
