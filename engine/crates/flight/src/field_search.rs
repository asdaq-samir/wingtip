//! The one search box's airports (`airport_search`): which fields answer
//! what a pilot types and in what order, the one copy the planner's
//! search_airports and the web's own copy of the index both ask. An ident
//! typed whole first, then the idents that start with it, then the fields
//! with a word of their name or town that does; within each, an open field
//! before a closed one (decision 0043: a field NASR's ARPT_STATUS lists as
//! closed is found by its ident and labelled, never put first or offered
//! as the ident typed whole), the bigger field first, one whose name
//! starts with it, the nearest to the pilot or the route, then the ident.

use std::cmp::Ordering;
use std::fmt::Write;

use wingtip_core::ask::{list_in, num_in, opt_list_in, Ask};
use wingtip_core::geo::distance_nm;
use wingtip_core::json::Value;
use wingtip_core::sort::StableSort;

/// The answers a search gives where the host does not say: the search
/// box's list (the planner's and the web's eight).
const LIMIT: usize = 8;
/// A field's size rank where its entry does not say: "other", after
/// large (0), medium (1) and small (2) airports.
const OTHER_SIZE: f64 = 3.0;

/// A match's order: its rank, closed after open, size, a name that starts
/// with it, nearness; then its ident and its place in the host's list.
struct Ranked<'a> {
    rank: u8,
    closed: bool,
    size: f64,
    unnamed: bool,
    near_nm: f64,
    place: Option<(f64, f64)>,
    ident: &'a str,
    at: usize,
}

/// One field of the host's index ranked against what was typed (`query`,
/// upper-cased, and `word`, the same with a space before it), or None
/// where it answers none of: 0 for an ident typed whole, 1 for an ident
/// it starts, 2 for a word of the name or town it starts.
fn ranked<'a>(name: &'a str, v: &'a Value, at: usize, query: &str, word: &str) -> Result<Option<Ranked<'a>>, String> {
    // Every member read before anything is upper-cased, so a refusal has
    // nothing of its own to free.
    let ask = Ask::new(name, v);
    let ident = ask.str("ident")?;
    let keys = opt_list_in(name, v, "keys")?;
    let (title, town) = (ask.opt_str("name")?, ask.opt_str("town")?);
    // `closed` is the engine's field_status label (field.rs's closed_words,
    // NASR APT_BASE's ARPT_STATUS), as the host's index carries it.
    let closed = !ask.opt_str("closed")?.is_empty();
    let place = match (ask.opt_num("lat")?, ask.opt_num("lon")?) {
        (Some(lat), Some(lon)) if lat.is_finite() && lon.is_finite() => Some((lat, lon)),
        _ => None,
    };
    let size = ask.opt_num("size")?.unwrap_or(OTHER_SIZE);
    let mut whole = false;
    let mut starts = false;
    let mut key = Some(ident);
    let mut more = keys.iter();
    while let Some(k) = key {
        let k = k.to_uppercase();
        whole |= k == query;
        starts |= k.starts_with(query);
        key = match more.next() {
            Some(Value::String(s)) => Some(s),
            Some(_) => return Err(format!("{name}: a field's \"keys\" are not strings")),
            None => None,
        };
    }
    let title = title.to_uppercase();
    // " NAME TOWN", upper-cased, a space before every word, so a word's
    // start is a space and what is typed.
    let mut words = String::from(" ");
    words.push_str(&title);
    words.push(' ');
    words.push_str(&town.to_uppercase());
    let rank = if whole {
        0
    } else if starts {
        1
    } else if words.contains(word) {
        2
    } else {
        return Ok(None);
    };
    Ok(Some(Ranked { rank, closed, size, unnamed: !title.starts_with(query), near_nm: 0.0, place, ident, at }))
}

/// The order before nearness: rank, closed after open, size, a name that
/// starts with it.
fn coarse(a: &Ranked, b: &Ranked) -> Ordering {
    a.rank.cmp(&b.rank).then(a.closed.cmp(&b.closed)).then(a.size.total_cmp(&b.size)).then(a.unnamed.cmp(&b.unnamed))
}

