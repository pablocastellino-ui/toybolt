"""Modelos de la Finca. Las medidas de muebles y saltos salen de
client/content/tracks/farm/farm.json.

Uso: blender --background --factory-startup --python art/tracks/farm/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from outdoor_kit import *  # noqa: E402,F403

TRACK = "farm"
DATA = track_data(TRACK)

HAY, LEAF = linear("#CDA95C"), linear("#7C8F48")
BARN, RED, GREEN = linear("#9C4A38"), linear("#B0503C"), linear("#5E7F4C")
YELLOW, CREAM, ORANGE = linear("#D9AE48"), linear("#E8DDC4"), linear("#CB7038")
ZINC, RUST = linear("#A3A8A6"), linear("#8A5A40")


def bale(model, size, center, turn=0.0, seed=0):
    """Fardo de heno con sus dos hilos."""
    model.add(box(size, center, turn), "hay", mottled(HAY, .2, .35, seed), bevel=min(size) * .09)
    c, s = math.cos(turn), math.sin(turn)
    for side in (-1, 1):
        off = side * size[0] * .24
        at = (center[0] + off * c, center[1] + off * s, center[2])
        model.add(box((.35, size[1] + .2, size[2] + .2), at, turn), "cloth", RUST, bevel=.08, segments=1)


# --- Muebles ----------------------------------------------------------------
def platform_loft(spec):
    """Playón de fardos apilados; la paja de arriba la pone una zona de la pista."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top = -z1, -z0, spec["top"] - .1
    model.add(box((x1 - x0 - 12, y1 - y0 - 12, top), ((x0 + x1) / 2, (y0 + y1) / 2, top / 2)), "hay", HAY * .7)
    layers = 2
    tall = top / layers
    for k in range(layers):
        for length, fixed, inward, axis in ((x1 - x0, y0, 1, 0), (x1 - x0, y1, -1, 0), (y1 - y0, x0, 1, 1),
                                            (y1 - y0, x1, -1, 1)):
            count = round(length / 30)
            step = length / count
            for i in range(count):
                along = (x0 if axis == 0 else y0) + step * (i + .5)
                deep = 11.0
                size = (step - .5, deep, tall - .15)
                at = (along, fixed + inward * deep / 2) if axis == 0 else (fixed + inward * deep / 2, along)
                bale(model, size, (*at, tall * (k + .5)), axis * math.pi / 2, i + k * 13)
    return model.finish()


def support_bale(spec):
    """Tramo de fardos apilados bajo la calzada."""
    model = Model("support_" + spec["kind"])
    w, d = spec["size"]
    for k in range(2):
        bale(model, (w, d, SEGMENT / 2 - .05), (0, 0, SEGMENT * (k + .5) / 2), 0, k * 5)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def haybale(model, x0, x1, top, half):
    """Fardos bajos, uno al lado del otro."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .1
    count = 3
    step = (2 * half + .6) / count
    for i in range(count):
        y = -half - .3 + step * (i + .5)
        model.add(box((length, step - .15, top - .05), (mx, y, (top - .05) / 2)), "hay",
                  mottled(HAY, .2, .5, i), bevel=.25)
        for side in (-1, 1):
            model.add(box((length + .06, .3, top - .02), (mx, y + side * step * .25, (top - .02) / 2)), "cloth", RUST,
                      bevel=.05)
    model.add(box((.9, half, .08), (mx, 0, top - .04)), "hay", HAY * .9)


def corncobs(model, x0, x1, top, half):
    """Choclos alineados entre dos listones."""
    count = round((x1 - x0) / (top * .98))
    step = (x1 - x0) / count
    radius = top / 2 - .02
    for i in range(count):
        x = x0 + step * (i + .5)
        for j, (y0, y1) in enumerate(((-half - .2, -.2), (.2, half + .2))):
            way = 1 if (i + j) % 2 else -1
            pts = [(x, y0 + (y1 - y0) * k / 12, radius) for k in range(13)]
            shape = [.62, .85, .96, 1, 1, 1, 1, 1, .99, .96, .88, .7, .35]
            shape = shape if way > 0 else shape[::-1]
            model.add(tube(pts, [radius * s for s in shape], 14), "ceramic", mottled(YELLOW, .28, 3.0, i + j * 7),
                      angle=70)
            tail = y0 if way > 0 else y1
            for side in (-1, 1):
                model.add(grid([[(x + side * (.2 + .55 * t) * .9 - .25 * (1 - t), tail + way * t * 4.2, radius * (1.0 + .4 * t)),
                                 (x + side * (.2 + .55 * t) * .9 + .25 * (1 - t), tail + way * t * 4.2, radius * (.7 + .4 * t))]
                                for t in (0, .3, .6, 1)]), "leaf", linear("#A8AE62"), sheet=True)
    mx = (x0 + x1) / 2
    model.add(box((x1 - x0, .7, top - .02), (mx, 0, (top - .02) / 2)), "wood", WOOD_LIGHT, bevel=.08)
    model.add(box((.9, .7, .04), (mx, 0, top - .02)), "wood", WOOD_LIGHT)


def ladder(model, x0, x1, top, half):
    """Escalera de madera acostada sobre tablas."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .1
    for i in range(4):
        w = (2 * half + 1) / 4
        model.add(box((length, w - .12, top * .45), (mx, -half - .5 + w * (i + .5), top * .225)), "planks",
                  mottled(WOOD * (.86 + .1 * (i % 2)), .16, .3, i), bevel=.1)
    for x in (x0 + .8, x1 - .8):
        model.add(box((1.4, 2 * half + 1.6, top * .54), (x, 0, top * .72)), "wood", mottled(WOOD_LIGHT, .1, .2, x),
                  bevel=.15)
    for i in range(9):
        y = -half + (2 * half) * (i + .5) / 9
        model.add(tube([(x0 + .6, y, top * .74), (mx, y, top * .74), (x1 - .6, y, top * .74)], top * .2, 10), "wood",
                  WOOD_LIGHT)
    model.add(box((1.0, half, .3), (mx, 0, top - .15)), "wood", WOOD_LIGHT)


