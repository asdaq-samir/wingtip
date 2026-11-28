//! The navaid kinds by NASR's NAV_BASE NAV_TYPE asked by name, one copy
//! for the engine's rules and the planner's readers (navaid_kinds): the
//! VORs a pilot tunes and steers by, every kind a route may fly over, and
//! those whose courses are radials. The lists are wingtip_flight's, under
//! the route crate too. The maps' filter is design/map-style.json's
//! vorKinds, the same three.

use crate::json::Value;
use wingtip_core::ask::strings;

pub use wingtip_flight::navaid_kinds::{NAVAID_KINDS, RADIAL_KINDS, VOR_KINDS};

/// navaid_kinds: `{"vor": [...], "navaid": [...], "radial": [...]}`, each in its order.
pub fn call(_name: &str, _v: &Value) -> Result<String, String> {
    let list = |kinds: &[&str]| kinds.iter().map(|k| (*k).to_owned()).collect::<Vec<_>>();
    let mut out = String::from("{\"vor\":");
    strings(&mut out, &list(VOR_KINDS));
    out.push_str(",\"navaid\":");
    strings(&mut out, &list(NAVAID_KINDS));
    out.push_str(",\"radial\":");
    strings(&mut out, &list(RADIAL_KINDS));
    out.push('}');
    Ok(out)
}

#[cfg(test)]
mod tests {
    #[test]
    fn the_vors_lead_the_navaids_in_the_order_kept() {
        let answer = super::call("navaid_kinds", &crate::json::Value::Null).unwrap();
        assert_eq!(
            answer,
            r#"{"vor":["VORTAC","VOR/DME","VOR"],"navaid":["VORTAC","VOR/DME","VOR","DME","TACAN","NDB/DME","NDB"],"radial":["VORTAC","VOR/DME","VOR","TACAN"]}"#
        );
        assert_eq!(super::NAVAID_KINDS[..3], *super::VOR_KINDS);
    }
}
