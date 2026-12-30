"""Construye el auto "roadster" (RF-79, DT-08): deportivo descubierto, bajo y ancho.

Uso: blender --background --factory-startup --python art/vehicles/build_roadster.py -- \
         [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py; las piezas comunes de
los autos, en car_kit.py. Diseño inventado: no reproduce ningún modelo real.
"""
import math
import os
import sys

import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toy_kit import *  # noqa: E402,F403
from toy_kit import configure, run  # noqa: E402
import diecast  # noqa: E402
import car_kit as kit  # noqa: E402

R, AXLE_Y, WHEEL_X = .37, 1.05, .70
AXLE_Z = kit.GROUND + R
BACK, FRONT = -1.66, 1.71
SILL_Z = -.95
# Perfiles (y, z): lomo central, cresta de los guardabarros y media anchura.
CENTER = [(-1.66, -.36), (-1.15, -.34), (-.55, -.33), (.30, -.31), (.70, -.36), (1.10, -.37),
          (1.50, -.54), (1.71, -.70)]
CREST = [(-1.66, -.33), (-1.45, -.27), (-1.05, -.23), (-.70, -.27), (-.25, -.33), (.40, -.32),
         (1.05, -.26), (1.35, -.35), (1.71, -.68)]
WIDTH = [(-1.66, .76), (-1.20, .86), (-.55, .82), (.45, .82), (1.00, .855), (1.40, .80),
         (1.71, .60)]
COCKPIT = (-.60, .30)  # Fondo y frente del habitáculo.


def section(y, inset=0.0):
    """Media sección: flanco, hombro, cresta del guardabarros y lomo central."""
    w = kit.smoothed(WIDTH, y, .08)
    center, crest = kit.smoothed(CENTER, y), kit.smoothed(CREST, y)
    # La panza sube en la trompa y en la cola, donde asoma el difusor.
    low = SILL_Z + .12 * float(smooth(1.3, 1.71, y)) + .17 * float(smooth(-1.36, -1.62, y))
    mid = min(low + .22, crest - .09)
    shoulder = min(crest - .03, max(crest - .10, mid + .04))
    points = [(0, low + inset), (w - .09 - inset, low + inset), (w - inset, mid),
              (w - .03 - inset, shoulder), (w - .17 - inset, crest - inset), (w - .34, crest - .03
              - inset), (w - .50, center - inset), (0, center - inset)]
    return fillet(points, [0, .07, .12, .07, .09, .08, .10, 0], [0, 2, 2, 2, 2, 2, 2, 0])


def build_shell():
    stations = [-1.45, -1.3, -.9, -.7, -.35, .1, .55, .85, 1.25, 1.45, 1.58]
    for y, _ in CENTER[1:-1] + CREST[1:-1] + WIDTH[1:-1]:
        stations += [y]
    stations = sorted(set(stations))
    keep = [stations[0]]
    for y in stations[1:]:
        if y - keep[-1] > .06:
            keep.append(y)
    shell = kit.weighted(kit.body_loft("Shell", section, BACK, FRONT, keep, .06))
    skin = kit.copy_of(shell)
    low, high = COCKPIT
    subtract(shell, box("Cab", (0, (low + high) / 2, -.34), (1.18, high - low, .76), INTERIOR,
                        .16, 0, 3))
    for side in (-1, 1):
        for end in (-1, 1):
            subtract(shell, tube("Well", (side * .95, end * AXLE_Y, AXLE_Z), R + .04, 1.07, WELL,
                                 axis="X", segments=28, width=.0001))
        # Toma lateral detrás de la puerta.
        subtract(shell, prism("Side", [(-.40, -.66), (-.56, -.42), (-.63, -.42), (-.62, -.72)], "X",
                              *sorted((side * .75, side * 1.0)), WELL, .03))
    # Toma inferior trapezoidal.
    subtract(shell, prism("Intake", [(-.44, -.71), (.44, -.71), (.32, -.83), (-.32, -.83)], "Y",
                          1.56, 1.9, WELL, .03))
    for end in (-1, 1):
        subtract(shell, box("Cut", (0, end * AXLE_Y, -.87), (1.3, .20, .24), WELL, .0001))
    kit.check_bounds(shell, BACK, FRONT)
    return kit.finish_shell(shell, skin)


