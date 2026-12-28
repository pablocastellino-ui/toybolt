"""Piezas comunes de los escenarios temáticos (docs/flujo-escenarios.md).

Cada pista tiene art/tracks/<id>/build_props.py, que importa este módulo, arma sus modelos y
llama a export(). 40 unidades = 1 metro. En Blender: +X este, +Y norte, +Z arriba. Godot lee
(x, y, z) = (x, z, -y): world() convierte las coordenadas de la pista.

Cada material lleva el nombre de una familia de client/presentation/theme_materials.gd, que
pone las texturas. El color va por vértice (lineal) y las UV están en unidades.

Nombres que el juego reconoce:
  loose_<id>      obstáculo suelto de content/movables/<id>.tres; origen en su centro
  jump_<model>    salto de "jumps"; origen al pie de la rampa, avance +X
  platform_<name> mueble o muro de "platforms"; en coordenadas de la pista
  support_<kind>  tramo de apoyo de SEGMENT u de alto que se apila; origen en su base
El resto se coloca con "objects" y "scatter".
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STEP = 2.0      # largo de cada tramo de la colisión de un salto
SEGMENT = 3.0   # alto de cada tramo de apoyo

# Rugosidad y metálico solo para ver el modelo en Blender.
FAMILIES = {
    "grass": (.95, 0), "soil": (.96, 0), "tiles": (.7, 0), "concrete": (.85, 0),
    "brick": (.9, 0), "cobble": (.8, 0), "asphalt": (.9, 0), "bark": (.95, 0),
    "planks": (.6, 0), "vinyl": (.35, 0), "carpet": (.98, 0), "sand": (.95, 0), "hay": (.9, 0),
    "wood": (.45, 0), "steel": (.32, 1), "ceramic": (.2, 0), "cloth": (.95, 0),
    "painted": (.5, 0), "plastic": (.38, 0), "stone": (.55, 0), "paper": (.9, 0),
    "plaster": (.95, 0), "leaf": (.6, 0), "foliage": (.7, 0), "water": (.05, 0),
    "glass": (.05, 0), "glow": (.5, 0),
}


def option(name, default):
    return ARGV[ARGV.index(name) + 1] if name in ARGV else default


def linear(code):
    values = [int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return Vector([v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in values])


def track_data(track_id):
    path = os.path.join(ROOT, "client/content/tracks", track_id, track_id + ".json")
    with open(path, encoding="utf-8") as source:
        return json.load(source)


def world(x, height, z):
    """Coordenadas de la pista (Godot) a Blender."""
    return Vector((x, -z, height))


def mottled(color, amount=.12, scale=.2, seed=0.0, other=None):
    """Color con manchas suaves; other: segundo color hacia el que se mezcla."""
    def tint(co):
        value = noise.noise(co * scale + Vector((seed, seed * 1.7, seed * .3)))
        base = color if other is None else color.lerp(other, min(1.0, max(0.0, .5 + value)))
        return base * (1.0 + value * amount)
    return tint


# --- Modelo -----------------------------------------------------------------
class Model:
    """Junta piezas en una sola malla con un material por familia."""

    def __init__(self, name):
        self.name = name
        self.parts = []

    def add(self, bm, family, tint, bevel=0.0, angle=35.0, sheet=False, segments=2,
            normals=None, facing=None):
        """tint: color fijo o función(posición). sheet: lámina, mira hacia arriba. normals:
        función(posición) que reemplaza las normales. facing: hacia dónde mira una lámina que
        no es horizontal (al revés, el mapa de luz la deja negra). Si bm ya trae UV, se
        respetan."""
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if sheet:
            bm.normal_update()
            if sum(face.normal.z for face in bm.faces) < 0:
                bmesh.ops.reverse_faces(bm, faces=bm.faces)
        if facing is not None:
            bm.normal_update()
            if sum(face.normal.dot(Vector(facing)) for face in bm.faces) < 0:
                bmesh.ops.reverse_faces(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new(f"{self.name}_{len(self.parts)}")
        bm.to_mesh(mesh)
        bm.free()
        if family not in bpy.data.materials:
            made = bpy.data.materials.new(family)
            made.use_nodes = True
            nodes, links = made.node_tree.nodes, made.node_tree.links
            shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
            shader.inputs["Roughness"].default_value = FAMILIES[family][0]
            shader.inputs["Metallic"].default_value = FAMILIES[family][1]
            source = nodes.new("ShaderNodeVertexColor")
            source.layer_name = "Color"
            links.new(source.outputs["Color"], shader.inputs["Base Color"])
        mesh.materials.append(bpy.data.materials[family])
        ob = bpy.data.objects.new(mesh.name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        if bevel:
            mod = ob.modifiers.new("Bevel", "BEVEL")
            mod.width, mod.segments, mod.limit_method = bevel, segments, "ANGLE"
            mod.angle_limit = math.radians(angle)
            with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
                bpy.ops.object.modifier_apply(modifier="Bevel")
        mesh = ob.data
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(angle))
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for vert in mesh.vertices:
            value = tint(vert.co) if callable(tint) else tint
            colors.data[vert.index].color = (*value, 1.0)
        # Proyección de caja por cara, en unidades.
        kept = "UVMap" in mesh.uv_layers
        uv = mesh.uv_layers["UVMap"] if kept else mesh.uv_layers.new(name="UVMap")
        for face in [] if kept else mesh.polygons:
            n = [abs(v) for v in face.normal]
            for loop in face.loop_indices:
                x, y, z = mesh.vertices[mesh.loops[loop].vertex_index].co
                uv.data[loop].uv = (x, y) if n[2] >= max(n[0], n[1]) else \
                    (x, z) if n[1] >= n[0] else (y, z)
        if normals is not None:
            mesh.normals_split_custom_set_from_vertices(
                [normals(vert.co) for vert in mesh.vertices])
        self.parts.append(ob)

    def finish(self):
        bpy.ops.object.select_all(action="DESELECT")
        for ob in self.parts:
            ob.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        if len(self.parts) > 1:
            bpy.ops.object.join()
        ob = self.parts[0]
        ob.name = ob.data.name = self.name
        return ob


# --- Formas -----------------------------------------------------------------
def grid(rows, bm=None):
    """Superficie entre filas de puntos de igual largo."""
    bm = bm or bmesh.new()
    verts = [[bm.verts.new(p) for p in row] for row in rows]
    for a, b in zip(verts, verts[1:]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], b[i], b[i + 1], a[i + 1]))
    return bm


def box(size, center, turn=0.0, tilt=0.0, roll=0.0):
    """Caja; turn gira sobre Z, tilt sobre Y y roll sobre X (radianes)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.transform(Matrix.Translation(center) @ Matrix.Rotation(turn, 4, "Z")
                 @ Matrix.Rotation(tilt, 4, "Y") @ Matrix.Rotation(roll, 4, "X")
                 @ Matrix.Diagonal((*size, 1)))
    return bm


