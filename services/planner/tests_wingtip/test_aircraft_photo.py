"""An airplane's photo from Planespotters.net (wingtip.aircraft_photo), its
API stubbed with an answer in its documented shape
(planespotters.net/photo/api): the URLs passed on unchanged with the
photographer and the link, asked only with a contact set, the registration
after the address (hedged), kept a day in the live store."""

import threading
import time

import pytest
import requests

from wingtip import aircraft_photo, kept_answers, ratelimit
from wingtip.config import get_settings

ANSWER = {
    "photos": [
        {
            "id": "000001",
            "thumbnail": {
                "src": "https://cdn.planespotters.net/33130/n654fl_PlanespottersNet_000001_t.jpg",
                "size": {"width": 200, "height": 133},
            },
            "thumbnail_large": {
                "src": "https://cdn.planespotters.net/33130/n654fl_PlanespottersNet_000001_280.jpg",
                "size": {"width": 420, "height": 280},
            },
            "link": "https://www.planespotters.net/photo/000001/n654fl-private-piper-pa-28-140",
            "photographer": "A Spotter",
        }
    ]
}


class Resp:
    def __init__(self, body, status=200, headers=None):
        self.body, self.status_code, self.headers = body, status, headers or {}

    def raise_for_status(self):
        if self.status_code >= 400:
            raise requests.HTTPError(str(self.status_code))

    def json(self):
        return self.body


@pytest.fixture
def asked(monkeypatch):
    monkeypatch.setenv("PLANESPOTTERS_CONTACT", "https://example.org/contact")
    get_settings.cache_clear()
    calls = []

    def get(url, headers, timeout):
        calls.append((url, headers["User-Agent"]))
        return Resp(ANSWER if url.endswith("/reg/N654FL") else {"photos": []})

    monkeypatch.setattr(aircraft_photo.outside, "once_get", get)
    monkeypatch.setattr(aircraft_photo, "_SOURCE", ratelimit.Gate())
    yield calls
    get_settings.cache_clear()


def test_the_photo_with_its_photographer_and_link_its_urls_unchanged(asked):
    found = aircraft_photo.photo("a89c1e", "N654FL")
    assert found["thumbnail_large"] == ANSWER["photos"][0]["thumbnail_large"]["src"]
    assert (found["photographer"], found["link"], found["width"]) == ("A Spotter", ANSWER["photos"][0]["link"], 420)
    # By its address and its registration, naming us with a contact.
    assert sorted(u.rsplit("/", 2)[-2] for u, _ in asked) == ["hex", "reg"]
    assert asked[0][1] == "wingtip-maps/0.1 (+https://example.org/contact)"
    # Kept a day in the live store: asked once, a restart too.
    aircraft_photo.photo("a89c1e", "N654FL")
    kept_answers.reset()
    assert aircraft_photo.photo("a89c1e", "N654FL") == found
    assert len(asked) == 2


def test_the_registration_is_asked_only_once_the_address_is_slow_and_its_photo_wins_then(asked, monkeypatch):
    """Round 4's audit: a cold card waited for the address's 5 s before its
    registration was asked; round 5's: both at once doubled every card's
    requests. The address alone while it answers within HEDGE_S."""
    monkeypatch.setattr(aircraft_photo, "HEDGE_S", 0.2)
    slow = threading.Event()

    def get(url, headers, timeout):
        asked.append((url, headers["User-Agent"]))
        if url.endswith("/hex/a89c1e"):
            slow.wait(2)  # the address hanging: not waited for
        return Resp(ANSWER if url.endswith("/reg/N654FL") else {"photos": []})

    monkeypatch.setattr(aircraft_photo.outside, "once_get", get)
    started = time.monotonic()
    assert aircraft_photo.photo("a89c1e", "N654FL")["photographer"] == "A Spotter"
    assert time.monotonic() - started < 1.5
    assert [u.rsplit("/", 2)[-2] for u, _ in asked] == ["hex", "reg"]
    slow.set()


