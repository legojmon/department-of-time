"""Dimensions of the title vista, shared by the build and render scripts (run inside Blender).

Blender space: X right, Y away from the camera, Z up, metres. Godot space is (x, z, -y).
The camera never pitches or yaws: the vanishing point is placed with lens shift, so verticals
stay vertical and the same frustum can be set in Godot (`title_scene.gd`, PROJECTION_FRUSTUM).
"""

from __future__ import annotations

import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
WORK = os.path.join(ROOT, "build", "title")

# ---- camera -------------------------------------------------------------------------------
CAM = (0.0, 0.0, 1.05)
FOCAL = 1570.0 / 1080.0  # Focal length in units of the image height.
VANISH = (0.580, 0.620)  # Vanishing point in the 16:9 frame: x from the left, y from the top.
OVERSCAN = 1.10  # The plates cover this much more than the frame, for the drift of the camera.

# ---- street -------------------------------------------------------------------------------
ROAD_Z = -0.16
KERB_X = 0.18  # Edge of the tram-stop platform; the platform is Z = 0.
TRACKS = (1.18, 4.30)
GAUGE = 1.067
SETT_HALF = 0.92
RIGHT_LINE = 17.0
LEFT_LINE = -8.6
BUREAU_Y = 88.0
BUREAU_HALF = 19.0
TOWER = (15.6, 50.0)
TOWER_CLOCK_Z = 14.4
TOWER_CLOCK_R = 2.15

# ---- the person and the light -------------------------------------------------------------
FIGURE = (0.96, 6.8)
FIGURE_YAW = 0.16
LIGHT_DIR = (0.40, 0.60, 0.69)  # Towards the break in the clouds.
POOL = (0.82, 6.55)
POOL_RADIUS = 1.15
