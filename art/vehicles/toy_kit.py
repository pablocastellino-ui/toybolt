"""Funciones comunes de los vehículos de metal a escala: malla, horneado, detalle por texel,
texturas, vista previa y exportación. Las usan build_hatch.py y build_plane.py.

Opciones tras "--": [--size 2048] [--out carpeta] [--cache mapas.npz] [--preview imagen]
[--blend escena.blend]. Con --cache, los mapas base se guardan la primera vez; si el archivo
ya existe, solo se recalculan las texturas. Borrarlo al cambiar la malla.
"""
import math
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor

import blf
import bmesh
import bpy
import imbuf
import numpy as np
from mathutils import Matrix, Vector

(BODY, INTERIOR, WELL, TRIM, CHROME, HEADLIGHT, TAILLIGHT, AMBER, BASE, STEEL, TIRE, RIM,
 GLASS, GRILLE, PLATE) = range(1, 16)

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def option(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


SIZE = int(option("--size", "2048"))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CACHE = option("--cache", "")
START = time.time()
NAME = OUT = ""


def configure(name):
    """Nombre del vehículo: define la carpeta y el prefijo de los archivos."""
    global NAME, OUT
    NAME = name
    OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/vehicles", name)))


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


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = ob.data.name = name
    return ob


def fillet(points, radii, steps=3):
    """Polilínea con esquinas redondeadas; steps es un número o uno por esquina."""
    out = [points[0]]
    for i in range(1, len(points) - 1):
        a, p, b = (np.array(points[i + k], float) for k in (-1, 0, 1))
        r = min(radii[i], .45 * np.linalg.norm(a - p), .45 * np.linalg.norm(b - p))
        a, b = p + (a - p) / np.linalg.norm(a - p) * r, p + (b - p) / np.linalg.norm(b - p) * r
        for t in np.linspace(0, 1, (steps[i] if isinstance(steps, list) else steps) + 1):
            out.append(tuple((1 - t) ** 2 * a + 2 * t * (1 - t) * p + t * t * b))
    return out + [points[-1]]


def loft(name, sections, part):
    """Une secciones (y, media sección) en un sólido cerrado."""
    bm = bmesh.new()
    rings = []
    for y, half in sections:
        ring = half + [(-x, z) for x, z in reversed(half[1:-1])]
        rings.append([bm.verts.new((x, y, z)) for x, z in ring])
    count = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(count):
            bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
    for ring in (rings[0], rings[-1]):
        # La base es recta: su punto medio va en la primera tira, sin un triángulo nulo.
        bm.faces.new([ring[0], ring[1], ring[2], ring[-2], ring[-1]])
        for i in range(2, count // 2):
            quad = [ring[i], ring[i + 1], ring[(count - i - 1) % count], ring[(count - i) % count]]
            bm.faces.new(list(dict.fromkeys(quad)))
    return new_object(name, bm, part)


def prism(name, outline, axis, low, high, part, radius=.045):
    """Contorno redondeado extruido sobre X o Y."""
    closed = [outline[-1]] + outline + [outline[0]]
    points = fillet(closed, [radius] * len(closed))[1:-1]
    bm = bmesh.new()
    rings = []
    for d in (low, high):
        rings.append([bm.verts.new((d, a, b) if axis == "X" else (a, d, b)) for a, b in points])
    count = len(points)
    for i in range(count):
        bm.faces.new((rings[0][i], rings[0][(i + 1) % count], rings[1][(i + 1) % count],
                      rings[1][i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[1])
    return new_object(name, bm, part)


def subtract(target, cutter):
    modifier = target.modifiers.new("Cut", "BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.solver = "EXACT"
    modifier.object = cutter
    apply(target)
    bpy.data.objects.remove(cutter)


def patch(name, corner, columns=6, rows=3):
    """Vidrio: malla rectangular a partir de corner(u, v), con u y v entre 0 y 1."""
    bm = bmesh.new()
    grid = [[bm.verts.new(corner(i / columns, j / rows)) for i in range(columns + 1)]
            for j in range(rows + 1)]
    for a, b in zip(grid, grid[1:]):
        for i in range(columns):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    return new_object(name, bm, GLASS)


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


FONT = {"T": "1f04040404", "O": "0e1111110e", "Y": "110a040404", "B": "1e111e111e",
        "L": "101010101f", "0": "0e1315190e", "1": "040c04040e", "4": "0a121f0202",
        "6": "0e101e110e", ":": "0004000400", " ": "0000000000"}


def text(u, v, words, cu, cv, height):
    """Máscara de un texto de puntos de 5 x 5, centrado en (cu, cv)."""
    cell = height / 5
    column = np.floor((u - cu) / cell + len(words) * 3 - .5).astype(int)
    row = np.floor((cv + height / 2 - v) / cell).astype(int)
    inside = (column >= 0) & (column < len(words) * 6) & (row >= 0) & (row < 5)
    bits = np.zeros((5, len(words) * 6))
    for i, letter in enumerate(words):
        for r in range(5):
            value = int(FONT[letter][r * 2:r * 2 + 2], 16)
            for c in range(5):
                bits[r, i * 6 + c] = value >> (4 - c) & 1
    return np.where(inside, bits[np.clip(row, 0, 4), np.clip(column, 0, bits.shape[1] - 1)], 0)


def lettering(words, pixels=160):
    """Texto con la fuente de Blender, como arreglo de cobertura recortado al dibujo."""
    size = (int(pixels * len(words)), pixels * 2)
    buffer = imbuf.new(size)
    blf.size(0, pixels)
    blf.color(0, 1, 1, 1, 1)
    blf.position(0, pixels * .3, pixels * .5, 0)
    with blf.bind_imbuf(0, buffer):
        blf.draw_buffer(0, words)
    path = os.path.join(bpy.app.tempdir, "lettering.png")
    imbuf.write(buffer, filepath=path)
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    values = np.empty(size[0] * size[1] * 4, np.float32)
    image.pixels.foreach_get(values)
    bpy.data.images.remove(image)
    ink = values.reshape(size[1], size[0], 4)[..., 0]
    rows, columns = np.flatnonzero(ink.max(1) > .5), np.flatnonzero(ink.max(0) > .5)
    return ink[rows[0]:rows[-1] + 1, columns[0]:columns[-1] + 1]


def stamp(u, v, ink, cu, cv, height):
    """Coloca un texto de lettering() con esa altura de letra, centrado en (cu, cv)."""
    scale = ink.shape[0] / height
    column = np.round((u - cu) * scale + ink.shape[1] / 2).astype(int)
    row = np.round((v - cv) * scale + ink.shape[0] / 2).astype(int)
    inside = (column >= 0) & (column < ink.shape[1]) & (row >= 0) & (row < ink.shape[0])
    return np.where(inside, ink[np.clip(row, 0, ink.shape[0] - 1),
                                np.clip(column, 0, ink.shape[1] - 1)], 0)


def outline_distance(u, v, points):
    """Distancia con signo a un polígono convexo; negativa adentro."""
    center = np.mean(points, axis=0)
    distance = np.full(u.shape, -10, np.float32)
    for a, b in zip(points, points[1:] + points[:1]):
        normal = np.array([b[1] - a[1], a[0] - b[0]]) / math.dist(a, b)
        if normal @ (center - a) > 0:
            normal = -normal
        distance = np.maximum(distance, (u - a[0]) * normal[0] + (v - a[1]) * normal[1])
    return distance


def fingerprint(u, v, cu, cv, turn, seed, p):
    """Huella: óvalo con crestas curvas y borde irregular."""
    du, dv = u - cu, v - cv
    a = du * math.cos(turn) + dv * math.sin(turn)
    b = -du * math.sin(turn) + dv * math.cos(turn)
    oval = np.hypot(a / .075, b / .10)
    ridges = .5 + .5 * np.sin(np.hypot(a, (b + .03) * .75) * 620 + noise(p, 14, seed) * 9)
    pressure = smooth(.25, .6, noise(p, 22, seed + 1))
    return smooth(1, .7, oval) * (.35 + .65 * ridges) * pressure


class Layers:
    """Capas de textura y las operaciones que las escriben en el lugar."""

    def __init__(self, p):
        shape = p.shape[:-1]
        self.albedo = np.zeros(shape + (3,), np.float32) + color("#6E747C")
        self.rough = np.full(shape, .35, np.float32)
        self.metal, self.coat, self.paint, self.stripe, self.height, self.cavity = (
            np.zeros(shape, np.float32) for _ in range(6))

    def fill(self, mask, code, roughness, metallic=0.0, clear=0.0):
        k = mask.astype(np.float32)
        self.albedo[:] = self.albedo * (1 - k[..., None]) + color(code) * k[..., None]
        for channel, value in ((self.rough, roughness), (self.metal, metallic), (self.coat, clear)):
            channel[:] = channel * (1 - k) + value * k
        self.paint[:] = self.paint * (1 - k)
        self.stripe[:] = self.stripe * (1 - k)

    def groove(self, distance, mask, width=.013, depth=.014):
        """Unión ancha y de fondo redondeado: la pintura gruesa rellena el canto."""
        k = (1 - smooth(width * .3, width, np.abs(distance))) * mask
        self.height[:] -= k * depth
        self.cavity[:] = np.maximum(self.cavity, k)

    def screw(self, u, v, cu, cv, radius, mask, turn=.5):
        du, dv = u - cu, v - cv
        d = np.hypot(du, dv)
        inside = (d < radius * 1.25) & mask
        ru = du * math.cos(turn) + dv * math.sin(turn)
        rv = -du * math.sin(turn) + dv * math.cos(turn)
        cross = np.minimum(np.maximum(np.abs(ru) - radius * .16, np.abs(rv) - radius * .62),
                           np.maximum(np.abs(rv) - radius * .16, np.abs(ru) - radius * .62))
        slot = smooth(.004, -.004, cross) * inside
        self.height[:] += np.where(inside, smooth(radius, radius * .8, d) * .012, 0) - slot * .02
        self.cavity[:] = np.maximum(self.cavity, slot)
        self.cavity[:] = np.maximum(self.cavity, np.where(inside, smooth(radius * .85, radius * 1.05, d)
                                                * smooth(radius * 1.25, radius * 1.05, d), 0))


# --- Texturas ------------------------------------------------------------------------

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


def write_textures(maps, paint_maps):
    # Solo los texels ocupados, en tiras repartidas entre hilos (numpy libera el GIL).
    used = np.flatnonzero(maps["covered"])
    flat = {key: value.reshape(SIZE * SIZE, *value.shape[2:]) for key, value in maps.items()}
    strips = [{key: value[k] for key, value in flat.items()} for k in np.array_split(used, 24)]
    with ThreadPoolExecutor(6) as pool:
        results = list(pool.map(paint_maps, strips))
    layers = []
    for pieces in zip(*results):
        layer = np.zeros((SIZE * SIZE,) + pieces[0].shape[1:], np.float32)
        layer[used] = np.concatenate(pieces)
        layers.append(layer.reshape((SIZE, SIZE) + pieces[0].shape[1:]))
    albedo, ao, rough, metal, paint, stripe, coat, height, chips = layers
    print("pintura saltada: %.1f %% de la superficie pintada"
          % (100 * chips.sum() / max(1, (paint > 0).sum() + chips.sum())))
    log("detalle")
    save(NAME + "_albedo", albedo)
    save(NAME + "_orm", np.stack([ao, rough, metal], -1))
    save(NAME + "_normal", normal_map(height, texel_size(maps["p"], maps["covered"])))
    save(NAME + "_mask", np.stack([paint, stripe, coat], -1))
    log("texturas")


# --- Vista previa y exportación ------------------------------------------------------

def principled(name, paint_code, glass=False):
    """Material Principled BSDF con los mismos mapas que usa el sombreador del juego."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")

    def texture(suffix, space="Non-Color"):
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(OUT, "%s_%s.png" % (NAME, suffix)),
                                          check_existing=True)
        node.image.colorspace_settings.name = space
        return node.outputs["Color"]

    def split(socket):
        node = nodes.new("ShaderNodeSeparateColor")
        links.new(socket, node.inputs[0])
        return node.outputs

    def calc(operation, a, b):
        node = nodes.new("ShaderNodeMath")
        node.operation = operation
        for i, value in enumerate((a, b)):
            if isinstance(value, (int, float)):
                node.inputs[i].default_value = value
            else:
                links.new(value, node.inputs[i])
        return node.outputs[0]

    def mix(factor, a, b):
        node = nodes.new("ShaderNodeMix")
        node.data_type = "RGBA"
        links.new(factor, node.inputs[0])
        for i, value in ((6, a), (7, b)):
            if isinstance(value, tuple):
                node.inputs[i].default_value = value
            else:
                links.new(value, node.inputs[i])
        return node.outputs[2]

    def linear(code):
        return tuple(float(((c + .055) / 1.055) ** 2.4 if c > .04045 else c / 12.92)
                     for c in color(code)) + (1.0,)

    orm, mask = split(texture("orm")), split(texture("mask"))
    normal = nodes.new("ShaderNodeNormalMap")
    links.new(texture("normal"), normal.inputs["Color"])
    links.new(orm[1], shader.inputs["Roughness"])
    links.new(normal.outputs[0], shader.inputs["Normal"])
    if glass:
        shader.inputs["Base Color"].default_value = (.55, .62, .64, 1)
        shader.inputs["Transmission Weight"].default_value = 1
        shader.inputs["IOR"].default_value = 1.49
        return material
    # Escamas: celdas diminutas que inclinan la normal y varían el metálico.
    cells = nodes.new("ShaderNodeTexVoronoi")
    cells.inputs["Scale"].default_value = 160
    place = nodes.new("ShaderNodeTexCoord")
    links.new(place.outputs["Object"], cells.inputs["Vector"])
    flake = split(cells.outputs["Color"])
    painted = mix(mask[1], linear(paint_code), linear("#F6EFE0"))
    links.new(mix(mask[0], texture("albedo", "sRGB"), painted), shader.inputs["Base Color"])
    solid = calc("MULTIPLY", mask[0], calc("SUBTRACT", 1, mask[1]))
    sparkle = calc("MULTIPLY", solid, calc("ADD", .25, calc("MULTIPLY", flake[0], .35)))
    links.new(calc("MAXIMUM", orm[2], sparkle), shader.inputs["Metallic"])
    links.new(mask[2], shader.inputs["Coat Weight"])
    shader.inputs["Coat Roughness"].default_value = .06
    shader.inputs["Coat IOR"].default_value = 1.5
    return material


def preview(body, moving, glass, places, image, blend):
    """places: posición y giro en Z de cada copia de la pieza móvil."""
    scene = bpy.context.scene
    paint = principled("Pintura", "#AD0D13")
    for ob, material in ((body, paint), (moving, paint), (glass, principled("Vidrio", "", True))):
        ob.data.materials.clear()
        ob.data.materials.append(material)
    for place, turn in places:
        copy = moving.copy()
        copy.location = place
        copy.rotation_euler.z = turn
        bpy.context.collection.objects.link(copy)
    moving.hide_render = True
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -1.15))
    table = bpy.data.materials.new("Mesa")
    table.use_nodes = True
    surface = next(node for node in table.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    surface.inputs["Base Color"].default_value = (.42, .33, .24, 1)
    surface.inputs["Roughness"].default_value = .45
    bpy.context.object.data.materials.append(table)
    world = bpy.data.worlds.new("Estudio")
    scene.world = world
    world.use_nodes = True
    next(node for node in world.node_tree.nodes if node.type == "BACKGROUND") \
        .inputs["Color"].default_value = (.16, .17, .19, 1)
    for place, size, power in (((-4, 3, 6), 5, 420), ((5, 2, 3), 2.5, 120), ((0, -6, 4), 3, 160)):
        lamp = bpy.data.objects.new("Softbox", bpy.data.lights.new("Softbox", "AREA"))
        lamp.data.energy, lamp.data.size = power, size
        lamp.location = place
        lamp.rotation_euler = (-Vector(place)).to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(lamp)
    camera = bpy.data.objects.new("Macro", bpy.data.cameras.new("Macro"))
    camera.data.lens = 85
    bpy.context.collection.objects.link(camera)
    scene.camera = camera
    scene.render.resolution_x, scene.render.resolution_y = 1100, 700
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    views = {"frente": (-6.2, 7.2, 2.6), "atras": (6.0, -7.4, 3.0), "lado": (-10, 0, .5),
             "abajo": (-3.5, 2.5, -9)}
    for name, place in views.items():
        camera.location = place
        camera.rotation_euler = (Vector((0, 0, -.45)) - camera.location) \
            .to_track_quat("-Z", "Y").to_euler()
        bpy.data.objects["Plane"].hide_render = name == "abajo"
        if image:
            scene.render.filepath = "%s_%s.png" % (os.path.splitext(image)[0], name)
            bpy.ops.render.render(write_still=True)
    if blend:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(blend))


def split_lamps(ob, lamp):
    """Faros, pilotos y balizas pasan a un segundo material, con las mismas UV y texturas.
    Se llama después de hornear: bake() deja un solo material."""
    part = ob.data.attributes.get("part")
    assert part and part.domain == "FACE" and len(part.data) == len(ob.data.polygons), \
        "falta el atributo por cara \"part\""
    values = np.empty(len(part.data), np.int32)
    part.data.foreach_get("value", values)
    lit = np.isin(values, (HEADLIGHT, TAILLIGHT, AMBER))
    if lit.any():
        ob.data.materials.append(lamp)
        ob.data.polygons.foreach_set("material_index", lit.astype(np.int32))
        ob.data.update()


def run(build, paint_maps, places):
    """build() devuelve carrocería, pieza móvil (rueda o hélice) y vidrio."""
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

    image, blend = option("--preview", ""), option("--blend", "")
    if CACHE and os.path.exists(CACHE) and not (image or blend):
        write_textures(dict(np.load(CACHE)), paint_maps)
        return
    objects = body, moving, glass = build()
    for ob in objects:
        ob.modifiers.new("Triangulate", "TRIANGULATE").keep_custom_normals = True
        apply(ob)
        print(ob.name, "triangulos", len(ob.data.polygons), "medidas",
              [round(v, 2) for v in ob.dimensions])
    print("total", len(body.data.polygons) + len(glass.data.polygons)
          + len(places) * len(moving.data.polygons))
    unwrap(objects)
    log("malla")
    if CACHE and os.path.exists(CACHE):
        maps = dict(np.load(CACHE))
    else:
        moving.location.x, glass.location.x = 20, 40  # Lejos, para que no se ocluyan entre sí.
        maps = base_maps(objects)
        moving.location.x = glass.location.x = 0
        if CACHE:
            np.savez(CACHE, **maps)
    write_textures(maps, paint_maps)

    # Materiales: el opaco, compartido por carrocería y ruedas, el de las lámparas de la
    # carrocería y el del vidrio.
    # Van sin texturas: el juego pone las suyas y reconoce cada superficie por el nombre.
    opaque, clear, lamp = (bpy.data.materials.new(name) for name in ("Opaque", "Glass", "Lamp"))
    for material in (opaque, clear, lamp):
        material.use_backface_culling = True
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.data.materials.clear()
        ob.data.materials.append(clear if ob == glass else opaque)
        ob.select_set(True)
    split_lamps(body, lamp)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True,
                              export_normals=True, export_tangents=True,
                              export_materials="EXPORT", export_animations=False)
    if image or blend:
        preview(body, moving, glass, places, image, blend)
        log("vista previa")
