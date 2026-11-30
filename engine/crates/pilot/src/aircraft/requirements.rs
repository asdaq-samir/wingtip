//! What an airplane's own figures mean for flying it: the ratings, the
//! medical and the operating rules its seats, engines and weight bring in,
//! a few plain words each with its 14 CFR section, for the airplane card's
//! fact strip (the owner, 2026-11-28). Each line is said only where the
//! registry's figures decide it; where they cannot, the line says what it
//! turns on, or nothing. Nothing is assumed of an airplane the figures do
//! not describe. Its words are the FAA's as the planner sends them
//! (wingtip.registry_codes).

use crate::json::Value;

type R<T> = Result<T, String>;

/// 14 CFR 61.113(i)(1): "is authorized to carry not more than 7 occupants".
const BASICMED_OCCUPANTS: f64 = 7.0;
/// 14 CFR 135.99(b): no operation "without a second in command if that
/// aircraft has a passenger seating configuration, excluding any pilot
/// seat, of ten seats or more".
const SIC_PASSENGER_SEATS: f64 = 10.0;
/// 14 CFR 135.107: a flight attendant where the passenger seating
/// configuration, excluding any pilot seat, is "more than 19"; 121.391(a)(1)
/// and (2) ask at least one from 20 to 50 passengers whatever the payload.
const ATTENDANT_PASSENGER_SEATS: f64 = 20.0;
/// 14 CFR 61.31(f)(1): "a high-performance airplane (an airplane with an
/// engine of more than 200 horsepower)".
const HIGH_PERFORMANCE_HP: f64 = 200.0;

/// A fact's lines as a JSON list, joined into `out`: each its few words,
/// its section and, where the words hold a weight (`{lb}`), that weight in
/// pounds, 12,500 (below), which each app writes its own way. The words
/// hold no quote or backslash, so they go in as they are.
struct Lines<'a> {
    out: &'a mut String,
    any: bool,
}

impl Lines<'_> {
    fn put(&mut self, text: &str, cite: &str, lb: bool) {
        self.out.push_str(if self.any { ",{\"text\":\"" } else { "{\"text\":\"" });
        self.any = true;
        self.out.push_str(text);
        self.out.push_str("\",\"cite\":\"");
        self.out.push_str(cite);
        self.out.push_str(if lb { "\",\"lb\":12500}" } else { "\",\"lb\":null}" });
    }
}

/// The seats' lines. ACFTREF's NO-SEATS is every seat, the pilots' among
/// them, so the passenger seats are one or two fewer: a Part 135 line is
/// said only where both counts give the same answer, nothing where they
/// differ, rather than a guess either way.
fn seats_lines(l: &mut Lines, seats: f64) {
    // 14 CFR 61.113(i)(1), with 61.23(c)(3) the pilot's side of BasicMed: a
    // seat per occupant, so more seats than seven is more than it allows.
    let basicmed = if seats <= BASICMED_OCCUPANTS { "BasicMed allows its seats" } else { "Too many seats for BasicMed" };
    l.put(basicmed, "§61.113(i)", false);
    // 14 CFR 135.99(b): nine passenger seats or fewer even with one pilot
    // seat, ten or more even with two.
    if seats - 1.0 < SIC_PASSENGER_SEATS {
        l.put("Part 135: one pilot by its seats", "§135.99(b)", false);
    } else if seats - 2.0 >= SIC_PASSENGER_SEATS {
        l.put("Part 135: a second pilot", "§135.99(b)", false);
    }
    // 14 CFR 135.107 and 121.391(a): twenty passenger seats or more even
    // with two pilot seats.
    if seats - 2.0 >= ATTENDANT_PASSENGER_SEATS {
        l.put("A flight attendant for passengers", "§135.107, §121.391", false);
    }
}

/// The engine type's one word for the strip, beside the count ("2 Jet"):
/// TYPE-ENG's codes 1, 7 and 8 are pistons, 4 and 5 jets;
/// the rest it has no plain word for go without one, the count alone.
/// "Jet" is 61.31(a)(2)'s "turbojet-powered", which the FAA reads to take
/// in the turbofan.
/// The tip keeps the FAA's own term.
/// Written as its JSON, quoted or null, as the answer takes it.
fn engine_kind(engine_type: Option<&str>) -> &'static str {
    match engine_type {
        Some("Reciprocating" | "2 cycle" | "4 cycle") => "\"Piston\"",
        Some("Turbo-prop") => "\"Turboprop\"",
        Some("Turbo-jet" | "Turbo-fan") => JET,
        Some("Turbo-shaft") => "\"Turboshaft\"",
        Some("Electric") => "\"Electric\"",
        _ => "null",
    }
}
const JET: &str = "\"Jet\"";

