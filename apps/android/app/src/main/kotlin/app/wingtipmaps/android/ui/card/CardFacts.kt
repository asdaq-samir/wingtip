package app.wingtipmaps.android.ui.card

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import app.wingtipmaps.android.design.generated.WingtipSpace

/**
 * One fact of a card's strip: its name small and grey over its value, as
 * Apple Maps' place card has Hours and Distance (the web's CardFact), and
 * a `note` smaller and grey under the value where it has one. `content`
 * draws the value where it is more than words (a flight category's
 * badge); `value` is then what TalkBack reads. `shrink` marks the one
 * fact that gives way in a row that never wraps: only the room the others
 * leave, its value on two lines at the most.
 */
class CardFact(
    val name: String,
    val value: String,
    val note: String? = null,
    val shrink: Boolean = false,
    val content: (@Composable () -> Unit)? = null,
)

/**
 * A card's facts in one row under its actions, spread across the card's
 * width with no sideways scroll (the web's CardFacts `fit` and `oneRow`:
 * the owner, 2026-11-14 and 2026-11-27, "keep the strip non-scrollable
 * like airport card"): the airport card's five and the airplane cards'.
 */
@Composable
fun CardFacts(facts: List<CardFact>, modifier: Modifier = Modifier, tag: String = "card-facts") {
    if (facts.isEmpty()) return
    Row(
        modifier.fillMaxWidth().testTag(tag).padding(horizontal = WingtipSpace.Lg, vertical = WingtipSpace.Sm),
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        facts.forEach { f -> Fact(f) }
    }
}

@Composable
private fun RowScope.Fact(f: CardFact) {
    val width = if (f.shrink) Modifier.weight(1f, fill = false).padding(end = WingtipSpace.Sm) else Modifier
    Column(width.clearAndSetSemantics { contentDescription = listOfNotNull(f.name, f.value, f.note).joinToString(", ") }) {
        Text(f.name, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
        val content = f.content
        if (content != null) {
            content()
        } else {
            Text(
                f.value,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.SemiBold,
                maxLines = if (f.shrink) 2 else 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        f.note?.let { Text(it, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1) }
    }
}
