//! What an airplane's own figures mean for flying it: the ratings, the
//! medical and the operating rules its seats, engines and weight bring in,
//! a few plain words each with its 14 CFR section, for the airplane card's
//! fact strip (the owner, 2026-11-28). Each line is said only where the
//! registry's figures decide it; where they cannot, the line says what it
//! turns on, or nothing. Nothing is assumed of an airplane the figures do
//! not describe.

use crate::json::{self, Value};
use wingtip_core::ask::{opt_num_in as opt_num, opt_str_in as opt_str};

type R<T> = Result<T, String>;

/// 14 CFR 1.1: "Large aircraft means aircraft of more than 12,500 pounds,
/// maximum certificated takeoff weight", which 61.31(a)(1) types.
const LARGE_LB: f64 = 12_500.0;
/// 14 CFR 61.113(i)(1): BasicMed's aircraft "has a maximum takeoff weight of
/// not more than 12,500 pounds" (eCFR as of 2026-11-25).
const BASICMED_LB: f64 = 12_500.0;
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

/// One line: its words, its section and, where the words hold a weight,
/// that weight in pounds, which each app writes its own way in `{lb}`.
struct Line {
    text: &'static str,
    cite: &'static str,
    lb: Option<f64>,
}

const fn line(text: &'static str, cite: &'static str) -> Line {
    Line { text, cite, lb: None }
}

/// The seats' lines. ACFTREF's NO-SEATS is every seat, the pilots' among
/// them, so the passenger seats are one or two fewer: a Part 135 line is
/// said only where both counts give the same answer, nothing where they
/// differ, rather than a guess either way.
fn seats_lines(seats: f64) -> Vec<Line> {
    let mut out = Vec::new();
    // 14 CFR 61.113(i)(1), with 61.23(c)(3) the pilot's side of BasicMed: a
    // seat per occupant, so more seats than seven is more than it allows.
    out.push(if seats <= BASICMED_OCCUPANTS {
        line("BasicMed allows its seats", "§61.113(i)")
    } else {
        line("Too many seats for BasicMed", "§61.113(i)")
    });
    // 14 CFR 135.99(b): nine passenger seats or fewer even with one pilot
    // seat, ten or more even with two.
    if seats - 1.0 < SIC_PASSENGER_SEATS {
        out.push(line("Part 135: one pilot by its seats", "§135.99(b)"));
    } else if seats - 2.0 >= SIC_PASSENGER_SEATS {
        out.push(line("Part 135: a second pilot", "§135.99(b)"));
    }
    // 14 CFR 135.107 and 121.391(a): twenty passenger seats or more even
    // with two pilot seats.
    if seats - 2.0 >= ATTENDANT_PASSENGER_SEATS {
        out.push(line("A flight attendant for passengers", "§135.107, §121.391"));
    }
    out
}

/// Whether the FAA's TYPE-ENG names a jet ("Turbo-jet", "Turbo-fan"; the
/// app may say "turbojet" or "turbofan"): 61.31(a)(2)'s "turbojet-powered
/// airplanes", which the FAA reads to take in the turbofan.
fn is_jet(engine_type: &str) -> bool {
    let word: String = engine_type.chars().filter(char::is_ascii_alphanumeric).collect::<String>().to_ascii_lowercase();
    word == "turbojet" || word == "turbofan"
}

/// The engines' lines, an airplane's only: a class rating, a jet's type
/// rating and the high-performance endorsement are airplanes' (61.5(b)(2),
/// 61.31(a)(2), 61.31(f)), and a rotorcraft's class is not by its engines.
fn engines_lines(engines: Option<f64>, engine_type: Option<&str>, horsepower: Option<f64>) -> Vec<Line> {
    let mut out = Vec::new();
    // 14 CFR 61.31(d)(1): "the appropriate category, class, and type rating";
    // 61.5(b)(2): the airplane's classes are single-engine and multiengine.
    match engines {
        Some(n) if n >= 2.0 => out.push(line("Multi-engine rating to fly it", "§61.31(d)")),
        Some(1.0) => out.push(line("Single-engine rating to fly it", "§61.31(d)")),
        _ => {}
    }
    // 14 CFR 61.31(a)(2): a type rating for "turbojet-powered airplanes".
    if engine_type.is_some_and(is_jet) {
        out.push(line("Type rating: it is a jet", "§61.31(a)(2)"));
    }
    // 14 CFR 61.31(f)(1): an engine "of more than 200 horsepower"; ENGINE.txt's
    // horsepower is one engine's.
    if horsepower.is_some_and(|hp| hp > HIGH_PERFORMANCE_HP) {
        out.push(line("High-performance endorsement", "§61.31(f)"));
    }
    out
}

