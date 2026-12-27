"""Construye el avión "fighter": malla, UV y texturas del acabado de metal a escala (RF-79, DT-08).

Uso: blender --background --factory-startup --python art/vehicles/build_fighter.py -- [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Avión de carreras inventado, sin tren ni armas: parte de las proporciones de un monomotor de
hélice de los años cuarenta y cambia fuselaje de gota corto, ala trapezoidal de puntas cortadas,
cola en V, burbuja retrasada con dos arcos, tomas laterales, cuatro palas y escapes gruesos.
Medidas en unidades del juego: 40 equivalen a 1 m (docs/flujo-aviones.md).
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toy_kit import *  # noqa: E402,F403
from toy_kit import configure  # noqa: E402
from plane_kit import *  # noqa: E402,F403
from plane_kit import run  # noqa: E402

HUB = (0, 1.34, -.02)
# y, medio ancho, z inferior, z superior, exponente.
TABLE = np.array([
    (-1.58, .040, .03, .13, 2.0), (-1.35, .085, -.04, .18, 2.0), (-1.00, .19, -.18, .25, 2.2),
    (-.60, .30, -.32, .32, 2.3), (-.15, .39, -.43, .37, 2.4), (.30, .43, -.47, .40, 2.4),
    (.70, .41, -.45, .39, 2.3), (.98, .36, -.39, .34, 2.2), (1.24, .28, -.30, .26, 2.0)])
section = superellipse(TABLE, taper=.14, count=20)
# Ala: x, borde de ataque, borde de fuga, z. La punta se corta en diagonal.
WINGS = [(.205, .635, -.435, .31), (.7, .595, -.375, .325), (1.2, .55, -.30, .34),
         (1.65, .51, -.235, .355), (1.95, .485, -.19, .365), (2.06, .40, -.175, .37),
         (2.26, .20, -.145, .376)]
TIP_FROM = 1.95
# Cola en V: ángulo y estaciones (distancia, borde de ataque, borde de fuga).
TILT = math.radians(40)
VEE = [(.06, -.93, -1.66), (.45, -1.10, -1.68), (.80, -1.27, -1.70), (.93, -1.34, -1.71),
       (.98, -1.45, -1.70)]
# Burbuja: y, medio ancho, z de la base, z del techo.
BUBBLE = np.array([(-1.02, .03, .255, .29), (-.88, .15, .24, .47), (-.66, .235, .25, .64),
                   (-.42, .265, .27, .705), (-.20, .255, .29, .67), (.02, .20, .31, .54),
                   (.17, .08, .35, .43)])
ARCHES = (-.60, -.14)


def bubble(y, grow=0.0, count=16):
    """Sección de la burbuja, de un lado al otro."""
    w, base, top = (float(np.interp(y, BUBBLE[:, 0], BUBBLE[:, k])) for k in (1, 2, 3))
    points = []
    for i in range(count + 1):
        a = math.pi * i / count
        c, s = math.cos(a), math.sin(a)
        points.append(((w + grow) * math.copysign(abs(c) ** .8, c), y,
                       base + (top - base + grow) * s ** .85))
    return points


def build_fuselage():
    shell = Shell(fuselage(section, -1.58, 1.24, spacing=.065))
    # Habitáculo abierto bajo la burbuja.
    shell.cut(box("Cut", (0, -.42, .36), (.40, .86, .44), INTERIOR, .08))
    shell.socket(section(0)[0][1])
    return shell.finish()


def build_glass():
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in bubble(float(y))]
             for y in np.linspace(BUBBLE[0, 0], BUBBLE[-1, 0], 25)]
    for a, b in zip(rings, rings[1:]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    return new_object("Glass", bm, GLASS)


def build_wing():
    return wing(WINGS, WING, .12, .028, TIP_FROM, through=False)


def build_tail():
    objects = []
    for side in (-1, 1):
        sections = []
        for d, lead, trail in VEE:
            sections.append(((side * d * math.cos(TILT), lead, .08 + d * math.sin(TILT)),
                             (-side * math.sin(TILT), 0, math.cos(TILT)),
                             foil(lead - trail, .11, .024)))
        objects.append(lifting("Vee", sections, TAIL))
    return objects


def build_details():
    objects = []
    for side in (-1, 1):
        # Carenado de la unión del ala.
        path = [(side * x, y, .325) for x, y in ((.20, .66), (.25, .50), (.275, .15), (.27, -.20),
                                                 (.23, -.46))]
        objects.append(sweep("Fillet", path, [.018, .060, .075, .060, .016], POD, 14))
    # Marco de la burbuja: dos arcos y el zócalo.
    for y in ARCHES:
        objects.append(sweep("Arch", bubble(y, .004), .026, FRAME, 8))
    ys = np.linspace(BUBBLE[0, 0], BUBBLE[-1, 0], 22)
    rail = [bubble(float(y))[0] for y in ys] + [bubble(float(y))[-1] for y in ys[::-1]]
    objects.append(sweep("Sill", rail, .026, FRAME, 8, closed=True))
    objects.append(box("Seat", (0, -.50, .17), (.30, .30, .07), TRIM, .025, 0, 1))
    objects.append(box("Back", (0, -.66, .31), (.27, .09, .34), TRIM, .035, .18, 1))
    objects.append(box("Head", (0, -.69, .50), (.15, .10, .12), INTERIOR, .04, .1, 1))
    objects.append(box("Panel", (0, -.02, .28), (.36, .10, .15), INTERIOR, .025, -.3, 1))
    objects.append(sweep("Stick", [(0, -.24, .14), (0, -.28, .34)], [.018, .028], TRIM, 8))
    for side in (-1, 1):
        # Toma de aire a un lado del morro.
        center = (side * .335, 1.10, -.17)
        objects.append(revolve("Intake", [(0, -.72), (.05, -.62), (.105, -.40), (.14, -.12),
                                          (.145, -.02), (.13, .01), (.108, -.005)],
                               POD, center, 20, sx=.85))
        objects.append(revolve("Throat", [(.108, -.005), (.085, -.09), (0, -.10)], WELL,
                               center, 20, sx=.85))
        # Tres escapes gruesos.
        for k in range(3):
            y = .98 - k * .17
            w = float(np.interp(y, TABLE[:, 0], TABLE[:, 1]))
            start = Vector((side * (w - .07), y, .075))
            end = Vector((side * (w + .075), y - .13, .055))
            objects.append(sweep("Exhaust", [start, start.lerp(end, .6), end], .052, STEEL, 12))
            step = (end - start).normalized()
            objects.append(sweep("Bore", [end - step * .02, end + step * .004], .034, WELL, 12))
    # Antena gruesa y remaches de unión en la panza.
    objects.append(box("Antenna", (0, -1.02, .30), (.022, .07, .15), TRIM, .008, .3, 1))
    for y in (.62, -.55):
        objects.append(rivet((0, y, section(y)[0][1] + .004)))
    return objects


def build_body():
    return join([build_fuselage()] + build_wing() + build_tail() + build_details(), "Body")


def build_propeller():
    """Cuatro palas anchas y cono grande en punta."""
    spinner = [(0, .44), (.028, .425), (.085, .34), (.145, .23), (.20, .11), (.235, .01),
               (.24, -.075), (0, -.075)]
    return propeller(spinner, 4, ((.16, .10, 48, .048), (.26, .17, 38, .040),
                                  (.42, .20, 28, .032), (.56, .185, 21, .027),
                                  (.645, .14, 17, .024), (.675, .07, 16, .020)),
                     math.radians(45))


def paint_maps(m):
    s = Paint(m)
    x, y, z, ax, n = s.x, s.y, s.z, s.ax, s.n
    body, wings, tail, pod = s.of(BODY), s.of(WING), s.of(TAIL), s.of(POD)
    s.base(body | wings | tail | pod | s.of(FRAME))

    # Flecha lateral, franja de lomo y bandas del ala y la cola.
    line = -.085 + .12 * smooth(-.2, -1.5, y)
    half = .05 * smooth(-1.55, -.2, y) + .014
    s.decal(body & ~s.top & (y < 1.02), s.band(z - line, half))
    s.decal(body & ~s.top & (y < 1.02), s.band(z - line + half + .035, .011))
    s.decal(body & s.top & (y < -.95), s.band(x, .055))
    s.decal(body & s.top & (y > .28), s.band(ax - .075, .035))
    s.decal(wings, s.band(ax - 1.72, .085))
    s.decal(wings, s.band(ax - 1.56, .022))
    along = ax * math.cos(TILT) + (z - .08) * math.sin(TILT)
    s.decal(tail, s.band(along - .68, .075))
    flank = np.where(x < 0, -y, y)
    side_word = stamp(flank, z, code, np.where(x < 0, .62, -.62), .10, .12)
    s.decal(body & s.side & (y < -.3), side_word)
    s.decal(wings & s.top & (x < 0), stamp(x, y, code, -1.12, .10, .19))
    s.decal(wings & s.top & (x > 0), stamp(x, y, maker, 1.06, .10, .15))
    s.decal(wings & s.below, stamp(-x, y, code, 1.05, .10, .17))

    # Uniones.
    for seam in (.56, 1.12, -1.02):
        s.groove(y - seam, body, .012, .012)
    s.groove(rounded(y, z, .84, .085, .29, .09, .04), body & s.side, .010, .010)
    s.groove(rounded(x, y, 0, .70, .15, .16, .05), body & s.top, .009, .009)
    s.groove(rounded(y, z, -.92, -.02, .09, .06, .015), body & (x < 0), .008, .009)
    s.height += np.where(body & (ax < .02) & (s.below | (y < -1.1)), smooth(.006, .002, ax) * .005, 0)
    for frame in (.50, 1.18, -.96, -1.08):
        s.rivets(z, y, frame, .06, body)
    s.rivets(y, z, -.24, .06, body & s.side & (y > -.9) & (y < .8))

    # Alas: alerones, flaps, largueros.
    lead, trail = edges_at(WINGS, ax)
    surface = wings & (np.abs(n[..., 2]) > .5)
    hinge = y - trail - .19
    s.groove(hinge, surface & (ax > .45) & (ax < 1.90), .012, .014)
    for cut in (.45, 1.15, 1.90):
        s.groove(ax - cut, surface & (hinge < 0), .010, .012)
    for spar in (.14, .48):
        s.rivets(x, y, lead - spar, .065, surface & (ax > .46) & (ax < 1.92) & (hinge > .02))
    for rib in (.80, 1.42):
        s.rivets(y, ax, rib, .065, surface & (hinge > .02))
    s.ridges(surface & (hinge < -.03) & (ax > .47) & (ax < 1.88), ax)
    s.groove(np.hypot(ax - .80, y - .14) - .06, wings & s.top, .008, .010)
    s.polished(wings & (y > lead - .06 + s.edge) & (ax > .40))

    # Cola: timones.
    d = np.hypot(ax, z - .08)
    lead_v = np.interp(d, [v[0] for v in VEE], [v[1] for v in VEE])
    s.groove(y + 1.52, tail & (d > .14) & (d < .92), .010, .012)
    s.ridges(tail & (y < -1.55) & (d > .16) & (d < .9), d)
    s.polished(tail & (y > lead_v - .05 + s.edge) & (d > .16))

    # Panza de aluminio y labios de las tomas.
    s.polished(body & (z < -.34 + s.edge) & (y > -.8) & (y < 1.0) & (n[..., 2] < .1))
    s.polished(pod & (y > 1.06))
    s.belly_marks(body & s.below, maker, -.27)
    s.groove(rounded(x, y, 0, .34, .14, .15, .03), body & s.below, .009, .010)
    s.groove(y - 1.215, body, .012, .012)

    s.common(2.26, TIP_FROM)
    s.fill(s.of(INTERIOR), "#57534A", .65)
    blade = s.of(BLADE)
    s.fill(blade, "#232427", .36, 0, .3)
    s.fill(blade & (np.hypot(x, z) > .585 + s.edge), "#F7C019", .35, 0, .3)
    s.groove(y - .02, s.of(SPINNER), .008, .008)
    return s.finish([((-1.9, -.3, .3), (1.9, .5, .45)), ((-1.9, -.3, .3), (1.9, .5, .45)),
                     ((-.4, -1.2, -.3), (.4, 1.1, .4))])


configure("fighter")
code, maker = lettering("TB-027"), lettering("TOYBOLT")
run(lambda: (build_body(), build_propeller(), build_glass()), paint_maps, [(HUB, 0)])
