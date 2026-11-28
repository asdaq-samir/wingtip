package app.wingtipmaps.android.search

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.LocalAirport
import androidx.compose.material.icons.filled.NearMe
import androidx.compose.material.icons.outlined.ChangeHistory
import androidx.compose.material3.AssistChip
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import app.wingtipmaps.android.R
import app.wingtipmaps.android.airplane.OwnRecord
import app.wingtipmaps.android.airplane.inAirStatus
import app.wingtipmaps.android.airplane.words
import app.wingtipmaps.android.api.AirportSuggestion
import app.wingtipmaps.android.api.NearestAirport
import app.wingtipmaps.android.design.Loading
import app.wingtipmaps.android.design.generated.WingtipSpace
import app.wingtipmaps.android.navigation.generated.Screen
import app.wingtipmaps.android.ui.DragOut
import app.wingtipmaps.android.ui.ProblemLine
import app.wingtipmaps.android.ui.WingtipIcons
import app.wingtipmaps.android.ui.dragOut
import app.wingtipmaps.android.ui.nearestRows

/** The kinds of result a filter chip narrows the list to, as Google
 *  Maps puts its filters over the results; none chosen shows them all. */
enum class ResultKind(val title: Int) {
    AIRPORTS(R.string.group_airports),
    WAYPOINTS(R.string.group_waypoints),
    AIRPLANES(R.string.group_airplanes),
}

/**
 * One row of Material's filter chips over the typed results, a chip a
 * kind: tapped, the list shows that kind alone (more than one may be on).
 * It only hides groups the search already found, so it asks nothing new.
 */
fun LazyListScope.kindFilters(chosen: Set<ResultKind>, onToggle: (ResultKind) -> Unit) {
    item(key = "kinds") {
        LazyRow(contentPadding = PaddingValues(horizontal = WingtipSpace.Lg), horizontalArrangement = Arrangement.spacedBy(WingtipSpace.Sm)) {
            items(ResultKind.entries, key = { it.name }) { kind ->
                FilterChip(selected = kind in chosen, onClick = { onToggle(kind) }, label = { Text(stringResource(kind.title)) })
            }
        }
    }
}

/**
 * What the one search lists, as Material's list items under a heading a
 * group, each row one tap and read by TalkBack as one thing, a glyph at
 * its start saying what it is: with a line typed, its results grouped
 * (Airports, Waypoints and Navaids, Airplanes, Do), narrowed to the kinds
 * `chosen` where any is; with nothing typed, Nearest, Favorites and
 * Recents.
 */
fun LazyListScope.searchResults(
    state: SearchModel.State,
    actions: List<DoAction>,
    routed: Boolean,
    hasFix: Boolean,
    chosen: Set<ResultKind>,
    onPick: (SearchPick) -> Unit,
    refusal: (ident: String, closed: String?) -> String? = { _, _ -> null },
) {
    fun shows(kind: ResultKind) = chosen.isEmpty() || kind in chosen
    if (state.loading && state.airports.isEmpty() && state.airplanes.isEmpty()) item(key = "loading") { Loading(Modifier.padding(WingtipSpace.Lg).size(WingtipSpace.Xl)) }
    state.problem?.let { item(key = "problem") { ProblemLine(it, Modifier.padding(horizontal = WingtipSpace.Lg)) } }
    if (shows(ResultKind.AIRPORTS)) {
        group("airports", R.string.group_airports, state.airports) { a ->
            // A closed field labelled first in the error ink (decision 0043),
            // then its use, then where it is.
            val use = FieldMarks.use(a.use)?.let { stringResource(it) }
            ResultRow(
                a.ident, a.name, listOfNotNull(use, where(a).ifEmpty { null }).joinToString(" · "), Icons.Filled.LocalAirport,
                alert = a.closed?.ifBlank { null }, refused = refusal(a.ident, a.closed), dragsOut = true,
            ) {
                onPick(SearchPick.Airport(a.ident, a.name, FieldMarks.closed(a.closed)))
            }
        }
    }
    if (shows(ResultKind.WAYPOINTS)) {
        group("waypoints", R.string.group_waypoints, state.waypoints) { w ->
            val doing = stringResource(if (routed) R.string.waypoint_add else R.string.waypoint_direct).takeIf { routed || hasFix }
            ResultRow(w.ident, w.name, listOfNotNull(w.region, doing).joinToString(" · "), Icons.Outlined.ChangeHistory, dragsOut = true) { onPick(SearchPick.Waypoint(w.ident)) }
        }
    }
    if (shows(ResultKind.AIRPLANES)) group("airplanes", R.string.group_airplanes, state.airplanes) { hit -> AirplaneRow(hit, onPick) }
    group("do", R.string.group_do, actions) { action -> DoRow(action) { onPick(SearchPick.Do(action)) } }
}

