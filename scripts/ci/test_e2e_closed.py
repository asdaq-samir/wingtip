#!/usr/bin/env python3
"""e2e_closed.py's cases (mise run guards:ci-scripts): the kernel's log read without a
traceback, and an outside address named by what the stack asked it for.
The standard library only: `python3 scripts/ci/test_e2e_closed.py`, or pytest."""

from __future__ import annotations

import ipaddress
import subprocess
import sys
import unittest
from pathlib import Path

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))
import e2e_closed  # noqa: E402

RANGES = {
    "prefixes": [
        {"ip_prefix": "52.216.0.0/15", "service": "AMAZON"},
        {"ip_prefix": "52.216.0.0/15", "service": "S3"},
        {"ip_prefix": "99.86.0.0/16", "service": "AMAZON"},
        {"ip_prefix": "99.86.0.0/16", "service": "CLOUDFRONT"},
        {"ip_prefix": "3.5.0.0/16", "service": "EC2"},
    ]
}


def hello(host: str) -> bytes:
    """A TLS ClientHello asking for host, as a client sends it."""
    name = host.encode()
    sni = b"\x00\x00" + (len(name) + 5).to_bytes(2, "big") + (len(name) + 3).to_bytes(2, "big") + b"\x00"
    sni += len(name).to_bytes(2, "big") + name
    body = b"\x03\x03" + bytes(32) + b"\x00" + b"\x00\x02\x13\x01" + b"\x01\x00" + len(sni).to_bytes(2, "big") + sni
    handshake = b"\x01" + len(body).to_bytes(3, "big") + body
    return b"\x16\x03\x01" + len(handshake).to_bytes(2, "big") + handshake


def pcap(src: str, dst: str, payload: bytes) -> bytes:
    """One IPv4 TCP packet to port 443 in a Linux cooked v2 capture (tcpdump -i any)."""
    tcp = (40000).to_bytes(2, "big") + (443).to_bytes(2, "big") + bytes(8) + bytes([5 << 4, 0x18]) + bytes(6) + payload
    ip = bytes([0x45, 0]) + (20 + len(tcp)).to_bytes(2, "big") + bytes(5) + bytes([6]) + bytes(2)
    ip += ipaddress.ip_address(src).packed + ipaddress.ip_address(dst).packed + tcp
    frame = bytes(20) + ip
    head = b"\xd4\xc3\xb2\xa1" + (2).to_bytes(2, "little") + (4).to_bytes(2, "little") + bytes(8)
    head += (65535).to_bytes(4, "little") + (276).to_bytes(4, "little")
    return head + bytes(8) + len(frame).to_bytes(4, "little") * 2 + frame


class OutsideHosts(unittest.TestCase):
    def test_a_misparsed_line_is_named_not_a_traceback(self):
        good = "[ 9.1] WINGTIP-OUTSIDE IN=br0 OUT=eth0 SRC=172.18.0.3 DST=52.216.1.2 LEN=60 PROTO=TCP SPT=4 DPT=443 SYN"
        bad = "[ 9.2] WINGTIP-OUTSIDE IN=br0 OUT=eth0 SRC=172.18.0.3 DST=TCP PROTO=TCP DPT=443"
        r = subprocess.run(
            [sys.executable, str(CI / "e2e_closed.py"), "parse", "WINGTIP-OUTSIDE"],
            input=f"{good}\n{bad}\n",
            capture_output=True,
            text=True,
        )
        self.assertEqual(r.returncode, 0)
        self.assertEqual(r.stdout.strip(), "52.216.1.2 TCP 443 172.18.0.3")
        self.assertIn("could not be read", r.stderr)
        self.assertIn("DST=TCP", r.stderr)
        self.assertNotIn("Traceback", r.stderr)

    def test_amazon_ranges_tell_s3_and_cloudfront_apart(self):
        self.assertEqual(e2e_closed.aws(RANGES, "52.216.1.2"), "s3.amazonaws.com")
        # Run 46518095031's e2e 14/16: a CloudFront edge was "amazonaws.com".
        self.assertEqual(e2e_closed.aws(RANGES, "99.86.101.12"), "cloudfront.net")
        self.assertEqual(e2e_closed.aws(RANGES, "3.5.1.1"), "amazonaws.com")
        self.assertEqual(e2e_closed.aws(RANGES, "TCP"), "")

    def test_the_tls_hello_names_the_host_behind_an_edge(self):
        found = e2e_closed.sni(pcap("172.18.0.3", "99.86.101.12", hello("basemap.nationalmap.gov")))
        self.assertEqual(found, ["99.86.101.12 basemap.nationalmap.gov"])
        self.assertEqual(e2e_closed.sni(pcap("172.18.0.3", "99.86.101.12", b"GET / HTTP/1.1\r\n")), [])
        self.assertEqual(e2e_closed.sni(b"not a capture"), [])


if __name__ == "__main__":
    unittest.main(verbosity=1)
