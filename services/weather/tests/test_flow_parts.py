"""The flow layer's sources and how a frame is made of them (app.flow,
app.flow_parts, app.flow_awc, app.flow_dafs): AWC's GFA wind and cloud
read from answers recorded 2026-11-12 (tests/flow), the IFI's and GTG's
records found in their recorded .idx, a part held from the same cycle not
fetched again, a source down served from the last good copy, and NOMADS
in AWC's place once AWC's part is past its margin. No network."""

import json
from datetime import datetime, timedelta, timezone
from pathlib import Path

import numpy as np
import pytest
from wingtip import utc, weather_store

from app import flow, flow_awc, flow_dafs, flow_grid, flow_nomads, flow_parts, flow_store

HERE = Path(__file__).parent / "flow"
NOW = datetime(2026, 11, 12, 12, 40, tzinfo=timezone.utc)
LEVELS = {
    "wind": [{"id": "sfc", "ft": None, "isa_hpa": None}, {"id": "060", "ft": 6000.0, "isa_hpa": 812.0}],
    "icing": [{"id": "060", "ft": 6000.0, "isa_hpa": 812.0}],
    "turbulence": [{"id": "max", "ft": None, "isa_hpa": None}],
    "temperature_hpa": [850.0, 800.0],
    "flight_levels_from_ft": 18000.0,
}


@pytest.fixture(autouse=True)
def _fresh(monkeypatch):
    monkeypatch.setattr(flow_parts, "_GATES", flow_parts.gates())
    monkeypatch.setattr(flow_nomads, "NOT_UP", {})
    monkeypatch.setattr(flow_dafs, "_NOT_UP", {})


def _cell(lat: float, lon: float) -> tuple[int, int]:
    return int(round((flow_grid.NORTH - lat) / 0.25)), int(round((lon - flow_grid.WEST) / 0.25))


def _half_cell(lat: float, lon: float) -> tuple[int, int]:
    """A point's cell on the half grid AWC's points are put on (wind_half)."""
    step = flow_grid.HALF_STEP_DEG
    return int(round((flow_grid.NORTH - lat) / step)), int(round((lon - flow_grid.WEST) / step))


def test_awcs_wind_from_280_is_mostly_from_the_west():
    answer = json.loads((HERE / "gfa_wind_sfc.json").read_text())
    grids = flow_awc.wind_half(answer)
    # The recorded point at 36 N, 103 W: from 280 at 8 kt, so toward 100:
    # east 8 sin(80) = 7.88 kt, north -8 cos(80) = -1.39 kt.
    row, col = _half_cell(36.0, -103.0)
    assert grids["u"][row, col] == pytest.approx(7.88, abs=0.01)
    assert grids["v"][row, col] == pytest.approx(-1.39, abs=0.01)


def test_a_level_under_the_ground_is_nothing_not_calm():
    answer = {"features": [{"geometry": {"coordinates": [-105.0, 39.5]}, "properties": {"wdir": 999, "wspd": 0}}]}
    grids = flow_awc.wind_half(answer)
    assert np.isnan(grids["u"]).all()


def test_awcs_cloud_cover_and_tops_are_read_by_the_engine():
    answer = json.loads((HERE / "gfa_cldlayer.json").read_text())
    grids = flow_awc.cloud_grids(answer)
    # The first recorded point, "BKN010/TOP FL450/CI ABV", BKN: six eighths.
    lon, lat = answer["features"][0]["geometry"]["coordinates"]
    row, col = _cell(lat, lon)
    assert grids["cloud"][row, col] == pytest.approx(75.0)
    assert grids["tops"][row, col] == pytest.approx(45000.0)


def test_a_past_hour_is_its_own_analysis_and_a_later_one_the_latest_cycles():
    latest = NOW.replace(minute=0)
    assert flow_awc.cycle_for(latest - timedelta(hours=1), latest) == (latest - timedelta(hours=1), 0)
    assert flow_awc.cycle_for(latest + timedelta(hours=4), latest) == (latest, 4)
    assert flow_awc.cycle_for(latest + timedelta(hours=19), latest) is None


