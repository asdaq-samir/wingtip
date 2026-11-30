#!/usr/bin/env python3
"""Record what the browser specs ask of the stack beside the planner's routes (docs/CI.md, "No-stack specs").

    scripts/dev/record-stackless.py [--base http://localhost:8080] [--mail http://localhost:8025]

With no stack (E2E_NO_STACK=1, e2e/noStack.ts) a spec's page is answered
from files: the routes by record-route.py, and the rest by this, from the
live stack, signed in as the developer by the emailed link the way
auth.setup.ts does (Mailpit's API; MAILPIT_UI_AUTH from the main
checkout's .env):

  - apps/web/e2e/recorded/gateway.json: every GET of the gateway's document
    (services/gateway/openapi.json) with no {parameter} in its path, its
    status and answer, the developer's as a new account has them (no home
    base): who is signed in, the airplanes, the records. A write a spec
    makes goes into its own test's copy (e2e/fixtures/gateway.ts).
  - apps/web/e2e/recorded/map.json: the map's own asks of the planner, by
    path: the chart, the airplanes' profiles, the layers' ages, the Class B
    fields, and for a box over the specs' routes (the upper
    Midwest) the airports in view, the obstacles and the airspace volumes,
    answered for any box asked; recorded/airports-index.json.gz, the
    airports' index search reads; and recorded/streams.json, each stream
    (application/x-ndjson) a spec reads, by its path and query
    (`--stream "/detect/stream?dep=C81&dest=KDLH"`, kept with those before);
    `--post /approach/lesson '{...}'` a POST's answer by its path and body
    (recorded/posts.json); `--file /foreflight-pack/...zip` a file the planner
    sends (recorded/files); `--only` records those alone.

The chart's tiles, the ground's and the overlay tiles are fixtures, not
recordings (e2e/fixtures/mapLayers.ts). The session is written to
apps/web/e2e/.auth/developer.json too, for record-route.py.
"""

from __future__ import annotations

import argparse
import base64
import gzip
import http.cookiejar
import json
import os
import re
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WEB = ROOT / "apps/web/e2e"
DEVELOPER = "developer@example.com"
# The box the map's in-view asks are recorded for: C81 to KDLH, KMSP, KRFD and
# KMKE with room around (every recorded route but the one to KRNO, whose west
# the map then draws without airports).
BOX = {"south": 40.5, "west": -97.5, "north": 48.5, "east": -86.0}
# The gateway's GETs not recorded: a file, not JSON, or the developer's own tools.
SKIP = re.compile(r"^/api/(planner/|auth/magic-link|me/export|me/avatar|diagnostics|speed)")
# The airports' index's version (apps/web/src/lib/api/plannerAirports.ts's INDEX_VERSION).
INDEX = 5
MAP_ASKS = {
    "/chart": {},
    "/status": {},
    "/aircraft-profiles": {},
    "/map/ages": {},
    "/class-b": {},
    "/airports/in-view": {**BOX, "limit": 400},
    # At most two degrees each way (the planner's 422): around C81, where the specs tilt the map.
    "/terrain/obstacles": {"south": 41.3, "west": -89.1, "north": 43.3, "east": -87.1},
    "/airspace/volumes": {**BOX, "classes": ""},
}


class Session:
    def __init__(self, base: str, mail: str):
        self.base, self.mail = base, mail
        self.jar = http.cookiejar.CookieJar()
        self.open = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.jar)).open
        env = ROOT.parent / "wingtip/.env"
        auth = next((line.split("=", 1)[1].strip() for line in env.read_text().splitlines() if line.startswith("MAILPIT_UI_AUTH=")), "")
        auth = os.environ.get("MAILPIT_UI_AUTH", auth)
        self.mail_headers = {"Authorization": "Basic " + base64.b64encode(auth.encode()).decode()} if auth else {}

    def xsrf(self) -> str:
        return next((urllib.parse.unquote(c.value) for c in self.jar if c.name == "XSRF-TOKEN"), "")

    def ask(self, method: str, path: str, query: dict | None = None, body: object = None, form: dict | None = None):
        url = self.base + path + ("?" + urllib.parse.urlencode(query) if query else "")
        request = urllib.request.Request(url, method=method, headers={"X-XSRF-TOKEN": self.xsrf()})
        if body is not None:
            request.data = json.dumps(body).encode()
            request.add_header("Content-Type", "application/json")
        if form is not None:
            request.data = urllib.parse.urlencode(form).encode()
            request.add_header("Content-Type", "application/x-www-form-urlencoded")
        try:
            with self.open(request, timeout=300) as response:
                return response.status, unzipped(response.read())
        except urllib.error.HTTPError as error:
            return error.code, unzipped(error.read())

    def inbox(self) -> list[str]:
        query = urllib.parse.urlencode({"query": f'to:"{DEVELOPER}"'})
        request = urllib.request.Request(f"{self.mail}/api/v1/search?{query}", headers=self.mail_headers)
        with urllib.request.urlopen(request, timeout=30) as response:
            return [m["ID"] for m in json.load(response)["messages"]]

    def sign_in(self) -> None:
        self.ask("GET", "/api/me")  # the XSRF cookie
        before = set(self.inbox())
        status, text = self.ask("POST", "/api/auth/magic-link", body={"email": DEVELOPER})
        if status >= 300:
            raise SystemExit(f"a sign-in link: {status} {text[:200]}")
        for _ in range(60):
            fresh = [m for m in self.inbox() if m not in before]
            if fresh:
                break
            time.sleep(1)
        else:
            raise SystemExit("no sign-in email came")
        request = urllib.request.Request(f"{self.mail}/api/v1/message/{fresh[0]}", headers=self.mail_headers)
        with urllib.request.urlopen(request, timeout=30) as response:
            link = re.search(r"\S+/api/auth/magic-link/verify\?token=\S+", json.load(response)["Text"])
        token = urllib.parse.parse_qs(urllib.parse.urlsplit(link.group(0)).query)["token"][0]
        # A redirect to the dev page follows; the session's cookie is what is wanted.
        self.ask("POST", "/api/auth/magic-link/verify", form={"token": token})
        status, text = self.ask("GET", "/api/me")
        # The sign-in spends the XSRF cookie; record-route.py's writes need the new one.
        for _ in range(5):
            if self.xsrf():
                break
            status, text = self.ask("GET", "/api/me")
        if status != 200 or json.loads(text).get("email") != DEVELOPER:
            raise SystemExit(f"not signed in: {status} {text[:200]}")
        cookies = [{"name": c.name, "value": c.value, "domain": c.domain, "path": c.path} for c in self.jar]
        (WEB / ".auth").mkdir(exist_ok=True)
        (WEB / ".auth/developer.json").write_text(json.dumps({"cookies": cookies, "origins": []}))