OBSTACLES = {"haybale": haybale, "corncobs": corncobs, "ladder": ladder}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_egg")
    m.add(lathe([(.001, -1.35), (.6, -1.2), (1.05, -.7), (1.2, -.1), (1.08, .5), (.7, 1.1), (.3, 1.38), (.001, 1.42)],
                sides=28), "ceramic", mottled(linear("#D9B48E"), .05, 1.0), angle=80)
    made.append(loose(m))

    m = Model("loose_apple")
    m.add(lathe([(.001, .5), (.5, .1), (.95, .2), (1.35, .8), (1.5, 1.55), (1.36, 2.2), (.95, 2.6), (.4, 2.6),
                 (.12, 2.25), (.001, 2.2)], sides=28), "ceramic",
          lambda co: linear("#A8332A").lerp(linear("#9DA83C"), max(0, min(.8, noise.noise(co * .9) + .1))), angle=80)
    m.add(tube([(0, 0, 2.2), (.1, 0, 2.6), (.25, .05, 3.0)], [.07, .1], 6), "bark", linear("#5B4330"))
    made.append(loose(m))

    m = Model("loose_carrot")
    pts = [(0, 2.0 - 5 * k / 14, 0) for k in range(15)]
    m.add(tube(pts, [.8 * (1 - (k / 14) ** 1.4) * (1 + .05 * (k % 2)) + .06 for k in range(15)], 16), "ceramic",
          mottled(ORANGE, .14, 1.4), angle=70)
    for k in range(6):
        a = math.tau * k / 6
        m.add(tube([(0, 1.9, 0), (.25 * math.cos(a), 2.5, .25 * math.sin(a)), (.6 * math.cos(a), 3.0, .6 * math.sin(a))],
                   [.12, .2, .05], 6), "leaf", GREEN)
    made.append(loose(m))

    m = Model("loose_horseshoe")
    arc_pts = [(1.8 * math.sin(a) * (1 if abs(a) < 2.2 else .92), 2.0 * math.cos(a), 0)
               for a in (-2.62 + 5.24 * k / 28 for k in range(29))]
    m.add(tube(arc_pts, .42, 8, flat=.7), "steel", mottled(linear("#8B8580"), .2, .8), angle=50)
    for a in (-1.9, -1.3, -.7, .7, 1.3, 1.9):
        m.add(box((.2, .3, .12), (1.8 * math.sin(a), 2 * math.cos(a), .3), -a), "painted", BLACK)
    made.append(loose(m))

    m = Model("loose_corncob")
    pts = [(0, -2.6 + 5.2 * k / 14, 0) for k in range(15)]
    m.add(tube(pts, [.95 * min(1, .55 + k * .16) * (1 if k < 9 else 1 - ((k - 9) / 5.6) ** 2 * .75) for k in range(15)],
               18), "ceramic", mottled(YELLOW, .3, 4.0), angle=70)
    for k in range(4):
        a = math.tau * k / 4
        u, v = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
        m.add(grid([[(u[0] * r + v[0] * w, y, u[1] * r + v[1] * w), (u[0] * r - v[0] * w, y, u[1] * r - v[1] * w)]
                    for y, r, w in ((-2.8, .4, .3), (-2, .85, .62), (-.8, 1.0, .5), (.6, 1.0, .06))]), "leaf",
              linear("#A8AE62"), sheet=True, angle=60)
    made.append(loose(m))

    m = Model("loose_bucket")
    m.add(lathe([(1.7, 0), (1.8, .1), (2.4, 4.3), (2.5, 4.5), (2.35, 4.5), (1.75, .4), (.001, .4)], sides=32), "steel",
          ZINC, angle=50)
    m.add(ring((0, 0, 4.4), 2.42, .14), "steel", ZINC)
    made.append(loose(m))

    m = Model("loose_pebble")
    m.add(ball(.7, (0, 0, 0), (1, .9, .8), .35, 2, 4.0), "stone", mottled(linear("#9C8F7C"), .25, 1.4))
    made.append(loose(m))
    return made


# --- Maquinaria ---------------------------------------------------------------
def wheel(model, at, radius, width, rim, lugs):
    """Rueda de tractor con tacos, el eje a lo ancho (Y)."""
    x, y, z = at
    model.add(ring(at, radius * .78, radius * .2, "Y", 10, 40), "plastic", BLACK, angle=60)
    model.add(tube([(x, y - width / 2, z), (x, y + width / 2, z)], radius * .86, 40), "plastic", BLACK, bevel=.6)
    for i in range(lugs):
        for side in (-1, 1):
            a = math.tau * (i + (.5 if side > 0 else 0)) / lugs
            model.add(box((radius * .12, width * .56, radius * .15),
                          (x + math.sin(a) * radius * .93, y + side * width * .24, z + math.cos(a) * radius * .93),
                          side * .5, -a), "plastic", BLACK * 1.3, bevel=.15, segments=1)
    for side in (-1, 1):
        model.add(tube([(x, y + side * (width / 2 - .6), z), (x, y + side * (width / 2 + .3), z)], radius * .58, 32),
                  "painted", rim, bevel=.4)
        model.add(tube([(x, y + side * width / 2, z), (x, y + side * (width / 2 + 1.4), z)], radius * .22, 20),
                  "painted", rim * .8, bevel=.3)


