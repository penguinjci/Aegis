"""Docker healthcheck — exits 0 if alive, 1 if not."""

import json
import sys
from pathlib import Path


CANDIDATES = [
    Path("logs/aegis.jsonl"),
    Path("/app/logs/aegis.jsonl"),
    Path("data/logs/aegis.jsonl"),
]


def main() -> None:
    from datetime import datetime, timezone

    log_file = None
    for p in CANDIDATES:
        if p.exists():
            log_file = p
            break

    if not log_file:
        sys.exit(1)

    try:
        with open(log_file, "rb") as f:
            f.seek(0, 2)
            size = f.tell()
            f.seek(max(0, size - 4096))
            chunk = f.read().decode("utf-8", errors="replace")
            lines = chunk.strip().split("\n")
            last_line = lines[-1] if lines else ""

        if not last_line:
            sys.exit(1)

        entry = json.loads(last_line)
        ts = datetime.fromisoformat(entry["ts"])
        age = (datetime.now(timezone.utc) - ts).total_seconds()
        if age > 120:
            sys.exit(1)
    except Exception:
        sys.exit(1)

    sys.exit(0)


if __name__ == "__main__":
    main()