/// The engines' lines, an airplane's only: a class rating, a jet's type
/// rating and the high-performance endorsement are airplanes' (61.5(b)(2),
/// 61.31(a)(2), 61.31(f)), and a rotorcraft's class is not by its engines.
fn engines_lines(l: &mut Lines, engines: Option<f64>, jet: bool, horsepower: Option<f64>) {
    // 14 CFR 61.31(d)(1): "the appropriate category, class, and type rating";
    // 61.5(b)(2): the airplane's classes are single-engine and multiengine.
    match engines {
        Some(n) if n >= 2.0 => l.put("Multi-engine rating to fly it", "§61.31(d)", false),
        Some(1.0) => l.put("Single-engine rating to fly it", "§61.31(d)", false),
        _ => {}
    }
    // 14 CFR 61.31(a)(2): a type rating for "turbojet-powered airplanes",
    // which the FAA reads to take in the turbofan: TYPE-ENG 4 and 5.
    if jet {
        l.put("Type rating: it is a jet", "§61.31(a)(2)", false);
    }
    // 14 CFR 61.31(f)(1): an engine "of more than 200 horsepower"; ENGINE.txt's
    // horsepower is one engine's.
    if horsepower.is_some_and(|hp| hp > HIGH_PERFORMANCE_HP) {
        l.put("High-performance endorsement", "§61.31(f)", false);
    }
}

/// The weight's lines, by a class ACFTREF can have wrong (model 5170707,
/// the Learjet 60, N722BD, is CLASS 1 there though it weighs about 23,500
/// lb; each app names the class as the FAA's above them): its type
/// rating, 61.31(a)(1) for a large aircraft, 1.1's "more than 12,500
/// pounds, maximum certificated takeoff weight", and BasicMed's limit, 61.113(i)(1)'s "maximum takeoff weight of not more than 12,500
/// pounds" (eCFR as of 2026-11-25), by ACFTREF's AC-WEIGHT: CLASS 1, "Up to
/// 12,499 lb", is not large; CLASS 3, "20,000 lb and over", is. CLASS 2,
/// "12,500 to 19,999 lb", holds airplanes certificated at 12,500 lb, which
/// are not large, so its lines say what each turns on; CLASS 4, a UAV's,
/// and no class have none. A jet (`jet`) needs a type rating whatever its
/// weight, 61.31(a)(2), so its weight never says it needs none, as the
/// Engines fact says it does, nor claims BasicMed on a class alone.
fn weight_lines(l: &mut Lines, weight_class: Option<&str>, jet: bool) {
    match weight_class {
        Some("20,000 lb and over") => {
            l.put("Large aircraft: a type rating", "§61.31(a)(1), §1.1", false);
            l.put("Too heavy for BasicMed: over {lb}", "§61.113(i)", true);
        }
        Some("Up to 12,499 lb") if !jet => {
            l.put("No type rating for its weight", "§61.31(a)(1), §1.1", false);
            l.put("Within BasicMed's {lb}", "§61.113(i)", true);
        }
        Some("Up to 12,499 lb" | "12,500 to 19,999 lb") => {
            if jet {
                l.put("Type rating: it is a jet", "§61.31(a)(2)", false);
            } else {
                l.put("Type rating if over {lb}", "§61.31(a)(1), §1.1", true);
            }
            l.put("BasicMed only if its max weight is {lb} or less", "§61.113(i)", true);
        }
        _ => {}
    }
}

