"""Modelos del Camping. Las medidas de muebles y saltos salen de
client/content/tracks/camping/camping.json.

Uso: blender --background --factory-startup --python art/tracks/camping/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from outdoor_kit import *  # noqa: E402,F403

TRACK = "camping"
DATA = track_data(TRACK)

TURF = linear(DATA["ground"]["color"])
PINE, LEAF = linear("#5C7748"), linear("#7A8A48")
CANVAS, CANVAS_DARK = linear("#C79A62"), linear("#8E6A44")
RED, BLUE, GREEN = linear("#A9503C"), linear("#4E7590"), linear("#5F7D55")
YELLOW, ORANGE, CREAM = linear("#D8AE4C"), linear("#C67A40"), linear("#E6DAC0")
GRAPHITE = linear("#4B4E50")


# --- Muebles ----------------------------------------------------------------
def platform_table(spec):
    """Mesa plegable de listones de aluminio y madera, con patas de caño."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top, thick = -z1, -z0, spec["top"] - .1, spec["thickness"]
    plank_top(model, x0, x1, y0, y1, top, 1.4, linear("#A98763"), width=11.0, gap=.5, seed=4)
    for y in (y0 + 2, (y0 + y1) / 2, y1 - 2):
        model.add(box((x1 - x0 - 3, 2.4, thick - 1.2), ((x0 + x1) / 2, y, top - 1.9)), "steel",
                  STEEL, bevel=.2)
    for x, z, radius in spec["legs"]:
        model.add(tube([(x, -z, 0), (x, -z, top - thick)], radius * .55, 14), "steel", STEEL)
        model.add(tube([(x, -z, 0), (x, -z, 2.4)], radius * .8, 14), "plastic", BLACK, bevel=.3)
    for x, *_ in spec["legs"][::2]:
        model.add(tube([(x, y0 + 11, 9), (x, y1 - 11, 9)], 1.2, 10), "steel", STEEL * .8)
        model.add(tube([(x, y0 + 11, 9), (x, y1 - 11, top - 4)], 1.0, 10), "steel", STEEL * .8)
    return model.finish()


def support_log(spec):
    """Rodaja de tronco: se apilan hasta la calzada."""
    model = Model("support_" + spec["kind"])
    radius = spec["size"][0] / 2
    log(model, (0, 0, .03), (0, 0, SEGMENT - .05), radius, 4, 18)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def firewood(model, x0, x1, top, half):
    """Leños atados, atravesados en el camino."""
    count = round((x1 - x0) / top)
    step = (x1 - x0) / count
    radius = top / 2 - .01
    for i in range(count):
        x = x0 + step * (i + .5)
        slide = [.8, -.6, 1.4, -1.1, .3, .9, -.4][i % 7]
        log(model, (x, -half - .8 + slide, radius), (x, half + .9 + slide, radius), radius, i,
            14, "#8A6A50" if i % 2 else "#765A46", .02)
    for y in (-half * .4, half * .4):
        model.add(box((x1 - x0 - .4, .5, .16), ((x0 + x1) / 2, y, top - .07)), "cloth", RED,
                  bevel=.05)


