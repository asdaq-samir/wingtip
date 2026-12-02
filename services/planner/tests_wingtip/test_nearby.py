"""wingtip.nearby: places to eat, sleep and hire a car and flight schools near a field, from
Overture Maps' places."""

import json

import pytest

from wingtip import nearby

RESTAURANT = {"primary": "american_restaurant", "hierarchy": ["food_and_drink", "restaurant", "american_restaurant"]}
BAR = {"primary": "bar", "hierarchy": ["food_and_drink", "alcoholic_beverage_venue", "bar"]}
MOTEL = {"primary": "motel", "hierarchy": ["lodging", "hotel", "motel"]}
HOLDING = {"primary": "lodging", "hierarchy": ["lodging"]}
RENTAL = {"primary": "car_rental_service", "hierarchy": ["services_and_business", "rental_service", "car_rental_service"]}
FLIGHT_SCHOOL = {"primary": "flight_school", "hierarchy": ["education", "place_of_learning", "specialty_school", "flight_school"]}
MUSIC_SCHOOL = {"primary": "music_school", "hierarchy": ["education", "place_of_learning", "specialty_school", "music_school"]}


@pytest.mark.parametrize(
    "taxonomy, basic, kind",
    [
        (RESTAURANT, "restaurant", "food"),
        # A pilot flying on may not within 8 hours of a drink (14 CFR 91.17).
        (BAR, "bar", None),
        (MOTEL, "hotel", "lodging"),
        # The hotels' holding companies, filed as bare lodging.
        (HOLDING, "lodging", None),
        (RENTAL, "rental_service", "cars"),
        # The Stops' Training: a flight school, not every specialty school.
        (FLIGHT_SCHOOL, "specialty_school", "training"),
        (MUSIC_SCHOOL, "specialty_school", None),
        (None, None, None),
    ],
)
def test_what_a_place_is_for_a_pilot(taxonomy, basic, kind):
    assert nearby._kind_of(taxonomy, basic) == kind


def test_a_category_in_words():
    assert nearby._words("american_restaurant") == "American restaurant"
    assert nearby._words("car_rental_service") == "Car rental"


def test_a_fields_places_are_read_once_a_release_and_kept(tmp_path, monkeypatch):
    reads = []
    monkeypatch.setattr(nearby, "latest_release", lambda: "2026-10-21.0")
    monkeypatch.setattr(nearby, "_read", lambda lat, lon, release: reads.append(release) or {"food": [], "lodging": [], "cars": []})
    assert nearby.around("khys", 38.8, -99.3, tmp_path) == {"food": [], "lodging": [], "cars": []}
    nearby.around("KHYS", 38.8, -99.3, tmp_path)
    assert reads == ["2026-10-21.0"]
    assert json.loads((tmp_path / "2026-10-21.0" / f"KHYS{nearby.KEPT_SUFFIX}").read_text()) == {"food": [], "lodging": [], "cars": []}


def test_an_older_releases_answer_where_overture_cannot_be_read(tmp_path, monkeypatch):
    (tmp_path / "2026-09-23.0").mkdir()
    (tmp_path / "2026-09-23.0" / f"KHYS{nearby.KEPT_SUFFIX}").write_text('{"food": [], "lodging": [], "cars": []}')
    monkeypatch.setattr(nearby, "latest_release", lambda: "2026-10-21.0")

    def unreadable(lat, lon, release):
        raise OSError("S3 is out of reach")

    monkeypatch.setattr(nearby, "_read", unreadable)
    assert nearby.around("KHYS", 38.8, -99.3, tmp_path) == {"food": [], "lodging": [], "cars": []}
    with pytest.raises(nearby.NearbyUnavailable):
        nearby.around("KGCK", 37.9, -100.7, tmp_path)


def test_a_field_not_yet_read_is_none_and_read_once_however_often_asked(tmp_path, monkeypatch):
    import threading

    monkeypatch.setattr(nearby, "latest_release", lambda: "2026-10-21.0")
    monkeypatch.setattr(nearby, "CACHE_DIR", tmp_path)
    assert nearby.kept("KHYS", tmp_path) is None
    gate, done, reads = threading.Event(), threading.Event(), []

    def around(ident, lat, lon, cache_dir=tmp_path):
        reads.append(ident)
        gate.wait(5)
        (tmp_path / "2026-10-21.0").mkdir(exist_ok=True)
        (tmp_path / "2026-10-21.0" / f"{ident}{nearby.KEPT_SUFFIX}").write_text('{"food": [], "lodging": [], "cars": []}')
        done.set()

    monkeypatch.setattr(nearby, "around", around)
    nearby.read_later("khys", 38.8, -99.3)
    nearby.read_later("KHYS", 38.8, -99.3)
    gate.set()
    # The read's own end, not a time: it is kept once `around` returns.
    assert done.wait(5)
    assert reads == ["KHYS"] and nearby.kept("KHYS", tmp_path) == {"food": [], "lodging": [], "cars": []}


def test_a_place_to_eat_is_on_the_field_inside_its_outline_not_across_the_road():
    # Schaumburg (06C): Pilot Pete's inside the field's outline, the
    # Cubano Bros across the road 13 m outside (the owner's "food at the
    # airport itself", 2026-10-25); with no outline, near its point.
    from shapely.geometry import box

    outline = box(-88.104, 41.985, -88.0957, 41.993)
    assert nearby._on_field(outline, 41.990866, -88.102364, 199.0)
    assert not nearby._on_field(outline, 41.989803, -88.09545, 462.0)
    assert nearby._on_field(None, 41.99, -88.10, 199.0)
    assert not nearby._on_field(None, 41.99, -88.10, 462.0)


