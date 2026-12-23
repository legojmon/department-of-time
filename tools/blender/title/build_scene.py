"""Builds the title vista and saves it as build/title/title.blend.

    blender -b --python tools/blender/title/build_scene.py [-- --no-people]
"""

from __future__ import annotations

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import plan  # noqa: E402
import street  # noqa: E402
from kit import HAZE_HIGH, HAZE_LOW, HAZE_TOP, Nodes  # noqa: E402


def camera() -> None:
    data = bpy.data.cameras.new("TitleCamera")
    data.sensor_fit = "VERTICAL"
    data.sensor_height = 24.0
    data.lens = 24.0 * plan.FOCAL / plan.OVERSCAN
    data.shift_x = -(plan.VANISH[0] - 0.5) * (16.0 / 9.0) / plan.OVERSCAN
    data.shift_y = (plan.VANISH[1] - 0.5) / plan.OVERSCAN
    data.clip_start = 0.05
    data.clip_end = 600.0
    obj = bpy.data.objects.new("TitleCamera", data)
    obj.location = plan.CAM
    obj.rotation_euler = (math.pi / 2, 0.0, 0.0)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.scene.camera = obj


def sky() -> None:
    """Low rain cloud. The horizon meets the haze; one paler break towards the light."""
    world = bpy.data.worlds.new("TitleWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    n = Nodes(world.node_tree)
    world.node_tree.nodes.clear()
    direction = n.add("ShaderNodeTexCoord").outputs["Generated"]
    xyz = n.add("ShaderNodeSeparateXYZ")
    n.tree.links.new(direction, xyz.inputs[0])
    up = n.math("ABSOLUTE", xyz.outputs[2])
    flat = n.add("ShaderNodeCombineXYZ")
    reach = n.math("ADD", up, 0.22)
    n.tree.links.new(n.math("DIVIDE", xyz.outputs[0], reach), flat.inputs[0])
    n.tree.links.new(n.math("DIVIDE", xyz.outputs[1], reach), flat.inputs[1])
    cloud = n.noise(flat.outputs[0], 1.15, 7.0, 0.58)
    base = n.ramp(up, 0.0, 0.55, HAZE_LOW * 0.95, HAZE_HIGH * 1.05)
    value = n.math("MULTIPLY", base, n.ramp(cloud, 0.28, 0.74, 0.55, 1.65))
    light = Vector(plan.LIGHT_DIR).normalized()
    toward = n.add("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    n.tree.links.new(direction, toward.inputs[0])
    toward.inputs[1].default_value = light
    facing = n.math("ADD", toward.outputs["Value"], n.ramp(cloud, 0.2, 0.8, -0.05, 0.05))
    halo = n.ramp(facing, 0.72, 1.0, 0.0, 0.16)
    core = n.ramp(facing, 0.955, 1.0, 0.0, 0.7)
    value = n.math("ADD", value, n.math("ADD", halo, core))
    background = n.add("ShaderNodeBackground", {"Color": n.grey(value), "Strength": 1.0})
    out = n.add("ShaderNodeOutputWorld")
    n.tree.links.new(background.outputs[0], out.inputs[0])


def lights() -> None:
    scene = bpy.context.scene.collection
    toward = Vector(plan.LIGHT_DIR).normalized()
    pool = Vector((plan.POOL[0], plan.POOL[1], plan.ROAD_Z))
    reach = 30.0
    data = bpy.data.lights.new("Break", "SPOT")
    data.energy = 105000.0
    data.spot_size = 2.0 * math.atan(plan.POOL_RADIUS / reach)
    data.spot_blend = 0.6
    data.shadow_soft_size = 0.16
    obj = bpy.data.objects.new("Break", data)
    obj.location = pool + toward * reach
    obj.rotation_euler = (-toward).to_track_quat("-Z", "Y").to_euler()
    scene.objects.link(obj)
    # The hall's light falling out over the steps.
    door = bpy.data.lights.new("Door", "AREA")
    door.shape = "RECTANGLE"
    door.size, door.size_y = 3.7, 8.0
    door.energy = 5200.0
    door.spread = math.radians(150)
    obj = bpy.data.objects.new("Door", door)
    obj.location = (street.BUREAU_X, plan.BUREAU_Y - 0.4, 1.65 + 4.0)
    obj.rotation_euler = (math.radians(98), 0.0, 0.0)
    obj.visible_camera = False
    obj.visible_glossy = False
    scene.objects.link(obj)


def shelter_lamp() -> None:
    """The bulb's light. Dark unless `render.py --light=lamp` asks for it."""
    data = bpy.data.lights.new("Lamp", "SPOT")
    data.energy = 0.0
    data.spot_size = math.radians(150)
    data.spot_blend = 0.55
    data.shadow_soft_size = 0.032
    obj = bpy.data.objects.new("Lamp", data)
    obj.location = (street.LAMP[0], street.LAMP[1], street.LAMP[2] - 0.112)
    bpy.context.scene.collection.objects.link(obj)


def main() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    camera()
    sky()
    lights()
    shelter_lamp()
    street.ground()
    street.shelter()
    street.bench()
    street.lamp()
    street.cup()
    street.stop_pole()
    street.bureau()
    street.clock_tower()
    street.fronts()
    street.wires()
    if "--no-people" not in sys.argv:
        import people
        people.place()
    os.makedirs(plan.WORK, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(plan.WORK, "title.blend"), compress=True)
    faces = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    print("title: %d objects, %d faces" % (len(bpy.data.objects), faces))


main()
