# art/style/anchors: style anchor sets

Approved images promoted to reference roots for `references:` in request manifests
(`docs/tech/research/imagegen.md` section 4.6). One folder per set version: `v1/`, `v2/`, ...

Rules:

1. Anchors are our own renders and photographs, recorded CC0 material, or approved outputs (R4).
2. Chain depth is 1: an output generated from anchors is not itself used as a reference unless it is
   deliberately promoted into a new anchor set version.
3. A set is replaced only by a reviewed change of version, never automatically by a newer output.
4. At most three references per request (enforced by the manifest validator).
5. A reference is a repository-relative image (`.png`, `.jpg`, `.jpeg`, `.webp`) under `art/`, never in
   `art/review/`, `art/_inbox/` or `art/_sheets/`, and never a file outside the repository: references are
   uploaded to the provider. Copy an engine capture into `art/` (for example `art/style/anchors/vN/`) and
   commit it before a request uses it. `run --send` also refuses a reference that is a Git LFS pointer.

Planned v1 set: a monochrome corridor (tone, grain, light), a frame with one coloured object, a material
board (concrete, terrazzo, brass, painted steel), a close-up of the port and tag (a render of the real
model once it exists), a print board (poster and paper style), an icon grid.
