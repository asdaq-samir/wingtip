"""Where the FAA's current editions are, from its Aeronautical Product
Release API (APRA, external-api.faa.gov/apra): keyless JSON that names
each product's edition date and download link, in place of reading the
links off the FAA's web pages with a regular expression.

What APRA answers, asked on 2026-11-12 (tests_wingtip/fixtures/apra):
- nfdc/nasr/info and /chart: the NASR edition's date (10/29/2026) and the
  whole 28-day subscription's zip. Not the per-table CSV zips or the Class
  Airspace shapes the planner reads; those sit beside it on nfdc.faa.gov
  under the edition's date (`nasr_csv_url`, `class_airspace_url`).
- cifp/chart: the CIFP zip of the current and the next AIRAC cycle.
- vfr/sectional/info: the sectionals' edition date.
- dtpp/chart: the terminal procedures' five zips. supplement/chart: 404
  for every volume asked.
- Not the Digital Obstacle File, which stays on its own page
  (wingtip.faa_data, DOF_INDEX_URL).

Which edition is in force is the engine's cycle arithmetic
(wingtip.data_cycles), exact to the 0901Z an edition takes over at; APRA's
"current" edition dates are only a cross-check, logged where they differ,
as APRA does not say when on the day it turns over.
"""

import logging
from datetime import date, datetime

import requests

from . import data_cycles, outside
from .config import FAA_HEADERS, get_settings

log = logging.getLogger(__name__)

APRA_URL = "https://external-api.faa.gov/apra"
#: Whether APRA is asked at all (FAA_APRA). Off on CI's stack: it is only
#: a cross-check and a CIFP link, and the browser suite reaches no outside
#: host (docs/CI.md, "No live internet"); a NASR file missing from the
#: warmed data asked it under an airport card (run 46800402057).
ASKED = get_settings().faa_apra
#: Where the NASR subscription's own files are, by edition.
NFDC_URL = "https://nfdc.faa.gov/webContent/28DaySub"
#: The month as nfdc's file names write it, whatever the locale's %b.
_MONTHS = ("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")


class ApraError(RuntimeError):
    """APRA answered, but with no edition: its own status was not 200."""


def editions(product: str, edition: str = "current", **params: str) -> list[dict]:
    """APRA's editions of a product ("nfdc/nasr/info", "cifp/chart"), as
    it sends them: each an editionDate ("10/29/2026") and, from a /chart,
    a product with its url. APRA answers HTTP 200 with its own status in
    the body, 404 there for an edition it does not have."""
    resp = outside.get(
        f"{APRA_URL}/{product}", params={"edition": edition, **params}, headers={**FAA_HEADERS, "Accept": "application/json"}, timeout=20
    )
    resp.raise_for_status()
    body = resp.json()
    status = body.get("status") or {}
    if status.get("code") != 200 or not body.get("edition"):
        raise ApraError(f"APRA {product} ({edition}): {status.get('message') or 'no edition'}")
    return body["edition"]


def edition_date(entry: dict) -> date:
    """An APRA edition's date ("10/29/2026")."""
    return datetime.strptime(entry["editionDate"], "%m/%d/%Y").date()


def _asked(product: str, **params: str) -> date | None:
    """The current edition's date of a product, or None where APRA cannot
    say (down, answering in a shape this does not know, or not asked)."""
    if not ASKED:
        return None
    try:
        return edition_date(editions(product, **params)[0])
    except (requests.RequestException, ApraError, ValueError, KeyError, IndexError, TypeError):
        log.info("APRA %s did not answer; the cycle arithmetic decides", product, exc_info=True)
        return None


def nasr_cycle() -> date:
    """The NASR edition in force now: the 28-day AIRAC cycle's start, from
    0901Z on its date (NASR is published on the AIRAC dates, the engine's
    `data_cycle`). APRA's current edition was taken first, and it is not
    held to 0901Z: a "current" it named early was fetched and read before
    it took effect, and one it named late kept the old edition past its
    end. It is asked now only to cross-check, and a disagreement logged."""
    cycle = data_cycles.start_on("airac")
    asked = _asked("nfdc/nasr/info")
    if asked and asked != cycle:
        log.warning("APRA names NASR edition %s; the AIRAC cycle in force is %s, which is used", asked, cycle)
    return cycle


def nasr_csv_url(table: str, cycle: date) -> str:
    """A NASR CSV zip ("APT" -> .../extra/29_Oct_2026_APT_CSV.zip) of an
    edition, as nfdc publishes it beside the subscription APRA names."""
    return f"{NFDC_URL}/extra/{cycle.day:02d}_{_MONTHS[cycle.month - 1]}_{cycle.year}_{table}_CSV.zip"


def class_airspace_url(cycle: date) -> str:
    """The Class B, C and D shapefile zip of an edition."""
    return f"{NFDC_URL}/{cycle.isoformat()}/class_airspace_shape_files.zip"


def cifp_url(start: date) -> str | None:
    """The CIFP zip of the AIRAC cycle that starts on `start`, where APRA
    has it as the current or the next edition; None where it has neither
    or does not answer, or is not asked, for the caller's own link."""
    if not ASKED:
        return None
    for edition in ("current", "next"):
        try:
            found = [e for e in editions("cifp/chart", edition) if edition_date(e) == start]
        except (requests.RequestException, ApraError, ValueError, KeyError, TypeError):
            log.info("APRA's %s CIFP did not answer", edition, exc_info=True)
            continue
        if found and (found[0].get("product") or {}).get("url"):
            return found[0]["product"]["url"]
    return None


def sectional_cycle() -> date | None:
    """The sectionals' current edition by APRA; None where APRA cannot
    say. Every sectional is on the one 56-day cycle, so one sheet's answer
    is every sheet's. A cross-check (wingtip.chart_cycle): the edition
    drawn is the schedule's."""
    return _asked("vfr/sectional/info", geoname="Chicago")
