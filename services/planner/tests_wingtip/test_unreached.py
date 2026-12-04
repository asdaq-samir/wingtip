"""A host that cannot be reached is held for every session (wingtip.outside's
_HeldHosts), so a plan's points and tiles fail at once rather than each
waiting out its own tries: offline, a route's checkpoints asked the terrain
tiles' bucket 139 times and never answered (run 47277037047)."""

import time
from datetime import timedelta

import pytest
import requests
from requests.adapters import HTTPAdapter
from urllib3.exceptions import MaxRetryError, NewConnectionError

from wingtip import elevation, elevation_sources, outside


def _no_host(request):
    reason = NewConnectionError(None, f"Failed to resolve '{request.url}'")
    raise requests.ConnectionError(MaxRetryError(None, request.url, reason=reason), request=request)


@pytest.fixture
def asked(monkeypatch):
    """Every request that reached the network, none answered: no way out."""
    sent = []

    def send(self, request, *args, **kwargs):
        sent.append(request.url)
        _no_host(request)

    monkeypatch.setattr(HTTPAdapter, "send", send)
    monkeypatch.setattr(outside._HeldHosts, "_breakers", {})
    return sent


def test_epqs_unreached_is_asked_once_for_a_whole_plans_points(asked):
    points = [(42.0 + i / 100, -88.0) for i in range(40)]
    started = time.monotonic()
    with pytest.raises(RuntimeError, match="EPQS"):
        elevation_sources.fetch_many(points, max_workers=1)
    # One ask and no back-off: every other point found the host held.
    # Before, three tries a point with 2 s and 4 s between, then again.
    assert len(asked) == 1
    assert time.monotonic() - started < 2


def test_the_terrain_tiles_unreached_are_asked_once_for_every_tile(tmp_path, monkeypatch, asked):
    monkeypatch.setattr(elevation, "TERRAIN_TILE_DIR", tmp_path)
    monkeypatch.setattr(elevation, "_TERRAIN_TILES", {})
    # Points a tile apart and more, each its own tile at zoom 12.
    keys = [(42.0 + i / 10, -88.0 - i / 10) for i in range(12)]
    assert elevation._from_terrain_tiles(keys) == {}
    assert len(asked) == 1


def test_a_held_host_is_a_failed_request_to_its_callers(tmp_path, monkeypatch, asked):
    monkeypatch.setattr(elevation, "TERRAIN_TILE_DIR", tmp_path)
    monkeypatch.setattr(elevation, "_TERRAIN_TILES", {})
    for _ in range(2):
        with pytest.raises(requests.RequestException):
            elevation.ground_m(30.0, -120.0)
    assert len(asked) == 1


def test_another_host_is_still_asked(asked):
    session = outside.session(retries=False)
    for url in ("https://a.example/x", "https://b.example/x"):
        with pytest.raises(outside.SourceUnreached):
            session.get(url, timeout=1)
    assert asked == ["https://a.example/x", "https://b.example/x"]


def test_a_connection_dropped_mid_answer_holds_nothing(monkeypatch):
    def dropped(self, request, *args, **kwargs):
        raise requests.ConnectionError("Connection aborted.", request=request)

    monkeypatch.setattr(HTTPAdapter, "send", dropped)
    monkeypatch.setattr(outside._HeldHosts, "_breakers", {})
    with pytest.raises(requests.ConnectionError) as err:
        outside.session(retries=False).get("https://a.example/x", timeout=1)
    assert not isinstance(err.value, outside.SourceUnreached)
    assert outside._HeldHosts.breaker("a.example").current_state == "closed"


def test_a_held_host_is_asked_again_once_its_hold_ends(asked):
    with pytest.raises(outside.SourceUnreached):
        outside.session(retries=False).get("https://a.example/x", timeout=1)
    breaker = outside._HeldHosts.breaker("a.example")
    assert breaker.current_state == "open"
    # The hold's minute over: the breaker lets one ask through, which is a real one.
    breaker._state_storage.opened_at -= timedelta(seconds=outside.UNREACHED_HOLD_S + 1)
    with pytest.raises(outside.SourceUnreached):
        outside.session(retries=False).get("https://a.example/x", timeout=1)
    assert asked == ["https://a.example/x", "https://a.example/x"]


def test_an_http_error_or_a_read_timeout_holds_nothing(monkeypatch):
    monkeypatch.setattr(outside._HeldHosts, "_breakers", {})
    monkeypatch.setattr(HTTPAdapter, "send", lambda self, request, *a, **k: (_ for _ in ()).throw(requests.ReadTimeout(request=request)))
    with pytest.raises(requests.ReadTimeout):
        outside.session(retries=False).get("https://a.example/x", timeout=1)
    assert outside._HeldHosts.breaker("a.example").current_state == "closed"