def big_tractor():
    """Tractor clásico, inventado y sin marca; mira a +X. Unas 118 u de largo."""
    model = Model("big_tractor")
    paint = mottled(linear("#4F7F6A"), .06, .08)
    dark = linear("#4A4A48")
    model.add(box((62, 16, 8), (18, 0, 21)), "steel", dark, bevel=1.0)
    hood = [(8, 11, 47), (12, 11.5, 48.4), (30, 11.2, 47.6), (48, 10.6, 45.8), (55, 9.6, 43)]
    rows = [[(x, -w, 24), (x, -w, z - 5), (x, -w * .8, z - 1.4), (x, 0, z), (x, w * .8, z - 1.4), (x, w, z - 5),
             (x, w, 24)] for x, w, z in hood]
    model.add(grid(rows), "painted", paint, angle=40, facing=(0, 0, 1))
    model.add(box((2.4, 20, 21), (55, 0, 33)), "painted", CREAM, bevel=.8)
    for i in range(6):
        model.add(box((.8, 17, 1.2), (56.2, 0, 25.6 + i * 3)), "plastic", BLACK, bevel=.2)
    for side in (-1, 1):
        model.add(tube([(56, side * 13, 37), (60, side * 13, 37)], [3.6, 4.0], 20), "ceramic", CREAM, bevel=.5)
        model.add(tube([(52, side * 9, 35), (57, side * 13, 37)], .8, 8), "steel", dark)
        for i in range(5):
            model.add(box((8, .5, 1.1), (20 + i * 1.2, side * 11.3, 30 + i * 2.6)), "plastic", BLACK, bevel=.1)
        model.add(box((38, .5, 2.4), (30, side * 11.3, 41)), "painted", CREAM, bevel=.1)
    model.add(tube([(40, 6, 44), (40, 6, 66), (38.6, 6, 69)], 1.5, 12), "steel", dark)
    model.add(tube([(40, 6, 50), (40, 6, 60)], 2.4, 14), "steel", dark, bevel=.4)
    for side in (-1, 1):
        wheel(model, (-26, side * 23, 26), 26, 13, YELLOW, 18)
        wheel(model, (44, side * 19, 13), 13, 8, YELLOW, 14)
        fender = [[(-26 + 30 * math.cos(a), side * (15 + 14 * v), 26 + 30 * math.sin(a)) for v in (0, 1)]
                  for a in (math.radians(35 + 125 * k / 16) for k in range(17))]
        model.add(grid(fender), "painted", paint, sheet=True, angle=60)
        model.add(box((26, 11, 1.4), (-1, side * 14, 20)), "steel", dark, bevel=.3)
    model.add(tube([(44, -18, 13), (44, 18, 13)], 2.2, 12), "steel", dark)
    model.add(tube([(-26, -22, 26), (-26, 22, 26)], 5, 16), "steel", dark)
    model.add(box((26, 18, 14), (-22, 0, 26)), "steel", dark, bevel=1.4)
    model.add(box((16, 18, 3), (-22, 0, 40)), "plastic", BLACK, bevel=1.2)
    model.add(box((3, 18, 14), (-30, 0, 47), 0, -.2), "plastic", BLACK, bevel=1.2)
    model.add(tube([(-22, 0, 32), (-22, 0, 39)], 2, 10), "steel", dark)
    model.add(tube([(8, 0, 44), (-4, 0, 53)], .9, 8), "steel", dark)
    tilted = [(-4.6 + 7 * math.sin(a) * .62, 7 * math.cos(a), 53.4 + 7 * math.sin(a) * .78) for a in
              (math.tau * k / 32 for k in range(33))]
    model.add(tube(tilted, .75, 8), "plastic", BLACK)
    model.add(tube([(-4.6, -7, 53.4), (-4.6, 7, 53.4)], .5, 6), "steel", STEEL)
    model.add(box((5, 24, 20), (8, 0, 34)), "painted", dark, bevel=1.0)
    model.add(box((14, 4, 3), (-46, 0, 16)), "steel", dark, bevel=.4)
    for x in (-34, 6):
        for side in (-1, 1):
            model.add(tube([(x, side * 13, 30), (x, side * 14, 88)], 1.2, 8), "steel", dark)
    model.add(box((52, 36, 2.6), (-14, 0, 89)), "painted", CREAM, bevel=1.0)
    return model.finish()


def big_plough():
    """Arado de rejas; tira hacia +X."""
    model = Model("big_plough")
    paint = mottled(RED, .16, .2)
    model.add(tube([(-28, 10, 16), (24, -8, 17), (34, -8, 10)], 2.0, 8), "painted", paint)
    model.add(tube([(-28, -8, 16), (24, -8, 17)], 1.6, 8), "painted", paint)
    for i in range(3):
        x, y = -22 + i * 18, 8 - i * 6
        model.add(tube([(x, y, 17), (x - 3, y, 5)], 1.4, 8), "painted", paint)
        blade_rows = [[(x - 6 + 12 * u / 6, y + 5 * math.sin(math.pi * u / 6 * .5) + 3 * v / 3, .4 + v * (2.4 + u * .3)
                        ) for v in range(4)] for u in range(7)]
        model.add(grid(blade_rows), "steel", linear("#9A938C"), sheet=True, angle=60)
    wheel(model, (12, 14, 7), 7, 3, YELLOW, 10)
    model.add(tube([(12, 14, 7), (12, -6, 16)], .9, 8), "steel", STEEL)
    return model.finish()


