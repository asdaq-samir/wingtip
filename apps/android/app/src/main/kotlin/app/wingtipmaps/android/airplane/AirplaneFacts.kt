package app.wingtipmaps.android.airplane

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import app.wingtipmaps.android.R
import app.wingtipmaps.android.api.generated.AircraftModel
import app.wingtipmaps.android.api.generated.AircraftRegistration
import app.wingtipmaps.android.ui.card.CardFact
import app.wingtipmaps.android.ui.card.CardFacts

/**
 * What an airplane's fact strip says, kept as what it means so a unit test
 * reads it without a screen (the web's AirplaneFacts, 2026-11-27): its
 * maker as the first fact's small grey name and its model as the value
 * ("Airbus" over "A321": the FAA registry's make_short and model_short,
 * else traffic's own description split at its first space), then Year,
 * Seats and Engines (the FAA's reference record, else the registration's),
 * Weight (the FAA's weight class for its model, written short) and, for
 * traffic the registry does not hold, its ICAO address. Each only where
 * there is one; Engines gives way to nothing here, as no operator is known
 * on the phone.
 */
data class AirplaneFactsSaid(
    val maker: String?,
    val made: String?,
    val year: String?,
    val seats: Int?,
    val engines: Int?,
    val weight: String?,
    /** The ICAO address of traffic the registry has no record of. */
    val address: String?,
) {
    /** Nothing to say: the strip's room is the pictures'. */
    val empty: Boolean get() = maker == null && made == null && year == null && address == null

    companion object {
        /** `type` stands in for the make and model where the registry has no
         *  record (a tracked flight's traffic type); `address` is set for
         *  traffic the registry does not hold. */
        fun of(record: AircraftRegistration?, model: AircraftModel? = null, type: String? = null, address: String? = null): AirplaneFactsSaid {
            val words = type?.trim()?.split(Regex("\\s+"))?.filter { it.isNotEmpty() }.orEmpty()
            val maker = record?.makeShort ?: words.takeIf { it.size > 1 }?.first()
            val made = if (record != null) record.modelShort else words.drop(if (words.size > 1) 1 else 0).joinToString(" ").ifEmpty { null }
            return AirplaneFactsSaid(
                maker = maker,
                made = made,
                year = record?.year?.toString(),
                seats = model?.seats ?: record?.seats,
                engines = model?.engines ?: record?.engines,
                weight = shortWeight(model?.weightClass),
                address = address?.uppercase(),
            )
        }

        /** The FAA's weight class short: "Up to 12,499 lb" is "≤12,499 lb". */
        fun shortWeight(words: String?): String? = words
            ?.replace(Regex("^(?:UAV )?up to ", RegexOption.IGNORE_CASE), "≤")
            ?.replace(Regex("^(.+) and over$"), "≥$1")
            ?.replace(" to ", "–")
    }
}

/** The strip under an airplane card's actions, as the airport card has its
 *  own (the owner, 2026-11-14: "make sure the airplane card looks similar
 *  to airport card"), spread across the card in one row. */
@Composable
fun AirplaneFacts(said: AirplaneFactsSaid) {
    if (said.empty) return
    val facts = listOfNotNull(
        if (said.maker != null || said.made != null) {
            CardFact(if (said.made != null) said.maker ?: stringResource(R.string.airplane_fact_model) else stringResource(R.string.airplane_fact_make), said.made ?: said.maker.orEmpty(), shrink = true)
        } else {
            null
        },
        said.year?.let { CardFact(stringResource(R.string.airplane_fact_year), it) },
        said.seats?.let { CardFact(stringResource(R.string.airplane_fact_seats), it.toString()) },
        said.engines?.let { CardFact(stringResource(R.string.airplane_fact_engines), it.toString()) },
        said.weight?.let { CardFact(stringResource(R.string.airplane_fact_weight), it) },
        said.address?.let { CardFact(stringResource(R.string.airplane_fact_address), it) },
    )
    CardFacts(facts, tag = "airplane-facts")
}
