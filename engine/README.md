# engine

Wingtip's Rust: the engine (`facade/`), over its crates (`crates/`), its
contract (`contract/`) and its three faces (`bindings/`).

The engine is the lowest of the project's four layers: under the planner
(FastAPI, which works out a flight and asks the engine every rule), Spring
Boot (accounts and saved records; it holds no aviation logic, and asks the planner for a
figure such as a pilot's currency) and the apps (web,
iOS, Android, which draw and ask the engine the rest). Every aviation
rule and figure belongs here once; the ones still written in Python,
Java, TypeScript, Swift or Kotlin are listed, in the order they move, in
issue #482.

- `facade/` (`wingtip-engine`): the figures that must come out the same
  wherever they are worked out -- route options' straight lines over the
  grid, whether an airspace volume holds a point, and the cycle pack's
  reader (its format is in `crates/airspace/src/pack.rs`). A facade over
  the domain crates in `crates/` (below): it holds `call.rs`, the one
  dispatcher, and uses each crate's modules at the paths they had when
  the engine was one crate (`wingtip_engine::gonogo`, `::pack` ...), so
  `bindings/py`, `bindings/ffi`, `bindings/wasm` and the tests name them
  as before. Plain Rust
  with no dependencies but its own crates (its build script's aside, below), so it builds as it is for the phones: aarch64-apple-ios
  (the native iOS app, from Swift) and aarch64-linux-android (the native
  Android app, from Kotlin), both through `bindings/ffi`.
  Keep it that way: no PyO3, no host-only crates, no network, and files
  read from bytes the caller maps.
- `bindings/py` (`wingtip_native`): the engine as wingtip imports it, through PyO3. It
  only carries arrays and mapped files across; every figure is the
  engine's. Beside `call(name, json)` it has `call_numbers(name, json,
  key, numbers)`, the same rule with one member's numbers handed over as
  a numpy buffer of f64s, read in place rather than written into the
  JSON: the terrain grids of route options and the way round high ground
  (`wingtip.terrain_detour.ask_with_terrain`), 100,000 to 200,000 heights
  a call, which as text cost tens of milliseconds to write and parse. The
  rule and its contract are the same either way. wingtip imports it at module level, so every image that copies
  services/planner/wingtip needs it: the planner, the pipeline stages and ML are each built
  FROM wingtip's base image (services/Dockerfile.base), which compiles it
  and installs it with wingtip's requirements once for all of them
  (services/planner/tests_wingtip/test_dockerfiles.py holds every such image to it). A new image
  that reads wingtip is built FROM it too.

## The engine's crates

`crates/<name>` (`wingtip-<name>`), each a layer that may use only the
ones under it, so the compiler keeps the direction (core cannot reach for
the Go / No-Go) and a build or a test can take one area alone
(`cargo test -p wingtip-weather`). The layers come from the modules'
own uses of each other when the engine was one crate; two that use each
other share a crate. Like the engine, none has a dependency outside the
workspace but the few named below ("Outside the workspace"). The table below is held to the crates' Cargo.toml files by
`scripts/ci/engine_layers.py` (mise-tasks/engine/lint, CI's and check.sh's):
a crate's wingtip-* dependencies must be its "Uses" exactly, "route
(without its options)" with route's default features off, and a binding
reaches the crates through the facade alone. A new dependency changes the
table, and its why below, in the same commit.

| Crate | Modules | Uses |
|---|---|---|
| `core` | geo, flat (nm east and north of a point, the small flat frame), wmm, grid, sums, time, ago (how long ago, in the words all three apps write it: `time_ago`), json, xml, sort, text (a whole number with its thousands grouped, "12,500", and JavaScript's Math.round, `js_round`, the one copy), units (the SI's foot, nautical mile and kelvin, one copy), ask (a rule's input read by its name, for every crate's `call`: `Ask`, and `num_in`, `opt_num_in` and `opt_str_in` for a member of a nested object, and `polygons`, GeoJSON's MultiPolygon coordinates read for airspace's TFRs and altitude's congested areas, the one copy of each), faa_case (the FAA's capitals in sentence case with its codes kept, the one copy: wording's `faa_words` and a TFR's purpose) | nothing |
| `flight` | flight (the wind triangle, 91.159's altitudes, 91.151's reserve, the atmosphere, the turnaround and cruise reference, an average ground speed and the miles along a route), performance (the airplane's cruise and climbs in the day's air), limits (the altitudes a flight may be planned at: 71.33, 91.119(c), 91.121, 91.159, 91.179; and 91.211's oxygen by the airplane, (a)'s heights unpressurised and (b)'s FL250 and FL350 pressurised, `oxygen_words`), filing (FAA Form 7233-4's items: item 16's EET and item 19's endurance at the cruise burn among them), sun (1.1's night, 61.57(b)'s night-passenger period and 91.209(a)'s position lights from sunset to sunrise), vfr (91.155's minimums, one copy), fuel grades (a gallon's standard weight of avgas and Jet A, FAA-H-8083-1B, `fuel_grades`), field (whether a field is open: NASR's ARPT_STATUS, O alone; decision 0043; and whether it is military or joint; field_site_type: the words for NASR's SITE_TYPE_CODE, "Heliport", "Seaplane base"; mark_rank: which field's map mark is kept first; bare_field and same_field: a field by its FAA or ICAO ident, "KOSH" is OSH, the one copy), field_search (the one search box's airports and their order, `airport_search`: the ident typed whole, then idents, then names and towns, a closed field never first; the planner's search_airports and the web's own index both ask it), jurisdiction (whose rules a point and a route are under, the United States' or another country's: 14 CFR 91.1 and 91.703, decision 0053; Natural Earth's 1:50m outlines in data/borders.bin (zigzag varint steps, 33 KB), Canada's provinces among them to name where a field or a leg is, written by scripts/build/borders.py), adiz (the Air Defense Identification Zones a route meets, 14 CFR 99.41-99.49, as part 99 draws them), land_airplane_site and water_surface (the fields and runways an airplane on wheels lands on: NASR's SITE_TYPE_CODE A, G and U; never a water runway), route_read (a route typed as item 15's words read back; route_procedures: the SIDs and STARs typed among them, the one test the web and the iPhone read a typed route by) | core |
| `weather` | metar, sky (a report's ceiling and its cover, for the station model), taf, winds, forecast (with run: the dry run against the forecast), validity, notam, notam_read (a NOTAM as a pilot reads it: its keyword as a heading, its words written out, its window; its card, and notam_affects: which part of the flight it affects, AIM 5-2-9 and 5-4-1) over contractions (the FAA's contractions, the one table, which the radio's D-ATIS reads by too), notam_rank (the NOTAMs that matter to a flight, best first), runway_closure (where a closed runway's Xs go on the card's sketch, AC 150/5340-1M 5.6 and 5.7, AIM 2-3-6, and the part a NOTAM closes), tfr, cycles, rvr (RVR against a minimum, 91.175(h)'s table; rvr_read: an RVR system's readings as its feed sends them, 6,000 ft its most, AIM 7-1-13), datis_kept (how long a D-ATIS is the airport's: two of AIM 4-1-13's hourly updates), near_report (whether a station's report is near enough to say a field's weather by it: a METAR's vicinity, FAA-H-8083-28B), ready (ready to fly: what the device holds against the cycles and the weather's age; kept: a kept answer's age), worse (a route's weather worse since the briefing) | core, flight |
| `procedures` | figures (debrief, diversion, endurance (91.151(a) and 91.167(a)(3)'s reserve kept back), holding, lost comms, words), paths (a procedure's legs as drawn: arcs, CIFP holds, procedure turns; the planner's path figures, a hold entry's turn and JO 7110.65's join from vectors to final), legs (how far a leg with no fix to end at is drawn, and the course reversal flown where the path turns back, AIM 5-4-9), occurrence (an accident report, the registry and an ADS-B track as one airplane: the Studio's crash drafts), track_start (whether a recorded ADS-B track starts at its takeoff from the nearest field, from AC 90-66C's departure) | core, flight |
| `radio` | clearance, callsign (our call sign and where it was said, AIM 4-2-3 c, 4-2-4), instruction (an instruction heard in flight read into its items), readback (AIM 4-4-7 b), atc (the ATC copilot's `atc_call` and `readback_check`), atis, datis (a digital ATIS as the tower's data link writes it), datis_remarks (its remarks as the card lists them, an item a sentence in the FAA's words, like runways folded), mayday (the distress call, AIM 6-3-2), guidance (an emergency's general good practice with no airplane picked) | core, flight, weather, procedures |
| `pilot` | pilot (a checklist, the logbook's CSV, endorsements, currency and 61.109, records: endorsements' days, 61.93(d), inspections and 91.171; paperwork: what falls due, each named and cited, for the gateway's list and reminders, an AD by 14 CFR 39.7), autolog (a logbook entry drawn from a flown track: 1.1, 61.1(b), 61.57), aircraft (with figures: an airplane's figures and where each comes from, and what a figure lacks; requirements: what its seats, engines and weight ask of its pilot, 61.31, 61.113(i), 135.99(b), 135.107), documents (a photographed page's figures checked before the pilot sees them), coach (a pilot's proficiency plan: what is due under 61.56 and 61.57, the weak areas their debriefs show, the sessions) | core, flight, procedures, route (without its options) |
| `brief` | gonogo, runway (with marks: a field's wind on the map; proximity: the runway proximity advisor, own ship against a field's runways and hot spots on the ground and below the pattern, AC 120-74B, AIM 2-3-5, AC 150/5300-13B's holding positions), alternates (91.169's IFR alternate), fields (the best fields to land at: a glide or a diversion), icing_forecast (the AWC's forecast icing on an IFR route), passengers (the passengers' SAFETY briefing, 91.107(a)), route_wind (the route's strongest headwind, the Brief's glance) | core, flight, procedures |
| `route` | route (a route file another app wrote read before it is used, route_file: a Garmin FlightPlan v1 .fpl or a GPX route, `route_file_read`; and its options: route options' grid and ways, fuel stops, the way round high ground, Class B detours and Avoid Class B), motion (with hot_spots: the airport diagram's hot spots placed on the ground by its graticule, along: where the airplane is on the route; fuel_left: the fuel the plan leaves in flight, from the last fuel stop, less each start and taxi, and the hop flown and its burn, which the strip's fuel takes off that hop's), approach, navlog | core, flight, weather, procedures |
| `airspace` | airspace, pack, rules, pack_query, view, spoken (with spoken_ask: the places a clearance names and its SID and STAR, `clearance_places`), ahead, drills (91.125's light signals and 91.155's minimums as cards and by name), surface_class and surface_hours (the class at a field's surface and a part-time one's hours, `surface_airspace`, `surface_hours`) | core, flight, procedures, radio |
| `wording` | wording (with script: the radio calls' words, proximity: the runway proximity advisor's words, `runway_proximity`, and cite: a rule's citation cut into the documents library's links, `citations`) | core, procedures, airspace, brief, route (without its options) |
| `altitude` | altitude (the floor, the band, the cruising altitudes, the selection and its words, the cautions on a pilot's own altitude, 91.119(b)'s congested areas; ground: the figures the planner's readers of the ground take, where a tile is the sea's, the obstacles drawn (77.9(a)), the side view's width, the finer terrain's reach), congested_reach (how far round a point the planner looks for 91.119(b)'s congested areas), hazard (the map's Terrain Hazards against the altitude flown, 91.119 and 91.177's clearances, `hazard_view`; the profile's obstacles, `profile_obstacles`), clouds' along_route (the profile's TAF cloud bases, `profile_clouds`) | core, flight, weather, procedures |
| `inflight` | watch, checks, message (`copilot_watch`: the in-flight copilot's ranked messages), flight (`copilot_flight`: the planned flight it starts from, the fuel at takeoff, the planned ground speed and whether a passenger is aboard), fields (its alternative: brief's best_fields in diversion mode, held to its weather and fuel checks) | core, flight, weather, procedures, brief |
| `receiver` | frame, message, report, uplink, dlac, fisb, nexrad, picture, held (the picture kept between a phone's reads), (a portable ADS-B receiver's GDL 90: own ship, its traffic, FIS-B's text and NEXRAD; AIM 4-5-7, 4-5-9), views | core, flight |
| `facade/` | call | all of them |

Why these lines:

- `core` is the ground: distances, magnetic variation, the grid, dates
  and the JSON and XML every rule reads and writes, used by all. It holds
  no aviation rule; its WGS-84 geodesics are asked by name
  (`distance_nm`, `bearing_deg`, `destination`), so no app keeps its own
  great-circle arithmetic.
- `flight` holds the flight's own rules (the wind triangle, 14 CFR
  91.159's cruising altitudes, 91.151's reserve, the atmosphere), and
  takes `core` for the JSON and the input reader its rules are asked
  through and the SI's kelvin its atmosphere is worked in. It is a
  crate of its own, not part of `brief`, because `procedures` (the
  diversion's triangle, the fuel strip's reserve) uses it and `brief`
  sits above `procedures`; `weather` reads it too, for the standard
  atmosphere's lapse rate a temperature aloft is carried past its levels
  with (winds.rs).
- `weather` reads the products the hosts fetch: the AWC's cache files
  into the shapes the weather store keeps (`forecast::awc`), what they
  say along a route (`forecast::route`), a field's hours for the airport
  card (`forecast::hours`) and the winds and temperatures aloft at an
  altitude (winds.rs). The basic VFR minimums its "VFR flight not
  recommended" reasons are held to are `flight`'s (vfr.rs), which
  `airspace`'s rules.rs uses too.
- `procedures` sits just above them because its `figures::words` (a number
  written as the web writes it) is shared by the Go / No-Go, runways,
  routes, the airspace rules and the wording.
- `route` takes `flight` and `weather` for route options
  (`route/options`): 91.159's cruising altitudes and 91.151's reserve,
  and a report's flight category, read onto the grid.
- `gonogo` and `runway` are one crate, `brief`: the Go / No-Go's runway
  check goes by the runway pick, and the runway rules read their input
  with the Go / No-Go's helpers, so each uses the other.
- `radio` takes `weather` for `datis`: a D-ATIS's weather is a METAR's
  groups, read by `metar`, the rest as `atis` reads a spoken one.
- `airspace` takes `radio` because `spoken` finds the places a clearance
  names (it stays in `airspace`, not `radio`, as it reads the phone's
  packs through `pack` and `pack_query`, which `radio` is under), and `figures` because `rules` writes its figures with
  `figures::words`; `wording` sits on top of it for `rules`' entry rules
  and call types by class, and on `brief` and `route` for the radio
  script's runway words and its 3:1 ten-mile altitude (`route` without
  its `options`).
- `altitude` takes `flight` for 91.159's lowest altitude and the limits,
  `weather` for the TAF's reach round a field (`forecast::field`), and
  `procedures` for `figures::words`, which its words where no altitude
  fits are written in; nothing above it uses it but the facade.
- `route` takes `flight` for the nav log: its legs fly the wind triangle
  and the airplane's performance, which sit in `flight` because the
  altitude selection needs the service ceiling on the day from them too.
- `receiver` reads bytes a receiver sent into what it says, and needs
  only `core` (its JSON and Base64) and `flight`'s one ident rule
  (`same_field`, a FIS-B location against the field asked): the METARs and TAFs it is sent are
  handed on as sent, for `weather` to read where a screen asks, so it
  sits beside `weather`, not on it.
- `call.rs` dispatches every rule, so it alone stays in the facade, over all;
  it answers none itself: each rule is its crate's function, named in its
  contract file.

### Outside the workspace

What the phones and the WebAssembly carry is plain Rust the engine holds
itself, with these exceptions, each weighed for its bytes and its build
(`scripts/ci/engine_layers.py` holds the crates to this list, its
`OUTSIDE`):

- `base64` (receiver's `calls`): the bytes a host hands `receiver_read`
  in JSON, RFC 4648's standard alphabet, the maintained Rust codec rather
  than one of our own. Its default `simd-unsafe` feature is off, so it is
  plain safe Rust; the web asks no receiver rule, so it is not in the
  WebAssembly. GDL 90's own frame check stays receiver's table
  (`frame::crc`): the specification's Crc16Compute adds each byte after
  the table, which no catalogued CRC (the `crc` crate's) does.
- `crc32fast` (airspace's `pack`): the cycle pack's checksum, zlib's
  CRC-32, the stock crate rather than a table of our own. No system
  library; the web's rules never verify a pack, so it is not in the
  WebAssembly.
- `geographiclib-rs` (core's `geo`, with `libm` under it): the geodesic
  on the WGS-84 ellipsoid, Karney's algorithm as GeographicLib and PROJ
  have it, a georust port, MIT, rather than a Vincenty of our own. Plain
  Rust; its default `accurate` feature (the polygon area's sums) is off.
  It is in the WebAssembly, since every app's distance is asked there.
- `similar` (airspace's `spoken`): how alike two sounds are, a word heard
  and a fix's letters, as a diff's ratio, mitsuhiko's diff crate rather
  than a port of Python's difflib of our own. Its features are off (no
  text or Unicode layer); the web asks no clearance's places, so it is
  not in the WebAssembly.

A build-dependency runs on the host when a crate is built and is in no
build of the engine, so it needs no entry: the facade's `build.rs` reads
the rules' contract files with `serde_json`. A dev-dependency is the
tests' alone.

Every crate the engine is built with ships in the App Store and Google
Play binaries and the web's WebAssembly, so its licence must be one
`about.toml` accepts (MIT, Apache-2.0, BSD, ISC, Zlib, Unicode-3.0,
Unlicense, MPL-2.0; never GPL, LGPL or AGPL). A new dependency, or a
`Cargo.lock` change, is followed by `scripts/build/licences.sh engine`,
which writes `licences/NOTICES.txt` (cargo-about) and Android's copy of
it; the guards fail where either is stale or a licence is not accepted,
and the three apps' open-source notices carry it
(docs/legal/credits.md, "Open-source licences").

Inside a crate, the modules under it are used at the root by the names
they had in the one crate (`use wingtip_core::json;` in its lib.rs), so
the code still reads `crate::json` and the move changed no rule. A new
module goes in the lowest crate whose modules it needs; one that would
need a crate above its own belongs higher, never in a cycle.

## The contract, and adding a rule

Each rule says what it is in one file beside its code:
`crates/<crate>/contract/<name>.json`, named for the rule; the facade
answers none itself. The file is the rule's entry in the contract -- its description, with the
AIM, 14 CFR or ACS source of each figure, and its `input` and `answer` as JSON Schema -- and two members
for the build: `"x-call"`, the Rust function that answers it (a path
from the facade, `fn(&str, &Value) -> Result<String, String>`, which gets
the name, so one function may answer several), and `"x-feature"` where a
cargo feature gates it (route options' `"route-options"`). A type several
rules share is a file of its own in a `contract/definitions/` folder: the
crate's, or `contract/definitions/` here where more than one crate's rules
use it.

Nothing lists the rules by hand. `facade/build.rs` reads the files'
`"x-call"`s into the table `call.rs` looks a name up in, and
`contract/gen` (`wingtip-contract-gen`) assembles the files into
`contract/engine.schema.json`, rules and types in order of name, with the
build-only members left out. That file is committed, as the apps and the
gateway's image read it, and generated: `cargo run -p
wingtip-contract-gen` in `engine/` writes it, and its test (in CI's
engine line) fails where the committed one is not what the files give.
Two branches that each add a rule add two files, and the contract's lines
each one changes are its own.

The apps' types come from the contract rather than from hand-written
copies: the web's `apps/web/src/lib/engine/contract.ts`
(json-schema-to-typescript, in `npm run types`), which types `callEngine`
by name, so a renamed field fails the web's typecheck rather than a screen
on a phone; the phones' typed calls and answer types
(`scripts/build/engine-contract-apps.sh`, into `apps/ios/WingtipKit/Sources/WingtipKit/Engine/Generated`
and `apps/android/.../engine/generated`).
`facade/tests/contract.rs` holds every name's function to answering it
and the shared fixtures' answers to the schema; `contract.test.ts` holds
the web's generated file to the schema.

A rule goes in this way, each step in the same pull request:

1. The Rust, in the lowest crate whose modules it needs (above), with its
   source cited in a comment: a function reading the input `Value` and
   writing JSON, or an arm in the module's existing `call(name, v)`.
2. Its file, `crates/<crate>/contract/<name>.json`: `"x-call"`, the
   description with its source, and its `input` and `answer`; and
   `"x-assistant": true` where a pilot's own AI may ask it through the
   MCP connector, then `scripts/build/engine-tools.sh` (decision 0065).
3. `cargo run -p wingtip-contract-gen` in `engine/`, then `npm run types`
   in `apps/web/` and `scripts/build/engine-contract-apps.sh`; commit what
   they write.
4. A test against the shared fixtures in `apps/web/src/lib/fixtures`, so the
   web, the phones and the planner are held to the same examples. Where
   the FAA's handbooks, knowledge-test supplement or AIM work an example
   of the rule, it goes in `fixtures/reference` too: the inputs, the
   expected figure, the tolerance the source's rounding implies and its
   page and figure, asked by name in `facade/tests/reference.rs`. A rule
   that states a figure or makes a decision and has no worked example
   gets its cases in `fixtures/rules` in the same shape: the figures and
   both sides of each boundary its source's text draws, each case citing
   it, asked by `facade/tests/rule_cases.rs` (whose head lists the
   plumbing rules left out).
5. Where the web asks it, `python3 scripts/build/web_rules.py` (the web's
   module is built with only the rules the web asks, below), then
   `scripts/build/build-engine-wasm.sh`, and the `.wasm` committed; the
   planner's image rebuilt for the Python side.

Then the callers switch to the name and the old copy is deleted.

## The engine's rules

- A portable ADS-B receiver's GDL 90 (`crates/receiver`): the phones hand
  over the bytes heard on UDP port 4000 once a second to the picture the
  engine holds for them between reads (`held`, bindings/ffi's
  `ReceiverSession`), which answers only the receiver, own ship, its
  traffic and a revision of the FIS-B texts and NEXRAD
  (`receiver_delta`), and draw its views of it -- the traffic merged with
  the internet's (`receiver_traffic`), a field's FIS-B METAR and TAF
  (`receiver_reports`), the NEXRAD as rectangles (`receiver_nexrad`),
  asked again only where a revision moved. A host with no handle hands the
  whole picture back each read (`receiver_read`), as the simulator's
  read-back does.
  The web has the rules but no listener: a browser opens no UDP socket.
- The engine also reads an ATC clearance heard into its items and a call
  to us by its call sign (`crates/radio`, the web's lib/clearance and
  lib/heardCall, held to their fixtures in `apps/web/src/lib/fixtures`), and
  finds the places it names in the phone's kept packs with no signal
  (`crates/airspace`, the matcher the planner asks as
  `clearance_places`): `wt_clearance_hear`.
- The four pilot pages' figures are the engine's too (`crates/procedures`): a
  flight debriefed against its flown track (ACS PA.VI.A), the diversion
  drill (PA.VI.C), a hold's entry and its legs in the wind (AIM 5-3-8)
  and lost communications' altitudes (14 CFR 91.185), with their words.
  app.figures only carries the dicts across; the phones get the
  planner's very answers from `call` (`debrief`, `diversion`,
  `holding`, `lost_comms`).
- The Brief's Go / No-Go is the engine's too (`crates/brief`): the seven
  findings and the line over them, the pilot's minimums, icing under IFR
  (and `gonogo_icing_unchecked` where the freezing level is not known),
  freezing rain and drizzle in a field's METAR or TAF on any flight
  (`crates/weather`'s `freezing_precip`, AIM 7-1-20), the risk assessment and the airplane's airworthiness, the runway check,
  the weight and balance and the pass times (the web's lib/verdict and
  the modules it is fed from), and the route's fuel and TFR figures the
  findings are put together from (`gonogo_route_figures`: the least fuel
  margin, the fuel required, the reserve, the TFRs in force and near), so
  neither shell works them out. They are put together as the Brief shows
  them -- the alternate's in the weather's, the fields row, no airplane's
  findings where none is picked, the line over them -- by `gonogo_brief`,
  and worded for the Brief as it opens (at most three lines a pilot acts
  on, each with what to do, why and its rule, the rest in one row) by
  `gonogo_glance_lines`, with the Adverse Conditions under them (at most
  three, a TFR crossed, the SIGMETs, CWAs, urgent PIREPs and G-AIRMETs
  met on the route, AIM 7-1-5(b)(1)) by `gonogo_adverse_rows`. Each is a name in `call.rs`
  (`gonogo_brief`, `gonogo_risk`, `gonogo_runway_checks` ...), asked by
  the web app (callEngine), the planner's app.gonogo (wingtip_native.call;
  its POST /api/go-no-go asks `gonogo_brief` once) and the phones (the
  generated `call`). Which Class B band of a route's
  profile holds an altitude is `class_b_at_altitude` (crates/airspace,
  14 CFR 91.131), the Profile card's "clearance needed".
- The 3D map's airspace is the engine's too (`crates/airspace`): how high
  a volume stands (`airspace_volume_span`) and, given the plan's
  altitudes, whether it holds any of them (its `holds`, for the volumes at
  the pilot's altitude to stand out), and a Class B, C or D shelf's
  altitudes as the sectional writes them, ceiling over floor in hundreds
  of feet MSL (`airspace_shelf_label`, the FAA's Chart User's Guide: "100"
  over "30", "T", "-30"), held to the web's fixtures
  `airspaceVolumeSpan.json` and `airspaceShelfLabel.json`.
- Where an airplane is usually based is the engine's too (`crates/flight`,
  `usual_base`): the field its heard flights most often start or end at,
  said only with at least 3 of their takeoffs and landings, 0.4 of them
  and no tie (the owner's figures), for the planner's airplane card and the
  Aircraft tab's "based at"; held to the web's fixture `usualBase.json`.
- Special VFR is the engine's too (`crates/flight`, `special_vfr`, 14 CFR
  91.157): only in an airport's Class B, C, D or E surface area below
  10,000 ft MSL, with a clearance, clear of clouds and 1 sm, at night only
  for a pilot current for instrument flight in an airplane equipped for
  IFR (in Alaska by the sun's 6 degrees), 1 sm ground visibility to take
  off or land, and never at the 33 airports of part 91 appendix D, section
  3 (`special_vfr_airports.rs`, by FAA or ICAO ident). Section 4's 12
  airports, where no student, sport or recreational pilot takes off or
  lands solo (91.131(b)(2)), are in the same file: a line of the Class B
  entry rules and the instructor's warning on an A.13 endorsement that
  names one (`endorsement_warnings`, a warning, never a refusal). A true
  direction turns magnetic by `magnetic_of` ("east is least",
  FAA-H-8083-25C ch. 16), the one copy every leg, track and heading uses.
  Class G's night
  pattern exception is `vfr_class_g_night_pattern` (91.155(b)(2)). The web
  says a surface area's special VFR on its airspace card; both are held to
  the web's fixture `specialVfr.json`. A loading's fuel is weighed at its
  handbook's figure, else its `fuel_grade`'s standard weight, avgas 6 or
  Jet A 6.8 lb a gallon (`fuel_weight.rs`, FAA-H-8083-25C chapter 10), held
  with the weight and balance to `weightBalance.json`, a made-up loading.
- The few figures the shells kept for themselves are the engine's too,
  held to the web's fixture `shellFigures.json`: how often the live SWIM
  feeds are asked again (`live_feed_refresh`, `crates/weather`: RVR each
  minute as it is updated, AIM 7-1-13; the rest the app's choice), the
  hours a search's "VFR at…" offers (`vfr_at_hours`, within a TAF's 24,
  FAA-H-8083-28B 27.4.1), and the first day an instructor's page lists
  (`instructor_records_since`, `crates/pilot`: 3 years back, 14 CFR
  61.189(c)), which the gateway asks through the planner (GET
  /api/pilot/instructor-records-since). The web's cruise altitude,
  "FL-045", is `words_flight_level`'s.
- Runways, the wind on them and the traffic pattern are the engine's too
  (`crates/brief`): a wind along and across a runway and the end it favours,
  the runway flown (the pilot's pick, else into the wind, AC 90-66C
  11.5), the pattern's side, entry, exit and altitude, a POH's
  short-field distances and how an end suits the airplane, and the
  pattern's legs on the map and as the planner flies them (the web's
  lib/wind, lib/pattern, lib/runwayFit, lib/takeoffLanding and
  lib/trafficPattern; wingtip.runway_wind and wingtip.pattern), each a name in
  `call.rs` (`wind_pick`, `runway_end_fit`, `traffic_pattern` ...), and
  with an instrument approach the runway landed on, its own straight in,
  another only by a circle the plate allows (`landing_runway`, AIM
  5-4-20). The
  Go / No-Go's runway check goes by the same. A crosswind is rounded to
  the knot for the page only: a limit (the POH's demonstrated crosswind,
  the pilot's own) is judged against the unrounded one, which a
  runway's wind carries as `crosswind_exact_kt`, and one past its limit
  that rounds within it is shown to the tenth. A landing's distance is
  held to the runway available on its end (`displaced_threshold_ft`,
  `lda_ft` on each of a runway's ends: the declared LDA, else the length
  past a displaced threshold, AIM 2-3-3), a takeoff's to the whole length.
- The nav log is the engine's too (`crates/route`'s navlog, over
  `crates/flight`'s performance; #482 phase 4): each leg's wind triangle,
  headings, ground speed, time and fuel with the airplane flown in the
  leg's own air, the climbs from the field and at each step up, the tops
  of climb and of descent at three to one (to the pattern, or to an
  approach's fix), the four altitude plans and the altitude wheel's
  figures, a route with stops' plans joined, the fuel plan (14 CFR
  91.151, 91.167) and the IFR alternate's leg, and a pilot's hold flown
  on its leg (AIM 5-3-8). A figure the airplane's profile lacks is never
  filled with another's (the owner, 2026-11-09): no cruise power, no
  power model (`power_pct` null, the TAS and burn as given); no climb
  fuel flow, the climb's gallons not counted (`climb_fuel_unknown` on the
  leg) and no economical plan; and route options with no service ceiling,
  usable fuel or start and taxi fuel close no ground on a ceiling and say
  in `unchecked` what was not worked out. The planner looks up the air -- the winds and
  temperatures aloft at each leg's midpoint, at every altitude the plans
  may fly (`navlog_candidates`), and the variation -- and asks
  `navlog_plans`, `navlog_legs`, `navlog_with_descents` ... by name;
  `engine/facade/tests/navlog.rs` holds them to the planner's tests from
  before the move and to its recorded routes
  (`services/planner/tests_wingtip/golden`).
- Instrument approaches are the engine's too (`crates/route`): a flown
  approach debriefed against its procedure -- the final it flew, full
  scale off the course (AIM 1-1-9, 1-1-17), each fix's altitude (AIM
  5-4-5), the glidepath, the lowest against the pilot's minimums (14 CFR
  91.175(c), (e)), the missed approach or the landing -- and the lesson:
  the briefing, the coached dry run's steps with the descent rate on the
  path (the TPP's table), the side view and the quiz (the web's
  lib/approachDebrief and lib/approachLesson), held to the web's fixture
  `approachKbur.json`, so the iPhone can teach and debrief one offline
  (`approach_find`, `approach_coaching`, `approach_quiz` ... in
  `call.rs`).
- The pilot's own records and text are the engine's too (`crates/pilot`): a
  checklist typed as text, the logbook to and from a CSV file
  (ForeFlight's export among them, papaparse's reading ported step for
  step), a handbook page's figures read off its photo, and endorsements
  (in force, an instructor's lapsed date under 14 CFR 61.197, the words
  signed, a knowledge test's ACS codes, and whether the instructor signing
  is a flight instructor the FAA's releasable airmen file bears out,
  `instructor_verification`), held to the web's fixtures
  `checklist.json`, `logbookCsv.json` and `instructorVerification.json`.
- The map's overlays with no network are the engine's too (`crates/airspace`):
  the Class B, C and D, the landing fields and the VORs inside the map's
  box from the phone's kept packs, in the shapes the planner's in-view
  endpoints answered (the airports' still does; the web's map draws the
  airspace and navaids from the overlay tiles) (`wt_airspace_in_view`, `wt_airports_in_view`,
  `wt_navaids_in_view`), with what a pack cannot hold -- a live METAR's
  flight category, a navaid's remarks -- answered null or empty. Each
  field carries the overlay tiles' mark, `mark_order` and `mark_size`
  (`field_mark_rank`, its longest hard runway the pack's HARD_FT
  column), so a phone ranks its marks offline as the tiles rank them.
  Which packs to read for what is ahead is the engine's as well
  (`regions_ahead`): the airplane's own region, then those its track and
  its route cross within a look-ahead distance, in the order reached.
- The altitude a flight is planned at is the engine's too (`crates/altitude`,
  #482 phase 3): each leg's floor -- the terrain and DOF obstacles with
  14 CFR 91.119's clearances (`vfr_floors`, asked once a leg with the
  ground and obstacles under that leg as flown, wingtip.terrain), or 91.177(a)'s minimum IFR
  altitude over Part 95's mountainous areas (`ifr_floors`, the areas drawn
  in `mountainous.rs`), or an airway's MEA; a leg flown by a departure, an
  arrival or an approach keeps the highest of its own floor and the floors
  under the procedure's path (`floor_along_path`, the aviation audit's
  AV-2) -- the band under 91.155's distance from the forecast clouds and
  the service ceiling, none in prohibited airspace (73.83); no airspace
  class bounds it (Class B is planned through with the clearance it takes,
  91.131(a)(1), the owner's 2026-11-17 word, and the Routes offer the way
  round it, `route_options`' `class_b`; Class C and D take two-way radio
  communication, 91.130(c)(1) and 91.129(c)(1)); the cruising altitudes by
  course (91.159, 91.179(b)), the recommendation and the icing
  (`select_cruise_altitude`), the altitude wheel's rows, and the altitude
  flown anyway where none is legal with why (`altitude_anyway`,
  `no_altitude`). The planner reads the ground, the obstacles, the towns,
  the airspace and the weather and passes them in; held to the shared
  fixture `altitude.json`.
- Night, the planning cautions and the IFR alternate are the engine's too
  (#482 phase 1, claude/engine-phase1c): night and civil twilight by
  NOAA's solar calculation (`crates/flight`'s sun: `night_on_the_way`, 14 CFR 1.1 and 91.151), which the nav log's fuel
  plan and route options read; what a pilot's own altitude breaks
  (`crates/altitude`'s cautions: 91.119, 91.131, 91.155, 91.159, 71.33,
  91.211's oxygen, 91.177 and 91.179 under IFR, 73.83) and whether a
  point is over a congested area under 91.119(b) (`congested_points`);
  whether an IFR flight needs an alternate and whether a field will do
  (`crates/brief`'s alternates, 91.169); the nav log's checkpoints from
  the chart model's scores (`checkpoints_select`); what is ahead of own
  ship with the DOF's obstacles (`crates/airspace`'s ahead,
  `alerts_ahead`); the service ceiling in the day's temperatures
  (`service_ceiling_on_the_day`); and on the web the field's TAF
  (`field_taf`), the radio calls' words (`crates/wording`'s script,
  `radio_script`) and a student's solo endorsement's standing
  (`solo_standing`, 61.87(n)). Held to the shared fixtures
  `planning.json`, `cautions.json`, `ahead.json`, `congested.json` and
  `webRules.json`.
- The map's airport weather marks are the engine's too (`crates/brief`'s
  runway::marks, the owner's pick of 2026-11-10): `least_crosswind` (of a
  field's runways, each on the end the wind favours, the least
  crosswind, steady or gust, unrounded so the arrow is judged on the
  crosswind itself, AV-10; a variable wind all crosswind, AIM 7-1-28),
  `wind_arrow` (whether the wind earns its arrow, 10 kt or more or
  gusting, and whether it is red: past the picked airplane's maximum
  demonstrated crosswind, the POH's, never with no airplane or no
  figure) and `wind_barb` (the station model's flags, barbs and
  half-barbs, FAA-H-8083-28B 25.2.3.4.5; calm under 3 kt, the NWS's
  table), held to the shared fixture
  `airportWeatherMarks.json`.
- What the weather does to a flight after the planning is the engine's
  too (`crates/weather`): `weather_worse` (a field's category worse than
  at the briefing, and worse than VFR, a SIGMET or AIRMET newly on the
  route, a TAF worse at the ETA; AIM 7-1-6, 7-1-7; a caution, never a
  limit), `forecast_run` (the dry run against the forecast: each point's
  TAF and GLMP ceiling and visibility, the GFS winds at its altitude, the
  advisories and the SPC outlook), `ready_to_fly` (what the device holds
  before it loses the signal: the charts and cycle packs in force, a
  briefing under an hour old, each field's METAR and TAF, the NOTAMs;
  14 CFR 91.103) and `kept_age` (a kept answer's age, "Fetched 42 min
  ago", against the freshness ready_to_fly holds it to).
- The airplane's own figures are the engine's too: `airplane_figures`
  (`crates/pilot`: each figure with where it comes from, the pilot's own,
  the photographed handbook's or the type's stock profile's, null where
  none has it, never another airplane's), `airplane_needs` (the inputs a
  figure needs that the profile lacks, so the app asks for them where the
  figure is) and `endurance` (`crates/procedures`: usable fuel over the
  cruise burn, and what is left once 91.151(a)'s or 91.167(a)(3)'s
  reserve is kept back, a warning below it, never a refusal). Each
  figure's range is stated once, `airplane_figure_ranges` (`crates/pilot`'s
  aircraft form, sanity bounds, no regulation): `aircraft_problems` checks
  the "Your Airplane" form and the gateway's save against it, and the
  planner builds its query parameters' bounds from it (app.plan_query),
  so an airplane the form takes is one every plan takes.
- Whether a field is the armed services' own is the engine's too:
  `field_military` (`crates/flight`'s field, NASR APT_BASE's
  OWNERSHIP_TYPE_CODE and FACILITY_USE_CODE: "military", "joint" or
  null), asked by the planner (wingtip.field_status), the cycle pack's
  overlays (services/jobs) and the engine's own map pins.
- Which airport mark the map keeps where marks would overlap is the
  engine's too: `field_mark_rank` (`crates/flight`'s field, from NASR
  APT_BASE's site type, use and tower, the longest hard runway, and the
  class of airspace the FAA's Class_Airspace file names the field the
  primary of): its `tier` (towered, public with 3,000 ft of hard runway,
  other public, private, heliports), the zoom its mark is first drawn at,
  its `order`, a Class B's field, then a Class C's, then each tier,
  the longer hard runway first in each, and its `size`, the step the mark
  is drawn at (largest for a Class B's field, larger for a Class C's). The overlays job asks it for
  every field and the tiles carry `order` as `rank`, the key every app's
  map sorts its marks by, and `size`; the planner's /api/airports/in-view,
  which the iPhone draws its marks from, carries the same as `mark_order`
  and `mark_size` (wingtip.field_marks). Which runway is hard is
  `runway_hard_surface` (NASR APT_RWY's SURFACE_TYPE_CODE, the Chart
  User's Guide's hard-surfaced runways), one copy for both. The web never
  asks either, so its WebAssembly has none of it.
- `emergency_guidance` (`crates/radio`): with no airplane picked, an
  emergency's general good practice only, each item with its source
  (FAA-H-8083-3C ch. 18; AIM 6-1-1, 6-1-2, 6-2-1, 6-2-2, 6-3-1, 6-3-2;
  14 CFR 91.3(b)),
  never a type's checklist.
- Route options (`crates/route`'s options) are a cargo feature, `options`
  (the facade's `route-options`), on for the planner and the phones and
  off in the web's WebAssembly, which never asks them: they were 150 KB of
  the module. A way's `crosses` names, besides what closes a cell, each
  restricted area, MOA, warning and alert area it is flown through (never
  closed: warn, never limit; AIM 3-4), and each way's `warning` is its
  card's one warning in the engine's words, the worst first ("Crosses a
  restricted area" before "Crosses a MOA").
  Across the antimeridian (Adak to Shemya) everything a route's options
  read is moved within 180 degrees of the departure's longitude before
  the grid is framed (`options/wrap.rs`), so the frame's boxes may pass
  -180 or 180 (the planner reads them as two boxes) and every longitude
  handed back is between -180 and 180.
- The web's WebAssembly is built with only the rules the web asks
  (`facade/build.rs`, wherever the facade is built for wasm32, which only
  `bindings/wasm` is; the planner's wheel and the phones build every rule,
  and a cargo feature would have leaked into `cargo test --workspace`). The list is
  `facade/web-rules.txt`, which `scripts/build/web_rules.py` writes from
  every `callEngine("<rule>"` in `apps/web/src`, with
  `apps/web/src/lib/engine/webRules.ts` beside it: `callEngine` takes only
  those names, so a rule the web starts to ask is a type error until the
  script is run again and the module rebuilt, and asked past the types it
  throws, naming the rule. The guards' "Web engine rules" runs the script
  with `--check`, and `engine.test.ts` asks every listed rule of the
  module. The 143 rules left out were 194 KB (2026-11-10); the module's
  size is held to a budget (`mise-tasks/engine/generated`).
- In that module each rule is its own small call: the table `build.rs`
  writes for wasm32 holds a closure per rule that asks the crate's function
  with the rule's name as a constant. A function answering more than one
  rule carries `#[cfg_attr(target_arch = "wasm32", inline(always))]`, so it
  is inlined into each closure and the constant folds its `match name` to
  the one arm; the arms of rules the web never asks are then reached from
  nothing and left out. It took the module from 1,293,813 bytes (563,754
  gzipped) to 1,099,029 (492,654) on 2026-11-14. A new function answering
  several rules takes the same line; without it the module still works,
  only carrying every arm. The planner's wheel and the phones are built as
  before, the table naming the function itself.
- The planner's own copies are going (#482 phase 0): the airspace column
  (its bands split at 1,500 ft above the surface, where 71.71(a)(2)'s
  14,500 ft Class E stops, and 91.215(b)'s general arms asked before a
  Class D's own radio) and the Mode C veil (`airspace_column`,
  `mode_c_veil`), an FNS message's
  NOTAMs (`notams_fns`), a report's ceiling and category (`ceiling_ft`,
  `flight_category`, `vfr_basic_minimums`), a hazard's window
  (`gonogo_hazard_window`), the reserve, the atmosphere and the descent
  (`reserve_min`, `isa_temp_c` ...) and a figure in
  the web's words (`words_*`) are asked by name from wingtip and
  app.gonogo, held to the planner's answers from before the move in
  `apps/web/src/lib/fixtures/plannerRules.json`.