# --- Fardos -------------------------------------------------------------------
def big_roundbale():
    """Rollo de pasto, acostado."""
    model = Model("big_roundbale")
    model.add(tube([(0, -19, 20), (0, -9, 20), (0, 0, 20), (0, 9, 20), (0, 19, 20)], [19.4, 20, 20, 20, 19.4], 40),
              "hay", mottled(HAY, .2, .16), bevel=1.2)
    for side in (-1, 1):
        spiral = [((1 + 17 * k / 90) * math.cos(k * .42), side * 19.1, 20 + (1 + 17 * k / 90) * math.sin(k * .42))
                  for k in range(91)]
        model.add(tube(spiral, .5, 5), "hay", HAY * .78)
    for y in (-13, -6.5, 0, 6.5, 13):
        model.add(ring((0, y, 20), 20.0, .16, "Y", 5, 44), "cloth", CREAM)
    return model.finish()


def big_balestack():
    model = Model("big_balestack")
    for i, (x, y, z, t) in enumerate(((-13, -10, 7, 0), (13, -10, 7, 0), (-13, 10, 7, 0), (13, 10, 7, 0),
                                      (0, -10, 21, .06), (-8, 10, 21, -.05))):
        bale(model, (25.4, 18.6, 13.8), (x, y, z), t, i)
    return model.finish()


# --- Corral y huerta ------------------------------------------------------------
def big_coop():
    """Gallinero de madera sobre patas, con rampa; la puerta mira a -Y."""
    model = Model("big_coop")
    for x in (-26, 26):
        for y in (-17, 17):
            model.add(box((3.4, 3.4, 14), (x, y, 7)), "wood", WOOD_DARK, bevel=.4)
    model.add(box((60, 42, 2), (0, 0, 14)), "planks", mottled(WOOD, .12, .1), bevel=.4)
    for i in range(10):
        x = -25.6 + i * 5.7
        for y in (-18.4, 18.4):
            if y < 0 and 4 <= i <= 5:
                model.add(box((5.4, 1.2, 9), (x, y, 34)), "planks", mottled(BARN, .16, .1, i), bevel=.2, segments=1)
                continue
            model.add(box((5.4, 1.2, 23.6), (x, y, 26.8)), "planks", mottled(BARN, .16, .1, i), bevel=.2, segments=1)
    for i in range(6):
        for x in (-28, 28):
            model.add(box((1.2, 5.9, 24), (x, -15 + i * 6, 27)), "planks", mottled(BARN, .16, .1, i + x), bevel=.2,
                      segments=1)
    model.add(box((12, 1, 15), (0, -17, 22)), "painted", BLACK * .4)
    for x in (-6.6, 6.6):
        model.add(box((1.4, 1.8, 17), (x, -19, 23)), "wood", CREAM, bevel=.2)
    model.add(box((15, 1.8, 1.6), (0, -19, 31)), "wood", CREAM, bevel=.2)
    gable(model, -30, 30, -21, 21, 38, 14, linear("#8C5A44"), overhang=4.0)
    model.add(box((9, 30, 1), (0, -34, 7.4), 0, 0, .46), "planks", WOOD, bevel=.2)
    for k in range(6):
        t = (k + .5) / 6
        model.add(box((9, 1, .8), (0, -21 - 26 * t, 14.6 - 13.2 * t), 0, 0, .46), "wood", WOOD_LIGHT, bevel=.15)
    for x in (-19, 19):
        model.add(box((9, 1, 9), (x, -19, 28)), "glass", linear("#66777F"))
        model.add(box((1, 1.6, 9), (x, -19.2, 28)), "wood", CREAM)
        model.add(box((10.6, 1.6, 1.2), (x, -19.2, 23.4)), "wood", CREAM)
        model.add(box((10.6, 1.6, 1.2), (x, -19.2, 32.8)), "wood", CREAM)
    return model.finish()


def hen(name, tone):
    """Gallina; mira a +X. Unas 18 u de largo."""
    model = Model(name)
    shade = mottled(tone, .14, .4)
    sections = [(-7.4, .6, 12.6), (-5.4, 2.6, 10.6), (-2.4, 4.4, 9), (1.2, 4.7, 8.8), (4, 3.7, 10), (5.6, 2.3, 12.6),
                (6.4, 1.8, 15)]
    rows = [[(x + (r * math.sin(a)) * -.12, r * .86 * math.cos(a), z + r * math.sin(a)) for a in
             (math.tau * k / 18 for k in range(19))] for x, r, z in sections]
    model.add(grid(rows), "painted", shade, sheet=True, angle=80)
    model.add(ball(2.1, (6.9, 0, 16.4), detail=3), "painted", shade, angle=80)
    model.add(tube([(8.4, 0, 16.4), (10.8, 0, 15.8)], [.8, .08], 8), "ceramic", YELLOW)
    for k in range(4):
        model.add(ball(.8, (5.2 + k * .9, 0, 18.3 + .5 * math.sin(k)), (.7, .35, 1.2), detail=2), "painted", RED)
    model.add(ball(.8, (8.4, 0, 14.4), (.5, .5, 1.2), detail=2), "painted", RED)
    for side in (-1, 1):
        model.add(ball(.34, (7.8, side * 1.75, 16.8), detail=2), "ceramic", BLACK)
        model.add(ball(3.6, (-1.2, side * 3.7, 9.4), (1.35, .3, .85), .06, 3), "painted", mottled(tone * .86, .16, .5),
                  angle=80)
        model.add(tube([(.6, side * 1.7, 5.4), (.9, side * 1.9, .4)], .4, 6), "ceramic", YELLOW)
        for a in (-.5, 0, .5):
            model.add(tube([(.9, side * 1.9, .3), (3.1 * math.cos(a) + .9, side * 1.9 + 2.2 * math.sin(a), .25)],
                           [.36, .18], 6), "ceramic", YELLOW)
    for k in range(5):
        a = (k - 2) * .26
        model.add(grid([[(-6, a * 2 - .8, 11.6), (-6, a * 2 + .8, 11.6)], [(-8.6, a * 4 - 1, 15), (-8.6, a * 4 + 1, 15)],
                        [(-10, a * 6 - .4, 17.6), (-10, a * 6 + .4, 17.6)]]), "painted", tone * .74, sheet=True,
                  angle=60)
    return model.finish()


