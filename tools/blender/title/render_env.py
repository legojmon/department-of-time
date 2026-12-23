"""Renders everything around the camera as one small panorama, for the rain drops to bend.

    blender -b build/title/title.blend --python tools/blender/title/render_env.py
"""

from __future__ import annotations

import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import plan  # noqa: E402

scene = bpy.context.scene
camera = scene.camera
camera.data.type = "PANO"
holder = camera.data if hasattr(camera.data, "panorama_type") else camera.data.cycles
holder.panorama_type = "EQUIRECTANGULAR"
camera.data.shift_x = camera.data.shift_y = 0.0
camera.rotation_euler = (math.pi / 2, 0.0, 0.0)
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 96
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 5
scene.render.threads_mode = "FIXED"
scene.render.threads = 5
scene.render.resolution_x, scene.render.resolution_y = 1024, 512
scene.render.resolution_percentage = 100
settings = scene.render.image_settings
settings.file_format = "OPEN_EXR"
settings.color_mode = "RGB"
settings.color_depth = "16"
settings.exr_codec = "ZIP"
for obj in scene.objects:
    if obj.name.startswith("Lamp"):
        obj.visible_camera = False
scene.render.filepath = os.path.join(plan.WORK, "env")
bpy.ops.render.render(write_still=True)
