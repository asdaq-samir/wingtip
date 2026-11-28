package app.wingtipmaps.android.ui.card

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Badge
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import app.wingtipmaps.android.R
import app.wingtipmaps.android.design.generated.WingtipColors
import app.wingtipmaps.android.design.generated.WingtipSpace

/**
 * The statuses a pilot scans for, each a fill from design/tokens.json
 * (color.badge.status-*, the "In the air" teal color.badge.air) under
 * white words, as the web's components/StatusBadge (the owner,
 * 2026-11-14: "Use badges where we can for example tfr active etc.";
 * docs/design/rules.md, 9). Those the Android cards wear so far.
 */
enum class Status(val fill: Color, val word: Int, val tag: String) {
    Active(WingtipColors.Badge.StatusActive, R.string.notam_active, "status-active"),
    Later(WingtipColors.Badge.StatusLater, R.string.later, "status-later"),
    InAir(WingtipColors.Badge.Air, R.string.status_in_the_air, "status-inAir"),
    Restricted(WingtipColors.Badge.StatusRestricted, R.string.status_restricted, "status-restricted"),
}

/** The app's one status badge: Material 3's own Badge filled in the
 *  status's colour, its word the badge's own text so TalkBack reads it. */
@Composable
fun StatusBadge(status: Status, modifier: Modifier = Modifier) {
    Badge(containerColor = status.fill, contentColor = Color.White, modifier = modifier.testTag(status.tag)) {
        Text(stringResource(status.word), style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.SemiBold)
    }
}

/** A line led by a status badge where there is one, then its words (the
 *  web's StatusLine); with none, the words alone. */
@Composable
fun BadgedLine(status: Status?, words: String, modifier: Modifier = Modifier, color: Color = Color.Unspecified) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(WingtipSpace.Sm), verticalAlignment = Alignment.CenterVertically) {
        status?.let { StatusBadge(it) }
        if (words.isNotEmpty()) Text(words, style = MaterialTheme.typography.bodyMedium, color = color)
    }
}
