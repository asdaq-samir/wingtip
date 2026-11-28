# 0065. The engine's rules as the connector's tools

- **Date:** 2026-11-28
- **Status:** Accepted (the owner, 2026-11-28: "yes to 569")
- **Amends:** [0041](0041-claude-taken-out.md)'s removal of the contract's tool tags

## Context

Issue #569: the engine's contract is JSON Schema already, so its rules
can be a pilot's own Claude's or ChatGPT's tools, and the assistant then
answers with the app's own rules. The server makes no model call (0041);
the MCP connector (0036) is the way in. The contract has 446 rules, most
of them plumbing; one tool a rule would not scale.

Measured on the connector's tool list (JSON, about 4 characters a token):
the 32 tools before this, 76,919 characters (~19,000 tokens); the 40
marked rules as a tool each, 37,492 (~9,400) more, and every rule so,
378,632 (~95,000); the two tools below, 2,265 (~570), whatever the
number of rules marked.

## Decision

- A rule a pilot's AI may ask says so in its contract file,
  `"x-assistant": true` (wingtip-contract-gen refuses any other value).
  40 are marked: weather minimums, cruising altitudes, reserves, the IFR
  alternate, oxygen, airspace entry, holds, wind, altitudes, glide, sun
  times and the like, each self-contained, its figures cited.
- `scripts/build/engine-tools.sh` writes
  `services/planner/app/generated/engine_rules.json` from
  `engine.schema.json`: each marked rule's description and input schema,
  its types written in. It is the `generators` table's `engine-tools`
  (scripts/areas.yml), so `regen-all.sh` and CI check it.
- Two connector tools (`app/mcp/rule_tools.py`), through the same
  sign-in, scope, rate limit and hints as the rest: `engine_rules` lists
  the rules with their sources, and with names gives their schemas;
  `engine_rule` checks an input against the rule's schema, asks the
  engine (`wingtip.engine.ask`) and answers its figures with the source.
  An unmarked name or a bad input is refused with what to do.
- The model reports the engine's answer; it estimates, ranks or reports,
  and never decides a rule.

## Consequences

- A new rule becomes a tool by its mark alone; the tool list does not grow.
- The phones: iOS's on-device model has five hand-made tools
  (`OnDevice/OnDeviceTools.swift`), kept to five for its small context;
  the marked set could reach it as one generic tool over Foundation
  Models' `DynamicGenerationSchema` and `Engine.callJSON`, which waits for
  the owner's word for the phones (0038). Android's app functions for
  the system's assistant (`ai/functions/WingtipFunctions.kt`) could take
  the same set, on the same word.
