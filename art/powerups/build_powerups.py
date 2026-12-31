"""Modelos de las cápsulas y de las armas que se ven en carrera y en batalla (RF-79).

Uso: blender --background --factory-startup --python art/powerups/build_powerups.py -- \
         [--out client/assets/powerups] [--render imagen.png]

40 unidades equivalen a 1 metro. El frente de las armas es +Y (-Z en Godot).
El color va por vértice; cada material solo define rugosidad, metálico y alfa. Godot reconoce
el material "Shell" por su nombre y le pone el sombreador de cápsula.
"MineLight" y "EmpGlow" son superficies emisivas.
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
    "Metal": (.25, 1.0, 0.0, 1.0),
    "Paint": (.6, 0.0, 0.0, 1.0),
    "Copper": (.32, 1.0, 0.0, 1.0),
    "Lens": (.05, 0.0, .6, 1.0),
    "MineLight": (.3, 0.0, 0.0, 1.0),
    "EmpGlow": (.3, 0.0, 0.0, 1.0),
}
# nombre: color de emisión. Va fijo: glTF no multiplica la emisión por el color de vértice.
GLOWS = {"MineLight": "#FF2A14", "EmpGlow": "#7FE9FF"}


def linear(code):
    values = [int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return Vector([v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in values])


INK, CREAM, TEAL = linear("#1B2430"), linear("#F6EFE0"), linear("#54BAA6")
RED, YELLOW, STEEL = linear("#DA2A11"), linear("#F7C019"), linear("#C9CCD1")
# Violeta de la trampa (#571F69) aclarado un 10 %.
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
        if name in GLOWS:
            shader.inputs["Emission Color"].default_value = (*linear(GLOWS[name]), 1.0)
            shader.inputs["Emission Strength"].default_value = 2.0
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

# --- Pegamento ------------------------------------------------------------------------

# --- Pila turbo -----------------------------------------------------------------------

# --- Banda elástica -------------------------------------------------------------------

# --- Canicas --------------------------------------------------------------------------

# --- Imán -----------------------------------------------------------------------------

# --- Resorte --------------------------------------------------------------------------

# --- Temporizador de cocina -----------------------------------------------------------

# --- Armas ----------------------------------------------------------------------------

OLIVE, ARMY = linear("#66703A"), linear("#3D5236")
GREY, GUNMETAL = linear("#A9ADA6"), linear("#4A5058")
DARK, COPPER = linear("#23272B"), linear("#C97B47")
AMBER = linear("#F2B600")
# Giro que lleva el eje de revolución (Z) al frente (+Y).
AHEAD = Matrix.Rotation(-math.pi / 2, 4, "X")


def worn(base, amount=.14):
    """Pintura mate con manchas suaves."""
    return lambda p, c: base * (1.0 + amount * noise.noise(p * 7.0))


def prism(model, outline, thickness, place, surface, paint):
    """Chapa: contorno [(x, y)] extruido en Z."""
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1]))
    if area < 0:
        outline = outline[::-1]
    n = len(outline)
    points = [place @ Vector((x, y, z)) for z in (-thickness / 2, thickness / 2) for x, y in outline]
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    model.add(points, faces, surface, paint)


def fins(model, outline, thickness, surface, paint, start=45):
    """Cuatro aletas en cruz alrededor del eje Y; el contorno es [(radio, y)]."""
    for i in range(4):
        place = Matrix.Rotation(math.radians(start + 90 * i), 4, "Y")
        prism(model, outline, thickness, place, surface, paint)


def revolve(model, profile, segments, surface, paint, place=AHEAD):
    model.add(*lathe(profile, segments, place), surface, paint)


def bolt(model, place, size=.03, sides=6, color=STEEL):
    revolve(model, [(size, 0), (size * .8, size * .6), (0, size * .75)], sides, "Metal", color, place)


def guided_missile():
    model = Model("GuidedMissile")
    # Tobera hueca.
    revolve(model, [(0, -.86), (.11, -1.0), (.14, -1.0), (.13, -.94), (.12, -.88)], 20, "Metal",
            lambda p, c: DARK if c.xz.length < .105 else STEEL * .6)
    revolve(model, [(.12, -.9), (.19, -.89), (.21, -.85), (.21, -.55)], 24, "Paint", worn(ARMY))
    revolve(model, [(.21, -.55), (.21, .12)], 24, "Paint", worn(OLIVE))
    revolve(model, [(.21, .12), (.213, .13), (.213, .25), (.21, .26)], 24, "Toy", AMBER)
    revolve(model, [(.21, .26), (.21, .54)], 24, "Paint", worn(GREY))
    # Ojiva oscura, aro metálico y buscador de vidrio.
    revolve(model, [(.21, .54), (.205, .66), (.18, .77), (.145, .85)], 24, "Paint", worn(DARK))
    revolve(model, [(.145, .85), (.155, .86), (.155, .885), (.135, .895)], 24, "Metal", STEEL)
    revolve(model, [(.135, .895), (.12, .94), (.085, .975), (.045, .995), (0, 1.0)], 24, "Lens",
            DARK * .25)
    # Franjas tinta sobre la banda amarilla y juntas del cuerpo.
    for y, color in ((.155, DARK), (.225, DARK), (-.55, GUNMETAL), (.54, GUNMETAL)):
        revolve(model, [(.212, y - .009), (.218, y), (.212, y + .009)], 24, "Metal", color)
    fins(model, [(.19, -.56), (.43, -.76), (.43, -.92), (.19, -.88)], .028, "Paint", worn(GREY))
    fins(model, [(.19, .5), (.34, .39), (.34, .31), (.19, .32)], .024, "Paint", worn(GREY))
    return model.build(40)


def cannon_shell():
    model = Model("CannonShell")
    steel = GUNMETAL * .75
    revolve(model, [(0, -.45), (.15, -.45), (.175, -.43), (.18, -.37)], 20, "Metal", steel)
    revolve(model, [(.18, -.37), (.2, -.36), (.2, -.33)], 20, "Metal", steel)
    # Banda de forzamiento de cobre, con dos estrías.
    revolve(model, [(.2, -.33), (.215, -.32), (.215, -.27), (.203, -.262), (.215, -.254),
                    (.215, -.21), (.2, -.2)], 20, "Copper", COPPER)
    revolve(model, [(.2, -.2), (.2, .02), (.195, .1), (.178, .19), (.148, .27), (.11, .34),
                    (.07, .39)], 20, "Metal", steel)
    revolve(model, [(.2, -.065), (.202, -.06), (.202, -.015), (.2, -.01)], 20, "Toy", AMBER)
    revolve(model, [(.07, .39), (.062, .4), (.04, .435), (0, .45)], 20, "Metal", STEEL)
    return model.build(40)


def bomb():
    model = Model("Bomb")
    body = [(0, -.66), (.07, -.65), (.1, -.55), (.16, -.38), (.22, -.2), (.248, -.02), (.25, .2),
            (.25, .3)]
    revolve(model, body, 20, "Paint", worn(OLIVE))
    revolve(model, [(.25, .3), (.256, .31), (.253, .4), (.243, .41)], 20, "Toy", AMBER)
    revolve(model, [(.243, .41), (.222, .5), (.18, .59), (.12, .66), (.06, .695)], 20, "Paint",
            worn(OLIVE))
    revolve(model, [(.06, .695), (.062, .72), (.035, .745), (0, .75)], 16, "Metal", STEEL)
    fins(model, [(.06, -.38), (.29, -.56), (.29, -.75), (.06, -.7)], .028, "Paint", worn(ARMY))
    # Anillo estabilizador de la cola.
    revolve(model, [(.265, -.75), (.285, -.75), (.285, -.63), (.265, -.63), (.265, -.75)], 24,
            "Paint", worn(ARMY))
    # Argollas de enganche.
    for y in (-.02, .18):
        loop = [Vector((0, y + .05 * math.cos(a), .25 + .045 * math.sin(a)))
                for a in [math.pi * i / 6 for i in range(7)]]
        model.add(*tube(loop, .014, 4), "Metal", STEEL)
    return model.build(40)


def mine():
    """Mina antitanque; el origen está en la base."""
    model = Model("Mine")
    up = Matrix.Identity(4)
    revolve(model, [(0, 0), (.54, 0), (.6, .04), (.6, .14), (.56, .17), (.46, .2), (.43, .2)], 26,
            "Paint", worn(ARMY), up)
    # Plato de presión separado por una canaleta.
    revolve(model, [(.43, .2), (.42, .175), (.39, .175), (.38, .235), (.35, .255), (0, .265)], 28,
            "Paint", lambda p, c: DARK if c.xy.length > .385 else ARMY * 1.35, up)
    for i in range(8):
        place = Matrix.Rotation(math.tau * i / 8, 4, "Z") @ Matrix.Translation((.255, 0, .262))
        model.add(*rounded_box((.19, .055, .034), .012, place, 1), "Paint", ARMY * .8)
    # Espoleta central con la luz arriba.
    revolve(model, [(.135, .25), (.13, .285), (.095, .292)], 16, "Metal", GUNMETAL, up)
    revolve(model, [(.095, .292), (.09, .3), (.062, .302)], 16, "Toy", AMBER, up)
    revolve(model, [(.062, .298), (.052, .318), (.028, .33), (0, .333)], 12, "MineLight",
            linear("#FF2A14"), up)
    for i in range(8):
        a = math.tau * (i + .5) / 8
        bolt(model, Matrix.Translation((.51 * math.cos(a), .51 * math.sin(a), .183)), .033, 5)
    return model.build(40)


def rocket_booster():
    """Va en el soporte del techo, con las mismas medidas de apoyo que la pila."""
    model = Model("RocketBooster")
    # Tobera acampanada y hueca.
    revolve(model, [(0, -.45), (.15, -.62), (.182, -.62), (.15, -.55), (.105, -.49), (.11, -.45)],
            24, "Metal", lambda p, c: DARK if c.xz.length < .125 else GUNMETAL)
    revolve(model, [(.11, -.46), (.17, -.44), (.205, -.4), (.21, -.36)], 24, "Metal", STEEL * .8)
    revolve(model, [(.21, -.36), (.21, .3)], 24, "Paint", worn(GREY))
    revolve(model, [(.212, .16), (.215, .17), (.215, .24), (.212, .25)], 24, "Toy", RED)
    revolve(model, [(.21, .3), (.19, .4), (.15, .49), (.09, .56), (.04, .59), (0, .6)], 24,
            "Paint", worn(ARMY))
    for y in (-.36, .3):
        revolve(model, [(.212, y - .012), (.222, y), (.212, y + .012)], 24, "Metal", STEEL)
    fins(model, [(.2, -.14), (.31, -.32), (.31, -.44), (.2, -.4)], .024, "Paint", worn(ARMY))
    # Cuna y abrazaderas.
    model.add(*rounded_box((.3, .8, .05), .018, Matrix.Translation((0, -.04, -.215)), 1),
              "Paint", DARK)
    for y in (-.25, .08):
        strap = [Vector((.224 * math.sin(a), y, .224 * math.cos(a)))
                 for a in [math.radians(-145 + 290 * i / 16) for i in range(17)]]
        model.add(*tube(strap, .028, 5), "Metal", DARK * 2)
        for x in (-.17, .17):
            bolt(model, Matrix.Translation((x, y, -.19)), .035, 8)
    return model.build(40)


def flare_launcher():
    """Lanzabengalas; apoya a la misma altura que el imán."""
    model = Model("FlareLauncher")
    model.add(*rounded_box((.9, .8, .05), .018, Matrix.Translation((0, 0, -.215)), 1),
              "Paint", DARK)
    model.add(*rounded_box((.82, .72, .18), .035, Matrix.Translation((0, 0, -.1))),
              "Paint", worn(OLIVE))
    lean = Matrix.Rotation(math.radians(28), 4, "X")
    for x in (-.25, 0, .25):
        for y in (-.14, .19):
            place = Matrix.Translation((x, y, -.04)) @ lean
            revolve(model, [(.11, -.03), (.11, .16), (.102, .17)], 14, "Paint",
                    worn(GUNMETAL), place)
            revolve(model, [(.102, .17), (.108, .18), (.108, .2), (.082, .2), (.078, .15)], 14,
                    "Metal", STEEL * .8, place)
            revolve(model, [(.078, .15), (.05, .175), (0, .185)], 10, "Toy", RED, place)
    # Franja de peligro en el frente y bulones en las esquinas.
    for i in range(6):
        x = -.3 + .12 * i
        prism(model, [(x - .03, -.05), (x + .03, -.05), (x + .07, .05), (x + .01, .05)], .008,
              Matrix.Translation((0, .361, -.1)) @ Matrix.Rotation(math.pi / 2, 4, "X"),
              "Toy", AMBER)
    for x in (-.4, .4):
        for y in (-.35, .35):
            bolt(model, Matrix.Translation((x, y, -.19)), .032)
    return model.build(40)


def jump_jet():
    """Propulsor de salto: cuelga del origen, que está en su cara superior."""
    model = Model("JumpJet")
    model.add(*rounded_box((1.2, 1.2, .09), .025, Matrix.Translation((0, 0, -.045))),
              "Paint", worn(GUNMETAL))
    up = Matrix.Identity(4)
    for x in (-.38, .38):
        for y in (-.38, .38):
            place = Matrix.Translation((x, y, 0))
            revolve(model, [(0, -.2), (.15, -.35), (.185, -.35), (.155, -.29), (.11, -.21),
                            (.11, -.18)], 20, "Metal",
                    lambda p, c, x=x, y=y: DARK if (c.xy - Vector((x, y))).length < .135
                    else STEEL * .75, place)
            revolve(model, [(.11, -.19), (.16, -.17), (.16, -.085)], 20, "Paint", worn(ARMY), place)
            revolve(model, [(.163, -.15), (.168, -.14), (.163, -.13)], 20, "Copper", COPPER, place)
    # Depósito central y caños hacia cada tobera.
    revolve(model, [(0, -.26), (.11, -.255), (.17, -.22), (.18, -.085)], 20, "Paint",
            worn(OLIVE), up)
    for x in (-.38, .38):
        for y in (-.38, .38):
            path = [Vector((x * .25, y * .25, -.17)), Vector((x * .75, y * .75, -.14))]
            model.add(*tube(path, .035, 6), "Copper", COPPER)
    for x, y in ((-.52, 0), (.52, 0), (0, -.52), (0, .52)):
        bolt(model, Matrix.Translation((x, y, -.09)) @ Matrix.Rotation(math.pi, 4, "X"), .04)
    return model.build(40)


def emp_coil():
    model = Model("EmpCoil")
    up = Matrix.Identity(4)
    revolve(model, [(0, -.55), (.38, -.55), (.42, -.51), (.42, -.43), (.36, -.41)], 24, "Paint",
            worn(GUNMETAL), up)
    # Aislante de discos.
    profile = [(.2, -.41)]
    for i in range(4):
        z = -.38 + .13 * i
        profile += [(.17, z), (.29 - .022 * i, z + .045), (.29 - .022 * i, z + .065),
                    (.14, z + .11)]
    profile += [(.13, .17)]
    revolve(model, profile, 16, "Lens", DARK * .8, up)
    # Toroide: núcleo oscuro con el bobinado de cobre alrededor.
    major, minor, height = .34, .105, .28
    core = [Vector((major * math.cos(a), major * math.sin(a), height))
            for a in [math.tau * i / 20 for i in range(21)]]
    model.add(*tube(core, minor, 6), "Paint", DARK)
    turns, per = 18, 7
    wire = []
    for i in range(turns * per + 1):
        a = math.tau * i / (turns * per)
        b = math.tau * i / per
        r = major + (minor + .014) * math.cos(b)
        wire.append(Vector((r * math.cos(a), r * math.sin(a),
                            height + (minor + .014) * math.sin(b))))
    model.add(*tube(wire, .026, 4), "Copper", COPPER)
    # Núcleo luminoso y aro en la base.
    revolve(model, [(.09, .15), (.07, .24), (.07, .37)], 12, "Metal", STEEL, up)
    revolve(model, [(0, .35), (.08, .37), (.13, .43), (.12, .5), (.07, .54), (0, .55)], 14,
            "EmpGlow", linear("#7FE9FF"), up)
    ring = [Vector((.39 * math.cos(a), .39 * math.sin(a), -.41))
            for a in [math.tau * i / 20 for i in range(21)]]
    model.add(*tube(ring, .022, 4), "EmpGlow", linear("#7FE9FF"))
    return model.build(45)


def armor_plate():
    model = Model("ArmorPlate")
    steel = linear("#7D848C")

    def edge(p, c):
        # Cantos gastados: el metal asoma en los biseles.
        if abs(c.x) > .74 or abs(c.z) > .34:
            return STEEL * (.85 + .35 * noise.noise(p * 9.0))
        return steel * (1.0 + .12 * noise.noise(p * 5.0))

    outline = [(-.8, -.27), (-.67, -.4), (.67, -.4), (.8, -.27), (.8, .27), (.67, .4),
               (-.67, .4), (-.8, .27)]
    stand = Matrix.Rotation(math.pi / 2, 4, "X")
    # Tres capas: la del medio es la más grande y forma el bisel.
    rings = [(-.06, .93, .87), (-.03, 1.0, 1.0), (.03, 1.0, 1.0), (.06, .93, .87)]
    points = [Vector((x * sx, y, z * sz)) for y, sx, sz in rings for x, z in outline]
    faces = [tuple(range(8)), tuple(reversed(range(24, 32)))]
    for k in range(3):
        faces += [(k * 8 + i, k * 8 + 8 + i, k * 8 + 8 + (i + 1) % 8, k * 8 + (i + 1) % 8)
                  for i in range(8)]
    model.add(points, faces, "Metal",
              lambda p, c: steel * .9 if abs(c.y) > .059 else
              STEEL * (.8 + .4 * noise.noise(p * 9.0)))
    for side in (-1, 1):
        face = stand if side < 0 else Matrix.Rotation(-math.pi / 2, 4, "X")
        for x in (-.31, .31):
            model.add(*rounded_box((.52, .014, .46), .006, Matrix.Translation((x, side * .062, 0)), 1),
                      "Paint", worn(steel * .8, .25))
        for x in (-.66, 0, .66):
            for z in (-.27, .27):
                bolt(model, Matrix.Translation((x, side * .058, z)) @ face, .044, 8)
    # Raspones.
    for x, z, turn in ((-.4, .1, .5), (.22, -.08, .7), (.3, -.03, .65)):
        for side in (-1, 1):
            place = Matrix.Translation((x, side * .072, z)) @ Matrix.Rotation(turn, 4, "Y")
            model.add(*rounded_box((.16, .003, .009), .001, place, 1), "Metal", STEEL)
    return model.build(35)


# --- Exportación ----------------------------------------------------------------------

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    objects = [capsule("Capsule", False), capsule("CapsuleRepair", True), guided_missile(), cannon_shell(), bomb(),
               mine(), rocket_booster(), flare_launcher(), jump_jet(), emp_coil(), armor_plate()]
    for ob in objects:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "powerups.glb"), export_format="GLB",
                              use_selection=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    render = option("--render", "")
    if render:
        preview(objects, os.path.abspath(render))


def preview(objects, path):
    places = [(-1.8, 1.6, 1.0), (1.8, 1.6, 1.0),
              (-4.0, -2.0, .35), (-2.4, -2.0, .2), (-1.2, -2.0, .3), (.4, -2.0, 0),
              (2.0, -2.0, .25), (3.7, -2.0, .25), (-2.8, -4.4, .5), (0, -4.4, .55),
              (2.6, -4.4, .4)]
    for ob, place in zip(objects, places):
        ob.location = place
    for ob in objects[:2]:
        ob.rotation_euler.x = math.radians(20)
    for index in (2, 3, 4, 6):
        objects[index].rotation_euler.z = math.radians(-60)
    # El propulsor de salto se muestra dado vuelta para ver las toberas.
    objects[8].rotation_euler.x = math.radians(180)
    objects[8].location.z = 0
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
    bpy.ops.object.camera_add(location=(0, -16.5, 11.6), rotation=(math.radians(53), 0, 0))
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