/// Whether it is a large aircraft (14 CFR 1.1): by its maximum takeoff
/// weight where given, else by ACFTREF's AC-WEIGHT class ("CLASS 1", up to
/// 12,499 lb; "CLASS 3", 20,000 lb and over), or the class's words. CLASS 2
/// (12,500 to 19,999 lb) holds airplanes certificated at 12,500 lb, which
/// are not large, so it decides nothing; CLASS 4 is a UAV's.
fn large(max_takeoff_lb: Option<f64>, weight_class: Option<&str>) -> Option<bool> {
    if let Some(lb) = max_takeoff_lb {
        return Some(lb > LARGE_LB);
    }
    let class = weight_class?.trim().to_ascii_lowercase();
    if class == "class 1" || class.starts_with("up to") {
        Some(false)
    } else if class == "class 3" || class.ends_with("and over") {
        Some(true)
    } else {
        None
    }
}

/// The weight's lines: its type rating (61.31(a)(1) over 1.1) and BasicMed's
/// limit (61.113(i)(1)), the same 12,500 lb; with only CLASS 2 to go on,
/// what each turns on.
fn weight_lines(max_takeoff_lb: Option<f64>, weight_class: Option<&str>) -> Vec<Line> {
    let uav = weight_class.is_some_and(|c| {
        let c = c.trim().to_ascii_lowercase();
        c == "class 4" || c.starts_with("uav")
    });
    if uav && max_takeoff_lb.is_none() {
        return Vec::new();
    }
    let (rating, basicmed) = match large(max_takeoff_lb, weight_class) {
        Some(true) => (
            line("Large aircraft: a type rating", "§61.31(a)(1), §1.1"),
            Line { text: "Too heavy for BasicMed: over {lb}", cite: "§61.113(i)", lb: Some(BASICMED_LB) },
        ),
        Some(false) => (
            line("No type rating for its weight", "§61.31(a)(1), §1.1"),
            Line { text: "Within BasicMed's {lb}", cite: "§61.113(i)", lb: Some(BASICMED_LB) },
        ),
        None if weight_class.is_some() => (
            Line { text: "Type rating if over {lb}", cite: "§61.31(a)(1), §1.1", lb: Some(LARGE_LB) },
            Line { text: "BasicMed only if its max weight is {lb} or less", cite: "§61.113(i)", lb: Some(BASICMED_LB) },
        ),
        None => return Vec::new(),
    };
    vec![rating, basicmed]
}

fn write_lines(out: &mut String, lines: &[Line]) {
    out.push('[');
    for (i, l) in lines.iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        out.push_str("{\"text\":");
        json::string(out, l.text);
        out.push_str(",\"cite\":");
        json::string(out, l.cite);
        out.push_str(",\"lb\":");
        json::opt_number(out, l.lb);
        out.push('}');
    }
    out.push(']');
}

/// Whether ACFTREF's TYPE-ACFT names an airplane: "Fixed wing single
/// engine" or "Fixed wing multi engine" (codes 4 and 5).
fn is_airplane(aircraft_type: Option<&str>) -> bool {
    aircraft_type.is_some_and(|t| t.trim().to_ascii_lowercase().starts_with("fixed wing"))
}

/// The rule `airplane_requirements`: each fact's lines from the figures
/// given.
pub fn requirements(name: &str, v: &Value) -> R<String> {
    let seats = opt_num(name, v, "seats")?.filter(|s| *s >= 1.0);
    let airplane = is_airplane(opt_str(name, v, "aircraft_type")?);
    let engines = opt_num(name, v, "engines")?;
    let engine_type = opt_str(name, v, "engine_type")?;
    let horsepower = opt_num(name, v, "horsepower")?;
    let max_takeoff_lb = opt_num(name, v, "max_takeoff_lb")?.filter(|lb| *lb > 0.0);
    let weight_class = opt_str(name, v, "weight_class")?;
    let mut out = String::from("{\"seats\":");
    write_lines(&mut out, &seats.map(seats_lines).unwrap_or_default());
    out.push_str(",\"engines\":");
    write_lines(&mut out, &if airplane { engines_lines(engines, engine_type, horsepower) } else { Vec::new() });
    out.push_str(",\"weight\":");
    write_lines(&mut out, &weight_lines(max_takeoff_lb, weight_class));
    out.push('}');
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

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
    fn class_2_says_what_the_weight_turns_on_and_a_known_weight_decides() {
        assert!(ask(r#"{"weight_class":"CLASS 2"}"#).contains("BasicMed only if its max weight is {lb} or less"));
        assert!(ask(r#"{"weight_class":"CLASS 2","max_takeoff_lb":12500}"#).contains("No type rating for its weight"));
        assert!(ask(r#"{"weight_class":"CLASS 2","max_takeoff_lb":12501}"#).contains("Large aircraft"));
    }

    #[test]
    fn nothing_is_said_that_the_figures_do_not_give() {
        assert_eq!(ask("{}"), r#"{"seats":[],"engines":[],"weight":[]}"#);
        // A helicopter's engines bring no airplane class or endorsement.
        let a = ask(r#"{"engines":2,"aircraft_type":"Rotorcraft","engine_type":"Turbo-shaft","horsepower":800}"#);
        assert!(a.contains(r#""engines":[]"#));
        assert!(ask(r#"{"weight_class":"UAV up to 55 lb"}"#).contains(r#""weight":[]"#));
    }
}
