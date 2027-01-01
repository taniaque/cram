#!/usr/bin/env python3
"""Unpacks the picture lines printed by Cram --snapshots --store."""

import base64
import binascii
from pathlib import Path
import re
import sys

PNG = b"\x89PNG\r\n\x1a\n"
NAME = re.compile(r"[a-z0-9-]+")


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: unpack-pictures.py IN FOLDER")
    folder = Path(sys.argv[2])
    folder.mkdir(parents=True, exist_ok=True)
    with open(sys.argv[1], encoding="utf-8") as lines:
        for number, line in enumerate(lines, 1):
            fields = line.split()
            if not fields or fields[0] != "picture":
                continue
            if len(fields) != 3:
                raise SystemExit(f"line {number}: invalid picture line")
            _, name, encoded = fields
            if NAME.fullmatch(name) is None:
                raise SystemExit(f"line {number}: invalid picture name")
            try:
                data = base64.b64decode(encoded, validate=True)
            except (binascii.Error, ValueError):
                raise SystemExit(f"line {number}: invalid picture data") from None
            if not data.startswith(PNG):
                raise SystemExit(f"line {number}: not a PNG")
            (folder / f"{name}.png").write_bytes(data)


if __name__ == "__main__":
    main()
