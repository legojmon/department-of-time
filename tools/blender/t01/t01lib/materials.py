"""Bake-time procedural surfaces of the T-01.

Every surface type is one Cycles material that computes four channels (colour, roughness, metallic, height)
from two geometry masks and object-space noise. The masks are baked first into the atlas (`mask_material`):
red = distance to the nearest edge (bevel node), green = cavity (ambient occlusion). Reading them back from a
texture instead of evaluating the stochastic nodes live keeps every threshold crisp: paint chips have hard
borders instead of a dithered halo. The channels feed a Principled BSDF (beauty renders, normal bake) and two
emission shaders (albedo bake, roughness/metallic bake). Nothing here is shipped; the game only gets the
baked atlas.

CC0 photo sources (ambientCG, via game/assets/materials on branch wave/assets-reviewed) are box-projected as
detail: steel_brushed on the bare metals, brass_worn on the brass.
"""

from __future__ import annotations

from pathlib import Path
from typing import Any

import bpy

from .geo import ATLAS_UV, AUX_UV

MASK_EDGE_RADIUS = 0.0036

Socket = Any  # a node output socket, a float or an RGB tuple


class Graph:
    """Small expression builder over a shader node tree."""

    masks: bpy.types.Image | None = None      # the baked edge/cavity atlas every graph reads

    def __init__(self, material: bpy.types.Material) -> None:
        self._mask_channels: bpy.types.Node | None = None
        self.tree = material.node_tree
        self.tree.nodes.clear()
        self._coords = self.node("ShaderNodeTexCoord")
        self._geometry = self.node("ShaderNodeNewGeometry")

    def node(self, kind: str, **props: Any) -> bpy.types.Node:
        node = self.tree.nodes.new(kind)
        for key, value in props.items():
            setattr(node, key, value)
        return node

    def put(self, socket: bpy.types.NodeSocket, value: Socket) -> None:
        if isinstance(value, bpy.types.NodeSocket):
            self.tree.links.new(value, socket)
        elif isinstance(value, (tuple, list)) and socket.type == "RGBA":
            socket.default_value = (*value[:3], 1.0)
        elif value is not None:
            socket.default_value = value

    @property
    def object_pos(self) -> bpy.types.NodeSocket:
        return self._coords.outputs["Object"]

    def math(self, operation: str, a: Socket, b: Socket = None, c: Socket = None, clamp: bool = False) -> bpy.types.NodeSocket:
        node = self.node("ShaderNodeMath", operation=operation, use_clamp=clamp)
        for index, value in enumerate((a, b, c)):
            self.put(node.inputs[index], value)
        return node.outputs[0]

    def mix(self, factor: Socket, a: Socket, b: Socket) -> bpy.types.NodeSocket:
        node = self.node("ShaderNodeMix", data_type="FLOAT", clamp_factor=True)
        self.put(node.inputs[0], factor)
        self.put(node.inputs[2], a)
        self.put(node.inputs[3], b)
        return node.outputs[0]

    def mixc(self, factor: Socket, a: Socket, b: Socket, blend: str = "MIX") -> bpy.types.NodeSocket:
        node = self.node("ShaderNodeMix", data_type="RGBA", blend_type=blend, clamp_factor=True)
        self.put(node.inputs[0], factor)
        self.put(node.inputs[6], a)
        self.put(node.inputs[7], b)
        return node.outputs[2]

    def ramp(self, value: Socket, lo: float, hi: float, smooth: bool = True) -> bpy.types.NodeSocket:
        """Remaps lo..hi to 0..1, clamped (smoothstep by default)."""
        node = self.node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP" if smooth else "LINEAR", clamp=True)
        self.put(node.inputs[0], value)
        node.inputs[1].default_value = lo
        node.inputs[2].default_value = hi
        return node.outputs[0]

    def scaled(self, scale: tuple[float, float, float], vector: Socket = None) -> bpy.types.NodeSocket:
        node = self.node("ShaderNodeMapping")
        self.put(node.inputs[0], vector if vector is not None else self.object_pos)
        node.inputs[3].default_value = scale
        return node.outputs[0]

    def noise(self, scale: float, detail: float = 3.0, roughness: float = 0.55, vector: Socket = None,
              offset: float = 0.0) -> bpy.types.NodeSocket:
        node = self.node("ShaderNodeTexNoise", noise_dimensions="4D")
        self.put(node.inputs["Vector"], vector if vector is not None else self.object_pos)
        node.inputs["W"].default_value = offset
        node.inputs["Scale"].default_value = scale
        node.inputs["Detail"].default_value = detail
        node.inputs["Roughness"].default_value = roughness
        return node.outputs[0]

    def _mask(self, channel: int) -> bpy.types.NodeSocket:
        if self._mask_channels is None:
            image = self.node("ShaderNodeTexImage", image=Graph.masks, interpolation="Cubic")
            self.put(image.inputs[0], self.node("ShaderNodeUVMap", uv_map=ATLAS_UV).outputs[0])
            split = self.node("ShaderNodeSeparateColor")
            self.tree.links.new(image.outputs[0], split.inputs[0])
            self._mask_channels = split
        return self._mask_channels.outputs[channel]

    def convex(self, distance: float) -> bpy.types.NodeSocket:
        """1 at edges and corners, falling to 0 over `distance` into the flats."""
        if Graph.masks is None:
            return self.math("MULTIPLY", self.noise(1.0), 0.0)
        return self.ramp(self._mask(0), max(0.0, 1.0 - distance / MASK_EDGE_RADIUS), 1.0, False)

    def cavity(self, _distance: float) -> bpy.types.NodeSocket:
        """1 deep in creases and seams between parts, 0 in the open."""
        if Graph.masks is None:
            return self.math("MULTIPLY", self.noise(1.0), 0.0)
        return self._mask(1)

    def photo(self, path: Path | None, size_m: float) -> bpy.types.NodeSocket | None:
        """Box-projected photo texture in object space (None when the source library is not available)."""
        if path is None or not path.exists():
            return None
        image = bpy.data.images.load(str(path), check_existing=True)
        node = self.node("ShaderNodeTexImage", projection="BOX", projection_blend=0.25, image=image)
        self.put(node.inputs[0], self.scaled((1.0 / size_m,) * 3))
        return node.outputs[0]

    def luma(self, colour: Socket) -> bpy.types.NodeSocket:
        node = self.node("ShaderNodeRGBToBW")
        self.put(node.inputs[0], colour)
        return node.outputs[0]

    def aux_uv(self) -> bpy.types.NodeSocket:
        return self.node("ShaderNodeUVMap", uv_map=AUX_UV).outputs[0]

    def finish(self, colour: Socket, roughness: Socket, metallic: Socket, height: Socket, bump_mm: float) -> None:
        """Wires the channels to the Principled BSDF and the two bake emitters."""
        bsdf = self.node("ShaderNodeBsdfPrincipled", name="bsdf")
        self.put(bsdf.inputs["Base Color"], colour)
        self.put(bsdf.inputs["Roughness"], roughness)
        self.put(bsdf.inputs["Metallic"], metallic)
        if height is not None:
            bump = self.node("ShaderNodeBump")
            bump.inputs["Strength"].default_value = 1.0
            bump.inputs["Distance"].default_value = bump_mm * 0.001
            self.put(bump.inputs["Height"], height)
            self.tree.links.new(bump.outputs[0], bsdf.inputs["Normal"])
        albedo = self.node("ShaderNodeEmission", name="emit_albedo")
        self.put(albedo.inputs[0], colour)
        packed = self.node("ShaderNodeCombineColor")
        packed.inputs[0].default_value = 1.0
        self.put(packed.inputs[1], roughness)
        self.put(packed.inputs[2], metallic)
        orm = self.node("ShaderNodeEmission", name="emit_orm")
        self.tree.links.new(packed.outputs[0], orm.inputs[0])
        out = self.node("ShaderNodeOutputMaterial", name="out")
        self.tree.links.new(bsdf.outputs[0], out.inputs[0])
        target = self.node("ShaderNodeTexImage", name="bake_target")
        self.tree.nodes.active = target


