package app.wingtipmaps.android.airplane

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import app.wingtipmaps.android.R
import app.wingtipmaps.android.design.generated.WingtipSpace
import app.wingtipmaps.android.engine.Engine
import app.wingtipmaps.android.engine.generated.distanceNm
import app.wingtipmaps.android.tiles.TileGrid

/** The points scaled into a box of `w` by `h` with `pad` round it, north
 *  up and the shape's own proportions kept (Web Mercator, as the chart
 *  draws it; one scale for both ways). */
internal fun sketchFit(lats: List<Double>, lons: List<Double>, w: Float, h: Float, pad: Float): List<Offset> {
    if (lats.isEmpty()) return emptyList()
    val xs = lons.map { Math.toRadians(it) }
    val ys = lats.map { TileGrid.mercatorY(it) }
    val spanX = (xs.max() - xs.min()).takeIf { it > 0 } ?: 1e-9
    val spanY = (ys.max() - ys.min()).takeIf { it > 0 } ?: 1e-9
    val scale = minOf((w - 2 * pad) / spanX, (h - 2 * pad) / spanY)
    val offX = (w - spanX * scale) / 2
    val offY = (h - spanY * scale) / 2
    return xs.indices.map { Offset((offX + (xs[it] - xs.min()) * scale).toFloat(), (offY + (ys.max() - ys[it]) * scale).toFloat()) }
}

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

/**
 * Where an airplane has flown, sketched on a tile of its card as the web's
 * LiveSketch draws it: the path in the theme's tint on the tile's plain
 * ground, a dot where it is now (or was last), north up, under its name.
 * Drawn only where SketchSays.worth it.
 */
@Composable
fun FlightSketch(lats: List<Double>, lons: List<Double>, modifier: Modifier = Modifier) {
    Card(
        modifier.fillMaxWidth().testTag("flight-sketch"),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
    ) {
        Column(Modifier.padding(WingtipSpace.Md)) {
            Text(stringResource(R.string.airplane_has_flown), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            val ink = MaterialTheme.colorScheme.primary
            Canvas(Modifier.fillMaxWidth().height(SKETCH_HEIGHT)) {
                val at = sketchFit(lats, lons, size.width, size.height, WingtipSpace.Lg.toPx())
                val path = Path().apply {
                    moveTo(at.first().x, at.first().y)
                    at.drop(1).forEach { lineTo(it.x, it.y) }
                }
                drawPath(path, ink, style = Stroke(width = WingtipSpace.Xs.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                drawCircle(ink, radius = WingtipSpace.Sm.toPx(), center = at.last())
            }
        }
    }
}

/** The sketch of the newest flight's way, where SketchSays.worth it: an end
 *  known is a field it left or is bound for. */
@Composable
fun FlownSketch(looked: AirplaneLookup.State, modifier: Modifier = Modifier) {
    val trail = looked.trail ?: return
    val newest = looked.flights?.firstOrNull()
    val endKnown = newest?.origin != null || newest?.destination != null
    val lats = remember(trail) { trail.map { it.lat } }
    val lons = remember(trail) { trail.map { it.lon } }
    if (remember(trail, endKnown) { SketchSays.worth(lats, lons, endKnown) }) FlightSketch(lats, lons, modifier)
}

private val SKETCH_HEIGHT = 160.dp
