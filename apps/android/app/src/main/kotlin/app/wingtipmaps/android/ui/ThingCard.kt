package app.wingtipmaps.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.core.graphics.toColorInt
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.wingtipmaps.android.Plan
import app.wingtipmaps.android.R
import app.wingtipmaps.android.airplane.AirplaneActionRow
import app.wingtipmaps.android.airplane.AirplaneRow
import app.wingtipmaps.android.airplane.AirplaneRowState
import app.wingtipmaps.android.airplane.TrackedFlightExtras
import app.wingtipmaps.android.api.name
import app.wingtipmaps.android.design.generated.CardAction
import app.wingtipmaps.android.design.generated.CardKind
import app.wingtipmaps.android.design.generated.WingtipSize
import app.wingtipmaps.android.design.generated.WingtipSpace
import app.wingtipmaps.android.flight.FlightModel
import app.wingtipmaps.android.flight.Tracking
import app.wingtipmaps.android.flight.Traffic
import app.wingtipmaps.android.format.Format
import app.wingtipmaps.android.here.HereCard
import app.wingtipmaps.android.live.DepartureLine
import app.wingtipmaps.android.live.SpecialUseRows
import app.wingtipmaps.android.map.MapPick
import app.wingtipmaps.android.map.MapStyle
import app.wingtipmaps.android.records.WatchKind
import app.wingtipmaps.android.ui.card.BadgedLine
import app.wingtipmaps.android.ui.card.Status
import app.wingtipmaps.android.ui.sheet.CardExit
import app.wingtipmaps.android.ui.sheet.CardPage

/**
 * The card of a thing on the map, as the web's map opens one in its
 * sheet (MapCard: AirspaceCardBody, VorCard, FixCard, WaypointCard, a
 * traffic airplane's; a field's is AirportCard, a leg's RouteLegCard):
 * one card over the search with its name and ← where the search was
 * (CardPage), the same from a tap on the map, an alert or a route
 * point's More Info (CardRequests): what it is, the figures a pilot reads
 * off it, each from the tapped feature's own fields or the engine
 * (MapRules), and the card kind's actions (CardActionRow), the same set
 * as the web's.
 *
 * @param onRouted every card closed and the FPL page shown: after an
 *   action that changes the route (Direct To, Add to Route, Hold Here), as
 *   a field's Fly Here shows it (the web's 4ff53c010).
 */
@Composable
fun ThingCard(pick: MapPick, plan: Plan, exit: CardExit, onRouted: () -> Unit) {
    val title = when (pick) {
        is MapPick.Airspace -> stringResource(R.string.airspace_class, pick.airspaceClass)
        is MapPick.Vor -> pick.ident
        is MapPick.NavaidAt -> pick.ident
        is MapPick.Point -> pick.ident
        is MapPick.Plane -> pick.hex.uppercase()
        is MapPick.Here -> stringResource(R.string.whats_here)
        // A field's and a leg's cards are their own (SheetPage.of).
        is MapPick.Airport -> pick.ident
        is MapPick.RouteLeg -> stringResource(R.string.route_leg)
        is MapPick.Plate -> pick.ident
        // Its NOTAM number the name, its kind the line under it (rules.md 13).
        is MapPick.Tfr -> pick.notamId
    }
    val actions = rememberRouteActions(plan)
    // An action that changes the route closes the card onto the FPL page,
    // so the route is seen being planned; Call, Address and Copy leave it open.
    val act: (CardAction, () -> Unit) -> Unit = { action, run ->
        run()
        if (action != CardAction.CALL && action != CardAction.ADDRESS && action != CardAction.COPY) onRouted()
    }
    // A VOR's kind, frequency and name under its ident.
    val subtitle = when (pick) {
        is MapPick.Vor -> vorLine(pick)
        is MapPick.NavaidAt -> foundVor(pick)?.let(::vorLine)
        else -> null
    }
    // Share sends the card's own link, at the bar's end as every card's.
    val context = LocalContext.current
    val link = linkOf(pick)
    val share: @Composable RowScope.() -> Unit = {
        if (pick is MapPick.Tfr) TfrShare(pick.notamId)
        if (link != null) {
            IconButton(onClick = { shareLink(context, title, link) }) { Icon(WingtipIcons.share, contentDescription = stringResource(R.string.share)) }
        }
    }
    CardPage(title = title, exit = exit, subtitle = subtitle, actions = share) { padding ->
        // Traffic is heard again by itself; no pull to refresh in a sheet.
        Box(Modifier.padding(padding)) {
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = WingtipSpace.Lg).padding(bottom = WingtipSpace.Lg),
                verticalArrangement = Arrangement.spacedBy(WingtipSpace.Sm),
            ) {
                when (pick) {
                    is MapPick.Airspace -> {
                        AirspaceCard(pick)
                        PointActions(CardKind.POINT, pick, actions, act)
                        SpecialUseRows(pick.lat, pick.lon)
                    }
                    // The actions under the name, then the content (the card rule's 13).
                    is MapPick.Vor -> {
                        NavaidActions(pick, dialFrequency(pick.freq), actions, act)
                        VorCard(pick)
                    }
                    is MapPick.NavaidAt -> NavaidAtBody(pick, actions, act)
                    is MapPick.Point -> {
                        NavaidActions(pick, null, actions, act)
                        PointCard(pick)
                    }
                    is MapPick.Plane -> PlaneCard(pick.hex)
                    is MapPick.Tfr -> TfrCard(pick.notamId)
                    is MapPick.Here -> {
                        PointActions(CardKind.POINT, pick, actions, act)
                        HereCard(pick.lat, pick.lon)
                        SpecialUseRows(pick.lat, pick.lon)
                    }
                    is MapPick.Airport, is MapPick.RouteLeg, is MapPick.Plate -> {}
                }
            }
        }
    }
}

