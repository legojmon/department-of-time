"""Department of Time third-party asset pipeline.

Modules:
    config     paths, tool discovery, environment variables
    manifest   loading and validation of tools/assets/manifest.yaml
    lock       the generated lock file (exact URLs, sizes, checksums)
    sources    resolvers that turn manifest entries into lock entries via the source APIs
    download   parallel, resumable, checksum-verified downloads into the cache
    textures   resizing and ORM packing (Pillow)
    sidecars   Godot .import sidecar generation and merging
    gltf       glTF JSON patching
    pipeline   per-asset processing into game/assets
    character  player body built from MakeHuman CC0 data (numpy), written as a skinned glTF
    credits    CREDITS.md and licence provenance generation
"""

__version__ = "0.3.0"
