"""The glide to shore the route options judge water by (wingtip.water):
the engine's still-air glide at the airplane's own glide ratio, and none
for an airplane whose profile gives no glide."""

import numpy as np
import pytest
from wingtip import water


def test_out_of_glide_is_the_water_beyond_a_glide_of_land():
    # A strip of water 0.5 degrees wide (30 nm) between land: its middle,
    # 15 nm from either shore, out of a 6 nm glide from 4,000 ft; its edges
    # in reach. Each cell's share of its samples out of glide, 0 to 1.
    def shares(far, rows=4, cols=10):
        per = far.shape[0] // rows
        return far.reshape(rows, per, cols, per).mean(axis=(1, 3))

    flat = water.is_water
    try:
        water.is_water = lambda lats, lons: (np.asarray(lons) > 1.0) & (np.asarray(lons) < 1.5)
        share = shares(water.out_of_glide_samples(0.0, 0.0, 4, 10, 0.25, height_ft=4000.0, speed_kt=110.0, glide_ratio=9.0))
        # Too slow to be flying (under the engine's 40 kt): no glide, all of it out of reach.
        stopped = shares(water.out_of_glide_samples(0.0, 0.0, 4, 10, 0.25, height_ft=4000.0, speed_kt=0.0, glide_ratio=9.0))
    finally:
        water.is_water = flat
    assert share[:, 0].max() == 0.0  # dry land
    assert share[:, 4].min() > 0.5 and share[:, 5].min() > 0.5  # the strait's middle
    assert share.max() <= 1.0
    assert stopped[:, 4].min() == 1.0 and stopped[:, 0].max() == 0.0


def test_the_glide_to_shore_is_the_engines_by_height():
    # The C172S POH's maximum glide, 9 to 1 (figure 3-1, the c172 profile's
    # glide.ratio): 9,000 ft forward for every 1,000 down, 5.9 nm from
    # 4,000 ft over the water, 3.7 nm from the 2,500 ft the grid's lowest
    # cruise is, none under the engine's 500 ft -- and none at all for an
    # airplane whose profile gives no glide, which is not assumed.
    ft_per_nm = 1852.0 / 0.3048
    assert water.glide_nm(4000.0, 110.0, 9.0) == pytest.approx(4 * 9000.0 / ft_per_nm)
    assert water.glide_nm(2500.0, 110.0, 9.0) == pytest.approx(2.5 * 9000.0 / ft_per_nm)
    assert water.glide_nm(400.0, 110.0, 9.0) == 0.0
    assert water.glide_nm(4000.0, 110.0, None) == 0.0


def test_the_land_is_asked_from_many_threads_at_once(monkeypatch):
    # Two route options asked at once each read the shared, prepared land
    # (is_water), whose point index GEOS builds unguarded on the first
    # query: unguarded, two threads built and freed it twice and the
    # planner died ("double free or corruption", 2026-12-03). Sixteen
    # threads released together on a fresh many-sided shape each round;
    # a crash here kills the run.
    import threading

    import shapely

    def coast():
        t = np.linspace(0.0, 2.0 * np.pi, 4000, endpoint=False)
        ring = 1.0 + 0.1 * np.sin(17.0 * t)
        shape = shapely.MultiPolygon([shapely.Polygon(np.c_[3.0 * k + ring * np.cos(t), ring * np.sin(t)]) for k in range(20)])
        shapely.prepare(shape)
        return shape

    rng = np.random.default_rng(1)
    lats, lons = rng.uniform(-2.0, 2.0, 2000), rng.uniform(-2.0, 60.0, 2000)
    for _ in range(20):
        monkeypatch.setattr(water, "_HELD", {"land": coast(), "lakes": coast()})
        go, answers = threading.Barrier(16), []

        def ask(go=go, answers=answers):
            go.wait()
            answers.append(water.is_water(lats, lons))

        threads = [threading.Thread(target=ask) for _ in range(16)]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        assert len(answers) == 16 and all((a == answers[0]).all() for a in answers)
