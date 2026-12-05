# The native iOS app

Wingtip Maps as a pure SwiftUI app (`apps/ios/`), with no web view: the same
planner and gateway as the website, and only the screens on the phone.
The plan, its phases and gates are in the owner's doc "Native iOS
Transition Plan" (24 October 2026). The Android twin, the same engine
behind Compose and MapLibre, is [NATIVE-ANDROID.md](NATIVE-ANDROID.md).

## What is here

- `apps/ios/project.yml`: the Xcode project, made by XcodeGen on the runner.
  Nothing under `apps/ios/` is a generated file; the project is never
  committed.
- `apps/ios/WingtipKit`: the app's logic as a Swift package (below,
  "WingtipKit"), its view models, the servers' clients and the engine's
  binding, which `swift test` checks on Linux.
- `apps/ios/WingtipKit/Sources/WingtipKit/API`: the planner's and the gateway's
  calls, generated from their OpenAPI documents as the web's types are:
  `scripts/build/api-models-apps.sh` runs Apple's swift-openapi-generator
  (its version in `.tool-versions`) into `apps/ios/WingtipKit/API`, one module a
  document (`PlannerAPI`, `GatewayAPI`: each its `Client`,
  its operations and its schemas), and names each schema in the app in
  `API/Generated` (the planner's prefixed `API`, the gateway's `GW`). All
  committed; `--check` and CI fail when they are not
  what the documents give, so a field or a call a server renames fails the
  build rather than a screen. The clients go through the swift-openapi
  runtime's URLSession transport (`Servers.swift`): one session a wait
  (the usual, a read the pilot waits on, a call made in the air bound as a
  whole by `timeoutIntervalForResource`, an upload) over the one cookie
  jar and cache, and middlewares for the planner's paths behind the
  gateway's proxy, the CSRF token, the session's cookies and a refusal in
  the server's own words. `Planner`, `Gateway` and their neighbours keep
  the names the screens call, each a line over its generated operation,
  and the app's names of the types as typealiases, with what the app adds
  as extensions. The documents are fitted to the generator first
  (`api-models-apps.mjs`'s `openapi`): FastAPI's `anyOf` with null is a
  type that includes null (the generator skipped those properties when it
  was first tried, 24 October), enums are strings, every object is open
  to keys it does not name, and operations are named by their functions.
  So a server that ships first never fails a phone not yet updated: a
  field the app does not know is passed over, and an enum value it does
  not know arrives as the string the server sent, which the app's code
  reads to its `default:` (`ApiToleranceTests`). Still by hand: Spring Security's `/logout` and the
  data export's download, which the documents do not describe as the app
  needs them, and the planner's pictures, which Nuke loads (`PictureViewer`,
  with Keep for the Air's pictures as its data loader's answer offline).
- `apps/ios/Wingtip`: the app. `Config` (the host), `Session` (who is signed
  in), `Charts` (which chart, from `/api/chart`, kept for offline),
  `Tiles` (the tile address, the store on disk, the MapKit overlay) and
  `Views` (the map under the system sheet with the plan under the one
  search, `Search`).
- `apps/ios/WingtipTests`: Swift Testing, for what needs the app; the
  models' own are `apps/ios/WingtipKit/Tests`.

## WingtipKit

The view models and the logic they use are a Swift package of their own,
`apps/ios/WingtipKit` (PR #597's ask, the owner's go of 2026-11-28), so a
pull request checks them with `swift test` on Linux in seconds, where the
app's build and simulator take a macOS runner at night. The app depends on
it through `project.yml`'s `packages:`, as the widgets do (they write
figures with its `Format` and ask the servers with its `Config`).

- **Targets.** `WingtipKit`: the screens' models (About, the airplane's
  card, pick, profile and Ask a figure, the checklist, the passenger
  briefing, connected apps, first flight, filing with Flight Service, the
  loading, the logbook's entries, the coach, the profile, the saved
  flights), the plan (`Plan` and its history), the servers' calls (`API`),
  the engine's calls and packs (`Engine`), `Format`, `Problems` and the
  shared words (`Wording`). `WingtipEngine`: the Swift uniffi-bindgen
  writes, over `WingtipEngineFFI`, the XCFramework on a Mac
  (`build-xcframework.sh`, `Engine/apple`) and a static library with a
  module map that links it on Linux (`engine/bindings/ffi/build-linux.sh`,
  `Engine/linux`), neither committed. `PlannerAPI` and `GatewayAPI`: the
  generated clients (`WingtipKit/API`).
- **No SwiftUI, UIKit or MapKit.** What a model needs of Apple's own is a
  small protocol here and the real type the app's, named at launch
  (`WingtipApp`): the Keychain's cookies (`CookieVault`, the app's
  `KeychainCookies`), VoiceOver's announcements (`Announcer`,
  `VoiceOverAnnouncer`), the plan history's SwiftData records
  (`PlanKeeper`, `RecordsPlanKeeper`) and the widgets' saved flights
  (`SavedFlightsShelf`, `WidgetFeed`); a test passes its own or none.
  `Platform.swift` gives CoreLocation's coordinate and `os`'s loggers as
  Apple's on a phone and as the same shapes on Linux, and Linux's
  Foundation the `UndoManager` it lacks.
- **Kept in the app:** the models that are a view's or a framework's
  through and through: the search's (`OneSearchModel`, SwiftUI's
  `LocalizedStringKey`), the screens' holder (`ScreenModels`), the route
  leg's (the `Navigator`), the shared flight's (an `AppCommand`), the
  diversion drill's (`Emergency`, CoreLocation), the reader's (PDFKit),
  the scratchpad's (PencilKit), the photo readers' (UIKit), the downloads'
  (background URLSession) and Ask's (Foundation Models).
- **Public.** What the app calls is `public`, written so by
  `scripts/build/swift_public.py` when a file moves in and by the
  generators whose output the package compiles (`engine-contract-apps.sh`,
  `api-models-apps.sh`, `wording.py`), with a public memberwise init for a
  public struct that declares none.