- `bindings/ffi` (`wingtip-ffi`): the engine for the phones through
  Mozilla's UniFFI (proc-macro mode, `#[uniffi::export]` in
  `bindings/ffi/src/lib.rs`): `call`, every rule by name with JSON in and
  out, and the readers of the phone's cycle packs (the airspace over a
  point, what is ahead, the map's view, a clearance heard), which take
  the packs by their files' paths and map each for the call. The Swift
  and the Kotlin round it are written by uniffi-bindgen
  (`bindings/ffi/bindgen`, at the `uniffi` crate's own version) from the
  built library each time it is built, and never committed or edited
  (`bindings/ffi/uniffi.toml` names their modules).
  Every exported function runs its rule under `catch_unwind`
  (`guarded`), so a panic in the engine comes back as the call's
  refusal (`EngineError::Refused`, Swift's `Engine.Refused`, Kotlin's
  `EngineException`) and the app goes on; UniFFI catches a panic too, but
  hands it to the generated Swift of a function that cannot fail as a
  `try!`, a crash. It needs the release profile's `panic = "unwind"`
  (`Cargo.toml`, said aloud there); only the WebAssembly's own profile
  aborts. A cycle pack's header is read with its count of sections held
  to what the file can hold before anything is allocated (`pack.rs`), as
  an allocation too large aborts rather than panics. What the map's view
  and a clearance's places read of a pack's tables (the `airports`,
  `navaids` and `fixes` JSON, `airspace.attr`) is read once a pack and kept
  between calls (`crates/airspace/src/pack_kept.rs`), by the pack's CRC-32,
  build time and length, at most 32 readings: a pure function of the
  bytes, so a pan reads only the rows in its box. The one other state is
  a receiver's picture, held in a `ReceiverSession` the app owns (a UniFFI
  object: the Swift or Kotlin class is the handle, and the picture goes
  with it), behind a lock a panic's poison empties.
  The phones' builds write the engine's hash (the engine store's,
  `scripts/build/shared-cache.sh`) beside what they build, `engine.hash`:
  `scripts/dev/xcodebuild.sh` refuses to build against an XCFramework
  from another engine, and `scripts/dev/go-live.sh` builds the live
  tree's again, since an app linked against an older engine builds and
  only says "the engine has no rule called …" on a screen.
  `bindings/ffi/build-xcframework.sh` builds a static library for the
  iPhone and the simulator into
  `apps/ios/WingtipKit/Engine/apple/WingtipEngineFFI.xcframework` with
  the C header and module map, beside the generated
  `Generated/WingtipEngine.swift`, which project.yml builds as the `WingtipEngine`
  module the app imports (ci.yml, on GitHub's macOS runner);
  `bindings/ffi/build-android.sh` a shared library for each ABI and the
  Kotlin into `apps/android/app/engine/`, loaded through JNA.

- `bindings/wasm` (`wingtip-wasm`): the engine for the web app, as WebAssembly
  with no wasm-bindgen. Every host asks a rule the same way, by name with
  JSON in and JSON out (`facade/src/call.rs`, which looks each name up in
  the table its contract files give): the browser through `wt_call` in the module
  (`apps/web/src/lib/engine/engine.ts`, `callEngine`), the planner through
  `wingtip_native.call`, the phones through the generated `call`. A rule
  moved into the engine needs only a name there. The module's ABI is in
  `bindings/wasm/src/lib.rs`. `scripts/build/build-engine-wasm.sh` builds it in Docker
  (the Rust image pinned by digest, so the bytes are the same anywhere)
  into `apps/web/src/lib/engine/wingtip-engine.wasm`, which is committed, as
  the web build has no Rust; CI's `test` job builds it again and fails
  where it differs. Rebuild and commit it with any change under
  `facade/`, `crates/` or `bindings/wasm`.

The tests share their fixtures with the Python's (`services/planner/tests_wingtip/fixtures/native`):

    cargo test --manifest-path engine/Cargo.toml -p wingtip-engine   # the facade's tests
    cargo test --manifest-path engine/Cargo.toml -p wingtip-brief    # one crate's
    pytest services/planner/tests_wingtip/test_native.py   # with the wheel installed

The cycle pack itself is written by `wingtip.cycle_pack`, by the planner after its
warm-up once a cycle, to `data/raw/packs/wingtip-<cycle>.pack` (not
committed); the phones' packs of it, one a 4-degree region with the rings
simplified (`wingtip.cycle_pack.write_phone`), to `data/raw/packs/phone/<cycle>/`,
served at `/api/cycle-packs` and `/api/cycle-pack/<cycle>/<region>.pack`.
The airports table carries `wingtip.pack_airports`' SIZE and HARD_FT
columns after NASR's, read by name, so an older pack still reads. A change
to what the tables hold bumps `cycle_pack.TABLES` (2 since HARD_FT,
2026-11-14), in the pack's meta and the phones' index: the planner builds
both again, and a phone, seeing a region's new crc32, fetches it again.
`services/planner/tests_wingtip/test_phone_pack.py` holds the engine's answer from them to the
planner's own code; the iOS app's `CyclePackTests` read the Chicago ones
in `services/planner/tests_wingtip/fixtures/native/phone`.
