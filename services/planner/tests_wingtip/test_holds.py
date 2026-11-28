"""wingtip.holds: a hold the pilot puts anywhere -- how it is written, the
entry from the course flown to it, and the racetrack and time it takes."""

import pytest
from wingtip import holds


def test_a_hold_is_written_as_the_address_has_it():
    hold = holds.parse("vpbng/090/30:270:R:1M:2T")
    assert hold == holds.Hold("VPBNG/090/30", 270, True, 1.0, None, 2, None)
    assert holds.parse("KMSN:360:L:4N:10M") == holds.Hold("KMSN", 0, False, None, 4.0, None, 10.0)
    assert holds.parse("KMSN:400:L:4N:10M") is None
    assert holds.parse("KMSN:090:X:1M:2T") is None
    assert holds.parse("KMSN") is None


def test_the_entry_is_the_engines():
    # Each AIM 5-3-8 sector is the engine's test (flightCritical.json); left
    # turns asked as left: northbound to an inbound 270, parallel, not direct.
    assert holds.entry(0, 270, False) == "parallel"


def test_a_hold_is_held_for_its_laps_of_two_legs_and_two_minutes_of_turns_or_its_minutes():
    hold = holds.parse("KMSN:270:R:1M:2T")
    assert holds.held_minutes(hold, 110) == pytest.approx(8.0)
    assert holds.held_minutes(holds.parse("KMSN:270:R:1M:15M"), 110) == 15