/// The rule `airplane_requirements`: each fact's lines from the figures
/// given. Engines' lines are an airplane's only, ACFTREF's TYPE-ACFT
/// "Fixed wing single engine" or "Fixed wing multi engine" (codes 4 and 5).
pub fn requirements(_name: &str, v: &Value) -> R<String> {
    // A figure missing or of the wrong kind is one the rule does not have,
    // so it says nothing of it rather than refusing the rest.
    let num = |key| v.get(key).and_then(Value::as_f64);
    let word = |key| v.get(key).and_then(Value::as_str);
    let kind = engine_kind(word("engine_type"));
    let jet = kind == JET;
    let mut out = String::from("{\"seats\":[");
    if let Some(seats) = num("seats") {
        seats_lines(&mut Lines { out: &mut out, any: false }, seats);
    }
    out.push_str("],\"engines\":[");
    if matches!(word("aircraft_type"), Some("Fixed wing single engine" | "Fixed wing multi engine")) {
        engines_lines(&mut Lines { out: &mut out, any: false }, num("engines"), jet, num("horsepower"));
    }
    out.push_str("],\"weight\":[");
    // The weight's lines agree with the engines': where Engines says a jet's
    // type rating, Weight never says none, whatever the aircraft type.
    weight_lines(&mut Lines { out: &mut out, any: false }, word("weight_class"), jet);
    out.push_str("],\"engine_kind\":");
    out.push_str(kind);
    out.push('}');
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::json;

    fn ask(input: &str) -> String {
        requirements("airplane_requirements", &json::parse(input).unwrap()).unwrap()
    }

    #[test]
    fn a_four_seat_single_under_12500_lb_is_basicmeds_and_one_pilots() {
        let a = ask(
            r#"{"seats":4,"engines":1,"aircraft_type":"Fixed wing single engine","engine_type":"Reciprocating","horsepower":180,"weight_class":"Up to 12,499 lb"}"#,
        );
        assert!(a.contains("BasicMed allows its seats"));
        assert!(a.contains("Part 135: one pilot by its seats"));
        assert!(a.contains("Single-engine rating to fly it"));
        assert!(!a.contains("High-performance"), "180 hp is not more than 200");
        assert!(a.contains("No type rating for its weight"));
    }

    #[test]
    fn high_performance_is_more_than_200_hp() {
        let at = |hp: u32| ask(&format!(r#"{{"engines":2,"aircraft_type":"Fixed wing multi engine","horsepower":{hp}}}"#));
        assert!(!at(200).contains("High-performance"));
        assert!(at(201).contains("High-performance"));
        assert!(at(201).contains("Multi-engine rating to fly it"));
    }

    #[test]
    fn a_jet_airliner_is_typed_large_and_crewed() {
        let a = ask(
            r#"{"seats":200,"engines":2,"aircraft_type":"Fixed wing multi engine","engine_type":"Turbo-fan","weight_class":"20,000 lb and over"}"#,
        );
        assert!(a.contains("Type rating: it is a jet"));
        assert!(a.contains("Large aircraft: a type rating"));
        assert!(a.contains("Too many seats for BasicMed"));
        assert!(a.contains("Part 135: a second pilot"));
        assert!(a.contains("A flight attendant for passengers"));
    }

    #[test]
    fn the_seat_boundaries_are_said_only_where_both_readings_agree() {
        // 7 seats is 7 occupants, 8 one too many (61.113(i)(1)).
        assert!(ask(r#"{"seats":7}"#).contains("BasicMed allows its seats"));
        assert!(ask(r#"{"seats":8}"#).contains("Too many seats for BasicMed"));
        // 10 seats is 9 passenger seats at most; 11 may be 9 or 10; 12 is 10 at least (135.99(b)).
        assert!(ask(r#"{"seats":10}"#).contains("one pilot"));
        let eleven = ask(r#"{"seats":11}"#);
        assert!(!eleven.contains("one pilot") && !eleven.contains("second pilot"));
        assert!(ask(r#"{"seats":12}"#).contains("second pilot"));
        // 21 seats may be 19 passenger seats; 22 is 20 at least (135.107).
        assert!(!ask(r#"{"seats":21}"#).contains("flight attendant"));
        assert!(ask(r#"{"seats":22}"#).contains("flight attendant"));
    }

    #[test]
    fn a_jet_the_faa_classes_light_still_needs_its_type_rating() {
        // N722BD, a Learjet 60: ACFTREF 5170707 says CLASS 1, its real
        // maximum takeoff weight about 23,500 lb.
        let a = ask(
            r#"{"seats":11,"engines":2,"aircraft_type":"Fixed wing multi engine","engine_type":"Turbo-fan","weight_class":"Up to 12,499 lb"}"#,
        );
        assert!(a.contains(r#""weight":[{"text":"Type rating: it is a jet""#));
        assert!(!a.contains("No type rating") && !a.contains("Within BasicMed"));
        assert!(a.contains("BasicMed only if its max weight is {lb} or less"));
        assert!(a.ends_with(r#""engine_kind":"Jet"}"#));
    }

    #[test]
    fn the_engine_type_has_one_plain_word_or_none() {
        let kind = |t: &str| ask(&format!(r#"{{"engine_type":"{t}"}}"#));
        assert!(kind("Reciprocating").contains(r#""engine_kind":"Piston""#));
        assert!(kind("Turbo-prop").contains(r#""engine_kind":"Turboprop""#));
        assert!(kind("Turbo-jet").contains(r#""engine_kind":"Jet""#));
        assert!(kind("Turbo-shaft").contains(r#""engine_kind":"Turboshaft""#));
        assert!(kind("Electric").contains(r#""engine_kind":"Electric""#));
        assert!(kind("Unknown").contains(r#""engine_kind":null"#));
    }

    #[test]
    fn class_2_says_what_the_weight_turns_on() {
        assert!(ask(r#"{"weight_class":"12,500 to 19,999 lb"}"#).contains("BasicMed only if its max weight is {lb} or less"));
    }

    #[test]
    fn nothing_is_said_that_the_figures_do_not_give() {
        assert_eq!(ask("{}"), r#"{"seats":[],"engines":[],"weight":[],"engine_kind":null}"#);
        // A helicopter's engines bring no airplane class or endorsement.
        let a = ask(r#"{"engines":2,"aircraft_type":"Rotorcraft","engine_type":"Turbo-shaft","horsepower":800}"#);
        assert!(a.contains(r#""engines":[]"#));
        assert!(ask(r#"{"weight_class":"UAV up to 55 lb"}"#).contains(r#""weight":[]"#));
    }
}
