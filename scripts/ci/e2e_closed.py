#!/usr/bin/env python3
"""e2e_closed.sh's reading of the kernel's log and naming of an address
(docs/CI.md, "No live internet").

  e2e_closed.py parse TAG < dmesg       each logged connection as "DST PROTO DPT SRC";
      a line with the tag it cannot read is named on stderr, never a traceback
  e2e_closed.py aws RANGES.json IP      s3.amazonaws.com, amazonaws.com or nothing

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
    return "s3.amazonaws.com" if "S3" in services else "amazonaws.com" if services else ""


def main(argv: list[str]) -> int:
    if len(argv) == 3 and argv[1] == "parse":
        found, unread = parse(argv[2], sys.stdin.read().splitlines())
        for line in unread:
            print(f"::warning title=No live internet::a logged connection could not be read: {line[:300]}", file=sys.stderr)
        print("\n".join(found))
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