- **Running it:** `mise run ios:logic` (`swift test` in the `swift`
  image; CI's ios.yml `logic` job runs the same, and `scripts/dev/check.sh
  ios-logic` on the Mac).

## Rules

- A rule the pilot needs offline in flight is computed on the phone by
  the shared engine (`engine/facade`), the same Rust the web app and the
  planner run, asked by name through `Engine.call` (the engine's `call`,
  through the Swift UniFFI writes from the Rust: the `WingtipEngine`
  module, `engine/bindings/ffi/build-xcframework.sh`, which writes the
  engine's hash beside the framework, `engine.hash`, so
  `scripts/dev/xcodebuild.sh` refuses to build against one made from
  another engine; a panic in the engine comes back as `Engine.Refused`,
  never a crash; `engine/facade/src/call.rs` lists every name, and
  `engine/contract/engine.schema.json` types each input and answer). An
  answer the app decodes can use a type generated from that contract,
  `apps/ios/WingtipKit/Sources/WingtipKit/Engine/Generated/EngineContract.swift` (`scripts/build/engine-contract-apps.sh`,
  committed), rather than a Decodable written by hand; callers move over
  one name at a time. The Swift keeps the words and the formatting, not
  the rule, and each screen's state is one observable model the view
  draws. This app is one of the four layers engine/README.md describes:
  the planner works out the flight, the gateway (Spring Boot) holds the
  pilot's account and records, and the engine answers every rule. The shared fixtures
  in `apps/web/src/lib/fixtures` are read by the web's vitest tests and by
  `apps/ios/WingtipTests/SharedFixturesTests.swift` (project.yml bundles the
  folder into the test target by its path, not a copy), and
  `BridgeFixturesTests.swift` holds the engine's raw JSON answers to
  them through the phone's own bridge (`Engine.callText` over the
  generated `call`), so a bridge that changes a key, a number, a null or a
  character fails CI though the Rust and web tests pass. The few rules still
  in Swift are in the table below with their fixtures; issue #482 moves
  them into the engine. Every other figure
  comes from the planner; the app shows the server's answer, with its
  date when offline.
- Figures are written by `Format` in en_US whatever the phone's region
  (a number's bare `.formatted()` wrote "4.500" on a German phone), and a
  figure the pilot types is read by `Format/Typed.swift`, which takes the
  decimal keypad's comma ("8,5") as the point: a field that kept only
  digits and points read it as 85.
- The ACS table (`AcsTable`) is the web's own `apps/web/src/lib/acs.json`,
  bundled by project.yml as `acs.json`.
- Judge every screen on the phone against Apple's Human Interface
  Guidelines first, as CLAUDE.md says for the web app; here the system's
  own controls give the 44-point hit areas, the type scale and the glass.
- The app's words are the web app's words ("airplane", the FAA's
  sentence-cased text with its codes kept).

## The rules on the phone, and their fixtures

| Rule | Web (the reference) | On the phone | Fixture |
|---|---|---|---|
| A pilot's hold as the planner reads it, its legs' minutes by altitude (wingtip.holds; AIM 5-3-8 j.4(a)) | `features/plan/routeHolds.ts`, `lib/holdEntry.ts` `legMinutes` | the engine: `hold_read`, `hold_write`, `holding_leg_minutes` (`Hold`) | `holds.json` |
| A hold's entry and wind, lost comms' altitudes (AIM 5-3-8; 14 CFR 91.185) | the planner's /api/holding, /api/lost-comms | the engine: `holding`, `lost_comms` (`Engine.holding`, `Engine.lostComms`) | the engine's own tests |
| The route's procedures, a fix off a point, a fix's charted altitudes | `lib/procedures.ts`, `lib/identSchema.ts` | the engine: `procedures_write`, `frd_read`, `frd_write`, `altitude_lines` | the engine's own tests |
| The airplane's checklist written as text | `lib/checklist.ts` | the engine: `checklist_read`, `checklist_write` (`ChecklistText`) | `checklist.json` |
| Flash-card drills: light gun signals (14 CFR 91.125), VFR weather minimums (91.155), Leitner's boxes | `features/pilot/drills.ts` | Swift: `Drills` in `PilotLogic.swift` | `drills.json` |
| Two-way radio failure, the route and when to leave the clearance limit (14 CFR 91.185(c)(1), (c)(3)) | `features/pilot/lostComms.ts` | Swift: `LostComms` in `PilotLogic.swift` | `lostComms.json` |
| Flight plan items 15 and 16 (AIM Appendix 4; 14 CFR 91.121(a)(2)) | `features/brief/flightPlanForm.ts` | Swift: `FilingForm` in `Views/InFlightViews.swift` | `filingForm.json` |
| Traffic's label and the 1,000 ft "near" (14 CFR 91.159's spacing) | `lib/traffic.ts` | the engine: `traffic_marks` (`Traffic.marks`) | `traffic.json` |
| A watched airplane in the air, a takeoff or landing watch going off | `lib/aircraftAlerts.ts` | the engine: `airborne_now`, `alert_fires` (`Tracking`) | the engine's own tests |
| In flight: where the airplane is on its route, the next waypoint and the destination, the desired track, the fuel left; the vertical speed; the glide ring; own ship on an airport diagram (#218) | `navlog/dryRun.ts`, `lib/map/position/glide.ts` | the engine: `in_flight`, `vertical_speed`, `glide_ring`, `diagram_labels`, `diagram_graticule`, `diagram_point` (`InFlight`, `InstrumentsBar`, `DiagramPage`) | the engine's own tests, `InFlightTests` |
| The dry run, and a GPX or KML track read | `navlog/dryRun.ts`, `lib/track.ts` | the engine: `dry_run`, `read_track`, `thin_track` (`DryRun`, `GPXTrack`) | the engine's own tests |
| The logbook as CSV, out and in (ForeFlight Logbook Guide v14.0; 61.57(a), (b)) | `features/pilot/logbookCsv.ts` | the engine: `csv_rows`, `logbook_csv_read`, `logbook_csv_write` (`LogbookCSV`) | `logbookCsv.json` |
| Endorsements' words, the lapse warning (61.197), the A.13 airport warning (91.131(b)(2)), those in force, ACS codes; a handbook page's figures | `lib/endorsements.ts`, `lib/checkride.ts`, `features/airplane/lib/handbookText.ts` | the engine: `endorsement_render`, `endorsement_lapse`, `endorsement_warnings`, `endorsements_in_force`, `acs_codes`, `handbook_figures` | the engine's own tests |
| True to magnetic (FAA-H-8083-25C, ch. 16); a visibility as a report writes it (FMH-1 Table 6-1) | `lib/magnetic.ts`, `lib/format/figures.ts` `reportedVisibility` | the engine: `magnetic_of`, `visibility_reportable` (`Emergency.magnetic`, `StripTrack`, `Format.reportedVisibility`; the same on Android) | `rules/flight.json`, `rules/weather.json` |
| Runway numbers and calm winds (AIM 7-1-28); the FAA's words, airspace names, special-use limits, frequencies, fuel | `features/plan/pattern.ts`, `features/plan/wind.ts`, `lib/advisories.ts`, `lib/frequencies.ts`, `lib/airspace.ts`, `lib/stopServices.ts` | the engine: `gonogo_runway_number`, `runway_calm`, `wind_calm`, `faa_words`, `title_case`, `short_airspace_name`, `sua_altitudes`, `frequency_line`, `fuel_names` (`AirportWords`) | the engine's own tests |
| An ATC clearance heard, read into its items and the route it gives (AIM 4-4-3, 5-2-6; figures AIM 4-2-8, 4-2-9) | `lib/clearance.ts` | the engine: `read_clearance`, `cleared_route` (`Clearance`) | `clearances.json` |
| An ATIS or AWOS/ASOS broadcast heard, read into its figures (AIM 4-1-13, 7-1-11; JO 7110.65 2-6-6, 2-7-2) | `features/place/atis.ts` | the engine: `read_atis` (`Atis`) | `atis.json` |
| A transmission said to us by its call sign, and where its "direct" sends us (AIM 4-2-4) | `lib/heardCall.ts` | the engine: `our_call`, `direct_of` (`HeardCall`) | `heardCalls.json` |
| A clearance's places found among the airports, navaids and fixes given: the planner's near the route, or the kept regions' with no signal | the planner's /api/clearance/places | the engine: `clearance_places` (the planner), `spoken.rs` (`Engine.hear` on `CyclePacks.keptPacks`) | `clearancePlaces.json` |

Where the Swift copies still differ, the fixtures leave the case out:

- `FilingForm.hhmm` takes whole minutes, where the web's `hhmmForm`
  rounds a fraction first -- whole minutes are fine, the owner said
  (2026-10-28); the route item files no departure or arrival
  procedure from the phone yet.

## The words, with no signal

The Brief's "The Weather in Words" and the Go / No-Go's "The Flight in
Words" (`Wingtip/Words/`) are a few plain sentences over the figures,
each with the chips of the figures it rests on; a chip opens the report
as sent. Every figure is the engine's or the planner's; a model only
writes the sentences, and never a figure of its own:

- `WordsFor` asks this iPhone (`OnDeviceWords`: Apple's on-device model,
  FoundationModels with Apple Intelligence on, then Apple's Private Cloud
  Compute), and says why in plain words when it cannot (no Apple
  Intelligence, the model still downloading). The caption over the
  sentences says which wrote them ("On this iPhone", "Apple's Private
  Cloud Compute"). The planner's Claude path was taken out on 2026-11-12
  (decision 0041).
- The figures go to the device's model as compact JSON of `{id, label,
  text}` (`WordsFigures`), with the planner's own ids (`metar:KMSN`,
  `taf:KMSN`, `hazard:0`, `tfr:<notam id>`, `finding:fuel`,
  `risk:<factor>`), so a chip means the same thing whichever model
  wrote the sentence. The instructions forbid any figure not in the
  input.
- Every sentence is checked on the phone (`Words.checked`, the
  planner's app.ai_words.checked again): one citing an id it was not
  given, or nothing, is dropped, since a model can cite wrongly, and
  at most ten are kept. `WingtipTests/WordsTests` holds the order of
  the providers and the guard.
- FoundationModels is used directly: the app's oldest iOS is 27, which
  has it, Private Cloud Compute and image reading included; a phone without Apple Intelligence, or with the model still
  downloading, is told why in words and given the engine's answer.

## Ask and the Brief's glance, with no signal

`Wingtip/OnDevice/` answers Ask in the air with nothing leaving the
phone, and gives the Brief its glance. The figures are the engine's on
the phone or the planner's as last fetched; a model only words them:

- **Where an answer comes from** (`AskRouter`): this iPhone, always;
  nothing goes to Wingtip's server for an answer, and the caption over each
  answer says which of Apple's models wrote it. The planner's Ask (Claude
  in the assistant service) and the menu that chose between them were
  taken out on 2026-11-12 (decision 0041).
- **The tools** (`OnDeviceTools`, Foundation Models' `Tool`): the field's
  METAR, TAF and density altitude; the wind on its runways; the fuel; the
  glide; the nearest fields from the cycle packs. Each asks the engine
  (`FieldFigures`, `FlightFigures`: `wind_components`,
  `pressure_altitude_ft`, `gonogo_density_altitude`, `filed_endurance`,
  `glide_range`, `best_fields` over `airports_in_view`) or quotes the
  report as sent, and hands the model `[id] label: words`; each chip
  ends with its source line. There is no ADS-B (FIS-B) weather on the
  phone yet, so the reports are the briefing's, with the time they were
  fetched.
- **The guard** (`OnDeviceAsk`): a sentence citing an id no tool handed
  over is dropped (`Words.checked`), and so is one quoting a number not
  in the figures it cites (`NumberGuard`).
- **With no model** (an older iOS, Apple Intelligence off, the model
  still downloading, or nothing kept): `EngineWords` reads the question's
  words for its topic and says each figure as the engine's own sentence,
  captioned "The engine on this iPhone" with why.
- **The Brief's glance** (`BriefSummary`, `BriefSummarySection`): "At a
  Glance" over the Go / No-Go gives the verdict and at most three actions (docs/decisions/0012),
  guided generation of `BriefGlanceAnswer` from the findings held. The
  finding must be the verdict's, each action must name a finding acted
  on and quote only its numbers, or the engine's `Glance` is shown. Say
  It reads it aloud.
- `WingtipTests/OnDeviceAskTests` and `OnDeviceRouteTests` hold the
  engine's figures through the bridge, the tools' calls through
  `GeneratedContent`, the guided glance parsed from JSON, the guard, the
  router's falls and the degrade with no model, with the model faked.

## Apple's guidance, and where the app stands

Apple names no architecture; for SwiftUI it asks for a declarative data
flow: views as values of state, state owned once in `@Observable`
models and handed down through the environment, the models asking the
rules (here the engine) for the rest. The app follows that, and these
pieces close the gaps a review against Apple's guidance found (the
owner, 2026-11-03):

- **App Intents** (`Wingtip/Intents/`): plan a trip to a place, brief a
  flight to one (the Brief opened through `BriefAsk`), the nearest
  airports, the weather at a field, direct to a place, and start or stop
  listening to the radio ("start recording"), as Siri, Shortcuts and
  Spotlight phrases (`WingtipShortcuts`). The fields Siri suggests are
  indexed in Spotlight (`AirportSpotlight`, an `IndexedEntity`) and open
  their card (`OpenAirportIntent`). The airport
  is an App Entity (`AirportEntity`: the kept route's, the Favorites and
  the Recents suggested, the planner's search behind them), so "Plan a
  trip to KLAS in Wingtip Maps" goes in one breath. An intent that opens
  the app names its `AppCommand` (`CommandIntent`), and the system hands
  the intent to the scene (`TargetContentProvidingIntent`,
  `onAppIntentExecution` in `Intents/IntentScenes.swift`); `RootView`
  applies it (`RootView+Commands.swift`).
- **Home Screen widgets** (`WingtipWidgets/FlightWidgets.swift`,
  `Wingtip/WidgetFeed.swift`, `Wingtip/Shared/WidgetSnapshot.swift`): the
  next flight's route, figures, Go / No-Go and departure weather on the
  Home Screen and the Lock Screen, from a snapshot the app writes to the
  App Group (`group.app.wingtipmaps`) only as it changes, so the widget
  never asks the planner and never spends its redraw budget idly.
- **Universal links and files** (`Wingtip/Intents/Links.swift`): a route,
  a field or an airplane shared from the site (`/app/plan?dep=…&dest=…`,
  `?place=`, `?flight=`) opens in the app as an `AppCommand` (`.onOpenURL`, `CommandHost`), and a GPX
  or KML track from Files or Mail is flown again on the map (the document
  types in project.yml). The sign-in link stays `Session.open`'s.
- **A Live Activity** (`Wingtip/Activity/`, `WingtipWidgets/FlightActivityWidget.swift`,
  `Wingtip/Shared/FlightActivityAttributes` and `FlightActivityLines`):
  a flight in progress on the Lock Screen and in the Dynamic Island with
  the next fix and the time to it, the ETA, the planned fuel left (only
  with an airplane picked), the frequency ATC last handed us and the
  copilot's message, from the app's in-flight models (`InFlight`'s
  engine answer, `Copilot`, `AtcCopilot`: `FlightActivityContent`). It
  starts with the dry run or own ship under way with a routed plan, or
  from the Control Center control (iOS 18's Start Flight toggle,
  `WingtipWidgets/FlightControl.swift` with `Shared/FlightControlIntent.swift`,
  a LiveActivityIntent run in the app by `Activity/FlightSwitch.swift`
  from the route kept on the phone), and ends five minutes after landing.
  Every word is written by `Format`, compiled into the extension.
- **In flight** (#218, the owner's option A of 2026-11-08):
  `Wingtip/InFlight.swift` is the view model each fix (own ship's or the
  dry run's) is asked of the engine through once -- `in_flight`,
  `vertical_speed`, `glide_ring` -- and FiguresStrip, both strip layouts,
  the bar and the map read it. At flying speed `Views/InstrumentsBar.swift`
  sits over the map under the alerts and the radio: groundspeed, track
  (magnetic on a route, else marked T), GPS altitude (Core Location's sea-level `altitude`, none when `verticalAccuracy` is 0 or less, never `ellipsoidalAltitude`), vertical speed; on
  the route the next waypoint's distance, time to go and desired track,
  the distance off course and the destination's arrival in Zulu with the
  fuel the plan leaves; Nearest (the Nearest list with Divert) one tap
  away; and "A Planning Aid, Not for Navigation" (`Wording.planningAidNoticeTitle`). The glide ring is drawn
  dashed about the airplane (`FlightMapLayer`'s `GlidePolyline`) over the
  higher of the packs' ground under it (the packs' ahead answer's
  `ground_ft`, asked with the alerts network or none) and the nearest
  field. A field's Charts list has Diagram with your position
  (`Views/DiagramOwnShip.swift`): the FAA's PDF drawn by PDFKit, own ship
  placed by the diagram's own latitude and longitude marks (the free
  d-TPP's diagrams have no GeoPDF georeference; KORD's and a few others
  have no marks, and say so).
- **A cockpit ADS-B receiver** (`Wingtip/Receiver/`), parked behind
  `WingtipReceiver` (project.yml, `Receiver.enabled`, off until Apple
  grants the multicast entitlement; [receivers.md](receivers.md)): a
  Stratux, Sentry, SkyEcho or a Stratus in open mode on the Wi-Fi sends
  GDL 90 to UDP port 4000; `ReceiverListener` (Network.framework) gathers
  it and once a second the engine reads it into the picture it holds
  between reads (`HeldPicture` over the engine's `ReceiverSession`,
  `receiver_delta`, `engine/crates/receiver/src/held.rs`), off the main
  actor, and not at all when nothing was heard and nothing ages. Only the
  bytes go over and only the receiver, own ship, its traffic and a
  revision of the FIS-B texts and NEXRAD come back, so the hundreds of kB
  of FIS-B never cross each second; the NEXRAD is asked again only when
  its revision moves, a field's reports when its card asks. A listener that fails (the port
  taken, Local Network refused) says so on the setting's row
  (`Receiver.problem`) and is tried again only when the network or the
  setting changes. Its GPS becomes own ship where the device has
  none, as a Wi-Fi iPad has, or where it is twice as good, and the
  device's is taken back once it is 3 s old (`receiver_position`,
  `OwnShipSource`, `OwnShip.fromReceiver`). Its traffic is drawn ahead of
  the internet's, merged by ICAO address (`receiver_traffic`, through
  `Traffic`), and an airplane's card says "Heard by Stratux 3 s ago"; a
  chip on the map says "Stratux · 12 targets · GPS", whose position is
  shown and the NEXRAD's age; a field's FIS-B METAR and TAF show on its
  card's Weather tab when the weather service has none, and the route's
  in the Brief's From Your Receiver (`receiver_reports`); FIS-B NEXRAD is
  drawn over the chart (`receiver_nexrad`, `NexradMapLayer`). Settings ›
  Data has ADS-B Receiver: Auto or Off, and the position's source; off
  in Settings › Extras (below) nothing listens.
- **Settings › Extras** (`Wingtip/Extras.swift`, `Views/ExtrasSection.swift`;
  the feature review, docs/store/feature-review.md, 2026-11-21): the parked
  features, a stock switch each after In Flight, off by default, kept in
  UserDefaults as `extras.<key>` -- ATC Copilot (`atcCopilot`: Comms
  Assist, the ATC alerts, the clearance card and its Listen and Read back,
  the radio's shortcuts; `ClearanceListener` listens only with it on),
  ADS-B Receiver (`adsbReceiver`: `Receiver.listening`), Other Airplanes
  (`otherAirplanes`: another airplane's Alert/Follow, Debrief, flights,
  base and history, and its watches asked; `Extra.airplaneHistory`, the
  pilot's own always), Model Weather (`modelWeather`: the Map card's menus,
  nothing fetched) and Training Tools (`trainingTools`: Practice; the
  diversion drill is Nearest's and stays). Off, a setting saved inside one
  acts as off. A UI test turns one on with `-extras.<key> "<true/>"`.
- **The privacy manifest** (`Wingtip/PrivacyInfo.xcprivacy`): what is
  collected and the required-reason APIs used; the session is cookies in
  `HTTPCookieStorage`, and `UserDefaults` holds no secret.
- **Strict concurrency** (`SWIFT_STRICT_CONCURRENCY: complete` in
  project.yml): Swift 6's language mode (`SWIFT_VERSION: "6.0"`), so a
  data race is a compile error, and every warning is one too
  (`SWIFT_TREAT_WARNINGS_AS_ERRORS`). Approachable Concurrency is on
  (`SWIFT_APPROACHABLE_CONCURRENCY`, Swift 6.2): a `nonisolated async`
  function runs on its caller's actor, and work meant for the thread
  pool is a `@concurrent` function, awaited where it is needed, not a
  `Task.detached`. State shared with MapKit's or Network's threads is in
  a `Mutex` (Synchronization) the compiler checks; `@unchecked Sendable`
  is left only on subclasses of MapKit's renderers and tile overlays and
  on `TileCache` (NSCache), each saying why. The app target is main
  actor by default (`SWIFT_DEFAULT_ACTOR_ISOLATION: MainActor`): what is
  not marked runs on the main actor, as the screens and their models do,
  and what runs elsewhere says so with `nonisolated` on its type or
  member -- the engine's calls and the contract's generated types
  (`engine-contract-apps.sh` writes them so), the design tokens
  (`design-tokens.sh`), the servers' middleware, coders and errors, the
  map's tile pipeline (`Tiles/`), MapKit's overlay and renderer
  subclasses, the kept files (`KeptForAir`, `OfflineStore`, `CyclePacks`),
  the receiver's listener, the on-device model's tools and figures, the
  App Group's store the widgets read, and what the App Intents call (the
  intents themselves are left to App Intents' own isolation: an explicit
  `nonisolated` refuses their `@Parameter` properties). A nested type
  does not take its container's `nonisolated`, so each says its own. The
  widgets, the watch and the unit tests are main actor by default too;
  the UI tests are not, every class there being an XCTestCase, whose
  initialisers and setUp are XCTest's nonisolated ones. The libraries
  (WingtipEngine, PlannerAPI, GatewayAPI) stay nonisolated for their
  callers.
- **A string catalog** (`Wingtip/Localizable.xcstrings`,
  `SWIFT_EMIT_LOC_STRINGS`): every `Text` gathered at build, so a second
  language is a column, not a rewrite. xcodebuild extracts the strings
  but, unlike Xcode's editor, never writes them back: after a build that
  adds or drops a string, `scripts/build/ios-strings.sh` syncs the catalog
  from the build's `.stringsdata` (`xcrun xcstringstool sync`), and CI's
  iOS job fails with `--check` when the committed one differs.
- **Acknowledgements** (`Wingtip/Settings.bundle`, About's
  "Acknowledgements", which opens the app's page in Settings): the
  open-source licences of the Swift packages, written by LicensePlist from
  a build's SourcePackages, with the engine's crates and Apple's NOTICE
  files (`license_plist.yml`). After a change of package, run
  `scripts/build/licences.sh ios <DerivedData>/SourcePackages` and commit
  the bundle; CI's iOS job fails with `--check` when it is stale
  (docs/legal/credits.md, "Open-source licences").
- **Scene restoration**: the pages a scene was on come back with it
  (`@SceneStorage` in `RootView`).
- **A UI smoke test** (`WingtipUITests/LaunchTests`): the app launched
  and its first screen shown, run by the runner with the unit tests,
  offline on the recorded answers (below, "Recorded answers for the UI
  tests").
- **Time-sensitive notifications** (`Wingtip/Notifications.swift`): a
  call to us on the radio, traffic near own ship and a watched
  airplane's takeoff or landing, told at Apple's time-sensitive level
  only while the app is not in front (on the screen the banner, the
  amber mark or the haptics say it), with permission asked in the
  moment the pilot first asks for one. The entitlement is in
  project.yml.

## Checklists and the passenger briefing

Each airplane's checklists (#220; the owner's decision of 2026-11-08:
free, kept on the device) are two plain texts, normal and emergency,
kept in UserDefaults by the N-number, else by the type's profile where
no N-number is picked (`Wingtip/Checklists.swift`, `LocalChecklists`),
and read by the engine's `checklist_read` (`ChecklistText`); the gateway's
checklist is no longer asked for. They start empty: "Start from the
Phases" puts in the headings only, the phases of a handbook's Normal
Procedures and the emergencies of its Emergency Procedures (GAMA
Specification No. 1, Sections 4 and 3; `ChecklistPhases`, the same lists
as the web's and Android's), never a manufacturer's words. Each is
edited as text and run with its items ticked, a section's "n of m" by its
title, and Start Over (`Views/ChecklistViews.swift`, `ChecklistModel`).
They open from the Aircraft tab and from each of the pilot's airplanes;
the map has no emergency button (the owner, 2026-11-08).
The watch is sent the normal list.

The Brief's Passenger Briefing (#223, `Wingtip/Passengers.swift`,
`Views/PassengerBriefingView.swift`) is the FAASTeam's SAFETY briefing
(FAA Safety Briefing, Jan/Feb 2007 and Jul/Aug 2014), each item with its
source under it -- 14 CFR 91.107(a)(1) the only one a regulation asks
for, (a)(2) and (3) the belts fastened, the ACS's PA.II.B.S2 for the
doors and the propeller -- ticked for the flight (its route and day) and
kept on the device. Under them, the flight in a few lines for the
passengers -- the fields by name, leaving on the phone's clock and in
UTC, about how long in the air, landing, and the destination's weather in
words where it reports -- sent with the share sheet. The live track for
passengers waits for the server on AWS.

## The Apple Watch app

`apps/ios/WingtipWatch/` (the owner's ask, 2026-11-03) is a companion of the
iOS app, bundle id `app.wingtipmaps.ios.watchkitapp`, watchOS 26 and
later (decision 0040's amendment): three pages,
Timers (a flight timer and a hold/approach timer, each a `Stopwatch`
worked out from the clock at each draw under a `TimelineView`, so it is
right when the display wakes), Checklist (the picked airplane's sections
and items, ticked on the wrist, a section reset by a swipe) and Nearest
(the fields nearest the watch's own fix, or the phone's).

The watch links no engine (the XCFramework has no watchOS slice) and
calls no server. The phone (`Wingtip/WatchLink.swift`) sends the
airplane's normal checklist, as kept on the phone, and the pilot's fix as the
WatchConnectivity application context, and answers the watch's nearest
question from the planner (`Planner.nearest`; the cycle packs give the
airspace at a point only, so offline the watch is told the planner is
out of reach). Every message is a small Codable struct in
`Wingtip/Shared/WatchMessages.swift`, compiled into both apps and
round-tripped in `WingtipWatchTests`. No complication yet.

It is parked (the feature review, 2026-11-21): the phone's app no longer
embeds it (project.yml), so the App Store build has no watch app, its
screenshots or its questions, and `WatchLink` activates no session
without it in the bundle (`WatchLink.bundled`). The target and its sources
stay, built by the `WingtipWatch` scheme alone; to bring it back, the
`Wingtip` target depends on it again with `embed: true`. No workflow
builds that scheme: `WingtipWatch`'s tests need a watch simulator paired
with the iPhone one, picked as a pair (`xcrun simctl list pairs`) and
given as `-destination "platform=watchOS Simulator,id=…"`. In the developer account the watch
app needs its own app id (`app.wingtipmaps.ios.watchkitapp`) and a
provisioning profile beside the phone's for TestFlight.

Still open, as decisions rather than code: the app on the phone is the
web app in a web view until this one is the product; local records
(plan history, kept airplanes, watches) in SwiftData with iCloud sync
are the other session's batch.

## Speed, and how it is measured

The owner's ask (2026-11-03) for a fast app with no workarounds, done in
these places:

- **Tiles** (`Tiles/ChartTileOverlay`, `TileStore`, `KeepRoute`): the
  chart's renderer draws the pyramid's own tiles (below); a decoded tile
  is kept in memory (`TileCache`, 96 MB, about three screens) in front
  of the disk store and the network, concurrent loads of one tile are
  coalesced, the loads of tiles that leave the view are cancelled, and a
  kept route's tiles bring their parents one and two levels up, so a
  zoom out is answered from the phone. Decoding (with the day's lift)
  runs off the main thread, about 7 ms a tile, and drawing a decoded
  tile on MapKit's drawing threads about 1 ms (measured on the Mac mini,
  2026-11-08). Each load is a signpost (`app.wingtipmaps.ios`, `tiles`).
- **Marks** (`Views/ChartMap`, `Views/AirportMarks`): the airports'
  annotations carry display priorities from the in-view answer's
  `mark_order` (the engine's `field_mark_rank`, as the web's tiles'
  `rank`; a pack's field, which has none yet, asks the rule with what its
  pin carries), so MapKit drops overlaps rather than drawing them; the
  checkpoints' annotations are diffed, not removed and re-added.
- **The map's data from the packs** (`PackMapData`, `Views/ChartOverlays`):
  the airports, airspace and navaids in view are asked of the engine's
  pack readers (the airports of the planner where no pack answers; the
  planner's airspace and navaid in-view answers are gone since the web
  draws them from the overlay tiles), so in flight the map draws with no
  signal. They are asked again during a
  pinch, not only once the fingers lift, whenever the view changes level
  or leaves the box already asked for (`ViewFetch`, as the web's
  useGlView), the packs answering at once.

- **A fix a second** (`OwnShip`): a view's body reads what changes
  only when the screen would: the map its height to 10 ft (`markedFt`)
  and the hazard colouring's height rounded down to 50 ft steps (never
  up, so the red band never starts late) with whether the
  airplane is at flying speed (`hazardFix`), so a fix in cruise runs
  neither the map's body nor `ChartMap.updateUIView` nor the engine's
  `hazard_view`; the cards their place to a thousandth of a degree
  (`coarseCoordinate`) or whether there is a fix at all (`hasFix`), the
  fix itself only in their actions. The flight recorder's reading of the
  whole track (`logbook_from_track`, some 3,000 points four hours in)
  runs off the main thread (2026-11-27).
- **Launch** (`ScreenModels.loadKept`): the path flown, the recorder's
  track and unsent tracks and the documents library (its shelf, its
  trash, every info.json and kept.json) are read off the main thread
  after the first frame, not in the app's init before it; nothing is
  written over a file before it has been read, and a fix taken
  meanwhile goes on after the track read.
- **The loops** (`Repeating`): each wake may move by 15% of its
  interval, so the receiver's, the traffic's, the Watch's, the Lock
  Screen's, the widgets' and the in-flight copilot's wakes fall
  together; a parked copilot writes nothing at each look.
- **Once a fix** (2026-11-27, round 3): flying speed is asked of the
  engine once (`OwnShip.took`), and the hazard, the path, the recorder
  and the instruments (`InFlight.took`'s `underway`) read that answer.
  The search's nearest fields are asked again by the coarse place, not
  the fix, so the plan sheet's search does not run again each second; a
  VOR card's radial is its own view, reading the exact fix only within
  5 nm of the station. The recorder sends the whole track to the engine
  once a minute of points below flying speed and once ten minutes at it.

## The map's look, beside the web's

The web map's look of 2026-11-07/08 (#510, #537, #539, #541-#544) is
brought over in MapKit's own way, the same result rather than the same
code:

- **The chart's tiles**: the 512-pixel @2x pyramid (#510) where the
  layer has it (`scales`), drawn by a renderer of the app's own
  (`ChartTileRenderer`): each tile's image goes into its own map rect
  with Core Graphics at full resolution. MapKit's tile overlay could
  not do it: it lays a tile's picture one pixel to a point whatever its
  size or density, so @2x tiles were drawn twice too large from each
  tile's corner (Beloit's under O'Hare, #549) and the 1x chart was a
  third of a 3x screen's pixels. The renderer picks the level whose
  tiles are stretched at most 1.5 times over the screen's pixels
  (`ChartTileMath`: from a whole level on a 3x screen), draws the last
  level enlarged past the pyramid's end, and covers a tile still loading
  with the part of the nearest level above it that is in memory. By day
  the web's lift of the chart (`ChartLift`: MapLibre's raster-contrast
  and -saturation 0.1); at night, dimmed, as printed. What is drawn
  over it takes the same dim (`Views/MarkDim`, the web's `map-dim` tokens
  and fixture): the marks by their alpha, own ship never, their words by
  colour at the web's words' light on their opaque halo; the lines and areas (the course and its dark edge, the
  airspace, the special-use areas, NEXRAD, the forecast areas) by their
  colour, the web's DIM_BY_COLOUR (`OverlayDim`), so they keep their
  contrast with the chart; the weather loop and the model weather by
  their opacity, the obstacle dots by colour; the terrain hazard's tint
  never. A chart's pages full screen are inverted once off the main
  thread and shaded by a view's alpha (`PageLook`), and the airport
  diagram with own ship is PDFKit's page inverted where it is drawn,
  own ship and the hot spots over it undimmed (`DiagramNight`).
- **ForeFlight-style overlays** (`Views/ChartOverlays`, `AirportMarks`):
  the planner's own airport mark (`Views/FieldMark`, the web's
  `airportMarkSvg`, option I of 2026-11-14: the surface class's ring in
  the chart's code, four ticks, the flight category the centre disc, R and
  M discs for private and military), at the in-view answer's `mark_size`
  step (1.5, 1.2, 1, 0.82), bold idents in the
  field's ink, the Class B, C and D rings in ForeFlight's brighter inks
  with their altitudes in a dark tab ("B: 100–30"), VORs with their
  frequency tag, and the web's colours from `chartColors.ts`,
  `airportMark.ts` and `glStyle.ts`.
- **Close in, Apple's map**: the chart lies over Apple's map and fades
  out from zoom 13 to 14 (`ChartFade`), and each field's runways are
  drawn from the FAA's data at their own width with their numbers turned
  to their true headings (`RunwaySurface`). The runways come from the
  planner's field (`/api/airport/{ident}`: NASR's surveyed ends and
  widths), since the phone packs hold no APT_RWY; the web reads them from
  the overlay archive. A soft runway (turf, grass, dirt, gravel) is
  drawn in the web's olive and the rest in its dark grey, the surface
  read by the engine's `gonogo_soft_surface`, the rule the short-field
  figures use. The web's colour follows the planner's HARD_SURFACES
  instead, so a runway of unknown or water surface is olive there and
  grey here.
- **TFRs**: always drawn (`Map/TfrLayer`, the web's TfrGl), in force
  by the engine's `gonogo_tfr_when` with no margin, its own times, as the
  web's (the Go / No-Go's half hour either side is a pass time's); a tap inside one opens its card
  (`Map/TfrTap`, `Views/TfrCard`) in the sheet, as the web's, last of what
  a tap can mean (a mark, then the course's leg, then a plate's page): its
  NOTAM number, its kind with Active or Later, where it is and the rule it
  is under (`tfr_read`), its times with their zone and, where either end is
  not this year's, the year.
- **One reveal**: a cover over the map, with Wingtip's mark turning in the
  middle of what the sheet leaves (`MapLoading`; still under Reduce
  Motion), until the chart's tiles and the first overlays are in, at most
  2.5 s; the map opens on the pilot's last position (`MapOpening`) at the
  web's opening zoom, re-centred under the mark as the sheet settles
  while it loads (the web's #543).
- **Before the engine**: nothing to wait for on the phone: the engine is
  linked into the app, so a GPS fix can never come before it (the web's
  #544 was its .wasm loading after the map).
- **Answers cached** (`API/Gateway`): the session keeps a URL cache
  sized for a flight, honouring the planner's and the gateway's
  Cache-Control, so a view come back to is answered from the phone.
- **Measured**: `WingtipTests/PerformanceTests` keeps clock and memory
  figures for the engine's readers and the map's decoding on the runner,
  and `Metrics` subscribes to MetricKit, so launch, hang, battery and
  crash reports come from real phones into the system log.

## 3D and the model weather, the MapKit way (2026-11-12)

The web's 3D (`features/plan-map/terrain`) and its model weather
(`features/weather-flow`) on the iPhone, built from MapKit's and
SwiftUI's own parts rather than a copy of the web's WebGL. What MapKit
can and cannot do here is from Apple's documentation (MKOverlayLevel,
MKMapConfiguration.ElevationStyle, MKMapCamera, "Displaying overlays on
a map") and the WWDC22 session "What's new in MapKit" (10035), whose
transcript states the overlay rules.

**3D** (`Map/MapTerrain.swift`, `Map/ApproachLines.swift`). The Map card
has Terrain, Flat | 3D, segmented as the web's Map menu has it.
`RaisedMapView` (the app's MKMapView) does the rest:

- The ground is MapKit's: `MKHybridMapConfiguration(elevationStyle:
  .realistic)`, Apple's imagery with its terrain and labels, and the map
  tilts (`isPitchEnabled`, the camera opened at the web's 50 degrees;
  flat and north up again after). The standard map's realistic style
  stands up only where Apple has its 3D City Experience and "will
  automatically fall back to ... a flat elevation" elsewhere (WWDC22),
  so the imagery is the 3D a pilot gets over the country.
- The FAA chart is taken off in 3D, with the USGS imagery under it.
  "When adding an overlay to a map with realistic terrain, MapKit will
  automatically transition the map to a flat representation" (WWDC22),
  and the chart is an `MKTileOverlay` drawn flat in map points: it
  cannot drape over Apple's ground. Apple's imagery is then the map,
  Apple's data on Apple's map (CloseImagery's note on its terms).
- Every other overlay is moved to `.aboveRoads`, which "will be shown on
  top of the terrain" under the labels (WWDC22, MKOverlayLevel), and
  back to the level it was asked for when the map is flat again; one
  added while in 3D goes there too. Whether a custom `MKPolyline` at
  that level lies on the 3D ground or still flattens the map is to be
  seen on the phone: WWDC22 says ordinary overlays flatten it and only
  the Directions API's route follows the terrain, while Apple's forums
  (thread 825523) say `.aboveRoads` overlays drape. Either way the
  lines are on the ground, never in the air.
- Lines are draped, not raised: an `MKPolyline`'s points are latitude
  and longitude, with no altitude, and MapKit has no way to stand a
  custom line or volume in the air. So the route and the procedures
  are on the ground; the way in to the destination is the engine's
  `approach_scene` drawn on the ground (each runway's extended
  centreline dashed white, the pattern's ring in teal), and its
  glidepath and the approach at their altitudes, the route's curtain,
  the obstacles stood up and the sky are not drawn.
- The airspace stays flat with its tabs, as MapKit cannot raise a
  custom volume.
- Traffic stays annotations: MapKit draws an annotation on the ground
  ("seamlessly displayed at the correct elevation", WWDC22) and has no
  altitude for one, so each airplane keeps the engine's TCAS tag
  (`traffic_marks`, "+12" against own ship) as its height.

**Terrain Hazards** (`Map/TerrainHazard.swift`, `Map/HazardTiles.swift`,
`Map/HazardLayer.swift`, `Map/HazardRows.swift`). The web's hazard
colouring, the Map card's row under its layers: Off (the default), On,
or In Flight, and while it is not off Red Within, segmented from the
engine's `hazard_view` clearances. The engine is given own ship's GPS
speed and height (to 50 ft) and the plan's cruise and picks the altitude,
whether to draw, and the red and amber lines. MapKit has no colour
relief, so `HazardTileOverlay` (an `MKTileOverlay`) fetches the planner's
terrarium terrain tile through the generated client, decodes its heights
once (kept in an `NSCache`), and colours each pixel clear, amber or red
against the lines off the main thread. MapKit's stock tile renderer keeps
the tiles it draws and reloads them only when the lines move. The DOF's
obstacles round the view (the half-degree box the web uses, from its
zoom 9) are levelled by the engine and drawn as dots, red and amber
only. It is held off the map in 3D with the chart. On the Profile, the
side view's obstacles are posts coloured by `profile_obstacles`, with the
tallest three named MSL (AGL). The TAF cloud bases, the freezing level
and the icing from `/api/route-profile/weather` are drawn over them
(`Profile/ProfileHazardMarks.swift`), and a key under the chart says
each one's source and time (`Profile/ProfileWeatherKey.swift`).

**Model weather** (`ModelWeather/`). The Map card's Model Weather menu
(Off and the web's twelve fields) and, where the field has them, its
Level menu (Surface ... FL300, Max; the engine's `flow_levels`).
`ModelWeather` reads the planner's `GET /api/weather/flow` every ten
minutes and each hour's picture at its version; `FlowGrid` reads a PNG's
channels as the field's `unscale` range (alpha 0 is no value, the wind
its east and north parts), `FlowPaint` colours it by the field's ramp
into a Mercator picture, and a custom `MKOverlayRenderer`
(`ModelWeatherLayer`) draws it just over the chart and under the
airspace and the route, at the web's strength. The ramps and the
legend's words come from the engine's `model_weather_bands` and
`aviation_grid_bands` and the tokens' `color.weather.flow-*`
(`FlowLooks`, the web's flowLook and aviationLooks). An hour past on the
precipitation is the radar's mosaic, as on the web. The hour's
G-AIRMETs are the planner's weather map at its time, dashed in their
hazard's colour with AWC's short label (`gairmet_hazards`). A tap that
finds no mark puts the value's badge there (`FlowReading`: the engine's
`compass_point`, `precip_intensity`, `cape_category`, `icing_severity`,
`turbulence_category`). The timeline is a glass bar in the banners'
column: Play (once through, never under Reduce Motion, paused in the
background), the title, the day and the Zulu hour with how far ahead,
1h | 12h on the precipitation, and a stock `Slider` with the first and
last hours as its labels; under it the legend card: Close, the field's
and the level's menus, the ramp with its ticks and "AWC winds, 12Z".

Where it differs from the web: no streaks (the owner took the fields
and the AIRMETs without them, 2026-11-12), so no world wind beyond
AWC's box either; no hatch outside the box; no temperature pills at
the pilot's position and favourites; the precipitation's badge has no
sun, moon or cloud glyph; the legend and the timeline sit together at
the top, as the iPhone's sheet covers the foot. The web's Shaded
terrain is not offered, as MapKit draws no hillshade of the app's
own elevation tiles.

## Downloads: the chart with no signal

Settings › Data › Downloads (`Wingtip/Offline/`) keeps a region's chart on
the phone, as ForeFlight's and Garmin Pilot's downloads do: a sectional
sheet's coverage ("Chicago", "Twin Cities"), a state, or the map's view,
picked on a list or on a map of the sheets. The planner cuts each one
from its cycle's archives (`/api/offline-charts`,
`wingtip.offline_charts`): one PMTiles file per chart kind and density
(Sectional, Terminal Area, IFR Low, High and Area; Sharp is the 512-pixel
@2x tiles, Smaller the 256), each sized before it is fetched (Chicago's
sectional 583 MB sharp, 206 MB smaller). `DownloadsModel` holds the
screen; `OfflineDownloads` fetches the files with a background
URLSession, so they come with the app closed (`OfflineAppDelegate` takes
iOS's hand-over); `OfflineStore` keeps them under Application Support,
out of the backup, with `manifest.json`. The region's cycle packs are
fetched with it (`CyclePacks.keep`), so its airspace and places answer
with no signal too.

The map reads a tile from a downloaded region first (`TileStore.read`
asks `OfflineStore.tile`), at the density asked for or else the other,
then from the tiles it fetched as it went, then the network.
`PMTilesReader` is the phone's own reader of the format (spec v3): the
header once, each directory once as it is needed, then the tile's own
bytes, by ranged reads of the file (`pread`, so no lock is held over
the disk), never mapped whole (Alaska's sectional at 2x is 7 GB). Every
offset and length is checked against the file: a damaged or truncated
archive is a tile it does not have, never a crash
(`PMTilesDamageTests`). When the planner has the next cycle, a kept
region offers "Update to" it; on the day the old edition is replaced
(0901Z on the next one's date, the engine's `data_cycle` asked at the
minute) it is said to be expired and kept until
its update is whole, then removed (`OfflineStore.sweep`; warn, never
limit). Offline across a changeover, the chart answer still the old
cycle's, a region of the next cycle updated ahead is drawn from 0901Z on
its date (`OfflineStore.keptInForce`, the engine's `data_cycle`; asked
each minute by `Charts.watchChangeover`, which draws the map again when
it turns); past the region the old chart stays, and Ready to Fly says it
is out of date. `WingtipTests/OfflineChartsTests` reads an archive the planner's
writer made, leaf directories and all.

Downloads' Plates keeps the FAA's plates a state at a time, as ForeFlight
and Garmin Pilot download them: the planner lists each state's open
fields and their charts of the d-TPP cycle in force with their size
(`/api/plates/states`, `/api/plates/states/{cycle}/{state}`), asked once
("Download California's plates?", its charts, fields, size and cycle),
and each chart is kept as Keep for the Air keeps a flight's
(`KeepPlates`), with the app open. `StatePlates` holds the record of the
kept states (`state-plates/kept.json` and each state's list, under
Application Support): its cycle, the charts done of those wanted, the
failures with Try Again, swipe to Delete, which deletes the state's files
but those another kept state also holds (a region's takeoff-minimums
booklet is in each of its states) or a route kept for the air holds (Keep
for the Air's manifest names its files). The section's footer names the cycle
and when it ends ("Cycle 2611, until 24 Dec 0901Z"). With the app active
(at launch, back in the foreground and each minute) a stopped download
goes on, and a kept state whose cycle the planner's `next_at` says has
been replaced is fetched for the cycle the planner now serves, the old
one's files deleted once the new one is whole (`refreshDue`;
`WingtipTests/StatePlatesTests`).

The web app has no Downloads: a browser cannot be relied on to keep
gigabytes (Safari may clear a site's storage after seven days without a
visit, and every browser caps it and may evict it under pressure). The service worker keeps the tiles looked at and a route's corridor
(KeepRoute). A later path for an installed web app would be the same
archives in the Origin Private File System, with
`navigator.storage.persist()` asked first, read by the `pmtiles`
library the overlays already use.

## In the air with no signal (2026-11-10)

What keeps working on the iPhone once the network is lost, after the
offline audit of 2026-11-10:

- **Nearest and Emergency's best fields** ask the planner, and with no
  answer in five seconds (`Planner.inFlight`) take the fields from the
  cycle packs kept on the phone (`OnDevice/PackFields`: the engine's
  `airports_in_view`, ranked by its `best_fields`, the pilot's own glide
  ratio where an airplane is picked). The list says "From this iPhone,
  without weather": the packs hold no METAR, elevation or runway. The
  search's Nearest group and the Watch's take the same fallback
  (`Planner.nearestOrPacks`). With no GPS fix both say "Finding your
  position…" for ten seconds, then "No GPS Position" and what to do, or
  with Location off a link to Settings.
- **Direct To and a diversion** need the planner for the new route's legs.
  The route before is held until the nav log is whole; with no connection
  it is put back and "Not changed: no connection" said under the route's
  Direct row and in Emergency (`Plan.directFrom`, `undoDirect`), so the
  route box, the line and the legs are always one route's.
- **Keep for the Air** also keeps each route field's NOTAMs under the key
  the airport card reads (`KeptForAir.fieldNotamsKey`), the newest radar
  frame's tiles 25 nm either side of the course at zooms 5 to 8, at most
  300 (`Offline/KeepRadar`, drawn by the loop where IEM can't be
  reached), each field's FAA diagram PDF for the own-ship diagram, and the
  route profile where the plan's own fetch had not brought it. Its plates
  are the flight's, as the planner names them (`/api/plates/flight`,
  `wingtip.plate_sets`): every chart of the departure, the destination
  and each stop, the alternate's (the one filed, else the engine's 91.169
  pick) and those of the fields within diversion range of the route (the
  engine's `diversion_range_nm`, from the picked airplane's own cruise and
  fuel; with none picked, none, and the line asks for one). Each is kept
  as the card's Charts tab shows it, its pages and their pictures, four at
  a time (`Offline/KeepPlates`), and the plates are on board only when
  every one was kept. Where the keep is offered (FPL's button, Ready to
  Fly's fix) their size is said first: "This flight's plates: about 42 MB,
  6 fields, within 90 nm of the route." (`KeepForAir.sizePlates`, asked
  again as the plan changes).
- **The corridor's chart tiles** are kept in Application Support
  (`kept-chart-tiles`, excluded from backup), which iOS does not purge;
  the tiles the map fetches as it pans stay under Caches (`TileStore`).
- **Ages.** The kept plan and briefing say their age from the launch
  (`KeptAgeLine`). An airport weather mark whose report was heard over an
  hour ago (a routine METAR is hourly, AC 00-45H ch. 3) is greyed, with its
  age by the ident (`FieldWeatherMarks.aged`).
- **Timeouts.** The plan's course, the nav log, chart tiles and the search
  give up after ten seconds with no byte (`Planner.read`), the in-air calls
  after five, and a body over 64 kB gets two minutes (`Planner.upload`).
- **Search** says "No connection" and matches the airports in the kept
  packs by ident or name (`PackSearch`); waypoints, towns and N-numbers
  need the planner.

Tests: `OfflineFieldsTests`, `FlightExtrasTests` (Direct To put back),
`KeptForAirTests`, `TilesTests`, `FieldWeatherMarksTests`.

## The App Store's privacy and first-launch rules (2026-11-10)

- **Privacy manifests.** `Wingtip/PrivacyInfo.xcprivacy` declares Email,
  Name, Phone Number, User ID, Other User Content and Precise Location
  (linked), Crash and Performance Data (not linked), and the
  required-reason APIs: UserDefaults `CA92.1` and `1C8F.1` (the App
  Group), File Timestamp `C617.1`, Disk Space `85F4.1` (Downloads' free
  space). The widget extension has its own (`WingtipWidgets/`,
  UserDefaults `1C8F.1`) and the Watch an empty one. The codes are
  Apple's NSPrivacyAccessedAPITypeReasons list's; `StorePrivacyTests`
  reads the bundled manifest. docs/privacy-inventory.md is the list.
- **Sign-out and Delete Account** erase the path flown, the flight
  recorder's track and the logged tracks not yet sent with their files,
  the session's answer cache and the gateway's cookies
  (`Session.forgetDevice`, `forgetCookies`).
- **A logged flight's track** goes to the saved flight it was flown as
  (`AutoLogbook`); where that upload fails (no signal after landing), the
  track is kept on the phone (`Logbook/UnsentTracks.swift`, beside the
  recorder's file) before the recorder lets its copy go, Flight Logged
  says so where the logged flight shows, with Try Again, and it is sent
  again each time the app comes to the front with a network.
- **Purpose strings** name the voice questions (microphone, speech) and
  the position read on in the background while flying (location).
- **The first launch** puts up no notice (round 3, as the web and
  Android): the planning-aid words are in About, on the instruments bar
  and at the kneeboard's foot.
- **Push in the App Store build.** `project.yml` keeps `aps-environment`
  development, which the archive's development signing needs; the App
  Store export re-signs with the distribution profile, whose value,
  production, the app then carries. To confirm: `codesign -d
  --entitlements - --xml Payload/Wingtip.app` in the exported `.ipa` shows
  `production` (`ci.yml` checks it wherever the export leaves an
  `.ipa`), or App Store Connect's build metadata lists the entitlement.

## Signing in from a link: whose account it is

An emailed sign-in link names no account, and anyone can mail a pilot a
link to their own (the security audit's M1 and L1, 2026-11-10). Before the
app spends a link's token, it asks the gateway whose it is and shows it on
its confirmation sheet ("Sign in as a•••@icloud.com?"):

- `POST /api/auth/magic-link/account`, form body `token=<the link's
  token>`, with the session's CSRF header as for `/verify`.
- `200 {"email": "a•••@icloud.com"}`: the link can still sign in, to that
  address (its first letter and its domain). Nothing is spent; the token
  still signs in once, by `POST /api/auth/magic-link/verify`.
- `404`, no body: used, expired or unknown, all alike. Say the link has
  expired and offer a new one; don't offer Sign in.
- `429`: 30 asks an hour from one address; say so and let the pilot try
  later.

## Sign in with Apple: the nonce

An identity token that leaks (a log, a proxy) could otherwise be replayed
until it expires (the security audit's L5). The gateway ties each token to
a nonce it issued to this session, used once:

1. `POST /api/auth/apple/native/nonce` (the session's CSRF header) answers
   `{"nonce": "<43 characters>"}`.
2. Set `ASAuthorizationAppleIDRequest.nonce` to the nonce's SHA-256 as
   lowercase hex (`SHA256.hash(data: Data(nonce.utf8))`, each byte `%02x`).
   Apple writes that into the token's `nonce` claim.
3. `POST /api/auth/apple/native` with `{"identityToken": ...,
   "authorizationCode": ..., "nonce": "<the nonce itself, not its hash>"}`.

The gateway checks the nonce is the one this session was given and the
token's claim is its hash; a nonce is spent by the attempt, so a failed one
asks for a new nonce. The iPhone asks a nonce as the sign-in page opens
and after each attempt (`Session.prepareAppleNonce`, `hashedNonce`).
Today the nonce is optional, so an older build keeps signing in; once
the app that sends it has shipped, the owner sets
`APP_APPLE_REQUIRE_NONCE=true` on the gateway, and a token without one is
refused. A token that carries a nonce claim is always refused without it.

## Sign in with Apple: revoked when the account goes

Apple asks an app that offers Sign in with Apple to revoke the pilot's
tokens at Apple when the account is deleted (App Review 5.1.1(v); Apple's
"Revoke tokens" and TN3194), so the app leaves the pilot's Apple Account
list of apps using Sign in with Apple. The identity token alone gives the
server nothing to revoke, so the app sends the sheet's
`authorizationCode` too (`SignInView`, `Session.signInWithApple`). The
gateway trades it at Apple's `/auth/token` with the bundle id as the
client and a client secret signed for it with the team's key
(`AppleAppTokens`, `AppleClientSecret`; the same `APPLE_TEAM_ID`,
`APPLE_KEY_ID` and `APPLE_PRIVATE_KEY` as the web's sign-in, the key
enabled for Sign in with Apple on the app's App ID), and keeps the refresh
token with the pilot and the client it was issued to (`pilots
.apple_token_client`, V49). Deleting the account revokes it with that
client (`AppleRevocation`); the web's own token goes with the Services
ID as before. Both are best effort: a sign-in or a deletion never fails
because Apple did not answer. A pilot who signed in on the iPhone before
this build has no token kept; their next sign-in keeps one.

### Checking on a device: does revoking the web's grant end the iPhone's? (N6)

One token is kept a pilot (`pilots.apple_refresh_token`, with
`apple_token_client`), so an iPhone sign-in writes over the web's, and the
web grant is then never revoked when the account is deleted (the deep
security review of 2026-11-21, N6). Revoking the web token before keeping
the iPhone's would fix that, unless Apple treats the two as one grant
(the Services ID grouped under the app's primary App ID) and the revoke
ends the new iPhone sign-in too. Apple's documentation does not say which,
so it is measured on a device before any code changes. It needs:

- an iPhone with a build of this branch signed for the real bundle id, and
  the web app, both on one gateway with Sign in with Apple configured (the
  rehearsal stack, `infra/rehearsal/run.sh`, or a dev stack with the
  team's key);
- a test Apple Account used for nothing else, and its settings open at
  account.apple.com, Sign-In and Security, Sign in with Apple;
- `psql` on that gateway's database, and the team's key to sign a client
  secret (`AppleClientSecret`'s claims: iss the team id, sub the client,
  aud `https://appleid.apple.com`, ES256 with the key id).

Steps, writing down each answer:

1. In the Apple Account's settings, stop using Sign in with Apple for
   Wingtip Maps if it is listed, so each grant below is new.
2. Sign in on the web with Apple. In the database:
   `SELECT apple_token_client, left(apple_refresh_token, 12) FROM pilots
   WHERE email = '<address>';` The client is the Services ID. Copy the
   whole token aside as WEB. The account's list shows Wingtip Maps once.
3. Sign in on the iPhone with the same Apple Account. The same query now
   gives the bundle id; copy the token as APP. Note whether the account's
   list shows one entry or two.
4. Revoke WEB as the gateway would, with the Services ID:
   `curl -s -o /dev/null -w '%{http_code}' https://appleid.apple.com/auth/revoke
   -d client_id=<services id> -d client_secret=<secret signed for it>
   -d token=<WEB> -d token_type_hint=refresh_token` (200 expected).
5. Then, for the iPhone's grant:
   - refresh APP: `curl -s https://appleid.apple.com/auth/token
     -d client_id=<bundle id> -d client_secret=<secret signed for it>
     -d grant_type=refresh_token -d refresh_token=<APP>`: an
     `id_token` back means the grant stands, `invalid_grant` that it ended;
   - on the iPhone, Settings, the Apple Account, Sign in with Apple: Wingtip
     Maps still listed, or gone (the app itself never asks
     `ASAuthorizationAppleIDProvider.getCredentialState`, so its own
     session says nothing here);
   - the Apple Account's list still shows Wingtip Maps, or not.
6. The other way round, from step 1 with a fresh grant: sign in on the
   iPhone first, then the web, revoke APP with the bundle id, and check
   the web's (refresh WEB with the Services ID).
7. Delete the account in the app and check that neither list shows
   Wingtip Maps any longer.

What the answers decide (record them under N6 in docs/SECURITY.md):

- **Step 5's grant stands:** revoke the kept token with its own client
  before writing over it (`PilotService.keepAppleRefreshToken`), so a
  deletion revokes the one grant left.
- **Step 5's grant ends:** keep a token each client (the web's and the
  app's in their own columns, a migration after the highest on any
  `claude/` branch), never revoke on replace, and revoke both at deletion.

