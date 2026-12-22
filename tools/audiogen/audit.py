#!/usr/bin/env python3
"""CI gate for voice files. Exits 1 when anything is wrong; needs no engine, ffmpeg or network.

Usage: ``python tools/audiogen/audit.py [--root DIR] [--json]`` (rules A1-A12 in dot_audiogen/audit.py).
"""

from __future__ import annotations

import sys

from dot_audiogen.cli import main

if __name__ == "__main__":
    argv = sys.argv[1:]
    root = []
    if "--root" in argv:
        index = argv.index("--root")
        root, argv = argv[index : index + 2], argv[:index] + argv[index + 2 :]
    sys.exit(main([*root, "audit", *argv]))
