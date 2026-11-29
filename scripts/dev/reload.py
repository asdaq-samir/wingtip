"""Run a command again whenever a .py file under the given folders changes.

The live stack's dev mode (docker-compose.dev.yml) runs ingest and weather
under it, as the planner runs under uvicorn's --reload: their images have
no watchfiles, and this needs only the standard library. It polls the
files' times twice a second, which also sees a change Docker's file
sharing from the Mac reports late or not at all.

    python reload.py <folder>... -- <command>...
"""

import os
import signal
import subprocess
import sys
import time


def stamp(folders: list[str]) -> dict[str, float]:
    times = {}
    for folder in folders:
        for root, dirs, files in os.walk(folder):
            dirs[:] = [d for d in dirs if d != "__pycache__" and not d.startswith(".")]
            for name in files:
                if name.endswith(".py"):
                    path = os.path.join(root, name)
                    try:
                        times[path] = os.stat(path).st_mtime
                    except FileNotFoundError:
                        pass
    return times


def main() -> None:
    split = sys.argv.index("--")
    folders, command = sys.argv[1:split], sys.argv[split + 1 :]
    # Stopped with the container: the command is stopped too, not left behind.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    while True:
        seen = stamp(folders)
        child = subprocess.Popen(command)
        try:
            while child.poll() is None and stamp(folders) == seen:
                time.sleep(0.5)
        finally:
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(10)
                except subprocess.TimeoutExpired:
                    child.kill()
        if stamp(folders) == seen:
            # Ended on its own: wait for the fix rather than spin.
            print(f"reload: exited {child.returncode}; waiting for a change", flush=True)
            while stamp(folders) == seen:
                time.sleep(0.5)
        print("reload: a file changed; starting again", flush=True)


if __name__ == "__main__":
    main()
