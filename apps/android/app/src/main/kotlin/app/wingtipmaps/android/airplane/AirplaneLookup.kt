package app.wingtipmaps.android.airplane

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import app.wingtipmaps.android.api.Planner
import app.wingtipmaps.android.api.Problems
import app.wingtipmaps.android.api.airplaneDetails
import app.wingtipmaps.android.api.airplanePhoto
import app.wingtipmaps.android.api.findAirplane
import app.wingtipmaps.android.api.generated.AircraftRegistration
import app.wingtipmaps.android.api.generated.AirplaneDetails
import app.wingtipmaps.android.api.generated.AirplanePhoto
import app.wingtipmaps.android.api.generated.PastFlightPoint
import app.wingtipmaps.android.api.generated.PastFlightSummary
import app.wingtipmaps.android.api.generated.TrafficFound
import app.wingtipmaps.android.api.pastFlight
import app.wingtipmaps.android.api.pastFlights
import app.wingtipmaps.android.api.registered
import app.wingtipmaps.android.engine.Engine
import app.wingtipmaps.android.engine.generated.registeredProfile
import app.wingtipmaps.android.search.SearchGroups
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import javax.inject.Inject

/** Whether an airplane is in the air, from the live find
 *  (/api/traffic/find), which waits on the live sources: checking until it
 *  answers, never guessed. */
sealed interface InAir {
    data object Checking : InAir
    data class Flying(val hex: String, val altitudeFt: Double?, val speedKt: Double?) : InAir
    data object Ground : InAir
    /** The live sources could not say (adsb.lol busy, `checked` false). */
    data object Unknown : InAir
    data class Failed(val why: String) : InAir

    companion object {
        /** The find's answer as whether it is in the air. */
        fun of(found: TrafficFound): InAir {
            val plane = found.aircraft.firstOrNull()
            return when {
                plane != null -> Flying(plane.hex, plane.altitudeFt, plane.speedKt)
                found.checked == false -> Unknown
                else -> Ground
            }
        }
    }
}

/**
 * An airplane's card's view model (the owner's P1, 2026-11-14): its FAA
 * record asked by itself and drawn at once, whether it is in the air asked
 * of the live find beside it ("Checking whether it's in the air…" until
 * it answers), the rest of its public record, its photo (shown only when
 * that call answers) and its past flights by its ICAO address, each
 * failing on its own and said where it shows.
 */
@HiltViewModel
class AirplaneLookup @Inject constructor() : ViewModel() {
    data class State(
        val tail: String? = null,
        val record: AircraftRegistration? = null,
        val recordAsked: Boolean = false,
        val inAir: InAir = InAir.Checking,
        val details: AirplaneDetails? = null,
        val detailsProblem: String? = null,
        val photo: AirplanePhoto? = null,
        /** Its flights newest first; null while asked. */
        val flights: List<PastFlightSummary>? = null,
        val flightsProblem: String? = null,
        /** Its ICAO address, the registry's or the find's, for its flights. */
        val hex: String? = null,
        /** Its newest flight's way, for the sketch of where it has flown. */
        val trail: List<PastFlightPoint>? = null,
        /** The planner's book for its registered type (the engine's
         *  registered_profile, the web's profileOfRegistered); none for a
         *  type it has none for, none assumed. */
        val stock: String? = null,
    )

    private val _state = MutableStateFlow(State())
    val state: StateFlow<State> = _state.asStateFlow()
    private val jobs = mutableListOf<Job>()

    /** Its past flights asked too: only where its history is offered
     *  (OtherAirplanes); else its address is kept, for Favorite, and no
     *  flight of it fetched. */
    private var withFlights = false

    /** Everything asked for `tail` at once, each answer drawn as it comes. */
    fun open(tail: String, flights: Boolean) {
        if (_state.value.tail == tail && withFlights == flights) return
        withFlights = flights
        jobs.forEach { it.cancel() }
        jobs.clear()
        _state.value = State(tail = tail)
        jobs += viewModelScope.launch {
            val record = quietly { Planner.registered(tail) }
            val stock = record?.let { Engine.registeredProfile(it.manufacturer, it.model, it.year?.toDouble()).getOrNull() }
            _state.update { it.copy(record = record, recordAsked = true, stock = stock) }
            record?.modeSHex?.let(::flightsOf)
        }
        jobs += viewModelScope.launch {
            val inAir = try {
                InAir.of(Planner.findAirplane(tail))
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                InAir.Failed(Problems.say("Whether it is in the air could not be checked", e))
            }
            _state.update { it.copy(inAir = inAir) }
            (inAir as? InAir.Flying)?.hex?.let(::flightsOf)
        }
        jobs += viewModelScope.launch {
            try {
                val details = Planner.airplaneDetails(tail)
                _state.update { it.copy(details = details, detailsProblem = null) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                _state.update { it.copy(detailsProblem = Problems.say("Its history could not be fetched", e)) }
            }
        }
        jobs += viewModelScope.launch {
            val photo = Planner.airplanePhoto(tail)
            _state.update { it.copy(photo = photo) }
        }
    }

    /**
     * An airplane heard by its ICAO address (a tracked flight's card): the
     * registry's record and the rest by its registration where it is an
     * N-number, else its flights alone by the address it was heard on.
     */
    fun heard(hex: String, registration: String?) {
        val key = hex.lowercase()
        if (_state.value.hex == key) return
        val tail = registration?.uppercase()?.takeIf(SearchGroups::looksLikeTail)
        if (tail != null) open(tail, flights = true) else {
            jobs.forEach { it.cancel() }
            jobs.clear()
            withFlights = true
            _state.value = State(inAir = InAir.Unknown, recordAsked = true)
        }
        flightsOf(key)
    }

    /** Its past flights, once its address is known (the registry's first). */
    private fun flightsOf(hex: String) {
        if (_state.value.hex != null) return
        _state.update { it.copy(hex = hex.lowercase()) }
        if (!withFlights) return
        jobs += viewModelScope.launch {
            try {
                val flights = Planner.pastFlights(hex).flights
                _state.update { it.copy(flights = flights, flightsProblem = null) }
                // Its newest flight's way, sketched where it has flown.
                flights.firstOrNull()?.let { newest -> quietly { Planner.pastFlight(hex, newest.id) } }?.let { f -> _state.update { it.copy(trail = f.points) } }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                _state.update { it.copy(flightsProblem = Problems.say("Its past flights could not be fetched", e)) }
            }
        }
    }

    private suspend fun <T> quietly(call: suspend () -> T): T? = try {
        call()
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        null
    }
}
