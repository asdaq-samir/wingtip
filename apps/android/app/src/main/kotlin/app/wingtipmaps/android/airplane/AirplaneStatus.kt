package app.wingtipmaps.android.airplane

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import app.wingtipmaps.android.AppClock
import app.wingtipmaps.android.R
import app.wingtipmaps.android.api.generated.PastFlightSummary
import app.wingtipmaps.android.format.Format
import app.wingtipmaps.android.format.ago
import kotlin.math.roundToInt

/** How long since, in seconds: said by the engine's one "... ago" (Format.ago). */
data class Ago(val seconds: Long) {
    fun words(): String = Format.ago(seconds.toDouble())
}

fun ago(ms: Long): Ago = Ago((ms / 1000).coerceAtLeast(0))

/**
 * What the airplane card's status line says, kept as what it means so the
 * words come from res/values/strings.xml when it is drawn (`words`), and a
 * unit test reads it without a screen. `problem` is said in the error style.
 */
sealed interface Status {
    val problem: Boolean get() = false

    data object Checking : Status
    /** `altitude` as ATC gives it, to the hundred feet (Format.reportedAltitude). */
    data class Flying(val altitude: String?, val speedKt: Int?) : Status
    data object Ground : Status
    data object Unknown : Status { override val problem get() = true }
    /** The words of a failure, already the model's own (Problems.say). */
    data class Failed(val why: String) : Status { override val problem get() = true }
    data class Landed(val at: String, val since: Ago) : Status
    data class LastHeard(val since: Ago) : Status
    data object NoneHeard : Status
}

/** What a page says of an airplane's air: the web's inAirWords. */
fun inAirStatus(inAir: InAir): Status = when (inAir) {
    InAir.Checking -> Status.Checking
    is InAir.Flying -> Status.Flying(inAir.altitudeFt?.let(Format::reportedAltitude), inAir.speedKt?.roundToInt())
    InAir.Ground -> Status.Ground
    InAir.Unknown -> Status.Unknown
    is InAir.Failed -> Status.Failed(inAir.why)
}

/**
 * The airplane card's one status line, under its tabs (the owner's P1,
 * 2026-11-14; the web's statusLine): in the air from the live find; else
 * where its last flight ended, from its past flights; else that none was
 * heard in adsb.lol's archive, about six weeks (wingtip.traffic
 * ARCHIVE_DAYS). `flights` newest first, null while still looked for.
 */
fun statusLine(inAir: InAir, flights: List<PastFlightSummary>?, nowMs: Long = AppClock.nowMs()): Status {
    if (inAir != InAir.Ground) return inAirStatus(inAir)
    val latest = flights?.firstOrNull { !it.inAir }
    if (latest != null) {
        val since = ago(nowMs - (latest.on * 1000).toLong())
        val at = latest.destination?.ident
        return if (latest.landed && at != null) Status.Landed(at, since) else Status.LastHeard(since)
    }
    if (flights != null && flights.isEmpty()) return Status.NoneHeard
    return inAirStatus(inAir)
}

/** The status's badge where it leads with one (the web's StatusLine):
 *  In the air; the rest are words alone. */
val Status.badge: app.wingtipmaps.android.ui.card.Status?
    get() = if (this is Status.Flying) app.wingtipmaps.android.ui.card.Status.InAir else null

/** The words after the badge, where there is one: the altitude and speed. */
@Composable
fun Status.rest(): String = when (this) {
    is Status.Flying -> listOfNotNull(altitude, speedKt?.let { stringResource(R.string.speed_kt, it) }).joinToString(" · ")
    else -> words()
}

/** The status in words, the strings' own. */
@Composable
fun Status.words(): String = when (this) {
    Status.Checking -> stringResource(R.string.status_checking)
    is Status.Flying -> listOfNotNull(stringResource(R.string.status_in_the_air), altitude, speedKt?.let { stringResource(R.string.speed_kt, it) }).joinToString(" · ")
    Status.Ground -> stringResource(R.string.status_ground)
    Status.Unknown -> stringResource(R.string.status_unknown)
    is Status.Failed -> why
    is Status.Landed -> stringResource(R.string.status_landed, at, since.words())
    is Status.LastHeard -> stringResource(R.string.status_last_heard, since.words())
    Status.NoneHeard -> stringResource(R.string.status_none_heard)
}