def test_a_companys_registered_name_is_not_somewhere_to_eat():
    for name in ["Team Advantage Inc", "Kobev International Inc.", "Tailwind Eri Llc", "Sky Holdings, LLC"]:
        assert nearby._COMPANY.search(name.rstrip(" ,")), name
    for name in ["Pilot Pete's", "Kitty Hawk Cafe", "The Inc Diner", "Bessie's Diner"]:
        assert not nearby._COMPANY.search(name), name


def test_food_at_the_field_is_a_place_on_it_or_a_walk_from_it(tmp_path, monkeypatch):
    import json

    from wingtip import nearby

    monkeypatch.setattr(nearby, "latest_release", lambda timeout_s=10.0: "2026-10-21.0")
    (tmp_path / "2026-10-21.0").mkdir()

    def keep(ident, food):
        (tmp_path / "2026-10-21.0" / f"{ident}{nearby.KEPT_SUFFIX}").write_text(json.dumps({"food": food, "lodging": [], "cars": []}))

    keep("KPWK", [{"name": "Pete's", "on_field": True, "walk_min": 3}])
    keep("KDLH", [{"name": "Across the road", "on_field": False, "walk_min": 12}])
    keep("KOSH", [{"name": "In town", "on_field": False, "walk_min": None}])
    assert nearby.food_at("KPWK", tmp_path) is True
    assert nearby.food_at("KDLH", tmp_path) is True
    assert nearby.food_at("KOSH", tmp_path) is False
    assert nearby.food_at("KMSN", tmp_path) is None


def test_the_airports_own_website_is_its_listing_on_the_field(monkeypatch):
    # The airport's own listing, filed as an airport inside its outline: its
    # website the card's; one across town, or a restaurant's, is not.
    from shapely.geometry import box

    def row(primary, lat, lon, site):
        bbox = {"xmin": lon, "xmax": lon, "ymin": lat, "ymax": lat}
        listing = {"names": {"primary": primary.title()}, "taxonomy": {"primary": primary}, "basic_category": primary}
        return {**listing, "confidence": 0.9, "bbox": bbox, "websites": [site]}

    rows = [row("airport", 42.115, -87.90, "https://www.chiexec.com"), row("airport", 42.2, -87.8, "https://elsewhere.example")]

    class Table:
        def to_table(self, columns, filter):
            return type("T", (), {"to_pylist": lambda self: rows})()

    monkeypatch.setattr(nearby, "_dataset", lambda release: Table())
    monkeypatch.setattr(nearby, "_outline", lambda lat, lon, release: box(-87.91, 42.10, -87.89, 42.13))
    assert nearby._read(42.1142, -87.9015, "r")["website"] == "https://www.chiexec.com"
    rows.pop(0)
    assert nearby._read(42.1142, -87.9015, "r")["website"] is None
    # A listing's "website" that is no web page's address is none.
    food = {**row("airport", 42.115, -87.90, "data:text/html,x"), "names": {"primary": "Pilot Pete's"}}
    rows[:] = [row("airport", 42.115, -87.90, "javascript:alert(1)"), {**food, "taxonomy": RESTAURANT, "basic_category": "restaurant"}]
    read = nearby._read(42.1142, -87.9015, "r")
    assert read["website"] is None
    assert [place["website"] for place in read["food"]] == [None]


def test_the_places_stand_when_the_outline_read_beside_them_fails(monkeypatch):
    rows = [
        {
            "names": {"primary": "Kitty Hawk Cafe"},
            "taxonomy": {"primary": "cafe", "hierarchy": ["food_and_drink", "casual_eatery", "cafe"]},
            "confidence": 0.9,
            "bbox": {"xmin": -87.89, "xmax": -87.89, "ymin": 42.115, "ymax": 42.115},
        }
    ]

    class Table:
        def to_table(self, columns, filter):
            return type("T", (), {"to_pylist": lambda self: rows})()

    def unreadable(lat, lon, release):
        raise OSError("S3 said no")

    monkeypatch.setattr(nearby, "_dataset", lambda release: Table())
    monkeypatch.setattr(nearby, "_outline", unreadable)
    (cafe,) = nearby._read(42.1142, -87.9015, "r")["food"]
    assert cafe["name"] == "Kitty Hawk Cafe" and cafe["on_field"] is False


def test_a_category_is_written_in_the_engines_sentence_case():
    assert nearby._words("american_restaurant") == "American restaurant"
    assert nearby._words("car_rental_service") == "Car rental" and nearby._words(None) == ""


def test_a_listing_that_could_not_be_had_is_not_asked_again_for_every_field(tmp_path, monkeypatch):
    # With no signal, every field of a route's stops asked the bucket again.
    import requests

    asked = []

    def offline(url, **_):
        asked.append(url)
        raise requests.ConnectionError("no signal")

    monkeypatch.setattr(nearby, "_releases", {})
    monkeypatch.setattr(nearby, "CACHE_DIR", tmp_path)
    monkeypatch.setattr(nearby.outside, "get", offline)
    for _ in range(3):
        with pytest.raises(nearby.NearbyUnavailable):
            nearby.latest_release()
    assert len(asked) == 1
    (tmp_path / "2026-10-21.0").mkdir()
    assert nearby.latest_release() == "2026-10-21.0"
    assert len(asked) == 1
