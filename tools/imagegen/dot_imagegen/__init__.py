"""Department of Time image generation pipeline.

The package holds the request, provider, provenance, review and promotion logic.
Deterministic image operations live in ``tools/imagegen/post.py`` and the CI gate in
``tools/imagegen/audit.py``; both are importable once ``tools/imagegen`` is on ``sys.path``
(it is when the scripts are run directly, and the test suite's ``conftest.py`` adds it).

Design and verified facts: ``docs/tech/research/imagegen.md``. User guide:
``docs/tech/imagegen-pipeline.md``.
"""

from __future__ import annotations

__version__ = "1.0.0"

SIDECAR_SUFFIX = ".prov.json"
PROVENANCE_SCHEMA = "dot.imagegen.provenance/1"
BATCH_SCHEMA = "dot.imagegen.batch/1"
