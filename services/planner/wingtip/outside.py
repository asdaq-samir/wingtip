"""The one connection to the outside data sources -- the FAA's downloads,
NOAA's models and products, the USGS, the Census, Wikimedia -- shared by
wingtip and the services on its base image (ingest, weather, jobs).

A source that drops a connection or answers 429, 502, 503 or 504 is
asked again, up to three times, on an exponential back-off with jitter
(at once, then after 1 s and 2 s, each of those plus up to half a
second, so a pool of workers does not knock again in step: urllib3's
get_backoff_time waits nothing before the first), or after the source's own
Retry-After where it sends one, held to 30 s so no request waits on a
source for an hour. Only GET and HEAD are retried: they ask, and asking
twice changes nothing; nothing that posts or writes is. A read that
times out is not retried either: each caller's own timeout is how long
it can wait, and a second try would double it. urllib3's Retry does all
of it (urllib3 2.8.0), on one pool of kept-alive connections per host.

A source a card's request waits on opts out too (`once_get`, one try on
a session of its own): the card's timeout is the most it waits, and the
caller holds the source after a failure (wingtip.ratelimit) where the
shared session would ask again up to 30 s inside the request (Planespotters.net, the USGS's aerials, Wikimedia).

Live traffic opts out (`live_get`, one kept-alive session that does not
retry): a position a few seconds late is a wrong one. Calls to our own services
keep their own clients.

A host that cannot be reached at all -- no name for it, no connection
in time, after those tries -- is held a minute for every session
(`_HeldHosts`, a pybreaker breaker a host, SourceUnreached at once), so with no way out a plan's
hundreds of points and tiles fail together, fast, rather than each
waiting out its own tries.

A source signed in with OAuth 2.0's client credentials (RFC 6749 4.4: the
OpenSky Network, the FAA's NMS) asks through `client_credentials`, an
Authlib OAuth2Session on the same adapters, which asks for its token and
again a minute before it ends."""

from __future__ import annotations

import functools
import threading
from urllib.parse import urlsplit

import pybreaker
import requests
from authlib.integrations.requests_client import OAuth2Session
from requests.adapters import HTTPAdapter
from urllib3.exceptions import ConnectTimeoutError, NewConnectionError
from urllib3.util.retry import Retry

# The answers worth asking again: too many requests, and a gateway or
# server that is down for the moment (RFC 9110 15.6.3-5, RFC 6585 4).
RETRIED_STATUSES = frozenset({429, 502, 503, 504})

# Retry is immutable (each attempt makes a new one), so one serves every pool.
RETRY = Retry(
    total=3,
    read=0,
    other=0,
    status_forcelist=RETRIED_STATUSES,
    allowed_methods=frozenset({"GET", "HEAD"}),
    backoff_factor=0.5,
    backoff_jitter=0.5,
    respect_retry_after_header=True,
    retry_after_max=30,
    # The last answer goes back to the caller, whose raise_for_status
    # (or status check) says what failed, as it did before.
    raise_on_status=False,
)


#: How long a host that could not be reached at all is not asked, s
#: (_HeldHosts): long enough for one plan's points and tiles to fail at
#: once rather than each wait out its own tries, short enough that a
#: connection come back is used within the minute.
UNREACHED_HOLD_S = 60.0


class SourceUnreached(requests.ConnectionError):
    """A source whose host could not be reached, held (UNREACHED_HOLD_S):
    raised at once and tried no more (wingtip.retry), so what waits on it
    fails fast and says so. A requests ConnectionError, so every caller
    that already takes a failed request as no answer takes this as one."""


def unreached(err: requests.ConnectionError) -> bool:
    """Whether a failed request never reached its host at all: no name for
    it (urllib3's NameResolutionError, a NewConnectionError) or no
    connection to it in time, after the session's own retries. A
    connection dropped mid-answer is not this: the host was there."""
    reason = getattr(err.args[0], "reason", None) if err.args else None
    return isinstance(reason, (NewConnectionError, ConnectTimeoutError))


class _HeldHosts(HTTPAdapter):
    """requests' HTTPAdapter behind a pybreaker CircuitBreaker a host,
    shared by every session of the process: a host that could not be
    reached opens its breaker (fail_max=1) for UNREACHED_HOLD_S, and any
    ask of it meanwhile is SourceUnreached at once. Only `unreached`
    counts; an HTTP error or a read timeout is an answer. With no way out
    (CI's stack, a pilot's laptop offline) a route's checkpoints asked
    the terrain tiles' bucket 139 times and EPQS again for every point,
    three tries each, and the FAA's chart PDFs held the planner's threads
    and the browser's connections 3.5 s an ask: the checkpoints and the
    emergency's fields never answered (run 47277037047)."""

    _breakers: dict[str, pybreaker.CircuitBreaker] = {}
    _lock = threading.Lock()

    @classmethod
    def breaker(cls, host: str) -> pybreaker.CircuitBreaker:
        with cls._lock:
            if host not in cls._breakers:
                cls._breakers[host] = pybreaker.CircuitBreaker(
                    fail_max=1,
                    reset_timeout=UNREACHED_HOLD_S,
                    # pybreaker takes a callable as an exclusion: what is
                    # not a can't-reach error is not counted.
                    exclude=[lambda err: not (isinstance(err, requests.ConnectionError) and unreached(err))],
                    # The call that trips it raises its own error, which send turns into SourceUnreached.
                    throw_new_error_on_trip=False,
                    name=host,
                )
            return cls._breakers[host]

    def send(self, request, *args, **kwargs):
        host = urlsplit(request.url).hostname or ""
        try:
            return self.breaker(host).call(super().send, request, *args, **kwargs)
        except pybreaker.CircuitBreakerError as err:
            raise SourceUnreached(f"{host} could not be reached a moment ago; not asked again yet", request=request) from err
        except requests.ConnectionError as err:
            if not unreached(err):
                raise
            raise SourceUnreached(f"{host} could not be reached: {err}", request=request) from err


