//! A field's weather as the app says it (wingtip_engine::forecast), held
//! to the cases the web's lib/map/flightCategory and lib/hourly tests and
//! the planner's services/planner/tests_wingtip/test_glmp.py hold their copies to.

use serde_json::{json, Value};
use wingtip_engine::call::call;
use wingtip_engine::forecast::{self, Figures, Group};

fn ask(name: &str, input: Value) -> Value {
    serde_json::from_str(&call(name, &input.to_string()).unwrap()).unwrap()
}

fn category(ceiling: Value, visibility: Value) -> Value {
    ask("flight_category", json!({"ceiling_ft": ceiling, "visibility_sm": visibility}))
}

// --- The flight category ----------------------------------------------------

// Each visibility bound of AIM 7-1-7's categories with no ceiling, from either side.
#[test]
fn the_visibilitys_bounds_with_no_ceiling() {
    let said: Vec<Value> = [0.75, 1.0, 2.75, 3.0, 5.0, 6.0].iter().map(|&v| category(Value::Null, json!(v))).collect();
    assert_eq!(said, ["LIFR", "IFR", "IFR", "MVFR", "MVFR", "VFR"]);
}

#[test]
fn the_worse_of_the_two_and_nothing_known_none() {
    assert_eq!(category(json!(5000), json!(2)), "IFR");
    assert_eq!(category(json!(800), json!(10)), "IFR");
    assert_eq!(category(Value::Null, Value::Null), Value::Null);
    assert_eq!(ask("flight_category", json!({})), Value::Null);
}

#[test]
fn the_largest_number_is_no_limit() {
    // The web sends an unlimited figure (Infinity, which JSON has not) as
    // the largest number.
    assert_eq!(category(json!(f64::MAX), json!(f64::MAX)), "VFR");
    assert_eq!(category(json!(800), json!(f64::MAX)), "IFR");
}

