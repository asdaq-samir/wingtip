#!/usr/bin/env python3
"""Record a route's planner answers for the browser specs (docs/CI.md, "Recorded planner answers").

    scripts/dev/record-route.py C81+KUGN+KPWK [--brief] [--course-only] [--base URL]

The route is its departure, its stops and its destination, joined by "+".
It asks the live stack's gateway, signed in as the developer (the session
the browser specs' setup saved in apps/web/e2e/.auth), the way the page does
(the same paths, the aircraft c172, the chart cycle of e2e/test.ts) and
writes apps/web/e2e/recorded/routes/<key>.json: the course, the checkpoints,
the nav log as sent (a stream), the briefing, the route options, the stops
along, the checkpoint notes and, with --brief, the ranked NOTAMs and the
departure window. The times the answers depend on are NOON's: `depart` is
e2e/test.ts's NOON on every ask that takes one, so a plan recorded on any
day reads as the page's day. A nav log that needs a fuel stop is followed by
the route through that stop, as the page plans it next, and each field of
the route goes into recorded/airports.json; `--fields KDLH` adds a field's NOTAMs,
photos and services (its card's asks) and `--search "q=madison&fixes=true"` a search
(recorded/searches.json); `--ask "/stops/near?lat=42.3&lon=-88.05&nm=25"` any other\nanswer by its path and query as the page sends them (recorded/asks.json), and
`--sent "GET /course?dep=KUGN&dest=KZZZ&c=11-26-2026"` an answer as it was sent, its status
and type with it, for an error or a stream the other tables cannot hold (recorded/sent.json). Then
`scripts/dev/record-route.py --index` writes the typed list of recordings
(apps/web/e2e/fixtures/routeRecordings.ts) from the folder.
"""

from __future__ import annotations

import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WEB = ROOT / "apps/web/e2e"
OUT = WEB / "recorded/routes"
NOON = "2026-11-27T12:00:00Z"
CYCLE = "11-26-2026"


def key_of(points: list[str]) -> str:
    return "_".join(re.sub(r"[^A-Za-z0-9.-]", "-", p) for p in points)


class Gateway:
    def __init__(self, base: str):
        self.base = base
        cookies = json.loads((WEB / ".auth/developer.json").read_text())["cookies"]
        self.cookie = "; ".join(f"{c['name']}={c['value']}" for c in cookies)
        self.xsrf = next(c["value"] for c in cookies if c["name"] == "XSRF-TOKEN")

    def ask(self, path: str, query: dict | None = None, body: dict | None = None) -> str:
        url = f"{self.base}/api/planner{path}"
        if query:
            url += "?" + urllib.parse.urlencode({k: v for k, v in query.items() if v is not None}, quote_via=urllib.parse.quote)
        request = urllib.request.Request(url, headers={"Cookie": self.cookie, "X-XSRF-TOKEN": self.xsrf})
        if body is not None:
            request.data = json.dumps(body).encode()
            request.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(request, timeout=300) as response:
                return response.read().decode()
        except urllib.error.HTTPError as error:
            raise SystemExit(f"{url}: {error.code} {error.read()[:200]!r}")


def record(gateway: Gateway, points: list[str], brief: bool, course_only: bool = False) -> list[list[str]]:
    dep, stops, dest = points[0], points[1:-1], points[-1]
    route = {"dep": dep, "dest": dest, "stops": ",".join(stops) or None}
    bundle: dict = {}
    bundle["course"] = json.loads(gateway.ask("/course", {**route, "c": CYCLE}))
    if course_only:  # a spec that never asks past the course (it aborts the rest)
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / f"{key_of(points)}.json").write_text(json.dumps(bundle, separators=(",", ":")) + "\n")
        print(f"recorded {'+'.join(points)}: the course alone")
        return []
    bundle["checkpoints"] = json.loads(gateway.ask("/checkpoints", {**route, "c": CYCLE}))
    navlog = gateway.ask("/navlog", {**route, "aircraft": "c172", "checkpoints": "true", "wind_runways": "true", "depart": NOON})
    bundle["navlog"] = navlog
    lines = [json.loads(line) for line in navlog.splitlines() if line.strip()]
    totals = next((line["totals"] for line in reversed(lines) if line.get("type") == "done"), {})
    ete = totals.get("ete_min")
    bundle["briefing"] = json.loads(gateway.ask("/briefing", {**route, "depart": NOON, "ete_min": ete}))
    bundle["routeOptions"] = json.loads(gateway.ask("/route-options", {**route, "aircraft": "c172", "altitude_ft": 6500, "depart": NOON}))
    bundle["stopsAlong"] = json.loads(gateway.ask("/stops/along", {"dep": dep, "dest": dest, "stops": ",".join(stops)}))
    bundle["notes"] = json.loads(
        gateway.ask("/checkpoint-notes/route", body={"departure_ident": dep, "destination_ident": dest, "stops": stops})
    )
    if brief:
        bundle["notams"] = json.loads(
            gateway.ask("/notams/ranked", body={"dep": dep, "dest": dest, "stops": stops, "depart": NOON, "ete_min": ete})
        )
        bundle["window"] = json.loads(
            gateway.ask(
                "/departure-window",
                body={"dep": dep, "dest": dest, "stops": ",".join(stops), "aircraft": "c172", "day": NOON[:10], "hours": 12},
            )
        )
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / f"{key_of(points)}.json").write_text(json.dumps(bundle, separators=(",", ":")) + "\n")
    print(f"recorded {'+'.join(points)}: ete {ete} min, {len(navlog)} bytes of nav log")
    more: list[list[str]] = []
    for hop in totals.get("fuel_stops", []):
        if not stops and hop.get("stops"):
            more.append([dep, hop["stops"][0]["ident"], dest])
    return more