def test_the_idx_finds_each_level_by_its_metres_msl():
    ifi = flow_dafs.parse_index((HERE / "ifi.idx").read_text())
    # 3,000 ft is 914.4 m: the record after 762 m.
    start, end = flow_dafs.find(ifi, flow_dafs.ICING_VAR, 3000.0)
    assert start == 27061587 and end == 27158231 - 1
    gtg = flow_dafs.parse_index((HERE / "gtg.idx").read_text())
    # The GTG writes 6,000 ft as 1828 m, not 1828.8.
    assert flow_dafs.find(gtg, flow_dafs.TURBULENCE_VAR, 6000.0)[0] == 7478713
    assert flow_dafs.find(gtg, flow_dafs.TURBULENCE_MAX[0], None)[0] == 0
    assert flow_dafs.find(gtg, flow_dafs.TURBULENCE_VAR, 6500.0) is None


def _held_awc(cycle: datetime) -> dict:
    name = "flow-2026111214-wind-held"
    weather_store.write_blob(name, b"png", ".png")
    weather_store.write_array("flowwinds-held", np.zeros((2, 1, 2, 2), dtype=np.float16))
    numbers = {"array": "flowwinds-held", "fields": ["u", "v"], "levels": [{"id": "060", "ft": 6000.0}]}
    return {"key": {"cycle": utc.iso(cycle), "forecast_hour": 2}, "files": {"wind": name}, "numbers": numbers}


def test_an_awc_part_from_a_cycle_within_three_hours_is_not_fetched_again(monkeypatch):
    asked = []
    monkeypatch.setattr(flow_awc, "frame", lambda *a: asked.append(a))
    latest = NOW.replace(minute=0)
    held = _held_awc(latest - timedelta(hours=1))
    valid = latest + timedelta(hours=2)
    assert flow_parts.awc(valid, latest, LEVELS, held) is held
    assert asked == []
    # Three hours newer, it is.
    flow_parts.awc(valid, latest + timedelta(hours=2), LEVELS, held)
    assert len(asked) == 1


def test_awc_down_serves_the_last_good_copy_and_backs_off(monkeypatch):
    calls = []

    def down(*_):
        calls.append(1)
        raise flow_awc.AwcUnavailable("aviationweather.gov answered 503")

    monkeypatch.setattr(flow_awc, "frame", down)
    latest = NOW.replace(minute=0)
    held = _held_awc(latest - timedelta(hours=5))
    valid = latest + timedelta(hours=2)
    assert flow_parts.awc(valid, latest, LEVELS, held) is held
    assert flow_parts.backed_off("awc")
    # Backed off: the next fetch does not ask, and still serves the copy.
    assert flow_parts.awc(valid, latest, LEVELS, held) is held
    assert len(calls) == 1


def test_a_backoff_doubles_in_a_row_to_its_most_and_an_answer_ends_it(monkeypatch):
    monkeypatch.setattr(flow_parts.time, "time", lambda: 1000.0)
    for held_s in (300, 600, 1200, 2400, 3600, 3600):
        flow_parts._note("dafs", False)
        assert flow_parts.backed_off("dafs", 1000.0 + held_s - 1) and not flow_parts.backed_off("dafs", 1000.0 + held_s)
    flow_parts._note("dafs", True)
    flow_parts._note("dafs", False)
    assert flow_parts._GATES["dafs"].until == 1000.0 + 3600  # the longer hold already running is kept
    assert flow_parts._GATES["dafs"].failures == 1


def test_failures_on_three_threads_at_once_each_count():
    # The frames are made on three threads, and the counts were a dict read
    # then written again with no lock between: two failures could count once
    # (3,763 of 6,000 here, with threads switched as often as they can be).
    import sys
    import threading

    barrier = threading.Barrier(3)

    def fail():
        barrier.wait()
        for _ in range(2000):
            flow_parts._note("nomads", False)

    threads = [threading.Thread(target=fail) for _ in range(3)]
    interval = sys.getswitchinterval()
    sys.setswitchinterval(1e-6)
    try:
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join(10)
    finally:
        sys.setswitchinterval(interval)
    assert flow_parts._GATES["nomads"].failures == 6000


