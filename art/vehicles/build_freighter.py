"""Construye la nave "freighter": malla, UV y texturas del acabado de metal a escala.

Uso: blender --background --factory-startup --python art/vehicles/build_freighter.py -- [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Carguero de juguete inventado: cabina chata adelante, dos contenedores sobre un chasis y un bloque
de motores con cuatro toberas. Medidas en unidades del juego.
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

# Cabina: y, medio ancho, z inferior, z superior, exponente.
TABLE = np.array([
    (.62, .66, -.40, .46, 5.0), (1.05, .66, -.40, .46, 4.5), (1.30, .63, -.40, .40, 4.0),
    (1.58, .56, -.37, .16, 3.5), (1.74, .48, -.31, .04, 3.0)])
section = superellipse(TABLE, taper=.10, count=18)
# Contenedores: centro en y, largo.
CRATES = ((.14, .84), (-.78, .84))
CRATE_WIDTH, CRATE_LOW, CRATE_HIGH = 1.56, -.20, .66
ENGINE_Y = -1.47


def windscreen(u, v):
    """Parabrisas apoyado sobre el morro: u de lado a lado, v hacia adelante."""
    y = 1.17 + .34 * v
    w, low, high, e = table_profile(TABLE, y)
    x = (u * 2 - 1) * w * .72
    middle, half = (low + high) / 2, (high - low) / 2
    top = middle + half * max(0.0, 1 - (abs(x) / w) ** e) ** (1 / e)
    return (x, y, top + .022)


def build():
    cab = Shell(fuselage(section, .62, 1.74, spacing=.09, round_back=.05, round_front=.07))
    objects = [cab.finish()]
    glows = []
    # Fondo oscuro del parabrisas y marco.
    backing = patch("Dark", lambda u, v: (lambda p: (p[0], p[1], p[2] - .012))(windscreen(u, v)),
                    8, 5)
    backing.data.attributes["part"].data.foreach_set(
        "value", [WELL] * len(backing.data.polygons))
    objects.append(backing)
    rim = [windscreen(u, 0) for u in np.linspace(0, 1, 8)] \
        + [windscreen(1, v) for v in np.linspace(0, 1, 5)][1:] \
        + [windscreen(u, 1) for u in np.linspace(1, 0, 8)][1:] \
        + [windscreen(0, v) for v in np.linspace(1, 0, 5)][1:-1]
    objects.append(sweep("Frame", rim, .03, FRAME, 8, closed=True))
    objects.append(sweep("Post", [windscreen(.5, v) for v in np.linspace(0, 1, 5)], .022, FRAME, 8))
    glass = patch("Glass", windscreen, 8, 5)
    # Chasis, contenedores y amarres.
    objects.append(box("Keel", (0, -.34, -.27), (1.20, 2.05, .24), TRIM, .06))
    for y, length in CRATES:
        middle = (CRATE_LOW + CRATE_HIGH) / 2
        objects.append(box("Crate", (0, y, middle), (CRATE_WIDTH, length, CRATE_HIGH - CRATE_LOW),
                           POD, .07, 0, 2))
        for side in (-1, 1):
            for k in (-1, 1):
                objects.append(box("Rib", (side * (CRATE_WIDTH / 2 + .012), y + k * length * .40,
                                           middle), (.05, .07, .70), STEEL, .018, 0, 1))
            objects.append(box("Strap", (side * .46, y, CRATE_HIGH + .012), (.09, length + .03, .035),
                               TRIM, .012, 0, 1))
    # Bloque de motores y sus cuatro toberas.
    objects.append(box("Engines", (0, ENGINE_Y, .10), (1.86, .42, .88), BODY, .13, 0, 3))
    for x in (-.54, .54):
        for z in (.32, -.12):
            parts, flame = nozzle((x, -1.90, z), .20, .24, 18)
            objects += parts
            glows.append(flame)
    for side in (-1, 1):
        # Tanques laterales con las luces en la punta.
        objects.append(revolve("Tank", [(0, .50), (.10, .44), (.16, .28), (.16, -.62), (.10, -.76),
                                        (0, -.80)], SPINNER, (side * .90, -.30, -.24), 18))
        objects.append(nav_light((side * .99, -1.45, .10), side, .085, 1.8))
        objects.append(box("Fin", (side * .80, -1.52, .60), (.07, .34, .20), BODY, .025, .25, 1))
    for at, radius in (((0, .95, -.375), .28), ((0, -.20, -.39), .27), ((0, -1.45, -.335), .27)):
        parts, lens = pad(at, radius)
        objects += parts
        glows.append(lens)
    objects.append(box("Beacon", (0, .84, .50), (.34, .14, .07), CHROME, .025, 0, 1))
    objects.append(box("Antenna", (-.36, .72, .60), (.024, .024, .28), TRIM, .006, 0, 1))
    return join(objects, "Body"), glow(glows), glass


def paint_maps(m):
    s = ShipPaint(m)
    x, y, z, ax, n = s.x, s.y, s.z, s.ax, s.n
    body, crates = s.of(BODY), s.of(POD)
    s.base(body | crates | s.of(FRAME))

    s.decal(body & ~s.top & (y > .5), s.band(z + .10, .05))
    s.decal(body & s.top & (y > .6) & (y < 1.1), s.band(ax - .20, .045))
    s.decal(crates & s.top, s.band(ax - .15, .05))
    s.decal(crates & s.side, s.band(z - .50, .035))
    flank = np.where(x < 0, -y, y)
    s.decal(crates & s.side & (y > -.3), stamp(flank, z, code, np.where(x < 0, -.14, .14), .12, .105))
    s.decal(crates & s.side & (y < -.3), stamp(flank, z, maker, np.where(x < 0, .78, -.78), .12, .075))
    back = body & (n[..., 1] < -.6)
    s.decal(back, s.band(z - .10, .028))

    for y0, length in CRATES:
        inside = crates & (np.abs(y - y0) < length / 2)
        s.groove(z - .02, inside & s.side, .012, .012)
        s.groove(rounded(x, y, 0, y0, .34, length * .36, .06), inside & s.top, .011, .012)
        s.rivets(y, z, .58, .07, inside & s.side)
        s.rivets(y, z, -.11, .07, inside & s.side)
        s.rivets(y, ax, .66, .07, inside & s.top)
    s.groove(y - .95, body, .012, .012)
    s.groove(rounded(y, z, .92, .08, .18, .20, .06), body & (x < 0) & s.side, .011, .012)
    s.groove(y + 1.40, body & (y < -1.2), .012, .012)
    s.rivets(x, z, .47, .07, back)
    s.rivets(x, z, -.27, .07, back)
    s.polished(body & (z < -.30 + s.edge) & (y > .6) & (n[..., 2] < -.2))
    s.belly_marks(body & s.below, maker, 1.20)
    return s.ship([((-.8, -1.2, .4), (.8, 1.0, .7)), ((-.9, -1.2, -.2), (.9, 1.6, .5))])


configure("freighter")
code, maker = lettering("TB-408"), lettering("TOYBOLT")
run(build, paint_maps, [((0, 0, 0), 0)])
