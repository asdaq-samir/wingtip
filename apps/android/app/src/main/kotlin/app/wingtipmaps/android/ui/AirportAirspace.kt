package app.wingtipmaps.android.ui

import app.wingtipmaps.android.api.AirportPlace
import app.wingtipmaps.android.engine.Engine
import app.wingtipmaps.android.engine.generated.EngineContract
import app.wingtipmaps.android.engine.generated.surfaceHours
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.Locale

/**
 * The airport card's Airspace fact, as the web's surfaceHoursWords says
 * it: the class in force at the field's surface now, the engine's
 * (`surface_airspace`, 14 CFR 71; a shelf over the field is not its
 * class), and for a part-time one the day's next change at the field's
 * own clock from the engine's `surface_hours` (NASR's CLS_ARSP
 * AIRSPACE_HRS, AIM 3-2-5a1): "G after 22:00 local", "D from 06:00
 * local", or "Part-time" where the hours are not known. Only the words
 * are written here; which class is in force is the engine's.
 */
internal object AirportAirspace {
    /** The class's words and the note under them; a dash with no airspace. */
    data class Words(val value: String, val note: String?)

    private const val NONE = "—"

    /** The part-time area's hours at `at`, read at the field's own clock. */
    fun hoursAt(place: AirportPlace, at: Instant): EngineContract.SurfaceHoursAnswer? {
        val hours = place.airspaceHours ?: return null
        val zone = place.timeZone?.let { runCatching { ZoneId.of(it) }.getOrNull() } ?: return null
        val now = at.atZone(zone)
        val january = Instant.parse("${now.year}-01-01T00:00:00Z").atZone(zone).offset.totalSeconds
        val july = Instant.parse("${now.year}-07-01T00:00:00Z").atZone(zone).offset.totalSeconds
        val offset = now.offset.totalSeconds
        return Engine.surfaceHours(
            hours = hours, year = now.year, month = now.monthValue, day = now.dayOfMonth,
            // Monday 0, as the engine counts.
            weekday = now.dayOfWeek.value - 1,
            minute = now.truncatedTo(ChronoUnit.MINUTES).let { it.hour * 60 + it.minute },
            utcOffsetMin = offset / 60,
            dst = offset > minOf(january, july),
        ).getOrNull()
    }

    fun words(place: AirportPlace, hours: EngineContract.SurfaceHoursAnswer?, partTime: String): Words {
        val surface = place.surfaceAirspace ?: return Words(NONE, null)
        return wordsOf(surface.airspaceClass, surface.partTime, hours, partTime)
    }

    /** The class in force (the part-time one while in effect, else the
     *  line's other class; the surface class where the hours are not
     *  known) and its note. */
    fun wordsOf(cls: String, partTime: Boolean, hours: EngineContract.SurfaceHoursAnswer?, partTimeWords: String): Words {
        val now = if (!partTime || hours?.known != true || hours.inForce == null) cls
        else if (hours.inForce) cls else hours.other ?: cls
        return Words(now, note(cls, partTime, hours, partTimeWords))
    }

    private fun note(cls: String, partTimeArea: Boolean, hours: EngineContract.SurfaceHoursAnswer?, partTime: String): String? {
        if (!partTimeArea) return null
        if (hours?.known != true || hours.inForce == null) return partTime
        val change = hours.change ?: return if (hours.inForce) null else partTime
        return when {
            hours.inForce -> hours.other?.let { "$it after ${clock(change.at)} local" } ?: partTime
            else -> "$cls from ${clock(change.at)} local"
        }
    }

    private fun clock(minute: Int) = String.format(Locale.US, "%02d:%02d", minute / 60 % 24, minute % 60)
}