#[test]
fn a_figure_not_a_number_is_refused() {
    assert!(call("flight_category", r#"{"ceiling_ft": "low"}"#).is_err());
}

// --- An hour of a TAF -------------------------------------------------------

fn figs(category: Option<&str>, gust_kt: Option<f64>, thunder: bool) -> Figures {
    Figures { category: category.map(str::to_owned), gust_kt, thunder }
}

#[test]
fn a_becmg_under_way_is_the_worse_of_before_and_after() {
    // BECMG 2922/2924 OVC012 from BKN040: at 23Z still VFR before, MVFR after.
    let after = figs(Some("MVFR"), None, false);
    let before = figs(Some("VFR"), None, false);
    assert!(!forecast::hour(&after, true, Some(&before), &[]).before_worse);
    // Getting better (BECMG to P6SM SCT030 from MVFR): MVFR until it is done.
    let better = figs(Some("VFR"), None, false);
    let worse = figs(Some("MVFR"), None, false);
    assert!(forecast::hour(&better, true, Some(&worse), &[]).before_worse);
    // Done, it is the new weather.
    assert!(!forecast::hour(&better, false, Some(&worse), &[]).before_worse);
}

#[test]
fn a_tempo_is_the_weather_at_times_where_worse() {
    let prevailing = figs(Some("VFR"), None, false);
    let tempo = Group { figures: figs(Some("IFR"), Some(30.0), true), chance: false };
    let h = forecast::hour(&prevailing, false, None, &[tempo]);
    assert_eq!(h.at_times.as_deref(), Some("IFR"));
    assert_eq!(h.at_times_gust_kt, Some(30.0));
    assert!(h.at_times_thunder);
    assert!(!h.at_times_chance);
    // No better than the prevailing: nothing at times.
    let same = Group { figures: figs(Some("VFR"), None, false), chance: false };
    assert_eq!(forecast::hour(&prevailing, false, None, &[same]).at_times, None);
}

#[test]
fn a_prob_is_a_chance_until_a_tempo_says_the_same() {
    let prevailing = figs(Some("VFR"), None, false);
    let prob = Group { figures: figs(Some("MVFR"), None, false), chance: true };
    let h = forecast::hour(&prevailing, false, None, std::slice::from_ref(&prob));
    assert_eq!((h.at_times.as_deref(), h.at_times_chance), (Some("MVFR"), true));
    let tempo = Group { figures: figs(Some("MVFR"), None, false), chance: false };
    let h = forecast::hour(&prevailing, false, None, &[prob.clone(), tempo]);
    assert_eq!((h.at_times.as_deref(), h.at_times_chance), (Some("MVFR"), false));
    // A worse PROB after a TEMPO: the worse, as a chance.
    let tempo = Group { figures: figs(Some("MVFR"), None, false), chance: false };
    let worse = Group { figures: figs(Some("IFR"), None, false), chance: true };
    let h = forecast::hour(&prevailing, false, None, &[tempo, worse]);
    assert_eq!((h.at_times.as_deref(), h.at_times_chance), (Some("IFR"), true));
}

#[test]
fn gusts_and_thunder_at_times_only_beyond_the_prevailing() {
    let prevailing = figs(Some("MVFR"), Some(25.0), true);
    let tempo = Group { figures: figs(Some("MVFR"), Some(20.0), true), chance: false };
    let h = forecast::hour(&prevailing, false, None, &[tempo]);
    assert_eq!(h.at_times_gust_kt, None);
    assert!(!h.at_times_thunder);
    // A BECMG's weather before, thunder in it, is what the TEMPO is held to.
    let after = figs(Some("VFR"), None, false);
    let before = figs(Some("IFR"), None, true);
    let tempo = Group { figures: figs(None, None, true), chance: false };
    let h = forecast::hour(&after, true, Some(&before), &[tempo]);
    assert!(h.before_worse);
    assert!(!h.at_times_thunder);
}

#[test]
fn the_hours_through_the_call() {
    // A PROB30 group's IFR with a 28 kt gust: a chance of it at times, the
    // TAF read by the engine itself (the web's metar-taf-parser no more).
    let now = 1_793_624_400_000.0; // 2026-11-02T13:00Z
    let answer = ask(
        "field_hours",
        json!({"taf": "TAF KDLH 021120Z 0212/0312 27012KT P6SM BKN040 PROB30 0214/0216 2SM BR OVC008 27028G28KT", "now": now, "count": 2}),
    );
    let hours = answer.as_array().unwrap();
    assert_eq!(hours.len(), 3);
    assert_eq!(hours[0]["now"], json!(true));
    assert_eq!(hours[1]["at_times"], json!("IFR"));
    assert_eq!(hours[1]["at_times_chance"], json!(true));
    assert_eq!(hours[1]["at_times_gust_kt"], json!(28.0));
    assert!(call("field_hours", "{}").is_err());
}

// --- A report's ceiling and visibility from a host's reader -----------------

#[test]
fn nothing_sent_is_no_ceiling_and_no_visibility() {
    // The layers' and the metres' cases are apps/web/src/lib/fixtures/rules/weather.json's (rule_cases.rs).
    assert_eq!(ask("ceiling_visibility", json!({})), json!({"ceiling_ft": null, "visibility_sm": null}));
}

#[test]
fn a_visibility_in_metres_is_read_in_statute_miles() {
    let vis =
        |value: f64, unit: &str| ask("ceiling_visibility", json!({"visibility": {"value": value, "unit": unit}}))["visibility_sm"].clone();
    // 9999 is 10 km or more, the AWC's 6+ (WMO No. 306), as CAVOK is; the
    // other metric steps are rules/weather.json's (FMH-1 Table 6-1).
    assert_eq!(vis(9999.0, "m"), json!(6.0));
    assert_eq!(ask("ceiling_visibility", json!({"cavok": true, "visibility": {"value": 800, "unit": "m"}}))["visibility_sm"], json!(6.0));
    assert!(call("ceiling_visibility", r#"{"visibility": {"value": 3, "unit": "km"}}"#).is_err());
}

#[test]
fn a_ceiling_sent_with_no_height_is_not_known_and_says_only_what_the_visibility_settles() {
    // 14 CFR 1.1: an overcast is a ceiling whatever its height; OVC/// at
    // 10 SM is not VFR, it is not known.
    let unknown = |v: Value| ask("flight_category", json!({"ceiling_ft": null, "ceiling_unknown": true, "visibility_sm": v}));
    assert_eq!(unknown(json!(10)), Value::Null);
    assert_eq!(unknown(json!(2)), Value::Null);
    assert_eq!(unknown(json!(0.5)), json!("LIFR"));
    assert_eq!(unknown(Value::Null), Value::Null);
    // Not said, as before: no ceiling at 10 SM is VFR.
    assert_eq!(ask("flight_category", json!({"ceiling_ft": null, "ceiling_unknown": false, "visibility_sm": 10})), json!("VFR"));
}
