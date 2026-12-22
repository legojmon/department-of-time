class_name RenderLayers
extends RefCounted
## Bit masks of the 3D render layers fixed by docs/tech/CONTRACTS.md section 2, and the
## camera masks built from them. Use these instead of magic numbers.

## Layer 1: static world geometry.
const WORLD: int = 1 << 0
## Layer 2: registered objects and other props.
const PROPS: int = 1 << 1
## Layer 3: first-person view model (arms, T-01). Main camera only.
const VIEWMODEL: int = 1 << 2
## Layer 4: the player's full body. Mirror cameras only.
const BODY: int = 1 << 3
## Layer 5: shadow-only copy of the body for the main view. Never seen by mirror cameras.
const BODY_SHADOW_PROXY: int = 1 << 4
## Layer 6: mirror surfaces. Never rendered by mirror cameras (one recursion level).
const MIRROR_SURFACE: int = 1 << 5
## Layer 7: world-space UI.
const UI_3D: int = 1 << 6
## All 20 render layers.
const ALL: int = (1 << 20) - 1

## What the player's camera renders: everything except the full body.
const MAIN_CAMERA_MASK: int = ALL & ~BODY
## What a mirror camera renders: the body but not the view model, the shadow proxy or any
## mirror surface.
const MIRROR_CAMERA_MASK: int = ALL & ~(VIEWMODEL | BODY_SHADOW_PROXY | MIRROR_SURFACE)
## What a room's reflection probe captures: the static room only. Props change colour with
## time, and a probe captured once would freeze them (rendering.md section 3.1).
const REFLECTION_PROBE_MASK: int = WORLD
