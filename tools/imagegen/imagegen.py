#!/usr/bin/env python3
"""Department of Time image pipeline CLI. Dry run by default; see ``--help``.

    python tools/imagegen/imagegen.py validate                       # templates + all manifests
    python tools/imagegen/imagegen.py run vertical_slice             # exact request bodies + cost, sends nothing
    python tools/imagegen/imagegen.py run vertical_slice --send      # generate (needs OPENAI_API_KEY)
    python tools/imagegen/imagegen.py prompt vertical_slice vs001    # prompt to paste into another tool
    python tools/imagegen/imagegen.py record vertical_slice vs001 FILE... --source higgsfield --model gpt_image_2_6
    python tools/imagegen/imagegen.py sheet --queue                  # contact sheet of the review queue
    python tools/imagegen/imagegen.py review approve ASSET --by NAME --all-checks
    python tools/imagegen/imagegen.py promote ASSET --to game/assets/generated/paper/x.png
    python tools/imagegen/imagegen.py texture ASSET --to game/assets/generated/textures/m/m [--mono]
    python tools/imagegen/imagegen.py audit                          # CI gate

Guide: docs/tech/imagegen-pipeline.md
"""

from __future__ import annotations

import sys

from dot_imagegen.cli import main

if __name__ == "__main__":
    sys.exit(main())