def hump(x):
    """Joroba detrás de la butaca."""
    profile = [(-1.40, .06, .005), (-1.15, .12, .05), (-.90, .17, .11), (-.70, .19, .155),
               (-.62, .18, .155)]

    def half(width, rise):
        base = -.40
        top = -.335 + rise
        points = [(0, base), (width, base), (width * .92, -.335 + rise * .5),
                  (width * .60, top), (0, top + .012)]
        return fillet(points, [0, .02, .07, .08, 0], [0, 1, 2, 2, 0])

    ob = loft("Hump", [(y, half(w, h)) for y, w, h in profile], BODY)
    ob.data.transform(Matrix.Translation((x, 0, 0)))
    ob.data.set_sharp_from_angle(angle=math.radians(40))
    return ob


def build_body():
    shell = build_shell()
    objects = [shell]
    for side in (-1, 1):
        objects.append(hump(side * .34))
        objects += kit.seat(side * .31, -.22, -.62, .36)
        # Faros finos en diagonal, apoyados sobre la trompa.
        def lamp(u, v, side=side, grow=0.0):
            x = .34 + (.36 + grow) * u - grow / 2
            y = 1.56 - .20 * u + (.085 + grow) * (v - .5)
            return side * x, y, 1.0

        objects.append(kit.slab("Bezel", shell, lambda u, v: lamp(u, v, grow=.05), (0, 0, -1), TRIM,
                                .012, 7, 2))
        objects.append(kit.slab("Lamp", shell, lamp, (0, 0, -1), HEADLIGHT, .028, 7, 2))
        objects.append(box("Blinker", (side * .50, 1.665, -.69), (.11, .05, .045), AMBER, .012, 0, 1))
        for k in range(3):  # Lamas de la toma lateral.
            objects.append(box("Slat", (side * .76, -.565, -.67 + .09 * k), (.06, .17, .022), TRIM,
                                .005, 0, 1))
        objects.append(box("Handle", (side * .838, -.22, -.47), (.03, .13, .035), CHROME, .01, 0, 1))
        objects.append(box("Mirror", (side * .90, .30, -.20), (.14, .09, .09), BODY, .035, 0, 2))
        objects.append(kit.pipe("Stalk", [(side * .74, .30, -.42), (side * .88, .30, -.22)], .022,
                                TRIM, 6))
        objects.append(box("Sill", (side * .80, 0.0, -.915), (.10, 1.16, .075), TRIM, .025, 0, 1))
        # Luces traseras: dos bloques en la tira negra.
        objects.append(box("Tail", (side * .46, -1.665, -.465), (.40, .06, .09), TAILLIGHT, .018,
                           0, 2))
        objects.append(tube("Pipe", (side * .095, -1.66, -.82), .062, .22, STEEL, segments=14,
                            hollow=.07))
        objects.append(box("Fin", (side * .28, -1.62, -.86), (.028, .16, .17), TRIM, .006, 0, 1))
        objects.append(box("Fin", (side * .48, -1.62, -.86), (.028, .16, .17), TRIM, .006, 0, 1))
    objects.append(box("TailStrip", (0, -1.645, -.465), (1.42, .06, .14), TRIM, .022, 0, 2))
    objects.append(box("Diffuser", (0, -1.56, -.87), (1.22, .18, .14), TRIM, .03, 0, 1))
    objects.append(box("Splitter", (0, 1.62, -.855), (1.04, .18, .045), TRIM, .015, 0, 1))
    objects.append(box("Divider", (0, 1.67, -.77), (.07, .09, .15), BODY, .018, 0, 1))
    # Cola de pato.
    objects.append(prism("Ducktail", [(-1.68, -.385), (-1.71, -.235), (-1.63, -.245),
                                      (-1.36, -.355), (-1.40, -.40)], "X", -.69, .69, BODY, .02))
    # Arco antivuelco grueso.
    objects.append(kit.pipe("Hoop", [(-.60, -.62, -.36), (-.54, -.62, -.045), (-.34, -.62, -.005),
                                     (.34, -.62, -.005), (.54, -.62, -.045), (.60, -.62, -.36)],
                            .058, TRIM, 10, .16, 4))
    # Marco del parabrisas envolvente.
    objects.append(kit.pipe("Frame", [screen(u / 12, 1.0) for u in range(13)], .026, TRIM, 6, .001, 1))
    for u in (0.0, 1.0):
        objects.append(kit.pipe("Pillar", [screen(u, -.1), screen(u, 1.0)], .028, TRIM, 6))
    objects.append(box("Dash", (0, .17, -.42), (1.17, .22, .15), INTERIOR, .05, 0, 1))
    objects.append(box("Tunnel", (0, -.2, -.66), (.20, .80, .16), INTERIOR, .04, 0, 1))
    objects += kit.steering(-.31, -.02, -.34, .12)
    objects.append(box("PlateR", (0, -1.67, -.62), (.39, .03, .125), PLATE, .008, 0, 1))
    objects.append(tube("Cap", (.55, -.98, -.245), .07, .035, CHROME, axis="Y", segments=14))
    objects[-1].data.transform(Matrix.Translation((.55, -.98, -.245)) @ Matrix.Rotation(
        math.pi / 2, 4, "X") @ Matrix.Translation((-.55, .98, .245)))
    objects += kit.casting_base(-.965, [(0, 1.30, 1.16), (.82, .56, .60), (-.82, .56, .60),
                                        (1.36, .90, .34), (-1.25, 1.0, .24)],
                                AXLE_Y, AXLE_Z, 1.28, (1.36, -1.25))
    return join(objects, "Body")