def _source(library: Path | None, material: str, kind: str) -> Path | None:
    return None if library is None else library / material / f"{material}_{kind}.jpg"


def _metal(g: Graph, library: Path | None, base: tuple[float, float, float], rough: float, edge_gain: float,
           grime: float, photo: str = "steel_brushed", photo_mix: float = 0.5, wear_mm: float = 1.4,
           coat_metal: float = 1.0) -> None:
    """Bare or coated metal. `coat_metal` below 1 makes the flats a dull conversion coating (parkerised
    gunmetal) that only shows bright, fully metallic steel where edges and scratches have worn through."""
    wear = g.ramp(g.math("ADD", g.convex(wear_mm * 0.001), g.math("MULTIPLY", g.noise(420.0, 4.0, 0.7), 0.45)), 0.40, 0.72)
    dirt = g.ramp(g.math("MULTIPLY", g.cavity(0.004), g.math("ADD", g.noise(260.0, 3.0), 0.55)), 0.30, 0.80)
    blotch = g.noise(55.0, 4.0, 0.6)
    scratches = g.noise(140.0, 2.0, 0.5, g.scaled((1.0, 28.0, 3.0)), 3.0)
    scratch_mask = g.ramp(scratches, 0.705, 0.74)
    tone = g.mixc(g.ramp(blotch, 0.3, 0.75), tuple(c * 0.82 for c in base), base)
    photo_albedo = g.photo(_source(library, photo, "albedo"), 0.16)
    if photo_albedo is not None:
        detail = g.math("ADD", g.math("MULTIPLY", g.luma(photo_albedo), 1.3), 0.45)
        scaled = g.node("ShaderNodeVectorMath", operation="SCALE")
        g.put(scaled.inputs[0], tone)
        g.put(scaled.inputs[3], detail)
        tone = g.mixc(photo_mix, tone, scaled.outputs[0])
    bright = tuple(min(c * edge_gain + 0.06, 0.92) for c in base)
    colour = g.mixc(wear, tone, bright)
    colour = g.mixc(g.math("MULTIPLY", scratch_mask, 0.22), colour, bright)
    colour = g.mixc(g.math("MULTIPLY", dirt, grime), colour, (0.035, 0.032, 0.028))
    roughness = g.mix(wear, g.math("ADD", rough, g.math("MULTIPLY", g.math("SUBTRACT", blotch, 0.5), 0.22)), rough * 0.62)
    roughness = g.mix(g.math("MULTIPLY", dirt, grime), roughness, 0.86)
    roughness = g.mix(g.math("MULTIPLY", scratch_mask, 0.5), roughness, rough * 0.7)
    bare = g.math("MAXIMUM", wear, g.math("MULTIPLY", scratch_mask, 0.6))
    metallic = g.mix(g.math("MULTIPLY", dirt, grime), g.mix(bare, coat_metal, 1.0), 0.25)
    height = g.math("SUBTRACT", g.math("MULTIPLY", g.noise(700.0, 2.0), 0.25), g.math("MULTIPLY", scratch_mask, 0.5))
    g.finish(colour, roughness, metallic, height, 0.05)


