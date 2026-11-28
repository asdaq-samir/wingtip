"""The engine's rules as the connector's tools (app.mcp.rule_tools,
decision 0065), asked through the MCP SDK's client as Claude or ChatGPT
asks them: the rules listed are those the contract marks, each with the
contract's own description and input; a call answers the engine's own
figures; a rule not marked, or an input not of its schema, is refused in
words that say what to do. The expected figures are the regulations'
(eCFR, current 2026-11-28), not the engine's."""

import json
from pathlib import Path

import pytest
from mcp.types import TextContent

from app.mcp import calls
from app.mcp.rule_tools import RULES

from .mcp_harness import call

CONTRACT = json.loads((Path(__file__).resolve().parents[3] / "engine/contract/engine.schema.json").read_text())


@pytest.fixture(autouse=True)
def _fresh_counts():
    calls._WINDOW.storage.reset()


def answer(result) -> dict:
    assert not result.is_error, [c.text for c in result.content if isinstance(c, TextContent)]
    return result.structured_content


def refusal(result) -> str:
    assert result.is_error
    return " ".join(c.text for c in result.content if isinstance(c, TextContent))


def resolved(schema):
    """The contract's schema with its `#/definitions/` types put in place,
    the test's own reading of the references, not the generator's."""
    if isinstance(schema, list):
        return [resolved(s) for s in schema]
    if not isinstance(schema, dict):
        return schema
    if "$ref" in schema:
        found = CONTRACT["definitions"][schema["$ref"].split("/")[-1]]
        return resolved({**found, **{k: v for k, v in schema.items() if k != "$ref"}})
    return {k: resolved(v) for k, v in schema.items()}


def test_the_rules_are_those_the_contract_marks_each_as_the_contract_says_it():
    marked = {n for n, r in CONTRACT["properties"].items() if r.get("x-assistant") is True}
    assert set(RULES) == marked and len(marked) >= 30
    for name in marked:
        rule = CONTRACT["properties"][name]
        assert RULES[name]["description"] == rule["description"], name
        assert RULES[name]["input"] == resolved(rule["properties"]["input"]), name


def test_engine_rules_lists_every_rule_and_gives_a_named_ones_schema():
    listed = answer(call("engine_rules"))["rules"]
    assert [r["name"] for r in listed] == sorted(RULES) and "input" not in listed[0]
    (full,) = answer(call("engine_rules", {"names": ["vfr_minimums"]}))["rules"]
    assert full["input"] == RULES["vfr_minimums"]["input"] and "91.155" in full["description"]


def test_engine_rule_answers_the_engines_figures():
    # 14 CFR 91.155(a), Class E: under 10,000 ft MSL 3 statute miles, 500 ft
    # below, 1,000 above, 2,000 horizontal; at or above it 5 sm, 1,000
    # below, 1,000 above, 1 statute mile horizontal.
    low = answer(call("engine_rule", {"name": "vfr_minimums", "input": {"class": "E", "altitude_ft": 9500}}))
    assert low["rule"] == "vfr_minimums" and "91.155" in low["sources"][0]["rule"]
    assert {k: low["answer"]["day"][k] for k in ("visibility_sm", "below_ft", "above_ft", "horizontal_ft")} == {
        "visibility_sm": 3,
        "below_ft": 500,
        "above_ft": 1000,
        "horizontal_ft": 2000,
    }
    high = answer(call("engine_rule", {"name": "vfr_minimums", "input": {"class": "E", "altitude_ft": 10000}}))["answer"]["day"]
    assert (high["visibility_sm"], high["below_ft"], high["horizontal_ft"]) == (5, 1000, 5280)
    # 91.159(a): 0 through 179 degrees odd thousands + 500, 180 through 359 even.
    asked = {"floor_ft": 3000, "ceiling_ft": 8000, "rules": "vfr"}
    east = answer(call("engine_rule", {"name": "legal_cruising_altitudes", "input": {**asked, "magnetic_course_deg": 179}}))
    west = answer(call("engine_rule", {"name": "legal_cruising_altitudes", "input": {**asked, "magnetic_course_deg": 180}}))
    assert east["answer"] == [3500, 5500, 7500] and west["answer"] == [4500, 6500]
    # 91.151(a): VFR by day 30 minutes, at night 45.
    day = answer(call("engine_rule", {"name": "reserve_min", "input": {"night": False}}))["answer"]
    night = answer(call("engine_rule", {"name": "reserve_min", "input": {"night": True}}))["answer"]
    assert (day, night) == (30, 45)


def test_a_rule_not_marked_is_refused_and_told_where_the_rules_are():
    assert "navlog_legs" in CONTRACT["properties"] and "navlog_legs" not in RULES
    said = refusal(call("engine_rule", {"name": "navlog_legs", "input": {}}))
    assert "'navlog_legs' is not one of the engine rules" in said and "engine_rules" in said
    assert "not one of the engine rules" in refusal(call("engine_rules", {"names": ["navlog_legs"]}))


def test_an_input_not_of_the_schema_says_what_is_wrong_and_where():
    said = refusal(call("engine_rule", {"name": "vfr_minimums", "input": {"class": "Q", "altitude_ft": "high"}}))
    assert "not what vfr_minimums takes" in said
    assert "altitude_ft: 'high' is not of type 'number'" in said and "class: 'Q' is not one of" in said
    missing = refusal(call("engine_rule", {"name": "cloud_clearance_at_ft", "input": {}}))
    assert "'altitude_ft' is a required property" in missing
