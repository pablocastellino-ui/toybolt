"""Construye el avión "biplane": malla, UV y texturas del acabado de metal a escala (RF-79, DT-08).

Uso: blender --background --factory-startup --python art/vehicles/build_biplane.py -- [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Biplano acrobático inventado, sin tren: parte de las proporciones de un biplano de escuela de los
años treinta y cambia capó cerrado, un montante en I por lado, ala inferior corta y atrasada,
puntas redondeadas, cabina única con carenado, deriva alta con timón partido y dos palas.
Medidas en unidades del juego: 40 equivalen a 1 m (docs/flujo-aviones.md).
"""
import math
import os
import sys

import bmesh
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toy_kit import *  # noqa: E402,F403
from toy_kit import configure  # noqa: E402
from plane_kit import *  # noqa: E402,F403
from plane_kit import run  # noqa: E402

HUB = (0, 1.43, 0)
# y, medio ancho, z inferior, z superior, exponente.
TABLE = np.array([
    (-1.65, .040, .00, .12, 2.0), (-1.35, .10, -.09, .19, 2.0), (-.95, .21, -.23, .27, 2.3),
    (-.50, .31, -.34, .34, 2.5), (.00, .37, -.42, .38, 2.5), (.45, .40, -.45, .41, 2.4),
    (.75, .43, -.45, .43, 2.2), (.95, .46, -.46, .46, 2.0), (1.15, .46, -.46, .46, 2.0),
    (1.29, .43, -.43, .43, 2.0)])
section = superellipse(TABLE, taper=.12, count=20)
NOSE = 1.29
# Alas: x, borde de ataque, borde de fuga, z.
UPPER_Z = .66
UPPER = [(x, lead, trail, UPPER_Z) for x, lead, trail in (
    (0, .50, -.25), (.55, .50, -.25), (1.10, .50, -.24), (1.55, .50, -.23), (1.90, .475, -.205),
    (2.03, .445, -.175), (2.12, .40, -.13), (2.19, .33, -.06), (2.225, .265, -.005),
    (2.24, .19, .06))]
UPPER_TIP = 1.90
LOWER = [(x, lead, trail, -.25 + .045 * x) for x, lead, trail in (
    (0, .17, -.43), (.60, .17, -.43), (1.22, .17, -.42), (1.38, .14, -.39), (1.47, .095, -.345),
    (1.53, .035, -.29), (1.57, -.07, -.20))]
LOWER_TIP = 1.22
STAB = [(x, lead, trail, .09) for x, lead, trail in (
    (0, -1.17, -1.70), (.34, -1.21, -1.72), (.58, -1.29, -1.73), (.73, -1.39, -1.70),
    (.81, -1.49, -1.65), (.84, -1.55, -1.61))]
# Deriva: z, borde de ataque, borde de fuga.
FIN = [(.08, -.98, -1.74), (.34, -1.21, -1.79), (.60, -1.31, -1.80), (.79, -1.38, -1.77),
       (.92, -1.47, -1.71), (.98, -1.56, -1.66)]
SPLIT = .52
STRUT_X = 1.22
# Cabina: centro del arco del parabrisas, medios ejes y alto.
COCKPIT, SHIELD = -.52, (.235, .26, .205)
SLOTS = 11