def big_scarecrow():
    """Espantapájaros; mira a -Y."""
    model = Model("big_scarecrow")
    model.add(tube([(0, 0, 0), (0, 0, 60)], 1.8, 8), "bark", WOOD)
    model.add(tube([(-28, 0, 47), (28, 0, 47)], 1.4, 8), "bark", WOOD)
    shirt = [(9.5, 24), (10, 32), (9.6, 42), (8, 49), (3, 51.6)]
    rows = [[(r * math.cos(a), r * .62 * math.sin(a), z) for a in (math.tau * k / 22 for k in range(23))]
            for r, z in shirt]
    plaid = lambda co: RED if (int(abs(co.x + 40) / 2.4) + int(co.z / 2.4)) % 2 else linear("#8C3B30")
    model.add(grid(rows), "cloth", plaid, sheet=True, angle=60)
    for side in (-1, 1):
        model.add(tube([(side * 6, 0, 47), (side * 14, 0, 47), (side * 23, 0, 46)], [4.2, 3.9, 3.6], 14), "cloth", plaid,
                  angle=60)
        for k in range(9):
            a = math.tau * k / 9
            model.add(tube([(side * 22, 2 * math.cos(a), 46 + 2 * math.sin(a)),
                            (side * 28.6, 3.4 * math.cos(a), 45 + 3.4 * math.sin(a))], [.4, .15], 5), "hay", HAY)
        model.add(tube([(side * 4, 0, 26), (side * 5, 0, 12)], [4.6, 4.2], 14), "cloth", linear("#56708A"), angle=60)
        for k in range(8):
            a = math.tau * k / 8
            model.add(tube([(side * 5 + 2.4 * math.cos(a), 2.4 * math.sin(a), 13),
                            (side * 5 + 3.6 * math.cos(a), 3.6 * math.sin(a), 6)], [.4, .15], 5), "hay", HAY)
    model.add(ball(6.6, (0, 0, 58), (1, .95, 1.1), .04, 3), "cloth", linear("#D0B07C"), angle=80)
    model.add(lathe([(12, 61.4), (12.4, 62), (6.8, 63), (6.2, 70), (4, 72), (.001, 72.4)], sides=30), "hay", HAY * .85,
              angle=50)
    model.add(ring((0, 0, 63.8), 6.6, .7), "cloth", RED)
    for side in (-1, 1):
        model.add(ball(.9, (side * 2.4, -6, 59.4), detail=2), "plastic", BLACK)
    model.add(tube([(2.6 * math.sin(a), -6.2, 55.6 - 1.2 * math.cos(a)) for a in (-1.1, -.5, 0, .5, 1.1)], .28, 5),
              "cloth", BLACK)
    model.add(tube([(0, -6, 57.6), (0, -8.8, 57.2)], [.9, .1], 8), "ceramic", ORANGE)
    return model.finish()


def big_barrel():
    model = Model("big_barrel")
    count = 18
    for i in range(count):
        a0, a1 = math.tau * (i + .03) / count, math.tau * (i + .97) / count
        rows = [[(r * math.cos(a), r * math.sin(a), z) for a in (a0, (a0 + a1) / 2, a1)]
                for r, z in ((9, 0), (10.2, 7), (10.8, 14), (10.2, 21), (9, 28))]
        c, s = math.cos((a0 + a1) / 2), math.sin((a0 + a1) / 2)
        model.add(grid(rows), "wood", mottled(WOOD * (.85 + .2 * ((i * 7) % 5) / 5), .12, .2, i), facing=(c, s, 0),
                  angle=60)
    model.add(lathe([(9, 0), (8.8, 26.6), (.001, 26.6)], sides=28), "wood", WOOD_DARK)
    for z, r in ((3, 9.7), (9, 10.6), (19, 10.6), (25, 9.7)):
        model.add(tube([(0, 0, z - .9), (0, 0, z + .9)], r + .1, 36, caps=False), "steel", STEEL)
    return model.finish()


def big_milkcan():
    model = Model("big_milkcan")
    model.add(lathe([(7.6, 0), (8, .8), (8, 13), (7.4, 15), (4.6, 17.6), (4.4, 19.6), (5.6, 20), (5.8, 21.4), (5, 22.4),
                     (.001, 23)], sides=32), "steel", ZINC, angle=45)
    for z in (3, 12):
        model.add(ring((0, 0, z), 8, .35), "steel", ZINC)
    for side in (-1, 1):
        model.add(tube([(side * 6.4, 0, 16), (side * 9.6, 0, 17.4), (side * 9.4, 0, 14), (side * 8, 0, 12.4)], .6, 8),
                  "steel", ZINC)
    return model.finish()


