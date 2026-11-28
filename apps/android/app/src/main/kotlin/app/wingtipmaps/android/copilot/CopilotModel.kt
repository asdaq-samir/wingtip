package app.wingtipmaps.android.copilot

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.wingtipmaps.android.AppClock
import app.wingtipmaps.android.api.AheadAlert
import app.wingtipmaps.android.api.generated.CopilotAround
import app.wingtipmaps.android.engine.generated.EngineContract
import app.wingtipmaps.android.flight.OwnShip
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

/** One message of the copilot's, the engine's. */
typealias CopilotMessage = EngineContract.CopilotMessage

/**
 * The in-flight copilot (the web's useCopilot): while flying, the one
 * message that matters most now from the engine's copilot_watch, over
 * the planner's reports round the airplane (/api/copilot/around, asked
 * again each minute or as the airplane gets somewhere new), the alerts
 * ahead and the plan's figures -- said aloud once where the pilot asked
 * for it (Copilot: Spoken). Nothing is refused or held back from the
 * pilot: the engine warns, the pilot decides (decision 0008).
 */
@HiltViewModel
class CopilotModel @Inject constructor(
    private val source: CopilotSource,
    private val rules: CopilotRules,
) : ViewModel() {
    private val _message = MutableStateFlow<CopilotMessage?>(null)
    val message: StateFlow<CopilotMessage?> = _message.asStateFlow()

    private var around: CopilotAround? = null
    private var askedFor: String? = null
    private var askedAtMs = 0L
    private var asking: Job? = null
    private var lookedAtMs: Long? = null
    private var firstSeen: Map<String, String?> = emptyMap()
    private var startedAtMs: Long? = null
    private val said = mutableSetOf<String>()
    private val dismissed = mutableSetOf<String>()

    /**
     * Each fix while the copilot is wanted: the planner asked where the
     * question has changed or a minute has gone, the engine every few
     * seconds. Off, or not flying, it says nothing, and the next flight
     * starts afresh.
     */
    fun look(
        mode: CopilotMode, flying: Boolean, fix: OwnShip.Fix?, flight: CopilotFlight?, ahead: List<AheadAlert>, voice: CopilotVoice?,
        minimums: EngineContract.CopilotWatchInputMinimums? = null, nowMs: Long = AppClock.nowMs(),
    ) {
        if (mode == CopilotMode.OFF || !flying || fix == null || flight == null) {
            reset()
            return
        }
        if (startedAtMs == null) startedAtMs = fix.atMs
        // Whether either is due, on a key of tenths of a degree, before the
        // route is measured: route_position over the whole line ran at
        // every fix, then the throttles threw most of it away. A leg passed
        // inside one tenth is asked about within the minute.
        val atLat = Math.round(fix.lat * 10) / 10.0
        val atLon = Math.round(fix.lon * 10) / 10.0
        val question = listOf(atLat, atLon, flight.dest, flight.alternate).joinToString("|")
        val askDue = question != askedFor || nowMs - askedAtMs >= ASK_MS
        val lookDue = lookedAtMs?.let { nowMs - it >= LOOK_MS } != false
        if (!askDue && !lookDue) return
        val along = rules.along(fix.lat, fix.lon, flight.line)
        if (askDue) ask(question, atLat, atLon, flight, along, nowMs)
        if (!lookDue) return
        lookedAtMs = nowMs
        val got = around ?: return
        val answer = rules.watch(input(fix, flight, got, along, ahead, minimums)) ?: return
        val first = answer.messages.firstOrNull { it.id !in dismissed }
        val shown = _message.value
        if (shown?.id != first?.id || shown?.title != first?.title) _message.value = first
        // Said once a message, and only the copilot's own: the alerts
        // ahead speak for themselves.
        if (first != null && !first.elsewhere && said.add(first.id) && mode == CopilotMode.SPOKEN) {
            if (first.level == "warning") voice?.interrupt(first.say) else voice?.say(first.say)
        }
    }

    /** OK: the message put away; a new one comes in its place. */
    fun dismiss() {
        val shown = _message.value ?: return
        dismissed += shown.id
        _message.value = null
        lookedAtMs = null
    }

    /** The planner asked from the rounded place the question names, and
     *  the rest of the route from that same place, as the web's useCopilot
     *  asks since 13e8e1f22: from the fix itself the path changed every
     *  0.3 nm, and the web's question was replaced before any answer came. */
    private fun ask(question: String, atLat: Double, atLon: Double, flight: CopilotFlight, along: Along?, nowMs: Long) {
        askedFor = question
        askedAtMs = nowMs
        asking?.cancel()
        asking = viewModelScope.launch {
            try {
                val got = source.around(atLat, atLon, flight.dest, flight.alternate, CopilotShapes.restOfRoute(atLat, atLon, flight.line, along?.leg ?: 0))
                // Each field's category the first time it was seen, so a
                // worse one later is said as a change.
                firstSeen = firstSeen + got.fields.filter { it.ident !in firstSeen }.associate { it.ident to it.metar?.flightCategory }
                around = got
                lookedAtMs = null
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                // A copilot that cannot read says nothing; the alerts
                // banner says when the planner does not answer.
            }
        }
    }

    private fun input(
        fix: OwnShip.Fix, flight: CopilotFlight, got: CopilotAround, along: Along?, ahead: List<AheadAlert>,
        minimums: EngineContract.CopilotWatchInputMinimums?,
    ): EngineContract.CopilotWatchInput = EngineContract.CopilotWatchInput(
        nowS = fix.atMs / 1000.0,
        own = EngineContract.CopilotWatchInputOwn(fix.lat, fix.lon, fix.trackDeg, fix.groundspeedKt),
        fields = CopilotShapes.fields(got, firstSeen),
        rules = flight.rules,
        // The pilot's own minimums (Setup) and whether anyone is aboard
        // (the Airplane page), as the web's copilotInput passes them.
        minimums = minimums, passengers = flight.passengers,
        // The fuel at takeoff and when the flight began: the engine takes
        // the burn over the time since (copilot_watch's started_s).
        fuelGal = flight.fuelGal, startedS = startedAtMs?.let { it / 1000.0 },
        burnGph = flight.burnGph, tasKt = flight.tasKt, dest = flight.dest, alternate = flight.alternate,
        remainingNm = along?.leftNm, plannedGsKt = flight.plannedGsKt,
        areas = CopilotShapes.areas(got), itws = CopilotShapes.itws(got),
        ahead = ahead.map { EngineContract.CopilotWatchInputAheadItem(it.id, it.kind, it.level, it.name) },
    )

    private fun reset() {
        _message.value = null
        firstSeen = emptyMap()
        startedAtMs = null
        said.clear()
        dismissed.clear()
        around = null
        askedFor = null
    }

    companion object {
        /** How often the copilot looks again: the engine's answer takes
         *  microseconds, but a message that changed a second ago needs no
         *  new look every fix. */
        const val LOOK_MS = 3_000L

        /** How often the planner is asked again: METARs come hourly and a
         *  SPECI at any time; TFRs, SFDPS and ITWS are read live. */
        const val ASK_MS = 60_000L
    }
}