def screen(u, v):
    """Parabrisas envolvente: u de izquierda a derecha, v de abajo hacia arriba."""
    a = 2 * u - 1
    low = (.70 * a, .48 - .30 * a * a, -.335)
    high = (.62 * a, .29 - .26 * a * a, -.03 - .03 * a * a)
    return tuple(p + (q - p) * v for p, q in zip(low, high))


def build_wheel():
    return kit.wheel(R, .13, .245, "spokes", 5, segments=28)


def build_glass():
    ob = patch("Glass", screen, 14, 3)
    return kit.facing(ob, (0, 1, .4))


def paint_maps(m):
    c = kit.Paint(m)
    x, y, z, ax, body = c.x, c.y, c.z, c.ax, c.body
    c.underlay()
    c.stripes(~c.side & ~c.under & (z > -.66), -.30)
    # Capó, puertas, tapa del baúl y boca de carga.
    c.groove(rounded(x, y, 0, .93, .45, .44, .16), body & c.top & (y > .4))
    door = rounded(y, z, -.09, -.56, .39, .30, .09)
    c.groove(door, body & (ax > .7))
    c.groove(rounded(x, y, 0, -1.22, .52, .22, .07), body & c.top & (y < -.9) & (ax < .6))
    c.groove(z + .79, body & c.side & (ax > .6) & (np.abs(y) < .58), .010, .010)
    vents = np.abs(np.mod(y + 5, .08) - .04) - .013
    louver = body & c.top & (np.abs(ax - .24) < .07) & (np.abs(y - .80) < .13) & (vents < 0)
    c.fill(louver, "#121214", .8)
    c.height -= louver * .02
    c.fill((c.part == TRIM) & (np.abs(z + .465) < .06) & (y < -1.6) & (ax < .24), "#17181A", .7)
    c.materials(R, .245)
    c.plate(x, z, 0, -.62, "TB 041", c.back)
    c.base_marks(.16, -.14, ((-.48, .46), (.48, -.46)))
    c.prints(c.front, x, z * 2.0, .28, -.36, .5, 21)
    c.prints(c.front, x, z * 2.0, -.30, -.30, -.4, 23)
    return c.finish()


def build():
    body, moving, glass = build_body(), build_wheel(), build_glass()
    kit.report(body, moving, R, WHEEL_X, AXLE_Y)
    return body, moving, glass


configure("roadster")
run(build, paint_maps, kit.places(WHEEL_X, AXLE_Y, AXLE_Z))
# El .glb final va a escala die-cast de 1 m (docs/flujo-autos.md).
diecast.finish("roadster", WHEEL_X, AXLE_Y, AXLE_Z)