def big_trough():
    """Bebedero de chapa con agua."""
    model = Model("big_trough")
    for y0, y1, turn in ((-11, -8, 0), (11, 8, 0)):
        rows = [[(x, y1, 1), (x, y0, 15)] for x in (-32, 32)]
        model.add(grid(rows), "steel", ZINC, sheet=True)
    for x in (-32, 32):
        model.add(grid([[(x, -8, 1), (x, 8, 1)], [(x, -11, 15), (x, 11, 15)]]), "steel", ZINC, sheet=True)
    model.add(box((64, 16, 1), (0, 0, 1)), "steel", ZINC)
    model.add(tube([(-32, -11, 15), (32, -11, 15), (32, 11, 15), (-32, 11, 15), (-32, -11, 15)], .8, 8), "steel", ZINC)
    model.add(grid([[(-31.6, -10.2, 12), (-31.6, 10.2, 12)], [(31.6, -10.2, 12), (31.6, 10.2, 12)]]), "water",
              linear("#93AEB2"), facing=(0, 0, 1))
    return model.finish()


def big_crate():
    """Cajón de cosecha."""
    model = Model("big_crate")
    for y in (-9.6, 9.6):
        for k in range(3):
            model.add(box((30, .9, 3.2), (0, y, 2 + k * 3.8)), "planks", mottled(WOOD_LIGHT, .14, .2, k + y), bevel=.15,
                      segments=1)
    for x in (-14.4, 14.4):
        model.add(box((.9, 18.4, 11), (x, 0, 5.8)), "planks", mottled(WOOD_LIGHT * .9, .14, .2, x), bevel=.15)
    model.add(box((29, 19, .8), (0, 0, .6)), "planks", WOOD)
    rng = random.Random(5)
    for k in range(34):
        x, y = -11.6 + (k % 7) * 3.9, -7.2 + (k // 7) * 3.6
        model.add(ball(2.0, (x, y, 9.6 + rng.uniform(-.4, 1.2)), (1, 1, .92), .06, 2, k), "painted",
                  (RED, linear("#A8332A"), linear("#9DA83C"))[k % 3] * rng.uniform(.85, 1.1), angle=80)
    return model.finish()


def big_wateringcan():
    model = Model("big_wateringcan")
    model.add(lathe([(6.4, 0), (6.6, .6), (6.2, 12), (5.8, 12.4), (5.4, 12.2), (.001, 11.6)], sides=30), "steel", ZINC,
              angle=50)
    model.add(tube([(5.6, 0, 3), (11, 0, 8), (15, 0, 14)], [1.6, 1.2, 1.0], 12), "steel", ZINC)
    model.add(tube([(14.6, 0, 13.4), (16.6, 0, 16)], [1.2, 3.0], 18), "steel", ZINC)
    model.add(tube([(-6, 0, 3), (-11, 0, 7), (-9, 0, 14), (-2, 0, 17.4), (4, 0, 15), (5, 0, 12)], .8, 8), "steel", ZINC)
    return model.finish()


def crops():
    made = []
    m = Model("bg_cabbage")
    rng = random.Random(3)
    for layer, (count, r, size, lift) in enumerate(((9, 4.6, 5.6, .5), (7, 2.8, 4.6, 2.0), (5, 1.4, 3.6, 3.2))):
        for k in range(count):
            a = math.tau * (k + layer * .4) / count
            c, s = math.cos(a), math.sin(a)
            rows = []
            for u in range(5):
                t = u / 4
                out, up, w = r * .4 + size * t, lift + size * .62 * t ** .7, size * .55 * math.sin(math.pi * (.2 + .7 * t))
                rows.append([(c * out - s * w * v, s * out + c * w * v, up + .5 * abs(v) + rng.uniform(-.1, .1))
                             for v in (-1, -.5, 0, .5, 1)])
            m.add(grid(rows), "leaf", mottled(LEAF * (.8 + .16 * layer), .14, .5, k), sheet=True, angle=60)
    m.add(ball(2.7, (0, 0, 3.6), detail=2), "leaf", linear("#A9BC74"))
    made.append(m.finish())

    m = Model("bg_corn")
    m.add(tube([(0, 0, 0), (.4, .2, 18), (0, 0, 36)], [.9, .7, .3], 7), "leaf", LEAF)
    for k in range(9):
        a, z, reach = k * 2.5, 4 + k * 3.4, 12 - k * .5
        c, s = math.cos(a), math.sin(a)
        rows = [[(c * reach * t - s * w * v, s * reach * t + c * w * v, z + 9 * t - 13 * t * t) for v in (-1, 0, 1)]
                for t, w in ((0, .7), (.3, 1.3), (.6, 1.1), (1, .05))]
        m.add(grid(rows), "leaf", mottled(LEAF * .9, .16, .3, k), sheet=True, angle=60)
    for a, z in ((.6, 17), (3.6, 21)):
        c, s = math.cos(a), math.sin(a)
        m.add(tube([(c, s, z), (c * 2.4, s * 2.4, z + 4), (c * 3.2, s * 3.2, z + 7.4)], [1.0, 1.3, .3], 8), "ceramic",
              YELLOW)
        m.add(tube([(c * .8, s * .8, z - 1), (c * 2, s * 2, z + 3.2)], [.9, 1.5], 8), "leaf", linear("#A8AE62"))
    for k in range(6):
        a = k * 1.05
        m.add(tube([(0, 0, 35), (2.6 * math.cos(a), 2.6 * math.sin(a), 41)], [.25, .1], 5), "hay", HAY)
    made.append(m.finish())

    m = Model("bg_pumpkin")
    for cx, cy, r in ((0, 0, 6.4), (9, 5, 4.2)):
        rows = []
        for j in range(9):
            b = math.pi * j / 8
            rows.append([((r * (1 + .1 * abs(math.sin(5 * a)))) * math.sin(b) * math.cos(a) + cx,
                          (r * (1 + .1 * abs(math.sin(5 * a)))) * math.sin(b) * math.sin(a) + cy,
                          r * .74 * (1 - math.cos(b)) - (1.0 if j == 8 else 0)) for a in (math.tau * k / 40 for k in range(41))])
        m.add(grid(rows), "ceramic", mottled(ORANGE, .12, .3, cx), angle=50)
        m.add(tube([(cx, cy, r * 1.4), (cx + .6, cy, r * 1.4 + 2.4)], [1.0, .6], 7), "bark", linear("#7C7A48"))
    for k in range(7):
        a = k * .9
        c, s = math.cos(a), math.sin(a)
        rows = [[(c * (8 + 7 * t) - s * w * v, s * (8 + 7 * t) + c * w * v, 2.4 - 1.6 * abs(v) + math.sin(t * 3) * 1.4)
                 for v in (-1, 0, 1)] for t, w in ((0, .5), (.35, 3.6), (.7, 2.8), (1, .2))]
        m.add(grid(rows), "leaf", mottled(LEAF * .85, .14, .3, k), sheet=True, angle=60)
    made.append(m.finish())

    m = Model("bg_tomato")
    m.add(tube([(0, 0, 0), (0, 0, 30)], .7, 6), "wood", WOOD_LIGHT)
    foliage(m, (0, 0, 15), 6.4, 26, 7.4, LEAF, 4, flatten=1.9)
    rng = random.Random(6)
    for k in range(9):
        a, z = k * 2.4, 6 + k * 2.2
        m.add(ball(1.7, (5.4 * math.cos(a), 5.4 * math.sin(a), z), (1, 1, .9), .03, 2, k), "ceramic",
              RED if rng.random() < .7 else linear("#A9A848"), angle=80)
    made.append(m.finish())
    return made


# --- Fondo -------------------------------------------------------------------
def bg_barn():
    """Galpón rojo de techo quebrado; el portón mira a +Y."""
    model = Model("bg_barn")
    w, d, h = 200, 190, 110
    profile = [(-w / 2, 0), (-w / 2, h), (-w * .32, h + 56), (0, h + 84), (w * .32, h + 56), (w / 2, h), (w / 2, 0)]
    count = 26
    # Fondo oscuro detrás de las juntas entre tablas.
    for y in (-1.5, 1.5 - d):
        bm = bmesh.new()
        bm.faces.new([bm.verts.new((x * .995, y, z)) for x, z in profile])
        model.add(bm, "planks", BARN * .4, facing=(0, 1 if y > -9 else -1, 0))
    for face in (0, -d):
        for i in range(count):
            x0, x1 = -w / 2 + w * i / count, -w / 2 + w * (i + 1) / count
            def top(x):
                for (a, za), (b, zb) in zip(profile[1:], profile[2:6]):
                    if a <= x <= b:
                        return za + (zb - za) * (x - a) / (b - a)
                return h
            tone = mottled(BARN * (.88 + .14 * ((i * 7) % 5) / 5), .1, .03, i)
            model.add(grid([[(x0 + .4, face, 0), (x1 - .4, face, 0)], [(x0 + .4, face, top(x0 + .01)),
                                                                       (x1 - .4, face, top(x1 - .01))]]), "planks",
                      tone, facing=(0, 1 if face == 0 else -1, 0))
    for side in (-1, 1):
        model.add(grid([[(side * w / 2, 0, 0), (side * w / 2, -d, 0)], [(side * w / 2, 0, h), (side * w / 2, -d, h)]]),
                  "planks", mottled(BARN * .9, .1, .03), facing=(side, 0, 0))
        for (xa, za), (xb, zb) in (((side * (w / 2 + 9), h - 6), (side * w * .32, h + 58)),
                                   ((side * w * .32, h + 58), (0, h + 87))):
            model.add(grid([[(xa, 12, za), (xa, -d - 12, za)], [(xb, 12, zb), (xb, -d - 12, zb)]]), "steel",
                      ZINC * .8, sheet=True)
            model.add(tube([(xa, 12, za), (xb, 12, zb)], 2.4, 6), "wood", CREAM)
    for side in (-1, 1):
        model.add(box((38, 3, 76), (side * 20, 2, 38)), "planks", BARN * .8, bevel=.4)
        for z in (3, 73):
            model.add(box((38, 2, 5), (side * 20, 4, z)), "wood", CREAM, bevel=.4)
        for x in (side * 3, side * 37):
            model.add(box((5, 2, 76), (x, 4, 38)), "wood", CREAM, bevel=.4)
        for lean in (-1, 1):
            model.add(box((4.4, 1.8, 77), (side * 20, 4, 38), 0, lean * .42), "wood", CREAM, bevel=.4)
    model.add(box((34, 3, 34), (0, 2, 134)), "painted", BLACK * .5)
    for x in (-18, 18):
        model.add(box((4, 3.6, 40), (x, 3, 134)), "wood", CREAM, bevel=.4)
    for z in (115, 153):
        model.add(box((40, 3.6, 4), (0, 3, z)), "wood", CREAM, bevel=.4)
    bale(model, (26, 10, 14), (0, 3, 124), 0, 3)
    return model.finish()


def bg_silo():
    model = Model("bg_silo")
    outline = [(44, 0)]
    for k in range(13):
        outline += [(44, 8 + k * 17), (45.4, 10 + k * 17), (44, 12 + k * 17)]
    outline += [(46, 224), (36, 246), (16, 262), (5, 266), (5, 272), (.001, 273)]
    model.add(lathe(outline, sides=36), "steel", mottled(ZINC, .1, .03), angle=45)
    for x in (-5, 5):
        model.add(tube([(x, 47, 0), (x, 47, 226)], .8, 6), "steel", STEEL)
    for k in range(20):
        model.add(tube([(-5, 47, 6 + k * 11), (5, 47, 6 + k * 11)], .6, 5), "steel", STEEL)
    return model.finish()


def bg_windmill():
    """Molino blanco de aspas; mira a +Y."""
    model = Model("bg_windmill")
    model.add(lathe([(64, 0), (60, 20), (44, 170), (47, 174), (47, 180), (.001, 180)], sides=20), "plaster",
              mottled(linear("#DCD0B8"), .07, .02), angle=30)
    model.add(lathe([(50, 179), (40, 200), (20, 218), (.001, 224)], sides=24), "wood", linear("#7A5240"), angle=40)
    facade_window(model, 0, 52, 110, 18, 26, 1, False)
    model.add(box((26, 6, 46), (0, 60, 23), 0, 0, .1), "wood", WOOD_DARK, bevel=1.0)
    hub = (0, 62, 188)
    model.add(tube([(0, 30, 188), (0, 66, 188)], 5, 12), "wood", WOOD_DARK)
    for k in range(4):
        a = math.pi / 2 * k + .5
        c, s = math.cos(a), math.sin(a)
        model.add(tube([hub, (hub[0] + c * 108, 62, hub[2] + s * 108)], [2.4, 1.2], 8), "wood", WOOD)
        rows = [[(hub[0] + c * r - s * w, 62 + w * .12, hub[2] + s * r + c * w) for w in (1, 9, 18)]
                for r in (22, 50, 80, 106)]
        model.add(grid(rows), "cloth", CREAM, sheet=True)
        for r in range(22, 108, 12):
            model.add(tube([(hub[0] + c * r, 63, hub[2] + s * r), (hub[0] + c * r - s * 18, 65, hub[2] + s * r + c * 18)],
                           .7, 5), "wood", WOOD)
    return model.finish()


def bg_windpump():
    """Molino de agua de chapa, sobre torre de hierro; mira a +Y."""
    model = Model("bg_windpump")
    for x in (-1, 1):
        for y in (-1, 1):
            model.add(tube([(x * 24, y * 24, 0), (x * 4, y * 4, 190)], 1.5, 6), "steel", STEEL)
    for z0, z1 in ((0, 50), (50, 96), (96, 138), (138, 172)):
        r0, r1 = 24 - 20 * z0 / 190, 24 - 20 * z1 / 190
        for a, b in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
            model.add(tube([(a[0] * r0, a[1] * r0, z0), (b[0] * r1, b[1] * r1, z1)], .6, 5), "steel", STEEL)
            model.add(tube([(a[0] * r1, a[1] * r1, z1), (b[0] * r1, b[1] * r1, z1)], .8, 5), "steel", STEEL)
    for k in range(18):
        a = math.tau * k / 18
        c, s = math.cos(a), math.sin(a)
        model.add(grid([[(c * r - s * w, 8 + w * .5, 194 + s * r + c * w) for w in (-half, half)]
                        for r, half in ((9, 1.6), (36, 5.4))]), "steel", ZINC, sheet=True)
    model.add(ring((0, 8, 194), 26, .7, "Y", 6, 48), "steel", STEEL)
    model.add(tube([(0, 10, 194), (0, -34, 194)], 1.2, 8), "steel", STEEL)
    model.add(grid([[(0, -30, 188), (0, -30, 200)], [(0, -56, 182), (0, -56, 206)]]), "painted", RED, sheet=True)
    return model.finish()


def small_models():
    made = [pebble_bit("stone", "#8E8270")]
    m = Model("straw")
    rng = random.Random(1)
    for k in range(5):
        a, l = rng.uniform(0, math.pi), rng.uniform(1.4, 2.8)
        x, y = rng.uniform(-1, 1), rng.uniform(-1, 1)
        m.add(tube([(x - l * math.cos(a), y - l * math.sin(a), .1), (x + l * math.cos(a), y + l * math.sin(a), .16 + k * .08)],
                   .1, 4), "hay", HAY * rng.uniform(.8, 1.2))
    made.append(m.finish())
    return made


def main():
    reset()
    made = [platform_loft(DATA["platforms"][0]), support_bale(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    made += [
        big_tractor(), big_plough(), big_roundbale(), big_balestack(), big_coop(),
        hen("big_hen", linear("#A5623C")), hen("big_hen_white", linear("#DCD5C6")), big_scarecrow(), big_barrel(),
        big_milkcan(), big_trough(), big_crate(), big_wateringcan(), *crops(), rail_fence(), bg_barn(), bg_silo(),
        bg_windmill(), bg_windpump(), neighbor("bg_farmhouse", "#D9CDB4", "#7A5240", 220, 100),
        tree("big_fruittree", 128, 54, 6.0, LEAF, 4, 800, 14.0), tree("bg_tree", 190, 74, 8.0, LEAF * .78, 11, 320, 32.0),
        grove(LEAF * .66), tuft("tuft", 3.2, LEAF, 2, 11, .26, .9), flower("flower_yellow", 6.6, YELLOW, 2),
        flower("flower_white", 6.2, CREAM, 3),
    ]
    made += small_models()
    export(TRACK, made)


main()
