package app.wingtipmaps.android

import androidx.test.ext.junit.runners.AndroidJUnit4
import app.wingtipmaps.android.engine.Engine
import app.wingtipmaps.android.engine.EngineException
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith

@Serializable
private data class TextAsk(val text: String)

/**
 * The engine on an Android phone, through this app's own bridge (the
 * generated UniFFI Kotlin, Engine.kt): the checklists' phases, the
 * passengers' briefing and a name it has no rule for. The shared
 * fixtures' cases through the bridge are EngineFixturesTest's.
 */
@RunWith(AndroidJUnit4::class)
class EngineTest {
    @Test
    fun thePhasesAreHeadingsAloneInTheHandbooksOrder() {
        assertEquals(13, app.wingtipmaps.android.checklist.ChecklistPhases.NORMAL.getOrThrow().size)
        assertEquals("Preflight inspection", app.wingtipmaps.android.checklist.ChecklistPhases.NORMAL.getOrThrow().first())
        assertEquals("Securing the airplane", app.wingtipmaps.android.checklist.ChecklistPhases.NORMAL.getOrThrow().last())
        assertEquals(12, app.wingtipmaps.android.checklist.ChecklistPhases.EMERGENCY.getOrThrow().size)
        assertEquals("Engine failure on the takeoff roll", app.wingtipmaps.android.checklist.ChecklistPhases.EMERGENCY.getOrThrow().first())
        assertEquals("Inadvertent icing", app.wingtipmaps.android.checklist.ChecklistPhases.EMERGENCY.getOrThrow().last())
        val text = app.wingtipmaps.android.checklist.ChecklistPhases.template(app.wingtipmaps.android.checklist.ChecklistKind.EMERGENCY).getOrThrow()
        val lines = text.lines().filter { it.isNotBlank() }
        // Every line a heading: no item, so nothing of a manufacturer's.
        assertTrue(lines.all { it.startsWith("# ") })
        assertEquals(app.wingtipmaps.android.checklist.ChecklistPhases.EMERGENCY.getOrThrow(), lines.map { it.removePrefix("# ") })
        assertFalse(app.wingtipmaps.android.checklist.ChecklistPhases.template(app.wingtipmaps.android.checklist.ChecklistKind.NORMAL).getOrThrow().contains("--"))
    }

    /** The passengers' briefing, the engine's (passenger_briefing):
     *  14 CFR 91.107(a)'s two first, each with its source. */
    @Test
    fun thePassengerBriefingIsTheEnginesEachWithItsSource() {
        val items = app.wingtipmaps.android.briefing.PassengerBriefing.ITEMS.getOrThrow()
        assertEquals(listOf("pax-belts", "pax-fastened", "pax-air", "pax-fire", "pax-exits", "pax-traffic", "pax-questions"), items.map { it.key })
        assertEquals("14 CFR 91.107(a)(1)", items[0].rule)
        assertEquals("14 CFR 91.107(a)(2), (3)", items[1].rule)
        assertTrue(items.first { it.key == "pax-exits" }.rule.contains("PA.II.B.S2"))
    }

    @Test
    fun aNameTheEngineHasNoRuleForIsRefusedInItsOwnWords() {
        try {
            Engine.call<TextAsk, JsonObject>("no_such_rule", TextAsk(""))
            fail("the engine should have refused")
        } catch (e: EngineException) {
            assertFalse(e.message.isNullOrEmpty())
        }
    }
}