def fields(gateway: Gateway, idents: list[str], more: bool = False):
    """Each field's answer, and with `more` its NOTAMs, photos and services (a card's own asks)."""
    path = WEB / "recorded/airports.json"
    have = json.loads(path.read_text()) if path.exists() else {}
    for ident in idents:
        entry = have.setdefault(ident, {})
        if "missing" in entry:
            continue
        try:
            if "field" not in entry and "missing" not in entry:
                entry["field"] = json.loads(gateway.ask(f"/airport/{urllib.parse.quote(ident, safe='')}"))
            for part in ("notams", "photos", "services") if more and "field" in entry else ():
                if part not in entry:
                    entry[part] = json.loads(gateway.ask(f"/airport/{urllib.parse.quote(ident, safe='')}/{part}"))
        except SystemExit as gone:
            # A place the planner has no airport for (a waypoint, a pilot's own point): its 404, as it answers.
            print(f"no field {ident}: {gone}")
            have[ident] = {"missing": f"No US airport goes by '{ident}'."}
    path.write_text(json.dumps(dict(sorted(have.items())), separators=(",", ":")) + "\n")


def search(gateway: Gateway, asks: list[str]):
    """Each search's answer, by its query string as the page asks it (recorded/searches.json)."""
    path = WEB / "recorded/searches.json"
    have = json.loads(path.read_text()) if path.exists() else {}
    for ask in asks:
        if ask not in have:
            have[ask] = json.loads(gateway.ask(f"/airports/search?{ask}"))
    path.write_text(json.dumps(dict(sorted(have.items())), separators=(",", ":")) + "\n")


def asks(gateway: Gateway, urls: list[str]):
    """Any other answer by its path and query as the page sends them (recorded/asks.json)."""
    path = WEB / "recorded/asks.json"
    have = json.loads(path.read_text()) if path.exists() else {}
    for url in urls:
        if url not in have:
            have[url] = json.loads(gateway.ask(url))
    path.write_text(json.dumps(dict(sorted(have.items())), separators=(",", ":")) + "\n")


def sent(gateway: Gateway, asks: list[str]):
    """Answers as the planner sent them, whatever their status (recorded/sent.json):
    each ask "GET /path?query" or "POST /path {json body}" as the page sends it,
    kept with its status, its content type and its body as text. For what
    the other tables cannot hold: the planner's own errors (an ident it does
    not know, a field abroad) and a nav log asked with more than its route
    (a procedure flown)."""
    path = WEB / "recorded/sent.json"
    have = json.loads(path.read_text()) if path.exists() else {}
    for ask in asks:
        method, rest = ask.split(" ", 1)
        target, _, body = rest.partition(" ")
        request = urllib.request.Request(
            f"{gateway.base}/api/planner{target}", method=method, headers={"Cookie": gateway.cookie, "X-XSRF-TOKEN": gateway.xsrf}
        )
        if body:
            request.data = body.encode()
            request.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(request, timeout=300) as response:
                status, kind, text = response.status, response.headers.get("Content-Type", ""), response.read().decode()
        except urllib.error.HTTPError as error:
            status, kind, text = error.code, error.headers.get("Content-Type", ""), error.read().decode()
        have[ask] = {"status": status, "type": kind.split(";")[0], "body": text}
        print(f"recorded {ask[:80]}: {status}")
    path.write_text(json.dumps(dict(sorted(have.items())), separators=(",", ":")) + "\n")


def index():
    names = sorted(p.stem for p in OUT.glob("*.json"))
    lines = [
        "/* Generated by scripts/dev/record-route.py --index: each recorded route, checked against the planner's document in planner.ts. */",
        "export type RouteRecordings = {",
        *[f'  "{n}": typeof import("../recorded/routes/{n}.json");' for n in names],
        "};",
        "",
    ]
    (WEB / "fixtures/routeRecordings.ts").write_text("\n".join(lines))


def main():
    args = sys.argv[1:]
    if "--index" in args:
        return index()
    base = args[args.index("--base") + 1] if "--base" in args else "http://localhost:8080"
    brief = "--brief" in args
    course_only = "--course-only" in args
    if "--fields" in args:  # --fields KDLH KMSN: fields with their NOTAMs, photos and services
        fields(Gateway(base), [a for a in args if not a.startswith("--") and a != base], more=True)
        return
    if "--ask" in args:  # --ask "/stops/near?lat=42.3&lon=-88.05&nm=25" ...
        asks(Gateway(base), [a for a in args if a.startswith("/")])
        return
    if "--sent" in args:  # --sent "GET /course?dep=KUGN&dest=KZZZ" 'POST /checkpoint-notes/route {...}' ...
        sent(Gateway(base), [a for a in args if a.startswith(("GET ", "POST "))])
        return
    if "--search" in args:  # --search "q=madison&fixes=true" ...
        search(Gateway(base), [a for a in args if "=" in a])
        return
    routes = [a.split("+") for a in args if "+" in a]
    gateway = Gateway(base)
    todo = list(routes)
    seen: set[str] = set()
    while todo:
        points = todo.pop(0)
        if key_of(points) in seen:
            continue
        seen.add(key_of(points))
        todo += record(gateway, points, brief, course_only)
        fields(gateway, points)
    index()


main()