def _coated(g: Graph, paint: tuple[float, float, float], rough: float, chip_bias: float, under: tuple[float, float, float],
            under_metal: float, crackle: float) -> None:
    """Paint or glaze over a substrate: chips at worn edges and in a few scattered patches."""
    big = g.noise(48.0, 4.0, 0.62, offset=1.7)
    fine = g.noise(420.0, 3.0, 0.6, offset=4.1)
    edge = g.convex(0.0024)
    score = g.math("ADD", g.math("ADD", g.math("MULTIPLY", edge, 0.60), g.math("MULTIPLY", big, 0.70)),
                   g.math("MULTIPLY", fine, 0.30))
    chip = g.ramp(score, chip_bias, chip_bias + 0.035)
    halo = g.ramp(score, chip_bias - 0.12, chip_bias)
    dirt = g.ramp(g.math("MULTIPLY", g.cavity(0.0045), g.math("ADD", g.noise(220.0, 3.0), 0.6)), 0.28, 0.75)
    stain = g.ramp(g.noise(30.0, 5.0, 0.7, g.scaled((1.0, 1.0, 0.35)), 8.0), 0.52, 0.80)
    tone = g.mixc(g.math("MULTIPLY", stain, 0.55), paint, tuple(c * 0.66 for c in paint))
    tone = g.mixc(g.math("MULTIPLY", halo, 0.55), tone, (0.30, 0.22, 0.14))
    colour = g.mixc(chip, tone, under)
    colour = g.mixc(g.math("MULTIPLY", dirt, 0.8), colour, (0.04, 0.036, 0.03))
    cracks = g.node("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
    g.put(cracks.inputs["Vector"], g.object_pos)
    cracks.inputs["Scale"].default_value = 520.0
    crack_mask = g.math("MULTIPLY", g.math("SUBTRACT", 1.0, g.ramp(cracks.outputs[0], 0.0, 0.035)), crackle)
    colour = g.mixc(crack_mask, colour, tuple(c * 0.45 for c in paint))
    roughness = g.mix(chip, g.math("ADD", rough, g.math("MULTIPLY", stain, 0.18)), 0.52)
    roughness = g.mix(g.math("MULTIPLY", dirt, 0.8), roughness, 0.88)
    metallic = g.mix(chip, 0.0, under_metal)
    height = g.math("SUBTRACT", g.math("ADD", g.math("MULTIPLY", g.math("SUBTRACT", 1.0, chip), 1.0),
                                       g.math("MULTIPLY", g.noise(520.0, 2.0), 0.10)),
                    g.math("MULTIPLY", crack_mask, 0.3))
    g.finish(colour, roughness, metallic, height, 0.09)


def _braid(g: Graph) -> None:
    """Braided steel hose: a diagonal weave from the tube parameterisation (aux UV: turn, metres)."""
    uv = g.node("ShaderNodeSeparateXYZ")
    g.put(uv.inputs[0], g.aux_uv())
    turn = g.math("MULTIPLY", uv.outputs[0], 9.0)
    along = g.math("MULTIPLY", uv.outputs[1], 760.0)
    strands = []
    for sign in (1.0, -1.0):
        phase = g.math("ADD", turn, g.math("MULTIPLY", along, sign))
        strands.append(g.math("ABSOLUTE", g.math("SINE", g.math("MULTIPLY", phase, 3.14159))))
    weave = g.math("MAXIMUM", strands[0], strands[1])
    over = g.ramp(weave, 0.30, 0.95)
    colour = g.mixc(over, (0.07, 0.07, 0.075), (0.56, 0.57, 0.58))
    colour = g.mixc(g.math("MULTIPLY", g.cavity(0.004), 0.7), colour, (0.03, 0.03, 0.03))
    g.finish(colour, g.mix(over, 0.62, 0.36), g.mix(over, 0.55, 1.0), weave, 0.22)


def _dial(g: Graph, art: bpy.types.Image) -> None:
    image = g.node("ShaderNodeTexImage", image=art, extension="EXTEND")
    g.put(image.inputs[0], g.aux_uv())
    ink = g.math("SUBTRACT", 1.0, g.luma(image.outputs[0]))
    paper = g.mixc(g.ramp(g.noise(160.0, 4.0, 0.7), 0.35, 0.85), (0.80, 0.76, 0.64), (0.70, 0.65, 0.52))
    paper = g.mixc(g.math("MULTIPLY", g.ramp(g.noise(36.0, 3.0, 0.6, offset=2.0), 0.55, 0.85), 0.5), paper, (0.52, 0.45, 0.33))
    colour = g.mixc(g.math("MULTIPLY", ink, 0.94), paper, (0.03, 0.03, 0.035))
    g.finish(colour, 0.62, 0.0, g.math("MULTIPLY", g.noise(900.0, 2.0), 0.3), 0.02)


def _flat(g: Graph, colour: tuple[float, float, float], rough: float, metallic: float = 0.0, grain: float = 0.3) -> None:
    dirt = g.ramp(g.cavity(0.004), 0.3, 0.9)
    tone = g.mixc(g.math("MULTIPLY", dirt, 0.6), colour, tuple(c * 0.4 for c in colour))
    g.finish(tone, g.math("ADD", rough, g.math("MULTIPLY", g.math("SUBTRACT", g.noise(300.0, 3.0), 0.5), 0.12)), metallic,
             g.math("MULTIPLY", g.noise(800.0, 2.0), grain), 0.04)


def _skin(g: Graph, source: bpy.types.Image | None, port: dict[str, Any] | None) -> None:
    """Grey skin from the MakeHuman texture, with the healed scar ring around the wrist port."""
    if source is not None:
        image = g.node("ShaderNodeTexImage", image=source)
        g.put(image.inputs[0], g.aux_uv())
        grey = _grey(g, g.math("MULTIPLY", g.luma(image.outputs[0]), 0.60))
        base = g.mixc(0.14, grey, image.outputs[0])      # the clone's skin keeps a trace of warmth
    else:
        base = (0.30, 0.295, 0.29)
    pores = g.noise(1500.0, 2.0, 0.5)
    height = g.math("MULTIPLY", pores, 0.35)
    colour = base
    roughness: Socket = g.math("ADD", 0.50, g.math("MULTIPLY", pores, 0.14))
    if port is not None:
        offset = g.node("ShaderNodeVectorMath", operation="SUBTRACT")
        g.put(offset.inputs[0], g.object_pos)
        offset.inputs[1].default_value = tuple(port["centre"])
        distance = g.node("ShaderNodeVectorMath", operation="LENGTH")
        g.put(distance.inputs[0], offset.outputs[0])
        wobble = g.math("MULTIPLY", g.math("SUBTRACT", g.noise(380.0, 3.0), 0.5), 0.0030)
        d = g.math("ADD", distance.outputs[1], wobble)
        pucker = g.math("SUBTRACT", 1.0, g.ramp(d, 0.0112, 0.0150))          # raised lip against the barrel
        scar = g.math("SUBTRACT", 1.0, g.ramp(d, 0.0135, 0.0215))           # discoloured healed ring
        colour = g.mixc(g.math("MULTIPLY", scar, 0.55), base, (0.50, 0.40, 0.38))
        colour = g.mixc(g.math("MULTIPLY", pucker, 0.65), colour, (0.24, 0.19, 0.18))
        roughness = g.mix(scar, roughness, 0.36)
        height = g.math("ADD", height, g.math("MULTIPLY", pucker, 3.0))
    g.finish(colour, roughness, 0.0, height, 0.25)


def _grey(g: Graph, value: Socket) -> bpy.types.NodeSocket:
    node = g.node("ShaderNodeCombineColor")
    for index in range(3):
        g.put(node.inputs[index], value)
    return node.outputs[0]


def _fabric(g: Graph) -> None:
    """Grey wool-blend uniform sleeve: a fine twill from object-space waves."""
    waves = []
    for (sx, sy, sz) in ((2600.0, 1100.0, 0.0), (-1100.0, 2600.0, 2600.0)):
        wave = g.node("ShaderNodeTexWave", wave_type="BANDS", bands_direction="DIAGONAL")
        g.put(wave.inputs["Vector"], g.scaled((sx / 2000.0, sy / 2000.0, max(sz, 900.0) / 2000.0)))
        wave.inputs["Scale"].default_value = 1500.0
        waves.append(wave.outputs[1])
    weave = g.math("MULTIPLY", waves[0], waves[1])
    mottled = g.noise(90.0, 4.0, 0.65)
    colour = g.mixc(g.ramp(mottled, 0.3, 0.8), (0.150, 0.152, 0.158), (0.205, 0.207, 0.213))
    colour = g.mixc(g.math("MULTIPLY", weave, 0.35), colour, (0.26, 0.26, 0.265))
    folds = g.noise(22.0, 2.0, 0.4, g.scaled((1.0, 0.25, 1.0)), 5.0)
    height = g.math("ADD", g.math("MULTIPLY", weave, 0.6), g.math("MULTIPLY", folds, 9.0))
    g.finish(colour, 0.86, 0.0, height, 0.12)


def mask_material() -> bpy.types.Material:
    """Emits the two geometry masks: red = edge proximity, green = cavity."""
    material = bpy.data.materials.new("bake_masks")
    material.use_nodes = True
    g = Graph(material)
    bevel = g.node("ShaderNodeBevel", samples=8)
    bevel.inputs["Radius"].default_value = MASK_EDGE_RADIUS
    dot = g.node("ShaderNodeVectorMath", operation="DOT_PRODUCT")
    g.put(dot.inputs[0], bevel.outputs[0])
    g.put(dot.inputs[1], g._geometry.outputs["True Normal"])
    edge = g.ramp(g.math("SUBTRACT", 1.0, dot.outputs["Value"]), 0.0, 0.10, False)
    occlusion = g.node("ShaderNodeAmbientOcclusion", inside=False, only_local=False, samples=8)
    occlusion.inputs["Distance"].default_value = 0.0045
    packed = g.node("ShaderNodeCombineColor")
    g.put(packed.inputs[0], edge)
    g.put(packed.inputs[1], g.math("SUBTRACT", 1.0, occlusion.outputs["AO"], clamp=True))
    emission = g.node("ShaderNodeEmission")
    g.tree.links.new(packed.outputs[0], emission.inputs[0])
    g.tree.links.new(emission.outputs[0], g.node("ShaderNodeOutputMaterial").inputs[0])
    target = g.node("ShaderNodeTexImage", name="bake_target")
    g.tree.nodes.active = target
    return material


def build(library: Path | None, dial_art: bpy.types.Image, skin_source: bpy.types.Image | None,
          port: dict[str, Any] | None, masks: bpy.types.Image | None = None) -> dict[str, bpy.types.Material]:
    """Creates (or rebuilds in place) one material per surface type (see the `surf` property of the parts).
    Without `masks` the surfaces are unworn placeholders; call again once the mask atlas is baked."""
    Graph.masks = masks
    recipes = {
        "gunmetal": lambda g: _metal(g, library, (0.165, 0.168, 0.176), 0.50, 3.4, 0.85, photo_mix=0.45, wear_mm=2.4,
                                     coat_metal=0.5),
        "alu": lambda g: _metal(g, library, (0.62, 0.63, 0.64), 0.42, 1.25, 0.8, photo_mix=0.8, wear_mm=1.2, coat_metal=0.45),
        "steel": lambda g: _metal(g, library, (0.47, 0.48, 0.49), 0.36, 1.6, 0.8, photo_mix=0.6, wear_mm=2.0, coat_metal=0.7),
        "chrome": lambda g: _metal(g, library, (0.74, 0.74, 0.75), 0.13, 1.15, 0.5, photo_mix=0.12, wear_mm=1.0),
        "brass": lambda g: _metal(g, library, (0.58, 0.41, 0.17), 0.36, 1.45, 1.0, "brass_worn", 0.55),
        "enamel": lambda g: _coated(g, (0.56, 0.53, 0.43), 0.40, 0.61, (0.22, 0.22, 0.23), 1.0, 0.0),
        "ceramic": lambda g: _coated(g, (0.70, 0.70, 0.68), 0.22, 0.90, (0.40, 0.39, 0.37), 0.0, 0.0),
        "rubber": lambda g: _flat(g, (0.022, 0.022, 0.024), 0.78),
        "dark": lambda g: _flat(g, (0.012, 0.012, 0.013), 0.9, grain=0.0),
        "needle": lambda g: _flat(g, (0.030, 0.012, 0.010), 0.45, grain=0.0),
        "thread": lambda g: _flat(g, (0.035, 0.030, 0.028), 0.9, grain=0.0),
        "braid": _braid,
        "dial": lambda g: _dial(g, dial_art),
        "skin": lambda g: _skin(g, skin_source, port),
        "fabric": _fabric,
    }
    out: dict[str, bpy.types.Material] = {}
    for name, recipe in recipes.items():
        material = bpy.data.materials.get(f"bake_{name}") or bpy.data.materials.new(f"bake_{name}")
        material.use_nodes = True
        recipe(Graph(material))
        out[name] = material
    # Look-dev only materials for the parts that get shader materials in Godot
    glass = bpy.data.materials.get("T01_Glass") or bpy.data.materials.new("T01_Glass")
    glass.use_nodes = True
    bsdf = glass.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Transmission Weight"].default_value = 1.0
    bsdf.inputs["Roughness"].default_value = 0.04
    bsdf.inputs["Base Color"].default_value = (0.92, 0.95, 0.96, 1.0)
    out["glass"] = glass
    crystal = bpy.data.materials.get("T01_Crystal") or bpy.data.materials.new("T01_Crystal")
    crystal.use_nodes = True
    bsdf = crystal.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Transmission Weight"].default_value = 1.0
    bsdf.inputs["Roughness"].default_value = 0.02
    bsdf.inputs["IOR"].default_value = 1.55
    bsdf.inputs["Transmission Weight"].default_value = 0.55      # milky enough to read on the grey look-dev backdrop
    bsdf.inputs["Base Color"].default_value = (0.93, 0.95, 0.97, 1.0)
    bsdf.inputs["Emission Color"].default_value = (0.9, 0.95, 1.0, 1.0)
    bsdf.inputs["Emission Strength"].default_value = 0.12
    out["crystal"] = crystal
    barcode = bpy.data.materials.get("T01_Barcode") or bpy.data.materials.new("T01_Barcode")
    barcode.use_nodes = True
    g = Graph(barcode)
    uv = g.node("ShaderNodeSeparateXYZ")
    g.put(uv.inputs[0], g.node("ShaderNodeUVMap", uv_map="UVMap").outputs[0])
    bars = g.ramp(g.math("SINE", g.math("MULTIPLY", uv.outputs[0], 150.0)), -0.2, 0.1, False)
    position = g.node("ShaderNodeSeparateXYZ")
    g.put(position.inputs[0], g.object_pos)
    is_past = g.math("GREATER_THAN", position.outputs[1], -0.019)
    lit = g.math("LESS_THAN", uv.outputs[0], g.mix(is_past, 1.0, 0.58))
    colour = g.mixc(is_past, (1.0, 0.38, 0.05), (0.13, 0.48, 1.0))
    emission = g.node("ShaderNodeEmission")
    g.put(emission.inputs[0], colour)
    g.put(emission.inputs[1], g.math("MULTIPLY", bars, g.mix(lit, 0.12, 5.0)))
    g.tree.links.new(emission.outputs[0], g.node("ShaderNodeOutputMaterial").inputs[0])
    out["barcode"] = barcode
    return out


def set_channel(materials: dict[str, bpy.types.Material], channel: str, target: bpy.types.Image | None) -> None:
    """Routes every bake material's output: 'beauty', 'albedo' or 'orm'; sets the bake target image."""
    for material in materials.values():
        nodes = material.node_tree.nodes
        if "out" not in nodes:
            continue
        source = {"beauty": "bsdf", "albedo": "emit_albedo", "orm": "emit_orm"}[channel]
        material.node_tree.links.new(nodes[source].outputs[0], nodes["out"].inputs[0])
        nodes["bake_target"].image = target
        nodes.active = nodes["bake_target"]
