package app.wingtipmaps.android.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import app.wingtipmaps.android.R
import app.wingtipmaps.android.api.AirportPlace
import app.wingtipmaps.android.format.Format
import app.wingtipmaps.android.ui.card.CardFact
import app.wingtipmaps.android.ui.card.CardFacts
import kotlinx.coroutines.delay
import java.time.Instant

/**
 * The airport card's facts in a row at the head of its Info tab, as Apple
 * Maps' place card's (C1, the owner, 2026-11-14; the web's PlaceFacts):
 * five, always all five in this order, a dash where one is not known, so
 * the row never changes shape and never scrolls:
 *  - Weather: the flight category (AIM 7-1-7) as its badge.
 *  - Airspace: the class at the field's surface now, the engine's (14 CFR
 *    71), a part-time one with the day's next change (AirportAirspace).
 *  - Elev.: NASR's field elevation, feet MSL.
 *  - Pattern: the traffic pattern altitude, the planner's from the engine
 *    (NASR's TPA, else AIM 4-3-3a's 1,000 feet above the field).
 *  - Dist.: from own ship, else "From KMSN", the route's departure, the
 *    engine's great circle, its figure alone ("12 nm").
 * The hours are read at the field's own clock, each minute.
 */
@Composable
fun AirportFactStrip(place: AirportPlace, facts: AirportFacts?) {
    var now by remember { mutableStateOf(Instant.now()) }
    LaunchedEffect(place.ident) {
        while (true) {
            delay(MINUTE_MS)
            now = Instant.now()
        }
    }
    val hours = remember(place.ident, place.airspaceHours, now.epochSecond / 60) { AirportAirspace.hoursAt(place, now) }
    val airspace = AirportAirspace.words(place, hours, stringResource(R.string.airspace_part_time))
    val none = Format.NONE
    val category = facts?.category
    CardFacts(
        listOf(
            CardFact(stringResource(R.string.fact_weather), category ?: none, content = category?.let { c -> { CategoryChip(c) } }),
            CardFact(stringResource(R.string.fact_airspace), airspace.value.let { if (it == none) it else stringResource(R.string.airspace_class_word, it) }, note = airspace.note),
            CardFact(stringResource(R.string.fact_elev), place.elevationFt?.let { Format.altitude(it) } ?: none),
            CardFact(stringResource(R.string.fact_pattern), place.pattern?.altitudeFt?.let { Format.altitude(it) } ?: none),
            CardFact(
                facts?.fromIdent?.let { stringResource(R.string.fact_from, it) } ?: stringResource(R.string.fact_dist),
                // Whole miles, the figure alone as the web's strip says it.
                facts?.distanceNm?.let { Format.wholeMiles(it) } ?: none,
            ),
        ),
        tag = "place-facts",
    )
}

private const val MINUTE_MS = 60_000L
