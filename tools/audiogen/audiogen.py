#!/usr/bin/env python3
"""Entry point of the voice pipeline: ``python tools/audiogen/audiogen.py <command>``.

Commands: validate, plan, render, presets, disclosure, audit. See docs/tech/audiogen-pipeline.md.
"""

from __future__ import annotations

import sys

from dot_audiogen.cli import main

if __name__ == "__main__":
    sys.exit(main())
