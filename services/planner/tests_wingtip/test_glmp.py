"""wingtip.glmp: the NWS's Gridded LAMP as the weather service stores it
(services/weather/app/glmp.py, whose tests read the GRIB2 files): the
National Blend of Models' Lambert conformal grid (R 6,371,200 m, 2,539.703
m cells) cut to four points by three from 42.30 N 88.10 W, round Campbell
Airport (C81), valid 2026-10-10 21:00Z, the values written here."""

from datetime import datetime, timezone

import numpy as np
import pytest
from pyproj import Proj

from wingtip import glmp, weather_store

FIRST = (42.30, -88.10)
DX = 2539.703
PROJ = "+proj=lcc +lon_0=265 +lat_0=25 +lat_1=25 +lat_2=25 +R=6371200 +units=m +no_defs"
NOW = datetime(2026, 10, 10, 22, 40, tzinfo=timezone.utc)
ISSUED = datetime(2026, 10, 10, 21, 30, tzinfo=timezone.utc).timestamp()


def _store(ceiling_m, visibility_m=16128.0) -> None:
    """One issue stored as the service stores it: each field's grid, its
    values south and west first."""
    x0, y0 = Proj(PROJ)(FIRST[1], FIRST[0])
    grids = {}
    for field, values in (("cig", ceiling_m), ("vis", visibility_m)):
        array = np.broadcast_to(np.asarray(values, dtype=np.float32), (3, 4)).copy()
        name = f"glmp-{field}-2026101021"
        weather_store.write_array(name, array)
        grids[field] = {
            "x0": x0,
            "dx": DX,
            "y0": y0,
            "dy": DX,
            "nx": 4,
            "ny": 3,
            "proj": PROJ,
            "valid": "2026-10-10T21:00:00Z",
            "array": name,
        }
    # Served while it is one of the last three issues posted.
    weather_store.write("glmp", grids, fetched_at=ISSUED + 300, until=ISSUED + 3 * 3600 + 300, meta={"issued": "2026-10-10T21:30:00Z"})


@pytest.fixture(autouse=True)
def _nothing_held(monkeypatch):
    monkeypatch.setattr(glmp, "_HELD", {})


def test_off_the_grid_is_nothing():
    _store(457.2)
    assert glmp.at(46.8421, -92.1936, now=NOW) is None


def test_the_flight_category_is_the_engines():
    # Each AIM 7-1-7 bound is the engine's test (wingtip_engine::weather::metar).
    assert glmp.flight_category(999, 10) == "IFR"
