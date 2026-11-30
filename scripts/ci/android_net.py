#!/usr/bin/env python3
"""What an emulator shard's tests reached on the network, from the
packets the emulator kept (its -tcpdump option; ci.yml's android-device
jobs): the names it asked DNS for and the addresses it opened TCP to, in
the job's summary. The tests are meant to reach no server of ours: the
site's host (WINGTIP_HOST) is named if it was asked for.

  python3 scripts/ci/android_net.py CAPTURE.pcap
"""

from __future__ import annotations

import os
import struct
import sys
from collections import Counter


def packets(path: str):
    with open(path, "rb") as f:
        head = f.read(24)
        if len(head) < 24:
            return
        endian = "<" if head[:4] in (b"\xd4\xc3\xb2\xa1", b"\x4d\x3c\xb2\xa1") else ">"
        link = struct.unpack(endian + "I", head[20:24])[0]
        while (rec := f.read(16)) and len(rec) == 16:
            size = struct.unpack(endian + "IIII", rec)[2]
            data = f.read(size)
            if link == 1 and len(data) > 14:  # Ethernet
                kind = struct.unpack(">H", data[12:14])[0]
                yield kind, data[14:]
            elif link == 101 and data:  # raw IP
                yield (0x0800 if data[0] >> 4 == 4 else 0x86DD), data


def name_at(dns: bytes, at: int) -> str:
    labels = []
    while at < len(dns) and dns[at]:
        if dns[at] & 0xC0:
            break
        labels.append(dns[at + 1 : at + 1 + dns[at]].decode("ascii", "replace"))
        at += 1 + dns[at]
    return ".".join(labels)


def main(path: str) -> None:
    asked: Counter[str] = Counter()
    opened: Counter[str] = Counter()
    for kind, ip in packets(path):
        if kind == 0x0800 and len(ip) >= 20:
            start, proto, dst = (ip[0] & 15) * 4, ip[9], ".".join(map(str, ip[16:20]))
        elif kind == 0x86DD and len(ip) >= 40:
            start, proto, dst = 40, ip[6], ip[24:40].hex()
        else:
            continue
        seg = ip[start:]
        if proto == 17 and len(seg) > 20 and struct.unpack(">H", seg[2:4])[0] == 53:
            dns = seg[8:]
            if struct.unpack(">H", dns[4:6])[0]:
                asked[name_at(dns, 12)] += 1
        elif proto == 6 and len(seg) >= 14 and seg[13] & 0x12 == 0x02:  # SYN alone
            opened[f"{dst}:{struct.unpack('>H', seg[2:4])[0]}"] += 1
    host = os.environ.get("WINGTIP_HOST", "")
    print(f"### Network the tests reached ({os.path.basename(path)})")
    print(f"- DNS names asked: {', '.join(f'{n} ({c})' for n, c in asked.most_common()) or 'none'}")
    print(f"- TCP connections opened: {', '.join(f'{n} ({c})' for n, c in opened.most_common(20)) or 'none'}")
    if host and any(n == host or n.endswith("." + host) for n in asked):
        print(f"- The site's host {host} was asked for: a test reaches our server.")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    if os.path.exists(sys.argv[1]):
        main(sys.argv[1])
    else:
        print(f"android_net: no capture at {sys.argv[1]}")