@Composable
private fun PointActions(kind: CardKind, pick: MapPick, actions: RouteActions, act: (CardAction, () -> Unit) -> Unit) {
    val point = RouteActions.pointOf(pick) ?: return
    val copy = RouteActions.copyOf(pick)
    CardActionRow(kind, can = { actions.canPoint(it, copy != null) }, onAction = { a -> act(a) { actions.point(a, point, copy) } })
}

/** The card's head under its title: its mark's colour, what it is, and a
 *  line under that. */
@Composable
internal fun Head(colour: Color, kind: String, subtitle: String?) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(WingtipSpace.Md)) {
        Box(Modifier.size(width = WingtipSpace.Sm, height = WingtipSize.Chip).background(colour, MaterialTheme.shapes.extraSmall))
        Column {
            Text(kind, style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (!subtitle.isNullOrEmpty()) {
                Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

/** A row of a card: a name and its value, Material's list item. */
@Composable
internal fun Fact(name: String, value: String, description: Boolean = false) {
    ListItem(
        supportingContent = if (description) ({ Text(value) }) else null,
        trailingContent = if (description) null else ({ Text(value, style = MaterialTheme.typography.bodyLarge) }),
        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
        content = { Text(name) },
    )
}

internal fun ink(hex: String) = Color(hex.toColorInt())

/** An airplane heard (the web's traffic card): what it is, its height
 *  against own ship's as TCAS writes it (the engine's `traffic_marks`),
 *  its speed and track, and the airplane card's four buttons in the air
 *  (PlaneActions): Track, which follows it (Tracking) and keeps it ringed
 *  and in sight on the map, Alerts, Favorite and Figures. */
@Composable
private fun PlaneCard(hex: String, flight: FlightModel = hiltViewModel()) {
    val traffic = flight.traffic
    val tracking = flight.tracking
    val planes by traffic.planes.collectAsStateWithLifecycle()
    val marks by traffic.marks.collectAsStateWithLifecycle()
    val trafficProblem by traffic.problem.collectAsStateWithLifecycle()
    val watchProblem by tracking.problem.collectAsStateWithLifecycle()
    val tracked by tracking.hex.collectAsStateWithLifecycle()
    val i = planes.indexOfFirst { it.hex.equals(hex, ignoreCase = true) }
    val plane = planes.getOrNull(i)
    if (plane == null) {
        Head(ink(MapStyle.TRAFFIC_FAR), stringResource(R.string.traffic), stringResource(R.string.traffic_gone))
        return
    }
    val mark = marks.getOrNull(i)
    Head(
        ink(if (mark?.near == true) MapStyle.TRAFFIC_NEAR else MapStyle.TRAFFIC_FAR),
        listOfNotNull(plane.name, plane.type).joinToString(" · "),
        plane.registration?.takeIf { it != plane.name },
    )
    ProblemLine(trafficProblem)
    ProblemLine(watchProblem)
    // Heard now, so in the air: its badge leads its line, then its height and speed (rules.md 9).
    BadgedLine(
        Status.InAir,
        listOfNotNull(plane.altitudeFt?.let(Format::reportedAltitude), plane.speedKt?.let(Format::speed)).joinToString(" · "),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    // Its figures at a glance, as the planner hears them: altitude,
    // groundspeed and track, each its name over it (Figure), the way a
    // health app's top figures sit; a figure not heard is a dash.
    Row(Modifier.fillMaxWidth()) {
        Figure(stringResource(R.string.fact_altitude), plane.altitudeFt?.let(Format::reportedAltitude) ?: Format.NONE)
        Figure(stringResource(R.string.wording_ground_speed), plane.speedKt?.let(Format::speed) ?: Format.NONE)
        Figure(stringResource(R.string.fact_track), plane.trackDeg?.let { "${Format.heading(it)} true" } ?: Format.NONE)
    }
    mark?.label?.takeIf { it.isNotEmpty() }?.let { Fact(stringResource(R.string.fact_height), it) }
    // What it is and where it has flown, by its ICAO address (AirplaneLookup.heard).
    TrackedFlightExtras(plane)
    // The tower's departure event, where TDES sent one.
    DepartureLine(plane.callsign ?: plane.registration)
    PlaneActions(plane, tracking, isTracked = tracked == hex.lowercase())
    val source by traffic.source.collectAsStateWithLifecycle()
    Text(Traffic.credit(source), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

/** An airplane heard's row of the airplane card (AirplaneActionRow, the
 *  web's AirplaneCard in the air): Track; Alerts and Favorite by its ICAO
 *  address; Figures, its N-number's card on its Figures page, where the
 *  planner can fly it (its type's book, or the pilot's own). */
@Composable
private fun PlaneActions(plane: app.wingtipmaps.android.api.generated.TrafficAircraft, tracking: Tracking, isTracked: Boolean) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val follow by tracking.follow.collectAsStateWithLifecycle()
    val favorites by tracking.favorites.collectAsStateWithLifecycle()
    val watches by tracking.watches.collectAsStateWithLifecycle()
    val books by app.wingtipmaps.android.airplane.AirplaneBook.profiles.collectAsStateWithLifecycle()
    val records by androidx.compose.runtime.remember(context) { app.wingtipmaps.android.airplane.OwnAirplanes.of(context) }.records.collectAsStateWithLifecycle()
    val hex = plane.hex.lowercase()
    val tail = plane.registration?.trim()?.uppercase()?.takeIf(app.wingtipmaps.android.search.SearchGroups::looksLikeTail)
    val owned = tail != null && records.containsKey(app.wingtipmaps.android.airplane.OwnRecord.key(tail, ""))
    val stock = plane.type?.lowercase()?.takeIf { it in books }
    val alerting = watches.any { it.hex == hex }
    val can = AirplaneRow.Can(
        airborne = true, trackable = true, flyable = AirplaneRow.flyable(tail, stock, owned, flying = false), flying = false, hex = hex, keepable = true,
    )
    AirplaneActionRow(
        can, AirplaneRowState(following = isTracked && follow, alerting = alerting, starred = favorites.any { it.hex == hex }),
        onTrack = { on ->
            tracking.track(hex, plane)
            tracking.follow.value = on
        },
        onFly = {},
        onAlerts = { WatchKind.entries.forEach { kind -> if (tracking.watching(hex, kind) == alerting) tracking.toggleWatch(hex, plane.name, kind) } },
        onFavorite = { tracking.toggleFavorite(hex, plane.name, plane.type) },
        onFigures = { app.wingtipmaps.android.airplane.ProfileOpen.open(tail, figures = true) },
        modifier = Modifier.fillMaxWidth(),
    )
}
