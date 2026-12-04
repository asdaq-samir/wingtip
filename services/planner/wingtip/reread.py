"""What was read from a file, kept until the file changes on disk.

Five modules kept this each their own way (the chart model, elevation's
cache, the weather store's records, the registry's shape, the tile
archives' maps): a dict of path to (the file's stat, what was read), a
lock beside it, and the read again when the stat differs. Here it is
cachetools' `cached` keyed on the files and their stats, with a
`condition`, so one caller reads a changed file while the others wait for
its answer (wingtip.single_flight.once does the same for tables), and the
reads of different files run at once.

A file is the same file while its inode, mtime and size are: a writer
renames a new file over it (wingtip.atomic), which changes the inode, and
a rewrite in the same clock tick still changes the size. The stats are
taken before the read, so a read that races a write is read again on the
next call. When a file changes, what was read from its old copy is
dropped at once, not left for the cache to evict: a tile archive's old
map would keep a replaced file's gigabytes on the disk.
"""

from __future__ import annotations

import functools
import os
import threading
from collections.abc import Callable
from pathlib import Path
from typing import TypeVar

from cachetools import LRUCache, cached

R = TypeVar("R")


def stats(paths: tuple[Path, ...]) -> tuple | None:
    """(inode, mtime_ns, size) of each file, or None while any is missing."""
    found = []
    for path in paths:
        try:
            st = os.stat(path)
        except FileNotFoundError:
            return None
        found.append((st.st_ino, st.st_mtime_ns, st.st_size))
    return tuple(found)


def when_changed(maxsize: int = 64) -> Callable[[Callable[..., R]], Callable[..., R | None]]:
    """`read(*paths)` kept for up to `maxsize` sets of files, read again
    when any of them changes; None, nothing read, while any is missing.
    The wrapper's cache_clear() forgets everything."""

    def decorate(read: Callable[..., R]) -> Callable[..., R | None]:
        cache: LRUCache = LRUCache(maxsize=maxsize)
        condition = threading.Condition()

        # The key is the files and their stats; the stats ride along as an
        # argument only to be in the key.
        @cached(cache, key=lambda files, _stats: (files, _stats), condition=condition)
        def kept(files: tuple, _stats: tuple) -> R:
            with condition:
                for old in [k for k in cache if k[0] == files]:
                    del cache[old]
            return read(*files)

        @functools.wraps(read)
        def current(*paths) -> R | None:
            files = tuple(Path(p) for p in paths)
            found = stats(files)
            return None if found is None else kept(files, found)

        def cache_clear() -> None:
            with condition:
                cache.clear()

        current.cache_clear = cache_clear  # type: ignore[attr-defined]
        return current

    return decorate
