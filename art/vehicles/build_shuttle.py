"""Construye la nave "shuttle": malla, UV y texturas del acabado de metal a escala.

Uso: blender --background --factory-startup --python art/vehicles/build_shuttle.py -- [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Transbordador de juguete inventado: cuerpo corto y gordo, morro redondo, aletas chicas, una
deriva alta, una tobera central grande y dos chicas. Medidas en unidades del juego.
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
from ship_kit import *  # noqa: E402,F403

# y, medio ancho, z inferior, z superior, exponente.
TABLE = np.array([
    (-1.05, .48, -.33, .34, 3.0), (-.60, .57, -.39, .44, 3.0), (.10, .58, -.40, .45, 2.8),
    (.65, .52, -.37, .40, 2.5), (1.05, .40, -.30, .29, 2.2), (1.28, .26, -.22, .17, 2.0),
    (1.36, .17, -.17, .10, 2.0)])
section = superellipse(TABLE, taper=.12, count=20)
WINGS = [(.45, .02, -1.02, -.20), (.80, -.34, -1.08, -.18), (1.06, -.66, -1.12, -.16)]
# Deriva: z, borde de ataque, borde de fuga.
FIN = [(.34, -.20, -1.12), (.45, -.36, -1.16), (.80, -.66, -1.24), (.93, -.82, -1.28),
       (.97, -.98, -1.26)]
CANOPY = np.array([(.18, .05, .42, .47), (.32, .28, .40, .62), (.56, .34, .37, .69),
                   (.82, .30, .31, .62), (1.02, .20, .25, .46), (1.17, .05, .19, .24)])


def build():
    shell = Shell(fuselage(section, -1.05, 1.36, spacing=.085, round_front=.14, round_back=.09))
    shell.cut(box("Cut", (0, .62, .46), (.46, .72, .36), INTERIOR, .09))
    objects = [shell.finish()]
    glows = []
    objects += wing(WINGS, WING, .14, .05, through=False)
    sections = [((0, lead, z), (1, 0, 0), foil(lead - trail, .11, .04)) for z, lead, trail in FIN]
    objects.append(lifting("Fin", sections, TAIL))
    parts, flame = nozzle((0, -1.34, .0), .31, .30, 28)
    objects += parts
    glows.append(flame)
    for side in (-1, 1):
        parts, flame = nozzle((side * .39, -1.20, -.21), .13, .20, 16)
        objects += parts
        glows.append(flame)
        # Bulto de maniobra a cada lado de la deriva.
        objects.append(revolve("Pod", [(0, -.24), (.10, -.33), (.16, -.62), (.165, -1.0),
                                       (.13, -1.08), (0, -1.09)], POD, (side * .33, 0, .30), 20))
        objects.append(nav_light((side * 1.09, -.90, -.16), side, .066))
    for at, radius in (((0, .58, -.355), .23), ((0, -.55, -.375), .28)):
        parts, lens = pad(at, radius)
        objects += parts
        glows.append(lens)
    at, glass = canopy(CANOPY)
    objects += canopy_frame(CANOPY, at, (.50, .84))
    objects += pilot_bay(.60, .27)
    objects.append(box("Antenna", (0, -1.0, 1.01), (.022, .14, .05), TRIM, .008, 0, 1))
    for y in (1.0, -.15):
        objects.append(rivet((0, y, section(y)[0][1] + .004)))
    return join(objects, "Body"), glow(glows), glass


def paint_maps(m):
    s = ShipPaint(m)
    x, y, z, ax, n = s.x, s.y, s.z, s.ax, s.n
    body, wings, fin, pod = s.of(BODY), s.of(WING), s.of(TAIL), s.of(POD)
    s.base(body | wings | fin | pod | s.of(FRAME))

    s.decal(body & ~s.top, s.band(z + .08, .045))
    s.decal(body & ~s.top, s.band(z + .165, .012))
    s.decal(body & s.top & (y < .1), s.band(ax - .16, .035))
    s.decal(fin, s.band(z - .66 + .25 * (y + .9), .065))
    s.decal(wings, s.band(ax - .90, .05))
    flank = np.where(x < 0, -y, y)
    s.decal(body & s.side, stamp(flank, z, code, np.where(x < 0, .15, -.15), .09, .15))
    s.decal(wings & s.top & (x < 0), stamp(x, y, maker, -.82, -.86, .058))

    for seam in (1.02, -.38, -.92):
        s.groove(y - seam, body, .013, .012)
    for frame in (.96, -.44, -.86):
        s.rivets(z, y, frame, .065, body)
    s.groove(rounded(y, z, .50, -.12, .16, .14, .07), body & (x < 0) & s.side, .011, .012)
    s.groove(rounded(x, y, 0, -.20, .28, .24, .08), body & s.top, .011, .012)
    surface = wings & (np.abs(n[..., 2]) > .5)
    s.groove(y + .95, surface & (ax > .6), .012, .012)
    s.groove(y + 1.05, fin & (z > .45), .012, .012)
    s.ridges(fin & (y < -1.07), z)
    s.groove(y + .80, pod, .012, .012)
    # Morro de panza oscura, como un escudo térmico, y bordes de ataque pulidos.
    s.fill(body & (z + s.edge < -.22 - .06 * y) & (y > .85), "#2A2C30", .55)
    s.polished(wings & (y > np.interp(ax, [w[0] for w in WINGS], [w[1] for w in WINGS])
                        - .07 + s.edge) & (ax > .60))
    s.polished(body & (z < -.31 + s.edge) & (n[..., 2] < -.3) & (y <= .85))
    s.belly_marks(body & s.below, maker, .05)
    return s.ship([((-1.0, -1.1, -.2), (1.0, .0, .4)), ((-.5, -1.0, -.2), (.5, 1.2, .45))])


configure("shuttle")
code, maker = lettering("TB-214"), lettering("TOYBOLT")
run(build, paint_maps, [((0, 0, 0), 0)])
