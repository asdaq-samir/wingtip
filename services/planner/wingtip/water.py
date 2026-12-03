"""Where a route is over large water, out of an airplane's glide to dry
land: for FPL's Routes' way that keeps over land, at the owner's ask ("a
route to avoid large water bodies ... for engine failure emergency,
landing is feasible on a dry land", 2026-10-25).

The land and the large lakes are Natural Earth's at 1:50 million (public
domain: naturalearthdata.com), the Great Lakes, the big reservoirs and
the oceans among them, read once from the project's GitHub copy and kept
in data/raw/natural_earth. A point is water where it is off the land or on
a lake; "out of glide" where water runs on round it for more than the
airplane's still-air glide every way, which the engine works out from its
height over the water (glide_nm).
"""

from __future__ import annotations

import json
import logging
import threading
from pathlib import Path

import numpy as np
import requests
import shapely
from scipy import ndimage
from shapely.geometry import shape

from . import outside
from .atomic import atomic_path
from wingtip.engine import ask as engine

logger = logging.getLogger(__name__)

DIR = Path(__file__).resolve().parents[3] / "data" / "raw" / "natural_earth"
#: Natural Earth 5.1.2's own files, pinned, so a later release cannot
#: move the shore under a kept answer.
SOURCES = {
    "land": "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/v5.1.2/geojson/ne_50m_land.geojson",
    "lakes": "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/v5.1.2/geojson/ne_50m_lakes.geojson",
}
#: How fine water is read, deg: a twentieth of a degree, 3 nm north-south,
#: so a shore is never more than a sample off.
STEP_DEG = 0.05

_LOCK = threading.Lock()
_HELD: dict = {}
#: One point query on the shared land and lakes at a time. A prepared
#: shape builds its point index on its first query, with the GIL let go,
#: and GEOS builds it unguarded: two routes' options asked at once built
#: it twice over and freed it twice, which killed the planner with glibc's
#: "double free or corruption" (2026-12-03, two browser specs' route
#: options; GEOS's IndexedPointInAreaLocator in the dump). A query is a
#: few milliseconds, so taking turns costs next to nothing.
_ASKING = threading.Lock()


class WaterUnavailable(RuntimeError):
    """The land and lakes could not be had: the water is not read."""


def _read(name: str) -> object:
    path = DIR / f"ne_50m_{name}.geojson"
    if not path.exists():
        try:
            resp = outside.get(SOURCES[name], timeout=60)
            resp.raise_for_status()
        except requests.RequestException as err:
            raise WaterUnavailable(f"{name}: {err}") from err
        with atomic_path(path) as tmp:
            tmp.write_bytes(resp.content)
    features = json.loads(path.read_text())["features"]
    geometry = shapely.union_all([shape(f["geometry"]) for f in features])
    shapely.prepare(geometry)
    return geometry


def _shapes() -> tuple:
    with _LOCK:
        if "land" not in _HELD:
            _HELD["land"] = _read("land")
            _HELD["lakes"] = _read("lakes")
        return _HELD["land"], _HELD["lakes"]


def preload() -> None:
    """Read the land and lakes now, not on the first route's ask."""
    _shapes()


def is_water(lats: np.ndarray, lons: np.ndarray) -> np.ndarray:
    """Whether each point is on water: off the land, or on a large lake."""
    land, lakes = _shapes()
    with _ASKING:
        return ~shapely.contains_xy(land, lons, lats) | shapely.contains_xy(lakes, lons, lats)


def glide_nm(height_ft: float, speed_kt: float, glide_ratio: float | None) -> float:
    """How far from dry land an engine failure still reaches it, nm: the
    engine's still-air glide (motion/glide.rs glide_range) at the
    airplane's own `glide_ratio` (its profile's, from its POH's Section 3),
    the one the map's glide ring and the Nearest card use, from
    `height_ft` over the water at `speed_kt`. 14 CFR 91.205(b)(12) draws
    the same line, flotation gear for a flight for hire beyond power-off
    gliding distance from the shore. 0 where the engine gives no glide (too
    low or too slow to be flying, or no glide ratio in the airplane's
    profile -- none is assumed), so all the water is out of reach."""
    answer = engine("glide_range", altitude_ft=float(height_ft), speed_kt=float(speed_kt), ground_ft=0.0, glide_ratio=glide_ratio)
    return float(answer) if answer is not None else 0.0


def out_of_glide_samples(
    lat0: float, lon0: float, rows: int, cols: int, cell_deg: float, *, height_ft: float, speed_kt: float, glide_ratio: float | None = None
) -> np.ndarray:
    """The same grid read at every sample, `cell_deg` / STEP_DEG of them a
    cell each way (rows from the south, columns from the west): True where
    the sample is water out of glide of dry land. A cell on a shore is part
    in glide and part not, and a line along its shore side is in glide
    though the cell's share says otherwise; a line is judged by these.

    A WaterUnavailable where the land and lakes could not be had."""
    glide = glide_nm(height_ft, speed_kt, glide_ratio)
    per = max(1, int(round(cell_deg / STEP_DEG)))
    step = cell_deg / per
    lats = lat0 + (np.arange(rows * per) + 0.5) * step
    lons = lon0 + (np.arange(cols * per) + 0.5) * step
    lat_grid, lon_grid = np.meshgrid(lats, lons, indexing="ij")
    wet = is_water(lat_grid.ravel(), lon_grid.ravel()).reshape(lat_grid.shape)
    # Miles to the nearest dry sample, rows and columns at their own
    # scale (a degree of longitude is the cosine of the latitude's).
    mid = np.radians((lats[0] + lats[-1]) / 2)
    nm_row, nm_col = step * 60.0, step * 60.0 * max(0.2, float(np.cos(mid)))
    if wet.all():
        return np.ones_like(wet, dtype=bool)
    return ndimage.distance_transform_edt(wet, sampling=(nm_row, nm_col)) > glide
