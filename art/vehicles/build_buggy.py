"""Construye el auto "buggy" (RF-79, DT-08): playero corto y alto, con jaula y motor a la vista.

Uso: blender --background --factory-startup --python art/vehicles/build_buggy.py -- \
         [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py; las piezas comunes de
los autos, en car_kit.py. Diseño inventado: no reproduce ningún modelo real.
"""
import math
import os
import sys

import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toy_kit import *  # noqa: E402,F403
from toy_kit import configure, run  # noqa: E402
import diecast  # noqa: E402
import car_kit as kit  # noqa: E402

R, AXLE_Y, WHEEL_X = .44, 1.0, .73
AXLE_Z = kit.GROUND + R
BACK, FRONT = -1.10, 1.55          # Extremos de la tina; detrás va el motor.
FLOOR = -.86
# Media anchura y altura de la tina a lo largo.
WIDTH = [(-1.10, .46), (-.60, .50), (-.46, .68), (.40, .68), (.56, .44), (1.32, .41), (1.55, .34)]
TOP = [(-1.10, -.30), (-.98, -.22), (-.62, -.20), (-.50, -.40), (.36, -.40), (.50, -.15),
       (.62, -.15), (1.34, -.27), (1.55, -.40)]
SCREEN = ((.50, -.165), (.34, .13))   # Base y borde superior del parabrisas (y, z).


def section(y, inset=0.0):
    """Media sección facetada, de abajo hacia arriba."""
    w, top = kit.smoothed(WIDTH, y, .02), kit.smoothed(TOP, y, .02)
    low = FLOOR + .10 * float(smooth(1.15, 1.55, y))
    points = [(0, low + inset), (w - .10 - inset, low + inset), (w - inset, low + .14),
              (w - inset, top - .13), (w - .11 - inset, top - .01 - inset), (0, top - inset)]
    return fillet(points, [0, .035, .035, .035, .035, 0], [0, 2, 2, 2, 2, 0])


def build_shell():
    stations = [-.8, -.3, 0.0, .2, .85, 1.1]
    for y, _ in TOP[1:-1]:
        stations += [y - .02, y, y + .02]
    for y, _ in WIDTH[1:-1]:
        stations += [y - .02, y, y + .02]
    shell = kit.weighted(kit.body_loft("Shell", section, BACK, FRONT, stations, .055))
    skin = kit.copy_of(shell)
    # Habitáculo abierto, con piso y paredes con espesor.
    subtract(shell, box("Cab", (0, -.07, -.30), (1.16, .82, .86), INTERIOR, .09, 0, 2))
    for side in (-1, 1):  # Lados abiertos: entrada baja sin puertas.
        subtract(shell, prism("Door", [(.34, -.56), (.38, -.30), (-.50, -.30), (-.40, -.56)], "X",
                              *sorted((side * .45, side * .9)), BODY, .08))
        for end in (-1, 1):
            subtract(shell, tube("Well", (side * .95, end * AXLE_Y, AXLE_Z), R + .06, 1.08, WELL,
                                 axis="X", segments=26, width=.0001))
    for end in (-1, 1):
        subtract(shell, box("Cut", (0, end * AXLE_Y, -.79), (1.3, .20, .24), WELL, .0001))
    kit.check_bounds(shell, BACK, FRONT)
    return kit.finish_shell(shell, skin)


def fender(side, end):
    """Aleta plana separada, con el canto grueso."""
    y = end * AXLE_Y
    path = [(y - .56, -.45), (y - .36, -.19), (y + .34, -.19), (y + .55, -.39)]
    profile = [(.36, 0), (.90, 0), (.925, .02), (.925, .07), (.90, .092), (.36, .092)]
    return kit.strip("Fender", path, [(side * x, r) for x, r in profile], BODY)