/** With nothing typed: the fields nearest, the pilot's favorite fields
 *  and own airplanes, and the fields and airplanes last picked. */
fun LazyListScope.nothingTyped(
    favorites: List<Remembered>,
    own: Collection<OwnRecord>,
    recents: List<Remembered>,
    nearest: List<NearestAirport>?,
    nearestProblem: String?,
    reach: Map<String, Result<Boolean>>,
    onPick: (SearchPick) -> Unit,
    refusal: (ident: String, closed: String?) -> String? = { _, _ -> null },
) {
    // Nearest first, as the web's Search page has it (the owner,
    // 2026-11-11), then the pilot's own.
    item(key = "nearest-title") { Heading(R.string.nearest) }
    nearestProblem?.let { item(key = "nearest-problem") { ProblemLine(it, Modifier.padding(horizontal = WingtipSpace.Lg)) } }
    if (nearest.isNullOrEmpty()) {
        // No position yet: the Nearest page, which asks for it, named for
        // what it does rather than the heading's word again.
        item(key = "nearest-open") { ResultRow(stringResource(R.string.find_nearest), null, null, Icons.Filled.NearMe) { onPick(SearchPick.Do(DoAction.Open(Screen.NEAREST))) } }
    } else {
        // The Nearest page's own rows (nearestRows), the three nearest.
        nearestRows(nearest, reach, refusal = { n -> refusal(n.ident, null) }) { n -> onPick(SearchPick.Airport(n.ident, n.name)) }
    }
    val starred = (favorites + own.mapNotNull { r -> r.tail?.let { Remembered(Remembered.Kind.AIRPLANE, it, r.type, r.type) } }).distinctBy { it.kind.name + it.ident.uppercase() }
    if (starred.isNotEmpty()) {
        item(key = "favorites-title") { Heading(R.string.favorites) }
        item(key = "favorites") {
            LazyRow(contentPadding = PaddingValues(horizontal = WingtipSpace.Lg), horizontalArrangement = Arrangement.spacedBy(WingtipSpace.Sm)) {
                items(starred, key = { it.kind.name + it.ident }) { f ->
                    // A closed field's label after its name, in the error ink
                    // (decision 0043); while a pick is asked, a field it cannot
                    // take greyed, its reason after its name (PickRefusal).
                    val error = MaterialTheme.colorScheme.error
                    val refused = if (f.kind == Remembered.Kind.AIRPORT) refusal(f.ident, f.closed) else null
                    val label = buildAnnotatedString {
                        append(listOf(f.ident, f.name).filter { it.isNotEmpty() }.joinToString(" "))
                        when {
                            refused != null -> append(" · $refused")
                            f.closed != null -> withStyle(SpanStyle(color = error)) { append(" · ${f.closed}") }
                        }
                    }
                    AssistChip(onClick = { onPick(pickOf(f)) }, enabled = refused == null, label = { Text(label) })
                }
            }
        }
    }
    group("recents", R.string.recents, recents) { r ->
        val refused = if (r.kind == Remembered.Kind.AIRPORT) refusal(r.ident, r.closed) else null
        ResultRow(r.ident, r.name, null, Icons.Filled.History, alert = r.closed, refused = refused) { onPick(pickOf(r)) }
    }
}

private fun pickOf(r: Remembered): SearchPick = when (r.kind) {
    Remembered.Kind.AIRPORT -> SearchPick.Airport(r.ident, r.name, r.closed)
    Remembered.Kind.AIRPLANE -> SearchPick.Airplane(tail = r.ident.takeIf { SearchGroups.looksLikeTail(it) }, type = r.type, name = r.ident)
}

private fun <T> LazyListScope.group(key: String, title: Int, rows: List<T>, row: @Composable (T) -> Unit) {
    if (rows.isEmpty()) return
    item(key = "$key-title") { Heading(title) }
    rows.forEachIndexed { i, r -> item(key = "$key-$i") { row(r) } }
}

@Composable
private fun Heading(title: Int) {
    Text(
        stringResource(title),
        style = MaterialTheme.typography.labelLarge,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.fillMaxWidth().padding(start = WingtipSpace.Lg, end = WingtipSpace.Lg, top = WingtipSpace.Md, bottom = WingtipSpace.Xs).semantics { heading() },
    )
}

