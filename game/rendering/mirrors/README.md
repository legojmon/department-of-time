# Planar mirrors

`PlanarMirror` (`planar_mirror.gd`, `planar_mirror.tscn`) renders the room from the reflected
eye into a `SubViewport` and shows it on a quad facing its local +Z. The maths is in
`MirrorMath` and is unit-tested (`tests/unit/rendering/mirror_math_test.gd`).

- The mirror camera renders `RenderLayers.MIRROR_CAMERA_MASK`: the player's body (layer 4) but
  no view model (3), shadow proxy (5) or mirror surface (6, so one level of recursion).
- Its environment is a copy of the room's with a linear tonemap and no glow, SSR, SSIL,
  volumetric fog or adjustment; the viewport has `use_hdr_2d`, so the image is tonemapped (and
  blooms) once, in the main view. `mirror_linear.tres` is the fallback without a room.
- Resolution follows the mirror's size on screen in 32 px steps, capped per quality tier
  (`mirror_max_height`: 360 / 540 / 1080).
- Nothing is rendered while the mirror is off screen, seen from behind, further away than
  `max_distance`, or not among the `max_active_mirrors` largest on screen (1 / 1 / 2); a mirror
  that is visible but inactive shows a glossy metal stand-in.
- The camera is moved in `RenderingServer.frame_pre_draw` and `force_update_transform()` is
  called right after, so the reflection never lags the view.

## Technique: frustum by default, oblique is opt-in

`technique = FRUSTUM` (default) puts a frustum camera at the reflected eye, facing the mirror
head-on, with the mirror rectangle as its near plane (`Camera3D.set_frustum`).

`technique = OBLIQUE` reflects the main camera, crops its projection to the mirror's screen
rectangle and replaces the near plane with the mirror plane (Lengyel) through
`RenderingServer.camera_set_xr_projections()`. It samples the texture with screen UVs, so the
density follows the screen. **Do not ship it as it is.** In the lookdev chamber, from the eye
position of `tests/visual/scenes/lookdev_vfx_afterimage.tscn` (eye 4.7 m from the glass, about 15
degrees off its normal), the walls of the room are missing from the oblique reflection while
the floor and the props are there; the frustum technique shows them. What was measured:

- The viewport's unshaded debug view is also black where the walls should be: the meshes are
  not drawn at all, it is not a lighting fault.
- The six planes of the oblique matrix (`Projection.get_projection_plane`) contain the walls,
  and points on them have a clip-space depth inside the volume, so by the matrix itself they
  should be drawn.
- `Projection.get_z_far()` of that matrix is -366 m (and -58 m from the chamber's main view,
  where the reflection happens to be complete). An oblique matrix has no far distance in the
  form the engine reads it back.
- Scaling the clip plane by 1.06 (reported far distance +110 m) brings the walls back, but a
  larger scale clips far geometry at grazing angles, so it is not a general fix.

So something in the engine's handling of a camera with custom projections depends on the near
and far distances read back from the matrix. It was not traced further. The earlier research
(docs/tech/research/rendering.md, section 3 and verification row 1) tested four eye positions
and did not hit it.
