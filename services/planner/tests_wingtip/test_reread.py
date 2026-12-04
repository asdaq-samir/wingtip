"""wingtip.reread: what was read from a file kept until the file changes."""

import gc
import os
import threading
import time
import weakref

from wingtip import reread
from wingtip.atomic import atomic_path


def test_read_once_then_again_when_the_file_is_replaced_and_none_while_missing(tmp_path):
    path, reads = tmp_path / "store.json", []

    class Text(str):
        pass

    @reread.when_changed(maxsize=4)
    def read(p):
        reads.append(1)
        return Text(p.read_text())

    assert read(path) is None
    path.write_text("one")
    first = read(path)
    assert first == read(path) == "one" and len(reads) == 1
    old = weakref.ref(first)
    del first
    with atomic_path(path) as part:
        part.write_text("two")
    assert read(path) == "two" and len(reads) == 2
    # The old copy's read is dropped, not left beside the new one (a tile
    # archive's old map would hold a replaced file on the disk).
    gc.collect()
    assert old() is None
    path.unlink()
    assert read(path) is None


def test_a_rewrite_in_the_same_tick_still_counts_by_its_size(tmp_path):
    path = tmp_path / "metrics.json"
    path.write_text("a")
    st = path.stat()

    @reread.when_changed()
    def read(p):
        return p.read_text()

    assert read(path) == "a"
    path.write_text("ab")
    os.utime(path, ns=(st.st_atime_ns, st.st_mtime_ns))
    assert read(path) == "ab"


def test_callers_at_once_wait_for_one_read(tmp_path):
    path, reads = tmp_path / "model.joblib", []
    path.write_text("m")

    @reread.when_changed()
    def read(p):
        reads.append(1)
        time.sleep(0.1)  # noqa: TID251 -- long enough for the others to arrive
        return p.read_text()

    got = []
    threads = [threading.Thread(target=lambda: got.append(read(path))) for _ in range(6)]
    for thread in threads:
        thread.start()
    for thread in threads:
        thread.join(5)
    assert got == ["m"] * 6 and len(reads) == 1
