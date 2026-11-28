package app.wingtipmaps.android.ui

import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Badge
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.core.net.toUri
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewModelScope
import app.wingtipmaps.android.AppClock
import app.wingtipmaps.android.R
import app.wingtipmaps.android.api.Planner
import app.wingtipmaps.android.api.generated.Tfr
import app.wingtipmaps.android.api.tfrs
import app.wingtipmaps.android.design.LoadingRow
import app.wingtipmaps.android.design.generated.WingtipColors
import app.wingtipmaps.android.design.generated.WingtipSpace
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import javax.inject.Inject

/** A TFR's card's state: the TFR from the planner's list (/api/tfrs), or
 *  that the list no longer has it (ended or cancelled), or did not come. */
@HiltViewModel
class TfrCardModel @Inject constructor() : ViewModel() {
    data class State(val notamId: String? = null, val tfr: Tfr? = null, val gone: Boolean = false, val failed: Boolean = false)

    private val _state = MutableStateFlow(State())
    val state: StateFlow<State> = _state.asStateFlow()

    fun open(notamId: String) {
        if (_state.value.notamId == notamId) return
        _state.value = State(notamId)
        viewModelScope.launch {
            _state.value = try {
                val tfr = Planner.tfrs().tfrs.firstOrNull { it.notamId == notamId }
                State(notamId, tfr, gone = tfr == null)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                State(notamId, failed = true)
            }
        }
    }
}

/**
 * A temporary flight restriction's card, from a tap on its area on the map
 * (ChartMap's pick), as the web's TfrCard: under its name, its NOTAM
 * number ("6/4116", the sheet's title; rules.md 13), its kind ("TFR ·
 * Security") with Active or Later as a badge, its
 * altitudes and where (tfr_read), when it is in force with its zone and
 * year, its purpose or the rule it is under as the regulation, and its
 * NOTAM on tfr.faa.gov. One the list no longer has says so, its NOTAM's
 * page still a tap away; a list that did not come says that, where it was
 * asked (errors in place). The words are TfrWords'.
 */
@Composable
fun TfrCard(notamId: String, model: TfrCardModel = hiltViewModel()) {
    val state by model.state.collectAsStateWithLifecycle()
    LaunchedEffect(notamId) { model.open(notamId) }
    val tfr = state.tfr
    when {
        tfr != null -> TfrLines(tfr)
        state.failed -> Text(stringResource(R.string.wording_tfrs_not_loaded), color = LocalInk.current.cautionInk)
        state.gone -> Text(stringResource(R.string.tfr_gone), color = MaterialTheme.colorScheme.onSurfaceVariant)
        else -> LoadingRow()
    }
    val context = LocalContext.current
    TextButton(onClick = { context.startActivity(Intent(Intent.ACTION_VIEW, TfrWords.page(notamId).toUri())) }) {
        Text(stringResource(R.string.tfr_notam_page))
    }
}

@Composable
private fun TfrLines(tfr: Tfr) {
    // Looked at again each minute, so Later turns Active as it starts.
    val now by produceState(AppClock.nowMs()) {
        while (true) {
            delay(MINUTE_MS)
            value = AppClock.nowMs()
        }
    }
    val active = TfrWords.active(tfr, now)
    val read = TfrWords.read(tfr)
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(WingtipSpace.Sm)) {
        Text(TfrWords.kind(tfr), style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Badge(
            containerColor = if (active) WingtipColors.Badge.StatusActive else WingtipColors.Badge.StatusLater,
            contentColor = Color.White,
            modifier = Modifier.testTag(if (active) "status-active" else "status-later"),
        ) { Text(stringResource(if (active) R.string.notam_active else R.string.later)) }
    }
    read?.where?.let { Text(it) }
    TfrWords.times(tfr, java.time.Instant.ofEpochMilli(now))?.let { Text(it, Modifier.testTag("tfr-times")) }
    TfrWords.purpose(tfr, read)?.let { Text(it, Modifier.testTag("tfr-purpose")) }
}

/** Its link in Android's sharesheet, at the card bar's end. */
@Composable
fun TfrShare(notamId: String) {
    val context = LocalContext.current
    val title = stringResource(R.string.tfr_title, notamId)
    IconButton(onClick = {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_SUBJECT, title).putExtra(Intent.EXTRA_TEXT, TfrWords.link(notamId))
        context.startActivity(Intent.createChooser(send, null))
    }) { Icon(WingtipIcons.share, contentDescription = stringResource(R.string.share)) }
}

private const val MINUTE_MS = 60_000L
