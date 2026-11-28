package app.wingtipmaps.android.ui

import app.wingtipmaps.android.Config
import app.wingtipmaps.android.api.generated.Tfr
import app.wingtipmaps.android.engine.Engine
import app.wingtipmaps.android.engine.MapRules
import app.wingtipmaps.android.engine.generated.EngineContract
import app.wingtipmaps.android.engine.generated.tfrRead
import app.wingtipmaps.android.format.Format
import app.wingtipmaps.android.map.TfrLayer
import app.wingtipmaps.android.navigation.generated.LinkKey
import app.wingtipmaps.android.navigation.generated.Screen
import java.net.URLEncoder
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * What a TFR's card says of it (TfrCard), as the web's TfrCard and the
 * iPhone's: the rules the engine's, the words here. Whether it is in force
 * by gonogo_tfr_when, the rule the map draws it by (TfrLayer.inForce), so
 * the card's Active and the area's solid edge never differ; where it is and
 * the rule it is under by tfr_read; its times on this phone's clock with
 * their zone and UTC beside them, and the year where either end is not
 * this year's.
 */
object TfrWords {
    /** Its own page on tfr.faa.gov, its NOTAM number's slash an underscore
     *  ("4/1234" is detail_4_1234). */
    fun page(notamId: String) = "https://tfr.faa.gov/tfr3/?page=detail_${notamId.replace('/', '_')}"

    /** Its link, which opens its card on the web and the iPhone (`tfr=`). */
    fun link(notamId: String, origin: String = Config.gateway) =
        "$origin${Screen.LINK_PATH}?${LinkKey.TFR.key}=${URLEncoder.encode(notamId, "UTF-8")}"

    fun active(tfr: Tfr, nowMs: Long): Boolean = TfrLayer.inForce(tfr, nowMs)

    /** tfr_read: its altitudes and where (`where`), and the rule it is
     *  under as the regulation (`rule`, "Special security instructions, 14
     *  CFR 99.7"); a floor or ceiling that differs by area said so. */
    fun read(tfr: Tfr): EngineContract.TfrReadAnswer? = Engine.tfrRead(
        kind = tfr.kind, rule = tfr.rule, title = tfr.title,
        floorFt = tfr.floorFt, floorRef = tfr.floorRef, ceilingFt = tfr.ceilingFt, ceilingRef = tfr.ceilingRef,
        floorVaries = tfr.floorVaries, ceilingVaries = tfr.ceilingVaries,
    ).getOrNull()

    /** Its purpose as the FAA gives it, in sentence case (faa_words); else
     *  the rule it is under, the engine's words for it. */
    fun purpose(tfr: Tfr, read: EngineContract.TfrReadAnswer?): String? = tfr.purpose?.let(MapRules::faaWords) ?: read?.rule

    /** Its kind under its name: "TFR · Security". */
    fun kind(tfr: Tfr): String = listOfNotNull("TFR", tfr.kind?.takeIf { it.isNotEmpty() }).joinToString(" · ")

    /**
     * When it is in force, as the web's tfrTimes: "Tue 6 Oct, 18:00 CDT
     * (2300Z) – 20:00 CDT (0100Z)", "From Thu 1 Oct, 11:00 CDT (1600Z)
     * until further notice", "Until …"; each end in its own zone's
     * abbreviation (a TFR across a change to standard time); the year on
     * both ends where either is not this year's ("Sun 1 Nov 2026, 01:00 CST
     * (0700Z) – Sun 14 Mar 2027, …"). Null with neither end.
     */
    fun times(tfr: Tfr, now: Instant, zone: ZoneId = ZoneId.systemDefault()): String? {
        val from = FieldNotams.instantOf(tfr.effective)
        val to = FieldNotams.instantOf(tfr.expires)
        val year = now.atZone(zone).year
        val withYear = listOfNotNull(from, to).any { it.atZone(zone).year != year }
        val date = DateTimeFormatter.ofPattern(if (withYear) "EEE d MMM yyyy" else "EEE d MMM", Locale.US).withZone(zone)
        val time = DateTimeFormatter.ofPattern("HH:mm zzz", Locale.US).withZone(zone)
        val clock = { at: Instant -> "${time.format(at)} (${Format.zulu(at)})" }
        val day = { at: Instant -> "${date.format(at)}, ${clock(at)}" }
        return when {
            from != null && to != null ->
                "${day(from)} – ${if (from.atZone(zone).toLocalDate() == to.atZone(zone).toLocalDate()) clock(to) else day(to)}"
            from != null -> "From ${day(from)} until further notice"
            to != null -> "Until ${day(to)}"
            else -> null
        }
    }
}
