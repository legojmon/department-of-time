# Architecture decision records

One short record per engineering decision. A record is not edited after it is accepted;
a later decision that changes it gets a new record that says which one it supersedes.
Evidence for each decision is in `docs/tech/research/`; the binding names and paths are in
`docs/tech/CONTRACTS.md`.

| # | Decision | Status |
| --- | --- | --- |
| [0001](0001-engine-godot-4-8-vulkan.md) | Godot 4.8-stable, Forward+, Vulkan pinned on Windows | Accepted |
| [0002](0002-baked-lightmaps-only-gi.md) | Baked `LightmapGI` is the only global illumination | Accepted |
| [0003](0003-planar-mirrors.md) | Planar mirrors with a reflected camera in a `SubViewport` | Accepted |
| [0004](0004-chroma-master-shader.md) | Per-instance chroma in one master shader, not a full-screen mask | Accepted |
| [0005](0005-gdunit4-tests.md) | gdUnit4 for unit and integration tests, plain scenes for smoke tests | Accepted |
| [0006](0006-data-resources-json-saves.md) | Designer data as `Resource` files, saves as versioned JSON | Accepted |
| [0007](0007-repository-layout-dependencies.md) | Repository layout and dependency rules | Accepted |
| [0008](0008-image-generation-provenance.md) | Generated images: provenance sidecars and what may ship | Accepted |
| [0009](0009-time-exchange-rules.md) | Time-exchange rules in exact integers, owned by the stage | Accepted |
| [0010](0010-room-reset-follows-vessels.md) | Room reset follows vessels; exact ramp; bounded room totals | Accepted |
| [0011](0011-lifeline-states-and-destruction.md) | Lifeline states are half-open; destruction strikes off; remittance spares people; vessel limit | Accepted |
