"""Construye el auto "coupe": malla, UV y texturas del acabado de juguete (RF-79, DT-08).

Uso: blender --background --factory-startup --python art/vehicles/build_coupe.py -- \
         [--size 2048] [--out client/assets/vehicles/coupe] [--cache mapas.npz]

Con --cache, los mapas base se guardan la primera vez; si el archivo ya existe, solo se
recalculan las texturas. Borrarlo al cambiar la malla.

Ejes de Blender: X derecha, Y frente, Z arriba. El glTF los convierte a -Z como frente.
El origen es el centro del vehículo; el suelo queda en Z = -1.15.
Los detalles se calculan por texel a partir de su posición, no con geometría.
"""
import math
import os
import sys
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

BODY, CABIN, WING, CHROME, HEADLIGHT, TAILLIGHT, SCOOP, WELL, BLACK, TIRE, RIM = range(1, 12)
AXLE_Y, AXLE_Z, WHEEL_X, WHEEL_R = 0.95, -0.70, 0.85, 0.45
BASE_Z = -0.64  # Unión entre la carrocería de metal y la base de plástico.

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def option(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


SIZE = int(option("--size", "2048"))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/vehicles/coupe")))
CACHE = option("--cache", "")
START = time.time()


def log(text):
    print("[%5.1f s] %s" % (time.time() - START, text), flush=True)


# --- Malla ---------------------------------------------------------------------------

def new_object(name, bm, part):
    layer = bm.faces.layers.int.get("part") or bm.faces.layers.int.new("part")
    for face in bm.faces:
        face[layer] = part
        face.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    return ob


def apply(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    for modifier in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def bevel(ob, width, segments=2):
    modifier = ob.modifiers.new("Bevel", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    modifier.angle_limit = math.radians(40)
    modifier.harden_normals = True
    apply(ob)
    return ob


def box(name, center, size, part, width=0.02, tilt=0.0, segments=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    matrix = Matrix.Translation(center) @ Matrix.Rotation(tilt, 4, "X") \
        @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
    return bevel(new_object(name, bm, part), width, segments)


def tube(name, center, radius, depth, part, axis="Y", segments=20, width=0.012, hollow=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius,
                          radius2=radius, depth=depth)
    turn = Matrix.Rotation(math.pi / 2, 4, "X" if axis == "Y" else "Y")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ turn, verts=bm.verts)
    if hollow:
        caps = [f for f in bm.faces if len(f.verts) > 4]
        for cap in caps:
            bmesh.ops.inset_region(bm, faces=[cap], thickness=radius * 0.25, depth=0.0)
            bmesh.ops.translate(bm, verts=cap.verts, vec=-cap.normal * hollow)
    return bevel(new_object(name, bm, part), width, 1)


def build_shell():
    # y, medio ancho, base, hombro, cubierta
    stations = [
        (1.55, .72, -.76, -.40, -.38), (1.45, .84, -.82, -.24, -.26),
        (1.20, .93, -.84, -.06, -.18), (0.95, .96, -.84, -.01, -.15),
        (0.60, .92, -.84, -.09, -.14), (0.25, .85, -.84, -.21, -.13),
        (-0.20, .85, -.84, -.21, -.12), (-0.60, .93, -.84, -.08, -.12),
        (-0.95, .98, -.84, -.01, -.10), (-1.25, .95, -.83, -.05, -.10),
        (-1.45, .88, -.80, -.13, -.12), (-1.53, .80, -.76, -.20, -.17),
    ]
    bm = bmesh.new()
    rings = []
    for y, w, zb, zs, zt in stations:
        half = [(0, zb), (.6 * w, zb), (.93 * w, zb + .03), (w, zb + .22), (w, zs - .06),
                (.88 * w, zs + .02), (.6 * w, zt), (0, zt + .02)]
        ring = half + [(-x, z) for x, z in reversed(half[1:-1])]
        rings.append([bm.verts.new((x, y, z)) for x, z in ring])
    count = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(count):
            bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
    for ring in (rings[0], rings[-1]):
        for i in range(count // 2):
            quad = [ring[i], ring[i + 1], ring[(count - i - 1) % count], ring[(count - i) % count]]
            bm.faces.new(list(dict.fromkeys(quad)))
    crease = bm.edges.layers.float.new("crease_edge")
    for ring in (rings[0], rings[-1]):
        for i in range(count):
            bm.edges.get((ring[i], ring[(i + 1) % count]))[crease] = 0.55
    shell = new_object("Shell", bm, BODY)
    shell.modifiers.new("Subd", "SUBSURF").levels = 2
    apply(shell)
    smooth = shell.copy()
    smooth.data = shell.data.copy()
    bpy.context.collection.objects.link(smooth)

    cutters = []
    for side in (-1, 1):
        for end in (-1, 1):
            cutters.append(tube("Cut", (side * 1.0, end * AXLE_Y, AXLE_Z), .53, .9, WELL,
                                axis="X", segments=36, width=0.0001))
    for cutter in cutters:
        modifier = shell.modifiers.new("Cut", "BOOLEAN")
        modifier.operation = "DIFFERENCE"
        modifier.solver = "EXACT"
        modifier.object = cutter
        apply(shell)
        bpy.data.objects.remove(cutter)
    # Las normales de la chapa se toman de la malla sin cortar, para que no se note el corte.
    group = shell.vertex_groups.new(name="skin")
    parts = shell.data.attributes["part"].data
    wells = {v for p in shell.data.polygons if parts[p.index].value == WELL for v in p.vertices}
    group.add([v.index for v in shell.data.vertices if v.index not in wells], 1.0, "REPLACE")
    shell.data.set_sharp_from_angle(angle=math.radians(40))
    transfer = shell.modifiers.new("Normals", "DATA_TRANSFER")
    transfer.object = smooth
    transfer.use_loop_data = True
    transfer.data_types_loops = {"CUSTOM_NORMAL"}
    transfer.loop_mapping = "POLYINTERP_NEAREST"
    transfer.vertex_group = "skin"
    apply(shell)
    bpy.data.objects.remove(smooth)
    return shell


CABIN_LOW = (-.22, .70, -.98, .46)   # z, medio ancho, y trasero, y delantero
CABIN_HIGH = (.40, .50, -.66, .06)


def build_cabin():
    bm = bmesh.new()
    rings = []
    for t in (0.0, 0.5, 1.0):
        z, w, back, front = (a + (b - a) * t for a, b in zip(CABIN_LOW, CABIN_HIGH))
        bulge = 0.03 if t == 0.5 else 0.0
        rings.append([bm.verts.new(p) for p in (
            (-w - bulge, back - bulge, z), (w + bulge, back - bulge, z),
            (w + bulge, front + bulge, z), (-w - bulge, front + bulge, z))])
    for a, b in zip(rings, rings[1:]):
        for i in range(4):
            bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    bm.faces.new(rings[-1])
    bm.faces.new(rings[0])
    return bevel(new_object("Cabin", bm, CABIN), 0.085, 4)


def lathe(profile, segments, part, name):
    """Perfil (radio, x) girado sobre el eje X."""
    bm = bmesh.new()
    rings = []
    for i in range(segments):
        a = math.tau * i / segments
        rings.append([bm.verts.new((x, r * math.cos(a), r * math.sin(a))) for r, x in profile])
    for i in range(segments):
        a, b = rings[i], rings[(i + 1) % segments]
        for j in range(len(profile) - 1):
            bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
    return new_object(name, bm, part)


def build_wheel():
    """El lado exterior mira a +X."""
    tire = lathe([(.27, -.17), (.36, -.195), (.42, -.18), (.45, -.13), (.45, 0), (.45, .13),
                  (.42, .18), (.36, .195), (.29, .175), (.27, .13)], 36, TIRE, "Tire")
    tire.data.set_sharp_from_angle(angle=math.radians(60))
    rim = lathe([(.285, .165), (.275, .175), (.255, .165), (.235, .06), (.02, .05)], 36, RIM,
                "Rim")
    back = lathe([(.275, -.165), (.02, -.12)], 18, BLACK, "Back")
    objects = [tire, rim, back]
    for i in range(5):
        a = math.tau * i / 5
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            outer = v.co.z > 0
            v.co = Vector((.085 + v.co.x * .07 + (.02 if outer else 0),
                           v.co.y * (.075 if outer else .11), .25 if outer else .04))
        bmesh.ops.transform(bm, matrix=Matrix.Rotation(a, 4, "X"), verts=bm.verts)
        objects.append(bevel(new_object("Spoke", bm, RIM), .012, 2))
    objects.append(tube("Hub", (.10, 0, 0), .075, .11, RIM, axis="X", segments=20, width=.018))
    return join(objects, "Wheel")


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = ob.data.name = name
    return ob


def build_body():
    objects = [build_shell(), build_cabin()]
    objects.append(box("Scoop", (0, .82, -.13), (.42, .46, .15), SCOOP, .035, -.06, 3))
    objects.append(box("Wing", (0, -1.42, .235), (1.78, .42, .055), WING, .02, .1))
    for side in (-1, 1):
        objects.append(box("Plate", (side * .90, -1.42, .23), (.05, .50, .24), BLACK, .02))
        objects.append(box("Post", (side * .55, -1.32, .05), (.06, .20, .36), BLACK, .015, .2))
        objects.append(tube("Head", (side * .50, 1.52, -.55), .115, .13, HEADLIGHT, segments=24))
        objects.append(box("Tail", (side * .52, -1.535, -.33), (.38, .08, .13), TAILLIGHT, .025))
        objects.append(tube("Pipe", (side * .30, -1.56, -.80), .062, .22, CHROME, hollow=.08))
        objects.append(box("Step", (side * .90, 0.0, -.80), (.10, .74, .09), CHROME, .03))
    objects.append(box("BumperF", (0, 1.59, -.74), (1.30, .11, .11), CHROME, .035, 0, 3))
    objects.append(box("BumperR", (0, -1.58, -.62), (1.44, .11, .13), CHROME, .035, 0, 3))
    return join(objects, "Body")


# --- Mapas base ----------------------------------------------------------------------

def unwrap(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
        if not ob.data.uv_layers:
            ob.data.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=8 / SIZE, margin_method="FRACTION", rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(objects, build, samples, name, kind="EMIT"):
    """Hornea la salida de build(nodos, enlaces) y devuelve la imagen como arreglo RGBA."""
    scene = bpy.context.scene
    scene.cycles.samples = samples
    image = bpy.data.images.new(name, SIZE, SIZE, float_buffer=True, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    emission = nodes.new("ShaderNodeEmission")
    links.new(emission.outputs[0], output.inputs["Surface"])
    links.new(build(nodes, links), emission.inputs["Color"])
    target = nodes.new("ShaderNodeTexImage")
    target.image = image
    nodes.active = target
    for ob in objects:
        ob.data.materials.clear()
        ob.data.materials.append(material)
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.bake(type=kind, margin=12, margin_type="EXTEND", use_clear=True)
    pixels = np.empty(SIZE * SIZE * 4, np.float32)
    image.pixels.foreach_get(pixels)
    log("horneado " + name)
    return pixels.reshape(SIZE, SIZE, 4)


def math_node(nodes, links, socket, scale, offset):
    node = nodes.new("ShaderNodeVectorMath")
    node.operation = "MULTIPLY_ADD"
    links.new(socket, node.inputs[0])
    node.inputs[1].default_value = (scale,) * 3
    node.inputs[2].default_value = (offset,) * 3
    return node.outputs[0]


def base_maps(objects):
    def position(nodes, links):
        node = nodes.new("ShaderNodeTexCoord")
        return math_node(nodes, links, node.outputs["Object"], .2, .5)

    def normal(nodes, links):
        node = nodes.new("ShaderNodeNewGeometry")
        return math_node(nodes, links, node.outputs["Normal"], .5, .5)

    def part(nodes, links):
        node = nodes.new("ShaderNodeAttribute")
        node.attribute_name = "part"
        return math_node(nodes, links, node.outputs["Color"], 1 / 16, 0)

    def occlusion(nodes, links):
        node = nodes.new("ShaderNodeAmbientOcclusion")
        node.samples = 8
        node.inputs["Distance"].default_value = .5
        return node.outputs["AO"]

    def edges(nodes, links):
        round_ = nodes.new("ShaderNodeBevel")
        round_.samples = 8
        round_.inputs["Radius"].default_value = .05
        geometry = nodes.new("ShaderNodeNewGeometry")
        dot = nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        links.new(round_.outputs[0], dot.inputs[0])
        links.new(geometry.outputs["Normal"], dot.inputs[1])
        return dot.outputs["Value"]

    raw = bake(objects, position, 1, "position")
    return {
        "covered": raw[..., 3] > .5,
        "p": (raw[..., :3] - .5) * 5,
        "n": bake(objects, normal, 1, "normal")[..., :3] * 2 - 1,
        "part": np.rint(bake(objects, part, 1, "part")[..., 0] * 16).astype(int),
        "ao": np.clip(bake(objects, occlusion, 48, "ao")[..., 0], 0, 1),
        "edge": np.clip((1 - bake(objects, edges, 24, "edge")[..., 0]) * 9, 0, 1),
    }


# --- Detalle por texel ---------------------------------------------------------------

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(p, scale, seed=0):
    """Ruido de valor en 3D, entre 0 y 1."""
    q = p * scale + seed * 17.3
    cell = np.floor(q).astype(np.int64)
    f = q - cell
    f = f * f * (3 - 2 * f)
    total = np.zeros(p.shape[:-1], np.float32)
    for corner in range(8):
        o = [(corner >> k) & 1 for k in range(3)]
        h = (cell[..., 0] + o[0]) * 374761393 + (cell[..., 1] + o[1]) * 668265263 \
            + (cell[..., 2] + o[2]) * 2147483647 + seed * 1274126177
        h = (h ^ (h >> 13)) * 1274126177 & 0x7FFFFFFF
        h = (h ^ (h >> 16)) & 0xFFFF
        weight = np.ones(p.shape[:-1], np.float32)
        for k in range(3):
            weight = weight * (f[..., k] if o[k] else 1 - f[..., k])
        total += weight * (h / 65535.0)
    return total


def rounded(u, v, cu, cv, hu, hv, r):
    """Distancia con signo a un rectángulo redondeado."""
    du, dv = np.abs(u - cu) - hu + r, np.abs(v - cv) - hv + r
    return np.hypot(np.maximum(du, 0), np.maximum(dv, 0)) + np.minimum(np.maximum(du, dv), 0) - r


def color(code):
    return np.array([int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)


def paint_maps(m):
    p, n, part = m["p"], m["n"], m["part"]
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ax = np.abs(x)
    shape = x.shape
    albedo = np.zeros(shape + (3,), np.float32) + color("#6E747C")
    rough = np.full(shape, .35, np.float32)
    metal = np.zeros(shape, np.float32)
    coat = np.zeros(shape, np.float32)
    paint = np.zeros(shape, np.float32)
    stripe = np.zeros(shape, np.float32)
    height = np.zeros(shape, np.float32)
    cavity = np.zeros(shape, np.float32)

    def fill(mask, code, roughness, metallic=0.0, clear=0.0):
        k = mask.astype(np.float32)
        albedo[:] = albedo * (1 - k[..., None]) + color(code) * k[..., None]
        for channel, value in ((rough, roughness), (metal, metallic), (coat, clear)):
            channel[:] = channel * (1 - k) + value * k
        paint[:] = paint * (1 - k)

    def groove(distance, mask, width=.011, depth=.011):
        k = (1 - smooth(width * .35, width, np.abs(distance))) * mask
        height[:] -= k * depth
        cavity[:] = np.maximum(cavity, k)

    def screw(u, v, cu, cv, radius, mask, turn=.5):
        du, dv = u - cu, v - cv
        d = np.hypot(du, dv)
        inside = (d < radius * 1.25) & mask
        height[:] += np.where(inside, smooth(radius, radius * .8, d) * .012, 0)
        ru = du * math.cos(turn) + dv * math.sin(turn)
        rv = -du * math.sin(turn) + dv * math.cos(turn)
        cross = np.minimum(np.maximum(np.abs(ru) - radius * .16, np.abs(rv) - radius * .62),
                           np.maximum(np.abs(rv) - radius * .16, np.abs(ru) - radius * .62))
        slot = smooth(.004, -.004, cross) * inside
        height[:] -= slot * .02
        fill((d < radius) & mask, "#A9ACB1", .3, 1.0)
        cavity[:] = np.maximum(cavity, slot)
        cavity[:] = np.maximum(cavity, np.where(inside, smooth(radius * .85, radius * 1.05, d)
                                                * smooth(radius * 1.25, radius * 1.05, d), 0))

    body = part == BODY
    cabin = part == CABIN
    painted = body | cabin | (part == WING) | (part == SCOOP)
    paint[painted], coat[painted] = 1, 1
    # Debajo de la pintura: suciedad, que asoma donde la máscara baja.
    albedo[painted] = color("#1A1512")
    top, side = n[..., 2] > .55, np.abs(n[..., 0]) > .5
    front, back = n[..., 1] > .5, n[..., 1] < -.5

    # Franjas dobles, impresas con bordes apenas irregulares.
    print_edge = (noise(p, 60, 3) - .5) * .008
    lines = smooth(.006, -.006, np.abs(ax - .17) - .085 + print_edge)
    stripe[:] = np.where((body | cabin | (part == WING) | (part == SCOOP)) & (n[..., 2] > .2),
                         lines, 0)

    # Uniones de la carrocería.
    groove(rounded(y, z, -.05, -.38, .37, .30, .07), body & side & (z < -.2), .013, .014)
    groove(rounded(x, y, 0, 1.0, .56, .42, .1), body & top, .013, .014)
    groove(rounded(x, y, 0, -1.22, .60, .2, .08), body & top, .013, .014)
    handle = rounded(y, z, -.30, -.30, .06, .017, .015)
    height += np.where(body & side, smooth(.008, -.004, handle) * .02, 0)
    fill(body & side & (handle < 0), "#C9CCD1", .15, 1.0)
    cap = np.hypot(y + .72, z + .27)
    groove(cap - .055, body & side, .009, .01)
    for end in (-1, 1):
        lip = np.hypot(y - end * AXLE_Y, z - AXLE_Z)
        height += np.where(body & side, smooth(.60, .57, lip) * .012, 0)
    # Base de plástico gris, separada por la unión.
    fill(body & (z < BASE_Z), "#3B4046", .55)
    groove(z - BASE_Z, body, .014, .02)
    for sy in (-.28, .28):
        screw(y, z, sy, -.715, .035, body & side, .3 + sy)
    for sx in (-.62, .62):
        screw(x, z, sx, -.45, .036, body & back, sx)
    # Parrilla y panel trasero.
    grille = rounded(x, z, 0, -.56, .30, .09, .04)
    inside = body & front & (grille < 0)
    fill(inside, "#1C1C1E", .5)
    height += np.where(inside, (np.sin(z * 170) > 0) * .012 - .02, 0)
    groove(grille, body & front, .012, .012)
    plate = rounded(x, z, 0, -.35, .20, .075, .02)
    fill(body & back & (plate < 0), "#F6EFE0", .35, 0, .4)
    fill(body & back & (np.abs(plate + .012) < .005), "#1B2430", .35)
    fill(body & back & (plate < -.02) & (np.abs(z + .35) < .035)
         & (np.abs(x) < .15) & (np.mod((x + z * .5) * 11, 1) < .5), "#1B2430", .35)

    # Vidrios oscuros con marco: sin conductor (dirección visual, sección 9).
    t = np.clip((z - CABIN_LOW[0]) / (CABIN_HIGH[0] - CABIN_LOW[0]), 0, 1)
    width = CABIN_LOW[1] + (CABIN_HIGH[1] - CABIN_LOW[1]) * t
    y_back = CABIN_LOW[2] + (CABIN_HIGH[2] - CABIN_LOW[2]) * t
    y_front = CABIN_LOW[3] + (CABIN_HIGH[3] - CABIN_LOW[3]) * t
    vertical = np.maximum(-.09 - z, z - .30)
    side_glass = np.maximum(vertical, np.maximum(y_back + .13 - y, y - y_front + .13))
    side_glass = np.maximum(side_glass, .028 - np.abs(y + .30))
    end_glass = np.maximum(vertical, ax - width + .11)
    glass_side = cabin & side
    glass_end = cabin & ~side & (np.abs(n[..., 1]) > .35)
    for mask, d in ((glass_side, side_glass), (glass_end, end_glass)):
        stripe[mask & (d < .012)] = 0
        fill(mask & (d < .012), "#1C1C1E", .6)
        fill(mask & (d < 0), "#10151C", .06, 0, 1.0)
        height -= np.where(mask, smooth(.004, -.004, d) * .008, 0)
    groove(z + .125, cabin, .010, .008)

    # Alerón: tornillos y línea de molde.
    wing = part == WING
    for sx in (-.55, .55):
        screw(x, y, sx, -1.38, .042, wing & top, sx * 2)
    fill((part == SCOOP) & front & (rounded(x, z, 0, -.115, .16, .04, .02) < 0), "#101012", .7)
    fill(part == BLACK, "#2B2E33", .5)
    fill(part == WELL, "#1A1B1D", .8)
    fill(part == CHROME, "#C9CCD1", .12, 1.0)
    pipe = np.hypot(ax - .30, z + .80)
    fill((part == CHROME) & (pipe < .045) & (y < -1.5), "#121214", .8)

    lamp = np.hypot(ax - .50, z + .55)
    fill(part == HEADLIGHT, "#C9CCD1", .12, 1.0)
    lens = (part == HEADLIGHT) & front & (lamp < .088)
    fill(lens, "#F6EFE0", .08, 0, 1.0)
    height += np.where(lens, np.cos(x * 210) * .002, 0)
    fill(part == TAILLIGHT, "#8E0B10", .10, 0, 1.0)
    height += np.where(part == TAILLIGHT, np.cos(x * 190) * .0025, 0)

    # Neumático: tacos, flanco con letras en relieve inventadas y línea de molde.
    tire = part == TIRE
    radius, angle = np.hypot(y, z), np.arctan2(z, y)
    fill(tire, "#1C1C1E", .85)
    tread = tire & (radius > .425)
    blocks = np.sin(angle * 30 + np.sign(x) * x * 9 + (x > 0) * math.pi / 2)
    cut = np.maximum(smooth(-.45, -.75, blocks) * (ax > .025), smooth(.014, .008, np.abs(ax - .075)))
    height -= np.where(tread, cut * .022, 0)
    cavity = np.maximum(cavity, np.where(tread, cut * .8, 0))
    wall = tire & (radius < .41) & (x > 0)
    height += np.where(wall & (np.abs(radius - .40) < .006), .008, 0)
    height += np.where(wall & (np.abs(radius - .355) < .018)
                       & (np.mod(angle * 3 / math.tau, 1) < .42)
                       & (np.mod(angle * 54 / math.tau, 1) < .62), .008, 0)
    fill(part == RIM, "#C9CCD1", .14, 1.0)
    fill((part == RIM) & (x < .075) & (radius < .235), "#17181A", .5)
    screw(y, z, 0, 0, .045, (part == RIM) & (x > .12), .4)

    # Uso leve: pintura saltada en aristas, rayones y polvo en los huecos.
    broad, fine = noise(p, 5, 1), noise(p, 46, 2) * .6 + noise(p, 110, 5) * .4
    chip = smooth(.62, .74, m["edge"] * .62 + fine * .42 + (broad - .5) * .55)
    scratch = np.zeros(shape, np.float32)
    rng = np.random.default_rng(5)
    for _ in range(46):
        center = np.array([rng.uniform(-.9, .9), rng.uniform(-1.5, 1.5), rng.uniform(-.6, .4)])
        along = rng.normal(size=3) * (.5, 1.6, .3)
        along /= np.linalg.norm(along)
        q = p - center
        s = q @ along
        away = np.linalg.norm(q - s[..., None] * along, axis=-1)
        length = rng.uniform(.05, .22)
        scratch = np.maximum(scratch, smooth(.0035, .0012, away) * (np.abs(s) < length) * .8)
    coated = painted & (paint > .5)
    chip = np.where(coated, chip, 0)
    scratch = np.where(coated, scratch, 0)
    bare = (chip > .5)
    albedo[:] = np.where(bare[..., None], color("#8F9297"), albedo)
    metal[bare], rough[bare], coat[bare] = 1, .42, 0
    paint[bare], stripe[bare] = 0, 0
    height -= chip * .004
    coat *= 1 - scratch
    rough += scratch * .25
    rough += (noise(p, 9, 8) - .5) * .10 * (metal < .5) + (noise(p, 70, 9) - .5) * .04
    print("pintura saltada: %.1f %% de la superficie pintada"
          % (100 * bare[m["covered"]].sum() / max(1, painted[m["covered"]].sum())))

    dirt = np.clip(cavity * .75 + smooth(.55, .2, m["ao"]) * .3, 0, 1)
    ao = m["ao"] * (1 - cavity * .6)
    shade = 1 - dirt * .55
    albedo *= shade[..., None]
    rough = np.clip(rough + dirt * .25, .05, 1)
    coat *= 1 - dirt
    return albedo, ao, rough, metal, paint * shade, stripe * paint, coat, height


def texel_size(p, covered):
    """Unidades por texel: las islas tienen la misma densidad."""
    step = np.linalg.norm(p[:, 1:] - p[:, :-1], axis=-1)
    good = covered[:, 1:] & covered[:, :-1] & (step > 0) & (step < .02)
    return float(np.median(step[good]))


def normal_map(height, unit):
    dv, du = np.gradient(height, unit)
    # Un salto grande es el borde entre dos islas.
    limit = 1.6
    du, dv = np.clip(du, -limit, limit), np.clip(dv, -limit, limit)
    vector = np.stack([-du, -dv, np.ones_like(du)], -1)
    vector /= np.linalg.norm(vector, axis=-1, keepdims=True)
    return vector * .5 + .5


def save(name, channels):
    image = bpy.data.images.new(name, SIZE, SIZE, alpha=channels.shape[-1] == 4)
    image.colorspace_settings.name = "Non-Color"
    pixels = np.ones((SIZE, SIZE, 4), np.float32)
    pixels[..., :channels.shape[-1]] = np.clip(channels, 0, 1)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = os.path.join(OUT, name + ".png")
    image.file_format = "PNG"
    image.save()
    return image


def write_textures(maps):
    albedo, ao, rough, metal, paint, stripe, coat, height = paint_maps(maps)
    log("detalle")
    save("coupe_albedo", albedo)
    save("coupe_orm", np.stack([ao, rough, metal], -1))
    save("coupe_normal", normal_map(height, texel_size(maps["p"], maps["covered"])))
    save("coupe_mask", np.stack([paint, stripe, coat], -1))
    log("texturas")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    preferences = bpy.context.preferences.addons["cycles"].preferences
    preferences.compute_device_type = "OPTIX"
    preferences.refresh_devices()
    for device in preferences.devices:
        device.use = device.type == "OPTIX"
    scene.cycles.device = "GPU"
    os.makedirs(OUT, exist_ok=True)

    if CACHE and os.path.exists(CACHE):
        write_textures(dict(np.load(CACHE)))
        return
    body, wheel = build_body(), build_wheel()
    for ob in (body, wheel):
        ob.modifiers.new("Triangulate", "TRIANGULATE").keep_custom_normals = True
        apply(ob)
    unwrap([body, wheel])
    log("malla")
    wheel.location.x = 20  # Lejos, para que no se ocluyan entre sí.
    maps = base_maps([body, wheel])
    wheel.location.x = 0
    if CACHE:
        np.savez(CACHE, **maps)
    write_textures(maps)

    empty = bpy.data.materials.new("Coupe")
    for ob in (body, wheel):
        ob.data.materials.clear()
        ob.data.materials.append(empty)
        ob.select_set(True)
        print(ob.name, "triangulos", len(ob.data.polygons), "medidas",
              [round(v, 2) for v in ob.dimensions])
    print("total con 4 ruedas", len(body.data.polygons) + 4 * len(wheel.data.polygons))
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "coupe.glb"), export_format="GLB",
                              use_selection=True, export_tangents=True,
                              export_materials="PLACEHOLDER", export_animations=False)


main()