def engine():
    """Motor trasero simplificado: cárter, culatas, ventilador y dos escapes hacia arriba."""
    objects = [box("Block", (0, -1.20, -.62), (.46, .30, .34), BASE, .05, 0, 1),
               box("Fan", (0, -1.19, -.39), (.34, .24, .18), TRIM, .07, 0, 2),
               box("Gearbox", (0, -1.04, -.70), (.30, .16, .22), BASE, .04, 0, 1),
               tube("Pulley", (0, -1.37, -.52), .085, .05, STEEL, segments=16),
               tube("Belt", (0, -1.37, -.40), .05, .04, STEEL, segments=12)]
    for side in (-1, 1):
        objects.append(box("Head", (side * .31, -1.21, -.62), (.20, .26, .20), STEEL, .03, 0, 1))
        for k in range(3):
            objects.append(box("Fin", (side * .31, -1.21, -.555 - .065 * k), (.235, .29, .018),
                               BASE, .004, 0, 1))
        path = [(side * .27, -1.30, -.66), (side * .27, -1.47, -.66), (side * .27, -1.47, -.04)]
        objects.append(kit.pipe("Exhaust", path, .055, CHROME, 10, .11, 4))
        objects.append(tube("Tip", (side * .27, -1.47, -.02), .072, .10, STEEL, axis="Y",
                            segments=12, width=.008))
    # Los tubos de escape terminan hacia arriba.
    for ob in objects:
        if ob.name.startswith("Tip"):
            center = sum((v.co for v in ob.data.vertices), Vector()) / len(ob.data.vertices)
            ob.data.transform(Matrix.Translation(center) @ Matrix.Rotation(math.pi / 2, 4, "X")
                              @ Matrix.Translation(-center))
    return objects


def cage():
    objects = []
    r = .056
    (y0, z0), (y1, z1) = SCREEN
    for side in (-1, 1):
        x0, x1 = side * .60, side * .53
        # Parante del parabrisas, larguero del techo y arco principal en un solo caño.
        objects.append(kit.pipe("Rail", [(x0, y0 + .03, -.26), (x1, y1 - .02, .33),
                                         (x1, -.58, .33), (side * .50, -.66, -.30)], r, TRIM))
        objects.append(kit.pipe("Brace", [(x1, -.56, .30), (side * .40, -1.02, -.24)], r, TRIM))
        objects.append(kit.pipe("Nerf", [(side * .62, -.50, -.74), (side * .76, -.36, -.74),
                                         (side * .76, .34, -.74), (side * .62, .48, -.74)],
                                .05, TRIM))
    for y, z in ((y1 - .02, .33), (-.58, .33)):
        objects.append(kit.pipe("Cross", [(-.53, y, z), (.53, y, z)], r, TRIM))
    objects.append(kit.pipe("Cross", [(-.55, -.62, -.02), (.55, -.62, -.02)], .05, TRIM))
    # Marco y parante central del parabrisas.
    objects.append(kit.pipe("Sill", [(-.585, y0, z0), (.585, y0, z0)], .026, TRIM, 6))
    objects.append(kit.pipe("Header", [(-.55, y1, z1), (.55, y1, z1)], .03, TRIM, 6))
    objects.append(kit.pipe("Post", [(0, y0, z0), (0, y1, z1)], .022, TRIM, 6))
    return objects


def build_body():
    shell = build_shell()
    objects = [shell]
    objects += cage() + engine()
    # Techo pintado sobre la jaula, con nervaduras en los cantos.
    objects.append(box("Roof", (0, -.21, .385), (1.20, .94, .07), BODY, .03, 0, 2))
    objects.append(box("LightBar", (0, .15, .432), (.82, .07, .04), TRIM, .012, 0, 1))
    for x in (-.30, -.10, .10, .30):
        objects.append(box("Pod", (x, .17, .448), (.14, .09, .095), TRIM, .03, 0, 1))
        objects += kit.lamp((x, .215, .449), .038, 12)
    for side in (-1, 1):
        for end in (-1, 1):
            objects.append(fender(side, end))
        objects += kit.seat(side * .29, -.02, -.66, .38)
        # Faros empotrados en el marco.
        objects += kit.lamp((side * .19, 1.575, -.53), .064, 14)
        objects.append(box("Blinker", (side * .33, 1.57, -.53), (.06, .05, .09), AMBER, .012, 0, 1))
        # Luces traseras apoyadas sobre la cara inclinada de la aleta.
        objects.append(box("TailPod", (side * .72, -1.537, -.262), (.23, .07, .13), TRIM, .025,
                           -.65, 1))
        objects.append(box("Tail", (side * .72, -1.563, -.242), (.18, .05, .08), TAILLIGHT, .018,
                           -.65, 1))
        objects.append(box("Mirror", (side * .76, .50, .03), (.11, .06, .09), TRIM, .025, 0, 2))
        objects.append(box("Stalk", (side * .66, .48, .0), (.13, .035, .035), TRIM, .008, 0, 1))
        # Riel del chasis que sostiene motor y paragolpes.
        objects.append(box("Frame", (side * .40, -1.24, -.83), (.09, .42, .09), TRIM, .02, 0, 1))
        objects.append(kit.pipe("Horn", [(side * .25, 1.45, -.72), (side * .25, 1.67, -.72)], .045,
                                TRIM))
    objects.append(box("LampFrame", (0, 1.545, -.53), (.76, .07, .19), TRIM, .03, 0, 2))
    objects.append(kit.pipe("BumperF", [(-.50, 1.55, -.72), (-.40, 1.71, -.72), (.40, 1.71, -.72),
                                        (.50, 1.55, -.72)], .062, BODY, 10))
    objects.append(kit.pipe("BumperR", [(-.40, -1.30, -.83), (-.50, -1.62, -.80),
                                        (.50, -1.62, -.80), (.40, -1.30, -.83)], .062, BODY, 10))
    objects.append(box("PlateR", (0, -1.685, -.80), (.39, .03, .125), PLATE, .008, 0, 1))
    objects.append(box("Dash", (0, .38, -.34), (1.14, .16, .18), INTERIOR, .04, 0, 1))
    objects += kit.steering(-.29, .24, -.24)
    objects.append(kit.pipe("Shifter", [(0, .08, -.72), (0, .02, -.42)], .022, STEEL, 6))
    objects.append(box("Knob", (0, .02, -.40), (.07, .07, .07), TRIM, .025, 0, 2))
    # Base de metal sin pintar, remaches y ejes de alambre.
    objects += kit.casting_base(-.87, [(0, .96, .86), (.78, .50, .74), (-.74, .50, .66),
                                       (1.29, .56, .30)], AXLE_Y, AXLE_Z, 1.34, (1.30, -.90))
    return join(objects, "Body")