def test_noaas_wind_stands_in_once_awcs_is_past_its_margin(monkeypatch):
    latest = NOW.replace(minute=0)
    stale = _held_awc(latest - timedelta(hours=4))
    asked = {}

    def nomads_part(valid, now, held, fallback=False):
        asked["fallback"] = fallback
        weather_store.write_blob("flow-n-wind", b"png", ".png")
        return {
            "key": {"gfs": {"run": "2026-11-12T06:00:00Z", "forecast_hour": 8}, "hrrr": None, "fallback": fallback},
            "files": {"wind": "flow-n-wind"},
        }

    monkeypatch.setattr(flow_parts, "awc", lambda *a: stale)
    monkeypatch.setattr(flow_parts, "dafs", lambda *a: None)
    monkeypatch.setattr(flow_parts, "aloft", lambda *a, **k: None)
    monkeypatch.setattr(flow_nomads, "part", nomads_part)
    frame = flow._frame(latest + timedelta(hours=2), NOW, None, None, LEVELS)
    assert asked["fallback"] is True
    assert frame["sources"]["wind"] == "nomads" and frame["files"]["wind"] == "flow-n-wind"


def test_a_fresh_awc_part_is_drawn_over_noaas(monkeypatch):
    latest = NOW.replace(minute=0)
    fresh = _held_awc(latest)
    monkeypatch.setattr(flow_parts, "awc", lambda *a: fresh)
    monkeypatch.setattr(flow_parts, "dafs", lambda *a: None)
    monkeypatch.setattr(flow_parts, "aloft", lambda *a, **k: None)
    monkeypatch.setattr(flow_nomads, "part", lambda valid, now, held, fallback=False: None)
    frame = flow._frame(latest + timedelta(hours=2), NOW, None, latest, LEVELS)
    assert frame["sources"]["wind"] == "awc"


def test_awcs_wind_is_kept_as_numbers_at_each_level_of_an_altitude(monkeypatch):
    """The recorded surface answer stands for AWC's answer at 6,000 ft:
    the numbers hold its east and north parts on the half-degree grid,
    which the planner reads a route's winds from; the surface, no one
    altitude, is drawn but not kept."""
    answer = json.loads((HERE / "gfa_wind_sfc.json").read_text())
    monkeypatch.setattr(flow_awc, "_get", lambda path, params: answer if path == "wind" else None)
    latest = NOW.replace(minute=0)
    key, files, numbers = flow_awc.frame(latest, latest, LEVELS["wind"])
    assert set(files) == {"wind", "wind-060", "gust"}
    assert numbers["levels"] == [{"id": "060", "ft": 6000.0}]
    # The recorded point at 36 N, 103 W, from 280 at 8 kt, on the half grid.
    row, col = int(round((flow_grid.NORTH - 36.0) / 0.5)), int(round((-103.0 - flow_grid.WEST) / 0.5))
    assert numbers["u"][0][row, col] == pytest.approx(7.88, abs=0.01)
    assert numbers["v"][0][row, col] == pytest.approx(-1.39, abs=0.01)
    part = flow_parts._stored_part(
        latest,
        key,
        files,
        "c2026111212f00",
        flow_store.store_numbers(latest, "awc", "c2026111212f00", numbers["levels"], {"u": numbers["u"], "v": numbers["v"]}),
    )
    held = weather_store.read_array(part["numbers"]["array"])
    assert held.shape == (2, 1, flow_grid.HALF_ROWS, flow_grid.HALF_COLS) and held.dtype == np.float16
    assert float(held[0, 0, row, col]) == pytest.approx(7.88, abs=0.01)
    assert flow_store.stored(part)


def test_a_held_awc_part_without_numbers_is_fetched_again(monkeypatch):
    asked = []
    monkeypatch.setattr(flow_awc, "frame", lambda *a: asked.append(a))
    latest = NOW.replace(minute=0)
    held = {k: v for k, v in _held_awc(latest).items() if k != "numbers"}
    flow_parts.awc(latest + timedelta(hours=2), latest, LEVELS, held)
    assert len(asked) == 1