/** A result: Material's list item, the whole row the tap -- its ident at
 *  titleMedium and its name after it at bodyMedium, a glyph at the start
 *  saying what it is, and what it is beside, under them. One a pick
 *  cannot take (`refused`) is greyed, disabled, its reason in its
 *  detail's place, which TalkBack reads with its name. A field's or a
 *  fix's row (`dragsOut`) drags out to another app as its identifier and
 *  its card's link (DragOut). */
@Composable
private fun ResultRow(
    ident: String,
    name: String?,
    supporting: String?,
    glyph: ImageVector?,
    tint: Boolean = false,
    alert: String? = null,
    refused: String? = null,
    dragsOut: Boolean = false,
    onClick: () -> Unit,
) {
    val error = MaterialTheme.colorScheme.error
    val under = buildAnnotatedString {
        if (refused != null) {
            append(refused)
            return@buildAnnotatedString
        }
        alert?.let { withStyle(SpanStyle(color = error)) { append(it) } }
        if (alert != null && !supporting.isNullOrEmpty()) append(" · ")
        supporting?.let { append(it) }
    }
    ListItem(
        onClick = onClick,
        enabled = refused == null,
        leadingContent = glyph?.let { { Icon(it, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant) } },
        supportingContent = under.takeIf { it.isNotEmpty() }?.let { { Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant) } },
        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
        modifier = if (dragsOut) Modifier.fillMaxWidth().dragOut { DragOut.place(ident) } else Modifier.fillMaxWidth(),
        content = {
            Text(
                buildAnnotatedString {
                    withStyle(MaterialTheme.typography.titleMedium.toSpanStyle()) { append(ident) }
                    if (!name.isNullOrEmpty()) withStyle(MaterialTheme.typography.bodyMedium.toSpanStyle()) { append("  " + name) }
                },
                color = if (tint) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
            )
        },
    )
}

@Composable
private fun AirplaneRow(hit: AirplaneHit, onPick: (SearchPick) -> Unit) {
    when (hit) {
        is AirplaneHit.Own -> {
            val name = hit.record.tail ?: hit.record.type.uppercase()
            ResultRow(name, null, listOf(hit.record.type.uppercase(), stringResource(R.string.airplane_yours)).filter { it.isNotEmpty() }.joinToString(" · "), WingtipIcons.airplane) {
                onPick(SearchPick.Airplane(hit.record.tail, hit.record.type.ifEmpty { null }, name))
            }
        }
        is AirplaneHit.Registered -> {
            val r = hit.registration
            val tail = "N" + r.nNumber.uppercase().removePrefix("N")
            val what = listOfNotNull(r.manufacturer, r.model).joinToString(" ")
            // The record's type at once, then whether it is in the air.
            val air = inAirStatus(hit.inAir).words()
            ResultRow(tail, null, listOf(what, stringResource(R.string.airplane_registry), air).filter { it.isNotEmpty() }.joinToString(" · "), WingtipIcons.airplane) {
                onPick(SearchPick.Airplane(tail, null, tail))
            }
        }
        is AirplaneHit.Heard -> {
            val plane = hit.plane
            val call = plane.callsign?.trim().orEmpty()
            val name = call.ifEmpty { plane.registration ?: plane.hex.uppercase() }
            val detail = listOfNotNull(plane.type, plane.registration?.takeIf { call.isNotEmpty() }).joinToString(" · ").ifEmpty { stringResource(R.string.search_heard_now) }
            ResultRow(name, null, detail, WingtipIcons.airplane) { onPick(SearchPick.Traffic(plane.hex, plane.registration)) }
        }
        is AirplaneHit.Type -> {
            val p = hit.profile
            ResultRow(p.name.uppercase(), null, "${p.type} · " + stringResource(R.string.airplane_stock_type), WingtipIcons.airplane) {
                onPick(SearchPick.Airplane(null, p.name, p.name.uppercase()))
            }
        }
    }
}

@Composable
private fun DoRow(action: DoAction, onClick: () -> Unit) {
    val words = when (action) {
        is DoAction.DirectTo -> stringResource(R.string.do_direct_to, action.ident)
        is DoAction.Open -> action.screen.title
        is DoAction.Ask -> stringResource(R.string.do_ask, action.question)
    }
    ResultRow(words, null, null, WingtipIcons.ai.takeIf { action is DoAction.Ask }, tint = true, onClick = onClick)
}

private fun where(a: AirportSuggestion): String = listOfNotNull(a.municipality, a.region).joinToString(", ")
