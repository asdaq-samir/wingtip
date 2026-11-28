# Android: every screen the Android way

The owner asked on 2026-11-09 for each app to look and feel like its own
platform: "Can you do research on everything and let's make it
consistent look and feel to its platform." On Android the reference is
Material 3 Expressive and Google's own current apps. This page says how
each Wingtip screen is built on Android, from the top of the screen to
the bottom.

The app's data, words, rules and order of content are the same on every
platform (decision 0031). Only the presentation differs here. The engine
works out every figure. The Kotlin draws what the engine and the planner
answer and keeps its own formatting (`format/Format.kt`).

Checked on 2026-11-09 against `material3` **1.5.0-rc01**, Compose BOM
**2026.09**, `targetSdk` **37** (Android 17). Every claim has its source
URL. Some facts could only be read from search-result excerpts of
m3.material.io, because its pages are drawn by JavaScript and a fetch
returns only the title. Those carry **[excerpt]**. Anything that could
not be checked against a primary source is in "Not verified" at the
end, and nothing on this page describes a Google app from memory.

The card rule, the scrolling rule and their tests, the one search and the
airport weather marks hold on all three apps: [rules.md](rules.md).

## Contents

1. [Foundations](#1-foundations): versions, theme, colour, type, shape,
   motion, haptics, targets, insets, back, adaptive layouts
2. [What Google's apps show](#2-what-googles-apps-show-verified): only
   what Google's own pages confirm
3. [The screens](#3-the-screens), one section each
4. [Not verified](#4-not-verified)
5. [Since the one search](#5-since-the-one-search)
6. [Stock components, and what is left hand-built](#6-stock-components-and-what-is-left-hand-built)

---

## 1. Foundations

### 1.1 Versions and what is stable

- Every public API tagged `ExperimentalMaterial3ExpressiveApi` was taken
  out of material3 1.4.0-beta01 ("please switch to 1.5.0-alpha"). So the
  Expressive components exist only in 1.5. 1.5.0-rc01 came out on
  2026-11-04 and fixes bugs only (sliders, `ToggleButton`).
  https://developer.android.com/jetpack/androidx/releases/compose-material3
- These are stable in 1.5 (the alpha that promoted each is in the
  release notes above):
  - `ButtonGroup` and the connected button group
  - `SplitButton`
  - `FloatingActionButtonMenu`
  - `HorizontalFloatingToolbar` and `VerticalFloatingToolbar`
  - `MediumFlexibleTopAppBar`, `LargeFlexibleTopAppBar`,
    `TwoRowsTopAppBar`, `FlexibleBottomAppBar` and `BottomAppBar`
  - `LinearWavyProgressIndicator` and `CircularWavyProgressIndicator`
  - the slot-based `SearchBar` with `SearchBarState`
  - `ExpandedFullScreenSearchBar`, `ExpandedFullScreenContainedSearchBar`
    and `ExpandedDockedSearchBarWithGap`
  - Expressive list items, `SegmentedListItem` among them
  - Expressive menus: `DropdownMenuGroup`, `SelectableDropdownMenuItem`,
    `CheckableDropdownMenuItem` and submenus
  - toggle buttons
  - `MotionScheme` (read it as `MaterialTheme.motionScheme`;
    `LocalMotionScheme` was removed in alpha27)
  - the stateful `Slider(state)`
  - the carousels
  - `ShortNavigationBar` and `WideNavigationRail`
  - pull to refresh
  - `MaterialExpressiveTheme`
- These are **still experimental**:
  - `LoadingIndicator` and `ContainedLoadingIndicator`, and
    `MaterialShapes`. Their promotion was reverted in alpha19, and no
    later note promotes them again.
  - `AppBarWithSearch`
  - `Morph.toPath`
  - the Expressive `TimePicker` (no note says it was promoted)
  - Sources: the release notes above and
    https://developer.android.com/reference/kotlin/androidx/compose/material3/package-summary
- From alpha18 on, the `Material3ExpressiveApi` annotation needs no
  opt-in (release notes above). Keep `@OptIn` for the experimental ones
  confined to `design/` (today `design/Loading.kt`), as
  docs/NATIVE-ANDROID.md says.
- Bump to 1.5.0 stable when it is released. The owner's rule (memory,
  2026-11-09) is to use Google's components, even in an rc, rather than
  our own copies.

### 1.2 Theme and colour: the brand, not the wallpaper

- The theme is `MaterialExpressiveTheme` (`ui/Theme.kt`), with Wingtip's
  own colour scheme generated from `design/tokens.json`.
- **No dynamic colour in the brand looks** (Native, below, is the one
  exception). Material's guidance gives a static brand
  colour scheme to products that want uniformity, and says not to
  harmonise brand colours **[excerpt]**:
  https://m3.material.io/styles/color/dynamic/choosing-a-source and
  https://m3.material.io/styles/color/choosing-a-scheme
- Compose's dynamic schemes (`dynamicLightColorScheme`) are an opt-in
  from Android 12, so leaving them out is the supported path:
  https://developer.android.com/develop/ui/compose/designsystems/material3
- The brand tint is Sectional Blue (#0066CC). Everything tappable is the
  tint, and the container roles are `color.material.*`. The looks are
  Wingtip (the default), Glass Cockpit, Chart ink and Native.
- **Native is Material out of the box** (the owner, 2026-11-10: "Native
  means how they come out of the box, look and behavior wise"): a plain
  `MaterialTheme` with Material You's dynamic scheme on Android 12 and
  later (the baseline scheme before), Material's default `Typography()`,
  `Shapes()` and motion, stock component colours (`ChoiceGroup`), and no
  haptics of the app's own but a warning's. Each place the app sets a
  shape or a feel of its own asks `design/Native.kt`'s `LocalNative`
  once. The 4-dp spacing grid and layout sizes stay: Material has no
  theme role for them. What follows stays fixed in Native too, being the
  chart's content and a state's meaning rather than chrome.
- **The chart's colours never follow the theme.** These are the chart's
  own, so they stay the same at night (`color.chart.*`):
  - the course's magenta #E600E6
  - the airspace blue and magenta
  - the airport symbols
  - the NEXRAD scale
  - the flight categories (`color.category.*`)
- Never tone-map a chart colour into a Material role, and never let a
  surface tint wash over the chart.

### 1.3 Type

- The `Typography` class has 15 baseline roles and 15 `*Emphasized`
  roles, from `displayLargeEmphasized` to `labelSmallEmphasized`. A
  constructor takes a default `fontFamily`.
  https://developer.android.com/reference/kotlin/androidx/compose/material3/Typography
- Material points to Google Sans Flex for the Expressive type scale
  **[excerpt]**: https://m3.material.io/styles/typography/overview
  - Wingtip keeps **Inter**, its brand face (`font` in the tokens).
    Google Sans Flex is Google's own brand face, so do not use it.
- Use Material's slot sizes on Android, not iOS's (the tokens'
  `android` slots, from the 2026-11-09 UI audit):
  - a row at `bodyLarge` (16 on 24)
  - prose at `bodyMedium` (14 on 20)
  - a note at `bodySmall` (12 on 16)
- Use the emphasized roles only for the one figure or title a screen
  is about: the verdict, a card's title, the strip's figures, a big
  hero figure.
- Every size is in sp, so it grows with the phone's font scale. Check
  each screen at the system's largest font size.

### 1.4 Shape

- Material 3 Expressive adds 35 shapes and built-in shape morphing
  **[excerpt]**:
  - https://m3.material.io/styles/shape/overview-principles
  - https://m3.material.io/styles/shape/shape-morph
  - https://m3.material.io/blog/building-with-m3-expressive
- Use shape for **state**: the stock buttons' `shapes` morph on press,
  and a toggled button goes from round to square.
- Do not decorate with shape. `MaterialShapes` is still experimental
  (1.1), so keep it to the loading indicator, which uses it already.
- The corner radii stay the tokens' (`radius.*`). The 28 dp of an
  extra-large shape is Material's sheet and dialog corner, which
  `radius.dialog` already matches.

### 1.5 Motion

- Material 3 Expressive replaces easing curves and durations with
  springs **[excerpt]**:
  https://m3.material.io/styles/motion/overview/how-it-works and
  https://m3.material.io/blog/m3-expressive-motion-theming
  - **Spatial** springs move position, size, rotation and corners, and
    may overshoot.
  - **Effects** springs change colour and opacity, and never overshoot.
  - There are two schemes, expressive and standard, each with fast,
    default and slow springs.
- `MotionScheme.expressive()` is set on the theme, so every stock
  component uses it.
- **The docked sheet included.** The owner (2026-11-09) had stock
  components keep their stock behaviour: decision 0018's ease-out, half
  stop and one size per throw were rules for a hand-built sheet. The
  panel is Material's standard bottom sheet (`ui/sheet/MapSheet`,
  `BottomSheetScaffold`), at its peek or expanded, on the motion
  scheme's springs.
- Use the system's **Remove animations** setting through Compose's
  animator duration scale. It already stills the stock springs.
- A figure changing in place (the ETE, the fuel left, the miles to go)
  is plain `Text`: the hand-built per-digit roll (`design/RollingFigure`)
  is gone (the owner, 2026-11-10: stock components as they are).

### 1.6 Haptics

- Android's haptics principles
  (https://developer.android.com/develop/ui/views/haptics/haptics-principles):
  - prefer clear, rich effects over buzzy ones
  - no haptic at all is better than a buzzy one
  - use the predefined `HapticFeedbackConstants`
  - scale strength to how important the event is
  - be consistent
  - avoid raw `createOneShot` vibrations
- The constants and when each arrived:
  https://developer.android.com/reference/android/view/HapticFeedbackConstants
  - API 30: `CONFIRM`, `REJECT`, `GESTURE_START`, `GESTURE_END`
  - API 34: `TOGGLE_ON`, `TOGGLE_OFF`, `SEGMENT_TICK`,
    `SEGMENT_FREQUENT_TICK`, `GESTURE_THRESHOLD_ACTIVATE` and
    `GESTURE_THRESHOLD_DEACTIVATE`
- Compose's `HapticFeedbackType` has `Confirm`, `Reject`, `ToggleOn`,
  `ToggleOff`, `SegmentTick`, `SegmentFrequentTick`,
  `GestureThresholdActivate`, `GestureEnd` and `ContextClick`
  (compose-ui 1.8):
  https://developer.android.com/reference/kotlin/androidx/compose/ui/hapticfeedback/HapticFeedbackType
- How the tokens' kinds (`haptic.*`, `design/Haptics.kt`) map on
  Android:

  | Kind | Token (Compose `HapticFeedbackType`) | Note |
  |---|---|---|
  | `direct-to` (Direct To / Fly Here taken) | `Confirm` | a key tap below API 30, Compose's own fallback |
  | `warning` (a rule warns) | `Reject` | a long press below API 30; a warning never blocks (decision 0008) |
  | `detent` (the sheet settles a size) | `ContextClick` | not used on Android: the stock sheet has no haptic of its own, and the owner had stock behaviour win (2026-11-09) |
  | `altitude` (a wheel's step) | `SegmentFrequentTick` | a clock tick below API 34; the owner's pick, 2026-11-09 (`altitude/AltitudeSlider`, `altitude/AltitudeAdvisor`) |
  | a switch | none | the stock `Switch`'s own `ToggleOn` / `ToggleOff` |

  Every tap of the app's own goes through `rememberHaptics()` on
  Compose's `LocalHapticFeedback`, a screen's own kind (a clearance
  understood, an entry saved, a waypoint passed, a loop frame crossed) as
  a `HapticFeedbackType` beside it, so no screen writes an SDK fallback
  (reuse audit 2026-11-23, L12). The map's held finger, a MapLibre view's
  listener outside composition, keeps View's `LONG_PRESS`.

- No haptics for scrolling, loading or arriving data.
- The system's haptics switch alone governs them: Remove animations no
  longer turns them off (the owner, 2026-11-10).

### 1.7 Touch targets

- Every target is at least **48 × 48 dp**:
  https://developer.android.com/guide/topics/ui/accessibility/apps
  - Density must not shrink it **[excerpt]**:
    https://m3.material.io/foundations/designing/structure
  - The tokens' `size.tap-target` is 48 on Android.
- Controls keep their stock sizes (decision 0030). Compose's
  `minimumInteractiveComponentSize()` and the stock components make the
  area, so a 32 dp chip still has a 48 dp target. Never pad a control
  up to get there.

### 1.8 Edge to edge, back and configuration

- **Edge to edge** is enforced from target 35. At target 36 the opt-out
  (`windowOptOutEdgeToEdgeEnforcement`) is deprecated and disabled.
  - https://developer.android.com/about/versions/16/behavior-changes-16
  - https://developer.android.com/develop/ui/compose/system/insets
  - Use `Scaffold` and `WindowInsets.safeDrawing`.
  - The map runs under the status bar and the gesture bar.
  - Every panel, toolbar and FAB is padded by the insets.
- **Predictive back** shows the system's animations by default from
  target 36. `onBackPressed` is not called and `KEYCODE_BACK` is not
  sent (behaviour-changes page above).
  - `ModalBottomSheet` and `SearchBar` animate with predictive back
    themselves.
  - Anything custom uses `PredictiveBackHandler`, or
    `NavigationBackHandler` from `androidx.navigationevent` 1.2.0.
  - https://developer.android.com/develop/ui/compose/system/predictive-back
  - https://developer.android.com/jetpack/androidx/releases/navigationevent
- **Close goes back one level** (decision 0015):
  - Every level has its title on top and a close at the end.
  - The system's back gesture is the other way out, with its
    predictive preview.
  - No back arrow is drawn in a top app bar's navigation slot. That is
    the one place Wingtip departs from Material's top app bar.
  - Back steps down the same ladder as close: lower the sheet
    (`MapSheet`'s stock `BackHandler`, the sheet's own motion), then a
    page back (Navigation 3's `NavDisplay` over `MapViewModel`'s back
    stack, `ui/SheetPages`, with its own transitions and predictive
    back; a card in the wide panes by Material's
    `ListDetailSceneStrategy` on the same stack), then leave the app. Overlays are stock `Dialog`s, which Back closes. The
    hand-built shrink-on-back (`design/PredictiveBack`) is gone.
- **Android 17**: activities are no longer recreated for keyboard,
  navigation-mode or colour-mode changes unless they opt in
  (`android:recreateOnConfigChanges`). Dark mode switching must
  therefore come from Compose state, not from recreation.
  https://android-developers.googleblog.com/2026/06/Android-17.html

### 1.9 Adaptive layouts: tablets and foldables

- **Window size classes**:
  https://developer.android.com/develop/ui/compose/layouts/adaptive/use-window-size-classes
  - Width:
    - compact: under 600 dp
    - medium: 600 to under 840 dp
    - expanded: 840 to under 1200 dp
    - large: 1200 to under 1600 dp
    - extra-large: 1600 dp and up
  - Height breaks at 480 dp and 900 dp.
  - Large and extra-large need
    `currentWindowAdaptiveInfo(supportLargeAndXLargeWidth = true)`.
- **Large screens ignore orientation and resizability locks.** From
  target 36, a display of sw600dp or more ignores them. At target 37
  the opt-out is gone. So every Wingtip screen must work in any window
  shape on a tablet.
  - https://developer.android.com/about/versions/16/behavior-changes-16
  - https://developer.android.com/about/versions/17/behavior-changes-17
- **Adaptive library**: `compose-material3-adaptive` 1.3.0 is stable
  (2026-08-12). It added `adaptive-navigation3` scene strategies, and
  its scaffolds handle margins and edge to edge.
  https://developer.android.com/jetpack/androidx/releases/compose-material3-adaptive
- `NavigableListDetailPaneScaffold` and
  `NavigableSupportingPaneScaffold` add navigation and predictive back to
  the list-detail and supporting-pane scaffolds:
  - https://developer.android.com/develop/ui/compose/layouts/adaptive/list-detail
  - https://developer.android.com/develop/ui/compose/layouts/adaptive/build-a-supporting-pane-layout
- How Wingtip uses them is in [§3.17](#317-tablets-and-foldables).

---

## 2. What Google's apps show (verified)

This section has only what Google's own pages confirm. A screen below
takes its layout from these facts and from Material's component
guidance, and nothing else. Most of the full-screen layout of Google's
apps is **not** described on any Google page ([§4](#4-not-verified)).

- **Material 3 Expressive in Google's apps.**
  https://blog.google/products/android/material-3-expressive-android-wearos-launch/
  - Announced 2025-05-13 with "springy" motion, emphasized type and Live
    Updates.
  - The post names Google Photos, Fitbit and Gmail.
  - A dismissed notification drags its neighbours and gives a haptic
    snap.
- **Google's research** (https://design.google/library/expressive-material-design-google-research):
  - 46 studies with more than 18,000 participants.
  - Key elements were found "up to four times faster".
  - Pilots aged 45 and over matched younger users. Most of our pilots
    are in that group.
  - A large Send button just above the keyboard was found 4× faster
    than a small one in the top bar.
  - Two warnings from the same page:
    - Taking the text labels off actions made them harder to use.
    - A scattered layout scored worse than a plain list.
  - What Wingtip takes from it: **big primary actions near the thumb,
    labels kept on actions, plain lists for lists.**
- **Google Maps** (Android):
  - Search box "at the top"; recent searches come back as suggestions.
    "More Filters" sits over the results, and a mini pin opens a place's
    address, hours, phone, website and reviews.
    https://support.google.com/maps/answer/3092445?hl=en&co=GENIE.Platform%3DAndroid
  - Tap the place's "name or address at the bottom", then **Save**:
    https://support.google.com/maps/answer/7280933?hl=en
  - Directions:
    https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DAndroid
    - "At the bottom left, tap Directions."
    - Pick a travel mode.
    - The best route is in blue and the others in grey, each with its
      time on the map. Tap a grey one on the map to choose it.
    - Navigation starts only from where you are; otherwise you get
      "Preview".
  - "To start navigation, tap Start." In navigation, Close is at the
    bottom left:
    https://support.google.com/maps/answer/3273406?hl=en&co=GENIE.Platform%3DAndroid
  - Bottom tabs Explore, You and Contribute:
    https://support.google.com/maps/answer/144349?hl=en&co=GENIE.Platform%3DAndroid
  - Ask Maps (2026-03-12):
    https://blog.google/products-and-platforms/products/maps/ask-maps-immersive-navigation/
    - It is a button that answers in conversation, with "a customized
      map".
    - From an answer you can save, share or get directions.
    - Navigation explains why an alternate route might be chosen (toll
      against time).
- **Pixel Weather**: https://support.google.com/pixelphone/answer/15266029?hl=en
  - The AI "Weather Brief" is at the top. An extreme-weather alert
    takes its place.
  - "Hourly Forecast" comes next, then a 10-day forecast.
  - Detail blocks (AQI, humidity, pollen and more) can be reordered by
    a long press and drag, but never above the brief or the hourly
    forecast.
  - The weather map shows 6 hours of precipitation, with a **timeline
    at the bottom**.
- **Fitbit, now Google Health**:
  https://support.google.com/googlehealth/answer/17068213?hl=en
  - It became Google Health on 2026-05-19, with four bottom tabs:
    Today, Fitness, Sleep and Health.
  - It has a Gemini-built coach.
  - The rebuild promised "more intuitive data visualization" and
    "easier layouts to find information":
    https://blog.google/products-and-platforms/devices/fitbit/fitbit-ai-personal-health-coach-preview/
- **Files by Google**: tapping a category lists its files. It offers a
  grid or a list view, and a top-right More menu with Sort by.
  https://support.google.com/files/answer/9765314?hl=en
- **Google Wallet**:
  - Passes are found by swiping up. "At the bottom, tap Add to Wallet."
    https://support.google.com/wallet/answer/12060038?hl=en
- **Live Updates**: https://developer.android.com/about/versions/16/features/progress-centric-notifications
  - Built on `Notification.ProgressStyle`, for rideshare, delivery and
    navigation.
  - Parts: a title and text giving the ETA, who is driving and the
    state of the journey; a progress bar of segments and points; a
    tracker icon; and actions.
- **Find Hub**: https://support.google.com/android/answer/6160491?hl=en
  - Pick a device "From the listed devices". The map shows where it is.
  - The actions are Get directions, Find nearby (a shape that narrows as
    you get closer), Play sound and Mark as lost.

---

## 3. The screens

Every screen keeps the owner's rules:

- Panels are never moved unasked (0013).
- The docked sheet has FPL, Airport, Airplane and Setup as its first
  row, at pill, half and full (0013, 0018).
- Close goes back (0015).
- Every control has one home (0014).
- No airplane is assumed (0011).
- Warn, never limit (0008).
- Verdict first (0012).
- Labels are Title Case, and the FAA's text is sentence case (0021).
  A word all three apps say is design/wording.json's, as
  `R.string.wording_<key>` (res/values/wording_strings.xml, generated;
  `WordingTest` holds it to rules.md, section 18); a screen's title is
  design/screens.json's `R.string.screen_<id>`.
- The word is "airplane" (0020).
- There are no footnotes (0019).

Where Material would put something somewhere else, the owner's
placement wins, and the difference is noted.

### 3.1 The one search and its results

- **Follow**: Google Maps' search box at the top, with recent searches
  as suggestions and filters over the results (§2), on Material's
  search component.
- **Structure, top to bottom**:
  1. A `SearchBar` at the top of the map, in the status bar's inset. It
     has the leading search glyph, the placeholder ("Airports, fixes,
     places"), and a trailing mic when the voice ask is on: Ask by voice
     (`voice/VoiceInput`), a stock icon toggle checked while it listens,
     the words typed into the field as said. The radio's listening has
     its own mark (`cell_tower`), words and indicator (the owner,
     2026-11-10: two features, no shared look).
  2. Tapping it expands to `ExpandedFullScreenSearchBar`, driven by
     `rememberSearchBarState()`, the slot-based API that is stable in
     1.5. Inside, in order:
     - recent searches as `ListItem`s, each with a leading history
       glyph
     - one row of `FilterChip`s for the kinds: Airports, Navaids, Fixes,
       Places (Maps' filters over the results)
     - results as `ListItem`s, each with:
       - headline: the ident and name
       - supporting text: the city and its distance from the airplane,
         or from the map's centre when no position is known
       - leading: the sectional's symbol in the chart's colours
       - trailing: the flight category's pip for reporting fields
  3. Picking a result collapses the bar, flies the map to it, and opens
     its card ([§3.2](#32-the-airport-card-and-the-airplane-card)).
  4. Asked to pick (Add Stop, a point's Add a Stop After, an end of the
     route), a tap on a result, a Nearest row, a Favorite or a Recent
     picks it rather than opening its card; a field the pick cannot take
     is greyed and disabled, its reason in its detail's place, "Closed"
     (the planner's `closed`, the engine's `field_status`; decision 0043)
     or, for a stop, "Already on the route" (`search/PickRefusal`, the
     web's pickRefusal, 2026-11-21), and a tap on it does nothing.
- **Primary action**: the result row itself. There is no Search button,
  and the keyboard's action key searches.
- **Motion**: the stock bar's expand and collapse, which runs on the
  motion scheme. Predictive back collapses it by itself.
- **Haptics**: none.
- **Type**:
  - the ident at `titleMedium`
  - the name and supporting text at `bodyMedium`
  - section headers ("Recent", "Airports") at `labelLarge`
- **Avoid**:
  - a second search field anywhere (one search)
  - `DockedSearchBar` on a phone; keep it for medium and wider windows,
    as `ExpandedDockedSearchBarWithGap`
  - `AppBarWithSearch`, which is still experimental
  - a hand-made suggestions popup
- **Sources**:
  - https://developer.android.com/jetpack/androidx/releases/compose-material3
  - https://developer.android.com/develop/ui/compose/system/predictive-back-setup
  - https://support.google.com/maps/answer/3092445?hl=en&co=GENIE.Platform%3DAndroid

#### The map's buttons (the owner, 2026-11-11)

- **Where**: just above the search at the right, riding the sheet's
  top edge as it moves (the owner: "just above the search bar on the
  right", "similar to how Apple Maps and Google Maps does it"). The
  position button is the lowest, nearest the thumb; the sparkle (Ask)
  is over it. All the way up they fade away, as Google Maps' do, since
  no map is left to act on. Beside a pane, over a fold or in the strip
  they stay under the status bar at the top right.
- **Google Maps today** (the 2024-2025 sheet redesign; press reports,
  not a Google page, so [§4](#4-not-verified) holds): the locate button
  rides the sheet at the bottom right and the layers button sits at the
  top right under the search. Ours has no layers button (layers are in
  the Map menu, one home, 0014), so everything rides the sheet.
- **Stock parts and wiring**: Material 3 Expressive's
  `VerticalFloatingToolbar` with the stock `FilledIconToggleButton` and
  `FilledTonalIconButton` (40 dp, 48-dp touch targets, nothing grown),
  in `MapSheet`'s `onTop` slot over `BottomSheetScaffold`. A layout
  modifier places them from the stock `SheetState.requireOffset()` at
  placement, so a drag or the sheet's spring moves them each frame with
  no measuring of ours; `AnimatedVisibility` fades them on the sheet's
  `targetValue`. The lowest button is 24 dp over the sheet
  (rules.md section 7).
- **Test**: `androidTest/.../ui/MapButtonsOnSheetTest`.

#### The sheet's carousel: Search and FPL (the owner, 2026-11-11)

- **What**: the sheet has two pages side by side, Search (the one
  search and what it shows with nothing typed) and FPL (the plan), a
  sideways swipe apart, with two page dots under the stock drag handle
  (rules.md records the decision). The FPL page has no field of its
  own: Add Stop and Find bring the Search page and open its field.
  With no route the FPL page is the plan with its empty rows and its ✕,
  which goes back a level to Search (no "Plan a Flight" of its own, the
  owner, 2026-11-11). A route made, opened or changed from anywhere
  (Fly Here, Depart From, Direct To, Add Stop, a link) brings the FPL
  page, the route's points its key; a card's route action closes the
  cards onto it, so Fly Here to the same airport again shows it too;
  clearing it leaves the page as it is. A page put away gives up the
  focus, so the keyboard goes down. A card opens over both pages,
  and ✕ or Back comes back to the page it was opened from. At the peek
  the sheet shows the dots and the page's first row: the search's, or
  the plan's bar.
- **Stock parts and wiring**: Compose foundation's `HorizontalPager`
  (`ui/SheetCarousel`) as the NavDisplay's Home entry, its
  `PagerState` held by `SheetNav` so it outlives the cards over it and a
  rotation; both pages stay composed (`beyondViewportPageCount = 1`), so
  each keeps its own scroll and the one search still takes an ask made
  from the plan. The pager takes only a sideways drag; an upward or
  downward one stays with `BottomSheetScaffold` and the page's list
  through the stock nested scrolling. Material 3 1.5.0-rc01 has no page
  indicator for a phone (only Wear's `HorizontalPageIndicator`), so the
  dots are the pager's state drawn in the theme's colours: each a
  `selectable` tab, 48 dp a side with an 8 dp dot (nothing grows), read
  as "Page 1 of 2, Search". The strip layout, whose field and timeline
  are its search and plan, has no carousel.
- **Deep links**: `fpl` opens the FPL page; `search` (and the old
  `airport`) the Search page (`OpenScreen`).
- **Test**: `androidTest/.../ui/SheetCarouselTest`, and `SheetNavTest`
  for the stack over the carousel.

### 3.2 The airport card and the airplane card

- **Follow**: Google Maps' place sheet. Its documented parts are the
  name and address at the bottom of the screen, Save, and Directions at
  the bottom left (§2). Use Material's standard bottom sheet for a card
  that lives with the map, and the modal sheet for a card over another
  card. The rest of Maps' current place sheet (the photo strip, the
  rating line, the exact button row) could **not** be confirmed from a
  Google page. Check it on a current phone before matching it closely
  ([§4](#4-not-verified)).
- **Structure, airport card** (inside the Airport tab, sheet raised;
  `ui/AirportScreen`):
  1. The drag handle, then the tabs row (owner's, unchanged).
  2. The title row:
     - the ident and name at `headlineSmallEmphasized`
     - beneath it: city, elevation, and the chart's towered or
       untowered symbol
     - at the end: Share, then Close (0015)
  3. The flight category and METAR age as an `AssistChip`-sized pip
     row: the category in `color.category.*`, never the theme's
     colours.
  4. **The action row**, the `CARD_ACTIONS` order: Fly Here, Add Stop,
     Call, Address.
     - It is a `ButtonGroup` of four labelled buttons. The first is
       filled (`Button`), with the engine's ETE in its label when an
       airplane is chosen and no ETE when none is (0011). The others
       are `FilledTonalButton`s.
     - The labels stay: Google's research found that taking text off
       actions hurt.
     - Overflow goes into the group's own overflow menu, never a fifth
       button.
     The row is in the card under its head and facts, not docked at the
     sheet's foot, so it is in sight at half (audit AND-1, 2026-11-14).
  5. Under the buttons the field's report in one line
     (`AirportWeatherLine`): its category chip, then "Ceiling 1,800 ft ·
     310°T 4 kt · 1255Z"; then the page of the tab picked. The tabs float
     at the foot of the card in sight, as the web's and the iPhone's
     (C1, the owner, 2026-11-14, which replaced T4's tab row under the
     buttons; `ui/AirportTabs`' `AirportTabBar`): Info, Weather, Runways
     and Charts, Material 3 Expressive's `HorizontalFloatingToolbar`
     holding `ShortNavigationBarItem`s, each glyph over its word and the
     picked one in the stock indicator. At half the card's own foot is
     below the window, so the bar is lifted over the window's foot
     (`sheet/SheetFoot`'s `InSightFoot`). Weather has a `Badge` in the
     field's own report's flight category (none without one), Charts a
     `Badge` with its count (the d-TPP's plates and the diagram); each
     tab's content description says the hint, "Weather, MVFR",
     "Charts, 9". Info starts with the pictures, then the frequencies,
     the details, the NOTAMs and the fuel; Charts with the airport
     diagram.
  6. The body is `ListItem` rows inside `SegmentedListItem` groups:
     - runways with their winds, which the engine works out
     - frequencies, each with a trailing copy `IconButton`
  7. Image tiles for the diagram and plates as a
     `HorizontalMultiBrowseCarousel`.
- **Structure, the airplane card** (a tracked airplane tapped on the
  map, `ui/MapCard`; and the Airplane tab):
  1. The title row: callsign or N-number at `headlineSmallEmphasized`,
     then the type, with Close at the end.
  2. The figures row: altitude, groundspeed and track, as the planner
     and engine answer them. These are `titleLargeEmphasized` numbers
     with `labelMedium` captions, the way Fitbit's top stats sit "at a
     glance".
  3. Actions as a `ButtonGroup`: Track first and filled, then the
     card's others from `CARD_ACTIONS`.
  4. Details in `ListItem`s.
- **Structure, an N-number's card** (`airplane/AirplaneCard`, the owner's
  P1 of 2026-11-14, as the web's): the N-number with "Piper PA-28-140,
  1971" under it from the FAA's record, asked by itself
  (`/api/traffic/registered`) and drawn at once; its Planespotters.net
  photo with its photographer only where that call answers; Fly This,
  Follow (its takeoff and landing watches), Favorite and Share as a
  `ButtonGroup`; the tabs Flights, Info and Figures (its checklists under
  its figures); and one status line under them, "Checking whether it's in
  the air…" until the live find answers, then in the air, where it last
  landed, or not heard in six weeks (`AirplaneLookup`'s `statusLine`).
  Flights lists its past flights by its ICAO address, each with ▶, which
  plays it on the map with its path behind it (`PastFlightReplay`, its bar
  over the map). Info is its public record in groups: Registration (the
  owner named only on the pilot's own airplane or for an organisation,
  else its kind and state: rules.md 17, decision 0055), Airplane, Engine,
  Airworthiness, Usually Based At, Safety History (the NTSB's cases, each
  its CAROL report), Ownership History and Documents Filed
  (`airplane/AirplaneInfo`). The search's registry row draws the record's
  type at once with the same status after it.
- **Primary action**: the first, filled button of the row.
  - **Fly Here** on an airport.
  - **Direct To** on a point.
  - It is always in the same place, so it is reached without looking.
- **Motion**: the button group's neighbours make room for a pressed
  button (the stock behaviour), and a button's shape morphs on press.
- **Haptics**: `Confirm` when Fly Here or Direct To changes the route
  (`haptic.direct-to`).
- **Avoid**:
  - icon-only actions
  - more than four buttons in the row
  - a back arrow
  - inventing a "Directions"-style sheet the owner has not asked for
  - showing ETE or fuel on Fly Here without an airplane
- **Sources**:
  - https://support.google.com/maps/answer/7280933?hl=en
  - https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DAndroid
  - https://design.google/library/expressive-material-design-google-research
  - https://raw.githubusercontent.com/material-components/material-components-android/master/docs/components/BottomSheet.md
  - https://developer.android.com/jetpack/androidx/releases/compose-material3

### 3.3 The flight plan and route editing (FPL tab)

- **Follow**: Material's standard bottom sheet beside the map, and
  Google Maps' directions. Maps draws the chosen route in a strong
  colour and the others greyed, picks one by a tap on the map, and puts
  Start at the foot. Decision 0029 keeps the FPL sheet's own layout.
- **Structure** (the web's FPL since 2026-11-21, Material in idiom):
  0. **The head** (`ui/PlanPage`, `ui/PlanPills`): the card's top app
     bar titled "Flight Plan", Search in the ←'s place at its start (back
     to the one search, the route kept; `CardPage`'s `navigationIcon`) and
     ✕ at its end, which asks "Clear Route?" in Material's `AlertDialog`
     before the route goes (`route/ClearRouteAsk`). Under the title the
     pills, each Material's outlined split button (`SplitButtonLayout`:
     the word the leading button, the glyph the trailing one): the
     airplane, its ⓘ the airplane's card; the cruise altitude (FL-045),
     the Altitude Advisor on a tap and the Profile at its end; and when
     the flight leaves, one outlined button showing the time ("Now" or
     "15:00") that opens Material's `TimePicker` in its `TimePickerDialog`,
     Set for the next time the clock reads it (`plan/DepartTime`), Now for
     the planner's now. The row scrolls sideways rather than squeeze a pill.
  0a. **The foot** (`ui/PlanFoot`), the Scaffold's bottom bar, so it stays
     while the route scrolls under it: Material 3 Expressive's
     `HorizontalFloatingToolbar` with Brief, Nav Log and More, each
     labelled, over the figure strip. Brief's glyph carries Material's
     `Badge` with what the Brief found to act on, every stop and caution
     of the Go / No-Go (`BriefModel.State.found`, the web's findingRows),
     red with a stop among them, the caution ink where all are cautions;
     the Go / No-Go is asked for the plan's departure time (`depart`).
     More (`route/PlanMore`) holds Route
     Options (`route/RouteOptionsCard`, the planner's `/route-options`,
     each with Use) and Share Link; no Open in ForeFlight, which has no
     Android app. File stands beside the toolbar, a separate
     `FilledTonalButton` with its glyph and word, greyed until the plan
     can be filed (an airport to leave from, its nav log in;
     `PlanFiling.fileable`): the floating action button it was has no
     disabled state, so it came and went and the bar moved with it. It
     opens **File Flight Plan** (`filing/FilingPage`): FAA Form 7233-4 a
     flight to a group of `ListItem`s, item by item as AIM Appendix 4
     names them, every item the engine's (`filed_speed`, `filed_level`,
     `filed_route`, `filed_times`, `filed_dof`; `plan/PlanFiling`), the
     persons on board a number field, Copy the Flight Plan, File with
     Flight Service where the gateway has it connected and the pilot is
     signed in (its reference on the row), then 1800wxbrief.com and Flight
     Service's numbers (AIM 5-1-1, 5-1-5, 5-1-6). In the air the toolbar
     goes and the strip stays.
  1. The tabs row.
  2. The route box:
     - the route as `InputChip`s, one per point, removable with the
       chip's trailing close
     - on the pills' first line: Routes, Brief and •••, as 0029 and the
       route-box rule say. Routes and Brief are `FilledTonalButton`s,
       and ••• is an `IconButton` opening a `DropdownMenu` of grouped
       items (`DropdownMenuGroup`) with share, print, nav log and ✕.
  3. The altitude (the owner's ForeFlight-style spec, 2026-11-10;
     `altitude/`): a **Profile** `ListItem` that opens the Profile card,
     then the **Altitude Advisor**, one `ListItem` per altitude with its
     time, fuel and head or tail wind, Fastest and Most Economical
     marked, the one flown on a `RadioButton`, a row outside the legal
     altitudes kept with its warning (warn, never limit), and All
     Altitudes for the wheel's every row. The rows are the engine's
     `altitude_advisor`; the cruise is written FL-045 (0009). The
     Profile card (`altitude/ProfileCard`) draws the route from the side
     with Compose's `Canvas` -- the ground, Class B, C and D, the plan's
     line from `plan_profile` -- beside Material's stock `VerticalSlider`
     (1.5.0-rc01) through the legal altitudes. Scrubbing previews the
     clearance (`profile_clearance`: red within 100 ft, amber within
     1,000 ft, ForeFlight's display defaults) and says it in words, which
     TalkBack reads as the slider's state; **Set** flies it, **Auto** (in
     flight) brings the preview to the airplane's altitude. A waypoint
     tapped (48 dp targets at the chart's foot) opens the app's
     `ModalBottomSheet` (`altitude/LegAltitudeSheet`) with Start At or
     Cross At (`ChoiceGroup`), a stock `Slider` and the engine's
     `altitude_change` line: where the change is flown, and with the
     picked airplane (the planner's altitude line's `aircraft`, as on the
     iPhone and the web) its time and fuel from the airplane's figures and
     the leg's ground speed, burn and air; with no airplane the geometry
     alone. Cross At goes to the planner as `altitudes`,
     Start At as `altitude_starts`. The planner's side view has no obstacles
     yet, so none are drawn.
  4. Route options (the Routes button): cards in a
     `HorizontalMultiBrowseCarousel`, each a route with the engine's
     figures. On the map, the chosen route is in the course's magenta
     and the others are grey and tappable, as Maps shows alternates.
     **Use** is the card's filled button.
  4a. **The route as a timeline** (`ui/PlanSummary`'s `RouteStops`,
     `ui/RouteTimeline`; the web's FPL timeline, 2026-11-19 to 21): the
     route's `SegmentedListItem`s joined by one solid line in the course's
     magenta (`WingtipColors.Chart.Course`), drawn over each row at its
     leading mark and on through the list's gaps, each field's mark a dot
     in its flight category's colour (the field's card, `plan/RouteFieldFacts`).
     At a row's end its times and its ⋮ (`RoutePointMenu`): the departure's
     leave time, each stop's landing and "Leaves 11:33", a tap that opens
     Material's time picker and sends the stop's minutes on the ground as
     the planner's `ground` (`plan/PlanGround`), the destination's landing;
     a time zone said on every time only once a point keeps another zone
     than the departure's ("13:00 MST", `plan/StopTimes`). No times without
     an airplane (0011). **Procedures on the line** (2026-11-21, the web's
     and the iPhone's): once a field's card says it is open (0043), its
     row has Material's `AssistChip`s "Land RWY 24" and "Takeoff RWY 06",
     each a `DropdownMenu` of its open runway ends with Into the Wind
     first (`AirportReads.windEnd`, the engine's gonogo_runway_in_use), a
     stop's landing then its takeoff, and "+ ARR", "+ APCH", "+ DEP" for
     each kind it publishes and the route has none of
     (`ui/TimelineFieldParts`; a procedure's transitions open in the
     menu's place). A procedure picked is rows of the line
     (`ui/TimelineProcedureRows`), an arrival's and an approach's before
     the field, a departure's after it: its head (the kind and field in
     the procedure's indigo over its name, a tap its kind's menu) and a
     row a fix, an indigo ring, its roles, its altitude (the pilot's
     crossing, else the engine's altitude_lines words) and its ⋮: Direct
     To (Fly as Charted once direct; the fixes before it said skipped) and
     Cross at… (Material's `AlertDialog`, the engine's altitude_typed).
     `plan/PlanProcedures` holds the picks, runways, direct fixes and
     crossings and sends them with the nav log (`procedures`, `runways`,
     `patterns`, `crossings`, `wind_runways`); `plan/RouteProcedures`
     asks each open field's list and each pick's drawing once. An
     approach's Brief, Dry Run and Plate, and an Undo for a procedure
     removed, are not ported yet.
  5. Legs as `ListItem`s (`route/RouteLegs`). Each has a leading
     waypoint symbol, the leg's figures, and a trailing drag handle.
     Long press drags to reorder; a swipe removes the leg and shows
     Material's `Snackbar` with an Undo action (`route/RouteUndoSnackbar`,
     through the screen's `SnackbarHostState`; the owner, 2026-11-10:
     stock over the hand-built undo row). Only an edit that took something
     away puts one up, in the web's words: "KJVL Removed", "Route
     Cleared", "Route Replaced" (Fly Here, Depart From, a route typed, a
     link or a trip's leg, `route/ReplaceRoute`), "Direct to KMSN"; an
     added or moved stop and a field's fuel set are quiet steps, taken back
     by the wide window's Undo (`RouteUndo.Kind.loud`; the owner,
     2026-11-21). Each step carries the fuel set at the fields
     (`PlanTanks`), so an Undo puts the gauges back with the route. Problems still show where they
     happen.
  6. The figure strip at the sheet's foot, under the toolbar: To, Dist, ETE, Trk and,
     whenever the airplane's position is known, GPS Alt (no To in
     flight; `flight/StripTrack`): Track in the fuel's place, the web's
     (2026-11-21), magnetic, the engine's on the route or the fix's true
     course less the engine's WMM variation, "—" below flying speed; no
     time with no airplane (0011).
  6a. **The fuel in the tanks** (`ui/FuelTanks`, `plan/PlanTanks`): a
     `SegmentedListItem` a field, its determinate `LinearProgressIndicator`
     the share left and the gallons ("−12 gal" past empty, the error
     colour under the reserve), every figure the engine's
     `fuel_in_tanks`, each gauge held to the reserve of its own flight
     and the destination's to an IFR alternate's fuel too (the totals'
     hops' `reserve_gal` and `alternate.fuel_gal`, `PlanTanks.Figures`);
     a field the airplane leaves a tap to set its fuel
     in Material's `AlertDialog` (Full / No Fuel / Gallons as a connected
     button group, a number field), sent as the planner's `tanks`. Add
     Fuel Stops (every flight's, in one plan: the planner checks them
     itself, claude/fuel-engine's fuel rounds) or Remove Fuel Stops
     under Add Stop (`route/FuelStops`); a flight short with no stop in
     reach says so in the row's place ("No fuel stop in reach on KMSN →
     KDLH", "Too little fuel on board for C81 → KDLH", the totals'
     `no_fuel_stop`). The plan's ••• Clear Route
     asks "Clear Route?" in Material's `AlertDialog` first.
  7. **The alternate** (IFR, 2026-11-10; `alternate/`): the route's
     `SegmentedListItem`s end, under IFR, with the alternate filed (a tap
     to its airport card, the card rule) or **Add Alternate**, which
     opens the Brief's Alternate, where the web files one. The filed
     alternate is kept beside the plan (`PlanAlternate`, with the
     destination it is for, so a new destination drops it) and goes to
     the planner's nav log as `alternate`, as the web's address does.
- **Primary action**:
  - Brief, the foot's toolbar's first, where the web's tab bar has it.
  - On a medium or larger window, a `HorizontalFloatingToolbar` over
    the map carries Undo, Redo and Add Point while the plan is open
    (`route/RouteToolbar`; the owner, 2026-11-09).
- **Motion**: chips enter and leave with the motion scheme. A dragged
  row lifts by elevation and settles with the standard scheme.
- **Haptics**:
  - `GestureThresholdActivate` when a long press picks a row up
  - `SegmentFrequentTick` on the altitude slider's and the Advisor's steps
  - `Confirm` when the route changes from a card
- **Warn, never limit**: an altitude over the ceiling, into a
  restricted area or above oxygen altitude is accepted. A `Reject`
  haptic and a warning row in `color.chart.warning` give the reason and
  its source.
- **Avoid**:
  - a FAB on the FPL tab (the actions have their homes)
  - moving the nav log inline (0029)
  - sliders for discrete settings (0017)
- **Sources**:
  - https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DAndroid
  - https://developer.android.com/jetpack/androidx/releases/compose-material3
  - https://developer.android.com/develop/ui/views/haptics/haptics-principles

### 3.4 The nav log

- **Follow**: a dense data list with figures in rows, on Material's
  list items. Google's apps put the list first and the chart after it
  (Fitbit's "at a glance" top stats).
- **Structure** (opened from •••, a full-height `ModalBottomSheet`,
  `WingtipSheet`):
  1. A `MediumFlexibleTopAppBar`: title "Nav Log", the route as its
     subtitle, Share and Close at the end. It collapses to a small bar
     on scroll (`exitUntilCollapsedScrollBehavior`).
  2. A totals row: distance, ETE and fuel, from the engine.
  3. One `ListItem` per leg:
     - headline: from → to
     - supporting: course and heading, or magnetic course only when
       there is no airplane (0011)
     - trailing: distance, then ETE and fuel when an airplane is set
     - The selected leg expands to its shorthand leg grid ("compact",
       memory).
  4. The streamed lines fill in as they come
     (`api/NavLog.kt`), each with a `LoadingIndicator` until it is
     answered.
  5. Under IFR with an alternate filed, the leg on to it after the
     route's legs (`AlternateLegRow`, the same tabular figures): the
     planner's, from the engine's `navlog_alternate_leg`, its fuel in the
     totals (14 CFR 91.167(a)(2)), "in still air" where the winds were
     not had.
- **Primary action**: Share, in the top bar's actions
  (`share/NavLogShare`, the web's nav log Share since 2026-11-21): a
  `DropdownMenu` with Share Link, Nav Log as Text (the sharesheet) and
  Print Nav Log, Android's print framework (`PrintManager` over a
  `WebView`'s print adapter, every printer and Save as PDF;
  `share/NavLogText` writes the text and the page). No checkpoints for
  ForeFlight: it has no Android app. Nothing else is a primary on a
  read-only log.
- **Type**: the figures use `bodyLarge` with tabular figures
  (`fontFeatureSettings = "tnum"`), so columns line up.
- **Avoid**:
  - a table with horizontal scroll on a phone
  - smaller text to make it fit
  - a back arrow
- **Sources**:
  - https://developer.android.com/jetpack/androidx/releases/compose-material3
  - https://blog.google/products-and-platforms/devices/fitbit/introducing-the-all-new-fitbit-app/

### 3.5 Brief, Go / No-Go and Ready to Fly

- **Follow**: Pixel Weather. The AI brief is at the top, an alert takes
  its place when there is one, and detail blocks sit below that can
  never move above it. That matches decision 0012 exactly.
- **Structure** (Brief: `ui/BriefScreen`, BriefGlance first):
  1. A `LargeFlexibleTopAppBar` titled "Brief", with the route as its
     subtitle and Close at the end. It collapses on scroll.
  2. **The verdict**: Go, Go with Care, or No-Go, from the engine's Go
     / No-Go.
     - It is set at `displaySmallEmphasized` on a container in the
       verdict's colour.
     - At most three one-line actions follow, as `ListItem`s with
       trailing chevrons. Each opens the fix.
  3. The Ask field straight under the verdict, an `OutlinedTextField`
     with a mic.
  4. The risk in words, at `bodyLarge`.
  5. Glance cards, each a `Card` with a title, one figure and one
     line:
     - weather en route
     - winds aloft
     - icing (`brief/IcingRows`)
     - the departure window (`brief/DepartureWindowStrip`: an hour per
       `FilterChip` in a `LazyRow`, single-select)
     - NOTAMs
     - TFRs
  6. Under IFR, **Alternate** (`alternate/AlternateRows`, the web's
     AlternateSection): the planner's `/api/alternate` at the nav log's
     ETA and the airplane's cruise (none asked without an airplane, 0011),
     every rule the engine's (`ifr_alternate_window`,
     `ifr_alternate_destination`, `ifr_alternate_check`). `ListItem`s:
     whether the destination needs one (91.169(b)) with its TAF; the one
     filed, how it stands at its minimums (91.169(c)), its TAF, its own
     minimums page and Take It Off; then Alternates That Will Do, each
     filed with a tap and the route planned again. The Go / No-Go is asked
     with the alternate, so its 91.169 finding is the planner's.
  7. Detail folded under a tap (a `ListItem` that expands).
  8. The FAA data out of cycle (`brief/DataCycles`, the web's
     dataWarning): the planner's map ages' `data_cycles`, each judged
     again on the phone's day by the engine's `data_cycle`, said in one
     caution line ("FAA data out of date: charts and procedures"; 14 CFR
     91.103), in BriefGlance's caution row (§3.21).
- **Ready to Fly** (`ready/`): a checklist of what is still missing,
  each a `ListItem` with a leading state glyph and a trailing "Fix"
  `TextButton` (`ReadyFixer`), at the top of the Brief when the plan is
  not complete. Its rules are the engine's.
- **Primary action**: the verdict's first action. On a phone with the
  keyboard up, Ask's send sits above the keyboard (Google's 4× finding
  for a Send button near the keys).
- **Motion**:
  - The verdict comes in with the standard scheme's effects spring, a
    fade and no overshoot. A verdict must not bounce.
  - Cards stagger in with the expressive spatial spring.
- **Haptics**:
  - `Reject` once when the verdict turns to No-Go while the pilot is
    looking at it
  - nothing for Go
- **Avoid**:
  - pushing the verdict down with a new section (0012)
  - more than three actions
  - a red full-screen block, because No-Go warns and never stops the
    plan (0008)
  - a disclaimer footer (0019)
- **Sources**:
  - https://support.google.com/pixelphone/answer/15266029?hl=en
  - https://design.google/library/expressive-material-design-google-research

### 3.6 NOTAMs

- **Follow**: Files by Google's category list, filterable, with a sort
  in the top bar's menu (§2), on Material's lists and chips.
- **Structure**: these come from SWIM only (0023).
  1. A `MediumFlexibleTopAppBar` titled "NOTAMs", with the airport or
     route as subtitle, a sort menu and Close.
  2. One row of `FilterChip`s: Runways, Taxiways, Navaids, Airspace,
     Obstacles, Procedures, TFRs, and Active Now.
  3. Grouped `SegmentedListItem`s per airport or leg:
     - headline: the plain-words summary, in sentence case with the
       FAA's codes kept (0021)
     - supporting: the effective times in Z
     - leading: a badge in `color.badge.*`
     - The raw NOTAM is shown as sent (CLAUDE.md, Writing) on expanding
       the row.
- **Primary action**: none. This is a reading list, and its filter chips
  are the controls.
- **Avoid**:
  - reformatting the raw text
  - a toast for a fetch failure; use `ProblemLine` in place
- **Sources**:
  - https://support.google.com/files/answer/9765314?hl=en
  - https://developer.android.com/jetpack/androidx/releases/compose-material3

### 3.7 Weather and the radar loop

- **Follow**: Pixel Weather's map. The precipitation is over the map,
  with **a timeline at the bottom** you scroll (§2).
- **Structure**:
  1. The map, the chart under the NEXRAD in the chart's own scale
     (`color.chart.nexrad-*`).
  2. The map's buttons on the `VerticalFloatingToolbar`, riding the
     sheet's top at the right, the position button nearest it (see
     "The map's buttons" under [§3.1](#31-the-one-search-and-its-results)).
  3. At the foot, over the sheet's pill, a `HorizontalFloatingToolbar`
     in the banner's capsule (`radius.banner`):
     - a Play/Pause `IconToggleButton`
     - the frame's time in Z and local
     - a `Slider` stepped to the frames (stateful `Slider(state)`,
       stable in 1.5), whose steps tick
  4. Weather layers (METAR pips, NEXRAD, satellite, AIRMETs, PIREPs)
     are chosen in the Map menu (one home, 0014). They are
     `CheckableDropdownMenuItem`s in a `DropdownMenuGroup`.
- **Primary action**: Play, at the left of the toolbar, under the
  thumb.
- **Motion**: frames cross-fade with the effects spring (no overshoot).
  The toolbar enters with the spatial spring.
- **Haptics**: `SegmentTick` on each frame while dragging.
- **The slider is right here** even under 0017, because time is a
  continuous scrub, not a discrete setting.
- **Avoid**:
  - restyling the NEXRAD into the theme
  - a full-screen weather page that hides the route
- **Sources**:
  - https://support.google.com/pixelphone/answer/15266029?hl=en
  - https://developer.android.com/jetpack/androidx/releases/compose-material3

#### Airport weather marks on the map (2026-11-10)

On the map (MapLibre symbol layers, `StationLayer`), the owner's pick of 2026-11-10. Each reporting field wears its flight
category as a ring about 4.5 points wide round the chart's own symbol
(Halo, the default), or ForeFlight's filled dot in its place (Dot). From
zoom 10 in, a station model adds the wind barb (the engine's `wind_barb`:
flags, barbs and half-barbs to the nearest 5 kt, a circle for calm,
FAA-H-8083-28A 25.2.3.4.5) and two lines, the visibility with its weather
("2 SM BR") and the ceiling with its cover ("OVC 008", "VV 002", from the
planner's `ceiling_cover`). Farther out, from zoom 6, the barb is drawn
only where the engine's `wind_arrow` earns one (10 kt or more, or
gusting), smaller there and giving way to its neighbours (the owner,
2026-11-12: barbs in place of the arrows, as the web); a variable wind is
written "VRB05". The barb is red only where the field's `least_crosswind` is
more than the picked airplane's demonstrated crosswind (its POH's, on
`/api/aircraft-profiles`), and never red with no airplane or no figure. An
amber ↓ marks a plan's field whose TAF for the pilot's time there is worse
than its METAR now (`weather_worse`), the IFR alternate filed among them:
its METAR now against its TAF at its own ETA, from the planner's briefing
of the leg on to it, leaving the destination at its ETA (`map/RouteWorse`). The weather comes on the map's own
`/api/airports/in-view` answer (`weather`), the same for every app; the
shared fixture is `apps/web/src/lib/fixtures/airportWeatherMarks.json`. A
screen reader says each field's category and wind ("KJVL, IFR, wind 220
at 18 gusting 26"). The Map Settings card has Airport
Weather (Off, Halo, Dot, Station; a `ChoiceGroup`) and three switches,
all on, kept in DataStore (`AirportWeatherStore`).

A mark whose METAR was heard longer ago than the engine's freshness for a
METAR (`kept_age`'s "weather", AIM 7-1-28's hourly report) wears the
chart's grey for a field not known in place of its category's colour, and
a Material `Badge` at the top of the map, beside the receiver's, says
"Airport weather: Fetched 1 h 12 min ago" in the caution colour
(`map/WeatherAge`, the offline audit's gap 7).

### 3.8 The emergency assistant

- **Follow**: no Google consumer app is a fair model. Use Material's
  plainest pattern: a full-screen sheet with one large primary action
  near the thumb (Google's research on big, close actions).
- **Structure** (`emergency/`):
  - There is no map button (0010). It opens from the airplane's
    Emergency row and from Ask.
  - In order:
    1. A `ModalBottomSheet` at full height, titled "Emergency Assistant", with
       Close.
    2. The nearest suitable fields from the engine as `ListItem`s, each
       with distance, bearing and the runway, and the glide ring's
       answer (`GlideRingRow`). The first row is the engine's pick.
       Each row says the field's reported visibility as the web's does
       ("Visibility 10+ sm", from `visibility_sm` and `visibility_plus`;
       nothing where the report has none).
    3. The airplane's own emergency checklists
       (`EmergencyGuidance`).
    4. The frequencies (121.5, the nearest facility) with copy and
       call.
  - The bottom bar is a `FlexibleBottomAppBar` holding one
    full-width filled **Direct To** to the top field.
- **With no planner** the fields come from the cycle packs on the phone
  (`emergency/PhoneFields`), ranked by the same `best_fields`, with
  "From this phone, without weather" under the title: no METAR, runway or
  frequency is made up, and a field's height is the packs' terrain under
  it, so the reach errs short. Nearest does the same.
- **Primary action**: Direct To in the bottom bar, the same place every
  time.
- **Type**: `headlineMediumEmphasized` for the top field. Nothing
  smaller than `bodyLarge`.
- **Motion**: the standard scheme only, with no bounce.
- **Haptics**: `Confirm` on Direct To, and nothing else.
- **Avoid**:
  - a map button (0010)
  - more than one primary action
  - animations that delay content
- **Sources**:
  - https://design.google/library/expressive-material-design-google-research
  - https://developer.android.com/jetpack/androidx/releases/compose-material3

### 3.9 The logbook

- **Follow**: Material's list-detail. On a phone, a list then a detail.
  On a tablet, `NavigableListDetailPaneScaffold`.
- **Structure** (`logbook/`):
  1. A `LargeFlexibleTopAppBar` titled "Logbook", with the totals
     (hours, landings) as the subtitle, a search action, and Close. It
     collapses on scroll.
  2. Currency at the top as a `Card`: day, night and IFR, each "Current
     until …" or "Not current". These come from the server today
     (gateway) and from the engine after #482.
  3. Entries as `ListItem`s grouped by month (sticky headers):
     - headline: date and route
     - supporting: the airplane and remarks
     - trailing: the time
  4. A new entry (`LogbookForm`) opens as a full-height sheet with its
     fields.
  5. Flights recorded automatically arrive as drafts (`DraftEntry`) at
     the top, with Keep and Discard. The recorder (`FlightRecorder`)
     keeps only the last ten minutes until the airplane first reaches
     flying speed (the engine's `underway`), as the iPhone's does, and the
     engine reads the track only once it has flown, off the main thread. A logged flight is linked to the
     saved flight whose ends are its route's, and its flown track is sent
     to it (PUT /api/flights/{id}/track). Where that fails (no signal
     after landing), the track is kept on the phone (`UnsentTracks`,
     written before the recorder lets its copy go), Flight Logged says so
     with Try Again, and WorkManager sends it once there is a network,
     the app in front or not (`UnsentTracksWorker`, its network
     constraint and backoff); signing out erases it with the recording
     (`PhoneWipe`).
  6. A delete offers Undo in Material's `Snackbar`, in the screen's
     `Scaffold`; the delete is sent once it is let go.
- **Primary action**: an `ExtendedFloatingActionButton` "Add Flight" at
  the bottom end. It shrinks to an icon FAB while the list scrolls
  (`expanded` from the list state).
- **Haptics**: `Confirm` when an entry is saved.
- **Avoid**:
  - a FAB over the map; it lives on this screen only
  - computing currency in Kotlin
- **Sources**:
  - https://developer.android.com/develop/ui/compose/layouts/adaptive/list-detail
  - https://developer.android.com/jetpack/androidx/releases/compose-material3

### 3.10 The coach

- **Follow**: the Google Health coach. The coach lives in the app, its
  messages come at the moments they matter, and its data is easier to
  read (§2). The exact layout of the coach screen could not be
  confirmed.
- **Structure** (`coach/`):
  1. A `MediumFlexibleTopAppBar` titled "Coach", with Close.
  2. Today's message: one card at `titleLarge` and a line of reasons.
  3. Approaches flown and debriefs (`CoachApproaches`,
     `CoachDebriefs`) as `ListItem`s, each opening its debrief.
  4. Lessons as a `HorizontalMultiBrowseCarousel` of cards.
  5. The Ask field at the foot, its send above the keyboard.
- **Primary action**: the message's own action ("Fly it in the dry
  run"), a filled button inside the card.
- **Avoid**:
  - chat bubbles for the whole screen
  - a coach figure the engine did not give
- **Sources**:
  - https://support.google.com/googlehealth/answer/17068213?hl=en
  - https://blog.google/products-and-platforms/devices/fitbit/fitbit-ai-personal-health-coach-preview/

### 3.11 The dry run and forecast run

- **Follow**: Google Maps' Preview, the route played before you go
  (§2), with a media-style floating toolbar.
- **Structure** (`dryrun/`):
  1. The map follows the simulated airplane along the route.
  2. At the foot, `DryRunBar` as a `HorizontalFloatingToolbar`:
     - Play/Pause
     - the speed as a connected button group of `ToggleButton`s (1×,
       4×, 16×), a discrete setting (0017)
     - the leg's name
     - Close at the end
  3. For the forecast run, `ForecastStrip` adds the hour and the
     weather the route meets at each point, all of it from the engine.
- **Primary action**: Play. The dry run starts at once, with no ground
  wait (memory).
- **Motion**: the camera eases with the standard scheme. The toolbar
  goes in and out with the spatial spring.
- **Haptics**: `SegmentTick` at each waypoint passed, and `Reject` on a
  rule's warning.
- **Avoid**:
  - a play time scrubber that blocks the map
  - Live Updates for a dry run, because it is not a real flight (§3.15)
- **Sources**:
  - https://support.google.com/maps/answer/144339?hl=en&co=GENIE.Platform%3DAndroid
  - https://developer.android.com/jetpack/androidx/releases/compose-material3

### 3.12 ATC and the clearance

- **Follow**: Material's cards with an always-visible primary action.
  No Google app is the model.
- **Structure**:
  - The ATC copilot (`atc/`) shows a floating capsule over the map
    while it listens. It has a "Listening…" pill with the live words and
    chips (memory), its `HorizontalFloatingToolbar` stop button, and
    cards (`AtcCardView`) for each instruction heard.
  - The clearance sheet (`clearance/ClearanceSheet`):
    1. a `ModalBottomSheet` titled "Clearance", with Close
    2. the CRAFT fields as `ListItem`s, each from the engine's reader
       and each editable
    3. the read-back line at `titleLargeEmphasized`
    4. a photo of a written clearance (`documents/ClearancePhotoRow`)
- **Primary action**: "Read Back" as the sheet's filled button at the
  foot, above the gesture inset.
- **Haptics**: `Confirm` when a field is understood.
- **Avoid**:
  - a toast for "didn't catch that"; the problem goes on the card
- **Sources**:
  - https://developer.android.com/jetpack/androidx/releases/compose-material3

### 3.13 Account and settings (Setup)

- **Follow**: Material's grouped settings lists with a large collapsing
  title. There is **no Settings page** (0014). Setup's tiles are FPL,
  Theme, Layout and Appearance; Alerts and the rest are in the Map
  menu.
- **Structure** (`ui/SetupScreen`, in the Setup tab):
  1. The tabs row.
  2. The account row: name and email, a leading avatar, and a trailing
     chevron to Account (sign out, export).
  3. The four tiles as `SegmentedListItem` groups: rounded containers
     with small gaps between the rows of one group, the Expressive
     list style.
  4. Each discrete choice is a menu (`ExposedDropdownMenuBox`) or a
     connected `ToggleButton` group, never a slider (0017).
  5. Downloads (`offline/`), Minimums, Checklists and About as rows
     with chevrons.
- **Connected Apps** (round 3, the web's ConnectedAppsPage; the deep
  security review's N2): You's last row, signed in, opens a card
  (`account/ConnectedApps`, one view model) listing each AI app connected
  through the MCP connector, its name and when it was last used, with
  Disconnect at its end in the error colour. Disconnect asks first in
  Material's `AlertDialog`, then revokes that connection's tokens
  (DELETE /api/me/connections/{id}); one already gone is simply no longer
  listed, any other failure said in place (`ProblemLine`).
- **Opened from** the account button beside the one search, by its tap
  alone (`account/AccountButton`), no menu between (the owner,
  2026-11-10). What its menu held is on this page: Sign In or Sign Out
  under the account, the Logbook and Coach rows signed in, and
  Downloads, the passenger briefing and About near the foot
  (`ui/SettingsPages`), each closing back to Settings.
- **Extras** (2026-11-21, the feature review): a group of Settings
  right after In Flight (`ui/ExtrasGroup`, `Extras.kt`), a stock
  `Switch` row each with its title and one line, all off to start: ATC
  Copilot, ADS-B Receiver, Other Airplanes, Model Weather and Ask
  (rules.md §8). In Flight's receiver rows and Data's On-Phone AI row
  show only while their switch is on.
- **Primary action**: none. Settings save as they change.
- **Haptics**: `ToggleOn` and `ToggleOff` from the stock `Switch`.
- **Avoid**:
  - a second home for any control (0014)
  - a Material You toggle; dynamic colour stays off (§1.2)
- **Sources**:
  - https://developer.android.com/jetpack/androidx/releases/compose-material3
  - https://m3.material.io/styles/color/dynamic/choosing-a-source
    **[excerpt]**

### 3.14 The first flight's welcome

- **The welcome** (`firstflight/WelcomeSheet`, the web's WelcomeSheet,
  the owner's option A of 2026-11-13): the first time the app opens with
  no route on this phone, Material's stock `ModalBottomSheet` at the
  window's height: "Welcome to Wingtip Maps", the three rows (Search,
  FPL, FAA charts) and Theme and Appearance held together and centred in
  the room above its buttons, the rows one column under the title no
  wider than a panel (`WingtipSize.Panel`, the web's `max-w-sm`),
  scrolled where the room is short (the owner, 2026-11-14: "Can the
  welcome be more centered?"). Its foot (`WelcomeFoot`) is Android's
  permission priming: Turn On Location, which asks the system's own
  question, and Later; allowed already, Let's Go Flying alone. Going on
  marks it seen and puts the one search up asking where to
  (`FirstFlightMemory`, `FirstFlightModel`), which plans from own ship's
  nearest field, else Home, else asks where from. Every other permission
  is asked where it is needed, by the system's own dialog.

### 3.15 Widgets, Live Updates and shortcuts

#### Live Update: the flight in the air

- A promoted notification's requirements
  (https://developer.android.com/develop/ui/views/notifications/live-update):
  - Standard, BigText, Call, Progress or Metric style
  - the `POST_PROMOTED_NOTIFICATIONS` permission
  - `setRequestPromotedOngoing`
  - ongoing, with a title
  - no custom view, not a group summary, not colorized, not on a
    MIN-importance channel
- Only for ongoing, time-sensitive activity that the user started.
- **Wingtip's** (`notify/LiveFlight`): starts when the airplane is
  flying a plan, and ends on landing. It uses
  `Notification.ProgressStyle`
  (https://developer.android.com/develop/ui/views/notifications/progress-centric):
  - title: the next waypoint and its ETE
  - text: the destination and its ETA in Z
  - progress: one **segment** per leg and one **point** per waypoint
  - tracker icon: the ownship chevron
  - actions: Open Map and Nearest
  - The status chip's text comes from `setShortCriticalText`: ETE to
    the next point ("0:18"). Text of up to six characters shows in full.
  - Without an airplane (0011) there is no ETE. The chip and title
    show distance to the next point.
- `Notification.MetricStyle` (API 37) shows up to three metrics, and
  the critical one can go in the chip. It could carry altitude, GS and
  ETE as an alternative:
  https://developer.android.com/reference/android/app/Notification.MetricStyle
- No Live Update for a dry run, a forecast run or a planned flight
  before it moves. The page's own example only promotes a boarding
  pass once the user is at the airport.

#### Widgets (Glance)

- Glance 1.2.0 is stable, with `glance-material3` for theming:
  https://developer.android.com/jetpack/androidx/releases/glance
- The Tier 1 quality bar
  (https://developer.android.com/design/ui/mobile/guides/widgets/widget_quality_guide):
  - resizable to 2×1 and to two more of 1×1, 2×2, 4×2 and 4×4
  - the system's corner radius
  - light, dark and themed colour
  - errors shown on the widget itself
  - 48 dp targets
  - an accurate preview: generated previews with `providePreview`,
    Android 15 and later
    (https://developer.android.com/develop/ui/compose/glance/generated-previews)
- At target 37, a widget over the bitmap memory limit (6 × width ×
  height bytes) throws:
  https://developer.android.com/about/versions/17/behavior-changes-17
- **Wingtip's** (`widget/NextFlightWidget`): the canonical "Text with
  Image" or "Standard Toolbar" layout
  (https://developer.android.com/design/ui/mobile/guides/widgets/layouts):
  - the next flight's route
  - the departure's flight category in `color.category.*`
  - the departure time in Z
  - one action, Brief
  - The themed colour follows the wallpaper **only on the home screen
    widget**, as the quality guide asks. The flight category's colour
    stays the chart's.

#### Shortcuts

- Publish **four**; most launchers show four. Short labels are 10
  characters or fewer and long labels 25 or fewer:
  https://developer.android.com/develop/ui/views/launch/shortcuts/best-practices
- The order is `shortcut` in `design/screens.json`
  (`res/xml/shortcuts.xml`), which generates it.

### 3.16 Ask (the assistant)

Ask is not on the screen list, but it sits under every brief.

- **Follow**: Ask Maps, which answers in conversation with a map and
  offers save, share and directions from the answer (§2).
- **Structure**:
  1. The answer's verdict line.
  2. At most three actions as `AssistChip`s (0012).
  3. Sources cited as `SuggestionChip`s.
  4. The field at the foot, with its send above the keyboard.
- **Figures** in an answer come from the engine only
  (`ai/FigureGuard`).

### 3.17 Tablets and foldables

Mirrors the iPad's split layout (ios.md §16, `SplitLayout`) on Android's
terms; checked against Android's adaptive app quality guidelines
(Tier 3, Tier 2 and Tier 1's desktop and foldable experiences, fetched
2026-11-21) and Material 3's canonical layouts.

- **Follow**: Material's adaptive scaffolds (§1.9), the window size
  classes, never the device type.
- **The map and its panel** (`ui/WidePanes`, `ui/PaneRoom`):
  - Compact width: the docked sheet.
  - Medium (600 to 840 dp: an upright small tablet, a foldable open in
    portrait, split screen at half): the panel at the **start**, 384 dp
    (`size.panel`, decision 0013's place), Material's list-detail scene
    for Navigation 3 in it, held to one pane, a card in the panel's place.
  - Expanded and wider (840 dp up): the panel at the start, the map
    across the middle, and **a thing's card in a supporting pane at the
    end**, as Material's supporting-pane layout and the iPad's inspector
    hold it (the owner, 2026-11-21: "Yes do it all for iPad", "port over
    everything to … android tablets"). A thing is a field, an airplane, a
    fix, a VOR, an airspace, traffic, What's Here, a leg or a plate
    (`SheetPage.inspects`); a page opened by name (the Brief, the Nav Log,
    Nearest, You, Settings, Emergency) takes the panel's place, as the
    iPad's sidebar keeps them.
  - Where the panel, a card and the least map (a panel's width) do not
    fit side by side, under 1,152 dp (an 8-inch tablet on its side, a
    4:3 foldable open), the panel gives way while a card is up and comes
    back with its close or a page opened by name.
  - The one back stack (`MapViewModel`) is drawn by a NavDisplay per pane
    (`SheetPagesHost`'s `stack`), so a card stays open across a resize,
    a rotation or a fold, and Back closes the stack's top in its pane.
  - The flight's figures float at the map's foot on the strip's solid
    card, a size up (title large over label medium, `ui/MapFigures`,
    `LocalGlanceFigures`), read at arm's length on a kneeboard or a yoke
    mount, and leave the plan's foot (`LocalFiguresOnMap`).
- **Lists with a detail**: `NavigableListDetailPaneScaffold`, which
  gives predictive back between panes:
  - Logbook
  - NOTAMs
  - Coach debriefs
  - Downloads
  - the nav log, with the leg list and the leg
- **The documents library** (§3.20): the library in the list pane and
  the reader in the detail pane beside it and the map.
- **Navigation**: the four tabs stay the panel's first row (0013). Do
  not swap them for a `NavigationRail` or `NavigationSuiteScaffold`
  without the owner. The app has no top-level destinations beside the
  map (the one search, decision 0013), so Material's navigation suite
  would hold one item; that is why it is not used.
- **Foldables**: in the half-open (tabletop) posture the map is on the
  top half and the panel on the bottom, split at the fold
  (`ui/TabletopPanes`; the owner, 2026-11-09). The fold is asked before
  the width: a half-open foldable's inner screen is medium or expanded,
  and was laid out as a flat tablet until 2026-11-21. In book posture
  the layout is the tablet's by its width, the map running across the
  hinge; panes split at a vertical hinge are not built yet.
- **Every window shape works**: no orientation lock, because the system
  ignores it on large screens at 36 and 37 (§1.9). A resize, rotation,
  fold or desktop window drag is laid out again by Compose, not a new
  activity (the manifest's `configChanges` for size and orientation), so
  the map keeps its tiles and camera through a drag (Tier 3
  Config_Changes); the app has no size-qualified resources.
- **Keyboard** (`navigation/Shortcut`, `MainActivity`): the iPad's menu
  bar on Ctrl, listed in the system's Keyboard Shortcuts Helper
  (Meta+/): Ctrl+F Search, Ctrl+2 FPL, Ctrl+B Brief, Ctrl+L Nav Log,
  Ctrl+Shift+N Nearest, Ctrl+Shift+K Checklists, Ctrl+Shift+E Emergency,
  Ctrl+O Saved Flights, Ctrl+Shift+G Logbook, Ctrl+, Settings, and
  Ctrl+Z and Ctrl+Shift+Z the route's Undo and Redo (a text field keeps
  its own). Esc becomes Back, the system's fallback, and with nothing to
  close does nothing rather than send the app away (Tier 2
  Keyboard_Exit). Tab and the arrows move focus through Material's
  components as they come.
- **Mouse, trackpad and stylus**: Material's components carry their own
  hover and focus states. A right click, a trackpad's two-finger click or
  a stylus's button on the map asks What's Here of the point under the
  pointer, as a held finger does (`map/MapHold`, the system's context
  click; Tier 2 Context_Menus). MapLibre zooms with the wheel and the
  trackpad's pinch. Handwriting in every field is Compose's stock
  stylus handwriting on Android 14 and later (Tier 3 Stylus_Text_Input).
- **Drag and drop** (`ui/WindowDrop`): a Wingtip link dropped from
  another app opens as a tap on it does (a shared flight still
  previewed first); words dropped are typed into the one search; a
  sign-in link or another address is refused (Tier 1
  Drag_Drop_Support). A file dropped is taken as one opened with the
  app is (below). Rows drag out (`ui/DragOut`, a long press, Compose's
  `dragAndDropSource` with `DRAG_FLAG_GLOBAL`): a field's or a fix's
  search result and a route point as its identifier with its card's
  link, a nav log leg as its sentence (`LegWords`) with its end's link.
- **Files** (`share/FlightFiles`, `MainActivity.take`): a Garmin flight
  plan (`.fpl`) or a GPX route, opened with Wingtip from Files or a
  mail, shared to it, or dropped on its window, is read by the engine's
  `route_file_read` (the points with an identifier; a user waypoint is
  left out and the pilot told how many) and opens in the shared flight's
  preview, never planned unasked (the security review's N3), as the
  iPad's WindowHost opens a flight or a track. A PDF goes to the pilot's
  own documents (§3.20). Anything else, or a file the engine cannot
  read, is said in Material's dialog over the map (`share/FileProblem`).
- **Ink on charts** (`plates/PlateInk`, `plates/ChartInk`): Markup in a
  plate's or the airport diagram's full-screen bar, Jetpack Ink's pen
  and highlighter as the documents reader has them (§3.20,
  `library/MarkLayer`, the reader's own Markup bar at the foot), the
  page held still while marking. Kept on the device alone by the chart
  and its d-TPP cycle (the cycle read from the plate's address), so the
  next cycle's plate starts clean and the last cycle's ink is dropped as
  it is first opened, as the iPad's PencilKit `PlateMarkup` keeps it.
- **A plate in its own window** (`plates/PlateWindow`): on a medium or
  wider window the plate viewer's Open in New Window opens it beside
  the app (`FLAG_ACTIVITY_LAUNCH_ADJACENT`, a task of its own,
  resizable), as the iPad's chart window; links and files still go to
  the app's own window alone (the plate's activity has no intent
  filter).
- **Resizable panes** (`ui/PaneDivider`, `PaneRoom.paneWidth`): the
  panel's and the card pane's divider with the map is Material's
  `VerticalDragHandle`, dragged to widen or narrow the pane (TalkBack:
  Widen Pane, Narrow Pane), from three quarters of a panel to what
  leaves the map a panel's width, kept through a resize, a rotation
  and a fold (Tier 1 UI_Config).
- **Not yet** (each its own piece): a second window of the whole app
  (multi-instance; the iPad's `MainWindow`, here held back by the
  single task the sign-in link needs), a Wingtip flight file of its own
  and GPX or KML tracks (Android has no track replay yet), and the
  tablet's store captures (docs/store/screenshots).
- **Tests**: `WidePanesTest` (the panes at 1280, 1024 and 700 dp on any
  emulator) and `TabletLayoutTest` (the whole app in an expanded
  window, skipped on a narrower one), both `@LargeScreen`, run on CI's
  Pixel Tablet emulator at night and in a wave's validation
  (docs/CI.md); `PaneRoomTest`, `ShortcutTest`, `DroppedTest`,
  `PlateInkTest` and `FlightFilesTest` on the JVM, and the engine's
  `route_file_read` against apps/web/src/lib/fixtures/routeFile.json.
- **Sources**:
  - https://developer.android.com/develop/ui/compose/layouts/adaptive/use-window-size-classes
  - https://developer.android.com/develop/ui/compose/layouts/adaptive/build-a-supporting-pane-layout
  - https://developer.android.com/develop/ui/compose/layouts/adaptive/list-detail
  - https://developer.android.com/docs/quality-guidelines/adaptive-app-quality
  - https://developer.android.com/develop/ui/compose/touch-input/keyboard-input/keyboard-shortcuts-helper
  - https://developer.android.com/about/versions/16/behavior-changes-16

---

### 3.18 Offline in the air, and flying with the screen off (2026-11-10)

From the offline and store audits of 2026-11-10:

- **Start Flight.** At flying speed the map asks "Start Flight?" in the
  stock `AlertDialog` (`flight/StartFlightAsk`); only its yes starts the
  location foreground service, which stops as the airplane slows below
  flying speed. Not Now holds for that flight. Never started by itself
  (Google Play's foreground-service rule; docs/store/foreground-services.md).
- **A re-plan that fails** puts the plan shown before back whole, with
  "Not changed: no connection." under the route (`plan/PlanShown`); the
  page never shows a new route over old legs.
- **Kept for the air** besides the cards, NOTAMs and Brief: each field's
  own NOTAMs (the card's key), the route's side view, which also comes
  back after a relaunch, and the loop's newest frame over the route
  within 12 MB (`offline/KeptLoopTiles`).
- **Ask's tools** read the kept copies and the packs' fields when the
  planner cannot be reached (`ai/functions/WingtipActions`).
- **The speech recognizer's errors** are said, not looped through in
  silence (`voice/RecognizerErrors`).
- **Every call** through the app's client ends after 10 s, a write after
  60 s; streams and downloads use `Gateway.streaming`.
- **No connection said as such** (round 3, the web's NO_CONNECTION): a
  failure for want of a network reads "No connection. The chart could not
  be fetched." (`api/Problems`), and the model weather's bar says "No
  connection." (design/wording.json's `no_connection`) instead of
  "Fetching model weather…" for ever.
- **Emergency in flying mode** has flying mode's 60-dp touch target
  (`WingtipSize.FlyingTarget`, design/tokens.json's `flying-target`, as
  the web's and the iPhone's), Material's text button drawn its own size
  inside it (`LocalMinimumInteractiveComponentSize`).
- **Traffic's heights** are marked against own ship's GPS height to the
  nearest 10 ft (`Traffic.markedFt`), as the web and the iPhone mark
  them, so the engine's 1,000 ft near band (`traffic_marks`, after 14 CFR
  91.159's spacing) gives one airplane one answer on all three.
- **Saved Flights' empty line** says where a flight is saved (the web or
  the iPhone, with the account), since Android has no Save of its own.
- **Sign-out and Delete Account** forget everything the phone kept of the
  pilot (`account/PhoneWipe`).

### 3.19 Work at each fix, and with the app put away (2026-11-21)

Own ship's GPS gives a fix a second. What each fix and each clock asks
for, by the phones' wasted-work audit:

- **The cockpit receiver.** Its picture goes through the engine off the
  main thread, each second while bytes come or while the receiver was
  live or still holds airplanes (their 5 s and 20 s are the engine's);
  once only the FIS-B products are left, once a minute. Traffic merges
  again only where the receiver's airplanes changed (`Receiver.due`,
  `trafficChanged`), as on the iPhone.
- **With the app put away.** Android keeps the process, so the loops
  stop themselves: the traffic poll and the receiver's listening go on
  only while own ship's service is up (a flight under way) or a receiver
  is heard; the map's carrying of each airplane runs only while the map
  is started; the radar loop's and the model weather's lists are asked
  only with the app in front (`Ticker.inFront`); the airport card's
  live rows only while the card can be seen (`LifecycleStartEffect`),
  their programs each five minutes, as the iPhone asks them.
- **Where the airplane is on the route** (`in_flight`) is asked only
  once it is under way (the engine's `underway`), as on the iPhone.
- **The airport card** reads own ship's place to a thousandth of a
  degree, told only as it changes (`AirportFacts.From.near`), and the
  card's actions read the fix when tapped (`RouteActions`), so neither
  the card nor a point's card is drawn again at every fix.
- **Own ship put away on the ground** stops reading (OwnShipControl's
  ON_STOP), as OwnShip says it does, and starts again at ON_RESUME; with
  own ship's service up (a flight under way) it goes on.
- **The copilot** checks whether the planner or the engine is due, on a
  key of tenths of a degree, before it measures the route
  (`route_position`), so it measures at most every 3 s, as the iPhone
  looks.
- **The map pane** hands ChartMap the traffic as a lambda, as it hands
  it the fix, so a traffic answer draws the map's traffic, not the
  whole pane with its bars and field actions.

### 3.20 The documents library and its reader (2026-11-21)

The web's §13a on Android (the owner, 2026-11-21: "Also port over
everything to phones and iPads and android tablets"; decision 0057).

- **Its home**: a Documents row on You, after Minimums, as on the web
  (`ui/YouScreen`), open signed out too. The one search finds it by name
  (`open=documents`, design/screens.json). Nothing else moved.
- **The page** (`library/DocumentsPage`, `DocumentsModel`): Your
  Documents, the pilot's own PDFs, newest first, each with ••• (Rename,
  Delete with the Snackbar's Undo), and Add a PDF, which opens the
  system's picker (`ActivityResultContracts.OpenMultipleDocuments`,
  PDFs only). Then the FAA's shelf by its groups, from the planner's
  `/api/library` through the generated client (`api/LibraryCalls`), each
  row its edition and date and, at its end, Keep for the Air (the
  download glyph, its size in its name), the download's own progress, or
  a tinted check that takes it off. The shelf last read is kept, so with
  no signal the page lists what it listed.
- **Kept for the air** (`library/Bookshelf`, `KeepBookWorker`): a book
  kept is the whole file in its edition under the app's files, fetched by
  WorkManager (unique work per document), written beside its place and
  moved there whole before the old edition is deleted. When the shelf
  names a newer edition of a book kept, it is kept again in the old one's
  place. A book not kept is fetched whole into the cache as it opens.
- **The pilot's own PDFs** (`library/OwnShelf`): from the picker, or
  shared in from another app (Send, or View with Wingtip; the manifest's
  `application/pdf` filters), copied into the app's files and kept on
  this phone alone. A file that is not a PDF is refused. They stay
  through sign-out, as the web's do: they are no account's.
- **The reader** (`library/ReaderPage`): Material's top app bar with ✕,
  the title, Contents and Bookmark This Page, and in ••• Invert Colors,
  Markup and Share This Page (none for the pilot's own); the search
  under it. A PDF's pages are one at a time in Compose's
  `HorizontalPager`, each drawn by the platform's `PdfRenderer` at twice
  its width on screen and zoomed by telephoto's `zoomable`, as the plates
  are (`PdfBody`, `PdfPageView`). A CFR part is text in the app's type,
  each section's heading an anchor (`TextBody`). The page or section left
  at, the named bookmarks and Invert Colors (following the dark
  appearance until picked) are kept on the phone (`ReaderMemory`).
  Contents is Material's `ModalBottomSheet` with a segmented button:
  Contents (the outline), Bookmarks and Notes (`ReaderContents`).
- **Search**: every place found listed under the field while it is
  focused, the match in bold, with the match before and after. A PDF's
  text is read once by PdfBox-Android and kept in the cache
  (`PdfIndex`); from Android 15 the page shown also marks each match in
  place (`PdfRenderer.Page.searchText`).
- **Markup** (`library/Markup`): Jetpack Ink's `InProgressStrokes` for a
  stylus's or a finger's ink with its low latency, the pen
  (`StockBrushes.pressurePen`) or the highlighter
  (`StockBrushes.highlighter`) picked in a segmented button on the bar
  at the foot, with Undo Last Mark, Clear This Page and Done. Each mark
  is kept as Ink's own stroke inputs (ink-storage) with its brush and
  drawn again by Ink's `CanvasStrokeRenderer`, so it zooms with its
  page. A highlight asks for a note (Material's dialog); its glyph on the
  page opens it again. The page holds still while marking.
- **Every cited rule a tap** (`library/Cited`): the Brief's whys and an
  airspace card's entry rules draw each cite as a link
  (`LinkAnnotation`), cut by the engine's `citations` and drawn only
  where the shelf holds the document. A tap opens the reader at its
  paragraph on the sheet's stack (`CardRequests`), over wherever the
  pilot is: "14 CFR 91.155" at § 91.155, "AIM 7-1-5" at its row of the
  outline or, without one, the first page its heading's words are on.
  The Brief's finding row keeps its one spoken description, and each
  cite in it is one of the row's TalkBack actions ("Open 14 CFR 91.155",
  `rememberCiteActions`, round 3), so the actions menu opens the rule as
  a tap on its link does.
- **Links**: `?doc=` on the app's address (`aim@7-1-5`,
  `cfr-14-91@91.155`, `phak@p42`; `library/DocPlace`, the web's own
  format) opens the reader (`Links.Doc`).
- **Tablets and foldables** (§3.17): on a medium or wider window the
  library takes the list-detail scene's list pane itself
  (`SheetPage.listsBeside`) and the reader the detail pane beside it,
  both beside the map; on a phone the reader fills the screen, a
  full-screen dialog over the sheet as the plates are. Back closes it.
- **Keyboard** (`library/ReaderKeys`): the arrows, Page Up and Down,
  Space and Home and End turn the pages; Ctrl+F finds; Enter or Ctrl+G
  the next match, with Shift the one before; Ctrl+D bookmarks; Ctrl+Plus,
  Ctrl+Minus and Ctrl+0 zoom, as androidx.pdf's viewer does; Escape
  closes.
- **Why not Jetpack's PDF viewer**: androidx.pdf 1.0.0-beta01
  (2026-08-26, the newest) was weighed first. Its release notes give it
  search and zoom, and ink in `EditablePdfViewerFragment`, but no
  outline, no way to open at a page, no inverted page and a Compose
  `PdfViewer` still `@ExperimentalPdfApi`, and its floor is minSdk 28
  against the app's 26. So the pages are `PdfRenderer` and the outline
  and text PdfBox-Android 2.0.27.0 (Apache-2.0).
  https://developer.android.com/jetpack/androidx/releases/pdf
- **Versions**: PdfBox-Android 2.0.27.0; Jetpack Ink 1.1.0-alpha12
  (2026-11-18, the newest; 1.0.0 is the stable).
  https://developer.android.com/jetpack/androidx/releases/ink
- **Avoid**: a rule's citation typed into a screen (ask `citations`); a
  pilot's own document or mark sent anywhere; a second home for a
  document control.

### 3.21 The web's 2026-11-21 changes on Android (claude/parity3-android)

What the web changed in the wave of 2026-11-21 that a pilot sees, as
Android has it, each in the platform's own parts:

- **The Brief** (`brief/BriefGlance`, `brief/BriefGlanceRows`): under the
  verdict and its findings, one caution each for what the briefing could
  not check, an ADIZ on the route (`route_adiz`, 14 CFR part 99) and a
  route out of the United States (`route_jurisdiction`, decision 0053);
  then Adverse Conditions (`gonogo_adverse_rows`, AIM 7-1-5(b)(1)) as
  `ListItem`s with the legs and the time on the phone's clock and zone;
  then Before You Go's Beyond Reserve and En Route's Lowest Ceiling,
  Visibility and Most Headwind (`route_headwind`); When to Go at the foot.
  The briefing is the route's `/api/briefing`, asked after the Go / No-Go.
  Round 3: the one caution row holds what could not be checked with the
  FAA data out of its cycle under it, or either alone (`brief/DataCycles`,
  the engine's `data_cycle` on the phone's day; 14 CFR 91.103), as the
  web's CautionRow; and Depart and Arrive sit either side of En Route, as
  the web's FieldRow (`brief/BriefFields`): the field, its METAR's flight
  category and the time there, the field's finding first, the runway
  flown, the takeoff or landing over 50 ft and the runway's length, all
  from the engine's `gonogo_runway_checks` with the briefing's METARs and
  runways, the airplane's POH tables the planner sent with the nav log's
  altitude line, and the runways picked (14 CFR 91.103(b)). Only the
  figures it has are shown: none without an airplane's tables.
- **FPL**: on the first flight the airplane pill reads "Add Your Airplane
  for Times and Fuel" until the FPL tip is closed; a first route's wait for
  a position past 400 ms says "Finding where you are…" in a Snackbar; an
  approach picked lands on its own runway (`plan/LandingRunway`, the
  engine's `landing_runway`), or, where its plate publishes circling
  minimums (the planner's placed plate's `circling`, `plan/PlateCircling`,
  asked as the approach is picked), the runway the pilot picks: a circle
  to land (AIM 5-4-20). Until the plate is in, none is taken; the fuel is set in `WingtipSheet` at half height over the plan,
  the gauge in sight; the Undo Snackbar is Material's short one; the empty
  Nav Log says where its legs come from.
- **Flying**: the view's `keepScreenOn` while the instruments are up; Done
  Flying across their foot, 60 dp tall, the instruments back by
  themselves after a minute on the ground.
- **The map**: Larger Map Labels, a tile in the Map card's layers, and the
  night inks on the dark halo (`map/MapLabels`, from design/tokens.json's
  map.label), applied to the style MapStyle writes. Round 3: the layers
  added after the style is in (the station model's winds and lines, the
  AIRMETs' names, the 3D shelves' tabs, the plates' fix tags, drawn that
  much larger rather than stretched) take the same scale, at most 1.2×
  (`MapLabels.late`); a new style is written as the switch changes, and
  each is added again over it. Android's map draws no route pills.
- **The airport card**: the TAF's issued and valid times under it, its
  expiry in the caution ink (`taf_validity`); the NOTAMs' age under their
  title (`kept_age`) and Try Again on their problem line.
- **The airspace card**: Special VFR, or No Special VFR at part 91
  appendix D's airports, for a Class B, C or D volume from the surface
  (`special_vfr`).

The inventory, each web change with its Android status, is the wave's
audit page (audit/parity3-android.md).

## 4. Not verified

These could not be confirmed from a primary source on 2026-11-09. Check
each on a current phone, or a Google page, before matching it.

- **m3.material.io page text.** It is drawn by JavaScript, so only
  search excerpts were read. That leaves these unconfirmed:
  - the exact 35-shape list
  - the spring token values
  - the number of new components
  - the split button, FAB menu, button group and toolbar guideline
    pages
  - Material's advice on segmented buttons against connected button
    groups
  - The page https://m3.material.io/blog/whats-new-at-io26 (Expressive
    layout and lists) would not load.
- **Unclear API status:**
  - Whether `MaterialExpressiveTheme`'s promotion is fully stable. The
    note spells it "materialExpressTheme".
  - Whether `LoadingIndicator` and `MaterialShapes` were promoted again
    after alpha19.
  - Whether the Expressive `TimePicker` is stable.
- **The BOM.** Compose BOM 2026.09.00 appears to map material3 to
  1.4.0, but the table is drawn by JavaScript. The repository pins
  1.5.0-rc01 outside the BOM either way (docs/NATIVE-ANDROID.md).
- **Google Maps:**
  - the full place sheet: photos, the rating and category line, the
    Directions/Start/Call/Save/Share row, and the order of its tabs
    (only a search summary of
    https://support.google.com/maps/answer/6230175 was seen)
  - the category chips under search
  - the route cards and where Start sits in directions
  - any Material 3 Expressive redesign on the phone
  - whether Maps posts a Live Update
- **Pixel Weather**: its Expressive redesign, a radar Play button, and
  the individual detail cards (wind, UV, pressure).
- **Google Health / Fitbit**: the chart styles, the big-number tiles,
  where the coach's Ask sits, and whether it uses Material 3
  Expressive.
- **Settings**: Google publishes no page on Android 16's Settings
  redesign (grouped cards, search at the top, large collapsing title).
  The advice in §3.13 rests on Material's lists, not on Settings
  itself.
- **Files, Wallet, Clock and Find Hub**: any redesign. Also unconfirmed:
  - Clock's stopwatch, its timer layout, and whether it posts a Live
    Update
  - Wallet's card stack
  - Find Hub's device list as a sheet over the map
- **`SupportingPaneScaffold`**: which side the supporting pane sits on,
  and whether it can be put at the start.
- **Android 17**: no predictive-back changes beyond Android 16's were
  found.

The owner settled the four recommendations that were left for him on
2026-11-09: the sheet is Material's stock sheet with its springs (§1.5),
the altitude's steps tick with `SEGMENT_FREQUENT_TICK` and the sheet has
no haptic of its own (§1.6), wide windows get the floating route
toolbar (§3.3), and a half-folded phone shows the map above the fold
(§3.17).

## 5. Since the one search

The owner's one search (2026-11-09) replaced the sheet's four tabs after
this page was written. Where §3 speaks of the FPL, Airport, Airplane and
Setup tabs, read: one search as the sheet's first row with its
microphone and the account's avatar in the bar's trailing slot (owner
decision 2026-11-10); the plan as the sheet's main
content; the airport and airplane cards opened from the search; and
Setup's settings on Settings, the page the account button opens.

## 6. Stock components, and what is left hand-built

The owner, 2026-11-10: "Do em all": every hand-built component replaced
by a stock one (Material 3 1.5.0-rc01, Compose foundation and Glance
count as stock), keeping the stock component's own behaviour. What was
swapped:

- Departure-hour tiles: `FilterChip`s in a `LazyRow`, single-select
  (`brief/DepartureWindowStrip`).
- Undo rows: Material's `Snackbar` with an Undo action through the
  screen's `SnackbarHostState` (the route in `MapSheet`'s
  `BottomSheetScaffold` or over the map in the panes, the logbook in its
  `Scaffold`). `ui/UndoRow` is gone. Saved flights and favourites have no
  delete with Undo on Android, so there was nothing to swap there.
- Skeletons: the stock `LoadingIndicator` (`design/LoadingRow`).
  `design/Skeleton` is gone.
- Status chips: the stock `Badge` with text, in the flight-category,
  verdict and caution colours (`ui/CategoryChip`, the strip's verdict tag,
  `receiver/ReceiverChip`).
- The map's loading mark: the stock `LoadingIndicator`
  (`map/MapLoading`). The Wingtip mark is only on the launch's splash
  screen.
- "Fully drawn" for the launch: activity-compose's stock `ReportDrawnWhen`
  and `ReportDrawn`, which call `reportFullyDrawn()` once every part has
  said so: the map shown or its chart problem with Retry (`ui/MapPane`)
  and the sheet's first content (`Home` in `ui/SheetPages`). The system's
  and Macrobenchmark's time to full display is measured to that moment
  (NATIVE-ANDROID.md, "Release build").
- The documents reader (§3.20): the platform's `PdfRenderer`, Compose's
  `HorizontalPager`, telephoto's `zoomable`, Jetpack Ink's
  `InProgressStrokes` and `CanvasStrokeRenderer`, Material's
  `ModalBottomSheet`, segmented buttons, `BottomAppBar` and dialogs.
- Rows built from `Modifier.clickable`, `toggleable` or `selectable`: the
  stock `ListItem` overloads (`onClick`, `checked`/`onCheckedChange`,
  `selected`/`onClick`), `Surface(onClick)`, `TextButton`, or Compose's
  `LinkAnnotation` for the logbook's N-number. Each list item keeps its
  stock role, press shape and colours.

Kept, each still a thin wrapper over stock parts:

- `design/ChoiceGroup`: the connected `ToggleButton` group, laid out as
  Material's single-choice sample.
- `design/Loading`: the stock `LoadingIndicator`, with the experimental
  opt-in kept to that one file, TalkBack's "Loading", and held still
  under Remove animations (the stock one still steps through its shapes
  when the animator scale is 0).
- The altitude: Material's `VerticalSlider` and `Slider`, `ListItem`s
  for the Altitude Advisor and the app's `ModalBottomSheet` for a
  waypoint's altitude (`altitude/`). The profile itself is drawn with
  `Canvas` (below), as no stock chart exists.

Left hand-built, with no stock equivalent:

- The chart's own drawings: `map/OverlayPictures` (the planner's airport
  mark, its ring the field's surface airspace, and the sectional's other
  symbols for MapLibre, each sized by the engine's `field_mark_rank` step
  through the layer's `icon-size`), `ui/DiagramOwnShip`'s own-ship arrow on an
  airport diagram, and the course's magenta ribbon of the strip layout
  (`strip/StripRibbon`'s `RibbonLine`, `strip/StripList`'s timeline).
  These are chart graphics, not controls.
- The Profile's side view (`altitude/ProfileChart`): Compose's `Canvas`
  over the planner's ground and airspace and the engine's line and
  bands. Material has no chart component.
- The forecast run's legs (`dryrun/ForecastStrip`): segments as wide as
  each leg's time, in its flight category's colour. A proportional
  timeline is a chart; Material has no component for it.
- The photo carousel's tap (`ui/PhotoCarousel`): `Modifier.clickable` on a
  carousel item is how Material's own carousel samples open an item.

The stock audit of 2026-11-21 (the owner: "Can you audit for stock things
for the whole project?") swapped these too:

- The app's own files (the unsent tracks, the kept chart and overlays,
  the airspace packs' index, the answers kept for the air, the offline
  regions' manifest, `KeptFile`, a diagram's PDF): AndroidX's
  `AtomicFile` (core) through `WholeFiles.kt`, which flushes to the disk
  before the rename. The hand-built ".part then rename" did not, so a
  power cut could leave an empty file.
- A logbook line's date: Material's `DatePicker` in its
  `DatePickerDialog` (`logbook/DateField`), in place of a typed
  YYYY-MM-DD, in Add Flight, a row's edit and Flight Logged.
- The unsent tracks' send: WorkManager (`UnsentTracksWorker`), in place
  of a default-network callback held while the app was in front.
- Lifecycle: the look, appearance and layout preferences collected with
  `collectAsStateWithLifecycle`; the radar loop's and the model
  weather's pause at the app's stop with `LifecycleEventEffect`, in
  place of an observer added and removed by hand.
- The sign-in's email field names itself an email address to Compose's
  autofill (`ContentType.EmailAddress`).

The splash screen is AndroidX's `core-splashscreen`
(`installSplashScreen`), the same mark on Android 8 to 11 as on 12 and up.


## 7. One card rule and one scrolling rule (2026-11-10)

The owner approved both rules the same day ("Ok let's try that
recommendation", "Let's try the scrolling recommendations"). Where §3 or
§5 says a card or a page is a sheet over the map, read this instead.

**Cards cover the search, Google Maps' way.** A thing -- a field, an
airplane, a VOR, a fix, an airspace, traffic, What's Here, a leg of the
route, the Map Settings -- opens as one card on the docked sheet's own
stack (`ui/MapViewModel`, drawn by Navigation 3's NavDisplay in
`ui/SheetPages`; on a wide window the list-detail scene's detail
pane). While it is open its bar takes the search's place: ← and its name,
its actions, ✕ at the end (`ui/sheet/CardPage`), and the card fills the
sheet. ← and system Back go back one level; ✕ closes every card, back to
the search and the plan under it. The same card opens from the search,
a map tap, a list, the plan and a link (`ui/SheetCards`, one `when` over
`ui/SheetPage`). Pages -- the Brief, Nearest, Ask, Settings, the Logbook
and its Coach, Downloads, the passenger briefing, About, the clearance,
Your Airplanes, a checklist -- are the same kind of card. What opens
inside a card goes on its stack (`SheetNav.push`): Settings → Map
Settings, the Logbook → Coach, the airplane → a checklist or Your
Airplanes, Nearest → a field. The strip layout shows the same cards in
its sheet in place of the strip.

- **Owner decisions 2026-11-10 on the sheet audit** (the six held
  items): the Wingtip look's surface containers step from lowest to
  highest, with an outline of 3:1 and more on the sheet
  (`color.material.wingtip` in `design/tokens.json`), and at night
  primary is the night tint #57A8FF (L-1, L-2). At half a card's bar is
  the small `TopAppBar`, title and actions on one row; at full the large
  flexible bar, collapsing (`LocalSheetFull`, H-1). No logo in the bar
  (H-2). The mic and the account's avatar sit in the search bar's own
  trailing slot, mic first, as Google Maps has them (S-2). A page opened
  inside a card keeps the sheet's height; a card opens at half only from
  the search or the map (`SheetNav.push`, SC-1).
- **Back:** closes the top card at once, never just lowers the sheet
  while a card is open (`MapSheet`'s `lowerOnBack`); with none open it
  lowers the sheet, then leaves. The assistant's answer, the dry run and
  the ATC card each close on Back too.
- **One leg card:** `route/RouteLegCard`, from the map's line, the nav
  log's row and the strip's checkpoint, with Direct, Remove and every nav
  log figure. `LegSheet`, `RouteLegSheet` and `RouteLegHost` are gone.
- **One airplane card:** `airplane/AirplaneCard` for every airplane;
  with no N-number nor type it is the airplane flown now, its picker,
  registration and rows above its figures (`ui/FlownAirplaneRows`). The
  plan's Airplane, a link, Ready to Fly's Pick an Airplane and the
  logbook's N-numbers open it. The old Airplane page and its sheets are
  gone.
- **One modal family:** `ui/sheet/WingtipSheet`, only for tasks (Add
  Flight, a flight logged, a photo read, a shared flight's
  preview, the Downloads map). `FlexibleSheet`, `CardSheet`, `Over`,
  `OverRequests` and `OverSheet` are gone.
- **Questions** are the stock `AlertDialog`: Ready to Fly's prompt, a
  source report (`ui/SourceDialog`), the offer to keep airplanes, a
  delete, a discard.
- **Emergency** is the one full-screen page: Material's full-screen
  dialog, ✕ at the start of its app bar, where a full-screen dialog keeps
  its close.
- **One search field:** Add Stop and a point's Add a Stop After open
  the one search for the stop (`SearchControl.stopAfter`); the point
  menu's own field is gone.
- **By name:** "dry run" flies the dry run (with a route), "profile"
  opens the nav log's altitudes (Android draws no side view), "map" and
  "layers" open Map Settings, "clearance" and "radio" the clearance.

**Scrolling.** Every card and page has Material 3 Expressive's large
flexible top app bar with `exitUntilCollapsed`, the plan included (its
route's name, ✕, no ←), so the title, ← and ✕ never scroll away. The
airport card's tabs pin under it (a `stickyHeader`). Every card opens
at half -- the sheet's peek is half the window while a card is open
(`halfWindow`) -- and grows to full when pulled up, the sheet's nested
scroll taking the drag before the card's list. The map under a card
keeps the web's camera rules (`lib/map/gl/camera.ts`; `map/MapCamera`):
the sheet's room is taken as the map's padding with the chart kept
still, so a card coming or going moves nothing on the screen and a
tracked airplane stays where it is; a mark tapped is never flown to, the
map eased once with its zoom kept only where the card hides it
(`MapCamera.sight`), and a tap ends own ship's following; a field off
the screen (from the search or a link) is eased to at a region's zoom.
No pull to refresh in a
sheet: the airport card, the map's cards and the Brief fetch by
themselves. The checklists tab scrolls; each page of Settings is its own
back stack entry, with its own scroll and title state. A form with an edit not saved asks before a
swipe or Back throws it away (`DiscardDialog`): Add Flight and Your
Airplanes' form.

Tests: `ui/CardRuleTest` (instrumented, table-driven: every card from
each way in opens the same test id with ← and ✕ in its bar and the
search gone, at half; ✕ and one Back close it; scrolled to its end the
bar stays; a page opened inside a page comes back to it; Emergency is
full screen) and `ui/SheetNavTest` on CI's emulator; `SheetPageTest`,
`OpenScreenTest`, `CardRequestsTest` and `SearchControlTest` on the JVM.