def build_wheel():
    return kit.wheel(R, .155, .235, "holes", 6, lugs=16, segments=24)


def build_glass():
    """Parabrisas bajo y recto, en dos paños."""
    (y0, z0), (y1, z1) = SCREEN
    panes = []
    for side in (-1, 1):
        def pane(u, v, side=side):
            x = side * (.015 + (.555 - .035 * v - .015) * u)
            return x, y0 + (y1 - y0) * v, z0 + (z1 - z0) * v
        panes.append(kit.facing(patch("Pane", pane, 3, 2), (0, 1, .5)))
    return join(panes, "Glass")


def paint_maps(m):
    c = kit.Paint(m)
    x, y, z, ax, body = c.x, c.y, c.z, c.ax, c.body
    c.underlay()
    c.stripes(~c.side & ~c.under & (z > -.55), -.27)
    # Capó, tapa delantera, uniones del techo y tapa trasera.
    c.groove(rounded(x, y, 0, .99, .25, .33, .08), body & c.top & (y > .55))
    c.groove(rounded(x, y, 0, -.21, .52, .39, .09), body & c.top & (z > .3))
    c.groove(rounded(x, y, 0, -.80, .34, .15, .06), body & c.top & (z < 0) & (y < -.6))
    c.groove(z + .66, body & c.side & (ax > .3) & (y > -.45) & (y < .42), .010, .010)
    # Ventilaciones de la trompa.
    vents = np.abs(np.mod(y + 5, .07) - .035) - .012
    louver = body & c.top & (np.abs(ax - .12) < .07) & (np.abs(y - 1.14) < .12) & (vents < 0)
    c.fill(louver, "#121214", .8)
    c.height -= louver * .02
    for sy in (.62, 1.31):
        for sx in (-.29, .29):
            c.layers.screw(x, y, sx, sy, .024, body & c.top, sx + sy)
    c.materials(R, .235, ((.19, -.53, .064), (.10, .449, .038), (.30, .449, .038)), lugs=16)
    c.plate(x, z, 0, -.80, "TB 014", c.back)
    c.base_marks(.12, -.12, ((-.34, .32), (.34, -.32)), .105)
    pane = ~c.side
    c.prints(pane, x, z * 1.4, .30, -.02, .5, 21)
    c.prints(pane, x, z * 1.4, -.24, .04, -.4, 23)
    return c.finish()


def build():
    body, moving, glass = build_body(), build_wheel(), build_glass()
    kit.report(body, moving, R, WHEEL_X, AXLE_Y)
    return body, moving, glass


configure("buggy")
run(build, paint_maps, kit.places(WHEEL_X, AXLE_Y, AXLE_Z))
# El .glb final va a escala die-cast de 1 m (docs/flujo-autos.md).
diecast.finish("buggy", WHEEL_X, AXLE_Y, AXLE_Z)
