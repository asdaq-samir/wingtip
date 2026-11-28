"""The engine's rules as the connector's tools (#569, decision 0065): the
rules a pilot's own Claude or ChatGPT may ask, those whose contract file
marks them "x-assistant": true, each with its description (the 14 CFR,
AIM or handbook source of its figures) and its input schema, generated
into app/generated/engine_rules.json by scripts/build/engine_tools.py.

Two tools, not one a rule: engine_rules lists and describes them,
engine_rule works one out. The tool list stays the same size however many
rules are marked, where a tool a rule would put every rule's schema into
every conversation (the decision's measurement). The answer is the
engine's own, as the apps get it (wingtip.engine.ask, the engine's
wingtip_native.call): the model reports the rule, it never decides it."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Annotated, Any

from jsonschema import Draft7Validator
from mcp.server.mcpserver import MCPServer
from mcp.server.mcpserver.exceptions import ToolError
from pydantic import Field
from wingtip import engine

from .calls import as_data, pilot
from .tool_meta import READS, read_only

#: {name: {description, input}}, the marked rules, by name.
RULES: dict[str, dict] = json.loads((Path(__file__).resolve().parent.parent / "generated/engine_rules.json").read_text())["rules"]
_CHECKS = {name: Draft7Validator(rule["input"]) for name, rule in RULES.items()}
#: How many of an input's faults a refusal names: enough to fix it in one go.
FAULTS_SAID = 5

RuleName = Annotated[str, Field(min_length=1, max_length=64, description="A rule's name, as engine_rules lists it: vfr_minimums.")]


def known(name: str) -> str:
    """`name`, a marked rule's, or a refusal that says where the names are."""
    if name not in RULES:
        raise ToolError(f"'{name}' is not one of the engine rules this connector answers: engine_rules lists them, with their inputs.")
    return name


def faults(name: str, given: dict) -> list[str]:
    """What is wrong with `given` as `name`'s input, each fault where it is."""
    found = sorted(_CHECKS[name].iter_errors(given), key=lambda e: list(e.absolute_path))
    return [f"{'.'.join(str(p) for p in e.absolute_path) or 'input'}: {e.message}" for e in found[:FAULTS_SAID]]


def worked_out(name: str, given: dict) -> Any:
    """The engine's answer to `name` on `given`, checked against its schema
    first so a fault is said in the schema's terms, and the engine's own
    refusal said as one."""
    said = faults(known(name), given)
    if said:
        schema = f"engine_rules with names=['{name}'] gives its input schema"
        raise ToolError(f"The input is not what {name} takes: {'; '.join(said)}. {schema}.")
    try:
        return engine.ask(name, **given)
    except ValueError as e:
        raise ToolError(f"The engine refused that input for {name}: {e}. Change it and try again.") from None


def register(server: MCPServer) -> None:
    @server.tool(
        name="engine_rules",
        description="Lists Wingtip's own aviation rules a figure can be worked out by: VFR weather minimums "
        "(14 CFR 91.155), cruising altitudes (91.159, 91.179), fuel reserves (91.151, 91.167), the IFR alternate "
        "(91.169), oxygen (91.211), airspace entry, holds, wind, pressure and density altitude, glide, sun times and "
        "more, each with the source of its figures. With names, each named rule's input schema too, for engine_rule.",
        title="Engine rules",
        annotations=read_only("Engine rules"),
        meta=READS,
    )
    async def engine_rules(
        names: Annotated[
            list[RuleName] | None,
            Field(max_length=10, description="Rules to give in full, with their input schemas; none lists every rule."),
        ] = None,
    ) -> dict[str, Any]:
        pilot()
        if not names:
            return {"rules": [{"name": n, "description": r["description"]} for n, r in RULES.items()]}
        return {"rules": [{"name": n, "description": RULES[n]["description"], "input": RULES[n]["input"]} for n in map(known, names)]}

    @server.tool(
        name="engine_rule",
        description="Works out one of Wingtip's rules (engine_rules lists them) on the input given, as Wingtip's "
        "apps do, and answers the rule's own figures with their source. Use it rather than working a rule out: "
        "the answer is the rule, to report to the pilot as it is.",
        title="Engine rule",
        annotations=read_only("Engine rule"),
        meta=READS,
    )
    async def engine_rule(
        name: RuleName, input: Annotated[dict[str, Any], Field(description="The rule's input, as its schema in engine_rules says.")]
    ) -> dict[str, Any]:
        pilot()
        answer = worked_out(name, input)
        source = {"source": f"Wingtip engine, {name}", "rule": RULES[name]["description"]}
        return {"rule": name, "answer": as_data(answer), "sources": [source]}
