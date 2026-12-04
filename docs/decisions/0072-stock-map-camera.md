# 0072. The map's camera is MapLibre's own: still while the sheet moves, its room taken once it rests

- **Date:** 2026-12-03
- **Status:** Accepted (the owner: "OK" to replacing the home-made map and sheet camera glue with stock MapLibre behaviour, even though behaviour changes)
- **Supersedes:** the map slid with the sheet frame by frame (`useSheetSlide`), the camera's owner and its arbitration (`camera.ts`'s `Camera`, `cameraRules`, `cameraParts`, `pilotCamera`), and a pick or a fit aimed again as the sheet turned under it

## Why

Several pieces reacted to each other's timing -- the sheet's frame-by-frame slide, the room's ease, a fit aimed again within a second, a tap's card waiting for its card to come up, a follow's step queued for the next frame -- and raced under a busy CPU. They were the source of most of the flaky browser specs.

## Decision

Apple Maps' model, with MapLibre's own API only (`lib/map/gl/camera`, `components/map/useMapRoom`, `components/map/cardRoom`):

1. **The map stays still while the sheet is dragged or slides.** Once the sheet rests at a detent (Base UI's `data-swiping` and the popup's transition, `sheet/sheetMotion`), the room is set once: an `easeTo` of the padding, MapLibre keeping the centre in the room left, at the pilot's zoom; the padding set with the chart kept where it is for a card, and for a desktop's side panel.
2. **A tap that opens a card:** one `easeTo({center, padding})` if the card would hide the place once up; otherwise nothing.
3. **Fits:** `fitBounds` over the room the sheet is going to.
4. **Follows** (own ship, the dry run, an airplane tracked, a replay): a linear `easeTo` a fix, ended by the pilot's drag.

A newer move stops an older one, as MapLibre's do. One rule is kept so a GPS fix does not stop a move to a place half way: a pick or a fit lands before a follow's next step or the sheet's room moves the map. No arbitration table.
