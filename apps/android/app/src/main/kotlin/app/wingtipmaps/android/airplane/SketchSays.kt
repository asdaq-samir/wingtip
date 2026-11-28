package app.wingtipmaps.android.airplane

import app.wingtipmaps.android.engine.Engine
import app.wingtipmaps.android.engine.generated.distanceNm

/**
 * Whether "Where it has flown" is worth its tile (the web's sketchSays,
 * 2026-11-28): two reports at the least, and an end known (a field it left
 * or is bound for), or a way that reaches 20 nm from where it starts. The
 * planner's shortest flight is two minutes (wingtip.traffic LEG_MIN_S), at
 * an airliner's 600 kt 20 nm, so a few minutes caught out of the
 * receivers' reach stays under it: a bare line on white that says less
 * than the map (the owner, 2026-11-26). The distance is the engine's.
 */
object SketchSays {
    const val SPAN_NM = 20.0

    fun worth(
        lats: List<Double>,
        lons: List<Double>,
        endKnown: Boolean,
        distanceNm: (Double, Double, Double, Double) -> Double? = { a, b, c, d -> Engine.distanceNm(a, b, c, d).getOrNull() },
    ): Boolean {
        if (lats.size < 2) return false
        if (endKnown) return true
        return lats.indices.any { i -> (distanceNm(lats[0], lons[0], lats[i], lons[i]) ?: 0.0) >= SPAN_NM }
    }
}
