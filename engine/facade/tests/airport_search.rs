//! The one search box's airports, asked by name as every host asks it
//! (`airport_search`), against the shared fixture the web's own index is
//! held to too: the ident typed whole first, open fields before a closed
//! one (decision 0043), the bigger, a name that starts with it, the
//! nearest, the ident.

use serde_json::{json, Value};
use wingtip_engine::call::call;

#[test]
fn the_search_answers_the_shared_fixtures() {
    let path = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../apps/web/src/lib/fixtures/airportSearch.json");
    let fixture: Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    let fields = fixture["fields"].as_array().unwrap();
    for case in fixture["cases"].as_array().unwrap() {
        let mut input = json!({ "query": case["query"], "fields": fields });
        for key in ["near", "limit"] {
            if !case[key].is_null() {
                input[key] = case[key].clone();
            }
        }
        let answer: Value = serde_json::from_str(&call("airport_search", &input.to_string()).unwrap()).unwrap();
        let ident = |p: &Value| fields[p["at"].as_u64().unwrap() as usize]["ident"].clone();
        let picks: Vec<Value> = answer["picks"].as_array().unwrap().iter().map(ident).collect();
        let whole: Vec<Value> = answer["picks"].as_array().unwrap().iter().filter(|p| p["whole"] == true).map(ident).collect();
        assert_eq!(Value::from(picks), case["picks"], "{}", case["query"]);
        assert_eq!(Value::from(whole), case["whole"], "{}", case["query"]);
        assert_eq!(answer["matched"], case["matched"], "{}", case["query"]);
    }
}

#[test]
fn a_query_that_is_not_text_is_refused() {
    assert!(call("airport_search", r#"{"query":1,"fields":[]}"#).is_err());
}