def test_an_address_answering_in_time_is_the_one_ask(asked, monkeypatch):
    def get(url, headers, timeout):
        asked.append((url, headers["User-Agent"]))
        return Resp(ANSWER)

    monkeypatch.setattr(aircraft_photo.outside, "once_get", get)
    assert aircraft_photo.photo("a89c1e", "N654FL")["photographer"] == "A Spotter"
    assert [u for u, _ in asked] == ["https://api.planespotters.net/pub/photos/hex/a89c1e"]


def test_the_address_asked_both_ways_still_gives_its_photo_once_in_hand(asked, monkeypatch):
    monkeypatch.setattr(aircraft_photo, "HEDGE_S", 0.1)
    by_reg = {"photos": [{**ANSWER["photos"][0], "photographer": "By registration"}]}
    reg_asked = threading.Event()

    def get(url, headers, timeout):
        if url.endswith("/hex/a89c1e"):
            reg_asked.wait(2)  # late, but its answer is in hand with the registration's
            return Resp(ANSWER)
        reg_asked.set()
        time.sleep(0.2)  # noqa: TID251
        return Resp(by_reg)

    monkeypatch.setattr(aircraft_photo.outside, "once_get", get)
    assert aircraft_photo.photo("a89c1e", "N654FL")["photographer"] == "A Spotter"


def test_none_without_a_contact_or_a_photo(asked, monkeypatch):
    assert aircraft_photo.photo(None, "N1FL") is None
    monkeypatch.delenv("PLANESPOTTERS_CONTACT")
    get_settings.cache_clear()
    assert aircraft_photo.photo("abcdef", "N2FL") is None
    assert [u for u, _ in asked] == ["https://api.planespotters.net/pub/photos/reg/N1FL"]


def test_a_failed_ask_is_not_kept(asked, monkeypatch):
    monkeypatch.setattr(aircraft_photo.outside, "once_get", lambda url, headers, timeout: Resp({}, 503))
    assert aircraft_photo.photo("a89c1e", "N654FL") is None
    assert kept_answers.kept("photo", "hex:a89c1e/reg:N654FL", time.time()) == (False, None)


def test_an_answer_past_its_day_is_asked_again_and_pruned(asked):
    found = aircraft_photo.photo("a89c1e", "N654FL")
    a_day_on = time.time() + aircraft_photo.KEEP_S + 1
    assert kept_answers.kept("photo", "hex:a89c1e/reg:N654FL", a_day_on) == (False, None)
    assert kept_answers.forget(a_day_on) == 1
    assert aircraft_photo.photo("a89c1e", "N654FL") == found and len(asked) == 4


def test_a_refusal_holds_planespotters_without_the_second_way_or_a_retry(asked, monkeypatch):
    """Round 6's audit, N5: a 429 asked again three times inside the card's
    request, then the registration at once, and again on every open."""
    calls = []
    monkeypatch.setattr(
        aircraft_photo.outside, "once_get", lambda url, headers, timeout: calls.append(url) or Resp({}, 429, {"Retry-After": "120"})
    )
    assert aircraft_photo.photo("a89c1e", "N654FL") is None and len(calls) == 1
    assert aircraft_photo.photo("a89c1e", "N654FL") is None and len(calls) == 1
    assert aircraft_photo._SOURCE.held(time.monotonic() + 119) and not aircraft_photo._SOURCE.held(time.monotonic() + 121)
    assert not aircraft_photo.outside._once().get_adapter("https://api.planespotters.net").max_retries.total


def test_two_cards_opening_one_airplane_at_once_ask_once(asked, monkeypatch):
    calls, go = [], threading.Event()

    def slow(url, headers, timeout):
        calls.append(url)
        go.wait(2)
        return Resp(ANSWER)

    monkeypatch.setattr(aircraft_photo.outside, "once_get", slow)
    monkeypatch.setattr(aircraft_photo, "HEDGE_S", 5.0)
    found = []
    both = [threading.Thread(target=lambda: found.append(aircraft_photo.photo("a89c1e", None))) for _ in range(2)]
    for t in both:
        t.start()
    time.sleep(0.2)  # noqa: TID251
    go.set()
    for t in both:
        t.join(5)
    assert len(calls) == 1 and found[0] == found[1] and found[0]["link"]