def unzipped(raw: bytes) -> str:
    # The airports' index is sent gzipped as it is kept (Content-Encoding: gzip).
    return (gzip.decompress(raw) if raw[:2] == b"\x1f\x8b" else raw).decode()


def answer(status: int, text: str) -> dict:
    try:
        body = json.loads(text) if text else None
    except json.JSONDecodeError:
        body = text
    return {"status": status, "body": body}


def record_streams(session: Session, asked: list[str]) -> None:
    kept = WEB / "recorded/streams.json"
    streams = json.loads(kept.read_text()) if kept.exists() else {}
    for ask in asked:
        streams[ask] = session.ask("GET", "/api/planner" + ask)[1]
    kept.write_text(json.dumps(streams, indent=1, sort_keys=True) + "\n")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--base", default="http://localhost:8080")
    parser.add_argument("--mail", default=os.environ.get("MAILPIT_URL", "http://localhost:8025"))
    parser.add_argument("--stream", action="append", default=[], help="a stream's path and query past /api/planner")
    parser.add_argument(
        "--post", nargs=2, action="append", default=[], metavar=("PATH", "BODY"), help="a POST's path past /api/planner and its JSON body"
    )
    parser.add_argument("--file", action="append", default=[], help="a file the planner sends, by its path past /api/planner")
    parser.add_argument("--only", action="store_true", help="record the --stream, --post and --file asks alone")
    args = parser.parse_args()
    session = Session(args.base, args.mail)
    session.sign_in()
    # A new account's: no home base (auth.setup.ts's blankHomeBase).
    me = json.loads(session.ask("GET", "/api/me")[1])
    session.ask("PUT", "/api/me/contact", body={"phone": me.get("phone") or "", "homeBase": ""})

    if args.post or args.only:
        posts_file = WEB / "recorded/posts.json"
        posts = json.loads(posts_file.read_text()) if posts_file.exists() else {}
        for path, body in args.post:
            sent = json.loads(body)
            # Keyed as e2e/fixtures/mapLayers.ts's postKey: the path, then the body's JSON, keys in order.
            posts[f"{path} {json.dumps(sent, sort_keys=True, separators=(',', ':'), ensure_ascii=False)}"] = json.loads(
                session.ask("POST", "/api/planner" + path, body=sent)[1]
            )
        posts_file.write_text(json.dumps(posts, indent=1, sort_keys=True) + "\n")
    for path in args.file:
        url = f"{session.base}/api/planner{path}"
        request = urllib.request.Request(url, headers={"X-XSRF-TOKEN": session.xsrf()})
        with session.open(request, timeout=300) as response:
            files = WEB / "recorded/files"
            files.mkdir(exist_ok=True)
            (files / path[1:].replace("/", "__")).write_bytes(response.read())
    if args.only:
        record_streams(session, args.stream)
        return

    document = json.loads((ROOT / "services/gateway/openapi.json").read_text())
    gateway = {}
    for path, ops in sorted(document["paths"].items()):
        if "get" in ops and "{" not in path and not SKIP.match(path):
            gateway[path] = answer(*session.ask("GET", path))
    (WEB / "recorded/gateway.json").write_text(json.dumps(gateway, indent=1, sort_keys=True) + "\n")
    print(f"recorded {len(gateway)} gateway answers: " + ", ".join(f"{p} {a['status']}" for p, a in gateway.items()))

    layers = {}
    for path, query in MAP_ASKS.items():
        layers[path] = answer(*session.ask("GET", "/api/planner" + path, {k: v for k, v in query.items()}))
    # No key for Google's tiles, as CI's stack has none (the live stack's is a secret).
    layers["/map/google"] = {"status": 404, "body": {"detail": "No Google Maps key on this deployment."}}
    # No live traffic, as CI's stack reaches no outside host (adsb.lol): its 503.
    layers["/traffic"] = {"status": 503, "body": {"detail": "Traffic isn't available right now: adsb.lol has not answered for a minute."}}
    (WEB / "recorded/map.json").write_text(json.dumps(layers, separators=(",", ":"), sort_keys=True) + "\n")
    record_streams(session, args.stream)

    # The airports' index (search's), 1.7 MB as JSON: kept gzipped.
    index = session.ask("GET", "/api/planner/airports/index", {"v": INDEX})[1]
    (WEB / "recorded/airports-index.json.gz").write_bytes(gzip.compress(index.encode(), mtime=0))
    print(f"recorded {len(layers)} map answers: " + ", ".join(f"{p} {a['status']}" for p, a in layers.items()))


if __name__ == "__main__":
    main()