fn before(a: &Ranked, b: &Ranked) -> Ordering {
    coarse(a, b).then(a.near_nm.total_cmp(&b.near_nm)).then(a.ident.cmp(b.ident)).then(a.at.cmp(&b.at))
}

/// `airport_search`: `{"matched": n, "picks": [{"at", "whole"}]}`, the
/// best `limit` of the fields given that answer `query`, each by its place
/// in `fields`; `whole` where an open field's ident is what was typed.
pub fn airport_search(name: &str, v: &Value) -> Result<String, String> {
    let ask = Ask::new(name, v);
    let typed = ask.str("query")?;
    let limit = ask.opt_num("limit")?.map_or(LIMIT, |n| n.max(0.0) as usize);
    let mut near = Vec::new();
    for p in opt_list_in(name, v, "near")? {
        near.push((num_in(name, p, "lat")?, num_in(name, p, "lon")?));
    }
    let fields = list_in(name, v, "fields")?;
    let query = typed.trim().to_uppercase();
    let mut word = String::from(" ");
    word.push_str(&query);
    let mut ranked_all = Vec::new();
    if !query.is_empty() {
        for (at, entry) in fields.iter().enumerate() {
            if let Some(r) = ranked(name, entry, at, &query, &word)? {
                ranked_all.push(r);
            }
        }
    }
    let matched = ranked_all.len();
    nearest_in_reach(&mut ranked_all, &near, limit);
    ranked_all.stable_sort_by(before);
    let mut out = format!("{{\"matched\":{matched},\"picks\":[");
    for r in ranked_all.iter().take(limit) {
        let _ = write!(out, "{{\"at\":{},\"whole\":{}}},", r.at, r.rank == 0 && !r.closed);
    }
    if out.ends_with(',') {
        out.pop();
    }
    out.push_str("]}");
    Ok(out)
}

/// The nearness worked out only where it can change the answer: among
/// the matches alike in all that comes before it, in the groups that
/// reach the best `limit`, nm along the WGS-84 geodesic to the nearest of
/// `near` (core's distance_nm, as the planner ranked it; 0 with no
/// position). A geodesic for every match of a first letter (thousands)
/// was most of the search's time. Sorted here by the whole order with
/// every nearness still 0, which is the order before nearness, so the
/// one sort serves both.
fn nearest_in_reach(ranked: &mut [Ranked], near: &[(f64, f64)], limit: usize) {
    if near.is_empty() {
        return;
    }
    ranked.stable_sort_by(before);
    let mut start = 0;
    while start < ranked.len() && start < limit {
        let mut end = start + 1;
        while end < ranked.len() && coarse(&ranked[start], &ranked[end]).is_eq() {
            end += 1;
        }
        for r in &mut ranked[start..end] {
            if let Some((lat, lon)) = r.place {
                let nm = near.iter().map(|&(nlat, nlon)| distance_nm(lat, lon, nlat, nlon)).fold(f64::INFINITY, f64::min);
                r.near_nm = if nm.is_finite() { nm } else { 0.0 };
            }
        }
        start = end;
    }
    // Past them every nearness stays 0: those groups all come after the
    // best `limit`, so their order among themselves is never answered.
}

#[cfg(test)]
mod tests {
    use super::*;
    use wingtip_core::json;

    fn ask(input: &str) -> String {
        airport_search("airport_search", &json::parse(input).unwrap()).unwrap()
    }

    #[test]
    fn nothing_typed_answers_nothing() {
        assert_eq!(ask(r#"{"query":"  ","fields":[{"ident":"KOSH"}]}"#), r#"{"matched":0,"picks":[]}"#);
    }

    #[test]
    fn a_closed_field_typed_whole_is_not_whole() {
        let got = ask(r#"{"query":"9ii2","fields":[{"ident":"9II2","closed":"Closed indefinitely"}]}"#);
        assert_eq!(got, r#"{"matched":1,"picks":[{"at":0,"whole":false}]}"#);
    }

    #[test]
    fn a_field_with_no_ident_is_refused() {
        assert!(airport_search("airport_search", &json::parse(r#"{"query":"K","fields":[{}]}"#).unwrap()).is_err());
    }
}