def sleepingbag(model, x0, x1, top, half):
    """Dos aislantes de goma desenrollados y apilados, con sus correas."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .1
    for k, tone in ((0, BLUE), (1, GREEN)):
        tall = top / 2 - .04
        for i in range(3):
            width = (2 * half + .6) / 3
            model.add(box((length - .3 * k, width - .08, tall), (mx, -half - .3 + width * (i + .5),
                                                               top / 2 * k + tall / 2)), "cloth",
                      mottled(tone, .1, .5, i), bevel=.3, segments=3)
    model.add(box((1.1, 2 * half + .8, .1), (mx, 0, top - .05)), "cloth", BLACK * 1.4)
    for y in (-half * .5, 0, half * .5):
        model.add(box((1.8, 1.6, .16), (mx, y, top - .06)), "plastic", ORANGE, bevel=.05)


def trail_map(model, x0, x1, top, half):
    """Guía de senderos cerrada, con su mapa dibujado en la tapa."""
    mx, length, width = (x0 + x1) / 2, x1 - x0 + .1, 2 * half + .4
    model.add(box((length - .3, width - .3, top - .3), (mx, 0, (top - .1) / 2)), "paper", CREAM)
    model.add(box((length, width, .15), (mx, 0, .1)), "paper", GREEN, bevel=.04)
    rows = [[(x0 - .05 + length * i / 10, -width / 2 + width * j / 24, top - .04)
             for i in range(11)] for j in range(25)]

    def chart(co):
        value = noise.fractal(Vector((co.x * .16, co.y * .16, 3.0)), 1.0, 2.0, 3)
        if abs(co.y) > width / 2 - .9:
            return GREEN
        return linear("#C9D2A8") if value > .1 else linear("#E3D8B4") if value > -.25 \
            else linear("#8FB3BF")

    model.add(grid(rows), "paper", chart, sheet=True)
    path = [(mx + math.sin(k * .8) * 2.6, -half * .8 + k * 1.25, top - .02) for k in range(13)]
    for a, b in zip(path[::2], path[1::2]):
        model.add(tube([a, b], .14, 5, flat=.3), "painted", RED)


OBSTACLES = {"firewood": firewood, "sleepingbag": sleepingbag, "map": trail_map}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_marshmallow")
    m.add(lathe([(.9, -1.1), (1.08, -.95), (1.12, 0), (1.08, .95), (.9, 1.1)], sides=28), "cloth",
          lambda co: linear("#F1E9DC").lerp(linear("#A9713F"), max(0, min(.8, (co.z - .5) * 1.1
                                            + noise.noise(co * 1.3) * .6))), bevel=.1, angle=70)
    made.append(loose(m))

    m = Model("loose_pinecone")
    brown = linear("#8A6242")
    m.add(ball(1.0, (0, 0, 0), (.78, .78, 1.15), 0, 3), "bark", brown * .6)
    for ring_index in range(9):
        z = -1.05 + ring_index * .26
        wide = 1.02 * math.sqrt(max(.05, 1 - (z / 1.35) ** 2))
        for k in range(9):
            a = math.tau * (k + ring_index * .5) / 9
            m.add(ball(.3, (math.cos(a) * wide, math.sin(a) * wide, z), (1, 1, .5), .1, 1), "bark",
                  brown * (.85 + .3 * (ring_index % 2)))
    made.append(loose(m))

    m = Model("loose_mug")
    m.add(lathe([(1.2, 0), (1.3, .12), (1.3, 2.4), (1.4, 2.55), (1.24, 2.6), (1.16, 2.4),
                 (1.14, .2), (.001, .2)], sides=32), "ceramic",
          lambda co: BLUE if co.z < 2.3 else CREAM, angle=50)
    m.add(lathe([(.001, 1.9), (1.14, 1.9)], sides=24), "water", linear("#5A3A26"))
    m.add(tube([(1.2, 0, 2.1), (1.95, 0, 1.9), (1.95, 0, .9), (1.2, 0, .6)], .17, 8), "ceramic",
          BLUE)
    made.append(loose(m))

    m = Model("loose_acorn")
    m.add(lathe([(.03, -1.0), (.35, -.8), (.62, -.3), (.62, .2)], sides=20), "wood",
          linear("#B07E45"), angle=70)
    m.add(lathe([(.72, .1), (.78, .3), (.5, .72), (.1, .85), (.08, 1.1)], sides=20), "bark",
          linear("#7A5A3A"), angle=60)
    made.append(loose(m))

    m = Model("loose_battery")
    m.add(tube([(0, 0, -1.9), (0, 0, 1.75)], .68, 24), "painted",
          lambda co: ORANGE if co.z > .8 else GRAPHITE, bevel=.05)
    m.add(tube([(0, 0, .75), (0, 0, .8)], .69, 24), "painted", ORANGE)
    m.add(tube([(0, 0, 1.7), (0, 0, 2.0)], .26, 14), "steel", STEEL)
    made.append(loose(m))

    m = Model("loose_tentpeg")
    m.add(tube([(0, -2.3, 0), (0, 2.0, 0), (.1, 2.3, .15), (.35, 2.4, .3)], [.05, .2, .2, .18], 10),
          "steel", STEEL)
    m.add(ring((-.1, 2.0, 0), .28, .09, "Y", 6, 16), "plastic", ORANGE)
    made.append(loose(m))

    m = Model("loose_pebble")
    m.add(ball(.7, (0, 0, 0), (1, .9, .8), .35, 2, 4.0), "stone",
          mottled(linear("#9C968C"), .25, 1.4))
    made.append(loose(m))
    return made


# --- Objetos grandes ---------------------------------------------------------
def big_tent():
    """Carpa de lona a dos aguas con sobretecho y puerta recogida; la entrada mira a -Y."""
    model = Model("big_tent")
    w, d, h, wall = 66.0, 75.0, 92.0, 22.0
    seams = mottled(CANVAS, .12, .04)

    def cloth(co):
        return seams(co) * (.8 if abs(math.sin(co.y * .1)) < .05 else 1.0)

    def slope(x_side, lift, over, y_over):
        rows = []
        for j in range(13):
            t = j / 12
            sag = -2.4 * math.sin(math.pi * t)
            row = []
            for i in range(17):
                y = -d - y_over + (2 * (d + y_over)) * i / 16
                belly = -1.6 * math.sin(math.pi * i / 16) * (1 - t)
                x = x_side * (w + over) * (1 - t)
                z = wall + lift + (h - wall) * t + sag + belly - over * .5 * (1 - t)
                row.append((x, y, z))
            rows.append(row)
        return rows

    for side in (-1, 1):
        for flip in (1, -1):
            shifted = [[(x, y, z + .3 * flip) for x, y, z in row] for row in slope(side, 1.5, 12, 8)]
            model.add(grid(shifted), "cloth", cloth, angle=80, facing=(side * flip, 0, 1.4 * flip))
        rows = [[(side * w, -d + 2 * d * i / 16, wall * j / 3 + (.4 * math.sin(i) if j == 1 else 0))
                 for i in range(17)] for j in range(4)]
        for flip in (1, -1):
            moved = [[(x + side * flip * .2, y, z) for x, y, z in row] for row in rows]
            model.add(grid(moved), "cloth", CANVAS_DARK, angle=80, facing=(side * flip, 0, 0))
    # Fondo cerrado y piso.
    def gable_sheet(y, face):
        bm = bmesh.new()
        bm.faces.new([bm.verts.new(p) for p in ((-w, y, 0), (w, y, 0), (w, y, wall), (0, y, h),
                                                (-w, y, wall))])
        model.add(bm, "cloth", seams, facing=(0, face, 0))
    gable_sheet(d, 1)
    gable_sheet(d - .4, -1)
    model.add(box((2 * w - 1, 2 * d - 1, .8), (0, 0, .4)), "cloth", GREEN * .8)
    # Frente: dos paños recogidos a los costados.
    for side in (-1, 1):
        rows = []
        for j in range(13):
            t = j / 12
            z = (h - 2) * t
            outer = w if z < wall else w * (1 - (z - wall) / (h - wall))
            inner = outer * min(1.0, .62 + .38 * max(0, 1 - abs(t - .3) * 1.5)) if t < .8 else \
                outer * (1 - (t - .8) * 5) * .7
            rows.append([(side * (inner + (outer - inner) * k / 8), -d + .9 * math.sin(k * 1.8) * (1 - t),
                          z) for k in range(9)])
        for flip in (-1, 1):
            moved = [[(x, y + flip * .15, z) for x, y, z in row] for row in rows]
            model.add(grid(moved), "cloth", seams, angle=80, facing=(0, flip, 0))
        model.add(ring((side * w * .72, -d - 1, 26), 3.0, .7, "X", 6, 16), "cloth", RED)
        # Vientos y estacas.
        for y in (-d - 6, 0, d + 6):
            model.add(tube([(side * (w + 10), y, wall - 4), (side * (w + 30), y * 1.05, .4)], .35, 5),
                      "cloth", CREAM)
            model.add(tube([(side * (w + 31), y * 1.05, 0), (side * (w + 29), y * 1.05, 4)], .7, 8),
                      "steel", STEEL)
    for y in (-d - 3, d + 3):
        model.add(tube([(0, y, 0), (0, y, h + 5)], 1.6, 10), "wood", WOOD_LIGHT)
        model.add(ball(2.2, (0, y, h + 6), detail=2), "wood", WOOD)
    # Bolsa de dormir y almohada adentro.
    model.add(box((36, 88, 6), (-18, 12, 4)), "cloth", mottled(BLUE, .12, .1), bevel=2.6, segments=3)
    model.add(box((28, 18, 7), (-18, 48, 9)), "cloth", CREAM, bevel=3.0, segments=3)
    return model.finish()


def big_dome():
    """Carpa iglú de dos varillas cruzadas con cúpula de otro color; la puerta mira a -Y."""
    model = Model("big_dome")
    r, h = 60.0, 54.0

    def surface(u, v, out=0.0):
        # Planta casi cuadrada: superelipse.
        a = math.tau * u
        c, s = math.cos(a), math.sin(a)
        plan = (abs(c) ** 3.2 + abs(s) ** 3.2) ** (-1 / 3.2)
        k = math.cos(v * math.pi / 2) ** .72
        return ((r + out) * plan * k * c, (r + out) * plan * k * s,
                (h + out) * math.sin(v * math.pi / 2))

    rows = [[surface(i / 72, j / 18 * .995) for i in range(73)] for j in range(19)]

    def panels(co):
        door = co.y < -20 and abs(co.x) < 21 * (1 - (co.z / 46) ** 2) and co.z < 42
        if door:
            return ORANGE * .55
        return ORANGE if co.z < 33 else CREAM * .95

    model.add(grid(rows), "cloth", panels, angle=80, facing=(0, 0, 1))
    for diagonal in (.125, .375):
        path = [surface(diagonal, j / 14 * .999, .5) for j in range(15)]
        back = [surface(diagonal + .5, j / 14 * .999, .5) for j in range(14, -1, -1)]
        model.add(tube(path + back[1:], .8, 8), "steel", GRAPHITE)
    arch = [(21 * math.cos(math.pi * k / 20) * 1.02, 0, 41 * math.sin(math.pi * k / 20) + .4)
            for k in range(21)]
    zipper = []
    for x, _, z in arch:
        v = min(.98, math.asin(min(1.0, z / h)) / (math.pi / 2))
        k = math.cos(v * math.pi / 2) ** .72
        zipper.append((x, -r * k * (1 - (abs(x) / (r * k + .01)) ** 3.2) ** (1 / 3.2) - .6, z))
    model.add(tube(zipper, .5, 6), "plastic", GRAPHITE)
    for a in (.125, .375, .625, .875):
        x, y, _ = surface(a, 0)
        model.add(tube([(x, y, 14), (x * 1.24, y * 1.24, .4)], .3, 5), "cloth", CREAM)
        model.add(tube([(x * 1.25, y * 1.25, 0), (x * 1.22, y * 1.22, 3.4)], .6, 8), "steel", STEEL)
    return model.finish()


def big_fire():
    """Fogón: piedras en ronda, leños en cono, brasas y olla en su trípode."""
    model = Model("big_fire")
    rng = random.Random(12)
    model.add(lathe([(.001, 1.2), (12, .9), (20, .2)], sides=32), "soil", linear("#3A322C"))
    for i in range(13):
        a = math.tau * i / 13
        size = rng.uniform(4.4, 5.8)
        model.add(ball(size, (math.cos(a) * 22, math.sin(a) * 22, size * .45), (1, 1, .75), .4, 3, i),
                  "stone", mottled(linear("#8F887D"), .3, .3, i), angle=70)
    for i in range(7):
        a = math.tau * i / 7 + .2
        log(model, (math.cos(a) * 13, math.sin(a) * 13, 1.6), (math.cos(a) * 1.6, math.sin(a) * 1.6, 17),
            2.0, i, 10, "#5C4536")
    for i in range(46):
        a, r = rng.uniform(0, math.tau), rng.uniform(0, 11)
        model.add(ball(rng.uniform(.8, 1.7), (math.cos(a) * r, math.sin(a) * r, 1.6), (1, 1, .7), .4, 1, i),
                  "glow" if i % 3 == 0 else "bark", linear("#FF7A2A") if i % 3 == 0
                  else linear("#3A302C"))
    # Llamas: lenguas cerradas y retorcidas.
    for i in range(9):
        a = math.tau * i / 9
        r, tall = (0, 21) if i == 0 else (rng.uniform(2.5, 5.5), rng.uniform(9, 16))
        path = [(math.cos(a + t * 1.4) * r * (1 - t * .5), math.sin(a + t * 1.4) * r * (1 - t * .5),
                 2 + tall * t) for t in (k / 7 for k in range(8))]
        radii = [.6 + 2.5 * math.sin(math.pi * (.16 + .8 * k / 7)) * (1 - .55 * k / 7) for k in range(8)]
        radii[-1] = .1
        low, high = linear("#FFC247"), linear("#F0642A")
        model.add(tube(path, radii, 9), "glow", lambda co, t=tall: low.lerp(high, min(1, co.z / t)),
                  angle=80)
    for i in range(3):
        a = math.tau * i / 3 + .5
        model.add(tube([(math.cos(a) * 30, math.sin(a) * 30, 0), (math.cos(a) * -2, math.sin(a) * -2, 58)],
                       1.1, 8), "steel", GRAPHITE)
    model.add(tube([(0, 0, 55), (0, 0, 39)], .4, 6), "steel", STEEL)
    model.add(tube([(-9, 0, 34), (-6, 0, 39), (0, 0, 40), (6, 0, 39), (9, 0, 34)], .5, 6), "steel",
              STEEL)
    model.add(lathe([(6, 23), (8.6, 24.4), (9, 34), (9.6, 34.6), (8.6, 35), (8.2, 33.6), (.001, 32)],
                    sides=28), "steel", GRAPHITE, angle=50)
    return model.finish()


def big_logseat():
    model = Model("big_logseat")
    log(model, (-40, 0, 11.5), (40, 0, 11.5), 9.0, 7, 22)
    for x in (-24, 24):
        log(model, (x, -10, 2.4), (x, 10, 2.4), 2.6, int(x), 10, "#6E5442")
    return model.finish()


def big_logpile():
    """Leña apilada entre dos estacas; los cortes miran a -Y y +Y."""
    model = Model("big_logpile")
    rng = random.Random(9)
    radius = 4.6
    for row in range(4):
        count = 9 - row % 2
        for i in range(count):
            x = -radius * (count - 1) + i * radius * 2
            slide = rng.uniform(-1.6, 1.6)
            z = radius + row * radius * 1.74
            log(model, (x, -20 + slide, z), (x, 20 + slide, z), radius * rng.uniform(.9, .99),
                row * 10 + i, 12, ("#80614A", "#765844", "#8C6E54")[(i + row) % 3], .03)
    for x in (-43, 43):
        for y in (-13, 13):
            model.add(tube([(x, y, 0), (x, y, 38)], 1.6, 9), "bark", WOOD_DARK)
    return model.finish()


def big_stump():
    model = Model("big_stump")
    log(model, (0, 0, 2), (0, 0, 18), 13.0, 5, 26)
    bark = mottled(linear("#80614A"), .3, .2)
    for i in range(6):
        a = math.tau * i / 6 + .3
        model.add(tube([(math.cos(a) * 9, math.sin(a) * 9, 6), (math.cos(a) * 15, math.sin(a) * 15, 2),
                        (math.cos(a) * 21, math.sin(a) * 21, -.6)], [4.4, 3.0, 1.0], 10), "bark", bark,
                  angle=70)
    # Hacha clavada.
    model.add(tube([(2, 0, 20), (16, 0, 34)], [1.0, 1.2], 10), "wood", WOOD_LIGHT)
    model.add(box((2.2, 2.4, 9), (1.6, 0, 20.4), 0, .75), "steel", STEEL, bevel=.5)
    return model.finish()


def big_cooler():
    """Heladera portátil con tapa blanca, manija y herrajes."""
    model = Model("big_cooler")
    model.add(box((62, 35, 26), (0, 0, 14)), "plastic", mottled(RED, .06, .05), bevel=2.0, segments=3)
    model.add(box((64, 37, 3), (0, 0, 27.4)), "plastic", CREAM, bevel=.8)
    model.add(box((64, 37, 7), (0, 0, 32.4)), "plastic", CREAM, bevel=2.2, segments=3)
    model.add(box((46, 24, .8), (0, 0, 35.8)), "plastic", CREAM * .88, bevel=.3)
    for x in (-32.6, 32.6):
        model.add(box((2.4, 15, 5), (x, 0, 21)), "plastic", CREAM * .85, bevel=.8)
    model.add(tube([(-33, 0, 24), (-35, -11, 30), (-35, -19, 38)], .1, 4), "steel", STEEL)
    model.add(box((7, 1.6, 8), (0, -18.4, 28)), "steel", STEEL, bevel=.5)
    model.add(box((30, .5, 9), (0, -17.7, 14)), "painted", CREAM, bevel=.2)
    for k in range(3):
        a = math.pi * k / 3
        model.add(box((7, .7, 1.1), (0, -17.9, 14), 0, a), "painted", BLUE)
    model.add(tube([(26, -17.4, 5), (26, -20, 5)], 1.4, 12), "plastic", CREAM, bevel=.2)
    return model.finish()


def big_basket():
    """Canasta de mimbre con mantel."""
    model = Model("big_basket")
    straw = linear("#B98F57")
    for k in range(8):
        z = 1 + k * 1.75
        grow = 1 + k * .012
        loop = [(math.copysign(min(1, abs(math.cos(a)) * 1.35), math.cos(a)) * 15.5 * grow,
                 math.copysign(min(1, abs(math.sin(a)) * 1.35), math.sin(a)) * 10.5 * grow, z)
                for a in (math.tau * i / 48 for i in range(49))]
        model.add(tube(loop, 1.0, 6), "hay", straw * (1.05 if k % 2 else .85), angle=80)
    model.add(box((29, 19, 1), (0, 0, 1)), "hay", straw * .7)
    model.add(ball(13, (0, 0, 13), (1.15, .75, .3), .3, 3, 3.0, 4.0), "cloth",
              lambda co: RED if (int(co.x / 2 + 40) + int(co.y / 2 + 40)) % 2 else CREAM, angle=80)
    model.add(tube([(0, -11, 13), (0, -10, 22), (0, 0, 27), (0, 10, 22), (0, 11, 13)], 1.0, 8), "hay",
              straw)
    model.add(tube([(6, 2, 16), (15, 4, 21)], 2.2, 12), "hay", linear("#D2A05A"))
    return model.finish()


def big_thermos():
    model = Model("big_thermos")
    model.add(lathe([(5.4, 0), (5.8, .5), (5.8, 17.6), (5.0, 19.4), (4.2, 20)], sides=32), "painted",
              lambda co: GREEN if co.z > 2.2 else GRAPHITE, angle=50)
    model.add(ring((0, 0, 17.8), 5.6, .35), "steel", STEEL)
    model.add(lathe([(4.4, 19.6), (4.5, 25.4), (3.9, 26.2), (.001, 26.2)], sides=32), "steel", STEEL,
              angle=50)
    model.add(tube([(5.6, 0, 15), (9.2, 0, 14), (9.2, 0, 6), (5.6, 0, 5)], .8, 8), "plastic", GRAPHITE)
    return model.finish()


def big_lantern():
    """Farol de querosén encendido."""
    model = Model("big_lantern")
    model.add(lathe([(7, 0), (7.4, .6), (7.2, 4.4), (4.6, 6), (4.6, 7), (.001, 7)], sides=28), "painted",
              RED, angle=50)
    model.add(lathe([(3.6, 7), (5.2, 10.5), (4.6, 15), (3.2, 17)], sides=28), "glow",
              linear("#FFD28A"), angle=80)
    model.add(lathe([(4.6, 17), (4.8, 18), (3.2, 20), (3.4, 21.4), (1.6, 23), (.001, 23)], sides=28),
              "painted", RED, angle=50)
    for y in (-6.4, 6.4):
        model.add(tube([(0, y * .9, 4), (0, y, 11), (0, y * .6, 19)], .6, 8), "steel", STEEL)
    model.add(tube([(0, -6, 19), (0, -7, 27), (0, 0, 33), (0, 7, 27), (0, 6, 19)], .35, 6), "steel",
              STEEL)
    return model.finish()


def big_stove():
    """Cocinilla de dos hornallas con tapa abierta."""
    model = Model("big_stove")
    model.add(box((34, 21, 7), (0, 0, 4)), "painted", mottled(GREEN, .08, .1), bevel=.8)
    model.add(box((34, 1.6, 20), (0, 11.6, 16), 0, 0, -.18), "painted", GREEN * .9, bevel=.6)
    for x in (-8.4, 8.4):
        model.add(ring((x, 0, 8.0), 4.6, .5), "steel", GRAPHITE)
        for a in (0, math.pi / 2):
            model.add(box((13, .7, .7), (x, 0, 9.4), a), "steel", STEEL * .8, bevel=.15)
        model.add(tube([(x, -10, 4), (x, -12.4, 4)], 1.7, 16), "plastic", BLACK, bevel=.3)
    model.add(lathe([(5.6, 9.8), (6.2, 10.4), (6.4, 17), (6.8, 17.4), (6, 17.6), (5.8, 16.4),
                     (.001, 16)], (-8.4, 0, 0), 28), "steel", STEEL, angle=50)
    model.add(tube([(-14.6, 0, 15), (-24, 0, 16.4)], .8, 8), "plastic", BLACK)
    return model.finish()


def big_pan():
    model = Model("big_pan")
    model.add(lathe([(9, 0), (9.6, .3), (12, 3.6), (11.4, 3.8), (8.8, .9), (.001, .8)], sides=40),
              "steel", GRAPHITE, angle=50)
    model.add(tube([(11, 0, 3), (20, 0, 5), (32, 0, 5)], [.9, .8, 1.1], 10), "wood", WOOD_DARK)
    for x, y in ((-3, 2), (3.4, -2.4)):
        model.add(ball(4.0, (x, y, 1.0), (1.1, 1, .12), .3, 3, x), "ceramic", CREAM, angle=80)
        model.add(ball(1.6, (x, y, 1.4), (1, 1, .6), detail=2), "plastic", linear("#E8A92F"))
    return model.finish()


def big_chair():
    """Silla plegable de lona; mira a -Y."""
    model = Model("big_chair")
    for side in (-1, 1):
        x = side * 13
        model.add(tube([(x, -12, 0), (x, 11, 19)], .9, 8), "steel", STEEL)
        model.add(tube([(x, 12, 0), (x, -11, 19)], .9, 8), "steel", STEEL)
        model.add(tube([(x, 10, 17), (x, 15, 40)], .9, 8), "steel", STEEL)
        model.add(box((3.4, 22, 1.6), (x, -1, 27)), "wood", WOOD, bevel=.5)
        model.add(tube([(x, -11, 18), (x, -11, 26.4)], .8, 8), "steel", STEEL)
    rows = [[(-13 + 26 * i / 8, -11 + 22 * j / 8, 18.6 - 2.0 * math.sin(math.pi * i / 8))
             for i in range(9)] for j in range(9)]
    rows += [[(-13 + 26 * i / 8, 10.6 + 5 * j / 8 + 1.4 * math.sin(math.pi * i / 8), 19 + 21 * j / 8)
              for i in range(9)] for j in range(1, 9)]
    stripe = lambda co: BLUE if int(co.x / 4.3 + 40) % 2 else CREAM
    for flip in (1, -1):
        moved = [[(x, y - .15 * flip, z + .15 * flip) for x, y, z in row] for row in rows]
        model.add(grid(moved), "cloth", stripe, angle=80, facing=(0, -flip * .7, flip))
    return model.finish()


def big_backpack():
    """Mochila de montaña con bolsa de dormir arriba; el frente mira a -Y."""
    model = Model("big_backpack")
    model.add(box((24, 14, 30), (0, 0, 16)), "cloth", mottled(BLUE, .12, .1), bevel=3.0, segments=3)
    model.add(box((25, 15.4, 7), (0, 0, 32)), "cloth", mottled(ORANGE, .1, .1), bevel=2.4, segments=3)
    model.add(box((17, 5, 13), (0, -8.4, 11)), "cloth", ORANGE * .9, bevel=1.6, segments=3)
    model.add(tube([(-16, 0, 39.4), (16, 0, 39.4)], 5.2, 22), "cloth", mottled(GREEN, .1, .2), bevel=.8)
    for x in (-8, 8):
        model.add(ring((x, 0, 39.4), 5.3, .5, "X", 6, 24), "cloth", BLACK * 1.4)
        model.add(box((1.8, .6, 24), (x, -7.4, 21)), "cloth", BLACK * 1.4)
        model.add(tube([(x, 7, 30), (x, 12, 22), (x, 8, 6)], 1.3, 8, flat=.6), "cloth", BLACK * 1.4)
    model.add(tube([(14.6, 0, 6), (14.6, 0, 18)], 3.0, 18), "plastic", CREAM, bevel=.6)
    model.add(tube([(14.6, 0, 18), (14.6, 0, 20.4)], 1.8, 16), "plastic", BLACK)
    return model.finish()


def big_canoe():
    """Canoa boca arriba sobre el pasto, con dos remos."""
    model = Model("big_canoe")

    def section(t, out):
        x = -95 + 190 * t
        shape = math.sin(math.pi * min(.995, max(.005, t))) ** .55
        half = (18.5 - out) * shape
        keel = 1.5 + out + 9 * (1 - shape) ** 1.5
        rim = 21 + 7.5 * abs(2 * t - 1) ** 3
        return [(x, half * math.cos(a) * (1.0 if abs(math.cos(a)) < .999 else 1.0),
                 rim - (rim - keel) * math.sin(a) ** .75) for a in (math.pi * k / 16 for k in range(17))]

    outer = [section(i / 40, 0.0) for i in range(41)]
    inner = [section(i / 40, 1.0) for i in range(41)]
    model.add(grid(outer), "painted", mottled(RED, .1, .05), angle=80, facing=(0, 0, -1))
    model.add(grid(inner), "wood", mottled(WOOD_LIGHT, .14, .08), angle=80, facing=(0, 0, 1))
    for end in (0, -1):
        model.add(tube([row[end] for row in outer], .9, 8), "wood", WOOD_DARK)
    for x, wide in ((-48, 26), (0, 35), (48, 26)):
        model.add(box((9, wide, 1.4), (x, 0, 17)), "wood", mottled(WOOD, .1, .1), bevel=.4)
    for i in range(9):
        row = inner[4 + i * 4]
        model.add(tube([(p[0], p[1] * .98, p[2] + .3) for p in row], .5, 6), "wood", WOOD)
    for y, turn in ((-5, .05), (6, -.06)):
        model.add(tube([(-52, y, 18.6), (34, y + turn * 60, 19.4)], .9, 8), "wood", WOOD_LIGHT)
        model.add(box((26, 6.4, .9), (45, y + turn * 66, 19.4), turn), "wood", ORANGE, bevel=.4)
    return model.finish()


def big_boots(name, tone):
    """Par de botas de montaña."""
    model = Model(name)
    for side in (-1, 1):
        x = side * 5.6
        turn = side * .08
        model.add(box((7.4, 21, 1.8), (x, 0, .9), turn), "plastic", BLACK, bevel=.7)
        model.add(ball(4.0, (x - turn * 7, -5.6, 3.6), (.9, 1.45, .8), .04, 3), "cloth",
                  mottled(tone, .16, .5), angle=80)
        model.add(tube([(x, 3.6, 3), (x, 4.2, 9), (x, 4.4, 15)], [4.0, 3.7, 4.1], 18), "cloth",
                  mottled(tone, .16, .5, side), angle=70)
        model.add(ring((x, 4.4, 15), 3.7, .8, sides=8, count=24), "cloth", CREAM * .9)
        model.add(tube([(x, 4.4, 14.2), (x, 4.4, 14.6)], 3.5, 16), "cloth", BLACK * .7)
        for k in range(5):
            model.add(tube([(x - 1.6, -3.4 + k * 1.05, 6.6 + k * 1.5), (x + 1.6, -3.1 + k * 1.05, 6.9 + k * 1.5)],
                           .28, 6), "cloth", CREAM)
    return model.finish()


# --- Fondo -------------------------------------------------------------------
def bg_signpost():
    """Poste con flechas de sendero."""
    model = Model("bg_signpost")
    log(model, (0, 0, 0), (0, 0, 52), 2.6, 3, 12)
    for z, turn, tone, way in ((44, .25, GREEN, 1), (35, -.3, WOOD, -1), (26, .1, YELLOW, 1)):
        bm = bmesh.new()
        shape = [(-12, -3.4), (13, -3.4), (18, 0), (13, 3.4), (-12, 3.4)]
        low = [bm.verts.new((x * way, -1.0, y)) for x, y in shape]
        high = [bm.verts.new((x * way, 1.0, y)) for x, y in shape]
        bm.faces.new(low)
        bm.faces.new(high)
        for i in range(5):
            bm.faces.new((low[i], low[(i + 1) % 5], high[(i + 1) % 5], high[i]))
        bm.transform(Matrix.Translation((0, -3, z)) @ Matrix.Rotation(turn, 4, "Z"))
        model.add(bm, "wood", mottled(tone, .14, .1, z), bevel=.4)
        for x in (-6, -1, 4):
            model.add(box((3, .3, 1.3), (x * way, -4.3 + x * way * turn, z), turn), "painted", CREAM)
    return model.finish()


def bg_cabin():
    """Cabaña de troncos con chimenea; ventanas encendidas."""
    model = Model("bg_cabin")
    for i in range(9):
        z = 6 + i * 11
        for y in (-48, 48):
            model.add(tube([(-104, y, z), (104, y, z)], 5.8, 10), "bark", mottled(WOOD, .2, .05, i))
        for x in (-92, 92):
            model.add(tube([(x, -58, z + 5.5), (x, 58, z + 5.5)], 5.8, 10), "bark",
                      mottled(WOOD * .92, .2, .05, i))
    gable(model, -98, 98, -50, 50, 104, 62, linear("#6E5648"), 16)
    for face in (-1, 1):
        for x in (-56, 0, 56):
            facade_window(model, x, face * 54, 56, 28, 30, face, x != 0)
    bricks(model, 54, 80, -14, 12, 110, 188, linear("#9A8E80"), 5, cap=STONE, bevel=0.0)
    return model.finish()


def small_models():
    made = [dry_leaf("leaf_dry", "#A97B45"), pebble_bit()]
    m = Model("needles")
    bm = bmesh.new()
    for a in (.2, 1.3, 2.6):
        blade(bm, (math.cos(a) * .3, math.sin(a) * .3, .05), a, 1.0, 1.7, .09, 0.0)
    for v in bm.verts:
        v.co.z = min(v.co.z, .12)
    m.add(bm, "leaf", linear("#9A6E42"), sheet=True)
    made.append(m.finish())
    m = Model("mushroom")
    for x, y, size in ((0, 0, 1.0), (1.3, .6, .6)):
        m.add(lathe([(.36 * size, 0), (.3 * size, 1.2 * size), (.26 * size, 1.8 * size)], (x, y, 0), 10),
              "ceramic", CREAM)
        m.add(lathe([(.4 * size, 1.5 * size), (1.2 * size, 1.55 * size), (1.1 * size, 2.0 * size),
                     (.6 * size, 2.5 * size), (.001, 2.65 * size)], (x, y, 0), 16), "ceramic",
              RED if size == 1.0 else ORANGE, angle=60)
    made.append(m.finish())
    return made


def main():
    reset()
    platforms = {item["name"]: item for item in DATA["platforms"]}
    obstacles = [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made = [platform_table(platforms["table"]), support_log(DATA["supports"])] + obstacles
    made += loose_models()
    made += [
        big_tent(), big_dome(), big_fire(), big_logseat(), big_logpile(), big_stump(), big_cooler(),
        big_basket(), big_thermos(), big_lantern(), big_stove(), big_pan(), big_chair(),
        big_backpack(), big_canoe(), big_boots("big_boots", linear("#8A5F3E")),
        big_boots("big_bootsb", BLUE), rock("big_rock", 24, 3, moss=LEAF * .8), bg_signpost(),
        bg_cabin(), rail_fence(),
        pine("big_pine", 190, 56, PINE, 5, 620, 17.0, .36), pine("bg_pine", 220, 58, PINE * .66, 9, 300, 32.0),
        grove(PINE * .6), bush("bg_bush", 24, LEAF * .8, 6, 230, 11.0),
        tuft("tuft_a", 2.0, TURF, 1, 12, .24, .9), tuft("tuft_b", 2.9, TURF * 1.12, 2, 10, .22, .8),
        flower("daisy", 2.6, WHITE, 1, 8),
    ]
    made += small_models()
    export(TRACK, made)


main()
