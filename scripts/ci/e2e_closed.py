#!/usr/bin/env python3
"""e2e_closed.sh's reading of the kernel's log and naming of an address
(docs/CI.md, "No live internet").

  e2e_closed.py parse TAG < dmesg       each logged connection as "DST PROTO DPT SRC";
      a line with the tag it cannot read is named on stderr, never a traceback
  e2e_closed.py aws RANGES.json IP      s3.amazonaws.com, cloudfront.net, amazonaws.com or nothing
  e2e_closed.py sni PCAP                "ADDRESS HOST" for each TLS hello the stack sent:
      the host it asked the address for (its SNI), whatever DNS said or when

A CloudFront edge's address serves every distribution and changes by the
minute, so neither the ranges nor a lookup at the report names the host;
its DNS answer may come before the capture starts (run 46518095031's e2e
14/16: one connection named only "amazonaws.com (99.86.101.12)", a
CloudFront edge). The TLS hello names the host itself.

The sed this replaced took the first fields it could, so a line the kernel
wrapped or two lines run together gave "TCP" for an address, and the AWS
lookup's ipaddress.ip_address("TCP") stopped the report with a traceback
(claude/no-stack's shards, 2026-11-30).
"""

from __future__ import annotations

import ipaddress
import json
import re
import sys

FIELD = re.compile(r"\b(SRC|DST|PROTO|DPT)=(\S+)")


def address(text: str) -> str | None:
    try:
        return str(ipaddress.ip_address(text))
    except ValueError:
        return None


def parse(tag: str, lines: list[str]) -> tuple[list[str], list[str]]:
    """The connections read, and the tagged lines that could not be."""
    found, unread = [], []
    for line in lines:
        # Each record from its tag to the next: two run together are two.
        for record in line.split(f"{tag} ")[1:]:
            fields = dict(FIELD.findall(record))
            src, dst = address(fields.get("SRC", "")), address(fields.get("DST", ""))
            proto, port = fields.get("PROTO", ""), fields.get("DPT", "")
            if src and dst and proto.isalpha() and port.isdigit():
                found.append(f"{dst} {proto} {port} {src}")
            else:
                unread.append(f"{tag} {record.strip()}")
    return found, unread


def aws(ranges: dict, ip: str) -> str:
    try:
        at = ipaddress.ip_address(ip)
    except ValueError:
        return ""
    services = set()
    for p in ranges.get("prefixes", []):
        try:
            if at in ipaddress.ip_network(p["ip_prefix"]):
                services.add(p["service"])
        except (KeyError, ValueError):
            continue
    if "S3" in services:
        return "s3.amazonaws.com"
    return "cloudfront.net" if "CLOUDFRONT" in services else "amazonaws.com" if services else ""


def hello_host(payload: bytes) -> str:
    """The server name of a TLS ClientHello, or nothing."""
    try:
        if payload[0] != 0x16 or payload[5] != 0x01:
            return ""
        i = 9 + 2 + 32  # record and handshake headers, version, random
        i += 1 + payload[i]  # session id
        i += 2 + int.from_bytes(payload[i : i + 2], "big")  # cipher suites
        i += 1 + payload[i]  # compression methods
        end = i + 2 + int.from_bytes(payload[i : i + 2], "big")
        i += 2
        while i + 4 <= end:
            kind, size = int.from_bytes(payload[i : i + 2], "big"), int.from_bytes(payload[i + 2 : i + 4], "big")
            if kind == 0:  # server_name: list length, type, name length, name
                return payload[i + 9 : i + 9 + int.from_bytes(payload[i + 7 : i + 9], "big")].decode("ascii", "replace")
            i += 4 + size
    except IndexError:
        pass
    return ""


def sni(pcap: bytes) -> list[str]:
    """ "address host" for each ClientHello in a pcap of IPv4 TCP (Ethernet,
    Linux cooked or cooked v2 capture, as tcpdump -i any writes)."""
    if len(pcap) < 24:
        return []
    order = "<" if pcap[:4] == b"\xd4\xc3\xb2\xa1" else ">"
    link = int.from_bytes(pcap[20:24], "little" if order == "<" else "big")
    skip = {1: 14, 113: 16, 276: 20}.get(link)
    out, i = [], 24
    while skip is not None and i + 16 <= len(pcap):
        size = int.from_bytes(pcap[i + 8 : i + 12], "little" if order == "<" else "big")
        frame, i = pcap[i + 16 : i + 16 + size], i + 16 + size
        ip = frame[skip:]
        if len(ip) < 20 or ip[0] >> 4 != 4 or ip[9] != 6:
            continue
        tcp = ip[(ip[0] & 15) * 4 :]
        if len(tcp) < 20:
            continue
        if host := hello_host(tcp[(tcp[12] >> 4) * 4 :]):
            out.append(f"{ipaddress.ip_address(ip[16:20])} {host}")
    return list(dict.fromkeys(out))


def main(argv: list[str]) -> int:
    if len(argv) == 3 and argv[1] == "parse":
        found, unread = parse(argv[2], sys.stdin.read().splitlines())
        for line in unread:
            print(f"::warning title=No live internet::a logged connection could not be read: {line[:300]}", file=sys.stderr)
        print("\n".join(found))
        return 0
    if len(argv) == 3 and argv[1] == "sni":
        try:
            with open(argv[2], "rb") as f:
                print("\n".join(sni(f.read())))
        except OSError:
            pass
        return 0
    if len(argv) == 4 and argv[1] == "aws":
        try:
            with open(argv[2]) as f:
                ranges = json.load(f)
        except (OSError, ValueError):
            ranges = {}
        print(aws(ranges, argv[3]))
        return 0
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