def lathe(outline, center=(0, 0, 0), sides=40):
    """Sólido de revolución: outline es [(radio, z)], de abajo hacia arriba y por dentro."""
    bm = bmesh.new()
    rings = [[bm.verts.new((center[0] + r * math.cos(math.tau * i / sides),
                            center[1] + r * math.sin(math.tau * i / sides), center[2] + z))
              for i in range(sides)] for r, z in outline]
    for a, b in zip(rings, rings[1:]):
        for i in range(sides):
            bm.faces.new((a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]))
    if outline[0][0] > .001:
        bm.faces.new(rings[0])
    if outline[-1][0] > .001:
        bm.faces.new(rings[-1])
    return bm


def tube(points, radii, sides=10, flat=1.0, caps=True):
    """Tubo por una línea de puntos; radii: un radio o uno por punto."""
    points = [Vector(p) for p in points]
    radii = radii if isinstance(radii, (list, tuple)) else [radii] * len(points)
    bm = bmesh.new()
    rings = []
    for i, (p, r) in enumerate(zip(points, radii)):
        along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        side = along.cross(Vector((0, 0, 1)))
        side = Vector((1, 0, 0)) if side.length < .05 else side.normalized()
        up = side.cross(along)
        rings.append([bm.verts.new(p + side * r * math.cos(math.tau * k / sides)
                                   + up * r * flat * math.sin(math.tau * k / sides))
                      for k in range(sides)])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    if caps:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    return bm


