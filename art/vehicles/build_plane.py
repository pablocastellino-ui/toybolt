"""Construye el avión "plane": malla, UV y texturas del acabado de metal a escala (RF-79, DT-08).

Uso: blender --background --factory-startup --python art/vehicles/build_plane.py -- [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Ejes de Blender: X derecha, Y frente, Z arriba. El glTF los convierte a -Z como frente.
El origen es el centro de gravedad: bajo el ala, a un tercio de la cuerda.
Avioneta de ala alta inventada, sin tren: parte de las proporciones de una biplaza de escuela y
cambia cola en T, puntas de ala levantadas, hélice de tres palas, ventanillas y capó.
Medidas en unidades del juego: 40 equivalen a 1 m (docs/flujo-aviones.md).
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toy_kit import *  # noqa: E402,F403
from toy_kit import configure, run  # noqa: E402

WING, TAIL, STRUT, TIP, SPINNER, BLADE = range(16, 22)
HUB = (0, 1.44, -.03)
# Fuselaje: y, medio ancho, z inferior, z superior, exponente (2 es elipse; más, caja).
BODY_TABLE = np.array([
    (-1.72, .035, .02, .10, 2.0), (-1.45, .085, -.05, .15, 2.1), (-1.05, .20, -.20, .20, 2.4),
    (-.78, .285, -.30, .28, 2.8), (-.42, .335, -.365, .48, 3.2), (.02, .35, -.385, .50, 3.4),
    (.42, .345, -.385, .485, 3.3), (.74, .335, -.365, .235, 3.0), (1.05, .315, -.335, .205, 2.7),
    (1.28, .27, -.27, .165, 2.4), (1.38, .225, -.225, .13, 2.2)])
WING_Z, WING_LE, SPAN = .47, .47, 2.0
CHORDS = (.80, .60)      # Raíz y punta.
DOOR_WINDOW = [(.47, .06), (.33, .33), (-.03, .33), (-.03, .06)]
REAR_WINDOW = [(-.11, .06), (-.11, .33), (-.40, .33), (-.55, .16), (-.50, .06)]
WINDSHIELD = [(-.265, .275), (.265, .275), (.215, .415), (-.215, .415)]
REAR_GLASS = [(-.225, .30), (.225, .30), (.19, .405), (-.19, .405)]


# --- Fuselaje ------------------------------------------------------------------------

def profile(y, reach=.045):
    """Medidas del fuselaje en y, con los quiebres suavizados."""
    ys = np.linspace(y - reach, y + reach, 15)
    return [float(np.mean(np.interp(ys, BODY_TABLE[:, 0], BODY_TABLE[:, k]))) for k in range(1, 5)]


def section(y, inset=0.0, count=16):
    """Media sección (x, z) de abajo hacia arriba: superelipse más angosta en el techo."""
    w, low, high, e = profile(y)
    w, low, high = w - inset, low + inset, high - inset
    middle, half = (low + high) / 2, (high - low) / 2
    points = []
    for i in range(count + 1):
        a = -math.pi / 2 + math.pi * i / count
        c, s = max(0.0, math.cos(a)), math.sin(a)
        z = middle + half * math.copysign(abs(s) ** (2 / e), s)
        x = w * c ** (2 / e) * (1 - .22 * float(smooth(.05, .5, z)))
        points.append((0.0 if i in (0, count) else x, z))
    return points


def build_fuselage():
    front, back = BODY_TABLE[-1, 0], BODY_TABLE[0, 0]
    ys = [y for y in np.arange(back + .08, front - .05, .085)]
    ends = []
    for y, sign in ((back, -1), (front, 1)):  # Remates redondeados.
        ends.append([(y + sign * .03 * math.sin(a), section(y, .03 * (1 - math.cos(a))))
                     for a in (0, .6, 1.1, 1.5)])
    shell = loft("Shell", ends[0][::-1] + [(y, section(y)) for y in ys] + ends[1], BODY)
    skin = shell.copy()
    skin.data = shell.data.copy()
    bpy.context.collection.objects.link(skin)

    # Cabina hueca: el fuselaje queda con el espesor de una pieza de fundición.
    inner = [y for y in np.arange(-.76, .72, .074)]
    subtract(shell, loft("Cavity", [(y, section(y, .04)) for y in inner], INTERIOR))
    for side in (-1, 1):
        for outline in (DOOR_WINDOW, REAR_WINDOW):
            low, high = sorted((side * .16, side * .8))
            subtract(shell, prism("Cut", outline, "X", low, high, TRIM, .04))
    subtract(shell, prism("Cut", WINDSHIELD, "Y", .40, 1.0, TRIM, .035))
    subtract(shell, prism("Cut", REAR_GLASS, "Y", -1.1, -.40, TRIM, .03))
    # Tomas de aire del capó, con fondo.
    for side in (-1, 1):
        subtract(shell, box("Cut", (side * .125, 1.40, .045), (.13, .16, .075), WELL, .03))
    subtract(shell, box("Cut", (0, 1.40, -.165), (.17, .16, .06), WELL, .025))
    # Encastre del soporte de exhibición.
    socket = tube("Cut", (0, 0, 0), .045, .10, WELL, segments=16, width=.0001)
    socket.data.transform(Matrix.Translation((0, 0, -.385)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    subtract(shell, socket)
    if max(abs(v.co.y) for v in shell.data.vertices) > -back + .04:
        raise RuntimeError("Un recorte del fuselaje falló: quedaron restos de la herramienta")

    # Las normales vienen de la malla sin cortar, para que no se note el corte.
    group = shell.vertex_groups.new(name="skin")
    parts = shell.data.attributes["part"].data
    group.add(list({v for f in shell.data.polygons if parts[f.index].value == BODY
                    for v in f.vertices}), 1.0, "REPLACE")
    shell.data.set_sharp_from_angle(angle=math.radians(35))
    for f in shell.data.polygons:
        if parts[f.index].value != BODY:
            for loop in f.loop_indices:
                shell.data.edges[shell.data.loops[loop].edge_index].use_edge_sharp = True
    transfer = shell.modifiers.new("Normals", "DATA_TRANSFER")
    transfer.object = skin
    transfer.use_loop_data = True
    transfer.data_types_loops = {"CUSTOM_NORMAL"}
    transfer.loop_mapping = "POLYINTERP_NEAREST"
    transfer.vertex_group = "skin"
    transfer.max_distance = .004
    transfer.use_max_distance = True
    apply(shell)
    bpy.data.objects.remove(skin)
    return shell


def build_glass():
    """Pieza de acrílico: el mismo fuselaje, metido por detrás de la chapa."""
    glass = loft("Glass", [(y, section(y, .02)) for y in np.arange(-.92, .84, .08)], GLASS)
    bm = bmesh.new()
    bm.from_mesh(glass.data)
    remove = []
    for face in bm.faces:
        c = face.calc_center_median()
        hidden = face.normal.z > .8 and -.38 < c.y < .40  # Bajo el ala.
        if c.z < .03 or hidden or len(face.verts) > 4 or abs(face.normal.y) > .98:
            remove.append(face)
    bmesh.ops.delete(bm, geom=remove, context="FACES")
    bm.to_mesh(glass.data)
    bm.free()
    return glass


# --- Alas y cola ---------------------------------------------------------------------

def foil(chord, thickness, edge):
    """Perfil alar cerrado (atrás, arriba). El borde de fuga es grueso: un filo no se funde."""
    xs = [0, .015, .06, .15, .30, .50, .75, 1.0]
    def half(x):
        t = 5 * thickness * (.2969 * math.sqrt(x) - .126 * x - .3516 * x * x + .2843 * x ** 3
                             - .1036 * x ** 4)
        return max(t * chord, edge / 2 * smooth(.3, 1, x)) if x else 0
    upper = [(x * chord, float(half(x)) * 1.15) for x in xs]
    lower = [(x * chord, -float(half(x)) * .85) for x in xs[1:]]
    return upper + lower[::-1]


def lifting(name, sections, part, cap=True):
    """Une perfiles: cada sección es (origen del borde de ataque, eje de espesor, perfil)."""
    bm = bmesh.new()
    rings = []
    for origin, up, points in sections:
        origin, up = Vector(origin), Vector(up).normalized()
        rings.append([bm.verts.new(origin + Vector((0, -back, 0)) + up * h) for back, h in points])
    count = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(count):
            bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
    if cap:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    ob = new_object(name, bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(42))
    return ob


def wing_edge(ax):
    """Borde de ataque y borde de fuga (y) a una distancia ax del centro."""
    t = np.clip(ax / SPAN, 0, 1.05)
    return WING_LE - .05 * t, WING_LE - .05 * t - (CHORDS[0] + (CHORDS[1] - CHORDS[0]) * t)


def build_wing():
    objects = []
    sections = []
    for x in np.linspace(-SPAN, SPAN, 17):
        lead, trail = wing_edge(abs(x))
        sections.append(((x, lead, WING_Z + .03 * abs(x)), (0, 0, 1),
                         foil(lead - trail, .135, .026)))
    objects.append(lifting("Wing", sections, WING))
    # Puntas levantadas: roja a la izquierda y verde a la derecha, para leer el alabeo.
    lead, trail = wing_edge(SPAN)
    for side in (-1, 1):
        tip = []
        curve = np.array([(0, -.004, 1.0), (14, .07, .97), (34, .14, .90), (56, .195, .80),
                          (72, .23, .66), (78, .25, .48)])
        for step in np.linspace(0, 5, 14):
            a, out, scale = (float(np.interp(step, range(6), curve[:, k])) for k in range(3))
            r = math.radians(a)
            rise = out * math.tan(r * .62)
            chord = (lead - trail) * scale
            tip.append(((side * (SPAN + out), lead - (lead - trail) * (1 - scale) * .75,
                         WING_Z + .03 * SPAN + rise), (-side * math.sin(r), 0, math.cos(r)),
                        foil(chord, .135 * (1 - .25 * (1 - scale)), .026)))
        objects.append(lifting("Tip", tip, TIP))
        # Montante de una pieza, de sección aerodinámica.
        strut = []
        for t in (0, .5, 1):
            low, high = Vector((side * .315, .25, -.20)), Vector((side * 1.12, .22, WING_Z + .01))
            strut.append((low.lerp(high, t), (-side * .64, 0, .77), foil(.13, .30, .02)))
        objects.append(lifting("Strut", strut, STRUT))
        for z, x in ((-.20, .325), (WING_Z - .015, 1.12)):
            objects.append(box("Shoe", (side * x, .185, z), (.08, .20, .06), STRUT, .015, 0, 1))
    return objects


def build_tail():
    """Cola en T, con la deriva en flecha."""
    fin = []
    for z, lead, chord in ((.06, -.98, .70), (.16, -1.10, .60), (.45, -1.27, .47),
                           (.72, -1.42, .40), (.80, -1.47, .37)):
        fin.append(((0, lead, z), (1, 0, 0), foil(chord, .13, .024)))
    objects = [lifting("Fin", fin, TAIL)]
    plane = []
    for x in (-.80, -.785, -.74, -.4, 0, .4, .74, .785, .80):
        t = abs(x) / .80
        scale = {.80: .72, .785: .9}.get(abs(x), 1.0)
        chord = (.40 - .10 * t) * scale
        plane.append(((x, -1.44 - .06 * t - .05 * (1 - scale), .815), (0, 0, 1),
                      foil(chord, .12, .024)))
    objects.append(lifting("Stabilizer", plane, TAIL))
    # Carenado en la unión de la T.
    bullet = lathe([(0, .30), (.022, .27), (.036, .18), (.038, .04), (.026, -.10), (0, -.17)], 12,
                   TAIL, "Bullet")
    bullet.matrix_world = Matrix.Translation((0, -1.65, .812)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
    bpy.context.view_layer.update()
    return objects + [bullet]


def build_details():
    objects = []
    for side in (-1, 1):
        objects.append(box("Seat", (side * .15, .02, -.18), (.24, .28, .10), INTERIOR, .03, 0, 1))
        objects.append(box("Back", (side * .15, -.17, .02), (.23, .08, .36), INTERIOR, .03, .15, 1))
        ring = lathe([(.06 + .01 * math.cos(a), .01 * math.sin(a))
                      for a in np.linspace(0, math.tau, 5)], 10, INTERIOR, "Yoke")
        ring.matrix_world = Matrix.Translation((side * .15, .40, .06)) \
            @ Matrix.Rotation(math.pi / 2, 4, "Z")
        bpy.context.view_layer.update()
        objects.append(ring)
        objects.append(box("Handle", (side * .345, .03, -.03), (.03, .09, .024), CHROME, .008, 0, 1))
        objects.append(tube("Exhaust", (side * .13, 1.02, -.345), .032, .20, STEEL, segments=14,
                            hollow=.05))
    objects.append(box("Panel", (0, .56, .07), (.52, .10, .20), INTERIOR, .02, 0, 1))
    # Antena y tubo Pitot gruesos: a escala real serían invisibles e irrompibles.
    objects.append(box("Antenna", (0, .02, .575), (.022, .08, .11), TRIM, .008, .25, 1))
    objects.append(tube("Pitot", (-1.45, .47, WING_Z - .02), .014, .16, STEEL, segments=8, width=.003))
    objects.append(box("PitotLeg", (-1.45, .40, WING_Z), (.022, .05, .05), STEEL, .005, 0, 1))
    objects.append(tube("Beacon", (0, -1.72, .85), .024, .05, AMBER, segments=12, width=.008))
    # Remaches de unión entre las dos mitades del fuselaje.
    for y in (.62, -.62):
        rivet = lathe([(0, .022), (.022, .018), (.038, .008), (.042, 0)], 12, STEEL, "Rivet")
        rivet.matrix_world = Matrix.Translation((0, y, profile(y)[1] + .004)) \
            @ Matrix.Rotation(math.pi / 2, 4, "Y")
        bpy.context.view_layer.update()
        objects.append(rivet)
    return objects


def build_body():
    return join([build_fuselage()] + build_wing() + build_tail() + build_details(), "Body")


def build_propeller():
    """Tres palas macizas y cono pulido. El origen es el eje: gira sobre Y (Z en Godot)."""
    cone = lathe([(0, .20), (.035, .19), (.075, .14), (.105, .065), (.115, 0), (.115, -.035),
                  (0, -.035)], 24, SPINNER, "Spinner")
    cone.data.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))
    cone.data.set_sharp_from_angle(angle=math.radians(40))
    objects = [cone]
    for k in range(3):
        bm = bmesh.new()
        rings = []
        for r, chord, twist, thick in ((.08, .07, 50, .040), (.18, .115, 40, .034),
                                       (.34, .135, 28, .028), (.50, .12, 20, .024),
                                       (.59, .095, 16, .022), (.625, .05, 15, .018)):
            a = math.radians(twist)
            ring = []
            for i in range(10):
                q = math.tau * i / 10
                u, v = chord / 2 * math.cos(q), thick / 2 * math.sin(q)
                ring.append(bm.verts.new((u * math.cos(a) - v * math.sin(a),
                                          u * math.sin(a) + v * math.cos(a), r)))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for i in range(10):
                bm.faces.new((a[i], a[(i + 1) % 10], b[(i + 1) % 10], b[i]))
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
        bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.tau * k / 3, 4, "Y"), verts=bm.verts)
        blade = new_object("Blade", bm, BLADE)
        blade.data.set_sharp_from_angle(angle=math.radians(50))
        objects.append(blade)
    return join(objects, "Propeller")


# --- Detalle por texel ---------------------------------------------------------------

def paint_maps(m):
    p, n, part = m["p"], m["n"], m["part"]
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ax = np.abs(x)
    layers = Layers(p)
    albedo, rough, metal, coat = layers.albedo, layers.rough, layers.metal, layers.coat
    paint, stripe, height, cavity = layers.paint, layers.stripe, layers.height, layers.cavity
    fill, groove = layers.fill, layers.groove

    def rivets(u, v, line, step, mask, radius=.0085):
        """Hilera de remaches a lo largo de u, sobre v = line. Más grandes que a escala."""
        d = np.hypot(np.mod(u, step) - step / 2, v - line)
        height[:] += np.where(mask, smooth(radius, radius * .4, d) * .005, 0)

    def polished(mask):
        """Metal a la vista: pulido, con el rayado fino del trapo."""
        fill(mask, "#D2D5D9", .15, 1.0, .25)
        rough[:] += np.where(mask, (noise(p * (90, 6, 90), 1, 31) - .5) * .10, 0)

    dust = noise(p, 30, 11) * .6 + noise(p, 85, 12) * .4
    body, wing, tail, strut = (part == k for k in (BODY, WING, TAIL, STRUT))
    top, below, side = n[..., 2] > .4, n[..., 2] < -.4, np.abs(n[..., 0]) > .45
    painted = body | wing | tail | strut
    paint[painted], coat[painted] = 1, 1
    grime = smooth(.5, .85, dust)[..., None] * .35
    albedo[painted] = (color("#1A1512") * (1 - grime) + color("#8C8272") * grime)[painted]

    # Decoración impresa: línea lateral que sube hacia la cola, bandas y matrícula inventada.
    print_edge = (noise(p, 40, 3) - .5) * .002
    line = -.13 + .16 * smooth(-.35, -1.5, y)
    band = np.maximum(smooth(.004, -.004, np.abs(z - line) - .038 + print_edge),
                      smooth(.004, -.004, np.abs(z - line + .062) - .010 + print_edge))
    stripe[:] = np.where(body & ~top & (y < 1.30), band, 0)
    stripe[:] = np.where(wing, smooth(.004, -.004, np.abs(ax - 1.80) - .055 + print_edge), stripe)
    stripe[:] = np.where(tail & (ax < .1) & (z < .79),
                         smooth(.004, -.004, np.abs(z - .60) - .045 + print_edge), stripe)
    along = np.where(x < 0, -y, y)
    letters = stamp(along, z, code, np.where(x < 0, 1.20, -1.20), .098, .058)
    stripe[:] = np.maximum(stripe, np.where(body & side & (y < -.6), letters, 0))
    letters = stamp(x, y, code, -1.20, .11, .19)
    stripe[:] = np.maximum(stripe, np.where(wing & top, letters, 0))
    letters = stamp(-x, y, code, -.74, .11, .14)
    stripe[:] = np.maximum(stripe, np.where(wing & below, letters, 0))

    # Uniones del fuselaje.
    groove(y - .86, body, .012, .012)
    groove(y - 1.24, body, .010, .010)
    groove(y + .98, body, .011, .012)
    groove(rounded(y, z, .16, -.02, .26, .30, .05), body & side & (z < .30))
    groove(rounded(ax, y, .13, 1.05, .10, .13, .03), body & top & (y > .8), .009, .009)
    groove(rounded(y, z, -.80, -.02, .09, .06, .015), body & side & (x < 0), .008, .009)
    # Línea de molde de las dos mitades: rebaba apenas lijada.
    height += np.where(body & (ax < .02) & (below | (y < -.9)), smooth(.006, .002, ax) * .005, 0)
    for frame in (.82, .90, -.94, -1.02):
        rivets(z, y, frame, .06, body & side)
    rivets(y, z, -.30, .06, body & side & (y > -.9) & (y < .8))
    vents = np.where(np.abs(z + .02) < .055, np.abs(np.mod(y, .045) - .0225) - .009, 1)
    louver = body & side & (y > .93) & (y < 1.12) & (vents < 0)
    fill(louver, "#121214", .8)
    height -= louver * .014

    # Ala: alerones, flaps, larguero y unión con el fuselaje.
    lead, trail = wing_edge(ax)
    surface = wing & (np.abs(n[..., 2]) > .5)
    hinge = y - trail - .17
    groove(hinge, surface & (ax > .40) & (ax < 1.90), .012, .014)
    for cut in (.40, 1.16, 1.90):
        groove(ax - cut, surface & (hinge < 0), .010, .012)
    groove(ax - .37, surface, .012, .012)
    for spar in (.13, .45):
        rivets(x, y, lead - spar, .065, surface & (ax > .42) & (ax < 1.90) & (hinge > .02))
    for rib in (.78, 1.16, 1.55):
        rivets(y, ax, rib, .065, surface & (hinge > .02))
    ridges = surface & (hinge < -.03) & (ax > .42) & (ax < 1.88)
    height += np.where(ridges, np.sin(ax * 105) * .0016, 0)
    cap = np.hypot(ax - .62, y - .22)
    groove(cap - .034, wing & top, .008, .010)
    polished(wing & (y > lead - .055 + print_edge) & (ax > .37))

    # Cola: timones.
    rudder = -1.655 + .02 * (z - .4)
    groove(y - rudder, tail & (ax < .1) & (z > .16) & (z < .77), .010, .012)
    flat = tail & (np.abs(n[..., 2]) > .5)
    elevator = y + 1.72
    groove(elevator, flat & (ax > .06), .010, .012)
    height += np.where(flat & (elevator < -.02) & (ax > .08), np.sin(ax * 105) * .0014, 0)
    fin_lead = np.interp(z, (.06, .16, .45, .72, .80), (-.98, -1.10, -1.27, -1.42, -1.47))
    polished(tail & (ax < .1) & (z > .17) & (z < .77) & (y > fin_lead - .03))
    polished(flat & (y > -1.44 - .075 * ax - .03) & (ax > .06))

    # Panza de aluminio pulido.
    polished(body & (z < -.262 + print_edge) & (y > -.98) & (y < .86) & (n[..., 2] < .1))
    belly = body & below
    height += np.where(belly, stamp(-x, y, maker, 0, -.26, .055) * .008, 0)
    groove(rounded(x, y, 0, .30, .13, .14, .02), belly, .009, .010)
    gate = np.hypot(x - .10, y + .45)
    height += np.where(belly, smooth(.03, .025, gate) * .006 - smooth(.016, .01, gate) * .008, 0)

    # Burlete impreso alrededor de los vidrios.
    seals = ((side, y, z, DOOR_WINDOW), (side, y, z, REAR_WINDOW),
             ((n[..., 1] > .3) & (y > .4), x, z, WINDSHIELD),
             ((n[..., 1] < -.2) & (y < -.4), x, z, REAR_GLASS))
    for mask, u, v, outline in seals:
        d = outline_distance(u, v, outline) + print_edge * .7
        fill(body & mask & (d < .020), "#1C1C1E", .6)
        height += np.where(body & mask, smooth(.024, .017, d) * .005, 0)

    fill(part == INTERIOR, "#4A443D", .7)
    fill(part == WELL, "#101112", .85)
    trim = part == TRIM
    fill(trim, "#232427", .5)
    fill(part == CHROME, "#C9CCD1", .14, 1.0)
    fill(part == STEEL, "#B9BCC1", .28, 1.0)
    fill(part == AMBER, "#8E0B10", .09, 0, 1.0)
    # Rojo a la izquierda y verde a la derecha en cualquier color de fuselaje.
    tip = part == TIP
    fill(tip & (x < 0), "#AD0D13", .30, 0, 1.0)
    fill(tip & (x > 0), "#25945C", .30, 0, 1.0)
    groove(ax - SPAN - .006, tip, .010, .010)

    # Hélice: cono pulido y palas negras con punta amarilla, macizas.
    polished(part == SPINNER)
    groove(y, part == SPINNER, .008, .008)
    blade = part == BLADE
    radius = np.hypot(x, z)
    fill(blade, "#232427", .38, 0, .3)
    fill(blade & (radius > .54 + print_edge), "#F7C019", .35, 0, .3)

    # Vidrio: el color base es el tinte; la rugosidad lleva las huellas y el polvo.
    glass = part == GLASS
    fill(glass, "#1A2024", .05)
    prints = np.maximum.reduce([
        np.where((y > .4), fingerprint(x * 1.3, z * 1.8, .13, .62, .5, 21, p), 0),
        np.where((x < 0) & (y < .4), fingerprint(y * 1.3, z * 1.3, .20, .26, .2, 27, p), 0),
        np.where((x > 0) & (y < .4), fingerprint(y * 1.3, z * 1.3, -.40, .27, -.3, 29, p), 0)])
    rough += np.where(glass, prints * .16 + smooth(.62, .8, dust) * .05, 0)

    # Uso muy leve: roces en los cantos y pelos de lustrado en la laca.
    coated = painted & (paint > .5)
    broad, fine = noise(p, 5, 1), noise(p, 46, 2) * .6 + noise(p, 110, 5) * .4
    bare = coated & (m["edge"] * .62 + fine * .40 + (broad - .5) * .55
                    > np.where(wing | tail, 1.10, .98)) & (m["ao"] > .92)
    scratch = np.zeros(x.shape, np.float32)
    rng = np.random.default_rng(9)
    for _ in range(34):
        center = np.array([rng.uniform(-1.9, 1.9), rng.uniform(-.3, .5), rng.uniform(.45, .58)])
        if rng.random() < .35:
            center = np.array([rng.uniform(-.3, .3), rng.uniform(-1.4, 1.2), rng.uniform(-.2, .3)])
        direction = rng.normal(size=3) * (1.2, 1.2, .2)
        direction /= np.linalg.norm(direction)
        q = p - center
        s = q @ direction
        away = np.linalg.norm(q - s[..., None] * direction, axis=-1)
        scratch = np.maximum(scratch, smooth(.003, .001, away)
                             * (np.abs(s) < rng.uniform(.03, .11)) * .5)
    scratch = np.where(coated, scratch, 0)
    albedo[bare] = color("#A3A6AB")
    metal[bare], rough[bare], coat[bare], paint[bare], stripe[bare] = 1, .42, 0, 0, 0
    height -= bare * .003
    coat *= 1 - scratch
    # Piel de naranja: ondulación fina de la laca, solo visible en el reflejo.
    height += np.where(coated, (noise(p, 22, 14) - .5) * .0008 + (noise(p, 60, 15) - .5) * .0003, 0)
    # La calca es más mate que la pintura y tiene un espesor mínimo.
    decal = stripe * (paint > 0)
    rough += decal * .10
    coat *= 1 - decal * .35
    height += decal * .0008
    vary = (noise(p, 9, 8) - .5) * .10 + (noise(p, 70, 9) - .5) * .04
    rough += scratch * .2 + np.where(glass, 0, vary * (metal < .5))

    dirt = np.clip(cavity * .75 + smooth(.5, .15, m["ao"]) * .25, 0, 1)
    dirt[glass] = 0
    ao = np.where(glass, 1, m["ao"] * (1 - cavity * .5))
    albedo *= (1 - dirt * .55)[..., None]
    rough = np.clip(rough + dirt * .25, .04, 1)
    coat *= 1 - dirt
    paint *= 1 - cavity * .6
    return albedo, ao, rough, metal, paint, stripe * (paint > 0), coat, height, bare


configure("plane")
code, maker = lettering("TB-064"), lettering("TOYBOLT")
run(lambda: (build_body(), build_propeller(), build_glass()), paint_maps, [(HUB, 0)])
