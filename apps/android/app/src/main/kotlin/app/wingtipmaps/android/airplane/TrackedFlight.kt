package app.wingtipmaps.android.airplane

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.wingtipmaps.android.api.generated.TrafficAircraft

/**
 * What an airplane the map hears (a tracked flight's card) has of the
 * airplane card (the web's merged AirplaneCard, 2026-11-26): looked up by
 * its ICAO address, its registry record by its N-number where it has one
 * (AirplaneLookup.heard), then its fact strip (what it is, and for traffic
 * the FAA's registry does not hold, its ICAO address) and where it has
 * flown, sketched where that says something.
 */
@Composable
fun TrackedFlightExtras(plane: TrafficAircraft, lookup: AirplaneLookup = hiltViewModel()) {
    LaunchedEffect(plane.hex, plane.registration) { lookup.heard(plane.hex, plane.registration) }
    val looked by lookup.state.collectAsStateWithLifecycle()
    AirplaneFacts(AirplaneFactsSaid.of(looked.record, looked.details?.model, plane.type, address = plane.hex.takeIf { looked.record == null }))
    FlownSketch(looked)
}