def top_at(x, y):
    """Altura del lomo del fuselaje en (x, y)."""
    half = section(y)[len(section(y)) // 2:]
    return float(np.interp(abs(x), [p[0] for p in half[::-1]], [p[1] for p in half[::-1]]))


def shield(t, v, grow=0.0):
    """Punto del parabrisas: t recorre el arco (0 al frente) y v sube desde el fuselaje."""
    rx, ry, height = SHIELD
    x, y = (rx + grow) * math.sin(t), COCKPIT + (ry + grow) * math.cos(t)
    base = top_at(x, y) - .025
    rise = height * max(0.0, math.cos(t * .72)) ** .6 + .035
    return Vector((x * (1 - .16 * v), y - .075 * v * max(0.0, math.cos(t)), base + rise * v))


def fairing(y, inset=0.0):
    """Carenado detrás de la cabeza del piloto."""
    w = float(np.interp(y, (-1.45, -1.15, -.86, -.74), (.012, .085, .155, .14))) - inset
    top = float(np.interp(y, (-1.45, -1.15, -.86, -.74), (.21, .38, .56, .55))) - inset
    base = top_at(0, y) - .14 + inset
    w = max(w, .006)
    return [(0.0 if i in (0, 12) else w * max(0, math.cos(a)) ** .8,
             (base + top) / 2 + max(top - base, .012) / 2 * math.sin(a))
            for i, a in enumerate(-math.pi / 2 + math.pi * i / 12 for i in range(13))]


def build_fuselage():
    shell = Shell(fuselage(section, -1.65, NOSE, spacing=.075, round_front=.065))
    # Cabina abierta y hueca.
    shell.cut(box("Cut", (0, -.50, .34), (.36, .40, .46), INTERIOR, .11, 0, 3))
    shell.socket(section(0)[0][1])
    return shell.finish()


def build_glass():
    """Parabrisas envolvente: una lámina con espesor, visible desde adelante y desde la cabina."""
    bm = bmesh.new()
    ts = [math.radians(a) for a in np.linspace(-104, 104, 23)]
    layers = []
    for grow in (0.0, -.018):
        layers.append([[bm.verts.new(shield(t, v, grow)) for t in ts] for v in (0, .34, .67, 1)])
    for grid in layers:
        for a, b in zip(grid, grid[1:]):
            for i in range(len(ts) - 1):
                bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    outer, inner = layers
    for row in (0, 3):
        for i in range(len(ts) - 1):
            bm.faces.new((outer[row][i], outer[row][i + 1], inner[row][i + 1], inner[row][i]))
    for column in (0, -1):
        for row in range(3):
            bm.faces.new((outer[row][column], outer[row + 1][column], inner[row + 1][column],
                          inner[row][column]))
    return new_object("Glass", bm, GLASS)


def build_wings():
    objects = wing(UPPER, WING, .13, .028, UPPER_TIP) + wing(LOWER, WING, .12, .028, LOWER_TIP)
    for side in (-1, 1):
        # Montante en I: dos patines y un alma ancha, inclinada como las alas.
        low, high = -.25 + .045 * STRUT_X + .045, UPPER_Z - .045
        outline = [(.44, high + .02), (.44, high - .045), (.27, high - .085), (.03, low + .085),
                   (.14, low + .035), (.14, low - .025), (-.36, low - .025), (-.36, low + .035),
                   (-.21, low + .085), (.01, high - .085), (-.14, high - .045), (-.14, high + .02)]
        a, b = sorted((side * (STRUT_X - .04), side * (STRUT_X + .04)))
        objects.append(prism("Strut", outline, "X", a, b, STRUT, .025))
        # Soportes del ala superior sobre el fuselaje.
        for base, top in (((.25, .34), (.36, .31)), ((.30, -.04), (.38, -.08))):
            start = Vector((side * base[0], base[1], top_at(base[0], base[1]) - .05))
            end = Vector((side * top[0], top[1], UPPER_Z - .03))
            objects.append(sweep("Cabane", [start, end], .032, STRUT, 10))
    return objects


def build_tail():
    sections = [((0, lead, z), (1, 0, 0), foil(lead - trail, .11, .026)) for z, lead, trail in FIN]
    fin = lifting("Fin", sections, TAIL)
    # Timón partido: una muesca en el borde de fuga.
    subtract(fin, box("Cut", (0, -1.80, SPLIT), (.2, .30, .045), TAIL, .012, 0, 1))
    return [fin] + wing(STAB, TAIL, .10, .026)


def build_details():
    objects = []
    front = NOSE + .065
    # Anillo pulido del capó y cubo delantero.
    ring = [(.355 * math.cos(a), front - .012, .355 * math.sin(a))
            for a in np.linspace(0, math.tau, 33)[:-1]]
    objects.append(sweep("Ring", ring, .036, CHROME, 10, closed=True))
    objects.append(revolve("Boss", [(.17, -.02), (.16, .05), (.09, .07), (0, .07)], STEEL,
                           (0, front, 0), 24))
    # Cabina: asiento, tablero, apoyacabeza, bordes acolchados y marco del parabrisas.
    objects.append(box("Seat", (0, -.55, .14), (.28, .24, .06), TRIM, .02, 0, 1))
    objects.append(box("Back", (0, -.66, .28), (.26, .07, .28), TRIM, .03, .12, 1))
    objects.append(box("Panel", (0, -.33, .26), (.30, .07, .14), INTERIOR, .02, 0, 1))
    objects.append(sweep("Stick", [(0, -.42, .12), (0, -.45, .32)], [.018, .03], TRIM, 8))
    rim = [(x, y, top_at(x, y) + .004) for x, y in (
        (.182 * math.copysign(abs(math.cos(a)) ** .6, math.cos(a)),
         -.50 + .202 * math.copysign(abs(math.sin(a)) ** .6, math.sin(a)))
        for a in np.linspace(0, math.tau, 29)[:-1])]
    objects.append(sweep("Coaming", rim, .028, RUBBER, 10, closed=True))
    edge = [shield(math.radians(a), 1, -.008) for a in np.linspace(-104, 104, 21)]
    objects.append(sweep("Frame", edge, .012, CHROME, 8))
    for side in (-1, 1):
        post = [shield(math.radians(104 * side), v, -.008) for v in (0, .5, 1)]
        objects.append(sweep("Post", post, .012, CHROME, 8))
        # Caños de escape bajo el capó.
        path = [(side * .27, 1.02, -.36), (side * .34, .86, -.385), (side * .34, .48, -.39)]
        objects.append(sweep("Exhaust", path, .055, STEEL, 12))
        objects.append(sweep("Bore", [(side * .34, .50, -.39), (side * .34, .474, -.39)], .037,
                             WELL, 12))
    for y in (.60, -.70):
        objects.append(rivet((0, y, section(y)[0][1] + .004)))
    return objects


def build_body():
    cowl = fuselage(fairing, -1.45, -.74, spacing=.07, part=POD, name="Fairing", round_back=.008)
    return join([build_fuselage(), cowl] + build_wings() + build_tail() + build_details(), "Body")


def build_propeller():
    """Dos palas anchas de madera y cubo pulido."""
    spinner = [(0, .15), (.04, .14), (.085, .10), (.115, .04), (.125, -.02), (.125, -.075),
               (0, -.075)]
    return propeller(spinner, 2, ((.09, .09, 44, .060), (.20, .15, 36, .048),
                                  (.38, .215, 26, .036), (.54, .205, 20, .028),
                                  (.63, .16, 17, .024), (.675, .08, 16, .020)),
                     math.radians(62), 14)


def paint_maps(m):
    s = Paint(m)
    x, y, z, ax, n = s.x, s.y, s.z, s.ax, s.n
    body, wings, tail = s.of(BODY), s.of(WING), s.of(TAIL)
    strut, pod = s.of(STRUT), s.of(POD)
    s.base(body | wings | tail | strut | pod)
    upper = wings & (z > .4)
    lower = wings & (z < .2)

    # Galón del ala superior, banda del capó, flechas laterales y franjas de la cola.
    chevron = y - (.37 - .20 * ax)
    s.decal(upper & s.top, s.band(chevron, .075))
    s.decal(upper & s.top, s.band(chevron + .12, .018))
    s.decal(lower, s.band(ax - .98, .08))
    s.decal(body & (y < 1.27), s.band(y - 1.0, .055))
    line = -.02 + .08 * smooth(-.2, -1.6, y)
    half = .06 * smooth(-1.6, -.1, y) + .016
    s.decal(body & ~s.top & (y < .95), s.band(z - line, half))
    s.decal(body & s.top & (y > -.24) & (y < .95), s.band(ax - .075, .032))
    s.decal(pod & s.top, s.band(x, .040))
    fin = tail & (ax < .1) & (z > .14)
    s.decal(fin, s.band(z - .73, .065))
    s.decal(fin, s.band(z - .62, .018))
    flat = tail & ~(ax < .1)
    s.decal(flat, s.band(ax - .60, .06))
    s.decal(strut, s.band(z - .20, .06))
    flank = np.where(x < 0, -y, y)
    word = stamp(flank, z, code, np.where(x < 0, .52, -.52), .17, .11)
    s.decal(body & s.side & (y < -.2) & (y > -.95), word)
    s.decal(upper & s.top & (x < 0), stamp(x, y, code, -.82, -.105, .11))
    s.decal(upper & s.top & (x > 0), stamp(x, y, maker, .82, -.105, .10))
    s.decal(upper & s.below, stamp(-x, y, code, 1.0, .10, .17))

    # Capó: ranuras radiales, unión y remaches.
    front = body & (y > NOSE + .02) & (n[..., 1] > .5)
    radius = np.hypot(x, z)
    around = np.mod(np.arctan2(z, x), math.tau / SLOTS) - math.pi / SLOTS
    slot = front & (radius > .19) & (radius < .30) & (np.abs(around) * radius < .032)
    s.fill(slot, "#121214", .8)
    s.height -= slot * .012
    s.groove(radius - .315, front, .008, .008)
    s.groove(y - .86, body, .012, .012)
    s.groove(y - 1.14, body, .010, .010)
    s.rivets(np.arctan2(z, x) * .46, y, .905, .07, body)
    for seam in (-.22, -1.05):
        s.groove(y - seam, body, .011, .012)
    s.groove(rounded(y, z, .42, -.06, .20, .15, .05), body & s.side, .010, .010)
    s.height += np.where(body & (ax < .02) & s.below, smooth(.006, .002, ax) * .005, 0)
    for frame in (-.27, -1.10):
        s.rivets(z, y, frame, .06, body)
    s.rivets(y, z, -.24, .06, body & s.side & (y > -.9) & (y < .8))

    # Alas: alerones, costillas y largueros.
    for stations, mask, depth, inner in ((UPPER, upper, .17, .55), (LOWER, lower, .15, .45)):
        lead, trail = edges_at(stations, ax)
        surface = mask & (np.abs(n[..., 2]) > .5)
        hinge = y - trail - depth
        outer = stations[-1][0] - .38
        s.groove(hinge, surface & (ax > inner) & (ax < outer), .012, .014)
        for cut in (inner, outer):
            s.groove(ax - cut, surface & (hinge < 0), .010, .012)
        for rib in np.arange(.50, outer + .2, .24):
            s.groove(ax - rib, surface & (hinge > .02) & (y < lead - .10), .016, .004)
        s.rivets(x, y, lead - .13, .065, surface & (ax > .42) & (ax < outer + .2))
        s.ridges(surface & (hinge < -.03) & (ax > inner + .03) & (ax < outer - .03), ax)
        s.polished(mask & (y > lead - .05 + s.edge) & (ax > .42) & (ax < stations[-1][0] - .34))
    s.groove(np.hypot(x, y - .14) - .09, upper & s.top, .009, .010)

    # Cola: timones partidos y elevadores.
    hinge = -1.56 + .03 * (z - .5)
    s.groove(y - hinge, fin & (np.abs(z - .5) < .4), .010, .012)
    s.groove(z - SPLIT, fin & (y < hinge), .012, .014)
    s.ridges(fin & (y < hinge - .03) & (np.abs(z - SPLIT) > .05), z)
    s.groove(y + 1.52, flat & (ax > .08), .010, .012)
    s.ridges(flat & (y < -1.55) & (ax > .1), ax)
    lead = np.interp(z, [f[0] for f in FIN], [f[1] for f in FIN])
    s.polished(fin & (y > lead - .045 + s.edge))

    # Panza de aluminio.
    s.polished(body & (z < -.35 + s.edge) & (y > -.7) & (y < .93) & (n[..., 2] < .1))
    s.belly_marks(body & s.below, maker, -.27)
    s.groove(rounded(x, y, 0, .34, .14, .15, .03), body & s.below, .009, .010)

    s.common(2.24, UPPER_TIP)
    # Las puntas del ala inferior, más cortas, terminan antes: su unión va en su propio corte.
    s.groove(ax - LOWER_TIP - .006, s.of(TIP) & (z < .2), .010, .010)
    s.fill(s.of(INTERIOR), "#57534A", .65)
    # Hélice de madera laminada, con las puntas enfundadas en metal.
    blade = s.of(BLADE)
    grain = noise(s.p * (38, 6, 5), 1, 41) * .7 + noise(s.p * (110, 9, 11), 1, 42) * .3
    s.fill(blade, "#7A4520", .32, 0, .5)
    s.albedo[:] = np.where((blade & (grain > .52))[..., None], color("#A86B33"), s.albedo)
    s.albedo[:] = np.where((blade & (grain < .36))[..., None], color("#4E2A12"), s.albedo)
    s.polished(blade & (np.hypot(x, z) > .59 + s.edge))
    s.groove(y + .02, s.of(SPINNER), .008, .008)
    return s.finish([((-1.9, -.2, .6), (1.9, .45, .75)), ((-1.9, -.2, .6), (1.9, .45, .75)),
                     ((-.4, -1.2, -.3), (.4, 1.1, .4))])


configure("biplane")
code, maker = lettering("TB-041"), lettering("TOYBOLT")
run(lambda: (build_body(), build_propeller(), build_glass()), paint_maps, [(HUB, 0)])
