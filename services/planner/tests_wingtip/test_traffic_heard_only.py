"""wingtip.traffic.history: a recording heard first already in the air with
no end known is said as where the airplane was last heard, not listed as a
flight with a replay (N237AK, 2026-11-28); and when OpenSky is asked again."""

import datetime as dt
import time

from wingtip import airports, traffic
from wingtip.traffic import opensky_api

from .test_traffic_past import LACONIA, _fly, _nearest, _trace_of
from .traffic_world import stand_in
from .traffic_world import adsbx_fixture, clock_fixture  # noqa: F401 -- the fixtures, by the names the runner gives them

BASE = 1791676800.0  # 2026-10-11 00:00 UTC
TODAY = dt.date(2026, 10, 11)


def _history(monkeypatch, rows, now):
    stand_in(monkeypatch, "_trace", lambda hex_id: _trace_of(BASE, rows))
    stand_in(monkeypatch, "_day_trace", lambda hex_id, day: None)
    monkeypatch.setattr(airports, "nearest", _nearest)
    monkeypatch.setattr(airports, "nearest_abroad", lambda lat, lon, limit=3: [])
    monkeypatch.setattr(time, "time", lambda: BASE + now)
    return traffic.history("a2228b", today=TODAY)


def test_a_recording_with_no_end_known_is_last_heard_not_a_flight(clock, monkeypatch):
    lwm, lci = (42.72, -71.12), (43.57, -71.42)
    # A flight LWM to LCI, then four minutes heard high between the fields, still heard now.
    real = _fly(3600, 3600 + 40 * 60, lwm, lci, 600, 4500, 10)
    cruise = [[6 * 3600 + i * 60, 43.10 + i * 0.01, -71.30, 37350, 480, 125, 0, 0] for i in range(5)]
    found = _history(monkeypatch, real + cruise, 6 * 3600 + 5 * 60)
    assert [f["origin"]["ident"] for f in found["flights"]] == ["LWM"]
    heard = found["last_heard"]
    assert heard["t"] == BASE + 6 * 3600 + 4 * 60 and heard["alt_ft"] == 37350
    # The field nearest it, however far: LCI 40 nm off.
    assert heard["near"] == {"ident": "LCI", "name": LACONIA["name"], "city": "Laconia", "distance_nm": 40.0}


def test_a_flight_with_an_end_seen_is_kept_and_an_older_recording_is_not_said(clock, monkeypatch):
    lwm, lci = (42.72, -71.12), (43.57, -71.42)
    cruise = [[3600 + i * 60, 43.10 + i * 0.01, -71.30, 9000, 150, 10, 0, 0] for i in range(5)]
    real = _fly(6 * 3600, 6 * 3600 + 40 * 60, lwm, lci, 600, 4500, 10)
    found = _history(monkeypatch, cruise + real, 8 * 3600)
    assert [(f["origin"]["ident"], f["destination"]["ident"]) for f in found["flights"]] == [("LWM", "LCI")]
    assert found["last_heard"] is None


def test_opensky_says_when_it_is_asked_again():
    gate = opensky_api._BUDGET["flights"]
    gate.until = opensky_api._clock() + 120
    try:
        assert abs(opensky_api.again_at() - (time.time() + 120)) < 2
    finally:
        gate.until = -float("inf")
    assert opensky_api.again_at() is None
    gate.counted(opensky_api.RESERVE - 1, opensky_api._today())
    try:
        midnight = dt.datetime.combine(opensky_api._today() + dt.timedelta(days=1), dt.time(), dt.timezone.utc).timestamp()
        assert opensky_api.again_at() == midnight
    finally:
        gate.left = None


def test_a_card_on_an_airplane_whose_trace_has_gone_quiet_watches_it(clock, monkeypatch):
    """N237AK's trace two minutes old, ADS-B Exchange hearing it at FL373:
    its card open, it is asked for by its address, so the map's poll has it."""
    asked = []
    stand_in(monkeypatch, "_watch", asked.append)
    rows = [[0.0, 35.8, -88.2, 37350, 480, 125, 0, 0], [60.0, 35.79, -88.1, 37350, 480, 125, 0, 0]]
    stand_in(monkeypatch, "_trace", lambda hex_id: _trace_of(BASE, rows))
    stand_in(monkeypatch, "_wall", lambda: BASE + 60 + 30)
    traffic.flight("a2228b")
    assert asked == []
    stand_in(monkeypatch, "_wall", lambda: BASE + 60 + 600)
    assert traffic.flight("a2228b")["trail"]
    assert asked == ["a2228b"]
