"""wingtip.outside.client_credentials: a source signed in with OAuth 2.0's
client credentials (Authlib), its token asked for once however many threads
want it, and again before it ends; asked of a server on this machine."""

import base64
import json
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs

import pytest
from wingtip import outside


@pytest.fixture
def server(monkeypatch):
    """A token endpoint that takes a moment and gives tokens lasting
    `expires_in`, and an API that says which token it was asked with."""
    monkeypatch.setenv("AUTHLIB_INSECURE_TRANSPORT", "1")
    state = {"tokens": [], "expires_in": 1800, "seen": []}
    lock = threading.Lock()

    class Handler(BaseHTTPRequestHandler):
        def _send(self, body: dict):
            data = json.dumps(body).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_POST(self):
            form = parse_qs(self.rfile.read(int(self.headers["Content-Length"])).decode())
            threading.Event().wait(0.2)  # long enough for every thread to be waiting on it
            with lock:
                n = len(state["tokens"]) + 1
                state["tokens"].append({"form": form, "auth": self.headers.get("Authorization")})
            self._send({"access_token": f"t{n}", "token_type": "Bearer", "expires_in": state["expires_in"]})

        def do_GET(self):
            with lock:
                state["seen"].append(self.headers.get("Authorization"))
            self._send({"ok": True})

        def log_message(self, *args):
            pass

    httpd = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    state["base"] = f"http://127.0.0.1:{httpd.server_address[1]}"
    yield state
    httpd.shutdown()
    httpd.server_close()


def test_threads_asking_at_once_share_one_token(server):
    signed = outside.client_credentials(f"{server['base']}/token", "id", "secret", timeout=5)
    with ThreadPoolExecutor(8) as pool:
        answers = list(pool.map(lambda _: signed.get(f"{server['base']}/api").status_code, range(8)))
    assert answers == [200] * 8
    [token] = server["tokens"]
    assert token["form"] == {"grant_type": ["client_credentials"]}
    assert token["auth"] == "Basic " + base64.b64encode(b"id:secret").decode()
    assert server["seen"] == ["Bearer t1"] * 8


def test_a_token_near_its_end_is_asked_for_again_once(server):
    signed = outside.client_credentials(f"{server['base']}/token", "id", "secret", auth_method="client_secret_post", timeout=5)
    signed.get(f"{server['base']}/api")
    # Half an hour on: within the minute's leeway of its end, so the next
    # ask renews it, one thread asking for all four.
    signed.token["expires_at"] = int(time.time()) + 30
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(lambda _: signed.get(f"{server['base']}/api"), range(4)))
    assert [t["form"]["client_secret"] for t in server["tokens"]] == [["secret"], ["secret"]]
    assert server["seen"] == ["Bearer t1"] + ["Bearer t2"] * 4


def test_a_signed_link_elsewhere_goes_without_the_token(server):
    signed = outside.client_credentials(f"{server['base']}/token", "id", "secret", timeout=5)
    signed.get(f"{server['base']}/download", withhold_token=True)
    assert server["tokens"] == [] and server["seen"] == [None]
