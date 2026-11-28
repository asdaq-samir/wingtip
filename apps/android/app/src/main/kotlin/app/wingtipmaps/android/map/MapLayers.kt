package app.wingtipmaps.android.map

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import app.wingtipmaps.android.settings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * What the map draws, the web's four layers and its chart (the owner,
 * 2026-11-14: "I want to keep it simple though. can we just have four
 * layers aeronautical, weather, traffic, private/military in the map
 * settings?", and "chart should also have none option"): Aeronautical
 * (the Class B, C and D and special-use airspace, and the VORs, fixes and
 * VFR waypoints) and Weather (the fields' weather marks and the weather
 * picked) on until turned off; the private and the armed services' fields
 * off (one is landed at only with its owner's leave, NASR APT_BASE facility
 * use PR; a civil airplane lands at a military field only with the
 * service's permission; a joint-use field is drawn either way). Traffic
 * is TrafficSwitch's. The chart is drawn unless None; the terminal area
 * chart is always drawn where it exists, with no switch (the owner,
 * 2026-11-14: "TAC switch is not needed, just have it on by default").
 */
data class MapLayers(
    val aeronautical: Boolean = true,
    val weather: Boolean = true,
    val privateMilitary: Boolean = false,
    /** The FAA chart drawn; false is the Map card's Chart None (ChartGround). */
    val chart: Boolean = true,
    /** The map's words grown with the pilot's font scale, up to 1.2 times
     *  (MapLabels; the Map card's Larger Map Labels, off at first). */
    val largerLabels: Boolean = false,
) {
    /**
     * What the chart draws while the emergency assistant is open: every
     * private and military field too, whatever their switches say, since in
     * an emergency the pilot may land at any of them (14 CFR 91.3(b)) and
     * the assistant's list ranks them (the owner, 2026-11-13). The switches
     * themselves are not touched, so they are as the pilot left them once
     * it closes.
     */
    fun duringEmergency(open: Boolean): MapLayers = if (open) copy(privateMilitary = true) else this
}

/**
 * The map's switches kept in the app's settings file, each under its own
 * key, so a choice holds across launches; read once, a choice made before
 * the read lands winning, as TrafficSwitch does. Its own small piece so
 * its wiring is tested on a plain DataStore.
 */
class MapLayersStore(private val store: DataStore<Preferences>, private val scope: CoroutineScope) {
    /** One of the switches, by its key in the file. */
    enum class Switch(val key: Preferences.Key<Boolean>) {
        AERONAUTICAL(booleanPreferencesKey("map_aeronautical")),
        WEATHER(booleanPreferencesKey("map_weather")),
        PRIVATE_MILITARY(booleanPreferencesKey("map_private_military")),
        CHART(booleanPreferencesKey("map_chart")),
        LARGER_LABELS(booleanPreferencesKey("map_larger_labels")),
    }

    private val _layers = MutableStateFlow(MapLayers())
    val layers: StateFlow<MapLayers> = _layers.asStateFlow()

    /** The switches set before the kept values were read, which the read
     *  leaves as the pilot set them. */
    private val touched = HashSet<Switch>()

    val loaded: Job = scope.launch {
        val kept = store.data.first()
        _layers.update { now ->
            Switch.entries.fold(now) { acc, s ->
                val value = kept[s.key]
                if (value == null || s in touched) acc else turned(acc, s, value)
            }
        }
    }

    /** A switch turned on or off now and kept; the write's job. */
    fun set(switch: Switch, on: Boolean): Job {
        touched += switch
        _layers.update { turned(it, switch, on) }
        return scope.launch { store.edit { it[switch.key] = on } }
    }

    companion object {
        fun turned(layers: MapLayers, switch: Switch, on: Boolean): MapLayers = when (switch) {
            Switch.AERONAUTICAL -> layers.copy(aeronautical = on)
            Switch.WEATHER -> layers.copy(weather = on)
            Switch.PRIVATE_MILITARY -> layers.copy(privateMilitary = on)
            Switch.CHART -> layers.copy(chart = on)
            Switch.LARGER_LABELS -> layers.copy(largerLabels = on)
        }

        @Volatile
        private var shared: MapLayersStore? = null

        /** The app's one store of the map's switches. */
        fun of(context: Context): MapLayersStore =
            shared ?: synchronized(this) {
                shared ?: MapLayersStore(
                    context.applicationContext.settings,
                    CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
                ).also { shared = it }
            }
    }
}