def _mounted(shared: requests.Session, retries: bool, pool: int) -> requests.Session:
    adapter = _HeldHosts(pool_connections=pool, pool_maxsize=pool, max_retries=RETRY if retries else 0)
    shared.mount("https://", adapter)
    shared.mount("http://", adapter)
    return shared


def session(*, retries: bool = True, pool: int = 10) -> requests.Session:
    """A requests Session for outside sources, `pool` connections kept
    per host, retrying as the module says unless `retries` is False
    (requests' own default then: one try)."""
    return _mounted(requests.Session(), retries, pool)


class _ClientCredentials(OAuth2Session):
    """Authlib's session, its token asked for by one thread at a time.

    Authlib asks for a client-credentials token again once the one held
    is within `leeway` of its end, but with no lock: the threads asking at
    once (OpenSky's days side by side) would each ask for one. Here one
    asks and the rest wait and take its token, and the first ask, which
    Authlib leaves to the caller, is made the same way."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self._token_lock = threading.Lock()

    def ensure_active_token(self, token=None):
        # The token as it is once the lock is held, not the one the caller
        # read before it waited: another thread may have renewed it.
        with self._token_lock:
            if not self.token:
                self.fetch_token(self.metadata["token_endpoint"])
                return True
            return super().ensure_active_token()

    def request(self, method, url, withhold_token=False, auth=None, **kwargs):
        if not withhold_token and auth is None:
            self.ensure_active_token()
        return super().request(method, url, withhold_token=withhold_token, auth=auth, **kwargs)


def client_credentials(
    token_endpoint: str,
    client_id: str,
    client_secret: str,
    *,
    auth_method: str = "client_secret_basic",
    retries: bool = True,
    pool: int = 10,
    timeout: float | None = None,
) -> OAuth2Session:
    """A session signed in with OAuth 2.0's client credentials (RFC 6749
    4.4) at `token_endpoint`: each request carries the bearer token,
    asked for on the first and again a minute before it ends, one thread
    asking at a time; the client's secret sent as HTTP Basic or, with
    auth_method="client_secret_post", in the form. `timeout` is every
    request's, the token's included, where the caller gives none. A
    request with withhold_token=True (a signed link to another host)
    goes without it."""
    signed = _ClientCredentials(
        client_id,
        client_secret,
        token_endpoint=token_endpoint,
        grant_type="client_credentials",
        token_endpoint_auth_method=auth_method,
        leeway=60,
        default_timeout=timeout,
    )
    return _mounted(signed, retries, pool)


@functools.cache
def _shared() -> requests.Session:
    # One for the process: urllib3's pools are thread-safe, and nothing
    # here keeps cookies or changes the session after it is made.
    return session()


def get(url: str, **kwargs) -> requests.Response:
    """requests.get through the shared, retrying session; the caller's
    timeout, headers and stream as before."""
    return _shared().get(url, **kwargs)


def head(url: str, **kwargs) -> requests.Response:
    """requests.head through the shared, retrying session."""
    return _shared().head(url, **kwargs)


@functools.cache
def _live() -> requests.Session:
    # The traffic sources' (wingtip.traffic): kept-alive connections, no
    # retry. A position a few seconds late is a wrong one, and each source
    # keeps its own manners on a refusal (wingtip.ratelimit), which
    # urllib3 asking again on a 429 would spend: OpenSky names its wait in
    # a header of its own, adsb.lol's back-off is the planner's.
    return session(retries=False)


def live_get(url: str, **kwargs) -> requests.Response:
    """requests.get on the traffic sources' kept-alive session, one try;
    the caller's timeout and headers as before, where a plain requests.get
    made a new connection and TLS handshake each time."""
    return _live().get(url, **kwargs)


@functools.cache
def _once() -> requests.Session:
    return session(retries=False)


def once_get(url: str, **kwargs) -> requests.Response:
    """requests.get on a kept-alive session that does not retry, for a
    source a pilot's request waits on; the caller's timeout and headers."""
    return _once().get(url, **kwargs)
