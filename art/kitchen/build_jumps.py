"""Saltos y objetos grandes de la Cocina: rampas de plástico, lo que se salta y utilería.

Uso: blender --background --factory-startup --python art/kitchen/build_jumps.py -- \
         [--out client/assets/kitchen/props] [--render imagen.png]

40 unidades = 1 metro. Avance: +X. Arriba: +Z. El origen de cada salto es el pie de la rampa;
el de cada objeto, el centro de su apoyo.
JUMPS repite las medidas de RAMPS (client/content/tracks/kitchen/kitchen_road.gd): la colisión
se arma allá por código y test_baked_track.gd compara las dos.

Cada material lleva el nombre de una familia de tools/bake_track.gd, que pone las texturas.
El color va por vértice y las UV están en unidades.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def option(name, default):
    return ARGV[ARGV.index(name) + 1] if name in ARGV else default


OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/kitchen/props")))
RENDER = option("--render", "")

HALF = 10.0         # media calzada: 25 cm
STEP = 2.0          # largo de cada tramo de la colisión
SKIRT = -0.1        # los costados entran apenas en el mueble
JUMPS = {
    "repasador": dict(length=23.5, height=2.06, gap=10.0, bottom=0.9, rise=3.0),
    "tabla": dict(length=28.0, height=2.93, gap=14.0, bottom=1.6, rise=3.0),
    "fuente": dict(length=32.5, height=3.97, gap=16.0, bottom=1.2, rise=5.0),
}
# Rugosidad y metálico solo para ver el modelo en Blender.
FAMILIES = {"plastic": (.38, 0), "wood": (.45, 0), "steel": (.32, 1), "cloth": (.95, 0),
            "ceramic": (.2, 0), "painted": (.5, 0), "water": (.06, 0)}


def linear(code):
    values = [int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return Vector([v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in values])


PLASTIC, RUBBER, DUST = linear("#B9683F"), linear("#3A332F"), linear("#C9BBA4")
WOOD, WOOD_DARK = linear("#B98A5E"), linear("#8C6B4E")
LINEN, STRIPE = linear("#CFC6B4"), linear("#6F8796")
STEEL, CERAMIC = linear("#A3A8AB"), linear("#F1EEE6")
SAGE, CLAY, INK = linear("#8E9C86"), linear("#B08270"), linear("#2A3038")
WATER = linear("#6C97A6")


# --- Modelo -----------------------------------------------------------------
class Model:
    """Junta piezas en una sola malla con un material por familia."""

    def __init__(self, name):
        self.name = name
        self.parts = []

    def add(self, bm, family, tint, bevel=0.0, angle=35.0, sheet=False):
        """tint: color fijo o función(posición) que lo devuelve."""
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        # Una lámina no tiene afuera: que mire hacia arriba.
        if sheet and sum(face.normal.z for face in bm.faces) < 0:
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
            mod.width, mod.segments, mod.limit_method = bevel, 2, "ANGLE"
            mod.angle_limit = math.radians(angle)
            with bpy.context.temp_override(object=ob, active_object=ob,
                                           selected_objects=[ob]):
                bpy.ops.object.modifier_apply(modifier="Bevel")
        mesh = ob.data
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(angle))
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for vert in mesh.vertices:
            value = tint(vert.co) if callable(tint) else tint
            colors.data[vert.index].color = (*value, 1.0)
        # Proyección de caja por cara, en unidades.
        uv = mesh.uv_layers.new(name="UVMap")
        for face in mesh.polygons:
            n = [abs(v) for v in face.normal]
            for loop in face.loop_indices:
                x, y, z = mesh.vertices[mesh.loops[loop].vertex_index].co
                uv.data[loop].uv = (x, y) if n[2] >= max(n[0], n[1]) else \
                    (x, z) if n[1] >= n[0] else (y, z)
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


def grid(rows, bm=None):
    """Superficie entre filas de puntos de igual largo; bm: malla a la que sumarla."""
    bm = bm or bmesh.new()
    verts = [[bm.verts.new(p) for p in row] for row in rows]
    for a, b in zip(verts, verts[1:]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], b[i], b[i + 1], a[i + 1]))
    return bm


def box(size, center, turn=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.transform(Matrix.Translation(center) @ Matrix.Rotation(turn, 4, "Z")
                 @ Matrix.Diagonal((*size, 1)))
    return bm


def lathe(outline, center=(0, 0, 0), sides=56):
    """Sólido de revolución: outline es [(radio, z)], de abajo hacia arriba y por dentro."""
    bm = bmesh.new()
    rings = [[bm.verts.new((center[0] + r * math.cos(math.tau * i / sides),
                            center[1] + r * math.sin(math.tau * i / sides), center[2] + z))
              for i in range(sides)] for r, z in outline]
    for a, b in zip(rings, rings[1:]):
        for i in range(sides):
            bm.faces.new((a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return bm


def tube(points, radii, sides=14, flat=1.0):
    """Tubo por una línea de puntos; radii: un radio o uno por punto. flat: ancho en Y."""
    points = [Vector(p) for p in points]
    radii = radii if isinstance(radii, (list, tuple)) else [radii] * len(points)
    bm = bmesh.new()
    rings = []
    for i, (p, r) in enumerate(zip(points, radii)):
        along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        side = along.cross(Vector((0, 1, 0)))
        side = Vector((1, 0, 0)) if side.length < .01 else side.normalized()
        up = along.cross(side)
        rings.append([bm.verts.new(p + side * r * math.cos(math.tau * k / sides)
                                   + up * r * flat * math.sin(math.tau * k / sides))
                      for k in range(sides)])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return bm


def arch(start, end, reach, count=14):
    """Asa en el plano XZ: media elipse de start a end que sale reach hacia +X."""
    a, b = Vector(start), Vector(end)
    middle, half = (a + b) / 2, (b - a) / 2
    return [middle + half * -math.cos(math.pi * i / count)
            + Vector((reach, 0, 0)) * math.sin(math.pi * i / count) for i in range(count + 1)]


# --- Saltos -----------------------------------------------------------------
def arc(length, height):
    """Arco tangente al suelo, con los mismos tramos que TrackBuilder.jump_profile()."""
    radius = (length ** 2 + height ** 2) / (2 * height)
    count = math.ceil(length / STEP)
    return [(x, radius - math.sqrt(radius ** 2 - x ** 2))
            for x in (length * i / count for i in range(count + 1))]


def wear(x, y, start, end, seed):
    """Huellas de goma: pares de líneas que serpentean, más densas entre start y end."""
    if not start < x < end:
        return 0.0
    fade = min(1.0, (x - start) / 5.0, (end - x) / 6.0 + .25)
    value = 0.0
    for i in range(6):
        center = -7.4 + 2.9 * i + 1.1 * math.sin(x * .05 + i * 1.7 + seed)
        strength = .45 + .55 * abs(math.sin(i * 2.3 + seed))
        for side in (-.8, .8):
            value = max(value, strength * (1.0 - abs(y - center - side) / .5))
    return max(0.0, value) * fade * (.7 + .3 * noise.noise((x * .4, y * .3, seed)))


def shell(model, profile, marks, seed):
    """Pieza de plástico cerrada: cara de rodar, costados y frente."""
    columns = 64
    fine = [profile[0]]
    for (x0, z0), (x1, z1) in zip(profile, profile[1:]):
        parts = max(1, math.ceil((x1 - x0) / 1.0))
        fine += [(x0 + (x1 - x0) * i / parts, z0 + (z1 - z0) * i / parts)
                 for i in range(1, parts + 1)]
    rows = []
    for x, z in fine:
        top = max(z, .03)
        rows.append([(x, -HALF, SKIRT)]
                    + [(x, -HALF + 2 * HALF * i / columns, top) for i in range(columns + 1)]
                    + [(x, HALF, SKIRT)])
    bm = grid(rows)
    for row in (rows[0], rows[-1]):
        if row[1][2] > .1:
            bm.faces.new([bm.verts.new(p) for p in row])

    def tint(co):
        rubber = wear(co.x, co.y, *marks, seed) if abs(co.y) < HALF - .1 and co.z > 0 else 0
        blotch = noise.fractal((co.x * .12, co.y * .12, seed), 1.0, 2.0, 4)
        # Polvo en el pie, donde no pasan las ruedas y en la parte baja de los costados.
        low = max(0.0, 1.0 - co.z / .5) * (.35 if co.z > 0 else .12)
        edge = max(0.0, (abs(co.y) - 8.2) / 1.8) * .16
        dusty = max(0.0, min(.5, (low + edge + .06) * (1.0 + blotch)))
        color = (PLASTIC * (1 + blotch * .06)).lerp(DUST, dusty)
        return color.lerp(RUBBER, min(.72, rubber * .8))

    model.add(bm, "plastic", tint, bevel=.12)
    # Nervios de los costados, como en una pieza inyectada. No sobresalen de la calzada más
    # que el espesor de una uña.
    x = 4.0 * math.ceil((fine[0][0] + 1.0) / 4.0)
    while x < fine[-1][0] - 1.0:
        z = max(b[1] for b in [min(fine, key=lambda p: abs(p[0] - x))])
        if z > .5:
            for side in (-1, 1):
                model.add(box((.5, .24, z - .18), (x, side * HALF, (z - .18) / 2)), "plastic",
                          PLASTIC * .92, bevel=.05)
        x += 4.0


def add_towel(model, x0, x1, top):
    """Repasador doblado en tres capas: la de arriba ondula y sus bordes son redondos."""
    layers = 3
    thick = top / layers
    for layer in range(layers):
        inset = .12 * (layers - 1 - layer) + .1
        west, east, south = x0 + inset, x1 + .4, HALF - inset
        rows = []
        for i in range(37):
            y = -south + 2 * south * i / 36
            row = []
            for k in range(15):
                x = west + (east - west) * k / 14
                border = min(1.0, min(x - west, y + south, south - y) / (thick * .5))
                height = thick * (.5 + .5 * math.sqrt(max(0.0, 1 - (1 - border) ** 2)))
                wave = noise.noise((x * .25, y * .2, layer * 5.0)) * .05 * border
                row.append((x, y, layer * thick + height + (wave if layer == layers - 1 else 0)
                            - (.03 if layer == layers - 1 else 0)))
            rows.append([(row[0][0], y, layer * thick)] + row)
        rows.insert(0, [(p[0], p[1], layer * thick) for p in rows[0]])
        rows.append([(p[0], p[1], layer * thick) for p in rows[-1]])

        def tint(co):
            stripe = min(abs(abs(co.y) - 6.4), abs(abs(co.y) - 7.4), abs(abs(co.y) - 8.0))
            return STRIPE if stripe < .28 else LINEN * (1 + noise.noise(co * .3) * .08)

        model.add(grid(rows), "cloth", tint, angle=60)


def add_board(model, x0, x1, top):
    """Tabla de cortar, con canal para el jugo."""
    x1 += .5
    rows = []
    for i in range(81):
        y = -HALF + 2 * HALF * i / 80
        row = [(x0, y, 0.0)]
        for k in range(41):
            x = x0 + (x1 - x0) * k / 40
            edge = min(x - x0, HALF - abs(y))
            groove = max(0.0, 1.0 - abs(edge - 1.0) / .45)
            row.append((x, y, top - .1 * groove))
        rows.append(row)
    rows.insert(0, [(p[0], p[1], 0.0) for p in rows[0]])
    rows.append([(p[0], p[1], 0.0) for p in rows[-1]])

    def tint(co):
        return WOOD * (1 + noise.noise((co.x * .1, co.y * .9, 2.0)) * .16)

    model.add(grid(rows), "wood", tint, bevel=.1)


def add_dish(model, x0, x1, top):
    """Fuente de horno con agua al ras: el borde apenas asoma. La fuente y el agua salen como
    mallas aparte, con el origen del salto, para el reflejo y las cáusticas."""
    x1 += .4
    middle, length, width = (x0 + x1) / 2, x1 - x0, 2 * HALF - .3

    def sheet(inset, z, corner=1.6, count=6, across=8, along=12):
        """Filas de un rectángulo de esquinas redondeadas."""
        a, b = length / 2 - inset, width / 2 - inset
        r = max(.2, corner - inset)
        turns = [math.pi / 2 * i / count for i in range(count + 1)]
        # (y, medio ancho) de cada fila.
        lines = [(-(b - r) - r * math.sin(t), a - r + r * math.cos(t)) for t in reversed(turns)]
        lines += [(-(b - r) + 2 * (b - r) * i / along, a) for i in range(1, along)]
        lines += [(b - r + r * math.sin(t), a - r + r * math.cos(t)) for t in turns]
        return [[(middle - h + 2 * h * k / across, y, z) for k in range(across + 1)]
                for y, h in lines]

    def ring(inset, z):
        """Contorno cerrado de sheet(), con sus mismos puntos."""
        rows = sheet(inset, z)
        return (rows[0] + [row[-1] for row in rows[1:]] + rows[-1][::-1][1:]
                + [row[0] for row in rows[::-1][1:]])

    basin = Model("WaterBasin_fuente")
    # Por fuera y el borde; por dentro, la pared baja y se redondea hasta el fondo.
    bm = grid([ring(.75, 0), ring(.6, .1), ring(.12, top - .1), ring(0, top - .02),
               ring(.06, top + .05), ring(.3, top + .05), ring(.4, top - .02),
               ring(.55, top - .35), ring(.65, .45), ring(.75, .27), ring(.9, .18),
               ring(1.1, .15)])
    basin.add(grid(sheet(1.1, .15), bm), "steel", STEEL, angle=30)
    # Agua: lámina plana; las ondas las pone el sombreador.
    water = Model("ReflectionPlane_fuente")
    water.add(grid(sheet(.39, top - .03)), "water", WATER, sheet=True)
    return [basin.finish(), water.finish()]


def build_jump(name, data):
    length, height, gap = data["length"], data["height"], data["gap"]
    launch = arc(length, height)
    far = 2 * length + gap
    nose = length + gap - data["rise"]
    landing = [(nose, data["bottom"])] + [(far - x, z) for x, z in reversed(launch)]
    model = Model("jump_" + name)
    shell(model, launch, (length - 17, length + 1), 0.0)
    shell(model, landing, (length + gap - 1, length + gap + 26), 2.0)
    extras = {"repasador": add_towel, "tabla": add_board, "fuente": add_dish}[name](
        model, length, nose, data["bottom"])
    return [model.finish()] + (extras or [])


# --- Objetos grandes --------------------------------------------------------
def build_mug():
    model = Model("big_mug")
    model.add(lathe([(1.25, 0), (1.35, .12), (1.68, .5), (1.75, 1.2), (1.75, 3.7), (1.7, 3.82),
                     (1.6, 3.82), (1.55, 3.7), (1.52, 3.0)]), "ceramic",
              lambda co: SAGE if co.z < 2.9 else CERAMIC)
    model.add(tube(arch((1.65, 0, .9), (1.65, 0, 3.1), 1.5), .26, flat=1.3), "ceramic", SAGE)
    model.add(lathe([(1.52, 2.95), (1.52, 3.0)]), "painted", linear("#4A3225"))
    return model.finish()


def build_pitcher():
    model = Model("big_pitcher")
    model.add(lathe([(2.0, 0), (2.15, .15), (2.75, 1.4), (2.9, 3.2), (2.4, 5.6), (1.85, 7.2),
                     (1.95, 8.4), (2.25, 9.2), (2.2, 9.32), (2.05, 9.25), (1.75, 8.3),
                     (1.7, 7.4)]), "ceramic", CERAMIC)
    model.add(tube(arch((2.55, 0, 3.2), (1.9, 0, 8.3), 2.3), .32, flat=1.5), "ceramic", CERAMIC)
    model.add(lathe([(2.78, 1.45), (2.86, 1.62), (2.86, 1.95), (2.8, 2.1)]), "ceramic", STRIPE)
    return model.finish()


def build_jar():
    model = Model("big_jar")
    model.add(lathe([(3.3, 0), (3.5, .2), (3.9, 1.0), (4.0, 3.0), (3.9, 6.6), (3.3, 7.6),
                     (3.2, 8.0)]), "ceramic", CLAY)
    model.add(lathe([(3.45, 7.9), (3.55, 8.05), (3.5, 8.4), (2.2, 8.9), (.6, 9.05)]), "wood", WOOD)
    model.add(lathe([(.5, 9.0), (.45, 9.3), (.8, 9.7), (.75, 10.1), (.3, 10.35)]), "wood", WOOD)
    model.add(box((.12, 3.6, 1.9), (3.97, 0, 3.9)), "painted", CERAMIC, bevel=.04)
    return model.finish()


def build_toaster():
    model = Model("big_toaster")
    model.add(box((12.0, 7.0, 6.9), (0, 0, 4.0)), "steel", STEEL, bevel=1.3)
    model.add(box((12.3, 7.2, 1.0), (0, 0, .95)), "painted", INK, bevel=.35)
    for y in (-1.45, 1.45):
        model.add(box((8.6, 1.15, .3), (0, y, 7.42)), "painted", INK, bevel=.1)
        model.add(box((7.6, .75, 1.7), (0, y, 7.6)), "painted", linear("#B07A45"), bevel=.3)
    model.add(box((.3, .7, 4.0), (5.95, 0, 4.4)), "painted", INK, bevel=.08)
    model.add(box((1.1, 1.9, .55), (6.5, 0, 5.6)), "painted", INK, bevel=.18)
    bm = lathe([(.7, 0), (.7, .5), (.6, .6)], sides=28)
    bm.transform(Matrix.Translation((5.95, 2.2, 3.0)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
    model.add(bm, "painted", CERAMIC)
    for x in (-4.6, 4.6):
        for y in (-2.4, 2.4):
            model.add(lathe([(.45, 0), (.5, .6)], (x, y, 0), 18), "painted", INK)
    return model.finish()


def build_kettle():
    model = Model("big_kettle")
    model.add(lathe([(3.6, 0), (3.9, .2), (4.1, 1.0), (3.9, 2.8), (3.1, 4.6), (2.0, 5.5),
                     (1.9, 5.6), (1.8, 5.9), (.7, 6.2)]), "painted", SAGE)
    model.add(lathe([(.35, 6.1), (.35, 6.5), (.65, 6.75), (.6, 7.1), (.2, 7.25)], sides=24),
              "wood", WOOD_DARK)
    model.add(tube([(3.2, 0, 2.2), (4.6, 0, 3.2), (5.4, 0, 4.4), (6.0, 0, 5.3)],
                   [1.0, .8, .62, .55], 20), "painted", SAGE)
    model.add(tube([Vector((-2.6 * math.cos(t), 0, 4.9 + 4.2 * math.sin(t)))
                    for t in (math.pi * i / 20 for i in range(21))], .2), "steel", STEEL)
    model.add(tube([Vector((-2.6 * math.cos(t), 0, 4.9 + 4.2 * math.sin(t)))
                    for t in (math.pi * (6 + i) / 20 for i in range(9))], .42), "wood", WOOD_DARK)
    return model.finish()


def spoon(model, shift):
    """Cuchara de madera acostada, con la pala ahuecada."""
    handle = [(-6.5 + i * .9, 0, .36 + .05 * math.sin(i)) for i in range(12)]
    model.add(shift(tube(handle, [.24, .3, .32, .31, .3, .3, .3, .3, .31, .34, .4, .5])),
              "wood", WOOD)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=20, radius=1.0)
    for vert in bm.verts:
        x, y, z = vert.co
        dent = max(0.0, 1.0 - (x * x + y * y) / .7) * .55 if z > 0 else 0.0
        vert.co = (5.0 + x * 2.0, y * 1.35, .5 + (z - dent) * .42)
    model.add(shift(bm), "wood", WOOD)


def build_spoon():
    model = Model("big_spoon")
    spoon(model, lambda bm: bm)
    return model.finish()


def build_crock():
    """Pote de utensilios: tres mangos asoman inclinados."""
    model = Model("big_crock")
    model.add(lathe([(2.6, 0), (2.8, .2), (3.0, 1.0), (3.0, 5.6), (3.15, 6.0), (3.05, 6.2),
                     (2.8, 6.1), (2.7, 4.6)]), "ceramic",
              lambda co: STRIPE if 4.2 < co.z < 5.2 else CERAMIC)
    for turn, lean, rise in ((.3, .20, 7.0), (2.3, .26, 6.4), (4.4, .16, 7.6)):
        place = Matrix.Rotation(turn, 4, "Z") @ Matrix.Translation((.6, 0, rise)) \
            @ Matrix.Rotation(lean, 4, "Y") @ Matrix.Rotation(-math.pi / 2, 4, "Y")

        def shift(bm, place=place):
            bm.transform(place)
            return bm
        spoon(model, shift)
    return model.finish()


def build_shaker():
    model = Model("big_shaker")
    model.add(lathe([(.95, 0), (1.05, .1), (1.0, 1.6), (.8, 2.6), (.85, 2.9)], sides=32),
              "ceramic", CERAMIC)
    model.add(lathe([(.9, 2.85), (.95, 3.0), (.85, 3.5), (.4, 3.75)], sides=32), "steel", STEEL)
    return model.finish()


# --- Salida -----------------------------------------------------------------
def render(objects):
    """Vista de control: todo en fila, con luz de ventana."""
    scene = bpy.context.scene
    y = 0.0
    for ob in objects:
        big = ob.name.startswith("big")
        ob.location = (90 + (y % 60), 20 - 14 * int(y // 60), 0) if big else (0, 0, 0)
        if big:
            y += 15
    for index, name in enumerate(JUMPS):
        for ob in objects:
            if ob.name.endswith("_" + name):
                ob.location = (0, -28 * index, 0)
    bpy.ops.mesh.primitive_plane_add(size=600, location=(40, 0, -.06))
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy, sun.data.angle = 3.0, .05
    sun.rotation_euler = (.7, .3, .5)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    camera.location = (62, -128, 62)
    camera.rotation_euler = (Vector((62, -18, 0)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.lens = 34
    scene.collection.objects.link(sun)
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.world = scene.world or bpy.data.worlds.new("World")
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.render.resolution_x, scene.render.resolution_y = 1600, 900
    scene.render.filepath = os.path.abspath(RENDER)
    bpy.ops.render.render(write_still=True)


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    objects = [ob for name, data in JUMPS.items() for ob in build_jump(name, data)]
    objects += [build() for build in (build_mug, build_pitcher, build_jar, build_toaster,
                                      build_kettle, build_spoon, build_crock, build_shaker)]
    for ob in objects:
        ob.data.calc_loop_triangles()
        print("%-16s %6d triángulos  %s" % (ob.name, len(ob.data.loop_triangles),
              tuple(round(v, 2) for v in ob.dimensions)))
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "jumps.glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_animations=False,
                              export_vertex_color="MATERIAL")
    if RENDER:
        render(objects)


main()
