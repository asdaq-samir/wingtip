package app.wingtipmaps.android.ai.functions

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/** The generic engine-rule function: the engine's answer with its source,
 *  and a clear refusal for a rule not listed or an input that does not fit. */
class EngineRulesTest {
    private val engine = { name: String, input: String -> """{"asked":"$name","with":$input}""" }

    @Test
    fun aListedRuleIsAnsweredByTheEngineWithItsSource() {
        val got = EngineRules.ask("reserve_min", """{"ifr":false,"night":true}""", engine)
        assertEquals("""{"asked":"reserve_min","with":{"ifr":false,"night":true}}""", got.answer)
        assertTrue(got.source.contains("14 CFR 91.151"))
    }

    @Test
    fun aRuleNotOnTheListIsRefusedWithTheList() {
        val e = assertThrows(EngineRules.Refused::class.java) { EngineRules.ask("distance_nm", "{}", engine) }
        assertTrue(e.message!!.contains("reserve_min"))
    }

    @Test
    fun aBadInputIsRefused() {
        assertThrows(EngineRules.Refused::class.java) { EngineRules.ask("reserve_min", "not json", engine) }
        assertThrows(EngineRules.Refused::class.java) { EngineRules.ask("airspace_entry_rules", "{}", engine) }
    }

    @Test
    fun theFunctionNamesEveryMarkedRule() {
        assertEquals(10, PhoneRules.all.size)
        PhoneRules.all.forEach { assertTrue(PhoneRules.WORDS.contains(it.name)) }
    }
}
