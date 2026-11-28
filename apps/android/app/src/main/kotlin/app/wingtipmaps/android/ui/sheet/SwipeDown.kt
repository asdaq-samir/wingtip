package app.wingtipmaps.android.ui.sheet

/**
 * What a swipe down past the sheet's lowest size does, by what is on top
 * (docs/design/rules.md, the card rule's 10; the owner, 2026-11-14:
 * "Settings cards should only close from a swipe down when in medium
 * detents", and 2026-11-26: "The main sheet with search and FPL are the
 * ones that should stay to a pill"):
 *
 * - [Close]: a card at half closes, as its ✕ does, every card alike,
 *   Emergency too;
 * - [Lower]: a card all the way up comes to half and stays open, however
 *   far or fast the drag went, as the web's Drawer moves one snap point;
 * - [Hold]: the main sheet, the search and the plan, never hides and
 *   springs back to its peek.
 */
enum class SwipeDown {
    Close,
    Lower,
    Hold,
    ;

    companion object {
        /**
         * @param covers whether a card is up (not the search or the plan).
         * @param fromFull whether the sheet was all the way up.
         */
        fun of(covers: Boolean, fromFull: Boolean): SwipeDown = when {
            !covers -> Hold
            fromFull -> Lower
            else -> Close
        }
    }
}