def ball(radius, center, stretch=(1, 1, 1), lumps=0.0, detail=3, seed=0.0, grain=1.6):
    """Esfera deformada: piedra, fruta, mata."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=radius)
    offset = Vector((seed * 3.1, seed * 1.3, seed))
    for v in bm.verts:
        bump = 1.0 + noise.noise(v.co.normalized() * grain + offset) * lumps
        v.co = Vector((v.co.x * stretch[0], v.co.y * stretch[1], v.co.z * stretch[2])) * bump
        v.co += Vector(center)
    return bm


def ring(center, major, minor, axis="Z", sides=8, count=48):
    """Toro cerrado."""
    bm = bmesh.new()
    loops = []
    for i in range(count):
        a = math.tau * i / count
        row = []
        for k in range(sides):
            b = math.tau * k / sides
            reach = major + minor * math.cos(b)
            local = Vector((math.cos(a) * reach, math.sin(a) * reach, minor * math.sin(b)))
            if axis == "X":
                local = Vector((local.z, local.x, local.y))
            elif axis == "Y":
                local = Vector((local.x, local.z, local.y))
            row.append(bm.verts.new(Vector(center) + local))
        loops.append(row)
    for i in range(count):
        a, b = loops[i], loops[(i + 1) % count]
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    return bm


# --- Plantas ----------------------------------------------------------------
def blade(bm, base, angle, lean, length, width, bend=.5):
    """Hoja angosta: dos tramos que se doblan hacia afuera y terminan en punta."""
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    rows = []
    for i in range(3):
        t = i / 2
        spine = Vector(base) + out * (lean * t + bend * t * t) * length \
            + Vector((0, 0, length * (t - .3 * bend * t * t)))
        half = width * (1 - t * .9) / 2
        rows.append([spine - side * half, spine + side * half])
    grid(rows, bm)


def leaf(bm, center, size, turn, tip_up, roll=0.0):
    """Hoja ancha en punta, apenas plegada."""
    matrix = Matrix.Translation(center) @ Matrix.Rotation(turn, 4, "Z") \
        @ Matrix.Rotation(-tip_up, 4, "Y") @ Matrix.Rotation(roll, 4, "X")
    shape = [(0, 0, 0), (.3, .26, .05), (.68, .28, .06), (1, 0, 0), (.68, -.28, .06),
             (.3, -.26, .05)]
    verts = [bm.verts.new(matrix @ (Vector(p) * size)) for p in shape]
    middle = [bm.verts.new(matrix @ (Vector(p) * size)) for p in ((.3, 0, 0), (.68, 0, 0))]
    for face in ((0, "a", 1), ("a", "b", 2, 1), ("b", 3, 2), (0, 5, "a"), ("a", 5, 4, "b"),
                 ("b", 4, 3)):
        bm.faces.new([middle[0] if i == "a" else middle[1] if i == "b" else verts[i]
                      for i in face])


def _card(bm, uv, at, normal, size, spin, cell, bend):
    """Tarjeta con un ramito del atlas, apenas curvada."""
    side = normal.orthogonal().normalized()
    side.rotate(Matrix.Rotation(spin, 3, normal))
    up = normal.cross(side)
    column, row = cell % 2, cell // 2
    rows = []
    for j, v in enumerate((-.5, 0.0, .5)):
        push = normal * size * (bend if j == 1 else 0.0)
        rows.append([(bm.verts.new(at + side * size * u + up * size * v + push),
                      ((column + u + .5) / 2, (1 - row + v + .5) / 2)) for u in (-.5, .5)])
    for low, high in zip(rows, rows[1:]):
        corners = (low[0], low[1], high[1], high[0])
        face = bm.faces.new([vert for vert, _ in corners])
        for loop, (_, coord) in zip(face.loops, corners):
            loop[uv].uv = coord


def cards(model, spots, size, color, seed, origin, shade=None):
    """Follaje: tarjetas en los lugares dados (punto, hacia afuera, tono). Las normales salen
    del centro de la copa: se sombrea como un volumen, no como láminas sueltas."""
    rng = random.Random(seed)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    tones = {}
    origin = Vector(origin)
    for at, out, tone in spots:
        normal = (out + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1),
                                rng.uniform(-.6, 1.0))) * .7).normalized()
        first = len(bm.verts)
        _card(bm, uv, at, normal, size * rng.uniform(.8, 1.2), rng.uniform(0, math.tau),
              rng.randrange(4), rng.uniform(.08, .2))
        bm.verts.ensure_lookup_table()
        for index in range(first, len(bm.verts)):
            co = bm.verts[index].co
            tones[(round(co.x, 3), round(co.y, 3), round(co.z, 3))] = Vector(
                (color.x * tone.x, color.y * tone.y, color.z * tone.z))

    def tint(co):
        return tones.get((round(co.x, 3), round(co.y, 3), round(co.z, 3)), color)

    def normals(co):
        return ((co - origin).normalized() + Vector((0, 0, .35))).normalized()

    model.add(bm, "foliage", tint, angle=80, normals=normals)


def clump(rng, center, radius, count, flatten=.8, per_cluster=6):
    """Lugares para cards(): racimos repartidos en una esfera, más densos hacia afuera, con un
    tono propio por racimo."""
    spots = []
    center = Vector(center)
    while len(spots) < count:
        d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
        r = radius * rng.uniform(.3, 1.0) ** .45
        middle = center + Vector((d.x * r, d.y * r, d.z * r * flatten))
        warm = rng.uniform(-.12, .16)
        value = rng.uniform(.75, 1.2) * (.6 + .4 * r / radius)
        tone = Vector((value * (1 + warm), value, value * (1 - warm)))
        for _ in range(min(per_cluster, count - len(spots))):
            jitter = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, .7))) * radius * .1
            spots.append((middle + jitter, d, tone))
    return spots


def foliage(model, center, radius, count, size, color, seed, flatten=.8, origin=None):
    """Copa de árbol o mata: count tarjetas de lado `size` (una hoja mide un quinto)."""
    rng = random.Random(seed)
    spots = clump(rng, center, radius, count, flatten)
    cards(model, spots, size, color, seed + 1, origin if origin is not None else center)


def tree(name, height, crown, trunk, color, seed=0, leaves=1400, leaf_size=14.0):
    """Árbol: tronco que se afina, ramas y ramitas, y copa llena de racimos."""
    rng = random.Random(seed)
    model = Model(name)
    bark = mottled(linear("#8A6A4C"), .35, .18, seed)
    top = height - crown * .75
    model.add(tube([(0, 0, 0), (0, 0, trunk * .8), (trunk * .25, 0, top * .45),
                    (0, trunk * .15, top * .8), (0, 0, height - crown * .6)],
                   [trunk * 1.7, trunk * 1.05, trunk * .82, trunk * .6, trunk * .3], 16),
              "bark", bark, angle=60)
    heart = Vector((0, 0, height - crown * .55))
    ends = []
    for i in range(7):
        a = math.tau * i / 7 + rng.uniform(-.3, .3)
        end = Vector((math.cos(a) * crown * .66, math.sin(a) * crown * .66,
                      height - crown * rng.uniform(.4, .95)))
        start = Vector((0, 0, top * rng.uniform(.62, .95)))
        mid = start.lerp(end, .5) + Vector((0, 0, crown * .14))
        model.add(tube([start, mid, end], [trunk * .46, trunk * .26, trunk * .08], 9), "bark",
                  bark, angle=60)
        for side in (-1, 1):
            tip = end + Vector((math.cos(a + side) * crown * .25, math.sin(a + side) * crown * .25,
                                rng.uniform(.05, .25) * crown))
            model.add(tube([mid, mid.lerp(tip, .6) + Vector((0, 0, crown * .05)), tip],
                           [trunk * .16, trunk * .1, trunk * .04], 6), "bark", bark)
        ends.append(end)
    spots = []
    for end in ends:
        spots += clump(rng, end, crown * .46, leaves * 6 // 70, .75)
    spots += clump(rng, heart, crown * .66, leaves - len(spots), .75)
    cards(model, spots, leaf_size, color, seed + 1, heart)
    return model.finish()


def bush(name, radius, color, seed=0, leaves=200, leaf_size=8.0, flowers=None):
    model = Model(name)
    model.add(ball(radius * .55, (0, 0, radius * .45), (1, 1, .75), .35, 2, seed), "leaf",
              color * .4, angle=80)
    foliage(model, (0, 0, radius * .6), radius, leaves, leaf_size, color, seed,
            origin=(0, 0, radius * .25))
    if flowers is not None:
        rng = random.Random(seed + 40)
        for _ in range(14):
            d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), abs(rng.gauss(0, 1)))).normalized()
            at = Vector((0, 0, radius * .6)) + Vector((d.x, d.y, d.z * .8)) * radius
            model.add(ball(leaf_size * .15, at, (1, 1, .6), .3, 1), "painted", flowers)
    return model.finish()


def hedge(name, length, depth, height, color, seed=0, leaves=170, leaf_size=13.0):
    """Tramo de cerco vivo a lo largo de X, para cerrar el fondo."""
    rng = random.Random(seed)
    model = Model(name)
    model.add(box((length * .96, depth * .55, height * .7), (0, 0, height * .35)), "leaf",
              color * .4, bevel=3.0)
    spots = []
    for _ in range(leaves):
        x = rng.uniform(-.5, .5) * length
        a = rng.uniform(-.2, math.pi + .2)
        out = Vector((0, math.cos(a), math.sin(a)))
        at = Vector((x, out.y * depth * .42, height * .45 + max(out.z, -.2) * height * .5))
        value = rng.uniform(.75, 1.2) * (.65 + .35 * at.z / height)
        spots.append((at, out, Vector((value * rng.uniform(.95, 1.1), value, value * .95))))
    cards(model, spots, leaf_size, color, seed + 1, (0, 0, 0))
    return model.finish()


def tuft(name, height, color, seed=0, blades=12, width=.22, spread=.9):
    """Mata de pasto para sembrar con "scatter": briznas finas y curvas."""
    rng = random.Random(seed)
    model = Model(name)
    bm = bmesh.new()
    for _ in range(blades):
        base = (rng.uniform(-spread, spread), rng.uniform(-spread, spread), 0)
        blade(bm, base, rng.uniform(0, math.tau), rng.uniform(.05, .3),
              height * rng.uniform(.6, 1.2), width, rng.uniform(.25, .65))
    model.add(bm, "leaf", lambda co: color * (.75 + .6 * min(1.0, co.z / height)), angle=60,
              sheet=True, normals=lambda co: Vector((co.x * .15, co.y * .15, 1)).normalized())
    return model.finish()


def flower(name, height, petal, seed=0, petals=7):
    rng = random.Random(seed)
    model = Model(name)
    stem = linear("#5C7A3A")
    lean = rng.uniform(-.4, .4)
    top = Vector((lean, lean * .5, height))
    model.add(tube([(0, 0, 0), (lean * .3, 0, height * .5), top], .14, 5), "leaf", stem)
    bm = bmesh.new()
    for i in range(3):
        leaf(bm, (0, 0, height * (.12 + .1 * i)), height * .42, i * 2.3, .5)
    model.add(bm, "leaf", stem * 1.3, angle=50, sheet=True)
    bm = bmesh.new()
    for i in range(petals):
        leaf(bm, top, height * .26, math.tau * i / petals, .3)
    model.add(bm, "painted", mottled(petal, .2, 1.0, seed), angle=60, sheet=True)
    model.add(ball(height * .07, top + Vector((0, 0, .1)), (1, 1, .7), 0, 1), "painted",
              linear("#D9A52B"))
    return model.finish()


def grove(color, name="bg_grove"):
    """Arboleda lejana: tres copas y sus troncos en pocas tarjetas grandes."""
    model = Model(name)
    rng = random.Random(8)
    spots = []
    for x, radius, z in ((-80, 62, 96), (8, 78, 128), (92, 58, 90)):
        model.add(tube([(x, 0, 0), (x, 0, z - radius * .4)], [8.0, 4.0], 8), "bark",
                  linear("#6E543E"))
        spots += clump(rng, (x, 0, z), radius, int(radius * 1.2), .8)
    for x in range(-110, 120, 36):
        spots += clump(rng, (x, 0, 24), 34, 22, .8)
    cards(model, spots, 40.0, color, 9, (0, 0, 60))
    return model.finish()


# --- Objetos ----------------------------------------------------------------
def pot(model, radius, height, color, center=(0, 0, 0), soil=True):
    """Maceta de barro con labio; el origen es su base."""
    z = height
    model.add(lathe([(radius * .68, 0), (radius * .72, height * .03), (radius * .94, z * .84),
                     (radius * 1.06, z * .85), (radius * 1.08, z * .98), (radius * 1.02, z),
                     (radius * .92, z), (radius * .86, z * .86), (radius * .001, z * .84)],
                    center), "ceramic" if soil is None else "painted",
              mottled(color, .16, .5 / max(1.0, radius * .2)), angle=50)
    if soil:
        model.add(ball(radius * .85, Vector(center) + Vector((0, 0, z * .86)), (1, 1, .14), .35,
                       3, grain=5.0), "soil", linear("#5E4330"), angle=60)


def plank_top(model, x0, x1, y0, y1, top, thickness, color, width=18.0, gap=.35, family="wood",
              seed=0):
    """Tablones a lo largo de X."""
    rng = random.Random(seed)
    count = max(1, round((y1 - y0) / width))
    step = (y1 - y0) / count
    for i in range(count):
        tone = color * rng.uniform(.86, 1.12)
        model.add(box((x1 - x0, step - gap, thickness),
                      ((x0 + x1) / 2, y0 + step * (i + .5), top - thickness / 2)),
                  family, mottled(tone, .08, .04, i), bevel=min(.3, thickness * .2))


def bricks(model, x0, x1, y0, y1, bottom, top, color, seed=0, cap=None, brick_size=(16.0, 4.5),
           bevel=.25):
    """Muro macizo de ladrillos en sus cuatro caras, con mortero detrás y albardilla. Los
    ladrillos son piezas: llevan la textura de cemento, no la de ladrillos dibujados."""
    rng = random.Random(seed)
    cap_height = 2.0 if cap is not None else 0.0
    mortar = linear("#B9AF9F")
    model.add(box((x1 - x0 - 1.2, y1 - y0 - 1.2, top - cap_height - bottom),
                  ((x0 + x1) / 2, (y0 + y1) / 2, (top - cap_height + bottom) / 2)),
              "concrete", mortar)
    long, tall = brick_size
    rows = max(1, round((top - cap_height - bottom) / tall))
    tall = (top - cap_height - bottom) / rows
    for row in range(rows):
        z = bottom + tall * (row + .5)
        for side, fixed, start, end in (("x", y0, x0, x1), ("x", y1, x0, x1),
                                        ("y", x0, y0, y1), ("y", x1, y0, y1)):
            at = start - (long / 2 if row % 2 else 0)
            while at < end - .1:
                a, b = max(start, at), min(end, at + long)
                at += long
                if b - a < 1.0:
                    continue
                size = (b - a - .5, 2.2, tall - .5)
                center = ((a + b) / 2, fixed + (1.1 if fixed == y0 else -1.1), z)
                if side == "y":
                    size = (2.2, b - a - .5, tall - .5)
                    center = (fixed + (1.1 if fixed == x0 else -1.1), (a + b) / 2, z)
                model.add(box(size, center), "concrete", color * rng.uniform(.8, 1.15), bevel=bevel,
                          segments=1)
    if cap is not None:
        nx = max(1, round((x1 - x0) / 40.0))
        ny = max(1, round((y1 - y0) / 40.0))
        sx, sy = (x1 - x0) / nx, (y1 - y0) / ny
        for i in range(nx):
            for j in range(ny):
                model.add(box((sx - .35, sy - .35, cap_height),
                              (x0 + sx * (i + .5), y0 + sy * (j + .5), top - cap_height / 2)),
                          "stone", mottled(cap * rng.uniform(.92, 1.06), .1, .08, i + j),
                          bevel=.35)


def label_box(name, size, body, label, family="paper", bevel=.6):
    """Caja de cartón con etiqueta y franja, sin marcas. Origen en el centro de la base."""
    model = Model(name)
    w, d, h = size
    model.add(box(size, (0, 0, h / 2)), family, mottled(body, .08, .15), bevel=bevel)
    for side in (-1, 1):
        model.add(box((w * .72, .12, h * .42), (0, side * (d / 2 + .02), h * .52)), "painted",
                  label)
        model.add(box((w * .5, .14, h * .09), (0, side * (d / 2 + .04), h * .55)), "painted",
                  body * .5)
    model.add(box((w * .16, d + .1, .1), (0, 0, h + .02)), "plastic", body * 1.25)
    return model.finish()


# --- Obstáculos sueltos -----------------------------------------------------
def movable_size(ident):
    """Medidas de content/movables/<id>.tres: diámetro o ancho, alto y fondo (ejes de Godot)."""
    path = os.path.join(ROOT, "client/content/movables", ident + ".tres")
    with open(path, encoding="utf-8") as source:
        for line in source:
            if line.startswith("size = Vector3("):
                return [float(v) for v in line.split("(")[1].rstrip(")\n").split(",")]
    raise ValueError("sin medidas: " + ident)


def loose(model):
    """Termina un obstáculo suelto (nombre loose_<id>): lo ajusta a las medidas de la
    simulación y deja el origen en su centro."""
    ob = model.finish()
    x, y, z = movable_size(model.name.removeprefix("loose_"))
    wanted = (x, z, y)      # Blender: el fondo va en Y y el alto en Z.
    low = [min(v.co[i] for v in ob.data.vertices) for i in range(3)]
    high = [max(v.co[i] for v in ob.data.vertices) for i in range(3)]
    for v in ob.data.vertices:
        for i in range(3):
            v.co[i] = (v.co[i] - (low[i] + high[i]) / 2) * wanted[i] / (high[i] - low[i])
    ob.data.update()
    return ob


# --- Saltos -----------------------------------------------------------------
def arc(length, height):
    """Arco tangente al suelo, con los mismos tramos que TrackBuilder.jump_profile()."""
    radius = (length ** 2 + height ** 2) / (2 * height)
    count = math.ceil(length / STEP)
    return [(x, radius - math.sqrt(radius ** 2 - x ** 2))
            for x in (length * i / count for i in range(count + 1))]


def _ramp_shell(model, profile, marks, half, color, seed):
    """Pieza de plástico cerrada con huellas de goma y polvo."""
    rubber, dust = linear("#3A332F"), linear("#C9BBA4")
    fine = [profile[0]]
    for (x0, z0), (x1, z1) in zip(profile, profile[1:]):
        parts = max(1, math.ceil((x1 - x0) / 1.0))
        fine += [(x0 + (x1 - x0) * i / parts, z0 + (z1 - z0) * i / parts)
                 for i in range(1, parts + 1)]
    columns = 48
    rows = []
    for x, z in fine:
        top = max(z, .03)
        rows.append([(x, -half, -.2)]
                    + [(x, -half + 2 * half * i / columns, top) for i in range(columns + 1)]
                    + [(x, half, -.2)])
    bm = grid(rows)
    for row in (rows[0], rows[-1]):
        if row[1][2] > .1:
            bm.faces.new([bm.verts.new(p) for p in row])

    def tint(co):
        wear = 0.0
        if marks[0] < co.x < marks[1] and abs(co.y) < half - .1 and co.z > 0:
            for i in range(6):
                middle = -half * .74 + half * .29 * i + 1.1 * math.sin(co.x * .05 + i * 1.7 + seed)
                for side in (-.8, .8):
                    wear = max(wear, (.45 + .5 * abs(math.sin(i * 2.3 + seed)))
                               * (1.0 - abs(co.y - middle - side) / .5))
        blotch = noise.fractal((co.x * .12, co.y * .12, seed), 1.0, 2.0, 4)
        low = max(0.0, 1.0 - co.z / .5) * (.35 if co.z > 0 else .12)
        edge = max(0.0, (abs(co.y) - half * .82) / (half * .18)) * .16
        dusty = max(0.0, min(.5, (low + edge + .06) * (1.0 + blotch)))
        base = (color * (1 + blotch * .06)).lerp(dust, dusty)
        return base.lerp(rubber, min(.72, max(0.0, wear) * .8))

    model.add(bm, "plastic", tint, bevel=.12)


def jump(spec, obstacle, color=None):
    """Salida, recepción y el objeto que se salta. spec: un elemento de "jumps" de la pista.
    obstacle(model, x0, x1, top, half) arma el objeto: debe llenar el hueco y llegar a `top`."""
    color = color if color is not None else linear("#B9683F")
    length, height, gap = spec["length"], spec["height"], spec["gap"]
    bottom, rise, half = spec["bottom"], spec["rise"], spec["half"]
    model = Model("jump_" + spec["model"])
    seed = len(spec["model"])
    launch = arc(length, height)
    landing = [(2 * length + gap - x, z) for x, z in reversed(launch)]
    nose = [(length + gap - rise, bottom), (length + gap, height)]
    _ramp_shell(model, launch, (length - 17.0, length + 1.0), half, color, seed)
    _ramp_shell(model, nose + landing[1:], (length + gap - 1.0, length + gap + 26.0), half,
                color, seed + 7)
    obstacle(model, length, length + gap - rise, bottom, half)
    return model.finish()


# --- Salida -----------------------------------------------------------------
def export(track_id, objects):
    """Guarda client/assets/tracks/<id>/<id>.glb y, con --render ARCHIVO, una hoja de control."""
    out = os.path.join(ROOT, "client/assets/tracks", track_id)
    os.makedirs(out, exist_ok=True)
    total = 0
    for ob in objects:
        ob.data.calc_loop_triangles()
        total += len(ob.data.loop_triangles)
        print("%-20s %6d triángulos  %s" % (ob.name, len(ob.data.loop_triangles),
              tuple(round(v, 2) for v in ob.dimensions)))
    print("total %d triángulos en %d modelos" % (total, len(objects)))
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, track_id + ".glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_animations=False,
                              export_vertex_color="MATERIAL")
    render_path = option("--render", "")
    if render_path:
        _sheet(objects, os.path.abspath(render_path))


def _sheet(objects, path):
    """Hoja de contacto: cada modelo a la misma altura de cuadro, en filas."""
    scene = bpy.context.scene
    columns = 6
    for index, ob in enumerate(objects):
        box_max = max(ob.dimensions) or 1.0
        corners = [Vector(c) for c in ob.bound_box]
        middle = sum(corners, Vector()) / 8
        scale = 8.0 / box_max
        ob.scale = (scale,) * 3
        ob.location = Vector((10 * (index % columns), -10 * (index // columns), 0)) - middle * scale
    rows = (len(objects) + columns - 1) // columns
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = columns * 10 + 2
    target = Vector((5 * columns - 5, -5 * rows + 5, 0))
    camera.location = target + Vector((0, -80, 100))
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (.7, .3, .4)
    scene.collection.objects.link(camera)
    scene.collection.objects.link(sun)
    scene.camera = camera
    scene.world = scene.world or bpy.data.worlds.new("World")
    # EEVEE en la GPU: la hoja sale en un par de segundos.
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 16
    scene.render.resolution_x = 1600
    scene.render.resolution_y = int(1600 * max(.4, rows / columns * .85))
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def reset():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
