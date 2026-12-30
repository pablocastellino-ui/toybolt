"""Construye el auto "pickup" (RF-79, DT-08): camioneta de cabina simple, grande y pesada.

Uso: blender --background --factory-startup --python art/vehicles/build_pickup.py -- \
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

R, AXLE_Y, WHEEL_X = .43, 1.03, .72
AXLE_Z = kit.GROUND + R
ARCH_R = R + .065
SILL_Z, BELT_Z = -.82, -.10
CAB_BACK, NOSE = -.38, 1.64
BED_BACK, BED_FRONT = -1.66, -.41
BED_TOP, BED_FLOOR = -.10, -.46
# Perfil superior de cabina y trompa (y, z): el techo sube hacia atrás.
TOP = [(-.38, .45), (-.22, .462), (.28, .39), (.60, -.04), (.72, -.07), (1.50, -.09),
       (1.64, -.15)]
WIDTH = [(-.38, .84), (.55, .84), (.75, .80), (1.50, .80), (1.64, .76)]
SIDE_WINDOW = [(.40, -.01), (.20, .33), (-.24, .37), (-.24, -.01)]
REAR_WINDOW = [(-.48, .02), (.48, .02), (.46, .32), (-.46, .32)]
WINDSHIELD = [(-.62, .02), (.62, .02), (.55, .34), (-.55, .34)]


def section(y, inset=0.0):
    """Cabina y trompa: media sección con la cintura marcada."""
    w, top = kit.smoothed(WIDTH, y, .03), kit.smoothed(TOP, y, .03)
    belt = min(BELT_Z, top - .06)
    t = np.clip((top - BELT_Z) / .55, 0, 1)
    roof = w - .06 - .13 * t
    points = [(0, SILL_Z + inset), (w - .06 - inset, SILL_Z + inset), (w - inset, -.62),
              (w - inset, belt), (roof - inset, top - .012 - inset), (0, top - inset)]
    return fillet(points, [0, .06, .10, .05, .09, 0], [0, 1, 2, 2, 3, 0])


def bed_section(y, inset=0.0):
    points = [(0, SILL_Z + inset), (.76 - inset, SILL_Z + inset), (.82 - inset, -.64),
              (.82 - inset, BED_TOP - inset), (0, BED_TOP - inset)]
    return fillet(points, [0, .06, .10, .03, 0], [0, 1, 2, 2, 0])


def wells(shell, end, cavity=False):
    for side in (-1, 1):
        if cavity:  # Los pasarruedas quedan cerrados hacia la caja.
            subtract(shell, tube("Tub", (side * .95, end * AXLE_Y, AXLE_Z), ARCH_R + .035, .90,
                                 BODY, axis="X", segments=18, width=.0001))
        else:  # Las ruedas delanteras doblan: el hueco llega más adentro.
            depth = 1.12 if end > 0 else .82
            subtract(shell, tube("Well", (side * .95, end * AXLE_Y, AXLE_Z), ARCH_R, depth, WELL,
                                 axis="X", segments=22, width=.0001))


def build_cab():
    stations = [-.1, .1, .44, .9, 1.03, 1.25]
    for y, _ in TOP[1:-1] + WIDTH[1:-1]:
        stations += [y - .03, y, y + .03]
    shell = kit.weighted(kit.body_loft("Shell", section, CAB_BACK, NOSE, stations, .05))
    skin = kit.copy_of(shell)

    inner = [(y, section(y, .06)) for y in (-.31, -.22, 0.0, .2, .28, .40, .50, .56)]
    cavity = kit.solid("Cavity", [(y, [(x, max(z, -.62)) for x, z in half]) for y, half in inner],
                       INTERIOR)
    subtract(shell, cavity)
    for side in (-1, 1):
        subtract(shell, prism("Cut", SIDE_WINDOW, "X", *sorted((side * .5, side * 1.2)), TRIM))
    wells(shell, 1)
    subtract(shell, prism("Cut", WINDSHIELD, "Y", .12, .95, TRIM))
    subtract(shell, prism("Cut", REAR_WINDOW, "Y", -.6, -.20, TRIM))
    # Parrilla: tres ranuras verticales redondeadas.
    for x in (-.24, 0.0, .24):
        subtract(shell, prism("Slot", [(x - .08, -.57), (x + .08, -.57), (x + .08, -.23),
                                       (x - .08, -.23)], "Y", NOSE - .09, NOSE + .2, GRILLE, .09))
    subtract(shell, box("Cut", (0, AXLE_Y, -.76), (1.3, .20, .26), WELL, .0001))
    kit.check_bounds(shell, CAB_BACK, NOSE)
    return kit.finish_shell(shell, skin)


def build_bed():
    stations = [-1.45, -1.03, -.65]
    shell = kit.weighted(kit.body_loft("Bed", bed_section, BED_BACK, BED_FRONT, stations, .045))
    skin = kit.copy_of(shell)
    cavity = box("Cavity", (0, (BED_BACK + BED_FRONT) / 2, BED_FLOOR + .3),
                 (1.48, BED_FRONT - BED_BACK - .15, .6), BODY, .02, 0, 1)
    wells(cavity, -1, True)
    subtract(shell, cavity)
    wells(shell, -1)
    subtract(shell, box("Cut", (0, -AXLE_Y, -.76), (1.3, .20, .26), WELL, .0001))
    kit.check_bounds(shell, BED_BACK, BED_FRONT)
    return kit.finish_shell(shell, skin)


def bed_parts():
    objects = []
    for x in (-.32, -.16, 0.0, .16, .32):  # Piso acanalado.
        objects.append(box("Rib", (x, -1.035, BED_FLOOR + .008), (.05, 1.08, .032), BODY, .01, 0, 1))
    for side in (-1, 1):
        # Cajones de herramientas sobre los pasarruedas; el centro queda libre.
        objects.append(box("Chest", (side * .60, -1.03, -.18), (.25, .92, .21), TRIM, .035, 0, 1))
        objects.append(box("Lid", (side * .60, -1.03, -.065), (.27, .95, .045), STEEL, .015, 0, 1))
        for y in (-1.30, -.76):
            objects.append(box("Latch", (side * .465, y, -.13), (.025, .07, .07), CHROME, .008, 0, 1))
        objects.append(box("Cap", (side * .785, -1.035, BED_TOP + .008), (.085, 1.22, .035), TRIM,
                           .012, 0, 1))
        # Guardabarros ensanchado por fuera de la caja.
        objects.append(kit.arch(side, -AXLE_Y, AXLE_Z, ARCH_R - .01, ARCH_R + .105, .77, .925, BODY,
                                22, 158, 10))
        objects.append(box("Tail", (side * .735, -1.668, -.33), (.12, .05, .34), TAILLIGHT, .02,
                           0, 1))
        objects.append(box("TailFrame", (side * .735, -1.655, -.33), (.16, .05, .39), TRIM, .016,
                           0, 1))
    # Portón con relieve en X.
    for tilt in (-1, 1):
        angle = math.atan2(.40, 1.00)
        bar = box("Cross", (0, 0, 0), (1.04, .045, .06), BODY, .018, 0, 1)
        bar.data.transform(Matrix.Translation((0, -1.662, -.42)) @ Matrix.Rotation(
            tilt * angle, 4, "Y"))
        objects.append(bar)
    objects.append(box("Boss", (0, -1.675, -.42), (.13, .045, .13), BODY, .025, 0, 2))
    objects.append(box("Latch", (0, -1.668, -.17), (.20, .035, .05), CHROME, .012, 0, 1))
    # Fuelle negro entre la cabina y la caja: tapa la luz.
    objects.append(box("Gasket", (0, -.395, -.45), (1.52, .05, .62), TRIM, .01, 0, 1))
    return objects


def roll_bar():
    objects = [kit.pipe("Roll", [(-.64, -.58, -.12), (-.54, -.58, .25), (.54, -.58, .25),
                                 (.64, -.58, -.12)], .056, TRIM, 8, .14, 3)]
    for side in (-1, 1):
        objects.append(kit.pipe("Stay", [(side * .56, -.60, .20), (side * .66, -.98, -.08)], .042,
                                TRIM))
        objects.append(tube("Pod", (side * .26, -.555, .34), .092, .10, TRIM, axis="Y",
                            segments=12, width=.02))
        objects += kit.lamp((side * .26, -.50, .34), .066, 12)
    return objects


def front_end():
    objects = []
    for side in (-1, 1):
        # Faros rectangulares apilados en las esquinas.
        objects.append(box("Bezel", (side * .565, 1.635, -.39), (.23, .07, .36), TRIM, .03, 0, 1))
        for z, part, height in ((-.305, HEADLIGHT, .14), (-.465, HEADLIGHT, .12)):
            objects.append(box("Lamp", (side * .565, 1.668, z), (.17, .035, height), part, .02, 0, 1))
        objects.append(box("Blinker", (side * .745, 1.625, -.39), (.07, .07, .25), AMBER, .018, 0, 1))
        objects.append(arch(side))
        # Defensa de tubo grueso con sus soportes.
        objects.append(kit.pipe("Guard", [(side * .34, 1.73, -.70), (side * .34, 1.74, -.39)],
                                .05, TRIM))
        objects.append(box("Mount", (side * .36, 1.65, -.67), (.13, .17, .11), TRIM, .025, 0, 1))
    objects.append(kit.pipe("Bumper", [(-.82, 1.55, -.68), (-.68, 1.73, -.68), (.68, 1.73, -.68),
                                       (.82, 1.55, -.68)], .075, TRIM, 8, .12, 3))
    objects.append(kit.pipe("Upper", [(-.34, 1.74, -.39), (.34, 1.74, -.39)], .042, TRIM))
    # Toma de aire ancha sobre el capó.
    objects.append(prism("Scoop", [(.80, -.10), (.84, -.035), (1.30, .035), (1.36, .02),
                                   (1.36, -.12)], "X", -.38, .38, BODY, .02))
    objects.append(box("Mouth", (0, 1.362, -.028), (.66, .025, .065), GRILLE, .01, 0, 1))
    return objects


def arch(side):
    return kit.arch(side, AXLE_Y, AXLE_Z, ARCH_R - .008, ARCH_R + .05, .76, .862, TRIM, 28, 152, 10)


def build_body():
    objects = [build_cab(), build_bed()] + bed_parts() + roll_bar() + front_end()
    for side in (-1, 1):
        objects += kit.seat(side * .34, .02, -.40, .40)
        objects.append(box("Step", (side * .80, .12, -.84), (.17, .72, .06), TRIM, .022, 0, 1))
        objects.append(box("Handle", (side * .842, -.14, -.18), (.03, .14, .035), CHROME, .01, 0, 1))
        objects.append(box("Mirror", (side * .95, .50, .06), (.09, .09, .17), TRIM, .025, 0, 1))
        objects.append(kit.pipe("Stalk", [(side * .78, .50, -.04), (side * .93, .50, -.01)], .022,
                                TRIM, 6))
        objects.append(box("Marker", (side * .38, -.20, .473), (.10, .06, .035), AMBER, .012, 0, 1))
        objects.append(box("Flap", (side * .74, -1.60, -.82), (.24, .035, .22), TRIM, .008, 0, 1))
        objects.append(box("Wiper", (side * .27 - .05, .588, .035), (.40, .02, .016), TRIM, .005,
                           -.9, 1))
    objects.append(box("Dash", (0, .46, -.14), (1.40, .18, .20), INTERIOR, .04, 0, 1))
    objects += kit.steering(-.34, .30, -.05)
    objects.append(box("RearBumper", (0, -1.67, -.74), (1.30, .12, .12), TRIM, .035, 0, 2))
    objects.append(box("PlateR", (0, -1.735, -.74), (.39, .03, .11), PLATE, .008, 0, 1))
    objects.append(tube("Pipe", (-.46, -1.66, -.86), .055, .22, STEEL, segments=14, hollow=.06))
    objects += kit.casting_base(-.83, [(0, 1.36, 1.0), (.78, .62, .60), (-.78, .62, .60),
                                       (1.38, .60, .30), (-1.38, 1.0, .30)],
                                AXLE_Y, AXLE_Z, 1.32, (1.38, -1.38))
    return join(objects, "Body")


def build_wheel():
    return kit.wheel(R, .165, .25, "holes", 4, lugs=16, segments=20)


def build_glass():
    def bulge(u, v):
        return .012 * math.sin(math.pi * u) * math.sin(math.pi * v)

    panes = []
    for side in (-1, 1):
        def flank(u, v, side=side):
            z = -.04 + .44 * v
            back, front = -.29, .45 - .25 * v
            t = np.clip((z - BELT_Z) / .55, 0, 1)
            x = .84 - (.06 + .13 * t) * np.clip((z - BELT_Z) / .50, 0, 1)
            return side * (x - .045 + bulge(u, v)), back + (front - back) * u, z
        panes.append(kit.facing(patch("Flank", flank, 6, 3), (side, 0, .2)))

    def windshield(u, v):
        z = -.01 + .38 * v
        half = .66 - .07 * v
        y = .60 + (.28 - .60) * (z + .04) / .44 - .04 + bulge(u, v)
        return (2 * u - 1) * half, y, z

    def rear(u, v):
        return (2 * u - 1) * .52, CAB_BACK + .035 - bulge(u, v), -.01 + .37 * v

    panes.append(kit.facing(patch("Windshield", windshield, 6, 3), (0, 1, .5)))
    panes.append(kit.facing(patch("Rear", rear, 4, 2), (0, -1, 0)))
    return join(panes, "Glass")


def paint_maps(m):
    c = kit.Paint(m)
    x, y, z, ax, body = c.x, c.y, c.z, c.ax, c.body
    c.underlay()
    # Capó, toma y techo; en la caja, el portón y el piso.
    c.stripes(~c.side & ~c.under & (z > -.66), -.24)
    c.fill(body & (z < -.66) & (np.abs(y) < 1.55) & (ax > .5) & c.side, "#232427", .5)
    door = rounded(y, z, .10, -.31, .40, .42, .06)
    c.groove(door, body & c.side & (ax > .7) & (y < .55) & (y > -.36) & (z < -.03))
    c.groove(rounded(x, y, 0, 1.10, .62, .44, .10), body & c.top & (y > .66) & (z > -.2))
    c.groove(rounded(x, z, 0, -.34, .62, .21, .05), body & c.back & (y < -1.6))
    c.groove(z - .415, body & c.side & (y > -.34) & (y < .25), .010, .010)
    lock = np.hypot(y + .22, z + .24)
    c.fill(body & c.side & (ax > .7) & (lock < .016), "#C9CCD1", .2, 1.0)
    c.seal((np.abs(c.n[..., 0]) > .25) & (ax > .6), y, z, SIDE_WINDOW)
    c.seal(c.front & (y > .2) & (y < .7), x, z, WINDSHIELD)
    c.seal(c.back & (y < -.3) & (y > -.45), x, z, REAR_WINDOW)
    c.materials(R, .25, lugs=16)
    c.plate(x, z, 0, -.74, "TB 046", c.back)
    c.base_marks(.14, -.14, ((-.55, .38), (.55, -.38)))
    pane = c.front & (y > 0)
    c.prints(pane, x, z * 1.3, .32, .22, .5, 21)
    c.prints(pane, x, z * 1.3, -.28, .25, -.4, 23)
    c.prints(c.side & (c.x > 0), y, z, .0, .14, .2, 27)
    return c.finish()


def build():
    body, moving, glass = build_body(), build_wheel(), build_glass()
    kit.report(body, moving, R, WHEEL_X, AXLE_Y)
    return body, moving, glass


configure("pickup")
run(build, paint_maps, kit.places(WHEEL_X, AXLE_Y, AXLE_Z))
# El .glb final va a escala die-cast de 1 m (docs/flujo-autos.md).
diecast.finish("pickup", WHEEL_X, AXLE_Y, AXLE_Z)