## Building

The Mac mini has Xcode (`.tool-versions`' `xcode`, 27.2 and the iOS 27.2
SDK), so a build or a test runs there through `scripts/dev/one-at-a-time.sh`
(CLAUDE.md's table). CI builds it on the Mac mini's runner or GitHub's
`xcode-27` image (docs/CI.md), through `.github/workflows/ios.yml`:

- a pull request that touches `apps/ios/`, the engine, the web files the
  app bundles (`apps/web/src/lib/fixtures`, `apps/web/src/lib/acs.json`)
  or the workflow: WingtipKit's `swift test` on Linux
  (`mise run ios:logic`, "WingtipKit" above), the app's build and
  simulator waiting for the night;
- every night (`full`): the app and its tests built once by the `build`
  job (`mise run ios:build`), for any simulator: arm64, every device's
  resources kept (`ENABLE_ONLY_ACTIVE_RESOURCES=NO`), DWARF in the
  objects, no coverage or index, Xcode's compilation cache; the test
  products bundle uploaded, and the tests run as Xcode test plans side by
  side (`apps/ios/TestPlans`), each its own runner (`test (<plan>)`,
  `mise run ios:test`): `test-without-building -testPlan`, on the
  simulator booted first, the app installed with its use of the position
  granted (`simctl privacy … grant location`) and launched once
  (`scripts/ci/ios_boot.sh warm`), so the system's question never stands
  over the app on a fresh simulator. The iPhone
  runs every test, in four plans; the iPad, in two, the tests whose
  screen differs on the iPad (marked `// @ipad: <why>` above their class
  or method and listed by name in the iPad plans: the sidebar, the
  inspector, the menu bar's keys, the documents reader, the card rule's
  ways back and an audit of the sidebar layout). Five macOS runners at
  once is GitHub's limit for the account, so the sixth waits for one; docs/CI.md,
  "iOS", has how the plans are balanced;
- the UI tests launch the app through `Launch.app`
  (`WingtipUITests/Launch.swift`), which passes `-uitest-no-motion`: the
  app (`UITestMotion`, WingtipApp.swift) turns UIKit's animations off and
  drops SwiftUI's from every transaction, so a test waits on the screen's
  state, not a spring. A test about motion (a drag between the sheet's
  detents) asks `motion: true`. A pilot's launch never has the argument;
- the UI tests share a launch where their process's arguments are the
  same (`LaunchReuse`, `WingtipUITests/LaunchReuse.swift`, through
  `CardTests.launch` and the audit's launch): a launch cost 15 to 30 s on
  CI, about half of the card rule's time. Between tests the app is reset
  by a link (`wingtipmaps://uitest-reset`, taken only under `-uitest`;
  `UITestReset`, Wingtip/Navigation): its window built again over new
  screen models, as a fresh launch builds it; the test waits for the
  start mark (`uitest-start-<n>`, up while no card is open), then its
  `-screen` or `-card` is opened by a second link. A change of
  `-layout`, `-look`, the text size or motion launches again. LaunchTests,
  StoreShotsTests, PlateMapTests, ApproachActionsTests and RouteFitTests
  keep their own launches (the launch is LaunchTests' subject; the
  pictures are a fresh process's; the other three plan a route on the
  planner, RoutePlanning), and
  DocumentsIPadTests and the clearance form's test terminate the app at
  their end (the library on disk, a form's words);
- each shard boots its simulator first (`scripts/ci/ios_boot.sh`: the
  iPhone 18 Pro or the iPad mini (A20 Pro) on the selected Xcode's own
  iOS, the device xcodebuild's `-destination 'platform=iOS
  Simulator,name=…'` then picks) once it has fetched and untarred the
  products (`ios-products.tgz`: this run's build, or a green run's of the
  same inputs, reused by key, docs/CI.md, its iOS artifacts; a boot beside
  the download slowed the download and the unpacking from 5 to 15 s to 2
  to 6 minutes, run 46494668460), and launches the app once and puts it
  away (`ios_boot.sh warm`): left to the first test, that launch ran out
  of XCTest's 60 s (runs 46987551529 and 46965137204); it turns the
  simulator's application accessibility on first, so each app loads it as
  it starts rather than inside XCTest's 70 s "loading Accessibility" wait,
  which a busy first boot outlasted (run 47024045721 iPad-1);
- each UI test's app ends itself before the next launch (`exit` in the
  command file the app watches, WingtipUITests' `Launch.end`), never by
  XCTest's terminate, which xcodebuild carries out: while the new
  simulator's wallpaper prewarm ran (SpringBoard's
  `posterboardupdate.prewarm`, handed to dasd about 16 minutes after the
  boot on CI's runner, run 47102398589) it took past XCTest's 60 s
  ("Failed to terminate", runs 47087146493 iPad-1 and 46775583747 iPad-2),
  and waiting for that task before the tests cost 7 to 19 minutes a
  shard (run 47092831017);
- a test past 6 minutes fails by name (xcodebuild's per-test allowance,
  a spindump of what it waited on in the bundle) and the plan goes on;
  a red shard, or one cut off at its time, keeps its result bundle (`ios-<plan>`, 14 days)
  beside the run's tests as built (`ios-products.tgz`, a week), and
  `scripts/dev/repro-ios.sh <run> <Class/method> [--device iPhone-1|iPad-2]`
  runs that one test on the Mac's simulator of the same name, on the
  same Xcode as CI's job (it refuses another), in about a minute, without building (docs/CI.md, "Reproducing a red job");
- on `main`, with the App Store Connect key the owner sets (below), the
  app is archived and uploaded to TestFlight.

`WINGTIP_HOST` is the build's host (the repo variable `WINGTIP_URL`'s);
it is the gateway's address and the app's associated domain.

## Recorded answers for the UI tests

No UI test asks a server. The launch helpers (`CardTests.launch` and
each test's own) pass `-uitest-recorded <folder>`
(`WingtipUITests/RecordedServers.swift`), and the app, under that
argument alone, answers every request from
`apps/ios/WingtipKit/Recorded/index.json` (`RecordedAnswers`, a
URLProtocol in every session the servers' clients make and the shared
one), as the browser specs answer from `apps/web/e2e/recorded`. An entry
matches a request by its method, its path as the gateway serves it and
the query members that say what is asked (an ident, a route), never a
position, the map's box or a time, so the iPad finds the iPhone's
recording. A planner or gateway call with no recording is answered 599
and fails the test that launched, naming the call (a plate's picture or a
field's diagram is recorded like any answer); chart tiles and other sites
are answered 404, as with no signal, and fail nothing.
Each body is typed against its generated model (`API…`, `GW…`), which
`RecordedAnswersTests` decodes it with on Linux (`mise run ios:logic`). A test
that must reach the real server sets `RecordedServers.live = true`
before it launches (`StoreShotsTests`, the store's pictures), and
`TEST_RUNNER_RECORDED_OFF=1` in xcodebuild's environment turns them off
for a whole run, to tell a recording's part in a failure from the app's.
A pilot's app never sees the argument, so nothing is installed.

To record a flow, run its tests once against the live stack with
`TEST_RUNNER_RECORDED_FROM=http://127.0.0.1:8080` in xcodebuild's
environment: each miss is then asked of the stack and logged as
`recorded-miss: {json}`. `scripts/dev/record-ios.py <the test log>`
asks the stack for each logged call, signed out as the tests run, and
writes its body and entry; `record-ios.py --again` asks every recorded
call again after a server's answers change shape.

## What only the owner can do, for TestFlight

1. **Join the Apple Developer Program** ($99 a year) and note the Team
   ID (Membership details).
2. **Choose the bundle id**, e.g. `app.wingtipmaps.ios`; it cannot change
   once the app is in App Store Connect.
3. **Create the app in App Store Connect** (My Apps → +): the name, the
   bundle id (register it under Identifiers first, with the Associated
   Domains and Sign in with Apple capabilities), a SKU.
4. **Create an App Store Connect API key** (Users and Access →
   Integrations → App Store Connect API, role App Manager) and download
   its `.p8` once.
5. **In GitHub** (Settings → Secrets and variables → Actions):
   - variables `APPLE_TEAM_ID`, `IOS_BUNDLE_ID`, `APP_STORE_KEY_ID`,
     `APP_STORE_ISSUER_ID`, and `WINGTIP_URL`
     (`https://<the domain>/app/plan`);
   - the secret `APP_STORE_KEY_P8`, the `.p8` file's contents.
6. **On the server**, add `APPLE_TEAM_ID` and `APP_IOS_BUNDLE_ID` to the
   stack's AppSecret (`infra/server/env.example`) and run `deploy.sh`,
   so the site names the app for its links and accepts its Apple
   sign-in.
7. **TestFlight:** add yourself as an internal tester. The next push to
   `main` that changes the app (or Run workflow on Native iOS) uploads a
   build; it appears in TestFlight after Apple processes it. Once
   processed, fastlane's `pilot` (`scripts/ci/ios_testflight.sh`) gives
   it its What to Test and sends it to the external group **Pilots** with
   Beta App Review asked for (docs/store/beta.md, the pilot beta).
