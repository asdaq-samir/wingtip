//! The one search box's airports (`airport_search`): which fields answer
//! what a pilot types and in what order, the one copy the planner's
//! search_airports and the web's own copy of the index both ask. An ident
//! typed whole first, then the idents that start with it, then the fields
//! with a word of their name or town that does; within each, an open field
//! before a closed one (decision 0043: a field NASR's ARPT_STATUS lists as
//! closed is found by its ident and labelled, never put first or offered
//! as the ident typed whole), the bigger field first, one whose name
//! starts with it, the nearest to the pilot or the route, then the ident.

use wingtip_core::ask::{list_in, opt_list_in, opt_num_in, Ask};
use wingtip_core::geo::distance_nm;
use wingtip_core::json::Value;
use wingtip_core::sort::StableSort;

/// The answers a search gives where the host does not say: the search
/// box's list (the planner's and the web's eight).
const LIMIT: usize = 8;
/// A field's size rank where its entry does not say: "other", after
/// large (0), medium (1) and small (2) airports.
const OTHER_SIZE: f64 = 3.0;

/// One field as a host's index holds it.
struct Field<'a> {
    ident: &'a str,
    keys: Vec<String>,
    name: String,
    /// " NAME TOWN", upper-cased, a space before every word, so a word's
    /// start is a space and what is typed.
    words: String,
    size: f64,
    closed: bool,
    at: Option<(f64, f64)>,
}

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

fn text<'a>(name: &str, v: &'a Value, key: &str) -> Result<&'a str, String> {
    match v.get(key) {
        None | Some(Value::Null) => Ok(""),
        Some(Value::String(s)) => Ok(s),
        Some(_) => Err(format!("{name}: a field's \"{key}\" is not a string")),
    }
}

fn field<'a>(name: &str, v: &'a Value) -> Result<Field<'a>, String> {
    let ident = v.get("ident").and_then(Value::as_str).ok_or_else(|| format!("{name}: a field's \"ident\" is missing"))?;
    let mut keys = vec![ident.to_uppercase()];
    for key in opt_list_in(name, v, "keys")? {
        keys.push(key.as_str().ok_or_else(|| format!("{name}: a field's \"keys\" are not strings"))?.to_uppercase());
    }
    let title = text(name, v, "name")?.to_uppercase();
    let words = format!(" {title} {}", text(name, v, "town")?.to_uppercase());
    // `closed` is the engine's field_status label (field.rs's closed_words,
    // NASR APT_BASE's ARPT_STATUS), as the host's index carries it.
    let closed = !text(name, v, "closed")?.is_empty();
    let at = match (opt_num_in(name, v, "lat")?, opt_num_in(name, v, "lon")?) {
        (Some(lat), Some(lon)) if lat.is_finite() && lon.is_finite() => Some((lat, lon)),
        _ => None,
    };
    Ok(Field { ident, keys, name: title, words, size: opt_num_in(name, v, "size")?.unwrap_or(OTHER_SIZE), closed, at })
}

/// 0 for an ident typed whole, 1 for an ident it starts, 2 for a word of
/// the name or town it starts; None where it answers none of them.
fn rank_of(f: &Field, query: &str, word: &str) -> Option<u8> {
    if f.keys.iter().any(|k| k == query) {
        Some(0)
    } else if f.keys.iter().any(|k| k.starts_with(query)) {
        Some(1)
    } else if f.words.contains(word) {
        Some(2)
    } else {
        None
    }
}

/// How far a field is from the nearest of `near`, nm along the WGS-84
/// geodesic (core's distance_nm, as the planner ranked it); 0 with nothing
/// to be near or no position.
fn nearness(place: Option<(f64, f64)>, near: &[(f64, f64)]) -> f64 {
    let Some((lat, lon)) = place else { return 0.0 };
    let nm = near.iter().map(|&(nlat, nlon)| distance_nm(lat, lon, nlat, nlon)).fold(f64::INFINITY, f64::min);
    if nm.is_finite() {
        nm
    } else {
        0.0
    }
}

fn before(a: &Ranked, b: &Ranked) -> std::cmp::Ordering {
    a.rank
        .cmp(&b.rank)
        .then(a.closed.cmp(&b.closed))
        .then(a.size.total_cmp(&b.size))
        .then(a.unnamed.cmp(&b.unnamed))
        .then(a.near_nm.total_cmp(&b.near_nm))
        .then(a.ident.cmp(b.ident))
        .then(a.at.cmp(&b.at))
}

/// `airport_search`: `{"matched": n, "picks": [{"at", "whole"}]}`, the
/// best `limit` of the fields given that answer `query`, each by its place
/// in `fields`; `whole` where an open field's ident is what was typed.
pub fn airport_search(name: &str, v: &Value) -> Result<String, String> {
    let ask = Ask::new(name, v);
    let query = ask.str("query")?.trim().to_uppercase();
    let limit = ask.opt_num("limit")?.map_or(LIMIT, |n| n.max(0.0) as usize);
    let mut near = Vec::new();
    for p in opt_list_in(name, v, "near")? {
        near.push((ask_num(name, p, "lat")?, ask_num(name, p, "lon")?));
    }
    let word = format!(" {query}");
    let mut ranked = Vec::new();
    let fields = list_in(name, v, "fields")?;
    if !query.is_empty() {
        for (at, entry) in fields.iter().enumerate() {
            let f = field(name, entry)?;
            let Some(rank) = rank_of(&f, &query, &word) else { continue };
            ranked.push(Ranked {
                rank,
                closed: f.closed,
                size: f.size,
                unnamed: !f.name.starts_with(&query),
                near_nm: 0.0,
                place: f.at,
                ident: f.ident,
                at,
            });
        }
    }
    let matched = ranked.len();
    nearest_in_reach(&mut ranked, &near, limit);
    ranked.stable_sort_by(before);
    let mut out = format!("{{\"matched\":{matched},\"picks\":[");
    for (i, r) in ranked.iter().take(limit).enumerate() {
        if i > 0 {
            out.push(',');
        }
        out.push_str(&format!("{{\"at\":{},\"whole\":{}}}", r.at, r.rank == 0 && !r.closed));
    }
    out.push_str("]}");
    Ok(out)
}

/// The nearness worked out only where it can change the answer: among
/// the matches alike in all that comes before it, in the groups that
/// reach the best `limit`. A geodesic for every match of a first letter
/// (thousands) was most of the search's time.
fn nearest_in_reach(ranked: &mut [Ranked], near: &[(f64, f64)], limit: usize) {
    if near.is_empty() {
        return;
    }
    let coarse = |a: &Ranked, b: &Ranked| {
        a.rank.cmp(&b.rank).then(a.closed.cmp(&b.closed)).then(a.size.total_cmp(&b.size)).then(a.unnamed.cmp(&b.unnamed))
    };
    ranked.stable_sort_by(coarse);
    let mut start = 0;
    while start < ranked.len() && start < limit {
        let mut end = start + 1;
        while end < ranked.len() && coarse(&ranked[start], &ranked[end]).is_eq() {
            end += 1;
        }
        for r in &mut ranked[start..end] {
            r.near_nm = nearness(r.place, near);
        }
        start = end;
    }
    // Past the best `limit`, an order that no longer counts: the farthest.
    for r in &mut ranked[start..] {
        r.near_nm = f64::INFINITY;
    }
}

fn ask_num(name: &str, v: &Value, key: &str) -> Result<f64, String> {
    opt_num_in(name, v, key)?.ok_or_else(|| format!("{name}: a near point's \"{key}\" is missing"))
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
