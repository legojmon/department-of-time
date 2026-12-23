"""Quick look at hero.blend from behind and from the side (art-direction aid)."""
import math, os, sys
import bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import plan
s = bpy.context.scene
w = bpy.data.worlds.new("W"); s.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.10, 0.10, 1)
L = bpy.data.lights.new("k", "SUN"); L.energy = 6; L.angle = 0.03
o = bpy.data.objects.new("k", L); s.collection.objects.link(o)
from mathutils import Vector
o.rotation_euler = (-Vector(plan.LIGHT_DIR)).to_track_quat("-Z", "Y").to_euler()
cam = bpy.data.cameras.new("c"); cam.lens = 70; c = bpy.data.objects.new("c", cam); s.collection.objects.link(c); s.camera = c
angle = float([a for a in sys.argv if a.startswith("--angle=")][0].split("=")[1])
a = math.radians(angle)
c.location = (4.6 * math.sin(a), -4.6 * math.cos(a), 1.05)
c.rotation_euler = (math.pi / 2 - 0.03, 0, a)
s.render.engine = "CYCLES"; s.cycles.samples = 24; s.cycles.use_denoising = True
s.render.threads_mode = "FIXED"; s.render.threads = 4
s.render.resolution_x, s.render.resolution_y = 420, 560
s.view_settings.view_transform = "AgX"; s.view_settings.look = "AgX - Medium High Contrast"
s.render.filepath = os.path.join(plan.WORK, "hero_%d.png" % int(angle))
bpy.ops.render.render(write_still=True)
