package app.wingtipmaps.android.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.wingtipmaps.android.R
import app.wingtipmaps.android.map.MapLayersStore

/** The test tags of the chart's segments. */
object MapChartTags {
    const val CHART = "map-chart-"
}

/**
 * The Map card's Chart, first on the card as the web's is (the owner,
 * 2026-11-14: "chart should also have none option"): None, which draws no
 * FAA chart, only a plain ground in the look's colours with every vector
 * layer over it (ChartGround), or the sectional, with the terminal area
 * chart always over it where there is one. A setting of a few is Material's
 * segmented button (decision 0017). The phone draws one FAA chart.
 */
@Composable
fun MapChartRows() {
    val context = LocalContext.current
    val store = remember(context) { MapLayersStore.of(context) }
    val layers by store.layers.collectAsStateWithLifecycle()
    SectionTitle(stringResource(R.string.map_chart))
    val charts = listOf(false to stringResource(R.string.chart_none), true to stringResource(R.string.chart_sectional))
    SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
        charts.forEachIndexed { i, (chart, name) ->
            SegmentedButton(
                selected = layers.chart == chart,
                onClick = { store.set(MapLayersStore.Switch.CHART, chart) },
                shape = SegmentedButtonDefaults.itemShape(i, charts.size),
                modifier = Modifier.testTag(MapChartTags.CHART + if (chart) "sectional" else "none"),
            ) { Text(name) }
        }
    }
}
