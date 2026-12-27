"""Construye la nave "saucer": malla, UV y texturas del acabado de metal a escala.

Uso: blender --background --factory-startup --python art/vehicles/build_saucer.py -- [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Platillo de juguete inventado: disco con cúpula de vidrio, aro inferior pulido, tres toberas en la
popa y una aleta baja a cada lado de ellas. Medidas en unidades del juego.
"""
import math
import os
import sys

import bmesh
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toy_kit import *  # noqa: E402,F403
from toy_kit import configure  # noqa: E402
from mathutils import Matrix  # noqa: E402
from plane_kit import *  # noqa: E402,F403
from plane_kit import run  # noqa: E402
from ship_kit import *  # noqa: E402,F403

SEGMENTS = 56
# (radio, z), de la panza al piso de la cabina.
HULL = [(0, -.29), (.42, -.29), (.76, -.235), (1.02, -.14), (1.17, -.075), (1.20, -.035),
        (1.20, .035), (1.165, .08), (1.02, .14), (.82, .215), (.64, .285), (.575, .315),
        (.53, .318), (.50, .29), (.47, .15), (0, .15)]
# (radio, z) de la cúpula de vidrio.
DOME = [(.535, .30), (.525, .42), (.48, .55), (.40, .66), (.28, .74), (.14, .785), (.02, .80)]
ARC = math.radians(27)


def around(angle, radius, z):
    """Punto a `angle` de la popa, positivo hacia la derecha."""
    return (radius * math.sin(angle), -radius * math.cos(angle), z)


def circle(radius, z, count=SEGMENTS):
    return [(radius * math.cos(a), radius * math.sin(a), z)
            for a in np.linspace(0, math.tau, count, endpoint=False)]


def build():
    hull = upright(revolve("Hull", [(r, z) for r, z in HULL], BODY, segments=SEGMENTS))
    objects = [hull]
    glows = []
    # Aro inferior pulido, con cuatro apoyos.
    objects.append(sweep("Ring", circle(.80, -.305, 48), .07, SPINNER, 12, closed=True))
    for k in range(4):
        a = math.tau * k / 4 + math.pi / 4
        objects.append(sweep("Strut", [(.62 * math.cos(a), .62 * math.sin(a), -.24),
                                       (.80 * math.cos(a), .80 * math.sin(a), -.30)],
                             .055, STEEL, 10))
    # Zócalo de la cúpula.
    objects.append(sweep("Sill", circle(.54, .315, 48), .04, FRAME, 8, closed=True))
    for side in (-1, 1):
        points = [(side * r, 0, z + .004) for r, z in DOME]
        objects.append(sweep("Arch", points, .02, FRAME, 8))
    for angle in (-ARC, 0, ARC):
        x, y, z = around(angle, 1.21, -.005)
        parts, flame = nozzle((x, y - .04, z), .125, .22, 18)
        objects += parts
        glows.append(flame)
    for angle in (-ARC * 1.62, ARC * 1.62):
        # El perfil corre hacia -Y: se arma en la popa y se gira hasta su lugar.
        sections = [((0, -reach, z), (1, 0, 0), foil(back - reach, .18, .035))
                    for z, reach, back in ((.06, .70, 1.19), (.20, .86, 1.20), (.40, 1.03, 1.19),
                                           (.46, 1.09, 1.17))]
        fin = lifting("Fin", sections, TAIL)
        fin.data.transform(Matrix.Rotation(angle, 4, "Z"))
        objects.append(fin)
    objects += [nav_light((side * 1.172, 0, .005), side, .068, 2.3) for side in (-1, 1)]
    # Ojos de buey al frente.
    for degrees in (135, 180, 225):
        x, y, z = around(math.radians(degrees), 1.19, .0)
        objects.append(box("Port", (x, y, z), (.12, .12, .09), CHROME, .035))
    parts, lens = pad((0, 0, -.30), .40, 32)
    objects += parts
    glows.append(lens)
    objects += pilot_bay(0, .19)
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in circle(r, z, 40)] for r, z in DOME]
    for a, b in zip(rings, rings[1:]):
        for i in range(len(a)):
            bm.faces.new((a[i], a[(i + 1) % len(a)], b[(i + 1) % len(a)], b[i]))
    bm.faces.new(rings[-1])
    glass = new_object("Glass", bm, GLASS)
    return join(objects, "Body"), glow(glows), glass


def paint_maps(m):
    s = ShipPaint(m)
    x, y, z, ax, n = s.x, s.y, s.z, s.ax, s.n
    body, fins = s.of(BODY), s.of(TAIL)
    radius = np.hypot(x, y)
    angle = np.arctan2(x, -y)
    upper = body & (z > -.04) & (radius > .5)
    s.base(upper | fins | s.of(FRAME))
    # Panza de metal pulido.
    s.polished(body & ~upper & (radius > .1) & (z < .0))

    s.decal(upper, s.band(radius - .95, .05))
    s.decal(upper, s.band(radius - 1.06, .014))
    # Franja doble hacia la popa.
    s.decal(upper & (y < -.5) & (radius < .9), s.band(ax - .10, .045))
    s.decal(upper & (y > .5) & (radius < .9), stamp(x, y, code, 0, .74, .14))

    s.groove(radius - 1.135, body & (z > 0), .012, .012)
    s.groove(radius - .76, upper, .012, .012)
    seam = np.abs(np.mod(angle + math.pi / 8, math.pi / 4) - math.pi / 8) * radius
    s.groove(seam, body & (radius > .76) & (radius < 1.13), .011, .012)
    s.rivets(angle * 1.14, radius, 1.165, .075, body & (z > 0))
    s.rivets(angle * .7, radius, .70, .075, upper)
    s.groove(z, body & (radius > 1.18), .012, .012)
    s.rivets(angle * .9, radius, .92, .08, body & s.below)
    s.belly_marks(body & s.below, maker, -.58)
    return s.ship([((-1.0, -1.0, .1), (1.0, 1.0, .3)), ((-.9, -.9, -.3), (.9, .9, .2))])


configure("saucer")
code, maker = lettering("TB-333"), lettering("TOYBOLT")
run(build, paint_maps, [((0, 0, 0), 0)])
