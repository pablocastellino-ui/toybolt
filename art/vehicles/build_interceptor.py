"""Construye la nave "interceptor": malla, UV y texturas del acabado de metal a escala.

Uso: blender --background --factory-startup --python art/vehicles/build_interceptor.py -- [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Nave inventada en flecha: fuselaje afilado, alas en delta recortadas, aletas verticales en las
puntas, cabina de burbuja y dos toberas en góndolas. Medidas en unidades del juego.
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
    (-1.30, .24, -.20, .22, 2.8), (-.95, .34, -.28, .29, 2.8), (-.30, .40, -.31, .33, 2.6),
    (.40, .34, -.27, .28, 2.3), (1.05, .23, -.20, .17, 2.1), (1.55, .11, -.13, .06, 2.0),
    (1.80, .04, -.09, .01, 2.0)])
section = superellipse(TABLE, taper=.12, count=18)
# Ala: x, borde de ataque, borde de fuga, z.
WINGS = [(.25, .65, -1.28, -.08), (.62, .12, -1.34, -.08), (1.08, -.55, -1.40, -.08)]
# Aleta de punta: z, borde de ataque, borde de fuga.
FINS = [(-.20, -.66, -1.42), (-.08, -.58, -1.44), (.22, -.86, -1.50), (.46, -1.10, -1.54),
        (.52, -1.24, -1.52)]
CANOPY = np.array([(-.42, .03, .29, .33), (-.28, .17, .28, .49), (-.02, .25, .27, .64),
                   (.28, .25, .24, .65), (.62, .19, .21, .52), (.95, .05, .17, .23)])
BAY = (-.30, .90)
NOZZLES = [(side * .43, -1.52, -.02) for side in (-1, 1)]
PADS = [((0, .62, -.245), .20), ((0, -.62, -.30), .27)]
canopy_at, _ = (None, None)


def build_body_and_parts():
    global canopy_at
    shell = Shell(fuselage(section, -1.30, 1.80, spacing=.09))
    shell.cut(box("Cut", (0, .14, .34), (.36, .86, .36), INTERIOR, .08))
    objects = [shell.finish()]
    glows = []
    objects += wing(WINGS, WING, .085, .04, through=False)
    for side in (-1, 1):
        sections = []
        for z, lead, trail in FINS:
            sections.append(((side * 1.08, lead, z), (1, 0, 0), foil(lead - trail, .09, .03)))
        objects.append(lifting("Fin", sections, TAIL))
        # Góndola de la tobera.
        objects.append(revolve("Nacelle", [(0, -.30), (.12, -.36), (.24, -.60), (.285, -.95),
                                           (.275, -1.30), (.22, -1.34)], POD,
                               (side * .43, 0, -.02), 24))
        parts, flame = nozzle((side * .43, -1.52, -.02), .235, .22)
        objects += parts
        glows.append(flame)
        objects.append(nav_light((side * 1.13, -.98, -.06), side, .062))
    for at, radius in PADS:
        parts, lens = pad(at, radius)
        objects += parts
        glows.append(lens)
    canopy_at, glass = canopy(CANOPY)
    objects += canopy_frame(CANOPY, canopy_at, (.02,))
    objects += pilot_bay(.14, .18)
    objects.append(box("Antenna", (0, -.80, .36), (.024, .10, .16), TRIM, .008, .35, 1))
    for y in (.95, -.20):
        objects.append(rivet((0, y, section(y)[0][1] + .004)))
    return join(objects, "Body"), glow(glows), glass


def paint_maps(m):
    s = ShipPaint(m)
    x, y, z, ax, n = s.x, s.y, s.z, s.ax, s.n
    body, wings, fins, pod = s.of(BODY), s.of(WING), s.of(TAIL), s.of(POD)
    s.base(body | wings | fins | pod | s.of(FRAME))

    # Galón sobre el lomo y las alas, y filete lateral.
    s.decal((body | wings) & s.top, s.band(y + .55 + ax * .95, .075))
    s.decal((body | wings) & s.top, s.band(y + .76 + ax * .95, .022))
    s.decal(body & ~s.top, s.band(z + .06 - .05 * y, .026))
    s.decal(body & s.top & (y > .98), s.band(ax - .05, .022))
    s.decal(wings & s.top & (x < 0), stamp(x, y, code, -.89, -.96, .085))
    s.decal(wings & s.top & (x > 0), stamp(x, y, maker, .89, -.96, .065))
    s.decal(fins & (ax > 1.08) & (x < 0), stamp(-y, z, mark, 1.14, .14, .19))
    s.decal(fins & (ax > 1.08) & (x > 0), stamp(y, z, mark, -1.14, .14, .19))

    for seam in (1.10, -.60, -1.08):
        s.groove(y - seam, body, .012, .012)
    for frame in (1.04, -.66, -1.02):
        s.rivets(z, y, frame, .06, body)
    surface = wings & (np.abs(n[..., 2]) > .5)
    s.groove(y + 1.15, surface & (ax > .7) & (ax < 1.0), .012, .014)
    for cut in (.70, 1.0):
        s.groove(ax - cut, surface & (y < -1.15), .010, .012)
    s.rivets(y, ax, .86, .065, surface & (y > -1.1))
    s.groove(y + .95, pod, .012, .012)
    s.rivets(x, y, -1.02, .06, pod)
    s.ridges(pod & (y < -1.08) & s.top, y)
    s.polished(wings & (y > np.interp(ax, [w[0] for w in WINGS], [w[1] for w in WINGS])
                        - .07 + s.edge) & (ax > .42))
    s.polished(body & (z < -.23 + s.edge) & (n[..., 2] < -.2))
    s.belly_marks(body & s.below, maker, .10)
    return s.ship([((-1.0, -1.3, -.1), (1.0, .2, .3)), ((-.4, -1.0, -.2), (.4, 1.4, .3))])


configure("interceptor")
code, maker, mark = lettering("TB-101"), lettering("TOYBOLT"), lettering("01")
run(build_body_and_parts, paint_maps, [((0, 0, 0), 0)])
