//! The navaid kinds by NASR's NAV_BASE NAV_TYPE, one copy for every crate
//! that reads a navaid: here, under both airspace (the maps' VORs and the
//! navaids a route flies over; airspace's navaid_kinds answers them by
//! name) and route (whether a point off a navaid is on its radial).

/// The navaids the sectional draws as a VOR, by NAV_TYPE: the VOR's
/// hexagon, the VOR/DME's in its box and the VORTAC's (FAA Aeronautical
/// Chart User's Guide, VFR Terms and Symbols, Radio Aids to Navigation).
pub const VOR_KINDS: &[&str] = &["VORTAC", "VOR/DME", "VOR"];

/// The navaids a route may fly over, by NAV_TYPE, in the order one is kept
/// over another of the same ident, the likelier to fly to first: not the VOR
/// test facilities (VOT), the fan markers or a marine beacon, which no
/// route flies to.
pub const NAVAID_KINDS: &[&str] = &["VORTAC", "VOR/DME", "VOR", "DME", "TACAN", "NDB/DME", "NDB"];

/// The navaids whose courses are radials, turned to true by the station's
/// own variation, as its radials are set (AIM 1-1-3; the military's TACAN,
/// AIM 1-1-5): the VORs and the TACANs.
pub const RADIAL_KINDS: &[&str] = &["VORTAC", "VOR/DME", "VOR", "TACAN"];
