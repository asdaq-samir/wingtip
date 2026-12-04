# The web app's look and feel: every screen, the web's way

**The iPad is the primary device.** The owner, 2026-11-21: "Primary app
users are on iPad, so make sure we pay special attention to iPad layout
etc." (decision 0058). Every screen here is judged in iPad Safari first,
in portrait, landscape and split views (Slide Over's 320 points up to the
13-inch iPad's 1376), with touch, the pointer and a hardware keyboard,
then on the phone and the desktop ("Layout: two rooms, one content" says
which layout each width gets); the `ipad-iphone-review` skill measures it.

The owner, 2026-11-09: "Can you do research on everything and let's make it
consistent look and feel to its platform." On the web the platform is the
modern web app: a phone's browser, the same page installed to the Home
Screen as a web app, and a desktop's browser or installed window. This
reference says, screen by screen, how a leading web app presents that kind
of screen today, and how Wingtip's should be built from the stock parts it
already ships. iOS and Android have their own references; the content, the
words and their order are the same on all three, and only the presentation
is each platform's (decision 0031, `docs/decisions/0031-platform-looks.md`).

Every claim about a standard, a library or another app links to the page it
was read from on 2026-11-09. Where a page could not be read, or a detail
could not be confirmed from the app's own site, this document says so
rather than describing the app from memory (see "Not verified" at the end).

The card rule, the scrolling rule and their tests, the one search and the
airport weather marks hold on all three apps: [rules.md](rules.md).

## What does not change

These hold on every screen below and win over any reference app.

- **The engine decides every figure.** A screen shows what the engine
  returns (`callEngine`, CLAUDE.md "Architecture"); no component, hook or
  table cell works out a course, a time, a fuel figure or a verdict.
- **No assumed airplane** (decision 0011). With no airplane picked, a
  screen shows what it can without one (To and Dist, magnetic course) and
  never fills one in: FPL's strip keeps its four columns, the time and
  the fuel a dash in the tint that asks for one (`TripFigures`; the UI
  audit's C2, 2026-11-17).
- **Warn, never limit.** A pilot can always plan and fly what they choose;
  the screen shows the warning beside it, and nothing is greyed out for
  being outside a limit.
- **44-point hit areas, controls that do not grow** (decision 0030). The
  area is a pseudo-element, the `hit-*` utility (`hit-y-3`, `hit-x-2
  hit-y-3`, `hit-3`; index.css), rows sit at
  `gap-2`. This is above WCAG 2.2's AA minimum of 24 by 24 CSS pixels and
  meets its AAA 44 by 44 ([WCAG 2.5.8][wcag-258], [2.5.5][wcag-255]);
  Vercel's interface guidelines ask the same, 24 px at least and 44 px on
  mobile ([Vercel guidelines][vercel-guidelines]).
- **Brand tokens from `design/tokens.json` only**: the tint for what is
  tapped, the chart's own colours on the map, `lib/text` for type sizes
  and their tracking: each role's `web.tracking` (em) in
  design/tokens.json, tighter as the type grows (hero -0.02, card -0.015,
  heading and figure -0.01) and a little looser under 14 (note 0.005,
  badge and caption 0.01), as Apple's tracking tables run; no
  `tracking-tight` of a component's own (the Apple design review of
  2026-11-23, M4). Native keeps the stock tracking.
  The looks are Wingtip (the default), Glass Cockpit, Chart ink and
  Native. Native is the components as they come out of the box (the
  owner, 2026-11-10): shadcn's stock theme for base-vega on neutral, its
  own Inter and radius, Tailwind's stock shadows and type steps, the stock
  hover, press and focus states, no frost, no press give, no touch sizes
  of ours (the `pointer-coarse` variant is off there) and no page slide.
  The 44-point hit areas stay, as pseudo-elements that change nothing
  seen. The chart, the course, airspace, flight categories and the
  caution, go and destructive states keep Wingtip's colours in every look.
  Where a stock default is under WCAG's line it is reported, not
  recoloured (`looksContrast.test.ts`'s `STOCK_SHORTFALLS`).
- **The first load stays under 1.10 MB** (CI's `first-load.mjs --budget
  1100000`). Every screen below except the map, its sheet and the search
  field loads on its own chunk when first opened. A new library for a
  screen is weighed against that budget before it is added
  (`docs` memory: web bundle budget; the measure-speed skill). It was
  0.97 MB on 2026-11-17: what the first screen does not draw (Recents in
  full, FPL's strip under an empty route, Ready to Fly's prompt, the
  figures offer, the developer's route form) is on chunks asked for
  after it (`lib/fromChunk`). It had grown to 1.09 MB a day later, and
  is 0.96 MB (959,581 bytes) on 2026-11-18: an abbreviation's popover
  (Explain) is on the popups' chunk with Base UI's anchoring, a keep for
  the air on its own, and React Aria is off it whole -- a ✕ outside its
  SearchField is `ui/field-clear`'s Base UI `FieldClearButton`, never
  `SearchFieldClear`, which brought 169 KB of it in through one row.
- **A route opened loads only what it draws.** The route's panel chunk
  (`features/fpl/routePanel`: the nav log, the route's list and timeline,
  the Brief's findings that Save and the tabs' marks read) no longer
  carries the cards a route draws only at a tap: an airport's and an
  airspace's (`placePanel`), a flight's, its past flight, the Stops and
  the flying parts (`cardsPanel`), each group a chunk of its own through
  `routePanelParts`' `panelChunk`, and the Brief's airport sections
  (`brief/AirportSectionsPart`), which drew an airport card's rows and so
  brought the whole card's chunk with every route. They are fetched six
  seconds after the route opened has drawn (`usePrefetchWhenIdle`'s
  `prefetchTapCards`, `lib/routeDrawn`), and the airport sections as the Brief's card comes
  up, so a tap still opens its card at once (the speed audit of
  2026-11-21: the route panel was 507 KB, every card in it). A card
  tapped before its chunk is in waits inside its own card (`CardLayer`'s
  Suspense), never under the page's: Find Nearby's Stops opened in the
  first six seconds hid the whole page and looped until React gave up.
- **What a route link loads has its own budget**, the first load's
  counting only its static graph (0.97 of 4.2 MB): `e2e/route-load.spec.ts`
  opens /app/plan?dep=KPWK&dest=KDLH on a cold page at a phone's size with
  the CPU four times slower and sums every script fetched, by its decoded
  size, until the ETE has a digit, against 3,605,492 bytes (176 files),
  the open's own reading once what is fetched ahead for a later tap waits
  for the route to draw (`lib/routeDrawn`: the pilot console, the cards
  drawn at a tap, the search's page, the airplanes' tiles and the boxes'
  chunk, each its moment after the route's figures are in rather than
  after the page's mount, which a slow route outran; 4,234,091 bytes were
  read on CI before). The figure it reads goes in the test's annotations;
  it is lowered to a new measurement, never raised.
- **A return visit fetches nothing but the worker's own check.** The
  service worker precaches the app shell, every first-load chunk and the
  engine's `.wasm` (`globPatterns`), so a second load is served from it
  (measured 2026-11-17: 185 responses from the worker, none from the
  network, 46 KB for `sw.js` and its Workbox runtime).
- **The map stays still while the sheet moves, and takes its room once
  it rests** (the owner, 2026-12-03: stock MapLibre over the home-made
  camera glue, whose parts raced each other under a busy CPU and were
  the source of most flaky browser specs). `components/map/useMapRoom`
  waits for Base UI's own signals (`sheet/sheetMotion`: `data-swiping`
  and the popup's transform transition) and then makes one move: an
  `easeTo` of MapLibre's padding on the sheet's curve and time, the
  centre kept in the middle of the room left, at the pilot's zoom; for a
  card come or gone, and for a desktop's side panel unless own ship is followed
  (as Maps on a Mac leaves its map as the sidebar comes and goes), the
  padding set with the chart kept where it is. The camera
  (`lib/map/gl/camera`) is MapLibre's own calls -- a pick's `easeTo` (a
  `flyTo` off the screen), a fit's `fitBounds` over the room the sheet is
  going to, a follow's linear `easeTo` a fix -- a newer move stopping an
  older one, with two rules kept: the pilot's drag ends a follow, and a
  pick or a fit lands before a follow's next step or the sheet's room
  moves the map. A mark tapped is brought over its card as the card opens
  only if the card would hide it (`components/map/cardRoom`).
- **An airport's card centres its field as it opens** (the owner,
  2026-11-17: "It should be instant"): picked in a list, a route's row or
  the search, the map makes one move, centre and padding together, to the
  middle of the room above half (the detent a card opens at), in the
  commit that opens the card, on the sheet's curve and time (GlMapShell's
  place); tapped on the chart, only if its card would hide it. The field is placed from the airport
  index the browser keeps where its card's answer is not in yet
  (`useMapPins`), and the sheet's insets are told in a layout effect so
  the room is known first.
- **A drag up below full moves the sheet**, wherever it starts: on a
  button, a chip or a sideways row as on the body; a tap stays a tap. It
  is Base UI's Drawer's own arbitration; in the sheet a sideways row
  never scrolls up and down (index.css), so the Drawer does not hand it
  the drag (docs/design/rules.md §2).
- **The engine never holds the page** (2026-11-10). The search, the
  sheet and the map's chart draw at once while the engine's `.wasm`
  comes (`main.tsx` preloads it). Each part that asks the engine while it
  draws waits in its place: a card or a list opened from the address shows
  "Working out…" (`lib/engine/engineGate` `WorkingOut`), and the map's
  marks, buttons and banners, Ready to Fly and the airplane, emergency and
  shared-flight sheets come once it is there. A route named in the address
  is read by the engine, so that page waits on the boot map (the chart
  alone, `GlBootMap`); a fresh open has none (`features/shell/freshLoad`).
  `features/shell/firstDraw.test.tsx` draws the page without the engine
  and fails when a part drawn at once starts asking it.
- **Panels and controls stay where they are** unless the owner says so in
  the issue (decision 0013). Where this reference differs from today's
  placement it is a proposal for the owner, not an instruction.
- **Close goes back one level**; there are no Back buttons (decision 0015).
- **One home per control**: You, Settings and the Map card
  ([rules.md](rules.md) §8; the owner, 2026-11-13), Settings one page
  and the one thing so named (decision 0014's no-second-home, kept).
- **Discrete settings are menus or segmented controls**, not sliders
  (decision 0017); a continuous one is the stock `Slider` (the Map card's
  Dimmer and Contrast).
- **Errors show where they happen** (`lib/problems`), never in a toast.
  Over the map every line -- what is ahead, the copilot's message, an
  airplane's alert, what the app could not do, the field weather's age,
  the sunlight scheme, the ATC copilot's listening line -- is one banner
  (`components/MapBanner`: its glyph, its line, more under a tap, its
  buttons; the map buttons' glass), stacked in the one column
  (`MapBanners`) eight apart; the radio's and ATC's call cards and the
  weather loop's bar stand on the same glass (`components/bannerGlass`), 2026-11-17.
  A confirmation with Undo is a Base UI Toast with its action (`lib/toast`
  `toast.undo`), the web's stock pattern, and a control's own
  confirmation ("Copied") an anchored Base UI Toast by that control
  (`lib/doneNote`), at the owner's word (2026-11-10).
- **The browser's defaults stay** (the overrides audit, approved
  2026-11-11): text is selectable, so a METAR, a NOTAM or a frequency is
  copied with a long press, and only buttons, tabs and the map take no
  selection (`index.css`).
- **Words:** "airplane" (decision 0020), Title Case labels (0021; the
  map's words are sentence case with their codes in capitals, rules.md
  §13), no explanatory footnotes (0019), FAA text in sentence case with
  its codes kept, raw reports as sent. Section titles, row and figure
  names, buttons, menu items and toast titles are in Title Case; messages
  and errors are sentences that end with a full stop and say "could
  not". A word all three apps say is design/wording.json's, imported as
  `WORDING` (`lib/wording/generated/wording`, rules.md §15), and a
  screen's name is `SCREENS`' title: the planning aid in About and the
  kneeboard's foot, the figure names (`lib/explain`, `lib/airplane/figureWords`,
  `navlog/workings`) and the common buttons (Try Again, Sign In, Show on
  Map, Add Stop) are never typed again by hand.

## The web platform, today

### Layout: two rooms, one content

- **Desktop** is a window at least 1024 px wide with a fine pointer
  (`hooks/use-desktop.ts`: `(min-width: 1024px) and (pointer: fine)`). The
  panel is a side panel the window's height, beside the map. It is in (its pill) or out:
  half and full are the same box there, so a click on its grabber puts it
  in or out (`sheet/grabberSizes`' `SIDE_SIZES`), where cycling the phone's
  three sizes asked for full from half and nothing moved (the owner's Mac,
  2026-11-18). The arrow keys still step all three, full being what a
  link names (`?view=full`).
- **iPad and the regular width** (the owner, 2026-11-21: "Primary app
  users are on iPad", then "Yes do it all for iPad"): from iPadOS's
  regular width, 660 (design/tokens.json `size.regular`, Tailwind's `md`,
  `useIsMobile`), the side panel, whatever the pointer: an iPad mini
  upright (744), a 13-inch iPad's half of the screen (about 680), 2/3,
  full screen either way and a Stage Manager window that wide. Below it
  (Slide Over, a 1/3, an 11-inch iPad's 1/2, about 320 to 600) the
  phone's sheet. The panel is the token's 384 narrowed to leave the map
  22 rem in a narrow window, 448 from 1024; the map's room is measured
  off the panel as drawn (`useSheetCover`'s width), where it was the
  token's by the pointer and a 13-inch iPad's map was fitted 64 px under
  the panel. From 1180 on a touch screen (`size.inspector`,
  `useInspector`: an 11-inch iPad on its side and up) a card opens in an
  inspector column at the map's right (`data-slot="map-inspector"`), the
  plan staying in the side panel, as the iPad app's SplitLayout holds a
  card in `.inspector`; the map's room, its buttons, the banners and the
  chart's credit end at it (`--map-inset-right`), and a place picked is
  centred beside the column as its card opens (`roomAsCardOpens`), not in
  the whole width while the card before it goes. The side panel keeps its
  page under a card in the inspector: a result picked, the search's words
  and results stay under its field, as Apple Maps' sidebar keeps its list
  (PlanSidebar's `covered`; the HIG audit of 2026-11-23, M4). On the side
  panel the floating bars (FPL's actions, a card's tabs) rest over the
  grabber's 16-point box at its foot, never on it (SheetFoot's
  `SIDE_FLOAT_ROOM`, CardTabBar's `GRABBER_ROOM`; M3). A desktop's cards keep
  covering the side panel. From the regular width up, an approach plate's
  card holds the plate itself (`PlateBeside`, usePlateCard's `beside`)
  with own ship on its plan view by its georeference: the map and the
  plate side by side, in the inspector where there is one, else over the
  side panel with the map beside it. A phone's card keeps View Full
  Screen (`e2e/plates-map.spec.ts`, at 1194 by 834). On a kneeboard (index.css `kneeboard`: a
  touch screen at the regular width both ways) the figures at the
  panel's foot are the flying size, 26 on 31 with 15-point names. The
  keyboard's shortcuts are on wherever there is a keyboard (an iPad's
  Magic Keyboard too); their keys are shown on a desktop only. A PDF
  dragged in from Files drops on Your Documents (`FileDrop`, React
  Aria's DropZone). `e2e/ipad-layout.spec.ts` on the `webkit-ipad`
  project measures every size.
- **Phone** (and touch tablets in a compact window) is the map with one sheet over it, at three
  detents (pill, half, full), as decision 0018 sets. They are the stock
  Drawer's own snap points, fixed values in its own units, the same for
  the sheet and every card (`components/sheet/insets` `snapsOf`; the owner,
  2026-11-11, the detents felt buggy as px worked out from the window's
  height, which Safari's toolbar changes): the pill `"4.25rem"` (the one
  search's band with the grabber over it; a top sheet's `"5.25rem"`, the
  band and the grabber's row under it), half `"23rem"`, all the way up `1`.
  Nothing is computed from the window, the visual viewport, the safe areas
  or the content: the Drawer measures its viewport, which a bottom sheet's
  ends over the home indicator (its ground carried on under it), and the
  popup, kept clear of the status bar in CSS. `snapPoint` is set from the
  same constants by size and a drag maps back by identity. The pill is one
  row: on FPL the route's figures (and while flying), FPL's bar and the
  route's row under it from half up (`sheet/FootBar`, the fixed bar beside the popup, at least 3.25 rem under the grabber's room);
  on Search the search; the map's room is read from the Drawer's own
  `--drawer-snap-point-offset` (`useSheetCover`). The sheet is solid at
  every size (`GLASS_SHEET`, the look's `--sheet`), the desktop's side
  panel too (it was translucent until the 14 Nov audit's WEB-6), not glass; only the
  map's floating buttons are frosted (owner decision 2026-11-10
  (decisions page), the sheet audit's F-L1).
- Inside the panel, lay content out by the panel's width, not the
  window's: size container queries are Baseline widely available since
  February 2023 ([MDN @container][mdn-container]). The same card then reads
  right in the phone's sheet, the desktop's side panel and a popover.
- The hover and pointer media features report only the primary input;
  `any-hover` and `any-pointer` see every input, so a touch screen with a
  mouse can match both coarse and fine. web.dev's advice: do not shrink
  targets for fine pointers, pair `:hover` with `:focus`, and "Don't use
  hover to hide important information" ([web.dev interaction][webdev-interaction]).

### A URL for every card

Vercel's guidelines put filters, tabs, pagination and open panels in the
URL so sharing, refresh and Back/Forward work, and bring scroll position
back on Back/Forward ([Vercel guidelines][vercel-guidelines]). Google Maps
has one link format for a place and for directions on every platform
(`/maps/search/?api=1&query=…`, `/maps/dir/?api=1&origin=…&destination=…`)
([Google Maps URLs][gmaps-urls]). Wingtip already has one link per screen
(`design/screens.json`, `?open=<id>`, with `place`, `dep`, `dest`, `stops`,
`flight` beside it; `docs/navigation.md`). Keep every card and screen
reachable that way, and make the browser's Back go back one level, as the
close does. The map's cards are in the address too: `place`, `navaid`,
`tfr`, `at` (a point held) and, since the selection audit (2026-11-18),
`mark` for a fix, a VFR waypoint or an airspace volume
(`fix:BXCMB@42.1234,-88.2345`, `vfr:`, `airspace:<number>@lat,lon`;
`lib/address`'s `markLink`), each card's Share sending its link. One thing
is picked on the map at a time, in one yellow (rules.md, 14;
`lib/map/mapPick`).

### Keyboard

- Each composite widget follows the ARIA Authoring Practices Guide's
  pattern (named in each screen below). Focus is always visible and
  distinct from selection; it never drops to `body`
  ([APG keyboard interface][apg-keyboard]).
  Whatever puts the app's outline away (`outline-none`) draws its own
  ring or has one drawn round it (the audit of 2026-11-17, every one of
  them checked with Full Keyboard Access in mind): a stock control's
  `focus-visible:ring`, React Aria's `data-focus-visible` ring on a list's
  row and a grip, a field's ring on the group round it (the stock
  InputGroup's on the N-number, the altitude and the route box; a fine
  ring in the tint on the search fields, as Apple's field has), a banner's
  title's ring (its underline was too faint on the glass, 2026-11-21). Left without one only what the keyboard never lands on: the
  sheets' and the dialogs' own boxes and a card's name (focused by the app
  so a screen reader starts there), a list held by its field's virtual
  focus (its row lit instead), and the weather loop's hour labels (out of
  the tab order, the slider beside them the keyboard's).
- Shortcuts are a second way in, never the only one: "Do not use keyboard
  shortcuts as a substitute for access via navigation." Avoid the OS's,
  assistive technology's and the browser's own keys (address bar, reload,
  find) unless the app's use is frequent and the browser's rare
  ([APG keyboard interface][apg-keyboard]).
- **No single-key shortcuts.** Wingtip's letters (`hooks/use-shortcuts.ts`:
  `/` the search, `B` the Brief, `N` Nearest, `D` Direct To; a card's `F`
  and `S`, `useCardKeys`) fire only with Alt held, Option on a Mac, read
  from the physical key (`event.code`, `lib/shortcutKeys`), never a bare
  letter (the owner, 2026-11-11: "I like the stock behavior"), so
  VoiceOver's quick nav, the browser's find-as-you-type and a speech
  user's words keep their keys; with a modifier always held WCAG 2.1.4
  (Level A, [WCAG 2.1.4][wcag-214]) asks for no switch, and Settings has
  none. Their hints and `aria-keyshortcuts` say "Alt+F".
- Show shortcuts where the action is, as Raycast's Action Panel shows each
  action's shortcut at its right so people learn them
  ([Raycast Action Panel][raycast-actions]); shadcn ships a `Kbd` for it
  ([shadcn components][shadcn-components]). Show them only on desktop.
- Figma's shortcut panel opens along the bottom and work goes on while it
  is open ([Figma shortcuts][figma-shortcuts]); Google Maps lists its
  shortcuts with Ctrl+/ ([Google Maps accessibility][gmaps-a11y]). Wingtip's
  list belongs in the search (type "shortcuts") and the Guide, not a new
  button.
- Content opened by hover or focus must be dismissible without moving the
  pointer, hoverable, and persistent (WCAG 1.4.13, [WCAG 2.2][wcag22]).

### Hover (desktop only)

- Base UI's Tooltip is disabled on touch devices and opens after 600 ms;
  its Provider round the app (main.tsx) opens the next one at once while
  one is up, with no entrance (`data-instant:animate-none`), so a pointer
  sweeping the map's buttons reads each label as it passes;
  its docs point to a Popover with `openOnHover` for touch
  ([Base UI Tooltip][bui-tooltip]). Use a tooltip only to name an icon
  button; Vercel prefers inline help to tooltips
  ([Vercel guidelines][vercel-guidelines]), and the APG's tooltip pattern
  still has no task-force consensus ([APG tooltip][apg-tooltip]).
- A hover preview of a place or an airplane is Base UI's Preview Card
  (600 ms in, 300 ms out). Its popup is not reachable by keyboard, touch or
  screen reader ([Base UI Preview Card][bui-preview]), so it may only
  repeat what the card itself shows.
- The native `interestfor` hover invoker is Chrome and Edge 142 only
  ([web.dev October 2025][webdev-2025-10]); do not build on it yet.

### Motion

- Sheets and side panels: the stock Drawer's own slide, 0.45 s on
  `cubic-bezier(0.32, 0.72, 0, 1)`, transform only: the Drawer's
  behaviour as it comes, nothing set over it (decision 0018; the owner,
  2026-11-10 and 2026-11-11, "Just let the drawer do what it does"), with
  one of its own options on: `snapToSequentialPoints`, so a swipe moves
  one size however fast (the owner, 2026-11-11).
- What the sheet shows follows its snap point the moment it is set: the
  grabber, the radio's and the map's buttons on its top, the body's layout
  for the size, the pill's row, the figures' compact form, the map's room
  (MapPanel). Nothing is held until the slide ends, nothing laid out ahead
  in a transition, nothing raises the sheet on a focus; the keyboard's
  inset and a focused field's scroll are `VirtualKeyboardProvider`'s.
  The one thing handed over at a slide's end is the map's buttons between
  the sheet and a card: they move onto a card once its drawer says it has
  come up (`onOpenChangeComplete`, `sheetTopSlot`'s `useRidingCard`) and
  back as it starts to close, so they never ride a card off the screen.
  MapLibre's corner controls move on the Drawer's time and curve too
  (`motion.drawer` and `motion.drawer-ease` in design/tokens.json, which
  every web class that runs the Drawer's figures reads).
- Cards over the sheet are the Drawer's own nested drawers (the owner,
  2026-11-11; `components/sheet/CardStack`), every card but the welcome
  (the owner, 2026-11-13: "For webapp, why don't we make everything a
  nested drawer except the welcome one?"): `SheetCard` for a thing's
  card, the Map card, an airplane's profile and Emergency; `CardLayer`
  for the route's Brief, Nav Log, Profile and Stops and for You
  (`features/shell/ConsoleLayer`, its one head row Settings' gear and
  the ✕, Settings and its pages inside it). Each with its own snap point
  among the sheet's three sizes, its grabber and its swipe, the sheet's
  swipe the card's while one is up, and its own Escape closing it. Each
  card sizes its own drawer (the owner, 2026-11-11): its snap point is its
  entry's `at` in `lib/sheetCards`, set as it opens -- half, every card,
  whatever it covers (`cardOpening`; the owner, 2026-11-11: "I thought
  stock was to open each card medium by default"), Emergency alone all the
  way up (`SheetCard`'s `fullScreen`) -- then where the pilot drags it or
  the card asks through
  `useCardSize()` (the stock controlled `snapPoint` and its change, from
  the card's context or by the `cardId` its own component gives it). The
  page's `setPanel` sizes the main sheet alone, its `data-panel` the
  sheet's own under a card too, each card's `data-panel` on its own
  drawer; what is in sight (the top card's, else the sheet's) is read for
  `<body>`'s `data-map-panel` and the map's room. No field's focus or
  typing sizes either. The page sizes the main sheet only by Apple Maps'
  one rule (the owner, 2026-11-11: "I like the stock behavior"):
  something new opened at the pill rises it to half (`riseToSee` in
  `features/plan/panelNow`); otherwise it keeps the size the pilot
  left it at, never lowered and never taken all the way up, a page put
  away leaving it where it is (`e2e/sheet-size.spec.ts`). They are put inside the sheet's popup
  (`Drawer.Portal`'s `container`, each in a keyed place of its own in the
  stack's order, so React puts a raised card last), outside its corners'
  clip, placed from the sheet's snap offset to their own. A card comes up
  where the sheet's top is and eases to its own size, as Apple Maps' place
  card takes over its sheet, and goes back there, faded, under Base UI's
  own `[data-starting-style]` and `[data-ending-style]` (`cardMotion`'s
  `RISE`: no move at all is the sheet's top, the card being drawn in the
  sheet's popup, so nothing is read off the page); swiped away
  (`[data-swiped]`) it carries on down off the screen; its content is the caller's, drawn into the
  drawer by a React portal (`useCardFrame`), so a card whose caller goes
  with its close (an airport's ✕, a card swiped away) is gone at once
  (`GONE`), the sheet or card under it fading back in, where it once left
  a cloned copy of its face to slide down. The kept cards (`CardLayer`'s
  `open`) go down with their face on them and are then kept in React's
  `<Activity mode="hidden">`. From `md` up a card fades in with a
  short move, from the right edge in the inspector's column and up over
  the side panel, the column's ground fading with it; the side panel is
  put in and out with a cut, as a panel beside the map, where a hand-made
  clip glide once ran. Nothing inside a sliding popup is moved against its
  slide: what stays still at the screen's foot -- FPL's foot bar, the
  figures in flight and in a dry run, a card's tab bar -- stands beside the
  popup in the Drawer's viewport (`sheet/FootBar`, `SheetFoot`'s
  BesideSheet, `sheet/CardFoot`), so a drag restyles nothing in the sheet
  and nothing there can drift from it (the sheet-motion audit of
  2026-11-23; wave 2 of the speed work, 2026-11-27). The map's
  buttons move onto a card's top in the commit it opens in, where the
  sheet's top was (`useRidingCard`), and back onto the sheet's the moment
  it goes. A card's drawer
  opens the render after its size is set: Base UI writes the snap offset
  as 0 until it has measured, so a card mounted open slid from full to
  half. What the sheet
  holds fades under a card as Base UI's nested drawers demo has it:
  opacity 0 under `[data-nested-drawer-open]`, back under
  `[data-nested-drawer-swiping]`, hidden once faded; its ground, edge and
  shadow the same on the Drawer's curve (`SheetDrawer`). A card's content stays drawn where
  its caller is (its providers) and is drawn into its drawer's scroller
  by a React portal (`useCardFrame`), its dialogs under a Root of their own that never
  opens (`CardDialogs`): in the sheet's React tree they told the sheet,
  closing, that nothing was open over it, Base UI setting the nested
  count rather than adding to it, and its ground came back as a grey
  slab under a card at the pill (`e2e/card-pill-map.spec.ts`; the owner,
  2026-11-20); touches on it are handed to its drawer's viewport
  (`SheetViewport`): Base UI 1.9 gives the viewport its touchstart,
  touchend and pointerdown as React props, and React sends a portal's
  events to its React parents, not to the viewport it sits in on the page.
- A card's code is in hand before its tap where it can be: the Emergency
  sheet's and an airplane's profile's chunks at idle (`EmergencyHost`,
  `AirplaneProfileHost`), the Profile's side view once a route's plan is
  in (`usePlanFpl`), the departure picker's calendar and time wheels as
  one chunk on its trigger's pointer-down, hover or focus
  (`navlog/departPickerParts`), each drawn from its module once in
  (`lib/fromChunk`), not through `lazy`, which suspends a first draw once
  more. What is past a card's first screen is drawn once its drawer has
  come up (`useCardUp`, its `onOpenChangeComplete`): the Nav Log's rows
  past its first twelve.
- A tap's feedback is each part's own pressed state, as on iOS: the
  stock Button dims under a finger (`pointer-coarse:active:opacity-60`),
  a menu's or a list's row is highlighted, a Toggle fills. Safari's grey
  tap highlight, a box over the whole hit area on top of it, is off on
  every control (`-webkit-tap-highlight-color: transparent`, index.css's
  base layer; the owner's "Yes to all recs", 2026-11-17).
- The rest of what makes a tap feel installed (the mobile-native review,
  2026-11-22, `audit/rev-mobile.md`): every control takes
  `touch-action: manipulation` in the base layer, so two quick taps on a
  stepper are two presses, not Safari's double-tap zoom of a page the
  pilot has pinched; a control's own `touch-none` or `touch-pan-y` still
  wins. Tailwind's `hover:` is redefined to `(hover: hover) and (pointer:
  fine)`, as `usePointerHover` is, so a touch screen that also reports
  hover keeps no hover fill after a tap. A long press selects no words on
  a button, a tab, a menu's, a list's or a picker's row (index.css, with
  Safari's `-webkit-user-select`); content stays selectable. A field is
  never under 16 to a finger, the Native look and an iPad included
  (`md:pointer-fine:text-sm` on the stock Input, Textarea and number
  field; a box sets no smaller type over it, as the clearance card's
  once did), or iOS zooms the page in on focus and leaves it there. A
  popover keeps clear of the status bar and the notch (`useEdgeRoom`:
  the safe area and 8 more, not Base UI's 5 from the edge), and the
  centred dialog of both the status bar and the home indicator.
- The keyboard: `Drawer.VirtualKeyboardProvider` on the sheet, each card
  and each question (`PhoneSheet`), its `--drawer-keyboard-inset` the
  viewport's bottom, in place of a `visualViewport` reading.
- Base UI animates with CSS transitions on `[data-starting-style]` and
  `[data-ending-style]`, which can reverse mid-way; `onOpenChangeComplete`
  fires once the animation ends ([Base UI animation][bui-animation]).
- Moving between a list and a card: React 19.3 made `<ViewTransition>`
  stable; it animates only updates inside `startTransition`, a
  `<Suspense>` reveal or `useDeferredValue`, and `addTransitionType` tags
  one for CSS ([React 19.3][react-193], [ViewTransition][react-vt]).
  Same-document view transitions are Baseline newly available since
  2025-10-14 (Chrome 125, Safari 18, Firefox 144)
  ([web.dev][webdev-vt-baseline]); cross-document ones are not Baseline
  ([Chrome cross-document][chrome-vt-cross]), and Wingtip is one page
  anyway. The app's `package.json` asks for React `^19.3.1`.
- The app's own motion (a control giving way, a figure rolling in, a
  page's view transition: `--motion-sheet-ease`) is on the strong ease-out
  of Emil Kowalski's design-engineering standards, `cubic-bezier(0.23, 1,
  0.32, 1)`, in place of CSS's plain ease-out (the owner, 2026-11-22): each
  is something entering or leaving, which ease-out answers at once. It is
  the web's own value (design/tokens.json's `web` override of motion's
  sheet-ease); the phones keep theirs. Base UI's Drawer keeps its own curve
  and swipe (`--motion-drawer-ease`), and the Native look shadcn's stock.
- What makes it feel fast (the feel audit of 2026-11-27, after Emil
  Kowalski's design-engineering guidance; the owner: "Do it all"). What
  is still coming is drawn in its shape, not a grey "Fetching…" line
  that then jumps: the airport card's Info its five facts and its first
  picture (`SkeletonCardInfo`), the airplane card's history and flights
  three rows each (`skeletonRows`, an array so the group draws its lines
  between them), the Brief's sections two bars (`Pending`'s `coming`,
  the briefing on its way), each with its words for a screen reader; the
  airport card's facts in the real `CardFacts fit`, ch-wide so they wrap
  at a larger text as the facts do. Every skeleton waits 120 ms before
  it fades in (index.css), so a prefetched answer never flashes one. A
  list's row answers a finger at once (`pointer-coarse:active:duration-0`,
  as ListPicks' and the stock Button's dim) and the Toggle eases its dim.
  A card is put away on a page's time (`motion.page`, cardMotion's
  `AWAY`, Base UI's own ending style with only its time changed), the
  sheet under it back on the same; the iPad inspector's ground fades on a
  control's. No margin or padding eased (a procedure's pill), no blur on
  a figure's roll (a filter is painted every frame), and a fold of nine
  rows or more opens at once (`FOLD_PANEL`). A view transition's
  snapshots take no taps (`::view-transition { pointer-events: none }`),
  so a second tap during the slide reaches the page coming in. The Brief's
  pages keep their last contents while a new route's are drawn in the
  background (`useDeferredValue` of the contents), where each new route
  took them down and drew them from nothing.
- `prefers-reduced-motion`: animate only inside `(prefers-reduced-motion:
  no-preference)`, keep normal scrolling, drop zooms and autoplay
  ([web.dev reduced motion][webdev-reduced-motion]). One exception, as
  iOS has it: a sheet's slide between its sizes and a card's keep the
  Drawer's time (`SHEET_SLIDE`, the `.sheet-slide` rule in
  index.css), a move along one axis the pilot made, where a jump lost
  where the sheet went (the apple-design audit of 2026-11-23, M5; the
  owner took the recommendation). Vercel adds: CSS
  first, transform and opacity only, never `transition: all`, animations
  interruptible and never autoplaying ([Vercel guidelines][vercel-guidelines]).
  The stock parts name what they ease too (`components/ui`: the Button's
  colours, ring, dim and press give; Progress its width): shadcn's
  `transition-all` eased a size, a padding or `visibility` set from a
  class, so a figure's type trailed the sheet and a hidden ••• lingered
  (the design review of 2026-11-23, H1). What the app brings in of its
  own is a transition on `@starting-style`, which a second tap turns back,
  not keyframes: `appear` (a line fading up into a page) and
  `appear-slide` from a side of its own (`--appear-from`: a runway line
  unfolding, the flying head), over `--motion-page`, both in
  styles/feel.css. Settings' pages push and pop through the page step
  (`lib/viewTransition`), the Brief's own, so back slides out the way the
  page came in. The airport card's tab bar slides its pill
  to the picked tab (the stock `Tabs.Indicator`, `FLOATING_BAR_PICKED`),
  and a timeline line's details open with the stock Collapsible's height.
- `prefers-contrast` and `forced-colors` are Baseline widely available
  ([MDN prefers-contrast][mdn-prefers-contrast],
  [MDN forced-colors][mdn-forced-colors]): the glass falls back to a solid
  fill under either. Under `prefers-contrast: more` the tokens take
  sunlight's grey words and edges by day and its night lift at night
  (`design/tokens.json` `color.theme.sunlight-night`; the tokens' `@media`
  block, tokens.css), never sunlight's white ground; `looksContrast.test.ts`
  holds every look with it too. Sunlight itself is white by day only: at
  night it keeps the look's dark grounds (AIM 8-1-6, dark adaptation). `prefers-reduced-transparency` is experimental
  ([MDN][mdn-reduced-transparency]); honour it where it exists.

### Overlays and positioning

- The Popover API is Baseline 2025 ([MDN Popover API][mdn-popover]), invoker
  commands (`command`/`commandfor`) Baseline since December 2025
  ([MDN invoker commands][mdn-invokers]), and anchor positioning's
  `position-area` and `position-try` Baseline 2026
  ([MDN position-area][mdn-position-area]). Base UI's own pages do not say
  which positioning it uses underneath (see "Not verified"); keep using its
  Positioner rather than mixing in native anchors.
- `<dialog closedby>` is not in a stable Safari yet
  ([Safari TP 249][safari-tp-249]); Base UI's Dialog covers light dismiss.
- Customizable `<select>` (`appearance: base-select`) shipped in Chrome 135
  and Safari 27 ([Chrome][chrome-select], [Safari 27][safari-27]) but is
  behind a flag in Firefox; the stock Base UI Select stays.

### The stock parts

- **Base UI 1.9.0** (9 October 2026) has 37 components, Drawer, Toast,
  Autocomplete, Combobox, Preview Card, Toolbar and OTP Field among them
  ([Base UI releases][bui-releases], [catalogue][bui-drawer]).
- **Every pick-one is Base UI's Select** (shadcn's, `components/ui/select`;
  the owner, 2026-11-17), behind `PullDown`, the app's one pull-down: a
  listbox of the choices in the app's one menu look (`ui/menuLook`, the
  picked one's tick on the left), its value in its trigger
  (`Select.Value`), the tinted words and the up-and-down chevron, or a
  caller's own trigger (a chip, a tile, a glyph). Its own placing: over
  the trigger with the picked row on it from a mouse, beside it from a
  finger (Base UI drops `alignItemWithTrigger` on touch). It was a
  DropdownMenu's radio items; the Select is on the popups' chunk with
  the menus, so the first load does not carry it.
- **shadcn/ui** made Base UI the default for new projects in July 2026,
  added React Aria as a third choice, rebuilt its Drawer on Base UI instead
  of vaul, and its `/sonner` page now opens a Base UI Toast
  ([shadcn Base UI default][shadcn-base-default],
  [shadcn React Aria][shadcn-aria], [shadcn Drawer][shadcn-drawer],
  [shadcn Toast][shadcn-toast]). Wingtip's toasts are Base UI's
  (`components/ui/toast.tsx`, `lib/toast.ts`; the ✓ and spinner 20, `size.glyph-row`, the corner `radius.banner` in px so it does not grow with the text size): progress, Undo, and the
  anchored confirmations, on Base UI's own 5 seconds, held under a
  touch or the pointer and swiped away (2026-11-11); a progress toast
  ("Drawing Route…") lets the pointer through to what is under it, the
  map's problem line and its Try again on a phone (2026-11-18). Each
  stands at Base UI's own offset (`--toast-offset-y`, `--toast-index`) and
  slides there by a transform, so an Undo under a progress line that comes
  and goes moves smoothly, not laid out again (2026-11-21). Base UI's managers
  (`createToastManager`, `lib/toastManager.ts`) and its Toaster are in the
  first load (43 KB, 1.06 of the 1.10 MB budget), the Toaster mounted
  before the pages, so its Providers listen before any page asks for a
  toast; Base UI's manager keeps nothing for a Provider not yet listening,
  and the hand-made queue that held calls until a lazy Toaster listened
  is gone (2026-12-04, stock over home-made).
- **React Aria Components 1.22** adds a swipeable Sheet and positions
  overlays round the virtual keyboard ([React Aria 1.22][ra-122]). Its drag
  and drop works by keyboard (Enter to start, Tab between targets, arrows,
  Enter to drop, Escape to cancel) with screen reader announcements
  ([React Aria DnD][ra-dnd]).

### Accessibility floor

WCAG 2.2 is the Recommendation to meet; WCAG 3.0 is a Working Draft of
10 September 2026 with "several years of work" ahead
([WCAG 2.2][wcag22], [WCAG 3.0][wcag3]). The criteria that bear on most
screens:

- Focus Not Obscured, AA: a focused control is never entirely hidden by
  author content. A sticky header or a sheet must not cover it; CSS
  `scroll-padding` is a sufficient technique, and a persistent non-modal
  panel that covers focus can fail ([WCAG 2.4.11][wcag-2411]). The map's
  sheet is such a panel.
- Dragging Movements, AA: everything done by dragging can also be done
  with a single pointer without dragging. Its own examples are a map with
  pan buttons and a sortable list with move up and move down controls
  ([WCAG 2.5.7][wcag-257]).
- Pause, Stop, Hide, A: anything moving by itself for more than 5 s needs
  pause or stop ([WCAG 2.2.2][wcag-222]).
- Status Messages, AA: a status is announced without taking focus
  (WCAG 4.1.3, [WCAG 2.2][wcag22]).
- Reflow, AA: content works at 320 CSS px wide without two-way scrolling,
  except what needs two dimensions, such as the map and a data table
  (WCAG 1.4.10, [WCAG 2.2][wcag22]).

How the app meets them (the accessibility audit of 2026-11-21):

- A toggle's name never changes with its state: the stock Toggle keeps
  one name and lets `aria-pressed` say on or off (Comms assist; an
  airplane's Track). A button whose words say
  what a tap does ("Show in 3D", "Hide my position") is a plain button,
  with no pressed state to contradict them ([APG Button][apg-button]).
- The name starts with the words seen: "NRST, nearest airports",
  "D→, direct to KDLH", the compass's point (WCAG 2.5.3). A row's
  repeated button ("Remove", "Accept", "Reset to book figure") says
  whose after its word, in `sr-only` text.
- A yes-or-no setting in a list is the stock switch, its row's title
  its name (SwitchRow), not a pill named "Yes" or "Email".
- A field's problem is linked to it: `invalidProps` / `ariaInvalid`
  (lib/fieldError) on the field, `errorIdOf(id)` on the words under it,
  in a row's description or the stock FieldError (WCAG 3.3.1).
- What is said as it happens is the stock FieldError (an alert) or a
  `role="status"` already in the page; what changes every second (the
  replay's data block) is a group a reader browses, never a live region.
- When a tap takes its own button away (Show the answer, Send Link), the
  focus goes to what came in its place, never to `body`.
- e2e/a11y-screens.spec reads every console place and card a link opens
  with axe, beside a11y.spec's planner states, and checks Escape gives
  the focus back, 320 points wide and Reduce Motion.

---

## Screens

Each screen gives the reference, the structure top to bottom, the stock
components, where the primary action sits, keyboard and hover, motion,
what to avoid, and the sources. "Desktop" is the side panel, "phone" the
sheet.

### 1. The one search (⌘K merged)

**Reference.** Raycast's Root Search: results under one search bar, Enter
runs the primary action, ⌘Enter the secondary, ⌘K the Action Panel with
every action and its shortcut ([Raycast search bar][raycast-search],
[Action Panel][raycast-actions]). Linear's `/` searches the workspace and
its command menu narrows by a prefix ("i"+space for issues)
([Linear search][linear-search]); Notion opens search with ⌘P or ⌘K
([Notion shortcuts][notion-shortcuts]); Vercel's ⌘K jumps to any area and
starts actions ([Vercel ⌘K][vercel-cmdk]); Figma's ⌘K actions menu holds
actions, assets and AI tools ([Figma actions][figma-actions]). On a map,
Google Maps shows results as pins on the map and numbers them so a number
key opens one ([Google Maps search][gmaps-search],
[Google Maps accessibility][gmaps-a11y]); Apple Maps on the web opens its
search with Shift-F ([Apple Maps shortcuts][amaps-shortcuts]).

**Structure, top to bottom.**
1. One search field (the panel's own on both rooms; on desktop ⌘K also
   opens it as a dialog over the map when the panel is closed).
2. While empty: Recents, then Favorites, then the screens most opened
   (Brief, Nearest, Nav Log), each row with its shortcut on desktop.
3. While typing: groups in a fixed order, Airports, Navaids and Fixes,
   Airplanes (traffic by tail or ICAO address), Screens and Actions
   ("Direct To KSQL", "Brief", "Shortcuts"). A row's subtitle is what
   tells two apart (city, distance from the airplane or the map's centre).
4. (Numbered map marks for the results were built, then dropped on
   2026-11-10 for the stock Autocomplete as it is.)

**Stock parts.** Base UI Autocomplete (free text, `mode="list"`,
`Autocomplete.Status` for the async count, `virtualized` for long lists)
([Base UI Autocomplete][bui-autocomplete]); Wingtip's `components/ui/command.tsx`
is already that Autocomplete inside a Dialog, rather than shadcn's
cmdk-based Command ([shadcn Command][shadcn-command]). React Aria's
Autocomplete has a command palette example (SearchField plus Menu in a
modal, on ⌘J) if a menu of actions is wanted
([React Aria Autocomplete][ra-autocomplete]). One hook holds the query and
the results for both the field and the dialog.

**Primary action.** Enter opens the highlighted row's card (Raycast's
primary action), the first row highlighted as the results come
(`autoHighlight="always"`). Rows that answer after the typing come in
with none lit in the one search, Base UI 1.9's fix for asynchronous
results (#5818) notwithstanding (no aria-activedescendant and no
data-highlighted row, airport-search.spec), so the one
search's Enter takes the first of them by hand there. A second action on
⌘Enter was dropped on 2026-11-10 with the stock component's own keys kept.
Base UI's handler is kept from running (`preventBaseUIHandler`, its own
documented way) in three places only, where no prop says what is wanted
(the owner, 2026-11-17: each checked against Base UI 1.9): a picker's
Enter while the rows are not yet the answer to what is typed (the one
search, the airport search), the typed ident going through rather than
an older answer's lit row, and the one search's Enter on late rows with
none lit, the first taken; and a card's ident (`CardIdent`) on Enter where
what is typed is a row's own ident or no list is open. The rest went: an
Escape and an Enter with nothing of Base UI's to stop (its inline list,
always open, has none), and the route pill's tap over its popover's
trigger (the pill is the popover's anchor now, `ResponsivePopoverAnchor`,
the search opened from its menu).

**Keyboard and hover.** The APG combobox: focus stays in the field and
`aria-activedescendant` moves through the options; Down opens and moves
in, Escape closes, Enter accepts, Home and End in the list, each as Base
UI's Autocomplete does it ([APG combobox][apg-combobox]); the clear is
the search field's own. `/` and ⌘K/Ctrl K focus it (overriding a browser
key is acceptable only for a frequent app action,
[APG keyboard interface][apg-keyboard]).

**Motion.** The dialog fades and scales from 0.98 in 150–200 ms; no motion
under reduced motion. Results do not animate in.

**Avoid.** Two searches with different results (the panel's and ⌘K's);
a spinner that flickers (Vercel: show it after a short delay and keep it a
minimum time, [Vercel guidelines][vercel-guidelines]); disabling paste; an
input font under 16 px on phones, which makes iOS zoom (Vercel: 16 px or
more); a results list that hides the map's marks on desktop.

**Sources.** [raycast-search], [raycast-actions], [linear-search],
[notion-shortcuts], [vercel-cmdk], [figma-actions], [gmaps-search],
[gmaps-a11y], [amaps-shortcuts], [bui-autocomplete], [shadcn-command],
[ra-autocomplete], [apg-combobox], [apg-keyboard], [vercel-guidelines].

### 2. The airport card and the airplane card

**Reference.** On the desktop, a card opened beside a list without
leaving it: Notion's side peek opens a page "on the right side of the
database" and centre peek in a focused modal ([Notion views][notion-views]);
Linear's peek opens on Space and closes on Space, or stays only while
Space is held ([Linear views][linear-views]). Google Maps' choosing a
result shows the place on the map with its details
([Google Maps search][gmaps-search]); its desktop panel's layout and tabs
could not be confirmed from Google's own pages (see "Not verified"). Apple
Maps on the web has place cards with photos, hours and ratings
([Apple newsroom][amaps-newsroom]) and a Sidebar toggled by Shift-S
([Apple Maps shortcuts][amaps-shortcuts]); the card's web layout could not
be confirmed. Windy's v49 airport points show the flight category, nearby
airports with METARs, runway winds, webcams, meteograms and NOTAMs raw and
decoded ([Windy v49][windy-v49]); SkyVector gives each airport its own
address (`/airport/<ID>/<Name>`) ([SkyVector airport][skyvector-airport]).

**Structure, airport card, top to bottom.**
1. Head (sticky in the panel): ident tile, name, city, the flight
   category chip and the METAR's age; Share at the bar's start, the name
   centred, and close (going back one level) at its end: two buttons at
   most (the owner, 2026-11-11).
2. Actions row, one row of equal tiles and no others (the owner,
   2026-11-11): Fly Here (filled, first), Add as Stop (where the field can
   be one; else the row holds three), Call, Favorite (the star, on or off,
   in Address's place: the address is the town link and the Info tab's
   row; the owner, 2026-11-11) (`design/card-actions.json`;
   `docs/design/icons.md`). Where Add Stop cannot be used (the field on
   the route already, or closed), Address takes the row's end in its
   place, not a greyed tile (the owner, 2026-11-20: "If add stop is
   disabled, just show the address at the end instead"). Refresh is at the right of the Weather tab's
   first row. Opened while the pilot adds a stop (FPL's Add a Stop or the
   route box's arrow asked the one search, `SearchPick.stop`, and a field
   was opened from its page or the map), the row is Add Stop (filled,
   first, where Fly Here was, putting the field in where the pilot asked,
   as a row picked in the search would), Call, Favorite and Address (the
   field in Maps), with no Fly Here (the owner, 2026-11-18: "replace fly
   here with add stop. And at the add fourth button for address";
   `CARD_ACTIONS.airportAsStop`). There a closed field's Add Stop stays
   greyed with its reason (decision 0043), Address already last.
   Laid out after Apple Maps' place card since 2026-11-14 (the owner,
   with Maps' Teriyaki Madness card: "How can we make our airport card
   more similar to this? Can tabs be similar to that floating buttons
   group at the bottom?", then "fix it all"; option C1 on the canvas
   https://claude.ai/artifact/V1d9RDbmY1aczc4LfXed7a, board "Airport card
   after Apple Maps"; it replaces T4's tabs under the actions and their
   one-line report). The head's line says "Towered" or "Non-towered" after
   the name (`towered`, NASR's tower type). The tiles are 56 points tall,
   glyph over word, as Maps' are; Fly Here says the time there, "≈ 38m",
   where an airplane is picked and there is somewhere to measure from
   (own ship's fix, else the route's departure): the engine's
   `fuel_estimate` over its great-circle distance at the airplane's cruise
   TAS, no wind, so marked "≈" and said "about 38 minutes at 110 knots, no
   wind" (`place/flyHereTime`); "Fly Here" otherwise.
3. Facts, a strip at the head of the Info tab alone (the owner,
   2026-11-14: "Info tab should start from the info strip and images and
   the rest. Switching tabs should not show those"; `place/PlaceFacts` on
   the shared `CardFacts` with `fit`), each a small grey name over its
   value, as Maps' Hours, Yelp, Accepts and Distance, at most one note
   under it at the caption's size. Always the same five, in this order,
   "—" where one is not known, short so all five fit across an iPhone
   with no sideways scroll (the owner: "the info strip can have these
   fixed things: weather, airspace, elevation, pattern altitude and
   distance", then "keep the info strip compact enough so pilot doesn't
   have to scroll"); the words are `place/factWords`:
   - Weather: the flight category chip, "≈" where it is the model's or a
     near station's.
   - Airspace: "D", the class at the field's surface now. The class is
     the engine's `surface_airspace` (engine/crates/airspace/src/
     surface_class.rs; 14 CFR 71.41, 71.51, 71.61, 71.71(b), AIM 3-3-1),
     which the planner asks of the NASR Class Airspace volumes holding the
     field (`surface_airspace`, `airspace_class` too); a Class B or C shelf
     over the field is not its class. Part-time (NASR's WKHR_CODE NOTAM or
     RMK), the note is the day's next change at the field's own clock, "E
     after 22:00" or "D from 07:00", from the engine's `surface_hours`
     (surface_hours.rs) reading NASR CLS_ARSP's AIRSPACE_HRS, the Chart
     Supplement's AIRSPACE line, which names the class at other times (AIM
     3-2-5a1): never "E or G", and "Part-time" alone where the hours cannot
     be read (holidays, BY NOTAM, sunrise to sunset). Times with no Z are
     local; Z++ is the legend's ‡. The field's clock is `lib/fieldClock`
     in the planner's `time_zone`. Its value is in the tint and a tap
     scrolls to the Airspace hours and opens the week, as Maps' Hours fact.
   - Elev.: NASR's field elevation, feet MSL.
   - Pattern: the traffic pattern altitude, feet MSL, no note (the owner:
     "don't have to mention AIM either"): the engine's `pattern_altitude`,
     NASR APT_BASE's TPA (feet above the field) over the elevation, else
     AIM 4-3-3a's 1,000 ft. The Runways tab's Pattern altitude row says
     which, and NASR's remarks on it (APT_RMK, TPA; `pattern.remarks`).
   - Distance: "12 nm", from the pilot, else "From C81"; the figure alone.
   The wind, the longest runway and the fuel are the Weather tab's, the
   Runways tab's and the Info tab's services, not the strip's.
4. The pictures (`place/PlacePictures`): large rounded tiles sliding
   sideways, from the air, the runways, from the ground, under the facts
   on the Info tab;
   a tap opens one full screen to pinch in on (ChartViewer's MapLibre
   map, its pages kept across the card's redraws so a pinch holds).
5. The tab's page (Info, `place/PlaceInfoPage`: the facts and the
   pictures; the frequencies a pilot needs first, each copying on click;
   then (the owner, 2026-11-14: "Details and airspace section can move
   after frequency") Airspace hours where the surface area is part-time
   (`place/AirspaceHours`, as Maps' Hours: the class in force now, in the
   tint while the part-time class is, today's times at its right,
   "06:00–22:00, then E"; Normal hours, the stock Collapsible closed by
   default, Monday first, days alike grouped, "Mon – Fri 06:00–22:00",
   today in bold; the Chart Supplement's line where it cannot be read);
   Details in Maps' row form, a grey label at the left and the value at
   the right in the tint (`place/PlaceDetails`: each phone NASR's APT_CON
   holds by whose it is, Manager or Owner, dialled; the Website, the
   airport's own listing on the field in Overture's places, its host
   alone, in a new tab; the Address, in Maps; a row with nothing to say
   left out; "Since the details are in the info strip, we can remove them
   except address", then "we can add phone numbers, website and address
   in details"); then the NOTAMs, lights and services; Weather; Runways; Charts),
   then the tabs, Info, Weather, Runways, Charts (`place/PlaceTabBar` on
   the shared `CardTabBar`, the pages in `CardTabPages`; each tab an icon
   from lucide-react, required on `CardTab` (Info, CloudSun, PlaneLanding,
   FileText), every tab with its word under it (`TEXT.tabBar`, 13 on 18 regular, iOS's Footnote, as FPL's bar; its glyph `size.glyph-bar`, 24; the scale audit, 2026-11-21) in equal columns, each 48 points tall in the one floating bar FPL's actions share (`components/FloatingBar`: the capsule, `FloatingBarFace`, and `floatingBarLook`'s item and width; the owner, 2026-11-18: "Yes make it common ... apply the same height and width for both"), 56 tall, its items one width on every bar, 73 at the default size (`FLOATING_BAR_COLUMNS`: a quarter of 18.75 rem less the capsule's sides, so the airport card's four tabs make it 300 and FPL's three actions 227; in rem so it grows with the text as the words do, never narrower than its words, each column capped at a quarter of the room inside the sheet's 16-point sides, `FLOATING_BAR_ROOM`'s container, the same on a card and on FPL's foot; the owner, 2026-11-21: "fpl and other tabs placement look different"; 4 points over the screen's foot where there is no home indicator, else the indicator's own inset, `floatingBarLook`'s `FLOATING_BAR_FOOT_ROOM` on a card and `FLOATING_BAR_SHEET_ROOM` on FPL's foot, whose sheet already ends over the indicator: low, so FPL's figures at half clear its top with one stop or the stops' row in the route), the picked one in the tint on a soft `foreground/10` pill, all named
   by aria-label, the dot and count over the icon's corner; a tab picked
   opens at its own top, just under the actions (`useTabScroll`'s
   `scrollOnPick`: the pages' top where the card was scrolled into the last
   page, else where it is), moving nothing above the pages and never the
   detent, `useTabScroll` keeping their room as the scroller resizes so no
   swap clamps the scroll), in
   a glass capsule floating at the card's foot like Maps' group of
   buttons: on a phone's bottom sheet in the card's foot slot, a fixed
   slot at the screen's foot beside the sliding cards (`sheet/CardFoot`),
   so the card slides behind it at every height; in sight while the card
   is the top one and its size is above the pill, fading in on opacity alone (`@starting-style`, the
   motion's `fade`) once the card has come up under it, never ahead of
   it, and gone at once as a finger takes the card; the slot's height,
   kept while it is out of sight, the card's end room and scroll
   padding (`useCardFootHeight`), so the last row scrolls clear of it
   and the end room does not jump at every drag.
   Beside the side panel and on a top sheet it is sticky at the foot of
   the card's scroller, its own room in the flow the last row's. Glass (`liquid-glass`) because it floats over the
   card, the one place glass stays (rules.md; the owner, 2026-11-10), at
   the denser bar fill and blur (`material.bar-fill` 0.6, `bar-blur` 30: the content scrolling under it
   shows through, blurred, as an iOS 26 tab bar's does). The
   stock Tabs' list, its triggers the bar's 48-point items (their own
   hit area), the picked one's icon and word in the tint;
   Weather carries the dot of the field's own report's category (the
   FAA's colour), Charts the count of its charts, each named with its
   hint, "Weather, MVFR", "Charts, 9". A tab not yet seen opens at its
   page's top under the head, and each keeps its place (`useTabScroll`).
   The Weather page's D-ATIS (`DigitalAtisRows`, where the tower's data
   link sends one) is its figures, a row each, then its remarks as their
   own group, "Remarks": a left-aligned list, an item a line in the
   broadcast's order, in the FAA's words in sentence case with RWY, TWY
   and the codes kept, figures as figures ("9,725 ft", "121.67"), and the
   sentences that say the same of several runways folded into one item
   with every runway listed ("IM out of service: RWY 9L, 9C, …"): the
   engine's `datis_remarks`, never the spoken words the read is heard by
   (the owner, 2026-11-14, of KORD's: "Can we make these remarks read
   better?"). The words as sent fold away at the group's foot.

**Structure, airplane card.** Head (tail, type, operator where the
registry gives it; a picked airplane of the pilot's own shows its
figures), the actions `design/card-actions.json` gives its kind, then the figures
the engine has for it. The airplane card (`features/airplane`'s `AirplaneCard`, its view
model `useAirplaneCardModel`, hosted over the page by `AirplaneCardHost`)
is one card an airplane since the owner's design of 2026-11-26, which
merged the airplane card and the tracked flight's card (docs/design/rules.md,
the airplane card): opened by its N-number (`lib/airplane/profileStore`,
`?airplane=`) or by its ICAO address (`?flight=`, traffic on the map,
`selectFlight`), each finding the other, the key of its card its
N-number while it has one. Picking another airplane puts the N-number's
card away (`usePanelView`), and an N-number opened puts away another's
`flight` (`useProfileAddress`). Laid out as the airport card is, the
owner's P1 of 2026-11-14 (canvas
<https://claude.ai/artifact/XFZoWyJWzov7RCwRRPH253>), top to bottom: the
head (`SheetCard`: Share at its start, `?airplane=` or `?flight=`, the
N-number or call sign, ✕); the `CardAction` row by its state, Track (a
Base UI Toggle on `useTracking`'s follow) or Fly This, then Alerts
(`AircraftAlertMenu`) and Favorite (`FavoriteTile`); then two tabs,
`CardTabPages` with the `CardTabBar` at its foot as the airport card's
(`tab` in `useAirplaneCardModel`, Info first; the owner, 2026-11-27), the
flights asked for by `useAirplaneCard` as the card opens whichever tab is
shown. Info (`AirplanePage`'s `InfoPage`): the picture tiles
(`traffic/FlightParts`' `FlightPictures` on `CardPictures`): the
N-number's Planespotters.net photo (`photoSlide`, the tile the link to
its page, the photographer named on it), or traffic's by its address,
and the sketch of where it has flown (`LiveSketch`) where there are two
reports at the least; then `AirplaneInfo`. Flights (`FlightsPage`):
`FlightNowBox`, the flight in the air (`FlightLiveBox` over
`FlightSummary`, its ends each a tap; its per-second clock `FlightNow`'s
own, so only it redraws) or the one status line (`airplaneStatus`); then,
each section the shared `components/FirstFew` (its first
three rows, its title the rest): `PastFlights` titled Earlier (Flights
on the ground), Show Earlier Flights FirstFew's `after` once the section
is open; its data
`traffic/useFlightLive` (the tracked report, adsb.lol's detail, the
route, the summary's ends). The facts strip
(`components/airplane/AirplaneFacts` on `CardFacts`, `fit` as the airport card's, no sideways
scroll, a fact with no room on a second row: its maker the name and its model the value (`shortMaker`,
`shortModel`), Year, Seats,
Engines, Weight (the registry's class short, its figures compact, "≤12.5k lb", `shortWeight`:
under 10,000 lb in full, "12.5k lb" to 199,999, "250 tons" from 200,000, 2026-11-28), then Operator,
five at the most, Engines giving way to Operator, so the strip stays one row; Operator from `traffic`'s `liveFacts` (the squawk on
the in-the-air slide's state line), and for traffic with no N-number its
ICAO address, its mark and call sign under its title; the Now section gone, and
its registration's status and owner left to AirplaneInfo's Registration
section, the owner, 2026-11-27; Seats, Engines and Weight, their names in the tint, open at a tap
a stock popover of what the figure means for flying it, at most three lines of a few words and a
small grey 14 CFR cite each, "Multi-engine rating to fly it · §61.31(d)": the engine's
`airplane_requirements`, the owner, 2026-11-28) sits under the card's actions
and over its pictures (the owner, 2026-11-26). `AirplaneInfo`'s
Airplane section holds its ICAO address and call sign.
Figures (`FiguresCard`, a `SheetCard` over the airplane's from its
fourth action button, `figuresOpen` in `useAirplaneCardModel`, open at
once where a figure or Figures was asked for; `FiguresTab` its list) is
`useAirplaneProfile`'s, with the POH's row
under the figures (`documents/PohRow`, from the documents' `lazy.ts`, its
view model `usePoh`; after the record where there are no Figures): the
link from an N-number, or from every airplane of its model, to one of
the pilot's own PDFs is `documents/pohLinks`, kept with the documents in
the device's IndexedDB (`deviceFiles`), an N-number's own over its
model's, and none once its document is deleted. It reads its N-number
two ways at once (`lib/airplane/lookup`, `useTailLookup`, in
`useAirplaneCard`): the FAA's record from the planner's
`/api/traffic/registered`, off its disk in milliseconds, for the line,
Info and the ICAO address (the flight's detail carries the same record,
there first on a card opened from traffic), and the rest of its public
record from `/api/airplanes/{n_number}` and its `/photo`
(`lib/airplane/details`; the history groups in `AirplaneHistory`); and
`/api/traffic/find`, the live sources, seconds when adsb.lol's API is
busy, for whether it is in the air, which tracks it (`?flight=`) without
the map moving. Flights' list is `PastFlights` by that address with a ▶ on
each row (`play`), each opening `PastFlightCard` (`?flight=&past=`), its
replay and debrief, over the card, in a chunk of its own fetched at that
tap (`flying/LazyPastFlightCard`), not with the route panel's. The one search's N-number row
(`useOneSearch`) reads the same two queries, its type at once and
whether it is in the air under it, so the card opens on answers already
in hand. The FPL's airplane field suggests from the same rows as it is typed
(`navlog/useAirplaneSuggestions` over `features/plan/useAirplaneHits`). The
N-number's pill is Base UI's stock Combobox since 2026-11-17, and the
cruise altitude's shadcn's stock InputGroup, no list (the owner,
2026-11-17: "No need for drop down for FL"), the N-number's through shadcn's wrapper (`components/ui/combobox`, its
rows in the menu look): `ComboboxInput` in the pill `navlog/pillLook` sets
(28 tall, round, the route box's fill, a fixed width, never under 16 px,
the airplane giving way first), where it was a field of our own
(`InlineField`, gone) round an Autocomplete and a Popover. The airplane's
list is its suggestions, each a pick and never the field's value; the
altitude is typed alone, its levels the Profile's. The fixed "N-" and "FL-"
stay in the text once something is typed; empty, the field shows its
stock placeholder, "N-_____" and "FL-___". Its suggestions are the
registry's record alone, no live find. No airplane picked shows "No
airplane picked" and Pick Airplane, never a default type (decision 0011).
An N-number typed is taken on Enter (the keyboard's Done) or a suggestion
picked, never as the field is left, which lets go of it ("N4" half typed
was taken as the airplane), and a registry's answer for a tail asked
before the last is dropped. "Pick an Airplane" focuses the field within
the tap that asked, so iOS gives it its keyboard. The altitude typed is
read by the engine's `altitude_typed` (14 CFR 1.1's three figures of a
flight level, or feet in four or five, nothing guessed: "0450" or six
figures are no altitude) and flown once on Enter, Done or leaving it;
four or more figures show as typed, without "FL-". Warn, never limit: a
VFR figure in Class A or an IFR one above FL410 is flown, and one that
cannot be (under 500 ft, over FL600, unreadable) stays in red; either
way the engine's reason is said under the pill (`altitude-note`) and is
the field's description, with what is flown and why (`altitude-why`).
Done sits at the pill's start, over the airplane's pill in the same bar.

**Structure, a tracked flight** is the airplane card's (above) since
2026-11-26: its summary (`FlightSummary`: its ends, the bar of the way
flown, height, speed and track) the first slide under the actions while
it flies; the ends' row always there, held while they are asked for and
"—" for an end not known, each end its ident's line and its town's (kept
empty), so nothing under it moves as they come in or come back empty
(the owner, 2026-11-19).

**Structure, VOR and TFR cards** (the owner's iPhone screenshots of OBK's
and TFR 6/4116's cards, 2026-11-14). Both heads are the shared one: Share
at the start sending the card's own link (`?navaid=OBK@42.2214,-87.9517`,
`?tfr=6/4116`), the name centred with its line under it, ✕ at the end,
and no mark before the name. The VOR's line is its name and frequency as
the dial shows it ("Northbrook · 113.0"); its action row is always the
full row of `CardAction` tiles, Direct To (the plan's), Add to Route
(the point a waypoint) and the frequency to copy, "Copied" in place,
the first two greyed while there is no route (Direct To also needs the
airplane's position); no Favorite, as the Favorites hold airports and
airplanes only. Its service volume is every band of AIM 1-1-8's TBL
1-1-1 for its class (the engine's `service_volume`). A TFR's line is its
kind and a badge, Active in force now and Later before it starts; the
badges are the stock Badge through `StatusBadge` (a local one in
`components/map/cards` until claude/badges lands). A navaid's "Out of
service" badge waits for the data: NASR's SHUTDOWN stations are left
out of the chart's tiles, so no card shows one.

**Stock parts.** Desktop: the panel's own side panel (`MapPanel` wide).
Phone: the sheet (Base UI Drawer: `snapPoints`, swipe, nested drawers,
`Drawer.VirtualKeyboardProvider`) ([Base UI Drawer][bui-drawer],
[Base UI releases][bui-releases]). Tabs: Base UI Tabs; it defaults to
manual activation (`activateOnFocus` false), and the APG recommends
automatic activation when panels show with no noticeable delay, so turn
`activateOnFocus` on for sections already loaded
([Base UI Tabs][bui-tabs], [APG tabs][apg-tabs]). Actions: shadcn Button
and Button Group; frequencies: `FrequencyButton`. Hover preview of a map
mark: Base UI Preview Card, desktop only.

**Primary action.** Fly Here, first and filled, in the actions row under
the head; it stays in sight while the card scrolls on desktop (the head
is sticky). As the card opens, the route Fly Here would make is asked
for ahead: its course, and from a field its nav log (and its checkpoints
while the map's Checkpoints is on) as the planner's reads ahead (`?ahead=true`, behind any read the pilot waits
on), so the tap finds the planner already on them; closing the card
without Fly Here stops those requests (`useFlyHere`).

**Keyboard and hover.** Tab reaches the actions, then the tabs (one tab
stop, arrows between tabs, Home/End), then the panel
([APG tabs][apg-tabs]). Escape goes back one level. On desktop, a map
mark's hover shows its preview card after 600 ms; a list row's hover
outlines its mark.

**Motion.** Desktop: the side panel's content changes in place, with a
short cross-fade (`<ViewTransition>` on the card) and no slide of the
panel. Phone: the sheet keeps its detent; the card arrives with the
sheet's own 0.45 s slide if the sheet must rise.

**Avoid.** A modal over the map on desktop (the map must stay usable
beside the card); a card without its own URL (`?place=`); assuming an
airplane for ETE or fuel; hiding the frequencies behind hover; a header
photo that pushes the actions below the half detent.

**Sources.** [notion-views], [linear-views], [gmaps-search],
[amaps-newsroom], [amaps-shortcuts], [windy-v49], [skyvector-airport],
[bui-drawer], [bui-releases], [bui-tabs], [apg-tabs], [bui-preview].

### 2a. The sheet's two pages (the owner, 2026-11-11; one toggle button since 2026-11-13)

The phone's sheet and the desktop's side panel hold two peer pages,
Search and FPL ([rules.md](rules.md) §4a), turned by one round button
(the owner, 2026-11-13: "Why not make the same tab on the right toggle
between search and fpl") in each page's first row: at the start of
Search's, the account button at its end (the owner, 2026-11-20), where a
tab bar under the sheet, and before it a sideways pager and a split
grabber, were; FPL's page has none (95fd57f19). It is
the stock Button, not a Toggle (a tap goes somewhere, it turns nothing
on: a Toggle held unpressed was said "toggle button, not pressed", the
design review of 2026-11-23), its name where it goes:
`components/PageToggle`. It shows the page a tap goes to, as Apple Maps'
2D/3D button does -- the word FPL on Search ("FPL, show flight plan"; the badge's type role, in the text's colour); FPL's page has none,
its head's Search button going back to Search's resting page, the route kept (the field not focused) and its ✕ clearing the route
(`features/fpl/workspace/ClearRouteButton`: one tap, the stock centred alert) -- a 44-point disc (iOS 26's round button) in the field's white,
the word in the text's colour, its 44-point area its `::after`, never grown, eight
after the bar. The bar before it is one size on both pages
(`panelField`'s `SHEET_BAR`, as tall as FPL's title's 25-point line over
its pills' 24, 49 at the default size, round-ended, the row's room less
the toggle): on Search the one search's field (`OneSearchField`), on FPL
the airplane's strip (`features/fpl/workspace/FplBar`, its
`RouteControls`: the N-number and the altitude alone, on one line (VFR/IFR the Profile card's top,
`PlanCards`' `rules`, since 2026-11-17), the N-number giving way first,
each pill ending in a glyph of its own in the tint (the owner, 2026-11-20:
"can N number show an info button and can FL show profile button rather
than in the tab bar?"): the N-number's ⓘ ("Airplane info", `aircraft-info`)
opens the airplane's card (`openAirplaneProfile`), or with none picked puts
the focus in the field; the altitude's the Profile's glyph ("Profile",
`route-profile`, `ProfilePillButton`) opens the Profile card, greyed till
there is a plan, the altitude's caution its 1 (`TabCount`), said in its
name; each 20 wide in the 24 pill, its area a pseudo-element 44 tall and 32 wide out
past the pill's end, never over the field's words (`pillLook`'s
`PILL_END`);
the Brief, the Nav Log and the route's ••• ("More", the
route's one menu, two items: Share link and Open in ForeFlight, e401f646d,
with Routes, Route Options' switch, a button of the bar between Nav Log
and More since the owner's 2026-11-22; the owner, 2026-11-17: "move
everything to the tab bar with a ... instead of share") are the floating
glass bar at the sheet's foot
from half up, `FplTabBar` in `FlightFoot`: Base UI's stock Toolbar (one
tab stop, the arrows between its buttons, the APG toolbar, as the
playback bars are) rendered as the one floating bar the cards' tabs
are drawn in (`FloatingBar`, the same height and width), each button a
`Toolbar.Button` rendering a `FloatingBarButton` and opening its card,
the ••• the route's
`ShareMenu` in its `look="bar"`, its menu's trigger rendering a
`Toolbar.Button` (`"tile"` in flight's `FplActions`); the airport
card's bar stays the stock Tabs (`CardTabBar`), being tabs, not
buttons. The strip and the bar are one fixed bar over the screen's foot,
outside the sliding sheet (`components/sheet/FootBar`, drawn by
`SheetDrawer` beside the Drawer's popup in its viewport, as iOS 26 puts a
tab bar's bottom accessory over its tab bar; in flight and in a dry run
the foot is the sheet's own, `SheetFoot`, beside the popup the same way
in its `BesideSheet`; beside the side panel and on a top sheet it is in
the sheet), so the
sheet slides behind it and nothing in it follows the sheet (the
sheet-motion audit of 2026-11-23, option B, which the owner took). Before,
the figures were held at the foot from inside the sliding popup
(`pinAtFoot`, `pinFollow`, `MAKES_WAY`, `RISEN_OVER`): a CSS formula
against the popup's slide, script measures, keyframes at each settle and
React's state each kept a copy of where the strip was, and every
transition showed a frame where two disagreed (the strip leading the
sheet over the map, jumping into the route, the tabs cut out mid-slide;
the owner's recording of 14:20 read frame by frame); 37 patches in 8 days
had not converged. What the bar shows is the size the sheet rests at
(`sheet/sheetMotion`'s `useRestSize`, from Base UI's own data-swiping and
the popup's transform transitionrun/end/cancel, one store, no timer): at
the pill the figures alone in the pill's room under the grabber
(`FOOT_BAR_PILL`), the tabs folded away but kept laid out, so the bar is
never built afresh (the motion review of 2026-11-22); at half and all the
way up the thin strip on the tabs (`FlightFoot`'s `GroundFoot`;
`--strip-full`, 0 or 1, lib/text's `PIN_FIGURE`), with a 200 ms fade as it
changes. It is opaque, with no fade or scrim over the route above it (the
owner, 2026-11-23: "the strip fades the route buttons above it", the held
strip's `FADE_OVER` gone); FPL's page ends with room as tall as the bar
(`--foot-bar`, set on the viewport by a ResizeObserver, never a frame at a
time; SheetScroller's `data-foot-room`), so its last row scrolls clear
above it; the map's room is never less than the bar (MapPanel). At the
pill it takes no touch (pointer-events none), so a drag on it is the
sheet's under it and a tap is the pill's row's, which raises the sheet to
half; from half up it takes its own taps. Under a card and on Search's
page it is out of sight and inert. `e2e/fpl-strip-foot.spec.ts` and
`sheet-motion.spec.ts` hold it still through a pull and a scroll and its
size changing only at rest. Adding a stop leaves the sheet at the size the pilot left it (the owner, 2026-11-18: "When I add a stop it makes it full card"): at half the stops fold into one row and the tab bar is short enough that the figures stay above it, so nothing raises the sheet to show them. Not on a load or a link, nor in flight or a dry run (no pin then), nor once the pilot has moved the sheet since: a drag, or the sheet lowered by the grabber or a key, forgets the edit. Raised, then lowered to half by hand, the figures stay under the bar until the next edit. The stops never grow the route at half by a tap: below full, two stops or more are one row of the timeline's card between the ends (`StopsRow`, `listedPoints`), as tall as a point's, its mark the expand glyph on the tint's wash, "2 Stops" in the tint and their idents after it in grey, cut short where they do not fit, named "2 stops: KMSP, KEAU. Show all" to a screen reader; a tap takes the sheet all the way up, where every stop is its own row and there is no stops' row, and puts the focus on the first stop's line (the owner, 2026-11-18: "let's just show the stops as another row in between. And when the card is full, no need to show that because it expands to show all the stops"). One stop is its own row at any size, as a "1 Stop" row would take the same room; a stop whose line is open or that cannot be flown to (decision 0043), a point moved in among them (which takes the sheet up), the route read in flight or a dry run, a desktop's side panel (the window's height at half as at full), and the specs' fields open at first list them all. The pill on the hairline that unfolded them in place ("2 stops ⌄") is gone.
FPL's bar and route are laid out at the pill with `RISEN_FACE`
(SheetParts' `rises`), in sight from the finger's first move by
visibility alone, as the cards' bodies come into sight (`PILL_BODY`,
nothing in it eased at the pill), on a phone only: the desktop's side
panel has no detents and no finger takes it, so there they are not laid
out at the pill, the foot's figures alone its pill, and the panel is as tall as what is in
sight (503 px, mostly empty, before; the owner, 2026-11-19: desktop cards
keep one height); a tap on the pill's figures raises the
sheet to half; `feel("detent")`
as the sheet settles (MapPanel); in flight the tiles are `FplActions`
at the top of the flying drawer. Under the folded route, `FplRoute`: the
figures at their own size, the suggested routes' chips behind a button at the start of the first row, before the airplane's bar (now as wide as its pills), out above the stops while it is on (RoutesToggle; the owner, 2026-11-17: "Can suggested routes be a button on top right? Which shows route pills just above the stops", then "make the n-number and altitude container pill smaller and add the routes button on the top left"), the pills the stock ToggleGroup (single), and the ways on the map drawn only then (PlanMap, `routesOut`). Whether they are out is the plan's view model's (`useRoutesShown`, in usePlanRouteList), keyed by the route's two ends: another plan, a cleared route or its ways gone put them away, a pick among them does not; the button is not drawn while the route's field is open (`routesOffered`). The first row (FplBar) is a grid of three columns, `minmax(2.25rem,1fr) auto minmax(2.25rem,1fr)`: the routes' button's slot at the start (empty without it, so the bar does not jump), the bar centred and free to shrink (`min-w-0`, its airplane's pill giving way first, navlog's pillLook), the page toggle at the end, which a bar that could not shrink had pushed off the sheet on a local flight and at 320 points; open to edit, the figures go under the cards (`RouteEditor`) and
the chips away. The Brief's findings
to act on are counted on its button in the bar (the cards' `TabCount` with its finding's
`mark`,
from `lib/verdict` through `planWords`' `findingRows`), the findings
themselves the Brief's). Both rows are laid out by the same `SheetBarRow` (`sheet/SheetHead`), so
a turn of the page moves nothing and the head's first row, and the map's
room, stay the same. The route is the row under FPL's bar (`RouteHead`),
in its one layout (the owner, 2026-11-17; decision 0047): folded, one
Base UI Button (`route/RouteSummary`, `aria-expanded` false), both ends'
idents with their names, the stops counted, a chevron in the tint; open
(`routeEditing`), a head, "Route" (the same disclosure, `aria-expanded`
true) and Done, the focus kept on the toggle and the change said by
React Aria's live announcer, over the page's airport cards
(`ProceduresRoute`, its edits `useRouteListEdit`), then `RouteEditor`:
the route's field (`RouteBox`) and the figures. Before the route is
whole there is no head: the timeline's own card (`RouteStart`'s
`EmptyRoute`, half a route's in `RouteTimeline`), the ends still to pick
as rows of it (the owner, 2026-11-18: "the empty fpl page looks a bit
different than filled one"), and the field folded away behind the box's toggle in the card's last row (no row of its own, 2026-11-23). On a phone the sheet's height drives it
(usePlanRouteList): open at the full snap point, folded at half and the
pill, never while the field has the focus (`editorFocused`); the line's
tap sets the full snap point (`openRoute`) and Done sets half
(`foldRoute`). A present position is `POSITION_NAME`, "Present
position", through `pointName` everywhere.
The Routes' chips (`route-group`, `RouteLine`: one row of
the search's pill, each way's name and time, the one flown filled; on the
map `WaysGl` draws it solid magenta and the others dotted, their chips
white at 12 points, the flown way's words in the map's blue a step
deeper for words, `map-blue-ink` (5.4:1 on the white chip; `routeWays`' `wayInk`), named and kept apart by MapLibre's collision)
under the folded route's figures. The ways are asked once, when the route's plan is in (or has failed), at its highest leg's altitude for Avoid Class B (`useRouteWays`' `planSettled`), not before it and again at it: the planner's costliest call had been made twice for every route. The toggle is drawn only on the page that is up,
so there is one in the page. The account button took the toggle's
place over the map: a glass circle the size of the 3D's in the left-hand
column (`MapControls`' `AccountCircle`), so on a bottom sheet it rides
the sheet's top through `OnSheetTop`, 8 under the 3D circle and level
with the map's buttons' group at the right; only where the sheet has its
pages (the developer's pages keep theirs in their own bar). The 3D
circle is drawn only while Settings' Extras has 3D on (`ThreeDButton`,
`lib/extras`). The radio's button, drawn only
while Extras has ATC Copilot on and Comms Assist is on (a switch of Settings' ATC page, `comms-assist-toggle`,
off by default; the owner, 2026-11-13), is then a
circle of its own over that group, as from md up, its listening pill
widening to the left across the screen less its margins (in flight its
circle grown to 60 over NRST, D→ and the arrow). Beside the side panel
the account button is the last of the right-hand column, under the
map's buttons at the bottom right. The pages
live in `MapPanel` and the toggle in each page's row, so
`MapPanel` tells it the page up and the way to turn it
(`sheet/pageToggle`), or nothing while they cannot be turned. The
sheet's sizes stand on the screen's foot again (the home indicator's
inset), the bar's 48 points and its 4-point floor given back. Each page
(`sheet/SheetPages`' `SheetPage`) is kept, inert and skipped by
`content-visibility` while the other is up (index.css's
`tab-page[data-hidden]`), so each keeps its scroller's place. The
grabber is the plain `SheetGrabber`, its box 16 points tall (the owner,
2026-11-13: "minimal space"), its 44-point hit area reaching off the
sheet's edge over the map. The account button gives way with the map's
buttons all the way up and while a card slides (index.css), where the
toggle stays in the pinned row; both go while flying. A card over the
sheet covers the row, the toggle with it, and the account button rides
the card's top. The first flight's tip (`FplTip`) points at the toggle
while it shows FPL, over it with its right edge at the toggle's; not all
the way up, where the toggle has no room over it, and not again once the
toggle has been tapped to FPL (the UI audit's B5, 2026-11-17). In a
desktop's side panel, whose toggle is at the window's top at every size,
it hangs under the toggle with its arrow up at it. The page up is the
planner's place (`usePanelView`'s `view`: the plan is FPL, the search
and the traffic are Search); the toggle picks it as a place is picked
(`pickPage`), closing whatever card is opening as it is tapped
(`lib/openCards`' `closeEveryCard`, and You). The pill is the page's one
row (the route's figures on FPL, FPL's bar with no route); the route's
figures sit at the foot on FPL alone. The Brief, the Nav Log, the Profile and the Stops are cards over
FPL (`PlanCards`, `CardLayer`), the last three kept between their
openings: built at the first, their drawers closed and their content
kept in React's `<Activity mode="hidden">` after (`CardLayer`), its
state held, so the Nav Log is not built again (0.6 s). They are mounted beside
the sheet's pages, not in FPL's (`PlanPage`): in flight the sheet draws no
pages, and the Profile card, with a dry run's controls and its figures
and Done flying at its foot, stays up while the airplane flies.

In flight (the in-flight audit, the owner's picks of 2026-11-21): flying
mode keeps the screen on by the Screen Wake Lock API
(`features/flying/useScreenAwake`), taken again as the page comes back in
sight and let go on the ground or at Done flying; Done flying's words stay
small but its target is the whole Flying row, 60 points tall, as every
control in flight is; own ship's real-GPS follow jumps once a fix when the
step is under 8 px (`lib/map/gl/camera`'s `follow`, `jumpUnderPx`), easing only larger steps,
where a frame-rate ease redrew the map 60 times a second to move it a
pixel; the dry run keeps its glide. Traffic is read against own ship's GPS
height to the nearest 10 ft, and 3D traffic's step stops while the page is
hidden.

### 3. The flight plan and route editing

**Reference.** ForeFlight Web: "Rubberbanding is fully supported on the
web", a right-click lists nearby airports and waypoints, items are added
and rearranged with performance figures updating live, and a toggle
switches between Route Editor and Navlog ([ForeFlight Web][ff-web]); a
drag of the route line ends in a pop-up offering a lat/long, a nearby
waypoint, navaid or airport ([ForeFlight rubber-band][ff-rubberband]).
SkyVector: build a route by rubber-banding with the mouse, typing in the
route field, or both, and press Enter to compute what was typed; a Routes
button lists generated, recently cleared and ATC-preferred routes
([SkyVector guide][skyvector-guide]). Google Maps' directions take places
by clicking the map, typing an address or a name, up to 9 stops in all
([Google Maps directions][gmaps-directions]).

**Structure, top to bottom.** One layout (the owner, 2026-11-17;
decision 0047), folded to read and opened to edit, as iOS's lists keep
Edit and Done.
1. Folded: the route's one line, both ends' idents over their names, the
   stops counted between, a chevron; a tap opens it. Under it the figures;
   the suggested routes behind the first row's button (RoutesToggle).
2. Open: "Route" and Done over the route as rows: each airport a card,
   its role over its ident, each point with its kind's mark and a drag
   handle; between rows, the leg's figures the engine returns; Add a Stop
   at the end. A new plan, and half a route, are the same card with no
   head (the owner, 2026-11-18): each end still to pick a row in its
   place, its role ("Departure", "Destination") in a placeholder's grey
   and a + on the tint's wash where a point's mark is, the course's
   dotted line and the hairlines as a whole route's
   (`procedures/TimelineRows`' `EndRow`); a tap asks the one search for
   it, My Location first (`useRouteListEdit`'s `pickEnd`), as a point's
   Change does. The end it has is its own row as on a whole route.
3. The route string field (typed or pasted, Enter to compute), as
   SkyVector's, under the rows, and the figures under it. Before the
   route is whole it is folded away behind the box's toggle
   (`TypeRouteButton`, `route-type-open`, the stock Toggle's `tint`
   variant: the keyboard glyph in the tint on its wash, a circle a row
   chip's size (`size.chip`, 32) centred in its 44-point row and as far
   in from the box's right edge as the rows' words are from its left
   (`TIMELINE_END`), filled in the tint while pressed), at the box's
   own bottom right in its last row: the empty route's Destination, half
   a route's last row, a whole route's Add a Stop (`RouteStart`'s
   `BoxToggle`). A tap turns the box into the field in the same place and
   height (`routeTyped`, `RouteEditor` inPlace; which way the field was opened is
   the view model's, usePlanRouteList's `typedInPlace` set by its `typeInPlace`), its words left-aligned at the box's own
   padding (16) with no ghost "Destination" after the last point, with no figures under it before the route is
   whole (the toggle changes nothing outside the box), focused in the tap so a
   phone's keyboard comes up, the toggle pressed where it was; a tap on
   it turns it back. No row of its own, and no Undo beside it: the
   toast's Undo and Cmd-Z give a cleared route back (the owner,
   2026-11-23: "the same area and not a separate entry row", "No undo
   needed next to toggle").
   The empty route has no "Open a Route File" row and takes no dropped
   .fpl or .gpx (removed, the owner, 2026-11-23: "No need for open a
   route file"); `route_file_read` stays in the engine for Android.
4. The altitude (`FL045` style, decision 0009) and the figure strip at
   the foot: Leg or Dest, Distance, ETE, Track, GPS alt (ETE only with
   an airplane; Track a dash with no course or below flying speed, the
   owner, 2026-11-21: "replace Fuel with Track", 2b759e3ce), named in short words in sentence case. The first is
   "Leg" while it shows the next stop and "Dest" once a tap shows the
   destination, as it always is on a route with no stops (the owner,
   2026-11-18). A distance in a
   summary -- the strip, the route's chips, the Profile's axis, a card's
   line, a saved flight -- is whole miles with the thousands' comma,
   "1,334 nm" (`wholeNm`); tenths are the nav log's legs' (the owner's
   list, 2026-11-17). The departure's time on its row is the tint alone ("Now",
   "Sat 18:00"), no chevron; its picker (`navlog/DepartPicker`) has Done
   at its top and Now at its start only once a time is picked, and the
   calendar is drawn on the sheet with no box of its own
   (`components/ui/calendar`), as iOS's inline date picker is. FPL's route list draws each airport as a card always, its role
   over its ident, the Nav Log's picked row's fill (`bg-foreground/8`, rounded,
   no border; `features/procedures/routeListStyle`), its runways and
   procedures opening inside it on a tap; its ident links to its card.
   One strip in every state, FPL's route row on the ground, a dry run and
   in flight, and the training page's too: `components/FigureStrip`, the
   plan's figures and their taps given it by `features/navlog`'s
   `TripFigures` (`FlightLine` until 2026-11-17), its last column "GPS
   alt" whenever own ship has a fix (`features/navlog/gpsFigure`, "—"
   with no altitude in it; 2026-11-20). The first figure sits flush with
   the strip's leading edge and the last with its trailing one, the rest
   centred in their equal columns, so the strip spans the sheet's width
   (the owner, 2026-11-20: "Why aren't we using the full width for the
   figures at the bottom?"). The figures are always
   exact and at their full size, never shrunk to fit (the owner,
   2026-11-21: a long "1,320 nm" read smaller than a short "262 nm"): the
   grid's columns are as wide as their content (`max-content`, spread
   between the first and last), and where they do not fit across at that
   size they go two by two (`useFiguresFit`, a ResizeObserver summing what
   each needs: the iPad's side panel at the owner's 19.65 px cut the ETE to
   "2h 5…", the HIG audit of 2026-11-23, H2), cut with "…" only past even
   that, where from 2026-11-17 to 2026-11-21 they were set smaller together
   to 0.7 (`FIT`, `figureRoom`, both gone) and before that measured in the
   page and the one too wide rounded ("13h 38m" read "13.6h"). In flight the head over
   the map gives the next checkpoint only while the engine's `in_flight`
   says the airplane is on the route (`on_route`), as the iPhone's
   instruments do; off it, the head is Emergency alone (`FlyingHead`).
   The Profile card sets the altitude on the side view
   ([rules.md](rules.md) section 6): the upright Slider previews the
   clearance (red within 100 ft, yellow within 1,000 ft, the engine's
   `profile_clearance`) until Set, Auto in flight; a waypoint's mark opens
   its altitude, Start At or Cross At (a Popover, a sheet on a phone); the
   Altitude Advisor list under it chooses the cruise, the plan's menu gone.
   Class B is always planned through, with its clearance (14 CFR 91.131;
   the owner, 2026-11-17): the Profile says so and offers no way round it.
   The side view also draws the DOF's obstacles along the route, a post
   from its ground to its top coloured as the ground is against the
   altitude shown, the tallest three named "1,749 (1,049)", MSL over AGL as
   the sectional prints them (the engine's `profile_obstacles`; the planner's
   route profile now sends each obstacle's AGL), and the weather already in
   the store along the same hops (`/api/route-profile/weather`,
   `wingtip.profile_weather`): each TAF station's ceiling as a dashed bar at
   it (the engine's `profile_clouds`, its base MSL), the GFS's freezing
   level every 20 nm, and the G-AIRMET icing areas crossed as bands between
   their altitudes; the Profile card's key under it says whose each is and
   for when (the TAF's issue, the GFS run and its hour, the G-AIRMET's valid
   and issue times), or that it could not be read (`ProfileHazards`).
   Terrain Hazards (the Map card's, under Layers; off, On, or In Flight to
   turn on by itself at flying speed) colour the chart's ground and the
   DOF's obstacles against the altitude, ForeFlight's Hazard Advisor: red
   within the pilot's clearance of it or above (Red Within 500, 1,000 by
   default, or 2,000 ft: 14 CFR 91.119(c), 91.119(b) and 91.177(a)(2)(ii),
   91.177(a)(2)(i)), amber 1,000 ft under that, from the GPS's height in
   flight and the plan's cruise on the ground, all the engine's
   `hazard_view`; MapLibre's color-relief layer on the terrain tiles the
   relief is drawn from, with the engine's lines fed in
   (`features/plan-map/hazard`, its own chunk, loaded only once it is on).
   A picture against one altitude, not TAWS.
5. A toast with Undo after a change that takes something away -- a
   removal, Clear Route, a route replaced whole, and no other edit
   (`toast.undo`, `hooks/planHistory`'s `observed`; the owner, 2026-11-21); and every edit -- the route, the altitude, the
   procedures and stops, the departure time, the airplane -- undone and
   redone by its own toast's Undo where it was made ("Altitude Changed",
   "Procedures Changed", `hooks/planHistory` over `lib/planUndo`) and
   Cmd-Z and Shift-Cmd-Z, the history kept in the tab's session across
   a reload (rules.md §11; the ••• menu holds no Undo or Redo since
   2026-11-21, e401f646d). Before there is
   a route there is no •••: a route just cleared comes back from Undo at
   the end of the empty route's card, before its toggle (the field's
   own while it is open, `RouteEditor`'s `onUndo`; the same
   `lib/planUndo`), till a new one is started, and half a route is
   cleared by the stock ✕ in the same place (the owner, 2026-11-18).
6. The empty route field says what it takes ("From, to, or a whole
   route"); a route typed whole is read by the engine's `route_read`
   (DCT out, item 15's speed and level group the cruise).

**What is drawn again.** FPL's view model (usePlanWorkspace) is made of
slices, one hook each, left out of the React Compiler for the first
load's size; each slice is the same object while nothing in it changes
(`useKept`, a shallow compare of its values; useDryRun's handlers made
steady with `useSteady`), and PlanWorkspace hands each part only the
slices it reads (`PlanSlices`), not the whole model. A search's
keystroke, one query's answer or the minute's clock draws again only the
parts that read what changed, where each drew the map, the sheet's pages
and FPL's cards again (the speed work, 2026-11-27; `useKept.test.tsx`
counts the commits with React's Profiler). The route list's own view
model (features/procedures' useProceduresRoute) is three hooks by concern:
the procedures' sheet and its picks (useProcedureSheet), each field's wind
and the runways picked into it (useRunwayWinds), and the rows' layout
(useRouteLayout), the fields' folds kept in fieldsOpen; a part reads its
fields by name (`RouteListSlice`).

**Stock parts.** The rows: React Aria GridList with `useDragAndDrop` and
`onReorder`, a `<Button slot="drag">` handle per typed point, keyboard
drag and screen reader announcements built in ([React Aria
GridList][ra-gridlist], [React Aria DnD][ra-dnd]): FPL's list is
`procedures/RouteGrid` (the stock audit's W3, the owner 2026-11-11), as
Favorites' rows are `SortableRows`. It is one list, drawn once its
chunk is in (`lib/lazyModule`, a store update, never a Suspense retry; kept off the first load and asked for as the page goes idle, `usePrefetchWhenIdle`, not at app start, where a route link paid for it), with its drag and
drop from its first render, as React Aria asks: never plain rows swapped
for the GridList later, which lost a press or a menu begun on them (the
owner, 2026-12-03: "replace anything we can with stock"). Only the typed points are dragged and
only between them (`getDropOperation`), the move made by `onReorder`'s
keys; where it will go is the stock `DropIndicator`, a tint line between
the rows (the owner's pick of the line over a ring round the row). My
Location starts or ends the route, never a stop: let go between two
points, the drop is refused, the list stays as it was, and its line says
"My Location can only start or end the route." in red under it
(`placeRefusal`, `useRouteListEdit`'s `refusal`; a polite status, no
toast, the owner 2026-11-18). The destination's line ends its chips with
"+ HOLD" (`HoldChip`), the hold sheet the menu's Hold… opens, the hold set
said on it as a picked procedure's name is ("Hold 270° R"). The
route box's pills are not dragged: a horizontal ListBox's options cannot
hold the pill's own picker and menu (nested interactive), so a pill is
moved by its menu's Move Up and Move Down, or by its row in FPL's list.
Each row's menu: Base UI
Menu (Direct To, Set Altitude…, Hold Here…, Add a Stop After, Move Up,
Move Down, Remove). The map's point menu: Base UI Context Menu on desktop
right-click, the point card on touch. The string: shadcn Input Group.

**Primary action.** Opening the route: a tap on its line. Adding a point:
Add a Stop (the route's field takes it at its place), the field itself,
and Fly Here / Add Stop on any card. Done folds the route; every change
is saved as it is made, with Undo in place, so Done saves nothing of its
own.

**Keyboard and hover.** The rows are a grid with one tab stop; arrows
between rows, Tab through a row's own controls (`keyboardNavigationBehavior`
"tab", so its text boxes keep their keys); Enter on a handle starts a
keyboard drag, arrows move it, Enter drops, Escape cancels ([React Aria
DnD][ra-dnd]). A finger picks a point up by a touch and hold anywhere on
its row (the row is React Aria's `draggable`, which Safari on the iPhone
and Chrome on Android lift on a long press with the system's own lift and
preview; `select-none` and no callout on the row, its text boxes still
selectable), and takes a stop it typed out by a swipe to the left
(`SwipeRow`, rules.md section 12; decision 0046). Move Up and Move
Down in each row's menu are the single-pointer alternative WCAG 2.5.7
names ([WCAG 2.5.7][wcag-257]); the APG has no drag-and-drop pattern of its
own ([APG patterns][apg-patterns]). Delete or Backspace on a focused row
removes it, with Undo in place. On desktop: hovering a row outlines its
leg on the map; hovering the route line shows a grab cursor where a drag
will insert a point; right-click opens the point menu.

**Motion.** The browser's own drag image; the row dragged dimmed and the
drop line shown where it goes, as React Aria draws them, nothing of our
own. A swipe's row follows the finger and settles on Motion's spring at
`MOTION.page` (none with Reduce Motion), its place closing up at
`MOTION.fade` as it goes; `feel("detent")` as a drag lifts (Chrome on
Android) and as a swipe crosses its full-swipe line.

**Avoid.** Dragging as the only way to add or reorder (2.5.7); a figure
worked out in the row component instead of from the engine; blocking an
edit that breaks a limit (warn, never limit); a confirm dialog for
removing a point (Undo instead, Vercel: confirm or Undo for destructive
actions, [Vercel guidelines][vercel-guidelines]).

**Sources.** [ff-web], [ff-rubberband], [skyvector-guide],
[gmaps-directions], [ra-gridlist], [ra-dnd], [wcag-257], [apg-patterns],
[vercel-guidelines].

### 4. The nav log (dense tables on desktop)

**Reference.** ForeFlight Web toggles between the Route Editor and the
Navlog ([ForeFlight Web][ff-web]); its winds-aloft figures in the navlog
need a route, a true airspeed from the airplane's profile, an altitude and
a departure time ([ForeFlight navlog winds][ff-navlog-winds]). SkyVector's
nav log is a printable PDF with winds and temperatures at every point,
top of climb and top of descent, and blank fields to write in
([SkyVector guide][skyvector-guide]). Linear's 2026 refresh kept its
information density while softening separators and dimming the sidebar
so content stands out ([Linear refresh][linear-refresh-why]).

**Structure, top to bottom.** Desktop: a sticky header row (Point, Alt,
TC/MC, Wind, MH, Dist, GS, ETE, Fuel, with the airplane-dependent columns
present only with an airplane, decision 0011); one row per leg; a totals
row at the foot; the workings of a leg open beneath it. Phone: a list of
legs, the selected row's leg grid in shorthand (memory: nav log
"compact"), the rest one line each.

**Checkpoints only when asked.** Finding checkpoints is an action after
the route is drawn, the Map card's Route Checkpoints switch (the
`waypoints` map preference, no longer More's item, e401f646d; off by default; the owner, 2026-11-18). Until it is on,
nothing finds them: the nav log, the figures, the Departure Window and
every read ahead plan the route point to point (`checkpoints` is false
unless sent, on /api/plan, /api/navlog and the Go / No-Go), no
/api/checkpoints or checkpoint notes are asked, and the course starts
only the ground under the route ahead (`app.prefetch`), never the
chart's read; `checkpoints_ready` says whether that read is kept, and
starts nothing.

**Asked once, at once.** A route's nav log is asked the moment the route
is known, with the pilot's own runways only (`features/plan/windRunways`):
the planner picks the runway into the wind at every other field itself
(`wind_runways`, the planner's `wind_picks`, the same rule over the same
report as the page's picks), so the page no longer waits about a second
for the fields' cards and its own picks, nor asks again as they come in.
A runway the wind turns afterwards, or one the pilot picks, is asked for by
name and the route planned again. The log on screen is kept while the
route is planned again for another altitude, runway or fuel in the tanks
(usePlan's `holdKey`): FPL's fuel gauges are walked on the device from its
legs and the gallons just set (the engine's `fuel_in_tanks`), so a gauge
shows its new figure at Done, not after the re-plan.

**Stock parts.** Wingtip's `NavLogView` is TanStack Table v9 over
shadcn's Table, which is what shadcn's Data Table guide uses
([shadcn Data Table][shadcn-datatable]); keep it. A native `<table>` is
what the APG recommends for a static table, with `aria-sort` on a sorted
header ([APG table][apg-table]). Make it a grid only if cells become
editable ([APG grid][apg-grid]). Column resizing on desktop, if wanted:
React Aria's `ResizableTableContainer` ([React Aria Table][ra-table]), or
TanStack's own sizing; one, not both.

**Primary action.** Print and Share in the nav log card's own Share menu
(its link, the checkpoints, then Print the nav log; the owner, 2026-11-21:
"Print navlog should be in navlog share, not in more", 741ded143). The
nav log opens from FPL's floating bar (Brief, Nav Log, More), not from the
route's ••• (decision 0029, amended by 0049).

**Keyboard and hover.** A static table needs no keys of its own
([APG table][apg-table]); a leg's Workings is a disclosure (Enter or Space,
[APG disclosure][apg-disclosure]). On desktop, a row's hover outlines its
leg on the map and shows the point's mark. Sticky headers use
`scroll-padding-top` so a focused row is never under them
([WCAG 2.4.11][wcag-2411]).

**Motion.** None but the disclosure's height (CSS `interpolate-size` is
experimental, [MDN][mdn-interpolate-size]; use Base UI's
`data-starting-style` / `data-ending-style` transitions instead,
[Base UI animation][bui-animation]).

**Explained and dated.** The phone list's MH and MC are each a tap on the
word for its meaning (`components/Explain`, rules.md §11); the log says
its winds' age over its lines ("Winds aloft 12m", `NavLogAge` on
`components/LiveAge`), greyed once stale; a leg still coming is a
placeholder shape, not a dash (`components/FigureWait`); the wind changes
and airways on its rail are words, no pills.

**Avoid.** Tabular figures in a proportional font (use `tabular-nums`);
a horizontally scrolling table on desktop; columns filled with assumed
airplane figures; a nav log that computes anything itself.

**Sources.** [ff-web], [ff-navlog-winds], [skyvector-guide],
[linear-refresh-why], [shadcn-datatable], [apg-table], [apg-grid],
[ra-table], [apg-disclosure], [wcag-2411], [mdn-interpolate-size].

### 5. Brief, Go / No-Go and Ready to Fly

**Reference.** ForeFlight's Graphical Briefing turns the standard text
briefing into a visual one and is said to suit a full desktop view
([ForeFlight Web][ff-web]); only a briefing started from Flights' Briefing
button is kept as the record for 14 CFR 91.103, for 120 days
([ForeFlight briefing record][ff-brief-record]). Vercel's guidelines: every
screen offers a next step, and the empty, sparse, dense and error states
are designed ([Vercel guidelines][vercel-guidelines]).

**Structure, top to bottom** (decision 0012, verdict first; made less
cluttered at the owner's word, 2026-11-16, "How do we make brief less
cluttered?" then "Do it"; one grouped list at his pick of option A,
2026-11-19, so the Brief reads as Settings and FPL's timeline do; the
Brief audit's option 2, 2026-11-21: the findings straight under the
verdict, then the Adverse Conditions, When to go at the foot).
1. The head: "Brief", as the Nav Log and the Profile are named (the
   owner, 2026-11-19: "Title of brief should just say Brief like Navlog
   and others"), and under it one line, the route by its idents, the
   altitude, when and the airplane. The verdict, as the engine words it,
   a pill under that line in the pinned head (`VerdictPill`, `CardHead`'s
   `below`), in sight on every page of the Brief but not at the pill,
   where the card is its one title row; Preflight no longer says it again
   over its checks. Nothing between it and the findings: the verdict's
   three actions come first (decision 0012).
2. Grouped lists (`ListGroup`, a hairline between rows, no shadowed
   cards), each row opening its page:
   - at most three findings first, each two rows at most, the finding
     alone (the engine's `gonogo_glance_lines`' `lead`, the risk in plain
     words, "High risk, 16 points on the PAVE and IMSAFE checklist");
     under its tap what to do first (`action`), then why it matters with
     its rule, the reports as sent and the way to its page. The rest of
     the findings folded into one row after them. No "nothing to fix"
     row: the verdict says the rest is fine. At their end one caution
     row (`CautionRow`) for what could not be checked (aviationweather.gov
     not answering) and FAA data past its cycle, where either;
   - **Adverse Conditions**, a group of its own, only where there is
     any: at most three rows, a TFR the route goes through, then the
     Convective SIGMETs and SIGMETs, the CWAs, the urgent pilot reports
     and the G-AIRMETs met on the route while the airplane is there,
     each with its legs and its time (in force at, until, reported), in
     the engine's order (`gonogo_adverse_rows`; AIM 7-1-5(b)(1), 7-1-6,
     7-1-18; 14 CFR 91.137-91.145), each opening its section, and "N
     more on the route" past three. The parts of the flight are then
     titled "The Flight";
   - Before You Go, its value what is left to do on the device ("4 to
     do", Ready to Fly's count, the engine's `ready_to_fly` items not
     done), with an airplane its fuel beyond the reserve ("Beyond
     reserve": over the fuel the flight needs and its 14 CFR 91.151(a)
     or 91.167(a) reserve, where "Fuel spare" was no pilot's term) and
     its loading under it; it opens Preflight;
   - Depart with its time, Arrive with its field, each with its runway,
     takeoff or landing over 50 ft and first frequency, and En Route
     with its time and its three figures: "Lowest ceiling", the lowest
     any TAF near the route forecasts over the flight, not a ceiling
     now; visibility; and "Most headwind", the route's strongest, the
     engine's `route_headwind` over every leg (the wind's component
     along each leg's true course, "None" with tailwinds all the way),
     where "Wind aloft" was the first stretch's alone (the Brief audit
     of 2026-11-21); only the figures each has, no dashes where there is no
     airplane or runway, no copy of the weather finding's line in En
     Route;
   - NOTAMs, its value "3 that matter, 44 more", opening Preflight at
     its NOTAMs (the overview's `onOpen` names the section, PanelTabs
     scrolls to it).
3. When to go (signed in only) under the list, the "when" after the
   "whether", then the flight watch and the instructor's note.

**Preflight** uses the same grouped rows: Checks (the Go / No-Go's seven
in the engine's order, then the alternates (Arrive's Alternate under IFR,
a divert from any leg under VFR), the NOTAMs, which open this page's own
with 1800wxbrief.com at their foot, and ATC delays on fly.faa.gov), "N of
10 looked at" at its title's right;
then Ready to Fly, the engine's line, at most three actions that fix in
place and every check with its source, the next FAA cycle under it; then
the NOTAMs that matter, laid open (§6); then the folds (the
airspace, the risk, the loading, the flight plan, the passengers, the
checklists), which the checks' rows open. Option A's TFR and Risk as
cards of their own, in place of their folds, is still to come.

**Stock parts.** Base UI Accordion for the folded detail (its keyboard
follows the APG since 1.6, [Base UI releases][bui-releases]); the app's
grouped list on shadcn's Item (`components/GroupedList`) for every row,
Ready to Fly's checks too, and Badge; `alert` role
only for a change that appears while the pilot reads (a new TFR), never
for the verdict at load ([APG alert][apg-alert]). On desktop the Brief
opens in the side panel at full height.

**Primary action.** The first of the three actions, as a filled button
under the verdict. Ready to Fly's primary is the next unchecked item.

**Keyboard and hover.** Alt+B opens the Brief (WCAG 2.1.4); Tab
through the list's rows, then the actions. A row's hover on desktop
outlines what it refers to on the map (a TFR, a field).

**Motion.** The verdict appears with no animation; folded detail opens
with its height.

**Avoid.** A verdict that blocks planning (warn, never limit); auto
dismissing an alert (the APG warns against it, [APG alert][apg-alert]);
footnotes explaining the verdict (decision 0019); a figure the engine did
not give; "no NOTAMs" (decision 0023: "none heard since").

**Sources.** [ff-web], [ff-brief-record], [vercel-guidelines],
[bui-releases], [apg-alert].

**Weight and balance.** The Brief's Weight & Balance (`WeightBalanceSection`)
is the loading editor: the airplane's empty weight and arm, each station
of its POH's loading, the fuel in gallons and its grade, then the takeoff
and landing conditions and the envelope graph (`EnvelopeChart`), each
the engine's (`gonogo_balance`). The grade is a menu (`PullDown`). Its
first choice is the POH's own weight a gallon, which counts until the
pilot picks a grade; then come the engine's grades, each with its
gallon's standard weight (`fuel_grades`, FAA-H-8083-1B: avgas 6, Jet A
6.8). The pick is sent as the load's `fuel_grade` and the engine
chooses (the grade picked, then the POH's figure, then the airplane's
grade's standard weight), one rule for the web and both phones. An
airplane with no loading asks for it in place (`AskFigure`),
with no airplane assumed.

### 6. NOTAMs

**Reference.** ForeFlight 18.6 (July 2026) filters NOTAMs by category,
source and activation time, sorts by category, recency and effective
time, pins NOTAMs to the top and collapses less important ones (described
for the mobile Airports view); its translated NOTAMs appear in ForeFlight
Web too ([ForeFlight 18.6][ff-186]). Windy v49 shows NOTAMs raw and
decoded and lets them be marked read ([Windy v49][windy-v49]).

**Structure, top to bottom.** The coverage line ("none heard since …"
when empty, decision 0023; under the list, "NOTAMs heard since 19 Oct
2026, not a full set" in the caution's ink until the planner holds every
NOTAM in force, decision 0059, and the airport card says the same under
its list); a filter row (category, active now / later,
read); the ranked list (`features/notamRanking`), each NOTAM's plain
words first and its raw text as sent beneath, folded; pinned first.

**On the airport card** (the Info tab, `place/PlaceNotams`): the
engine's first three in its order (`notams_ranked`), as every list on
the card shows three, how many in all at the title's right, and the
title, "NOTAMs ›", the way to every one on a card over it with the same
rows. Each row is the engine's reading (`notam_read`, the owner
2026-11-11: "can we decipher them better?"): its keyword as a heading
(Runway, Obstacle, Instrument approach, Temporary flight restriction
...), its words with the FAA's contractions written out (FAA JO 7340.2;
JO 7930.2 TBL 3-3-1) and its codes kept ("Runway 27 PAPI out of
service."), heights MSL unless AGL is stated ("1,047 ft MSL (210 ft above
ground)", JO 7930.2 4-2-1); its window in UTC, as the NOTAM gives it,
with an estimated end or a permanent one said, and in the device's own
time with its zone named; and "As Sent" folded. A word the engine does
not know stays as written.

**The airport card's Lights** (the Info tab, `place/PlaceLights`) read
the same way, by the planner (the engine's `lighting_read`, the owner
2026-11-11: "Also decode the lights information"): a row a system its
Chart Supplement remark names, its name in AIM 2-1 with the legend's
code as the title ("Approach lights (MALSR)", "Runway edge lights, high
intensity (HIRL)"), its runways under it, and how it is turned on
("Key the mic on CTAF when the tower is closed", "Preset low, sunset to
sunrise; key the mic on CTAF for more", "On all the time"); a sentence
the engine could not read in full a row of its words, never a guess;
the first three, "Lights ›" opening the rest; the Keying row where the
remarks give no count of their own (7 high, 5 medium, 3 low, AIM
2-1-8); and the remarks "As Written" folded.

**Stock parts.** Filters: Base UI Toggle Group or a Menu with checkbox
items (menus, not sliders); the list: shadcn Item rows; the raw text:
Base UI Collapsible; Pin and Mark Read in each row's Menu.

**Primary action.** None per screen; per NOTAM, its row's menu.

**Keyboard and hover.** Filters are a toolbar (one tab stop, arrows,
[APG toolbar][apg-toolbar]); the list a plain list of disclosures. On
desktop, a NOTAM's hover outlines its area or runway on the map.

**Motion.** None beyond the disclosure.

**Avoid.** Rewriting the raw text (raw reports stay as sent); hiding a
NOTAM because it ranks low (collapse, never drop); a red banner for every
NOTAM.

**Sources.** [ff-186], [windy-v49], [apg-toolbar].

### 7. Weather and the radar loop

**Reference.** The FAA's GFA puts the time slider along the bottom with
the valid time in UTC above it, moved by click, drag, arrow buttons and
keys, with a Now button at its end; its radar loop is the latest image
and the previous four, toggled by the middle button; overlays are chosen
from a layer button at the top right ([GFA help][gfa-help]). Windy's staff
document ← and → stepping the timeline and ↑ and ↓ switching layers
([Windy shortcuts][windy-keys]); its radar timeline runs observed frames,
then about an hour of extrapolated nowcast shown in red, as two loops
([Windy radar][windy-radar]). Windy's own layout (layers on the right, the
bar's look) could not be confirmed from windy.com.

**Structure, top to bottom.** The map's layers in the Map menu (one home);
on the map, the loop bar at the foot above the sheet's pill: play/pause,
the scrubber with the frame's time (UTC and local), Now. Observed frames
and forecast frames look different on the bar, as Windy's red nowcast
does. The model weather's layer (deck.gl and weatherlayers-gl, about
960 KB) is a chunk of its own, asked for as the Weather menu opens
(`weather-flow/flowChunk`), so a field picked there draws without first
fetching and parsing it.

**Stock parts.** Play/Pause: shadcn Toggle (`aria-pressed`); the
scrubber: Base UI Slider (a playback position, not a setting, so decision
0017 does not apply); speed: a Menu or segmented control (decision 0017);
the bar: Base UI Toolbar. Wingtip's `features/weather-loop/LoopBar.tsx` is
the place.

**Primary action.** Play/Pause, at the bar's left.

**Keyboard and hover.** ← and → step a frame (Windy, GFA), Home goes to
the first frame, End and the Now button to now; Space toggles play while
the bar has focus. The slider follows the APG slider keys
([APG slider][apg-slider]); tapping the track sets the frame (WCAG 2.5.7).
On desktop, hovering the scrubber shows that frame's time, while its
tiles still load as well as after, as its keys and taps do.

**Motion.** The loop never autoplays under reduced motion, and it stops
by itself after one pass otherwise; any loop longer than 5 s has a pause,
and resuming goes to the newest frame ([WCAG 2.2.2][wcag-222]).

**Avoid.** A loop that plays on open with reduced motion on; a scrubber
that hides which frames are forecast; times without a zone; the slider as
the speed control.

**Sources.** [gfa-help], [windy-keys], [windy-radar], [apg-slider],
[wcag-222], [wcag-257].

#### Airport weather marks on the map (2026-11-10)

On the map, the owner's pick of 2026-11-10, and since 2026-11-14 (option I
of <https://claude.ai/artifact/V1d9RDbmY1aczc4LfXed7a>) every field wears
the planner's one airport mark (`airportMarkSvg`, rules.md §5): the ring
in its surface airspace's chart code, its flight category the disc in the
middle, sized by the engine's `field_mark_rank` step (O'Hare 1.5
times an ordinary towered field), one GL picture per variant
(`lib/map/gl/airportIcons`). Its ident beside it is capped by zoom
(`design/map-style.json`'s `airportIdentFar`): a towered field's wherever it is
drawn, from 5, and the long hard runways' fields, whose marks come in at
7, named from 8 with every field (rules.md, "What is drawn from which
zoom"; the speed audit of 2026-11-21, finding 8). From
zoom 10 in, a station model adds the wind barb (the engine's `wind_barb`, asked for every field at once as `wind_marks`:
flags, barbs and half-barbs to the nearest 5 kt, a circle for calm,
FAA-H-8083-28A 25.2.3.4.5) and two lines, the visibility with its weather
("2 SM BR") and the ceiling with its cover ("OVC 008", "VV 002", from the
planner's `ceiling_cover`). At any zoom an arrow shows the way the wind
blows, with "18G26", where the engine's `wind_arrow` gives one (10 kt or
more, or gusting); it is red only where the field's `least_crosswind` is
more than the picked airplane's demonstrated crosswind (its POH's, on
`/api/aircraft-profiles`), and never red with no airplane or no figure. An
amber ↓ marks a plan's field whose TAF for the pilot's time there is worse
than its METAR now (`weather_worse`). The weather comes on the map's own
`/api/airports/in-view` answer (`weather`), the same for every app; the
shared fixture is `apps/web/src/lib/fixtures/airportWeatherMarks.json`. A
screen reader says each field's category and wind ("KJVL, IFR, wind 220
at 18 gusting 26"). Settings' Airport Weather is one pull-down (`PullDown`, Base UI's Select,
`airport-weather-look`) of Flight Category, With Wind (the default) and
Station Model (`lib/map/marks/airportWeatherPrefs`); the getting-worse
badge is always drawn (the owner, 2026-11-13).

### 8. The emergency assistant

**Reference.** No reference app's emergency screen could be verified from
its own pages; the pattern comes from the standards. The APG's modal
dialog puts first focus on a static title (`tabindex="-1"`) for long
content and on the least destructive action for an irreversible step
([APG dialog][apg-dialog]); an `alertdialog` is only for an interruption
that needs an answer ([APG alertdialog][apg-alertdialog]).

**Structure, top to bottom.** Title (Emergency, the card's name as drawn; its screen is "Emergency Assistant" in design/screens.json, its short label "Emergency"); 7700 and 121.5
as large copyable figures; the nearest fields with bearing, distance and
the engine's glide reach, nearest first, each row with the engine's
reasons (its runway, its flight category) and the field's reported
visibility as the METAR gives it ("Visibility 3 sm", "10+ sm" for a
more-than report; nothing where the report has none, never a guess); the picked airplane's emergency
checklist (or "No airplane picked", with the generic actions the engine
gives); the guidance list.

**Stock parts.** The one full-screen card of the one card rule (the
owner, 2026-11-10): a `SheetCard` in the map's sheet all the way up, the
side panel's full height on a desktop, over the search, its ✕ at the top
right. shadcn Item rows for fields, `FrequencyButton`,
`EmergencyChecklist`. No modal and nothing dimmed: the line to the field
picked is on the map, beside it on a desktop and under the sheet let
down on a phone (it was a dimmed sheet on a phone before).

**Primary action.** Direct To on the nearest field's row, first and
filled.

**Keyboard and hover.** Opens from the search ("emergency") and the
Airplane screen's Emergency row; no map button (decision 0010). Focus goes
to the title; Tab reaches Direct To next.

**Motion.** None: it opens at once, whatever the motion setting.

**Avoid.** A confirm step before Direct To; a toast; a spinner where the
nearest fields could already be shown from what is held.

**Sources.** [apg-dialog], [apg-alertdialog].

### 9. The logbook

**Reference.** ForeFlight Web opens its Logbook from the left-hand menu;
it has a Reports tab with a time filter at the upper right and an Export
tab for CSV ([ForeFlight logbook reports][ff-logbook-reports],
[ForeFlight logbook export][ff-logbook-export]). Notion opens a database
row in a side peek on the right ([Notion views][notion-views]).

**Structure, top to bottom.** Currency at the top (as the engine words it,
once #482 lands); Add Entry; the entries (desktop: a table with sticky
header, date, route, airplane, total, landings, remarks; phone: a list);
an entry opens as a card (side panel on desktop, sheet card on phone);
Export in the screen's •••.

**Stock parts.** shadcn Data Table (TanStack Table) on desktop, Item rows
on phone; one button a date, opening React Aria's calendar, as iOS's compact date picker (`components/ui/date-field.tsx`);
Base UI Number Field for times; shadcn Field for labels and errors.

**Primary action.** Add Entry, at the top right of the screen's head.

**Keyboard and hover.** The table follows the APG table; sorting by a
header sets `aria-sort` ([APG table][apg-table]). Linear's Space-to-peek
([Linear views][linear-views]) fits a focused row on desktop. Errors sit
by their field and focus moves to the first on save; fields the pilot
already gave are filled in (WCAG 3.3.7, [WCAG 2.2][wcag22]).

**Motion.** None beyond the card's arrival.

**Avoid.** Currency worked out in the component; disabling Save in
advance (Vercel: submit is not disabled in advance,
[Vercel guidelines][vercel-guidelines]); losing an unsaved entry without
a warning.

**Sources.** [ff-logbook-reports], [ff-logbook-export], [notion-views],
[linear-views], [apg-table], [wcag22], [vercel-guidelines].

### 10. The coach

**Reference.** No leading app's training coach could be verified; the
coach follows the Brief's verdict-first shape (decision 0012).

**Structure, top to bottom (proposed).** What to practise next (one line and Start);
the lessons assigned (by an instructor) and suggested; the drill in
progress; the debrief of the last.

**Stock parts.** shadcn Card and Item; Base UI Progress for a lesson's
steps; Base UI Radio Group for quiz answers.

**Primary action.** Start (or Continue), filled, at the top.

**Keyboard and hover.** Radio Group arrows for answers; Enter submits.
A status line announces each new step without taking focus (WCAG 4.1.3).

**Motion.** A new step appears with no animation.

**Avoid.** A chat-bubble layout for teaching; a score that blocks the next
lesson.

**Sources.** [wcag22].

### 11. The dry run and the forecast run

**Reference.** The same playback as the radar loop: Windy steps time with
← and → ([Windy shortcuts][windy-keys]); the GFA's slider runs along the
bottom with a Now button ([GFA help][gfa-help]).

**Structure, top to bottom.** On the map, the airplane on the route; at
the foot, the run's bar (play/pause, the scrubber over the flight's time,
the speed menu); in the panel, the point flying to and the figures the
engine gives for that moment (`DryRunPanel`, `ForecastStrip`). The dry run
flies on from a stop at once (memory: dry run, no ground wait). Its Dry run
button is dimmed until every leg of the nav log is in, and a run is flown
again only from a log whole again: while the checkpoints' log streams in
after the route as entered, the run already playing goes on
(`useDryRun`), so the next checkpoint over the map never goes blank.

**Stock parts.** As the radar loop's bar: Toggle, Base UI Slider, Menu
for speed, Toolbar.

**Primary action.** Play/Pause, at the bar's left.

**Keyboard and hover.** ←/→ step, Home/End to the start and the end,
Space while the bar has focus. On desktop, hovering the route shows the
time over that point.

**Motion.** The airplane moves by transform; under reduced motion it
steps leg by leg instead of gliding. It never starts by itself
([WCAG 2.2.2][wcag-222]).

**Avoid.** Two playback bars of different shapes for the loop and the
runs; figures for a run computed in the view.

**Sources.** [windy-keys], [gfa-help], [wcag-222].

### 12. ATC and the clearance

**Reference.** No reference app's clearance reader could be verified.
The pattern is a form that reads what is spoken or typed, with the
standards' status messages (WCAG 4.1.3) and the APG's dialog only where a
step must be confirmed.

**Structure, top to bottom.** Comms assist's pill (the radio's mark,
"Listening to the radio…", then "Heard: " with the words and the chips)
when the radio is heard once; never the mic's look, which is Ask by
voice's (features/voice: a Base UI Toggle pressed while it listens, the
words typed into its field; the owner's split, 2026-11-10); the clearance as
the engine reads it, element by element (limit, route, altitude,
frequency, transponder code); the read-back text; Use This Route.

**Stock parts.** `ClearanceCard`, shadcn Textarea and Field for typed
input, `FrequencyButton`.

**Primary action.** Use This Route, filled, under the clearance.

**Keyboard and hover.** Typing works as well as speaking; Enter in the
field reads it (⌘Enter for a new line is not needed: it is one line).
New words are a polite live region.

**Motion.** None.

**Avoid.** A toast for a misread element (show it on the element); the
mic as the only way in.

**Sources.** [wcag22].

### 13. Account and settings

**Reference.** Vercel's guidelines: never block paste, inputs at 16 px or
more on phones, warn before leaving unsaved changes
([Vercel guidelines][vercel-guidelines]). WCAG 3.3.8: no sign-in step
may need a cognitive test such as remembering a password unless there is
an alternative or help ([WCAG 2.2][wcag22]).

**Structure, top to bottom.** A tap on the account button (the avatar
at the search row's end, beside the field, as on iOS and Android) opens
You (`PilotPanel`, `lib/openSettings` `openYou`; the owner's option A,
2026-11-13, [rules.md](rules.md) §8), as Apple Maps' avatar opens yours:
a centred avatar (the pilot's photo or their initials, `AccountFace`) and
the name, a tap on them Pilot Details (not a row, the owner 2026-11-20),
headed by the avatar with Choose Photo and Remove Photo (`AvatarPhoto`,
`useAvatarPhoto`: a hidden file input the stock Button opens, the photo
cropped and scaled on a canvas by `squarePhoto` before it is sent), with the account's menu
(signing in and out, the mode, a copy of the data, deleting the
account), then Airplanes (the checklists inside), Flights, Logbook,
Minimums, Documents (§13a), Training (Coach, and Practice while Extras has Training Tools
on), the Emergency Assistant and Settings. Settings (`features/settings`)
is one page pushed over You (`ConsolePages`): Map, In Flight
(Alerts; ATC), Extras (`ExtrasGroup`: ATC Copilot,
Model Weather, 3D and Training Tools, a Base UI Switch each with its
one line, all off to start; `lib/extras`, rules.md §8), Data and Help & About (Guide, Status, Log, About,
Sources, the legal links); `openSettings` is the one way in, and the Map
card's gear opens it at its Map group with the card raised. The map's
layers are the Map card's, which the map's own Map button opens over the
search (§15a). Sign-in by an emailed code or link.

**Stock parts.** Base UI Menu (the page's Account menu); Base UI OTP Field for an
emailed code (stable since 1.6, [Base UI releases][bui-releases]); shadcn
Field; Base UI Switch for on/off; Select or Toggle Group for discrete
choices (decision 0017).

**Primary action.** Per screen; Sign In in the Account menu when
signed out.

**Keyboard and hover.** The APG menu button and menu: Enter, Space or Down
open on the first item, typeahead, Home/End, Escape back to the button
([APG menu button][apg-menubutton], [APG menu][apg-menu]).

**Motion.** The menu's fade, 150 ms; none under reduced motion.

**Avoid.** A password-only sign-in; a code field that blocks paste; a
second home for a control that already has one.

**Sources.** [vercel-guidelines], [wcag22], [bui-releases],
[apg-menubutton], [apg-menu].

### 13a. The documents library and its reader

**What it is.** ForeFlight's Documents for the web (the owner, 2026-11-21:
"Do we support document library/reader like ForeFlight does?"; decision
0057). You's Documents row (`features/documents`, `DocumentsPage`) lists,
in order: Your Documents, the pilot's own PDFs (the POH, checklists,
insurance, club rules), added from the device's files with React Aria's
`FileTrigger` and kept in IndexedDB (`idb-keyval`, `deviceFiles`), never
sent anywhere; then the FAA's shelf by its groups, Regulations (14 CFR
parts 1, 43, 61, 68, 91, 97, 99 and 135, and 49 CFR 830, from the
eCFR), AIM, Handbooks (PHAK, AFH, IFH, Instrument Procedures, Aviation
Weather, Risk Management), Advisory Circulars and Charts (the Chart
Users' Guide). Each row has its edition and date ("FAA-H-8083-25C · 3 Nov
2026", "eCFR · 10 Nov 2026") and, at its end, Keep for the Air (the
download glyph, its size in its name; kept, a tinted check that takes it
off). Last comes a field's Chart Supplement: its ident typed, its entry
opened in the chart viewer the airport card uses (`FaaChart`). The FAA
and the eCFR are credited once, as a row of Settings' Sources.

**Kept current, and offline.** The planner fetches the shelf
(`wingtip.library`, once a day) and the page reads it through the
generated client (`/api/library`). A document kept for the air is the
whole file in IndexedDB, in its edition. When the shelf names a newer
edition, the page fetches and keeps it again in the old one's place, so
what is on board is the edition in force. With no signal the page lists
what is kept, as it was kept. The service worker leaves the books alone
(`LIBRARY_BOOKS`, NetworkOnly). It would otherwise download a whole
handbook behind the reader's first look at its length. The reader's code
and pdf.js's worker are precached with the app, so a kept document opens
in the air.

**The reader.** One full-screen viewer (`Reader`, in `FullScreenViewer`
as the FAA's charts are), opened by the address's `doc` key
(`ReaderHost`): `aim@7-1-5`, `cfr-14-91@91.155`, `phak@p42`,
`own:<id>`. So a cite tapped, a library row, a bookmark and a shared link
are one address, and Back closes it. A reload, which otherwise starts
clean (`features/shell/freshLoad`), keeps the document open, by its name
alone, so it opens on the page it was left at (item 113). Under the title is a search of its
text and four buttons: Contents (the outline and the bookmarks, one
segmented control), Bookmark This Page, Invert Colors (white on black,
following the dark appearance until the pilot picks) and Share This Page
(a link to the page, the platform's share sheet or copied; none for the
pilot's own). A PDF is Mozilla's pdf.js and its own viewer (`PdfBody`:
`PDFViewer`, `PDFLinkService`, `PDFFindController`), read a range at a
time from the planner or whole from the device. Its find highlights in
place with previous and next. A pinch, and a trackpad's, zooms about the
fingers by pdf.js's `updateScale`, as Firefox's viewer does. A CFR part
is text in the app's own type (`TextBody`), each section's heading an
anchor, its find a list of every place found. The page left at is kept
per document (`readerPlaces`), and a document opens there again.

**Every cited rule a tap.** `Cited` shows a text with each cite in it as
a link (the Brief's "Why it matters" and its cite, a Class B, C or D's
entry rules). Where each rule lives is the engine's (`citations`, in
wingtip-wording's `cite.rs`): "14 CFR 91.155" opens Part 91 at § 91.155,
"AIM 7-1-5" the AIM at its paragraph, found in the PDF's outline or by
its heading's words. A cite links only where the shelf holds the
document in an edition. Elsewhere, and until the engine and the shelf
are in, it is words.

**Markup and notes.** ForeFlight's markup, the owner's ask of
2026-11-21 ("Ok just go maximum output"). A PDF's Markup button (the
pencil, beside Invert Colors) puts out the markup bar where the iPad's
layout puts tools (item 113): from the regular width (660, an iPad) in
the reader's head under its search and buttons, as Preview and Files put
their markup tools under the title bar, clear of the hand resting on the
page; at the compact width (an iPhone, an iPad's 1/3) floating at the
pages' foot, as PencilKit's tool picker does on an iPhone (`MarkupBar`,
its view model `useMarkup`): the Highlighter, the Pen and
the Eraser (a toggle group), the ink (a menu of four each, from
design/tokens.json's own `color.markup` group),
Undo (and Redo from `sm` up), a picked highlight's Add Note (a popover
with its words over the note) and Share Marked-Up Page. The marks are
pdf.js's own annotation editors (`pdfMarkup`): its highlight, made by
picking words, and its ink, drawn with a finger, a pencil or a mouse,
each stroke its own mark so Undo and the eraser take one at a time. The
eraser is ours, as pdf.js has none: it takes each mark within a
fingertip of where it passes (along a stroke, not anywhere in its box),
through pdf.js's own Delete so Undo puts it back. Palm rejection: pdf.js
already ignores another kind of touch while a pencil draws; once a
pencil has drawn here a finger scrolls and zooms and draws nothing, as
iPadOS's "Only Draw with Apple Pencil" (a hand button in the bar turns
it off, shown once a pencil has been seen). With the pen or the eraser
in hand two fingers scroll the pages, as in Notes: pdf.js's drawing
layer takes every touch, so the reader scrolls by the fingers' middle
(`markup`'s `twoFingerScroll`), and from a second finger down until all
are lifted nothing is drawn. Every mark is tied to its
page and kept on the device in IndexedDB beside the kept PDFs
(`deviceFiles`' `marks/<doc>@<edition>`, an edition's pages being its
own), never sent, and given back to pdf.js as its own copied marks
before the pages are drawn. The words a highlight picked and its note
are kept beside it (`markup`), known again by its page and box. The
contents' third segment, Notes, lists every highlight and note page by
page, each opening its page. Share Marked-Up Page draws the page in
view with its marks flattened in, by pdf.js's own print rendering
(`AnnotationMode.ENABLE_STORAGE`), and shares the picture with the
page's notes as its words, or saves it where the browser shares no
files. A CFR part's text has no markup (it is the app's own type, not
a PDF).

**Stock parts.** pdfjs-dist 6.5.438 and its viewer (Apache-2.0),
loaded with the first PDF opened (about 0.5 MB of script and the 1.3 MB
worker, none of it on the first load); idb-keyval 6.3.0 (Apache-2.0);
React Aria's FileTrigger and SearchField; Base UI's Dialog (the viewer),
Toast (Delete's Undo) and Menu (a row's •••, `RowMenu`); for markup,
pdf.js's own annotation editor layer (`AnnotationEditorUIManager`, its
HIGHLIGHT and INK modes, undo and serialization), Base UI's Toggle
Group, Menu and Popover, and no new dependency.

**Avoid.** A copy of a rule's citation typed into a screen: ask
`citations`. A pilot's own document sent to the server: there is no sync
yet, and any sync would go through the gateway's records and the privacy
inventory first. A second home for a document control.

### 13b. The scratchpad

**What it is.** ForeFlight's Scratchpads for the web (the market-gap
report's item 5, 2026-11-21; the owner: "Primary app users are on
iPad"). You's Scratchpad row (`features/scratchpad`, `ScratchpadPage`)
lists this flight's pages first, under "This flight · C81 → KOSH", then
the rest under Earlier, each a row with its template and when it was
last written that opens the page. New Page is a menu of the templates:
Blank, Clearance (CRAFT: clearance limit, route, altitude, frequency,
transponder, the items AIM 4-4-3 says a clearance holds), ATIS
(information, wind, altimeter, runway, remarks) and Takeoff & Landing
(runway, wind, altimeter, temperature, and the ground roll and the
distance over 50 ft each way). The templates are words only: the pilot
writes in what they were told or worked out, and no figure is filled in.

**Ink and boxes.** A page is its template's boxes, the stock `Input`, and
the ink under them. On an iPad Safari's Scribble turns an Apple Pencil's
writing in a box to text. The ink takes an Apple Pencil, a finger or a
mouse through Pointer Events, captured so that a stroke leaving the page
still ends. Its stroke is perfect-freehand's (MIT, the one tldraw draws),
with the pen's pressure, or pressure simulated for a finger. Palm
rejection follows PencilKit's drawing policy: once a pen has written, a
finger or a resting palm does not, and a second finger never inks.
Undo takes back the last stroke, Clear Ink takes the ink, and Delete
Page has its Undo in the toast. The strokes are kept in the page's own
units, so they draw the same at any width.

**Kept on the device, with the flight.** Every page is in IndexedDB
(`idb-keyval`, its own store, `padStore`) and never sent anywhere. Each
page keeps the route's departure and destination as the address had them
when it was started. The boxes are kept once the typing rests, and the
ink at once.

### 13c. The runway proximity advisor and own ship on the airport diagram

**What it is.** The airport card's Airport diagram full screen
(`features/runway-advisor`, `AdvisedDiagram`, DiagramRow's `viewer`) has
the airplane on it, as the phones' DiagramOwnShipView does. The d-TPP's
PDF is read with pdf.js for its words and where each is drawn
(`diagramText`). The engine fits the page to its own latitude and
longitude labels (`diagram_graticule`), places each fix
(`diagram_point`) and finds the hot spots by their labels
(`diagram_hot_spots`), which are ringed in the chart's caution colour as
a layer of the page's map. Own ship follows AC 120-76D 11.17.2. It is a
circle where there is no track, and it is gone once the fix is 3 s old or
worse than 30 m (`diagram_fix_usable`), checked every second so that it
never freezes.

**What it says.** Over the page is the engine's `runway_proximity`
answer, "On runway 27", "Approaching runway 9-27" and "Hold short line in
about 150 ft", with a hot spot within 500 ft. Below the pattern it says
"Approaching runway 27" when lined up. When the answer's `key` changes,
it is said aloud where the Map menu's Speak Alerts is on. Under it is the
note on why the airplane is not drawn, where it is not, and the FAA's
credit with "Planning aid, not for navigation" (AC 120-74B; AC 120-76D
11.17.1). The browser's height is above the ellipsoid, about 100 ft under
MSL in the contiguous US, so the advisor reads the airplane lower, which
keeps the surface's prompts on.

**The PDF.** The browser may not read aeronav.faa.gov's PDF, which sends
no CORS headers, so the page asks the planner for its copy
(`faaChartPdfUrl`). The planner does not serve it yet (TODO(planner)).
Until it does, the diagram shows without the airplane and says so.

### 14. The welcome

A welcome sheet again, the owner's option A (2026-11-13: "highlight that
it's a simple app with search like Apple/Google and a plan page like an
EFB that can be easily accessed"), where the 2026-11-11 word had left none.
The first time the planner opens with no route on a device
(`features/first-flight/FirstFlight`, `useFirstFlight`, kept in
`lib/firstRunTips`), Apple's welcome layout in the app's modal sheet
(`WelcomeSheet`: the stock Drawer on a phone, the stock Dialog from `md`
up, solid): "Welcome to Wingtip Maps", three rows (Search, like Maps; FPL,
like your EFB; FAA charts that move like Maps), Theme and Appearance as
two tiles, the Map card's Look's own (`components/lookPicks`' `ThemeTile` and `AppearanceTile`, the layers' `LayerMenuTile`; 2026-11-17, where the welcome had tiles of its own), applied
as they are picked, the sheet and the map changing behind it; the owner,
2026-11-13), and at its foot Apple's permission priming (the owner,
2026-11-13): with the browser's question still to come, Turn On Location
(asked at the tap, never on load) and Later, each going on to the map;
allowed already, Let's Go Flying alone; refused before, the same two,
Turn On Location asking again and, refused once more with no question,
how to allow it in the browser's settings under it, the welcome kept. Each, a swipe down or a tap beside
the sheet goes on to the map with the one search ready: Search up
at half (rule 11),
its field asking for the destination (`useSearchPick`, as the route's own
pickers ask) but not focused, so no keyboard jumps up until the pilot taps
it; no field of its own. The airport picked is planned to from own ship's
nearest field, else the last
departure or Home, else the search asks for the departure. FPL comes up
and one tip (`FplTip`, the stock Popover anchored to the FPL tab with its
arrow) says the flight plan lives there, once. Settings' Guide, Show First
Flight Again, brings both back. The airplane is picked when it is needed,
never assumed (decision 0011).

### 15. Installable web app specifics

**What the platforms ask today.**
- Chrome installs with a `name` or `short_name`, 192 and 512 px icons, a
  `start_url`, a `display` of standalone (or fullscreen, minimal-ui,
  window-controls-overlay), HTTPS, and some use of the page
  ([web.dev install criteria][webdev-install]).
- `screenshots` (with `form_factor` wide or narrow) and a `description`
  give Chrome's richer install dialog ([web.dev richer install
  UI][webdev-richer-install]).
- Safari 26: every site added to the Home Screen opens as a web app by
  default, with "zero requirements for installability"; a manifest's icons
  are used where there is one ([Safari 26][safari-26]).
- Web Push and badges on iOS work for Home Screen web apps only (iOS
  16.4); permission must follow a tap ([WebKit web push][webkit-push]).
- `id` identifies the app (falls back to `start_url`), limited
  availability ([MDN id][mdn-id]).
- `display_override: ["window-controls-overlay"]` puts the app's own bar
  in a desktop window's title bar area, via `env(titlebar-area-*)`;
  experimental and limited ([MDN WCO][mdn-wco]).
- `launch_handler` (`focus-existing`), `share_target` and `file_handlers`
  are experimental ([MDN launch_handler][mdn-launch-handler],
  [MDN share_target][mdn-share-target], [MDN file_handlers][mdn-file-handlers]).

**What Wingtip's manifest has** (`apps/web/vite.config.ts`): `display:
standalone`, `theme_color` (the launch token), the icons and maskable
icons. The page's own `theme-color` is two metas, the launch ground by
day and the night navy by the device's scheme (`vite-plugins/manifest`
`themeColor`, from the tokens), then the page's ground once the look and
the Map card's Theme are on (`lib/brand` `BrandLook`), so the browser's bar is
dark at night (2026-11-11), read again as Sunlight comes and goes. The
night class, the look (`data-brand`) and Sunlight (`data-chart-light`)
are put on `<html>` from what is kept before the body paints, by
`public/first-frame.js`, a blocking script of the page's own origin in
the head (the CSP refuses an inline one), so no load at night opens on a
white page and none flashes Wingtip's blue first (the themes audits,
2026-11-27; AIM 8-1-6). From then on one writer keeps `data-brand` and
starts the look's typeface (`lib/brand` `followKeptBrand`, from
main.tsx), next-themes the class. **Proposed,
generated rather than hand-written:**
1. `id` set to the app's path, so a later `start_url` change does not
   make a second app.
2. `shortcuts` generated from `design/screens.json` (the screens with a
   `shortcut` place, as Android's app shortcuts already are).
3. `screenshots` (one wide, one narrow) and a `description`.
4. `launch_handler: { client_mode: "focus-existing" }`, so a link opens
   the running app.
5. `display_override: ["window-controls-overlay", "standalone"]` for
   desktop, with the search in the title bar area; only once the panel's
   head is checked against `env(titlebar-area-*)`.

**Safe areas and the keyboard.** `viewport-fit=cover` with
`env(safe-area-inset-*)` (Baseline widely available, [MDN env][mdn-env]);
`dvh` follows the browser's bars but does not update at 60 fps
([web.dev viewport units][webdev-viewport]); `interactive-widget` is
Chrome only and Safari resizes only the visual viewport
([Chrome viewport resize][chrome-viewport-resize]). Base UI's
`Drawer.VirtualKeyboardProvider` and React Aria 1.22's overlays handle the
keyboard over sheets ([Base UI releases][bui-releases], [React Aria
1.22][ra-122]). Wingtip keeps pinch zoom; Apple Maps' web page sets
`user-scalable=no` (read from its HTML), and Vercel says never disable
zoom ([Vercel guidelines][vercel-guidelines]).

**Standalone look.** In `display-mode: standalone` there is no browser
bar: the panel's head carries Share, and the browser's Back is the close.

**Avoid.** An install banner of Wingtip's own over the map; asking for
notifications before a tap; a different app per `start_url`.

**In the air, with no connection (the offline audit, 2026-11-10).** The
service worker (Workbox, `vite.config.ts`) holds the app, the engine's
WebAssembly and what Keep for the Air fetched; the page asks it first.
- Every query is asked with no connection (TanStack Query's `networkMode:
  "offlineFirst"`, `lib/queryClient`), so the worker's kept answer
  reaches the page; one it did not keep says "No connection" in place
  (`QueryState`, `lib/problems`), never a blank or a skeleton for good.
- The chart's tiles are kept cache first (`vite-plugins/workboxRules`'
  `CHART_TILES`): a drawn tile or the planner's empty 204, never an
  opaque answer, which an error from a CDN would be, held for 60 days; as
  a newer edition of a kind is kept, its older cycles' and revisions'
  tiles go (`dropOlderEditions`, older only, so a page still on a kept
  chart of the last cycle never sends the new tiles away). A tile neither
  kept nor to be had says "Chart not kept for this area: it needs a
  connection" on the map's problem line (`lib/map/gl/useChartMissed`),
  gone as the connection comes back, where it was a blank square (owner
  recs of 2026-11-21, item 48).
- Emergency's best fields and Nearest rank the fields round the airplane
  on the device when the planner cannot be had: the airport index the
  browser keeps, the engine's `best_fields` (`lib/fieldsOnDevice`), said
  "From this device, without weather". As the airplane moves on they are
  asked again, and the newest answer for the airplane, from wherever it
  was asked, is ranked from own ship now while the next is under way
  (`useEmergency`), so a slow answer never leaves the list empty.
- Direct To works its leg out on the device (the engine's `navlog_leg`
  and `navlog_totals`, `features/plan/directOnDevice`), "Worked out
  on this device" under the Direct strip, and its fuel check as the
  planner makes it (`navlog_fuel_plan`, night from `night_at_either_end`),
  so its fuel is worked out offline too; where it cannot, the
  route is left as it was and "Not changed: no connection" is said.
- Keep for the Air keeps the route's own answers -- its course,
  checkpoints, nav log and briefing, by the addresses the page asked
  (`lib/map/route/routeAnswers`) -- asked again through the worker, as the
  page's first load asked them before the worker held it; a kept route
  opened again offline plans from them (flight-critical.spec).
- Keep for the Air keeps the departure's, each stop's and the
  destination's own NOTAMs with the briefing (`fieldNotamsQuery`, the
  airport card's GET, kept by the worker's planner-api as it passes), so
  a field's card opened in the air lists them with their age; NOTAMs are
  on board only where the route's list and every field's came, and
  missing otherwise (the offline audit of 2026-11-21, finding 6).
- Keep for the Air keeps the map's overlay archive whole once a cycle,
  where the browser has room (`overlay-archive`, answered in ranges by
  Workbox's range-requests plugin), the route's side view, and the
  newest radar frame over the corridor (`radar-frames`, capped).
- Keep for the Air keeps the plates a flight may need (the planner's
  `/api/plates/flight`, wingtip.plate_sets): every chart of the
  departure, the destination and each stop; the alternate's approaches,
  minimums and diagram (the one filed, or the engine's pick, 14 CFR
  91.169(c)); and the approaches, minimums and diagram of each field
  within diversion range of the route, the engine's
  `diversion_range_nm` (the reserve's 45 minutes, 91.167(a)(3), at the
  airplane's own cruise, or its tanks' reach; none with no airplane
  picked). The engine's `plates_kept` says which chart each part keeps.
  Their size is said under Settings' Keep for the Air before the keep.
  The plates sit in the worker's own `faa-plates` cache (20,000
  entries; the diagrams' cache keeps 200).
- Settings → Plates keeps the FAA's plates a state at a time, as the
  phones' Downloads keep the charts' regions (`features/statePlates`):
  each state with its size, about, and the d-TPP cycle, those kept with
  their progress and Delete. A kept state goes on after the page is
  closed, and from the next cycle's 0901Z it is fetched again for the
  new cycle and the old one's pages deleted (`useStatePlatesFresh`, with
  the map). Deleting a state leaves a booklet another kept state holds.
- The glide ring keeps the last field elevation it was given (within 20
  nm of that field).
  Off, its default, it reads no fix at all, so it is not drawn again at
  each GPS fix for nothing (`GlideRingGl`).
- Ages: the airport weather marks say "Field weather 45m old" in the
  map's credits past half an hour; the briefing's age is the network's,
  after a reload too.
- In flying mode a read waits 4 s on the network before the kept answer
  (15 s on the ground), and a request that sends data fails "No answer in
  time" after 10 s.
- Safari's captions offline say "Speech needs a connection in this
  browser".
- Nothing kept and no connection: the airport card, the airspace card
  and the model weather's bar say "No connection" in place
  (`lib/problems` `noConnection`), as Status's sources do, never
  "Fetching…" for the flight (the offline audit of 2026-11-21).

**What the worker keeps ahead, and the load's order (the speed audit,
2026-11-27).** The precache is the app a pilot opens, not every part it
has: the 3D layers (`deckLayers`), the wind flow (`FlowGl`) and the ACS
table (`acs`) are left out (`globIgnores`), 11.5 MB in 340 files down to
10.4 MB, and kept by the worker's `app-chunks` cache (cache first, the
names hashed) the first time they open, so a part opened once on the
ground opens in the air. pdf.js stays in, for a document kept for the
air. The engine's `.wasm` is preloaded at low priority
(`vite-plugins/preloadEngine`): the first paint does not wait for it, and
at high it shared the connection with the entry the page does wait for.
The gateway already sends it, and every script, as the Brotli made at
build (`vite-plugins/compression`, `WebMvcConfig`'s
`EncodedResourceResolver`). The trip's figures strip (`TripFigures`) is a
chunk of its own asked for at the start, drawn once the engine is in as
it was. A page kept open looks for a new build every 20 minutes and as it
comes back to the front (`features/shell/newBuild`), where it was each
minute.

**The map's moving parts, for less work a frame (2026-11-27).** The
traffic's marks are carried on once a second at the chart's scales, up to
four a second zoomed in close, and ten a second only while an airplane is
followed (`TrafficGl`'s `frameMs`): each step is the whole collection sent
to the map's worker. The 3D traffic steps the map and deck.gl itself
(`TrafficAloftGl`'s `drawAloft`), not by drawing the component again. The
checkpoints' names are filtered by the keys in view, set only when they
change (`RouteGl`'s `useNamesInView`), not by a `within` polygon at every
rest. What asks the engine over a list asks it once (`lib/geo`'s `fromTo`,
`legs`, `destinations`): the route through a weather area, the nearest
fields, a TFR's nearest corner, the route's straight miles; the airport
weather marks' winds are asked once a rebuild for every field in view
(`wind_marks`, the list form of `wind_arrow` and `wind_barb`); the next
checkpoint in flight (`in_flight`) is asked once
a fix. A pick's or a fit's camera move is 400 ms (`CAMERA_MS`), where it
was 600 to 800, a follow's first ease a quarter second, each later one
as long as the time since the last point (a dry run's scrub under the
finger with it), and a replay scrubbed while paused keeps the airplane
in sight with a jump (the camera's follow with `edge`). An airport's card asks for its field as the
finger goes down on the field's mark (`AirportsGl`'s
`usePrefetchOnPress`) and as the one search's row is lit and stays lit
150 ms (`usePrefetchHighlighted`), so it opens on its answer rather than
asking at the tap's end (wave 2, 2026-11-27).

**Sources.** [webdev-install], [webdev-richer-install], [safari-26],
[webkit-push], [mdn-id], [mdn-wco], [mdn-launch-handler],
[mdn-share-target], [mdn-file-handlers], [mdn-env], [webdev-viewport],
[chrome-viewport-resize], [bui-releases], [ra-122], [vercel-guidelines].

### 15a. The map and its sheet: Apple Maps on the web (verified)

**Reference, verified.** The research of 2026-11-09 could not render
maps.apple.com (a script shell, see "Not verified"). On 2026-11-10 the
owner sent screenshots of Apple Maps on the web (beta) in iPhone Safari,
and these are the verified reference for the phone's map and sheet: the
sheet at rest ([apple-maps-web-rest.jpg](reference/apple-maps-web-rest.jpg)),
all the way up ([apple-maps-web-full.jpg](reference/apple-maps-web-full.jpg)),
a place card at the medium detent
([apple-maps-web-place-card.jpg](reference/apple-maps-web-place-card.jpg)),
the suggestions while typing
([apple-maps-web-typing.jpg](reference/apple-maps-web-typing.jpg)) and
scrolled with the keyboard up
([apple-maps-web-typing-scrolled.jpg](reference/apple-maps-web-typing-scrolled.jpg)),
a sent search's results
([apple-maps-web-results.jpg](reference/apple-maps-web-results.jpg)),
the same with a filter chip on and the results on the map
([apple-maps-web-results-map-filter-on.jpg](reference/apple-maps-web-results-map-filter-on.jpg)),
its Filters page
([apple-maps-web-filters.jpg](reference/apple-maps-web-filters.jpg)) and
the map-type card
([apple-maps-web-choose-map.jpg](reference/apple-maps-web-choose-map.jpg)).
The owner's rule: a screenshot of another app means ours should show this.

**What Wingtip shows, and where (built on `claude/web-applemaps`).**

| Apple Maps on the web | Wingtip |
|---|---|
| Sheet at rest: grabber, "Maps BETA" title row, full-width white search field on a light grey sheet | Grabber and the one search with the microphone as its trailing button and the page toggle at the row's end, the account button over the map under the 3D (the owner, 2026-11-14). No title row: the mark and "Wingtip Maps" were taken out for more map (owner decision 2026-11-10: "delete the logo from webapp to have more space"), so the pill is the search row alone; the mark stays the tab's and Home Screen's icon and About's, and "Wingtip Maps" the page's heading for a screen reader. The phone's sheet is `GLASS_SHEET` (the look's `--sheet`: `#f2f2f7` in Wingtip, the paper in Chart ink, Canvas in Native) and the field `bg-card` |
| All the way up: the title gone, the field pinned with a hairline under it | The field pinned with a hairline under it |
| Large bold section titles, picture cards sliding sideways, a white card with a question and art | The search's page (`SearchHome`): Favorites, Recents and Nearest titled as every section is, 20 points medium in the text's colour with the chevron in the tint (`PillSection`, decision 0021; owner decision 2026-11-10 (decisions page): one heading style, not Apple's bold); the Recents as picture cards of the sectional round each field (`RecentCards`, the chart's own tile, shadcn Carousel); Plan a Flight, "Where do you want to fly?", the mark as its art (`FlightSummary`) |
| Sheet's foot: Privacy \| Terms \| Legal \| Imagery, the copyright | `SheetFooter`: Privacy \| Terms \| Legal (About, every data source and licence), "© year Wingtip Maps". No "manage your business" line: no page for schools or clubs exists |
| One rounded card at the top right: map button over location | `MapControls`: the map's settings, the location arrow, the flown track and full screen in one rounded glass card at the right just over a bottom sheet's search row, riding its top as the 3D and the page toggle do at the left, the radio's button a circle over it (`OnSheetTop`; the owner, 2026-11-11: "keep the top right map button to just above the search bar on the right"), not at the top right where Apple Maps on the web has it; bottom right under a top sheet or beside the side panel |
| One round button at the bottom left (Look Around) | The 3D button, and under it the page toggle (the owner, 2026-11-13) |
| Privacy \| Terms \| Legal \| Imagery at the map's bottom right, over the sheet | `MapCredits`: one MapLibre AttributionControl at the bottom right, riding the sheet's top, Privacy \| Terms \| Legal then each drawn source's credit (imagery, Google, the traffic, the overlay tiles' FAA cycle); gone all the way up, where the footer has them |
| A place picked: its card is the whole sheet, no search | Any card (a field, an airplane, a point, the Brief, the Map card) hides the search; its ✕ goes back to the search with the query kept |
| A place card scrolled: its title and ✕ stay in sight | `PinnedHead` (owner decision 2026-11-10: one pinned frosted head, no large title): the card's head is one row, its name, Share and ✕, pinned at the sheet's top under the grabber from the start, the content scrolling under it blurred through its frost (`frost-head`), solid where there is no backdrop-filter and under Reduce Transparency. It replaced a large title folding into a compact bar, which on an iPhone stuck partway down the sheet with the card scrolling above it. Every card with a head has it, one row for all (`CardHeadRow`, the card rule's 8): `SheetCard`'s own (Map card and the cards in the sheet), `CardTitle`'s (airport, airplane), `CardHead`'s (Brief, Nav Log, Profile, Nearest, airspace, past flight); the lists in full (`ListPageHead`), the Stops' row (its distance a filter at its list's top), Settings (`flush`, its scroller unpadded) and its pages (`ConsolePages`) draw the same row, its name and line centred across the card, Share at its start and ✕ alone at its end, two buttons at most (the Brief's Refresh in its ••• menu; VFR/IFR is FPL's first row's, beside the altitude), as Apple Maps' place card (`HeadGrid`; the owner, 2026-11-11: "let's move the title in the middle"); what scrolls under the head (an airport's name and town line, `CardHead`'s `line`) stays left-aligned (owner-reported 2026-11-11: Settings' title was its own, at 17 points under its pages' 22; `scripts/ci/shared_parts_guard.py` now fails a head drawn by hand). The airport card's tabs float in a glass bar at its foot (C1, 2026-11-14), each tab opening at its own top under the actions (`useTabScroll`; the owner, 2026-11-14: the facts and pictures are Info's alone) |
| Place card: big title, "kind · place" with the place a link, Share and ✕, four action tiles, photos sliding | The airport card: the ident, "name · Towered", Share and ✕, Fly Here (filled, its time "≈ 38m"), Add as Stop, Call, Favorite; a sideways strip of facts, the pictures as a sliding row, the tab's page, and the tabs in a glass bar floating at the card's foot (C1, the owner, 2026-11-14) |
| Typing: top hit with inline action pills, suggestion rows, places | `OneSearchResults`: one white group, the top hit with Fly Here and Depart From pills, Search Nearby as a suggestion, the match in bold |
| One search field (the one card rule, 2026-11-10) | The one search finds airplanes as well as places (no traffic page or airplane field of its own since 2026-11-14: `useAirplaneHits`, `useHeardHits`), and the airplanes' Adds ask it (`askFor("mine" \| "airplane")`, kept by `pickAirplane`); Nearest's place is a field scoped to it at its card's top (`nearSearch`, as the card covers the sheet's first row); the route's points and the route box's arrow between two points (a stop there, `useStopAsked`) ask it for an airport (`askSearchPick`, AirportPicker), its placeholder what they ask for, its title and a ✕ in the sheet's first row and the field (`SearchBox`) kept over the body under it (2026-11-20); the developer's page, with no one search, keeps the picker's own |
| Questions over the page | A confirmation (`useConfirm`: Clear Route, a delete, a discard) is the stock centred alert at every width, no card and no sheet from the foot (2026-11-20); Ready to Fly's prompt and a source's report as sent are SheetDialog's: from the bottom on a phone with their ✕, centred from `md` up, no taller than the window, its title and buttons held while what is between them scrolls |
| Typing, scrolled: the title and the field go up with the list, nothing pinned, the keyboard up | `sheet/useScrollAway`: all the way up with the search in use, the head pulled up by as much as the list has scrolled, back at its top; the field never leaves the page, so it keeps its focus |
| A sent search: a round ✕ beside the field (Cancel's place, the owner, 2026-11-20), chips, rows with thumbnails, Filters page, numbered map marks | The sent search's list, its chips and Filters page on one filter state (VFR now and VFR at a time, towered, public, an instrument approach, fuel, runway surface and length, distance: the planner's Nearest with `wingtip.field_facts` and `field_forecast`; no fuel price, which the app has no source for), each row its METAR wind and visibility and what the field has, and the results as their own clustered MapLibre layer over the chart (the chart's own airport symbols untouched) |
| Map-type button: "Choose Map" card in the sheet, picture tiles | The Map card in the sheet (`MapSettingsButton`): chart picture tiles from committed crops (`public/map-tiles/`), None first, the plain ground (the owner, 2026-11-14: "chart should also have none option"; no FAA chart drawn, the overlay picked over the `map-ground` token's plain colour, light and dark, the airports, airspace, navaids, route, weather and traffic over it) with each chart's terminal sheet always drawn, the base map's four pictures ("Overlay" until 2026-11-14; the preference is still `overlay`) with Strength under them while one is picked, and four layer tiles two by two, Aeronautical, Weather, Traffic and Private & Military (the owner, 2026-11-14: "I want to keep it simple though. can we just have four layers aeronautical, weather, traffic, private/military in the map settings?"; `lib/prefs/mapSlice`), Weather's picks (AIRMETs and SIGMETs and PIREPs as checkbox items, Winds Aloft, Radar and Model Weather as submenus) in the stock menu of the ••• in the Weather tile's corner (`LayerToggleMenu`), the tile's own tap still Weather on or off, the public fields, the route, own ship and the TFRs always drawn, and the route's checkpoints and Class B chips the route's ••• menu's On the Map switches (`RouteMapChoices`, in More only once there is a route, the owner 2026-11-18), off by default; the rest of the old menu is Settings', the card's gear opening it at Map (the owner, 2026-11-13). Since the owner's "How can this be better?" and "every section should have 4 tiles like Layers one" (2026-11-14), every section is the one 2×2 grid of equal tiles (`grid-cols-2 auto-rows-fr gap-2`, `components/LayerTile`, 80 points at the least): Chart and Base map as `LayerPictureTile` (the picture the face, the name on one line on a strip at its foot, the picked one's strip in the tint and the tile ringed in it, both Nones an empty map, `bg-muted` under a faint grid of `--border`; `MapPictureChoices`, the stock `ToggleGroup`), the layers as `LayerToggle`, and Look as Theme, Appearance (System, Light or Dark) and Sunlight (`LayerMenuTile`, the stock `PullDown` with the tile as its trigger, its value under its name; `lookPicks`' `ThemeLayerTile`, `AppearanceLayerTile`, `SunlightLayerTile`) and Own Ship (`OwnShipLayerTile`, the `ownShipLook` preference, the airplane to start; its glyph the pick's own drawing, `lib/map/position/ownShipLook`, which `ownShipHtml` draws on the chart and the airport diagram); Strength and Heights as inset grouped-list rows (`ListGroup`, `ListRow`, `TEXT.row`), and under Look's tiles the chart's Dimmer and Contrast rows, a stock `Slider` each (`map-settings/ChartLookRows`; the owner, 2026-11-18: "can we have a dimmer and contrast sliders under sunlight and remove it from the appearance?"): the Dimmer the chart's `raster-brightness-max` kept per appearance (`chartDim`, light 0 and dark 0.5 by default, at most 0.7, `lib/map/chartLook`), greyed while Sunlight draws the chart at full brightness by day (at night the dark Dimmer holds in sunlight, the row enabled, so a misread light sensor cannot blind the pilot; the owner, 2026-11-18), and Contrast an offset (-0.3 to +0.4, `chartContrast`) on the day's, night's or sunlight's `raster-contrast`, both set by `setPaintProperty` as they move (`glStyle`'s `chartPaint`, ChartGl); Appearance's Dark + Bright is gone, a kept one not carried into the Dimmer (no shims until launch; preferences version 12 read as kept, `keptAsIs`); one section gap, `gap-6` (`space.xl`). The terminal sheet has no switch: ChartGl always draws it (the owner, 2026-11-14: "TAC switch is not needed, just have it on by default"; the `tac` preference is gone, a kept one not read). A new chart pick no longer takes the old one down first: each chart layer and source is named by its role and its tiles' kind (`glStyle`'s `chartId`, "chart:sec", "chart-under:sec", "chart-terminal:tac"), so the chart picked before stays on the map hidden (visibility none, which fetches nothing) beside the new one, its tiles still in MapLibre's cache, and a switch back draws at once; None keeps the last chart the same way, and a new cycle makes the kept one again hidden (the speed audit of 2026-11-21, its map-settings table) |

**The one scrolling rule (the owner, 2026-11-10).** Every card, page and
sheet scrolls one way on a phone:

- The title and ✕ always in view: one pinned frosted head, no large
  title (owner decision 2026-11-10, above).
- At the pill and half way a drag up on the body raises the sheet; the
  body scrolls only all the way up, a drag down from its top lowering it.
  Base UI's Drawer hands a drag to any scroller under the finger that can
  scroll, and lets the sheet have it only toward its closing edge, so
  below full the body's scrollers are made no scrollers (`overflow-y:
  hidden`, which its arbitration skips; index.css). A script, the keyboard
  and a row brought into view still scroll them; the sheet stays at the
  size the pilot left it. Nothing sits below the screen to be scrolled to
  at half.
- Sideways rows scroll sideways only: the Embla carousels (`CardPictures`,
  `RecentCards`, the weather's hours `HourlyForecast` and the Brief's
  departure hours `DepartureWindowStrip`, shadcn's Carousel since
  2026-11-17, where the two were rows of our own with scroll snapping)
  and the route's pills carry `data-base-ui-swipe-ignore="x"`
  (an up or down drag the sheet's), and every native sideways row
  `overscroll-x-contain`. The upright altitude Slider and the sortable
  rows' grips keep `""`: their own drag is up and down, as do the
  dry run's scrubber over its chart and the scratchpad's ink (round 4's
  gestures audit: the Drawer reads touch events, not the browser's pan,
  so `touch-none` alone left every stroke moving the card). A pill takes
  `touch-manipulation`, never `touch-pan-y`, which forbade the row's
  sideways slide from a pill (the owner: "ids can slide"). A row made to
  slide says so (`data-slides`: the pill strips, `PillStrip`, as the
  hours' and runways' strips), so the iPhone audit's P18 reads its tiles
  past the edge as the design.
- A menu is never wider than the room beside it (the stock
  `DropdownMenuContent`'s `max-w-(--available-width)`, as the Combobox's
  popup), so a wide one does not scroll the page sideways at Safari's
  page zoom; and every typed field names its return key, Done unless it
  names its own (the stock `Input` and `NumberField`; the audit's P19).
- Back is where you were, new starts at the top: the airport card's tabs
  each keep their place, Settings' list its place after a page
  (`useScrollPlace`), and the suggestions, a sent search's results and its
  Filters page each their own scroll box.
- A form with something typed asks before a swipe, Cancel, Escape or a tap
  beside it throws it away (`useDiscardGuard`: Set Altitude, A Fix From).
- The search row stays while the keyboard is up, as it is typed in (it
  went with the keyboard, the field and the keyboard with it).

**3D on a software renderer.** Where WebGL has no graphics chip under it
(a blocklisted driver, a virtual machine, CI's SwiftShader; `lib/map/gl`'s
`softwareGl`), the 3D view draws lighter and looks the same otherwise:
the ground's mesh is 32 squares a tile side instead of MapLibre's 128,
and the chart and lines draped on it are drawn into textures at the
pixels the screen shows of a tile (`drapeSize`: the tile's 512 px times
the map's pixel ratio, which is itself kept to about 300,000 pixels
there; 256 px on a desktop's window, 512 on a phone's), instead of
twice the tile (`coarseGroundOnSoftware`, as TerrainGl sets the
terrain). MapLibre draws those textures again at each change of the
style, some twenty in 3D's first seconds, and as each tile's data comes
in: on two cores each redraw at 1024 px was some 2.5 s of work, and on
one core of SwiftShader the seven tiles of a tilted desktop view took
1.2 s at 512 px and 0.65 s at 256. The weather flow's streaks are the
still arrows there too.
With a graphics chip, MapLibre's own mesh and textures.

**The airspace in 3D (the owner, 2026-11-14: "the class B airspace
shelves are not differentiating altitudes").** The 3D button stands the
Class B, C and D, the special use areas and the TFRs up
(`features/plan-map/terrain/AirspaceVolumesGl`, deck.gl), at their
heights times the Map card's Heights, and four things tell the altitudes
apart (`terrain/airspaceShelves`):

- **Heights** (the owner, 2026-11-14: "In 3d, can you clearly see the
  upside-down birthday cake for Class B airspace?"): at true scale
  Chicago's Class B is some 55 km across and 3 km tall, its shelves
  slivers, so 3D stands every height up ×3 unless the pilot picks ×1 or
  ×5 (the Map card's Heights, a segmented control shown while 3D is on;
  the preference `heightStretch`, its one source `lib/prefs/mapSlice`'s
  `HeightStretch`). The ground (MapLibre's terrain `exaggeration`), the
  volumes' floors and ceilings, the names and shelves' tabs lifted to
  their tops, the route and the approach in the air with their curtains,
  the obstacles, the traffic and the dry run's and replay's cameras are
  all stood up by the one factor, so each keeps its true place over the
  ground (the heights are MSL; the ground's own is read back at true
  height for the engine's AGL floors). A display factor, not an
  aviation figure: the words on the map keep the true altitudes
  ("100" over "30"), and the ground's clearance colours read the
  terrain's true heights. The dry run's pilot's view and the replay's
  cameras always draw at true height, whatever Heights says: a view from
  the airplane is read for its clearance over the ground, and a stretched
  mountain there would mislead (`terrain/heightStretch`'s
  `drawnStretch`); the Heights picked come back as the view ends, and a
  line under the control says "True height in the pilot's view" (or
  while a replay camera follows) meanwhile, no toast. Both cameras move
  in the frame after the run's or the replay's clock moves (a store
  subscription), not in a loop of every frame: paused, they ask for no
  frame at all, and only an orbit, which turns by itself, draws each
  frame (the waste audit of 2026-11-21). The map tilts to 85 degrees in 3D
  (`map.pitch-max`), low enough to see the shelves from the side.

- Each Class B, C and D shelf is labelled at its top, facing the screen,
  in up to eight places spread along its edge at least 8 km apart, the
  one nearest the viewer tried first and every shelf's first before any
  shelf's next, MapLibre's collision keeping whichever fit, as the
  sectional writes it: the ceiling over the floor in hundreds of feet MSL, "100" over "30", "100"
  over "SFC", a Class C's "T", a Class D's ceiling alone ("-30"), in the
  2D chart's airspace tab, the same words the tab on the ground says (the
  engine's `airspace_shelf_label`; the FAA's Chart User's Guide). Lifted with MapLibre's
  `symbol-height-offset`, kept apart by MapLibre's own collision and
  placed after the airports' and navaids' marks, which they never hide,
  and before the special use areas' names where they meet at a low tilt;
  the chart's own tabs on the ground are hidden meanwhile.
- Each volume is shaded by its floor within its class's ink, the lower
  the darker (the tokens' `chart.airspace-floor-low`/`-high` and
  `map.airspace-shade-*`), with a solid rim along its top and along its
  floor where that is off the ground.
- With a route planned, the volumes holding its altitudes (the cruise and
  each leg's own) are drawn stronger and the rest fainter
  (`map.airspace-held`, `map.airspace-faded`), their labels fainter but
  legible (`map.airspace-label-faded`); whether a volume holds an
  altitude is the engine's (`airspace_volume_span`'s `holds`). With no
  plan nothing is faded.

**The map's words** follow [rules.md](rules.md) §13 (the owner,
2026-11-18). The 2D chart's Class B, C and D tabs are the sectional's
ceiling over floor, the same words as the 3D shelves'. The tiles carry
them as `airspace_labels.tab`, the engine's, so `glStyle` formats no
figure. A special use area's 3D tab is its 2D tab. A fix is tagged once:
the plate's tag wins while a plate is drawn with its annotations. Codes
are in capitals and words in sentence case. A tag's figures have no unit
or tick. Each kind's size, weight and halo come from `map.label.kind`
(`labelText`, `labelHalo`), never under 11. Halos dim with
the dark theme: `ChartGl` sets the map's `labelNight` global state, and
`common`'s halo expression reads it. Weather areas and TFRs are named
along their outlines. The replay's airplane is the traffic's own symbol
layers, not an HTML marker.

**Desktop.** Apple Maps on the web uses a left side panel there; Wingtip
keeps its side panel, with the same search row at its top.

### 16. Desktop versus phone

| | Desktop (≥ 1024 px, fine pointer) | Phone and touch tablet |
|---|---|---|
| Panel | Side panel the window's height, beside the map; hideable | Sheet with pill, half and full detents below 660; the side panel from 660 (an iPad) |
| Cards | Replace the panel's content; map stays usable | Cards in the one sheet (`ResponsivePopover`, `SheetCard`); on an iPad from 1180, the inspector at the map's right |
| Small pickers | Popover anchored to the button | Card in the sheet |
| Search | The panel's field, and ⌘K as a dialog | The sheet's field |
| Hover | Preview cards, row ↔ mark highlight, tooltips naming icons | None; the same content on tap |
| Keys | Shortcuts shown with `Kbd`; switchable | The same shortcuts with a hardware keyboard (an iPad's), none shown |
| Tables | Dense tables with sticky headers (nav log, logbook) | Lists, the selected row expanded |
| Context menu | Right-click (Base UI Context Menu) | The point card's actions; long press only as a shortcut |

**References.** Vercel's dashboard moved its tabs into a "resizable
sidebar that can be hidden", with a floating bottom bar on mobile for
one-handed use ([Vercel navigation][vercel-nav]). Figma hides both
sidebars with ⌘⇧\ and the whole interface with ⌘\
([Figma hide UI][figma-hide]). Apple Maps on the web toggles its Sidebar
with Shift-S ([Apple Maps shortcuts][amaps-shortcuts]). shadcn's Sidebar
collapses offcanvas or to icons and toggles with ⌘B/Ctrl B
([shadcn Sidebar][shadcn-sidebar]); its Dialog on desktop and Drawer on
mobile is the stated responsive pattern ([shadcn Drawer][shadcn-drawer]).
Linear's mobile app moved to a frosted glass material and a bottom
toolbar ([Linear mobile][linear-mobile]).

**For Wingtip.** Hiding the side panel is the close at its top (Escape on
desktop) and the pill's tap to bring it back; a dedicated toggle key is
the owner's call (decision 0013). Never let the hidden panel take focus
(WCAG 2.4.11).

**Sources.** [vercel-nav], [figma-hide], [amaps-shortcuts],
[shadcn-sidebar], [shadcn-drawer], [linear-mobile], [wcag-2411].

---

## Gaps found in today's web app

Read from the code on `claude/integration`, 2026-11-09; each is a
proposal, not done here.

1. Done 2026-11-11: no single-key shortcuts; every letter takes Alt
   (WCAG 2.1.4, Level A; "Keyboard").
2. The manifest has no `id`, `shortcuts`, `screenshots` or
   `description` (section 15).
3. Done 2026-11-10: the toasts are Base UI's ("The stock parts").
4. Done 2026-11-11: FPL's route rows are React Aria's GridList with its
   drag and drop (section 3); the route box's pills are moved by their
   menu.
5. Base UI Tabs default to manual activation; the APG prefers automatic
   for panels already loaded (section 2).

## What is still built by hand, and why

The owner's "Do em all" (2026-11-10) replaced every hand-built component
that had a stock one: the departure hours (ToggleGroup), the spinners and
the map's loading mark (Spinner), the fuel stop chip (Button), the route
pill's long press (ContextMenu's own), pull to refresh (a Refresh button
in each live card's head, and TanStack Query's focus manager and stale
times for the rest), swipe to delete (the row menu, RowMenu; a swipe
came back on 2026-11-17 as React Aria's own recipe on Motion, decision
0046), the Undo
rows (Toast with its action), the status chips (Badge), the profile's
altitude (Slider, upright; a waypoint's altitude a Popover; the Altitude
Advisor Item rows), "Copied" (an anchored Toast), the flight's
progress (Progress), the dry run's on-or-off buttons (Toggle) and the
caution boxes (Alert). Code that re-implemented what a stock part does
went with them: the sheet's frame loop following the Drawer (its parts
now follow the Drawer's own CSS variables), its measured heights (fixed
snap points in the Drawer's own units: the pill's rem, 23 rem, 1), its landing timer (the
Drawer's own transition end), its own Escape listener (the Drawer's
`escape-key`), the head's frosting, the input's own clear and Done on
Enter, the search's hidden native clear, its first-row and ⌘Enter
fallbacks (`autoHighlight="always"`), its numbered map marks and Alt+Down
override, the toasts' sonner-shaped calls (Base UI's `add` and `close`
directly) and their switched-off swipe, `joinProps` (Base UI's
`mergeProps`), and the route rows' drag image. The fields' clear went
the same way (the owner, 2026-11-17): React Aria's SearchField and its
clear Button on Nearest's field (`components/ui/search-field`, its
Escape clearing what is typed before it puts the field away), that clear
alone on the route box (React Aria's TokenField has no clear of its own),
and Base UI's `Autocomplete.Clear` on the one search (ui/command's
`CommandClear`), all three iOS's grey disc (`ui/field-clear`); the
hand-styled `ClearButton` is gone. What is left, each with
its reason:

- **`PhoneSheet` (components/PhoneSheet.tsx):** a phone's sheet for the
  app's questions and pages (SheetDialog), shadcn's Sheet with a swipe to
  put it away written by hand. Its stock replacement is Base UI's Drawer
  with `swipeDirection`, as the map's own sheet (MapPanel) already is; it
  carries every confirmation (an alertdialog) and the specs that drive
  them, so it moves in a pass of its own.
- **`IconTip` (components/popups/IconTip.tsx):** a long press that shows
  an icon button's tooltip on touch. Base UI's Tooltip opens on hover and
  focus only, and React Aria's `useLongPress` is in `react-aria`, which
  the app does not install (only `react-aria-components`); a new package
  for one gesture was not added.
- **The profile's chart (navlog MiniProfile):** a drawing, not a control;
  no stock chart draws the ground, the airspace and the altitude line
  together. It is read-only now, the Slider beside it the control.
- **The "Fetching…" lines** in the account pages and the coach: words,
  not a component; `QueryState` and `skeletonRows` are the stock way, and
  each moves as its section is next changed (the Brief's sections, the
  airport card's Info and the airplane card's lists moved on 2026-11-27).
- **Map gestures** (the ruler's two-finger hold, the zoom banner): on
  MapLibre's canvas, where no stock component reaches.
- **The map's buttons, the radio's, the 3D and the page toggle on the sheet's top**
  (`sheet/sheetTop`, `OnSheetTop`): a portal into a slot in the Drawer's
  popup just over its top edge (`bottom: 100%`), so they move with the
  sheet under a finger and on its curve; the popup's corners are clipped
  on an inner box, not the popup, which they stand outside of. Base UI has
  no prop for parts riding a drawer; this uses only its popup's own box.
- **The side panel's Escape** (MapPanel, from `md` up): a plain region,
  not a Drawer, so no stock component hears the key for it. On a phone
  each card's own drawer closes it on Escape, and the sheet's own
  `escape-key`, with no card up, lowers it to the pill.
- **The departure hours' semantics:** Base UI's ToggleGroup gives pressed
  buttons in a group with arrow-key focus, not `role="radio"`; the stock
  behaviour is kept rather than overriding its ARIA.

## Not verified

- **Google Maps on the web:** the desktop side panel's layout, its
  Overview / Reviews / About tabs (documented only in Android help), the
  place panel's buttons and their order, and hover highlighting of pins
  from results. None is on Google's help pages read.
- **Apple Maps on the web:** the page is a script shell with no card in
  its HTML and no web app manifest. Its phone layout is now verified from
  the owner's screenshots (section 15a); its desktop layout is not. When
  Look Around arrived on the web is not stated; only its shortcut is.
- **Linear:** no full shortcut list page (`/docs/keyboard-shortcuts` is
  404), nothing on list density or how menus show shortcut hints.
- **Vercel:** the Geist component pages load but were not read.
- **Notion:** no single shortcut for opening a side peek.
- **Figma:** whether ⌘/ opens quick actions; the name "UI3"; resizing the
  right panel.
- **Raycast:** the action bar at the window's foot.
- **Windy:** windy.com renders its pages only in a browser, so its own
  layout (layers on the right, the bottom bar's look, the loop's length
  and step, mobile versus desktop) is unconfirmed; keyboard Space and `0`
  come from users, not staff.
- **ForeFlight Web:** the current Flights view, whether an airplane is
  required, the Navlog's layout and the web Standard briefing's NOTAM
  grouping; the 18.6 NOTAM filters are described for mobile. The left
  menu is confirmed only for Aircraft and Logbook. The track log export
  page answered 403.
- **SkyVector:** how charts are chosen, any shortcuts, where the plan box
  sits.
- **Base UI:** which positioning engine its popups use, and the behaviour
  of Dialog, Alert Dialog, Context Menu, Menubar, Toolbar, Slider, Scroll
  Area and Field, which were in the catalogue but not read one by one.
- **shadcn:** Kbd, Item, Field, Empty, Spinner, Button Group, Input Group,
  Combobox and Native Select pages were not opened; whether sonner is
  deprecated is not stated.
- **Web platform:** `popover="hint"` and `closedby` in stable Safari;
  Safari's scroll-state container queries; whether iOS 26 still requires
  `standalone` for Web Push; MDN's banner calling `transition-behavior`
  not Baseline (check its table before relying on it).
- **WCAG Understanding pages** for 3.2.6, 3.3.7, 3.3.8, 1.4.10, 1.4.13,
  2.3.3, 1.4.11, 4.1.3 and 2.1.4 were not read; this document uses their
  normative text from the Recommendation.

## Sources

Read on 2026-11-09.

[wcag22]: https://www.w3.org/TR/WCAG22/
[wcag3]: https://www.w3.org/TR/wcag-3.0/
[wcag-258]: https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html
[wcag-255]: https://www.w3.org/TR/WCAG22/#target-size-enhanced
[wcag-2411]: https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html
[wcag-257]: https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html
[wcag-222]: https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html
[wcag-214]: https://www.w3.org/TR/WCAG22/#character-key-shortcuts
[apg-patterns]: https://www.w3.org/WAI/ARIA/apg/patterns/
[apg-button]: https://www.w3.org/WAI/ARIA/apg/patterns/button/
[apg-keyboard]: https://www.w3.org/WAI/ARIA/apg/practices/keyboard-interface/
[apg-tabs]: https://www.w3.org/WAI/ARIA/apg/patterns/tabs/
[apg-combobox]: https://www.w3.org/WAI/ARIA/apg/patterns/combobox/
[apg-dialog]: https://www.w3.org/WAI/ARIA/apg/patterns/dialog-modal/
[apg-alertdialog]: https://www.w3.org/WAI/ARIA/apg/patterns/alertdialog/
[apg-alert]: https://www.w3.org/WAI/ARIA/apg/patterns/alert/
[apg-menubutton]: https://www.w3.org/WAI/ARIA/apg/patterns/menu-button/
[apg-menu]: https://www.w3.org/WAI/ARIA/apg/patterns/menubar/
[apg-disclosure]: https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/
[apg-grid]: https://www.w3.org/WAI/ARIA/apg/patterns/grid/
[apg-table]: https://www.w3.org/WAI/ARIA/apg/patterns/table/
[apg-toolbar]: https://www.w3.org/WAI/ARIA/apg/patterns/toolbar/
[apg-slider]: https://www.w3.org/WAI/ARIA/apg/patterns/slider/
[apg-tooltip]: https://www.w3.org/WAI/ARIA/apg/patterns/tooltip/
[webdev-install]: https://web.dev/articles/install-criteria
[webdev-richer-install]: https://web.dev/articles/web-apps/richer-install-ui
[webdev-viewport]: https://web.dev/blog/viewport-units
[webdev-vt-baseline]: https://web.dev/blog/same-document-view-transitions-are-now-baseline-newly-available
[webdev-reduced-motion]: https://web.dev/articles/prefers-reduced-motion
[webdev-interaction]: https://web.dev/learn/design/interaction
[webdev-2025-10]: https://web.dev/blog/web-platform-10-2025
[chrome-vt-cross]: https://developer.chrome.com/docs/web-platform/view-transitions/cross-document
[chrome-viewport-resize]: https://developer.chrome.com/blog/viewport-resize-behavior
[chrome-select]: https://developer.chrome.com/blog/a-customizable-select
[safari-26]: https://webkit.org/blog/17333/webkit-features-in-safari-26-0/
[safari-27]: https://webkit.org/blog/18325/webkit-features-for-safari-27-0/
[safari-tp-249]: https://webkit.org/blog/18182/release-notes-for-safari-technology-preview-249/
[webkit-push]: https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/
[mdn-container]: https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@container
[mdn-env]: https://developer.mozilla.org/en-US/docs/Web/CSS/env
[mdn-popover]: https://developer.mozilla.org/en-US/docs/Web/API/Popover_API
[mdn-invokers]: https://developer.mozilla.org/en-US/docs/Web/API/Invoker_Commands_API
[mdn-position-area]: https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/position-area
[mdn-interpolate-size]: https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/interpolate-size
[mdn-prefers-contrast]: https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/prefers-contrast
[mdn-forced-colors]: https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/forced-colors
[mdn-reduced-transparency]: https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/prefers-reduced-transparency
[mdn-id]: https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/id
[mdn-wco]: https://developer.mozilla.org/en-US/docs/Web/API/Window_Controls_Overlay_API
[mdn-launch-handler]: https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/launch_handler
[mdn-share-target]: https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/share_target
[mdn-file-handlers]: https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/file_handlers
[react-193]: https://react.dev/blog/2026/09/09/react-19-3
[react-vt]: https://react.dev/reference/react/ViewTransition
[bui-releases]: https://base-ui.com/react/overview/releases
[bui-drawer]: https://base-ui.com/react/components/drawer
[bui-tooltip]: https://base-ui.com/react/components/tooltip
[bui-preview]: https://base-ui.com/react/components/preview-card
[bui-tabs]: https://base-ui.com/react/components/tabs
[bui-autocomplete]: https://base-ui.com/react/components/autocomplete
[bui-animation]: https://base-ui.com/react/handbook/animation
[shadcn-components]: https://ui.shadcn.com/docs/components
[shadcn-base-default]: https://ui.shadcn.com/docs/changelog/2026-07-base-ui-default
[shadcn-aria]: https://ui.shadcn.com/docs/changelog/2026-07-react-aria
[shadcn-drawer]: https://ui.shadcn.com/docs/components/base/drawer
[shadcn-toast]: https://ui.shadcn.com/docs/changelog/2026-07-toast
[shadcn-command]: https://ui.shadcn.com/docs/components/base/command
[shadcn-sidebar]: https://ui.shadcn.com/docs/components/base/sidebar
[shadcn-datatable]: https://ui.shadcn.com/docs/components/base/data-table
[ra-122]: https://react-aria.adobe.com/releases/v1-22-0
[ra-dnd]: https://react-aria.adobe.com/dnd
[ra-gridlist]: https://react-aria.adobe.com/GridList
[ra-table]: https://react-aria.adobe.com/Table
[ra-autocomplete]: https://react-aria.adobe.com/Autocomplete
[gmaps-a11y]: https://support.google.com/maps/answer/6396990
[gmaps-search]: https://support.google.com/maps/answer/3092445?hl=en&co=GENIE.Platform%3DDesktop
[gmaps-directions]: https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DDesktop
[gmaps-urls]: https://developers.google.com/maps/documentation/urls/get-started
[amaps-newsroom]: https://www.apple.com/newsroom/2024/07/apple-maps-on-the-web-launches-in-beta/
[amaps-shortcuts]: https://support.apple.com/en-us/126616
[linear-search]: https://linear.app/docs/search
[linear-views]: https://linear.app/docs/custom-views
[linear-refresh-why]: https://linear.app/now/behind-the-latest-design-refresh
[linear-mobile]: https://linear.app/changelog/2025-10-16-mobile-app-redesign
[vercel-guidelines]: https://vercel.com/design/guidelines
[vercel-cmdk]: https://vercel.com/changelog/quickly-navigate-the-dashboard-with-shortcuts
[vercel-nav]: https://vercel.com/changelog/dashboard-navigation-redesign-rollout
[notion-views]: https://www.notion.com/help/views-filters-and-sorts
[notion-shortcuts]: https://www.notion.com/help/keyboard-shortcuts
[figma-actions]: https://help.figma.com/hc/en-us/articles/23570416033943-Use-the-actions-menu-in-Figma-Design
[figma-shortcuts]: https://help.figma.com/hc/en-us/articles/360040328653-Use-shortcuts-and-quick-actions
[figma-hide]: https://help.figma.com/hc/en-us/articles/41414918021271-Hide-or-minimize-the-UI
[raycast-search]: https://manual.raycast.com/search-bar
[raycast-actions]: https://manual.raycast.com/action-panel
[windy-keys]: https://community.windy.com/topic/13/keyboard-shortcuts
[windy-radar]: https://community.windy.com/topic/31862/radar-animation-not-working-in-red-forecast-region-of-timeline
[windy-v49]: https://community.windy.com/topic/43511/what-s-new-in-v49-faster-smarter-and-made-to-fly
[ff-web]: https://foreflight.com/products/foreflight-web/
[ff-rubberband]: https://support.foreflight.com/hc/en-us/articles/215453597-How-can-a-waypoint-be-added-to-an-existing-route-in-ForeFlight-on-the-Web
[ff-navlog-winds]: https://support.foreflight.com/hc/en-us/articles/203313429-What-criteria-are-required-to-get-winds-aloft-calculations-in-the-Maps-page-NavLog
[ff-brief-record]: https://support.foreflight.com/hc/en-us/articles/13175606540951-Does-ForeFlight-keep-a-record-of-preflight-briefings
[ff-186]: https://foreflight.com/releases/18-6
[ff-logbook-reports]: https://support.foreflight.com/hc/en-us/articles/215562547-How-can-Logbook-Experience-Reports-be-viewed
[ff-logbook-export]: https://support.foreflight.com/hc/en-us/articles/215600817-Is-it-possible-to-export-ForeFlight-Logbook-data
[skyvector-guide]: https://skyvector.com/Flight-Planning-and-Filing-Pilots-Guide
[skyvector-airport]: https://skyvector.com/airport/MEM/Memphis-International-Airport
[gfa-help]: https://aviationweather.gov/gfa/help/

| Key | URL |
|---|---|
| wcag22 | https://www.w3.org/TR/WCAG22/ |
| wcag3 | https://www.w3.org/TR/wcag-3.0/ |
| wcag-258 | https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html |
| wcag-255 | https://www.w3.org/TR/WCAG22/#target-size-enhanced |
| wcag-2411 | https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html |
| wcag-257 | https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html |
| wcag-222 | https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html |
| wcag-214 | https://www.w3.org/TR/WCAG22/#character-key-shortcuts |
| apg-patterns | https://www.w3.org/WAI/ARIA/apg/patterns/ |
| apg-keyboard | https://www.w3.org/WAI/ARIA/apg/practices/keyboard-interface/ |
| apg-tabs | https://www.w3.org/WAI/ARIA/apg/patterns/tabs/ |
| apg-combobox | https://www.w3.org/WAI/ARIA/apg/patterns/combobox/ |
| apg-dialog | https://www.w3.org/WAI/ARIA/apg/patterns/dialog-modal/ |
| apg-alertdialog | https://www.w3.org/WAI/ARIA/apg/patterns/alertdialog/ |
| apg-alert | https://www.w3.org/WAI/ARIA/apg/patterns/alert/ |
| apg-menubutton | https://www.w3.org/WAI/ARIA/apg/patterns/menu-button/ |
| apg-menu | https://www.w3.org/WAI/ARIA/apg/patterns/menubar/ |
| apg-disclosure | https://www.w3.org/WAI/ARIA/apg/patterns/disclosure/ |
| apg-grid | https://www.w3.org/WAI/ARIA/apg/patterns/grid/ |
| apg-table | https://www.w3.org/WAI/ARIA/apg/patterns/table/ |
| apg-toolbar | https://www.w3.org/WAI/ARIA/apg/patterns/toolbar/ |
| apg-slider | https://www.w3.org/WAI/ARIA/apg/patterns/slider/ |
| apg-tooltip | https://www.w3.org/WAI/ARIA/apg/patterns/tooltip/ |
| webdev-install | https://web.dev/articles/install-criteria |
| webdev-richer-install | https://web.dev/articles/web-apps/richer-install-ui |
| webdev-viewport | https://web.dev/blog/viewport-units |
| webdev-vt-baseline | https://web.dev/blog/same-document-view-transitions-are-now-baseline-newly-available |
| webdev-reduced-motion | https://web.dev/articles/prefers-reduced-motion |
| webdev-interaction | https://web.dev/learn/design/interaction |
| webdev-2025-10 | https://web.dev/blog/web-platform-10-2025 |
| chrome-vt-cross | https://developer.chrome.com/docs/web-platform/view-transitions/cross-document |
| chrome-viewport-resize | https://developer.chrome.com/blog/viewport-resize-behavior |
| chrome-select | https://developer.chrome.com/blog/a-customizable-select |
| safari-26 | https://webkit.org/blog/17333/webkit-features-in-safari-26-0/ |
| safari-27 | https://webkit.org/blog/18325/webkit-features-for-safari-27-0/ |
| safari-tp-249 | https://webkit.org/blog/18182/release-notes-for-safari-technology-preview-249/ |
| webkit-push | https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/ |
| mdn-container | https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@container |
| mdn-env | https://developer.mozilla.org/en-US/docs/Web/CSS/env |
| mdn-popover | https://developer.mozilla.org/en-US/docs/Web/API/Popover_API |
| mdn-invokers | https://developer.mozilla.org/en-US/docs/Web/API/Invoker_Commands_API |
| mdn-position-area | https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/position-area |
| mdn-interpolate-size | https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/interpolate-size |
| mdn-prefers-contrast | https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/prefers-contrast |
| mdn-forced-colors | https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/forced-colors |
| mdn-reduced-transparency | https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/prefers-reduced-transparency |
| mdn-id | https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/id |
| mdn-wco | https://developer.mozilla.org/en-US/docs/Web/API/Window_Controls_Overlay_API |
| mdn-launch-handler | https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/launch_handler |
| mdn-share-target | https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/share_target |
| mdn-file-handlers | https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/file_handlers |
| react-193 | https://react.dev/blog/2026/09/09/react-19-3 |
| react-vt | https://react.dev/reference/react/ViewTransition |
| bui-releases | https://base-ui.com/react/overview/releases |
| bui-drawer | https://base-ui.com/react/components/drawer |
| bui-tooltip | https://base-ui.com/react/components/tooltip |
| bui-preview | https://base-ui.com/react/components/preview-card |
| bui-tabs | https://base-ui.com/react/components/tabs |
| bui-autocomplete | https://base-ui.com/react/components/autocomplete |
| bui-animation | https://base-ui.com/react/handbook/animation |
| shadcn-components | https://ui.shadcn.com/docs/components |
| shadcn-base-default | https://ui.shadcn.com/docs/changelog/2026-07-base-ui-default |
| shadcn-aria | https://ui.shadcn.com/docs/changelog/2026-07-react-aria |
| shadcn-drawer | https://ui.shadcn.com/docs/components/base/drawer |
| shadcn-toast | https://ui.shadcn.com/docs/changelog/2026-07-toast |
| shadcn-command | https://ui.shadcn.com/docs/components/base/command |
| shadcn-sidebar | https://ui.shadcn.com/docs/components/base/sidebar |
| shadcn-datatable | https://ui.shadcn.com/docs/components/base/data-table |
| ra-122 | https://react-aria.adobe.com/releases/v1-22-0 |
| ra-dnd | https://react-aria.adobe.com/dnd |
| ra-gridlist | https://react-aria.adobe.com/GridList |
| ra-table | https://react-aria.adobe.com/Table |
| ra-autocomplete | https://react-aria.adobe.com/Autocomplete |
| gmaps-a11y | https://support.google.com/maps/answer/6396990 |
| gmaps-search | https://support.google.com/maps/answer/3092445?hl=en&co=GENIE.Platform%3DDesktop |
| gmaps-directions | https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DDesktop |
| gmaps-urls | https://developers.google.com/maps/documentation/urls/get-started |
| amaps-newsroom | https://www.apple.com/newsroom/2024/07/apple-maps-on-the-web-launches-in-beta/ |
| amaps-shortcuts | https://support.apple.com/en-us/126616 |
| linear-search | https://linear.app/docs/search |
| linear-views | https://linear.app/docs/custom-views |
| linear-refresh-why | https://linear.app/now/behind-the-latest-design-refresh |
| linear-mobile | https://linear.app/changelog/2025-10-16-mobile-app-redesign |
| vercel-guidelines | https://vercel.com/design/guidelines |
| vercel-cmdk | https://vercel.com/changelog/quickly-navigate-the-dashboard-with-shortcuts |
| vercel-nav | https://vercel.com/changelog/dashboard-navigation-redesign-rollout |
| notion-views | https://www.notion.com/help/views-filters-and-sorts |
| notion-shortcuts | https://www.notion.com/help/keyboard-shortcuts |
| figma-actions | https://help.figma.com/hc/en-us/articles/23570416033943-Use-the-actions-menu-in-Figma-Design |
| figma-shortcuts | https://help.figma.com/hc/en-us/articles/360040328653-Use-shortcuts-and-quick-actions |
| figma-hide | https://help.figma.com/hc/en-us/articles/41414918021271-Hide-or-minimize-the-UI |
| raycast-search | https://manual.raycast.com/search-bar |
| raycast-actions | https://manual.raycast.com/action-panel |
| windy-keys | https://community.windy.com/topic/13/keyboard-shortcuts |
| windy-radar | https://community.windy.com/topic/31862/radar-animation-not-working-in-red-forecast-region-of-timeline |
| windy-v49 | https://community.windy.com/topic/43511/what-s-new-in-v49-faster-smarter-and-made-to-fly |
| ff-web | https://foreflight.com/products/foreflight-web/ |
| ff-rubberband | https://support.foreflight.com/hc/en-us/articles/215453597-How-can-a-waypoint-be-added-to-an-existing-route-in-ForeFlight-on-the-Web |
| ff-navlog-winds | https://support.foreflight.com/hc/en-us/articles/203313429-What-criteria-are-required-to-get-winds-aloft-calculations-in-the-Maps-page-NavLog |
| ff-brief-record | https://support.foreflight.com/hc/en-us/articles/13175606540951-Does-ForeFlight-keep-a-record-of-preflight-briefings |
| ff-186 | https://foreflight.com/releases/18-6 |
| ff-logbook-reports | https://support.foreflight.com/hc/en-us/articles/215562547-How-can-Logbook-Experience-Reports-be-viewed |
| ff-logbook-export | https://support.foreflight.com/hc/en-us/articles/215600817-Is-it-possible-to-export-ForeFlight-Logbook-data |
| skyvector-guide | https://skyvector.com/Flight-Planning-and-Filing-Pilots-Guide |
| skyvector-airport | https://skyvector.com/airport/MEM/Memphis-International-Airport |
| gfa-help | https://aviationweather.gov/gfa/help/ |

The table repeats every source in plain text, since a reference link's
definition does not show when the page is rendered.
