"""Modelos de juguete de las cápsulas y de los powerups que se ven en carrera (RF-79).

Uso: blender --background --factory-startup --python art/powerups/build_powerups.py -- \
         [--out client/assets/powerups] [--render imagen.png]

40 unidades equivalen a 1 metro. El frente del misil, la pila, la banda y el imán es +Y (-Z en Godot);
la cara del temporizador mira a -Y.
El color va por vértice; cada material solo define rugosidad, metálico y alfa. Godot reconoce
el material "Shell" por su nombre y le pone el sombreador de cápsula.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def option(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/powerups")))
MATERIALS = {}
# nombre: rugosidad, metálico, barniz, alfa
SURFACES = {
    "Toy": (.3, 0.0, .3, 1.0),
    "Shell": (.06, 0.0, 0.0, .28),
    "Cork": (.85, 0.0, 0.0, 1.0),
    "Metal": (.25, 1.0, 0.0, 1.0),
    "Glue": (.08, 0.0, .6, 1.0),
    "GlueDrop": (.08, 0.0, .6, .8),
}


def linear(code):
    values = [int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return Vector([v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in values])


INK, CREAM, TEAL = linear("#1B2430"), linear("#F6EFE0"), linear("#54BAA6")
RED, YELLOW, STEEL = linear("#DA2A11"), linear("#F7C019"), linear("#C9CCD1")
CORK = linear("#C89B62")
# Violeta de la trampa (#571F69) aclarado un 10 %.
GLUE = linear("#683579")
GLUE_LIGHT = linear("#C58FDA")
BLUE, VIOLET = linear("#146ACB"), linear("#571F69")


def material(name):
    if name not in MATERIALS:
        roughness, metallic, coat, alpha = SURFACES[name]
        made = bpy.data.materials.new(name)
        made.use_nodes = True
        shader = next(n for n in made.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Metallic"].default_value = metallic
        shader.inputs["Coat Weight"].default_value = coat
        shader.inputs["Alpha"].default_value = alpha
        if alpha < 1.0:
            made.surface_render_method = "BLENDED"
        attribute = made.node_tree.nodes.new("ShaderNodeVertexColor")
        attribute.layer_name = "Color"
        made.node_tree.links.new(attribute.outputs["Color"], shader.inputs["Base Color"])
        MATERIALS[name] = made
    return MATERIALS[name]


# --- Armado de mallas -----------------------------------------------------------------

class Model:
    """Junta piezas en una sola malla, con un material por superficie y color por esquina."""

    def __init__(self, name):
        self.name = name
        self.points, self.faces, self.colors, self.surfaces = [], [], [], []
        self.used = []

    def add(self, points, faces, surface, paint):
        """paint(posición del vértice, centro de la cara) devuelve el color lineal."""
        if surface not in self.used:
            self.used.append(surface)
        base = len(self.points)
        self.points.extend(Vector(p) for p in points)
        for face in faces:
            face = list(dict.fromkeys(face))
            if len(face) < 3:
                continue
            middle = sum((self.points[base + i] for i in face), Vector()) / len(face)
            self.faces.append([base + i for i in face])
            fixed = isinstance(paint, Vector)
            self.colors.append([paint if fixed else paint(self.points[base + i], middle)
                                for i in face])
            self.surfaces.append(self.used.index(surface))

    def build(self, angle=40.0):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.points, [], self.faces)
        for surface in self.used:
            mesh.materials.append(material(surface))
        colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        for polygon, values, surface in zip(mesh.polygons, self.colors, self.surfaces):
            polygon.material_index = surface
            for loop, value in zip(polygon.loop_indices, values):
                colors.data[loop].color = (*value, 1.0)
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=math.radians(angle))
        ob = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(ob)
        mesh.calc_loop_triangles()
        print("%-14s %5d triángulos, %d superficies %s" % (
            self.name, len(mesh.loop_triangles), len(self.used),
            [round(v, 2) for v in ob.dimensions]))
        return ob


def lathe(profile, segments, turn=None):
    """Sólido de revolución sobre Z con perfil [(radio, altura)]; radio 0 cierra en punta."""
    points, rings = [], []
    for radius, height in profile:
        count = segments if radius > 0 else 1
        rings.append([len(points) + i for i in range(count)])
        for i in range(count):
            a = math.tau * i / segments
            points.append((radius * math.cos(a), radius * math.sin(a), height))
    faces = []
    for low, high in zip(rings, rings[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            faces.append((low[i % len(low)], low[j % len(low)],
                          high[j % len(high)], high[i % len(high)]))
    if turn:
        points = [turn @ Vector(p) for p in points]
    return points, faces


def tube(path, radii, sides):
    """Tubo cerrado a lo largo de un camino en el espacio."""
    points, faces = [], []
    for i, point in enumerate(path):
        along = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = along.orthogonal().normalized()
        if i:
            side = (last - along * last.dot(along)).normalized()
        last = side
        other = along.cross(side)
        radius = radii[i] if isinstance(radii, list) else radii
        for j in range(sides):
            a = math.tau * j / sides
            points.append(point + (side * math.cos(a) + other * math.sin(a)) * radius)
    for i in range(len(path) - 1):
        for j in range(sides):
            a, b = i * sides + j, i * sides + (j + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces.append(tuple(reversed(range(sides))))
    faces.append(tuple(range((len(path) - 1) * sides, len(path) * sides)))
    return points, faces


def rounded_box(size, radius, place=Matrix.Identity(4), segments=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, verts=bm.verts, vec=size)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=radius, segments=segments, affect="EDGES",
                    profile=.5)
    bm.verts.index_update()
    points = [place @ v.co for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return points, faces


# --- Cápsulas -------------------------------------------------------------------------

def on_sphere(azimuth, latitude, radius=1.0):
    return Vector((math.cos(azimuth) * math.cos(latitude), math.sin(azimuth) * math.cos(latitude),
                   math.sin(latitude))) * radius


def dot(model, azimuth, latitude, size, surface, color, radius=1.006, sides=8):
    """Disco chico apoyado sobre la esfera."""
    middle = on_sphere(azimuth, latitude, radius)
    normal = middle.normalized()
    u = normal.orthogonal().normalized()
    v = normal.cross(u)
    points = [middle + (u * math.cos(math.tau * i / sides)
                        + v * math.sin(math.tau * i / sides)) * size for i in range(sides)]
    model.add(points, [tuple(range(sides))], surface, color)


def mold_line(model, low, high, steps, surface, color):
    """Rebaba del molde: dos meridianos en relieve."""
    for azimuth in (math.radians(100), math.radians(280)):
        path = [on_sphere(azimuth, low + (high - low) * i / steps, 1.004) for i in range(steps + 1)]
        model.add(*tube(path, .013, 3), surface, color)


def capsule(name, repair):
    model = Model(name)
    base = TEAL if repair else INK
    half = math.pi / 2
    # Mitad superior transparente. El color del vértice es su tinte.
    tint = TEAL if repair else linear("#A9CBE6")
    dome = [(math.cos(half * i / 8), math.sin(half * i / 8)) for i in range(8)] + [(0, 1.0)]
    model.add(*lathe(dome, 28), "Shell", tint)
    mold_line(model, .16, half - .12, 7, "Shell", Vector((1, 1, 1)))
    # Mitad inferior, con un leve aclarado hacia la unión.
    bowl = [(0, -1.0)] + [(math.cos(half * i / 8), math.sin(half * i / 8)) for i in range(-7, 1)]
    model.add(*lathe(bowl, 28), "Toy",
              lambda p, c: base * (1.0 + (.55 if not repair else .1) * max(0, 1 + p.z * 1.6)))
    mold_line(model, -half + .12, -.2, 6, "Toy", base * (.7 if repair else 2.6))
    # Piso interior y encastre que entra en la tapa.
    floor = CREAM if repair else base * 1.4
    model.add(*lathe([(.92, -.02), (0, .0)], 24), "Toy", floor)
    skirt = [(.95, -.02), (.945, .2), (.925, .215), (.905, .2), (.9, -.02)]
    model.add(*lathe(skirt, 28), "Toy",
              lambda p, c: CREAM if c.z > .2 else base * (1.0 if repair else 1.8))
    # Aro crema con filetes tinta.
    ring = [(.97, -.155), (1.07, -.145), (1.095, -.1), (1.145, -.085), (1.16, -.04),
            (1.16, .04), (1.145, .085), (1.095, .1), (1.07, .145), (.97, .155)]
    model.add(*lathe(ring, 28), "Toy", lambda p, c: INK if abs(c.z) > .095 else CREAM)
    # Pestaña de apertura, pegada a la mitad inferior, con dos estrías.
    tab = Matrix.Translation((0, -1.075, -.21)) @ Matrix.Rotation(math.radians(-17), 4, "X")
    model.add(*rounded_box((.46, .09, .27), .04, tab), "Toy", CREAM)
    for level in (-.035, -.09):
        grip = tab @ Matrix.Translation((0, -.047, level))
        model.add(*rounded_box((.3, .03, .025), .008, grip, 1), "Toy", INK)
    # Agujeritos de ventilación y punto de inyección.
    for side in (math.radians(20), math.radians(200)):
        for turn, lift in ((-.14, 0), (.14, 0), (0, .2)):
            dot(model, side + turn * 1.6, math.radians(52) + lift, .055, "Toy", INK)
            dot(model, side + turn, math.radians(-38) - lift, .075, "Toy",
                CREAM if not repair else INK, 1.004)
            dot(model, side + turn, math.radians(-38) - lift, .048, "Toy",
                INK * .3 if not repair else INK * .6, 1.009)
    model.add(*lathe([(.11, .985), (.085, 1.02), (.04, 1.03), (0, 1.032)], 10), "Toy", base)
    model.add(*lathe([(0, -1.03), (.05, -1.028), (.1, -1.015), (.13, -.985)], 10), "Toy",
              base * .8)
    if repair:
        # Cruz con cantos redondeados, con brazos en dos ejes: se lee desde cualquier giro.
        color = lambda p, c: TEAL * .85
        model.add(*rounded_box((.34, .34, .9), .11, Matrix.Translation((0, 0, .46))), "Toy", color)
        for size in ((1.32, .32, .34), (.32, 1.32, .34)):
            model.add(*rounded_box(size, .11, Matrix.Translation((0, 0, .47))), "Toy", color)
    else:
        paper(model)
    return model.build(45)


def paper(model):
    """Papelito plegado en acordeón: no dice qué trae la cápsula."""
    corners = [(-.5, -.1), (-.17, .12), (.17, -.12), (.5, .1)]
    for (ax, ay), (bx, by) in zip(corners, corners[1:]):
        a, b = Vector((ax, ay, 0)), Vector((bx, by, 0))
        side = (b - a).cross(Vector((0, 0, 1))).normalized() * .016
        points = []
        for offset in (side, -side):
            points += [a + offset + Vector((0, 0, .04)), b + offset + Vector((0, 0, .02)),
                       b + offset + Vector((0, 0, .64)), a + offset + Vector((0, 0, .7))]
        faces = [(0, 1, 2, 3), (5, 4, 7, 6), (3, 2, 6, 7), (1, 0, 4, 5), (1, 5, 6, 2),
                 (4, 0, 3, 7)]
        shade = .82 if bx > ax and by < ay else 1.0
        model.add(points, faces, "Toy", CREAM * shade)


# --- Misil de corcho ------------------------------------------------------------------

def missile():
    model = Model("Missile")
    # Perfil de atrás (radio 0,55) hacia adelante (0,45), con cantos gastados.
    profile = [(0, -.7), (.25, -.7), (.44, -.698), (.515, -.685), (.545, -.66)]
    # Anillos parejos, más dos pares apretados en los bordes de la banda pintada.
    levels = [-.66 + 1.29 * i / 22 for i in range(1, 22)]
    edges = [-.515, -.485, -.185, -.155]
    levels = [y for y in levels if min(abs(y - e) for e in edges) > .025] + edges
    for y in sorted(levels):
        profile.append((.548 - .09 * (y + .66) / 1.29, y))
    profile += [(.452, .64), (.425, .682), (.37, .698), (.2, .702), (0, .702)]
    turn = Matrix.Rotation(-math.pi / 2, 4, "X")
    points, faces = lathe(profile, 36, turn)

    def pore(p):
        return max(0.0, noise.noise(p * 8.5) - .22)

    def band(p):
        edge = .02 * noise.noise(Vector((p.x * 7, p.z * 7, 3.1)))
        return -.5 + edge < p.y < -.17 - edge

    shaped = []
    for p in points:
        radial = Vector((p.x, 0, p.z))
        if radial.length > .05:
            relief = .016 * noise.noise(p * 4.0) - .07 * pore(p)
            if band(p):
                relief = .012 + relief * .25
            p = p + radial.normalized() * relief
        shaped.append(p)
    originals = {tuple(round(v, 4) for v in s): p for s, p in zip(shaped, points)}

    def paint(p, c):
        source = originals.get(tuple(round(v, 4) for v in p), p)
        if band(source):
            return RED * (1 + .1 * noise.noise(source * 6))
        vein = noise.noise(Vector((source.x * 9, source.y * 2.2, source.z * 9)))
        tone = CORK * (1.0 + .38 * vein + .2 * noise.noise(source * 3.3))
        return tone * max(.3, 1 - 3.4 * pore(source))

    model.add(shaped, faces, "Cork", paint)
    # Cáncamo de metal y un trocito de hilo.
    model.add(*tube([Vector((0, -.68, 0)), Vector((0, -.81, 0))], [.045, .032], 8), "Metal", STEEL)
    eye = [Vector((0, -.9 + .1 * math.cos(a), .1 * math.sin(a)))
           for a in [math.tau * i / 14 for i in range(15)]]
    model.add(*tube(eye, .03, 6), "Metal", STEEL)
    thread = [Vector((.0, -.99, -.01)), Vector((.03, -1.03, -.08)), Vector((-.02, -1.08, -.15)),
              Vector((-.06, -1.15, -.17)), Vector((.0, -1.22, -.2)), Vector((.05, -1.27, -.28))]
    model.add(*tube(thread, .018, 5), "Cork", CREAM * .9)
    knot = [Vector((.028 * math.cos(a), -.99, .028 * math.sin(a)))
            for a in [math.tau * i / 8 for i in range(9)]]
    model.add(*tube(knot, .016, 4), "Cork", CREAM * .9)
    return model.build(50)


# --- Pegamento ------------------------------------------------------------------------

def glue_stain():
    """Charco continuo con borde grueso; su radio es el del efecto (2,5)."""
    model = Model("GlueStain")
    segments = 60
    # fracción del radio y altura
    rings = [(0, .09), (.3, .085), (.55, .075), (.72, .09), (.81, .17), (.875, .235),
             (.925, .23), (.965, .17), (.99, .08), (1.0, .0)]

    def edge(a):
        ring = Vector((math.cos(a), math.sin(a), 0))
        return 2.5 * (1 + .085 * noise.noise(ring * 1.7 + Vector((4.2, 0, 0)))
                      + .065 * noise.noise(ring * 4.5))

    points, ids = [], []
    for fraction, height in rings:
        count = segments if fraction else 1
        ids.append([len(points) + i for i in range(count)])
        for i in range(count):
            a = math.tau * i / segments
            r = edge(a) * fraction
            wobble = 1 + .14 * noise.noise(Vector((math.cos(a) * 3, math.sin(a) * 3, fraction * 4)))
            points.append((r * math.cos(a), r * math.sin(a), height * wobble))
    for k, (low, high) in enumerate(zip(ids, ids[1:])):
        faces = []
        for i in range(segments):
            j = (i + 1) % segments
            faces.append((low[i % len(low)], high[i % len(high)],
                          high[j % len(high)], low[j % len(low)]))
        outer = rings[k + 1][0]
        # Filete claro sobre la cresta: separa el charco de cualquier piso.
        color = GLUE_LIGHT if outer in (.925, .965) else GLUE * (.8 if outer < .75 else 1.0)
        used = sorted({i for face in faces for i in face})
        local = {old: new for new, old in enumerate(used)}
        model.add([points[i] for i in used], [[local[i] for i in f] for f in faces], "Glue", color)
    rng = random.Random(11)
    for i in range(12):
        a = math.tau * i / 12 + rng.uniform(-.2, .2)
        away = rng.uniform(.25, 1.75)
        size = rng.uniform(.08, .2)
        middle = Vector((math.cos(a) * away, math.sin(a) * away, .065))
        bubble = [(size, 0), (size * .87, size * .42), (size * .55, size * .68), (0, size * .8)]
        model.add(*lathe(bubble, 10, Matrix.Translation(middle)), "Glue",
                  lambda p, c, top=.065 + size * .5: GLUE_LIGHT * .55 if p.z > top else GLUE * 1.3)
        shine = [(size * .22, 0), (0, size * .06)]
        place = Matrix.Translation(middle + Vector((-size * .3, size * .3, size * .72)))
        model.add(*lathe(shine, 6, place), "Glue", CREAM)
    return model.build(55)


def glue_cloud():
    """Gotas unidas por hilos, para los aviones."""
    model = Model("GlueCloud")
    rng = random.Random(7)
    drops = []
    for index in range(9):
        size = rng.uniform(.6, 1.2) * .58
        at = Vector() if index == 0 else Vector((rng.uniform(-1.7, 1.7), rng.uniform(-1.7, 1.7), 0))
        at.z = rng.uniform(-.7, .7)
        drops.append((at, size))
    for at, size in drops:
        profile = [(0, -size)] + [(size * math.sin(math.pi * i / 9), -size * math.cos(math.pi * i / 9))
                                  for i in range(1, 9)] + [(0, size)]
        points, faces = lathe(profile, 14)
        shaped = [at + Vector(p) * (1 + .13 * noise.noise(Vector(p) * 2.2 + at)) for p in points]
        model.add(shaped, faces, "GlueDrop",
                  lambda p, c, at=at, size=size: GLUE.lerp(GLUE_LIGHT, max(0, (p.z - at.z) / size - .55)))
    for index in range(1, len(drops)):
        at, size = drops[index]
        other, width = min(drops[:index], key=lambda d: (d[0] - at).length)
        path, radii = [], []
        for i in range(7):
            k = i / 6
            sag = math.sin(math.pi * k)
            path.append(at.lerp(other, k) - Vector((0, 0, .22 * sag)))
            radii.append(.2 * (1 - sag) + .045)
        model.add(*tube(path, radii, 5), "GlueDrop", GLUE * 1.2)
    return model.build(60)


# --- Pila turbo -----------------------------------------------------------------------

def battery():
    model = Model("Battery")
    turn = Matrix.Rotation(-math.pi / 2, 4, "X")
    body = [(0, -.56), (.17, -.56), (.195, -.545), (.205, -.52), (.205, -.36), (.205, -.3),
            (.205, .37), (.205, .42), (.205, .47), (.19, .5), (.15, .51), (0, .51)]
    model.add(*lathe(body, 24, turn), "Toy",
              lambda p, c: INK if c.y < -.3 or .37 < c.y < .42 else YELLOW)
    model.add(*lathe([(.085, .505), (.085, .575), (.07, .595), (0, .6)], 14, turn), "Metal", STEEL)
    model.add(*lathe([(0, -.595), (.125, -.59), (.14, -.575), (.14, -.555)], 16, turn),
              "Metal", STEEL)
    # Borde de la envoltura en metal, en los dos extremos.
    for y in (-.53, .485):
        rim = [Vector((.2 * math.cos(a), y, .2 * math.sin(a)))
               for a in [math.tau * i / 20 for i in range(21)]]
        model.add(*tube(rim, .014, 4), "Metal", STEEL)
    # Doble flecha impresa arriba y a los costados.
    for side in (0.0, math.radians(78), math.radians(-78)):
        for tip in (.29, .05):
            chevron(model, side, tip)
    # Cuna: base, dos abrazaderas y sus tornillos.
    model.add(*rounded_box((.3, .8, .05), .018, Matrix.Translation((0, -.04, -.215))), "Toy", INK)
    for y in (-.36, .34):
        strap = [Vector((.218 * math.sin(a), y, .218 * math.cos(a)))
                 for a in [math.radians(-145 + 290 * i / 16) for i in range(17)]]
        model.add(*tube(strap, .028, 5), "Toy", INK)
        for x in (-.17, .17):
            screw = Matrix.Translation((x, y, -.19))
            model.add(*lathe([(.035, 0), (.028, .022), (0, .028)], 8, screw), "Metal", STEEL)
    return model.build(40)


def chevron(model, side, tip):
    """Punta de flecha hacia el frente, curvada sobre el cilindro."""
    points, faces = [], []
    for i in range(9):
        u = (i - 4) / 4
        a = side + u * .62
        for y in (tip - abs(u) * .12, tip - abs(u) * .12 - .1):
            points.append((.209 * math.sin(a), y, .209 * math.cos(a)))
    for i in range(8):
        faces.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
    model.add(points, faces, "Toy", INK)


# --- Banda elástica -------------------------------------------------------------------

def rubber_band():
    """Óvalo estirado con una torsión atrás: las dos hebras se cruzan y se lee como goma."""
    model = Model("RubberBand")
    steps = 56
    path = []
    for i in range(steps + 1):
        t = math.tau * i / steps
        y = math.cos(t)
        # El ancho cambia de signo cerca de la cola: ahí se cruzan las hebras.
        width = .52 * math.tanh((y + .42) * 3.2)
        path.append(Vector((width * math.sin(t), y, .12 * math.sin(t) * math.exp(-8 * (y + .42) ** 2))))
    points, faces = tube(path, .095, 8)
    model.add(points, faces[:-2], "Toy", lambda p, c: RED * (1.15 if p.z > .03 else .9))
    return model.build(60)


# --- Canicas --------------------------------------------------------------------------

def marble(name, base, vein, accent, twist):
    """Canica de vidrio con dos vetas en espiral."""
    model = Model(name)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=.45)
    bm.verts.index_update()
    points = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()

    def paint(p, c):
        around = math.atan2(p.y, p.x) + p.z * twist + .2 * noise.noise(p * 3)
        wave = math.cos(2 * around)

        def band(value, low, high):
            k = min(max((value - low) / (high - low), 0.0), 1.0)
            return k * k * (3 - 2 * k)

        color = base * (1.0 + .35 * noise.noise(p * 3))
        color = color.lerp(vein, band(wave, .35, .75) * (1 - band(abs(p.z), .34, .44)))
        return color.lerp(accent, band(-wave, .7, .92) * (1 - band(abs(p.z), .3, .4)))

    model.add(points, faces, "Glue", paint)
    return model.build(80)


# --- Imán -----------------------------------------------------------------------------

def magnet():
    """Herradura con las puntas hacia adelante y arriba, sobre una cuna como la de la pila."""
    model = Model("Magnet")
    tilt = Matrix.Translation((0, 0, .1)) @ Matrix.Rotation(math.radians(38), 4, "X")
    radius, reach = .3, .2
    path = [Vector((-radius, reach, 0)), Vector((-radius, 0, 0))]
    path += [Vector((-radius * math.cos(math.pi * i / 14), -radius * math.sin(math.pi * i / 14), 0))
             for i in range(1, 14)]
    path += [Vector((radius, 0, 0)), Vector((radius, reach, 0))]
    points, faces = tube(path, .125, 12)
    model.add([tilt @ p for p in points], faces, "Toy", RED)
    for x in (-radius, radius):
        tip = [Vector((x, reach, 0)), Vector((x, reach + .2, 0))]
        points, faces = tube(tip, .127, 12)
        model.add([tilt @ p for p in points], faces, "Metal", STEEL)
    model.add(*rounded_box((.34, .66, .05), .018, Matrix.Translation((0, -.04, -.215))), "Toy", INK)
    model.add(*rounded_box((.2, .2, .2), .04, Matrix.Translation((0, -.14, -.12))), "Toy", INK)
    for x in (-.11, .11):
        for y in (-.3, .22):
            screw = Matrix.Translation((x, y, -.19))
            model.add(*lathe([(.035, 0), (.028, .022), (0, .028)], 8, screw), "Metal", STEEL)
    return model.build(40)


# --- Resorte --------------------------------------------------------------------------

def spring():
    """Resorte de acero con base y tapa amarillas; el origen está en la base."""
    model = Model("Spring")
    turns, steps = 3.5, 60
    path = []
    for i in range(steps + 1):
        a = math.tau * turns * i / steps
        path.append(Vector((.42 * math.cos(a), .42 * math.sin(a), .12 + .96 * i / steps)))
    model.add(*tube(path, .075, 7), "Metal", STEEL)
    base = [(0, 0), (.56, 0), (.6, .04), (.56, .11), (0, .11)]
    model.add(*lathe(base, 24), "Toy", YELLOW)
    top = [(0, 1.08), (.48, 1.08), (.52, 1.13), (.47, 1.2), (0, 1.2)]
    model.add(*lathe(top, 24), "Toy", YELLOW)
    return model.build(45)


# --- Temporizador de cocina -----------------------------------------------------------

def kitchen_timer():
    model = Model("KitchenTimer")
    face = Matrix.Rotation(math.pi / 2, 4, "X")
    body = [(0, -.2), (.44, -.2), (.54, -.16), (.58, -.08), (.58, .08), (.54, .16), (.47, .19),
            (0, .19)]
    model.add(*lathe(body, 32, face), "Toy", CREAM)
    ring = [face @ Vector((.49 * math.cos(a), .49 * math.sin(a), .19))
            for a in [math.tau * i / 32 for i in range(33)]]
    model.add(*tube(ring, .075, 8), "Toy", RED)
    for i in range(12):
        long = .11 if i % 3 == 0 else .06
        place = face @ Matrix.Rotation(math.tau * i / 12, 4, "Z") \
            @ Matrix.Translation((0, .37 - long / 2, .195))
        model.add(*rounded_box((.045, long, .02), .008, place, 1), "Toy", INK)
    hand = face @ Matrix.Rotation(math.radians(-55), 4, "Z") @ Matrix.Translation((0, .12, .215))
    model.add(*rounded_box((.07, .32, .03), .012, hand, 1), "Toy", INK)
    model.add(*lathe([(.1, .19), (.09, .25), (.05, .27), (0, .275)], 14, face), "Toy", RED)
    # Perilla de arriba, estriada, y dos patas.
    model.add(*lathe([(.1, .55), (.1, .6), (.2, .61), (.22, .66), (.2, .76), (0, .78)], 12),
              "Toy", INK)
    for x in (-.32, .32):
        foot = Matrix.Translation((x, 0, -.56))
        model.add(*rounded_box((.16, .3, .12), .04, foot, 1), "Toy", INK)
    return model.build(40)


# --- Exportación ----------------------------------------------------------------------

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    objects = [capsule("Capsule", False), capsule("CapsuleRepair", True), missile(), glue_stain(),
               glue_cloud(), battery(), rubber_band(),
               marble("Marble", VIOLET * 1.3, CREAM, YELLOW, 2.5),
               marble("Marble1", BLUE, YELLOW, CREAM, -3.0),
               marble("Marble2", linear("#54BAA6"), VIOLET, CREAM, 2.0),
               magnet(), spring(), kitchen_timer()]
    for ob in objects:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "powerups.glb"), export_format="GLB",
                              use_selection=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    render = option("--render", "")
    if render:
        preview(objects, os.path.abspath(render))


def preview(objects, path):
    places = [(-3.2, 2.4, 1.0), (0, 2.4, 1.0), (3.2, 2.4, .6), (-2.8, -1.6, 0), (2.8, -1.4, 1.0),
              (0, -.4, .3), (-4.4, -4.6, .2), (-2.6, -4.6, .45), (-1.5, -4.6, .45),
              (-.4, -4.6, .45), (1.1, -4.6, .25), (2.5, -4.6, 0), (4.0, -4.6, .62)]
    for ob, place in zip(objects, places):
        ob.location = place
    for ob in objects[:2]:
        ob.rotation_euler.x = math.radians(20)
    objects[2].rotation_euler.z = math.radians(65)
    objects[5].rotation_euler.z = math.radians(60)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -.1))
    table = bpy.data.materials.new("Mesa")
    table.diffuse_color = (.7, .63, .5, 1)
    table.use_nodes = True
    next(n for n in table.node_tree.nodes if n.type == "BSDF_PRINCIPLED") \
        .inputs["Base Color"].default_value = (.7, .63, .5, 1)
    bpy.context.object.data.materials.append(table)
    bpy.ops.object.light_add(type="SUN", rotation=(.7, .5, 0))
    bpy.context.object.data.energy = 3
    world = bpy.data.worlds.new("W")
    bpy.context.scene.world = world
    world.color = (.4, .4, .42)
    bpy.ops.object.camera_add(location=(0, -14, 10.5), rotation=(math.radians(53), 0, 0))
    scene = bpy.context.scene
    scene.camera = bpy.context.object
    scene.camera.data.lens = 50
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 1400, 900
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


main()
