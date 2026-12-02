#!/usr/bin/env python3
"""Record the planner's and gateway's answers for the iPhone's UI tests (docs/NATIVE.md, "Recorded answers").

    scripts/dev/record-ios.py <xcodebuild log>... [--base URL]
    scripts/dev/record-ios.py --again [--base URL]

The UI tests launch the app with its servers' answers from
apps/ios/WingtipKit/Recorded (RecordedAnswers), and log each request
that had none as `recorded-miss: {json}`; run with the test runner's
TEST_RUNNER_RECORDED_FROM=http://127.0.0.1:8080, the app asks the live stack
for each miss instead, so one run walks a whole flow and logs every call.
This reads those lines from the logs given, asks the live stack's gateway
(signed out, as the tests run) each `/api/` call the same way, and writes
its body beside index.json with an entry that matches it: its method, its
path and the query members that say what is asked (an ident, a route), not
those that change run to run (a position, the map's box, a time). Each
entry names the generated model its body is (the planner's `API…`, the
gateway's `GW…`, from the services' OpenAPI documents), which
RecordedAnswersTests decodes it with. `--again` asks every recorded call
again, for a server whose answers changed shape. Chart tiles are not
recorded one by one: one real sectional tile (a `prefix` entry, kept as
it is) answers every tile address, so the chart covers Apple's map the
same on every run. Other sites are answered 404, as with no signal.
"""

from __future__ import annotations

import http.cookiejar
import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "apps/ios/WingtipKit/Recorded"
# The query members that say what is asked; the others (lat, lon, the box,
# depart, radius, limit) change with the device and the moment.
IDENTITY = {
    "airport",
    "airports",
    "ident",
    "dep",
    "dest",
    "stops",
    "q",
    "reporting",
    "procedure",
    "kind",
    "chart",
    "name",
    "aircraft",
    "fix",
    "via",
    "runway",
}


def schemas() -> list[tuple[re.Pattern, str, str, str]]:
    """(path pattern, method, prefix, model) for each operation answering a $ref."""
    found = []
    for doc, mount, prefix in (("services/planner/openapi.json", "/api/planner", "API"), ("services/gateway/openapi.json", "", "GW")):
        spec = json.loads((ROOT / doc).read_text())
        for path, ops in spec["paths"].items():
            served = mount + path[len("/api") :] if mount else path
            pattern = re.compile("^" + re.sub(r"\\\{[^}]*\\\}", "[^/]+", re.escape(served)) + "$")
            for method, op in ops.items():
                content = op.get("responses", {}).get("200", {}).get("content", {})
                ref = next((c.get("schema", {}).get("$ref") for c in content.values()), None)
                found.append((pattern, method.upper(), prefix, ref.rsplit("/", 1)[1] if ref else ""))
    return found


def name_of(method: str, path: str, query: dict) -> str:
    """The body's file: the call's words, and a picture's own extension."""
    stem, ext = (path.rsplit(".", 1)[0], "." + path.rsplit(".", 1)[1]) if re.search(r"\.(png|jpg|jpeg|pdf)$", path) else (path, ".json")
    words = [method.lower(), *[p for p in stem.split("/") if p and p != "api"], *[f"{k}-{query[k]}" for k in sorted(query)]]
    return re.sub(r"[^A-Za-z0-9-]+", "-", "_".join(words))[:120] + ext


class Stack:
    def __init__(self, base: str):
        self.base = base
        self.jar = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.jar))

    def ask(self, method: str, path: str, query: str | None, body: str | None) -> tuple[int, str, bytes]:
        headers = {}
        if method != "GET":
            self.opener.open(f"{self.base}/api/me", timeout=60).read()
            headers["X-XSRF-TOKEN"] = next((c.value for c in self.jar if c.name == "XSRF-TOKEN"), "")
            headers["Content-Type"] = "application/json"
        url = f"{self.base}{path}" + (f"?{query}" if query else "")
        request = urllib.request.Request(url, method=method, headers=headers, data=body.encode() if body else None)
        try:
            with self.opener.open(request, timeout=300) as response:
                return response.status, response.headers.get("Content-Type", "application/json"), response.read()
        except urllib.error.HTTPError as error:
            return error.code, error.headers.get("Content-Type", "application/json"), error.read()


def record(stack: Stack, misses: list[dict], index: list[dict]) -> list[dict]:
    models = schemas()
    for miss in misses:
        method, path, query = miss["method"], miss["path"], miss.get("query")
        asked = dict(urllib.parse.parse_qsl(query or "", keep_blank_values=True))
        match = {k: v for k, v in asked.items() if k in IDENTITY}
        status, kind, data = stack.ask(method, path, query, miss.get("body"))
        model = next((f"{prefix}{name}" for pattern, verb, prefix, name in models if verb == method and pattern.match(path) and name), None)
        entry = {"method": method, "path": path, "status": status, "contentType": kind.split(";")[0]}
        if match:
            entry["query"] = match
        if data:
            entry["body"] = name_of(method, path, match)
            (OUT / entry["body"]).write_bytes(data)
        if model and status == 200 and "json" in kind:
            entry["type"] = model
        entry["asked"] = {"query": query, "body": miss.get("body")}
        index = [e for e in index if (e["method"], e["path"], e.get("query")) != (method, path, entry.get("query"))]
        index.append(entry)
        print(f"recorded {method} {path} {match or ''}: {status}, {len(data)} bytes, {model or 'untyped'}")
    # The most particular first: an entry naming more of the query wins.
    return sorted(index, key=lambda e: (e["path"], e["method"], -len(e.get("query") or {}), json.dumps(e.get("query"), sort_keys=True)))


def main(argv: list[str]) -> None:
    base = "http://127.0.0.1:8080"
    if "--base" in argv:
        base = argv[argv.index("--base") + 1]
        del argv[argv.index("--base") : argv.index("--base") + 2]
    OUT.mkdir(parents=True, exist_ok=True)
    index_file = OUT / "index.json"
    index = json.loads(index_file.read_text()) if index_file.exists() else []
    if argv == ["--again"]:
        # A prefix entry (the chart's one tile) is no call of its own to ask again.
        misses = [{"method": e["method"], "path": e["path"], **e.get("asked", {})} for e in index if not e.get("prefix")]
    elif argv:
        seen: dict[str, dict] = {}
        for log in argv:
            for line in Path(log).read_text(errors="replace").splitlines():
                if "recorded-miss: {" not in line:
                    continue
                miss = json.loads(line.split("recorded-miss: ", 1)[1])
                if not miss.get("quiet") and "answered" not in miss:
                    seen.setdefault(json.dumps(miss, sort_keys=True), miss)
        misses = list(seen.values())
    else:
        raise SystemExit(__doc__)
    index = record(Stack(base), misses, index)
    index_file.write_text(json.dumps(index, indent=1, sort_keys=True) + "\n")
    print(f"{len(index)} answers in {index_file.relative_to(ROOT)}")


if __name__ == "__main__":
    main(sys.argv[1:])
