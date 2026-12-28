"""Modelos del Patio con jardín. Las medidas de muebles y saltos salen de
client/content/tracks/backyard/backyard.json.

Uso: blender --background --factory-startup --python art/tracks/backyard/build_props.py -- \
         [--render hoja.png]
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from track_kit import *  # noqa: E402,F403

TRACK = "backyard"
DATA = track_data(TRACK)

WOOD, WOOD_DARK, WOOD_LIGHT = linear("#B98A5E"), linear("#84603F"), linear("#D2AE82")
BRICK, STONE = linear("#B07F68"), linear("#CFC6B4")
LEAF = linear("#6F8F45")
# El color del césped de la pista: las matas salen del suelo sin recortarse.
TURF = linear(DATA["ground"]["color"])
CLAY, CLAY_DARK = linear("#C0704A"), linear("#9A5236")
STEEL, BLACK = linear("#A3A8AB"), linear("#2B2D30")
BLUE, TEAL, RED = linear("#4F86B0"), linear("#4C9C95"), linear("#B4503C")
YELLOW, WHITE, GREEN = linear("#E3B93B"), linear("#EDE9DF"), linear("#5E8A57")
CREAM, VIOLET = linear("#E8DDC4"), linear("#8D6FA8")


# --- Muebles ----------------------------------------------------------------
def platform_table(spec):
    """Mesa larga de jardín, de tablones."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    top, thick = spec["top"] - .1, spec["thickness"]
    y0, y1 = -z1, -z0
    plank_top(model, x0, x1, y0, y1, top, thick, WOOD, width=21.0, gap=.45)
    for y in (y0 + 3.0, y1 - 3.0):
        model.add(box((x1 - x0 - 8, 2.2, 4.5), ((x0 + x1) / 2, y, top - thick - 2.2)), "wood",
                  mottled(WOOD_DARK, .1, .05), bevel=.3)
    for x in (x0 + 3.0, x1 - 3.0):
        model.add(box((2.2, y1 - y0 - 6, 4.5), (x, (y0 + y1) / 2, top - thick - 2.2)), "wood",
                  mottled(WOOD_DARK, .1, .05), bevel=.3)
    height = top - thick
    for x, z, radius in spec["legs"]:
        side = radius * 1.5
        model.add(box((side, side, height), (x, -z, height / 2)), "wood",
                  mottled(WOOD_DARK, .14, .08, x), bevel=1.0)
        model.add(box((side * 1.25, side * 1.25, 1.2), (x, -z, .6)), "steel", STEEL * .6,
                  bevel=.2)
    for x, z, radius in spec["legs"][:3]:
        model.add(box((3.0, y1 - y0 - 24, 4.0), (x, (y0 + y1) / 2, 7.0)), "wood",
                  mottled(WOOD_DARK, .1, .05, x), bevel=.3)
    return model.finish()


def platform_wall(spec):
    """Muro y mesada de ladrillo del parrillero."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    bricks(model, x0, x1, -z1, -z0, 0.0, spec["top"] - .1, BRICK, seed=int(x1 - x0), cap=linear("#A0978A"))
    return model.finish()


def support_pier(spec):
    """Tramo de pilar de ladrillo: se apila hasta la calzada."""
    model = Model("support_" + spec["kind"])
    w, d = spec["size"]
    model.add(box((w - 1.2, d - 1.2, SEGMENT), (0, 0, SEGMENT / 2)), "concrete",
              linear("#B9AF9F"))
    rng = random.Random(3)
    for row in range(2):
        z = SEGMENT / 4 + row * SEGMENT / 2
        for side in (-1, 1):
            if row == 0:
                model.add(box((w - .4, d / 2 - .4, SEGMENT / 2 - .3), (0, side * d / 4, z)),
                          "concrete", BRICK * rng.uniform(.82, 1.12), bevel=.2,
                          segments=1)
            else:
                model.add(box((w / 2 - .4, d - .4, SEGMENT / 2 - .3), (side * w / 4, 0, z)),
                          "concrete", BRICK * rng.uniform(.82, 1.12), bevel=.2,
                          segments=1)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def hose(model, x0, x1, top, half):
    """Manguera tendida en vueltas de lado a lado."""
    radius = top / 2
    count = int(round((x1 - x0) / top))
    step = (x1 - x0) / count
    path = []
    for i in range(count):
        x = x0 + step * (i + .5)
        ys = [-half - .3 + (2 * half + .6) * k / 10 for k in range(11)]
        if i % 2:
            ys.reverse()
        path += [(x, y, radius) for y in ys]
        if i < count - 1:
            end = ys[-1]
            out = 1.3 if end > 0 else -1.3
            path += [(x + step * .2, end + out * .8, radius), (x + step * .5, end + out, radius),
                     (x + step * .8, end + out * .8, radius)]
    # La cola sale de costado, con su pico.
    last = path[-1]
    side = 1 if last[1] > 0 else -1
    tail = [(last[0] + 1.5, last[1] + side * 2.5, radius), (last[0] - 2, last[1] + side * 6, radius),
            (last[0] - 8, last[1] + side * 7, radius)]
    model.add(tube(path + tail, radius, 10), "plastic",
              lambda co: GREEN * (1.15 if int(co.y * 1.3 + co.x * .4) % 5 == 0 else .95), angle=60)
    model.add(tube([tail[-1], (tail[-1][0] - 4, tail[-1][1], radius)], [radius * 1.5, radius], 12),
              "plastic", YELLOW, angle=50)


def tray(model, x0, x1, top, half):
    """Bandeja plástica con agua para los perros."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .6
    model.add(box((length, 2 * half + .6, .2), (mx, 0, .1)), "plastic", BLUE * .8)
    for side in (-1, 1):
        model.add(box((.9, 2 * half + .6, top), (mx + side * (length / 2 - .45), 0, top / 2)),
                  "plastic", BLUE, bevel=.2)
        model.add(box((length - 1.8, .9, top), (mx, side * (half - .15), top / 2)), "plastic",
                  BLUE, bevel=.2)
    rows = [[(x0 + .6 + (x1 - x0 - 1.2) * k / 10, -half + .5 + (2 * half - 1) * i / 20, top - .07)
             for k in range(11)] for i in range(21)]
    model.add(grid(rows), "water", linear("#8FBCC4"), sheet=True)
    for x, y in ((mx - 2, 4.0), (mx + 1.5, -5.0), (mx, -1.0)):
        bm = bmesh.new()
        leaf(bm, (x, y, top - .05), 1.8, x * 2.0, 0.0)
        model.add(bm, "leaf", linear("#B9A23C"), sheet=True)


def soilbag(model, x0, x1, top, half):
    """Bolsa de tierra acostada."""
    rows = []
    for i in range(41):
        y = -half - .2 + (2 * half + .4) * i / 40
        row = [(x0, y, 0.0)]
        for k in range(17):
            x = x0 + (x1 + .3 - x0) * k / 16
            edge = min(1.0, min(x - x0, x1 + .3 - x, half + .2 - abs(y)) / .9)
            wrinkle = noise.noise((x * .7, y * .35, 2.0)) * .12 * (1 - min(1.0, abs(x - (x0 + x1) / 2) / 3))
            row.append((x, y, (top - .06) * (.55 + .45 * math.sqrt(max(0.0, edge))) - abs(wrinkle) * (edge < 1)))
        row.append((x1 + .3, y, 0.0))
        rows.append(row)
    rows.insert(0, [(p[0], p[1], 0.0) for p in rows[0]])
    rows.append([(p[0], p[1], 0.0) for p in rows[-1]])
    model.add(grid(rows), "plastic",
              lambda co: linear("#7A8F52") if abs(co.y) < 6.5 else linear("#5F6E45"), angle=50)
    mx = (x0 + x1) / 2
    model.add(box((x1 - x0 - 3.0, 9.0, .08), (mx, 0, top - .04)), "paper", CREAM)
    for i in range(5):
        bm = bmesh.new()
        leaf(bm, (mx - 2.4 + i * .5, 0, top - .19), 3.0, -1.0 + i * .5, 0.0)
        model.add(bm, "painted", LEAF, sheet=True)


OBSTACLES = {"hose": hose, "tray": tray, "soilbag": soilbag}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_pebble")
    m.add(ball(.7, (0, 0, 0), (1, .9, .8), .35, 2, 4.0), "stone",
          mottled(linear("#9C968C"), .25, 1.4))
    made.append(loose(m))

    m = Model("loose_pot")
    pot(m, 1.4, 2.8, CLAY)
    made.append(loose(m))

    m = Model("loose_shovel")
    m.add(box((1.6, 1.8, .18), (0, -1.2, -.2)), "plastic", RED, bevel=.08)
    for side in (-.75, .75):
        m.add(box((.12, 1.7, .5), (side, -1.2, -.05)), "plastic", RED, bevel=.04)
    m.add(tube([(0, -.4, -.1), (0, 1.4, .05)], .24, 8), "plastic", RED * .85)
    m.add(ring((0, 1.85, .05), .5, .2), "plastic", RED, angle=60)
    made.append(loose(m))

    m = Model("loose_lemon")
    m.add(ball(1.15, (0, 0, 0), (1, 1, .94), .06, 3, 1.0, 4.0), "painted",
          mottled(linear("#E8C92F"), .12, 3.0), angle=60)
    m.add(ball(.22, (0, 0, 1.12), (1, 1, .6), .2, 1), "painted", linear("#8F9A3A"))
    made.append(loose(m))

    m = Model("loose_twig")
    bark = mottled(linear("#8A6744"), .3, 1.5)
    m.add(tube([(0, -2.7, 0), (.08, -1.0, .05), (-.06, .9, -.04), (.05, 2.7, .02)],
               [.3, .28, .24, .14], 7), "bark", bark)
    m.add(tube([(0, -.3, 0), (.2, .5, .12)], [.16, .07], 6), "bark", bark)
    made.append(loose(m))

    m = Model("loose_bucket")
    m.add(lathe([(1.25, -1.7), (1.35, -1.6), (1.75, 1.35), (1.85, 1.45), (1.85, 1.7),
                 (1.6, 1.7), (1.5, 1.4), (1.15, -1.4), (.001, -1.4)]), "plastic", TEAL, angle=50)
    m.add(tube([(-1.8, 0, 1.3), (-1.1, 1.4, 1.55), (0, 1.75, 1.6), (1.1, 1.4, 1.55),
                (1.8, 0, 1.3)], .1, 6), "plastic", YELLOW)
    made.append(loose(m))

    m = Model("loose_ball")
    colors = (RED, WHITE, BLUE, YELLOW, WHITE, GREEN)
    m.add(ball(2.2, (0, 0, 0), detail=4), "plastic",
          lambda co: colors[int((math.atan2(co.y, co.x) / math.tau + 1.0) * 6) % 6]
          if abs(co.z) < 2.0 else WHITE, angle=60)
    made.append(loose(m))

    m = Model("loose_brick")
    m.add(box((4.0, 8.0, 2.2), (0, 0, 0)), "concrete", mottled(BRICK, .2, .5), bevel=.22)
    for y in (-2.2, 0.0, 2.2):
        m.add(box((1.6, 1.2, .04), (0, y, 1.1)), "concrete", BRICK * .45)
    made.append(loose(m))
    return made


# --- Objetos grandes ---------------------------------------------------------
def big_poolwater():
    """Agua de la pileta, aparte: no entra al mapa de luz. El material usa la posición."""
    model = Model("big_poolwater")
    rows = [[(math.cos(math.tau * i / 72) * r, math.sin(math.tau * i / 72) * r, 21.5)
             for i in range(73)] for r in (78.8, 68, 56, 44, 32, 20, 9, .5)]
    model.add(grid(rows), "water", linear("#5FB6C6"), sheet=True, angle=60)
    return model.finish()


def big_pool():
    """Pileta de lona con estructura de caños."""
    model = Model("big_pool")
    canvas = lambda co: BLUE * (1.2 if int(co.z / 4.0) % 2 == 0 and co.z < 22 else .95)
    model.add(lathe([(79, 0), (80, 1.0), (80, 24.5), (78.6, 24.5), (78.6, 2.0), (.001, 2.0)],
                    sides=72), "plastic", canvas, angle=50)
    model.add(ring((0, 0, 25.0), 79.3, 1.6, sides=10, count=72), "plastic", linear("#2F6690"),
              angle=60)
    for i in range(12):
        a = math.tau * i / 12
        model.add(tube([(math.cos(a) * 81.5, math.sin(a) * 81.5, 0),
                        (math.cos(a) * 81.0, math.sin(a) * 81.0, 26.0)], 1.3, 10), "steel",
                  STEEL * 1.1)
        model.add(box((4.0, 4.0, 1.0), (math.cos(a) * 81.5, math.sin(a) * 81.5, .5), a),
                  "plastic", BLACK, bevel=.2)
    model.add(ring((24, -18, 23.0), 12.0, 4.2, sides=12), "plastic",
              lambda co: RED if int((math.atan2(co.y + 18, co.x - 24) + 3.2) / .8) % 2 else WHITE,
              angle=70)
    colors = (YELLOW, WHITE, RED, WHITE, BLUE, WHITE)
    model.add(ball(7.0, (-30, 26, 24.5), detail=3), "plastic",
              lambda co: colors[int((math.atan2(co.y - 26, co.x + 30) / math.tau + 1.0) * 6) % 6],
              angle=70)
    return model.finish()


def big_bbq():
    """Parrilla de ladrillo con chimenea, sobre la mesada."""
    model = Model("big_bbq")
    bricks(model, -28, -20, -13, 13, 0, 16, BRICK, 1, brick_size=(9.0, 3.2))
    bricks(model, 20, 28, -13, 13, 0, 16, BRICK, 2, brick_size=(9.0, 3.2))
    bricks(model, -20, 20, -13, -8, 0, 26, BRICK, 3, brick_size=(9.0, 3.2))
    model.add(box((38, 20, .8), (0, 2, 4.0)), "steel", BLACK, bevel=.2)
    rng = random.Random(5)
    for i in range(70):
        ember = linear("#FF7A2A") if i % 6 == 0 else linear("#3A302C")
        model.add(ball(rng.uniform(1.0, 2.0), (rng.uniform(-17, 17), rng.uniform(-5, 10), 5.2),
                       (1, 1, .6), .4, 1, i), "painted", ember)
    for i in range(19):
        model.add(tube([(-18 + 2 * i, -8, 12.5), (-18 + 2 * i, 11, 12.5)], .3, 6), "steel",
                  STEEL * .55)
    for y in (-7, 10):
        model.add(tube([(-20, y, 12.2), (20, y, 12.2)], .45, 6), "steel", STEEL * .5)
    for x, y in ((-8, 2), (-2, 3), (6, 1)):
        model.add(tube([(x, y - 5, 13.5), (x, y + 5, 13.5)], [1.0, 1.0], 10), "painted",
                  mottled(linear("#8C3F2A"), .3, .6), angle=60)
    model.add(box((60, 30, 2.0), (0, 0, 17.0 + 10.0)), "stone", mottled(STONE, .1, .1), bevel=.4)
    bricks(model, -10, 10, -13, -1, 28, 62, BRICK, 4, cap=STONE, brick_size=(8.0, 3.2))
    return model.finish()


def big_jug():
    model = Model("big_jug")
    model.add(lathe([(6.5, 0), (7.6, .6), (9.0, 8), (8.4, 17), (6.0, 22), (6.8, 27), (7.4, 28),
                     (6.4, 28), (5.6, 26.5), (5.2, 22)]), "ceramic", CREAM, angle=50)
    model.add(tube([(6.4, 0, 25), (11.5, 0, 23), (12.0, 0, 15), (8.6, 0, 9)], 1.3, 10),
              "ceramic", CREAM)
    model.add(lathe([(.001, 23.5), (5.4, 23.5)], sides=32), "water", linear("#E8D35A"))
    for i in range(3):
        a = i * 2.1
        model.add(ring((0, 0, 7.0 + i * 3.5), 9.0, .22, sides=6), "ceramic", BLUE)
    return model.finish()


def big_fruit():
    model = Model("big_fruit")
    model.add(lathe([(8, 0), (9, .5), (10, 2), (17, 5), (20, 9), (20.6, 10), (19.6, 10.2),
                     (16, 6.5), (9, 4), (.001, 3.6)]), "ceramic", TEAL, angle=50)
    rng = random.Random(8)
    fruit = (linear("#E8C92F"), linear("#D9801F"), linear("#B23A2C"), linear("#8FA83C"))
    for i in range(11):
        a, r = i * 2.4, (i % 4) * 3.6
        size = rng.uniform(4.0, 5.2)
        color = fruit[i % 4]
        at = (math.cos(a) * r, math.sin(a) * r, 8.0 + (4.0 if i < 3 else 0.0))
        model.add(ball(size, at, (1, 1, .94), .05, 3, i), "painted", mottled(color, .15, .5),
                  angle=60)
        model.add(tube([(at[0], at[1], at[2] + size * .9), (at[0] + .5, at[1], at[2] + size * 1.2)],
                       .25, 5), "bark", WOOD_DARK)
    return model.finish()


def big_glass():
    model = Model("big_glass")
    model.add(lathe([(3.4, 0), (3.7, .4), (4.6, 13.6), (4.3, 14), (4.0, 13.4), (3.2, 1.4),
                     (.001, 1.4)]), "plastic", linear("#D9605A"), angle=50)
    model.add(lathe([(.001, 10.5), (3.8, 10.5)]), "water", linear("#E8D35A"))
    model.add(tube([(-1.5, 0, 2), (2.4, 0, 16), (3.0, 0, 18.5), (5.6, 0, 19.5)], .5, 8),
              "plastic", WHITE)
    return model.finish()


def big_potplant():
    model = Model("big_potplant")
    pot(model, 10.0, 16.0, CLAY)
    foliage(model, (0, 0, 24), 11.0, 190, 7.0, LEAF, 3)
    rng = random.Random(9)
    for _ in range(16):
        d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), abs(rng.gauss(0, 1)))).normalized()
        model.add(ball(1.7, Vector((0, 0, 24)) + d * 10.5, (1, 1, .7), .5, 1, _), "painted", RED)
    return model.finish()


def big_potsmall():
    model = Model("big_potsmall")
    pot(model, 6.0, 8.5, CLAY_DARK)
    foliage(model, (0, 0, 11), 5.5, 80, 4.2, LEAF * 1.15, 4)
    for i in range(9):
        a = i * 2.4
        model.add(ball(1.0, (math.cos(a) * 4, math.sin(a) * 4, 13.5 + (i % 3)), (1, 1, .6), .4, 1, i),
                  "painted", VIOLET)
    return model.finish()


def big_barrow():
    model = Model("big_barrow")
    rows = []
    for z, sx, sy in ((7, 11, 6), (10, 15, 9), (18, 19, 12), (18.4, 17.8, 11)):
        ring_points = [(-sx, -sy, z), (-sx * .3, -sy, z), (sx * .5, -sy, z), (sx, -sy * .7, z),
                       (sx, sy * .7, z), (sx * .5, sy, z), (-sx * .3, sy, z), (-sx, sy, z),
                       (-sx, -sy, z)]
        rows.append(ring_points)
    model.add(grid(rows), "painted", mottled(linear("#4E7F5A"), .18, .12), bevel=.6)
    model.add(box((26, 13, 1.0), (0, 0, 8.0)), "painted", linear("#3F6849"))
    model.add(ball(10.5, (0, 0, 13.0), (1.55, 1.0, .5), .3, 3, 2.0), "soil", linear("#6A4B34"),
              angle=60)
    model.add(ring((19, 0, 6.0), 4.8, 1.6, "Y", 10, 28), "plastic", BLACK, angle=60)
    model.add(tube([(19, -4, 6), (19, 4, 6)], .8, 8), "steel", STEEL)
    for side in (-1, 1):
        model.add(tube([(19, side * 3.5, 6), (4, side * 8, 9), (-16, side * 9, 11),
                        (-27, side * 9, 15)], .9, 8), "steel", STEEL * .7)
        model.add(tube([(-24, side * 9, 14.2), (-29, side * 9, 15.8)], 1.3, 8), "plastic", BLACK)
        model.add(tube([(-11, side * 8.5, 10), (-13, side * 9.5, .5)], .9, 8), "steel",
                  STEEL * .7)
    return model.finish()


def big_chair():
    model = Model("big_chair")
    for x in (-10, 10):
        for y in (-10, 10):
            model.add(tube([(x * 1.12, y * 1.12, 0), (x, y, 17.5)], [1.0, 1.5], 8), "plastic",
                      WHITE)
    for i in range(6):
        model.add(box((3.2, 23, 1.4), (-9.6 + i * 3.84, 0, 18.2)), "plastic", WHITE, bevel=.4)
    for x in (-10, 10):
        model.add(tube([(x, 10.5, 18), (x * 1.05, 13.0, 30), (x, 14.0, 41)], 1.3, 8), "plastic",
                  WHITE)
        model.add(tube([(x * 1.15, -10, 27), (x * 1.2, 8, 27), (x * 1.05, 12, 29)], 1.1, 8),
                  "plastic", WHITE)
        model.add(tube([(x * 1.12, -9, 18), (x * 1.15, -10, 27)], 1.0, 8), "plastic", WHITE)
    for z, y in ((28, 12.6), (33, 13.3), (38.5, 13.9)):
        model.add(box((21, 1.2, 3.2), (0, y, z)), "plastic", WHITE, bevel=.5)
    model.add(box((19, 19, 2.6), (0, -.5, 20.2)), "cloth", mottled(RED, .1, .2), bevel=1.0)
    return model.finish()


def big_watering():
    model = Model("big_watering")
    tin = mottled(linear("#5B8FA8"), .14, .2)
    model.add(lathe([(6.4, 0), (7.0, .7), (7.0, 13.6), (6.6, 14.4), (6.0, 14.4), (5.8, 13.0),
                     (.001, 13.0)]), "painted", tin, angle=50)
    for z in (1.6, 12.4):
        model.add(ring((0, 0, z), 7.1, .3, sides=6), "steel", STEEL)
    model.add(tube([(5.5, 0, 3.5), (9, 0, 7), (16, 0, 13)], [1.9, 1.3, .9], 12), "painted", tin)
    model.add(tube([(15.5, 0, 12.6), (18.0, 0, 14.8)], [1.0, 2.8], 16), "steel", STEEL)
    model.add(tube([(-6.6, 0, 3), (-11, 0, 6), (-11.5, 0, 12), (-7, 0, 14)], 1.0, 8), "painted",
              tin)
    model.add(tube([(-5, 0, 14), (-3, 0, 17.6), (2, 0, 17.8), (5.5, 0, 14)], 1.0, 8), "painted",
              tin)
    return model.finish()


def big_ball():
    model = Model("big_ball")
    model.add(ball(6.5, (0, 0, 6.5), detail=4), "plastic",
              lambda co: linear("#E5E2D8") if noise.noise(co * .28) < .18 else linear("#2F5B8C"),
              angle=70)
    return model.finish()


def big_sandtoys():
    """Balde, rastrillo y moldes en el arenero."""
    model = Model("big_sandtoys")
    model.add(lathe([(4.6, 0), (6.4, 8.8), (6.8, 9.2), (6.8, 10), (6.1, 10), (4.3, 1.2),
                     (.001, 1.2)]), "plastic", RED, angle=50)
    model.add(tube([(-6.6, 0, 9), (-4, 5.5, 8), (0, 6.8, 7.8), (4, 5.5, 8), (6.6, 0, 9)], .4, 6),
              "plastic", YELLOW)
    model.add(ball(4.6, (0, 0, 6.8), (1, 1, .4), .25, 3, 6.0, 3.0), "sand", linear("#D9C292"))
    model.add(tube([(9, -5, .6), (20, 4, .6)], .65, 8), "plastic", YELLOW)
    model.add(box((2.2, 8.5, 1.3), (20.6, 4.6, .8), -.87), "plastic", YELLOW, bevel=.3)
    for i in range(5):
        offset = -3.2 + i * 1.6
        model.add(tube([(20.9 + offset * .77, 4.9 + offset * -.64, .7),
                        (22.8 + offset * .77, 7.0 + offset * -.64, .3)], [.5, .2], 6),
                  "plastic", YELLOW)
    for x, y, color in ((-10, 5, TEAL), (-9, -8, BLUE), (4, -10, GREEN)):
        model.add(lathe([(3.4, 0), (2.6, 1.8), (1.4, 2.8), (.001, 3.0)], (x, y, 0), 7), "plastic",
                  color, angle=35)
    return model.finish()


def big_hosecoil():
    model = Model("big_hosecoil")
    path = []
    for i in range(5 * 36 + 1):
        a = math.tau * i / 36
        r = 14.5 - (i / 36) * .9 + math.sin(i * .37) * .3
        path.append((math.cos(a) * r, math.sin(a) * r, .8 + (i / 36) * .55))
    path += [(12, -6, 3.0), (18, -10, .8), (30, -9, .8), (38, -14, .8)]
    model.add(tube(path, .8, 8), "plastic", GREEN, angle=60)
    model.add(tube([(38, -14, .8), (43, -16.5, .8)], [1.4, .9], 12), "plastic", YELLOW)
    return model.finish()


def big_mower():
    model = Model("big_mower")
    model.add(box((28, 20, 6), (0, 0, 6.5)), "painted", mottled(RED, .1, .1), bevel=2.0)
    model.add(lathe([(7.0, 9.4), (7.4, 10), (6.6, 14), (4.0, 15.6), (.001, 15.8)], (2, 0, 0)),
              "plastic", BLACK, angle=50)
    model.add(lathe([(2.0, 15.6), (2.2, 17.4), (.001, 17.8)], (2, 0, 0), 20), "plastic", YELLOW)
    for x in (-11, 11):
        for y in (-11, 11):
            model.add(ring((x, y, 4.0), 3.0, 1.2, "Y", 10, 24), "plastic", BLACK, angle=60)
            model.add(tube([(x, y - 1, 4), (x, y + 1, 4)], 1.9, 16), "plastic", WHITE * .8)
    for side in (-1, 1):
        model.add(tube([(-13, side * 8, 8), (-22, side * 8, 22), (-33, side * 8, 34)], .8, 8),
                  "steel", STEEL)
    model.add(tube([(-33, -8, 34), (-33, 8, 34)], 1.3, 10), "plastic", BLACK)
    model.add(box((11, 17, 9), (-19, 0, 11)), "cloth", linear("#4A4E45"), bevel=2.0)
    return model.finish()


# --- Fondo -------------------------------------------------------------------
def gable(model, x0, x1, y0, y1, base, rise, color, overhang=8.0):
    """Techo a dos aguas con cumbrera a lo largo de X."""
    middle = (y0 + y1) / 2
    for side, edge in ((-1, y0), (1, y1)):
        rows = []
        for i in range(13):
            t = i / 12
            y = edge + side * overhang + (middle - edge - side * overhang) * t
            z = base - 3 + (rise + 3) * t
            rows.append([(x0 - overhang + (x1 - x0 + 2 * overhang) * k / 24, y,
                          z + (1.2 if i % 2 else 0)) for k in range(25)])
        model.add(grid(rows), "brick", mottled(color, .2, .05), sheet=True, angle=25)
    for x in (x0, x1):
        bm = bmesh.new()
        bm.faces.new([bm.verts.new(p) for p in ((x, y0, base), (x, y1, base), (x, middle, base + rise))])
        model.add(bm, "plaster", linear("#D9CDB4"))


def window(model, x, y, z, w, h, face=1, lit=False):
    model.add(box((w + 6, 3, h + 6), (x, y, z)), "wood", WHITE * .92, bevel=.6)
    model.add(box((w, 1, h), (x, y + face * 1.4, z)), "glass",
              linear("#FFD089") if lit else linear("#5E7286"))
    model.add(box((2.0, 1.2, h), (x, y + face * 2.0, z)), "wood", WHITE * .9)
    model.add(box((w, 1.2, 2.0), (x, y + face * 2.0, z)), "wood", WHITE * .9)
    model.add(box((w + 14, 7, 3), (x, y + face * 2, z - h / 2 - 4)), "stone", STONE, bevel=.5)


def bg_house():
    """Fachada de la casa: mira hacia +Y (el patio)."""
    model = Model("bg_house")
    wall = mottled(linear("#DCCBA8"), .07, .015)
    model.add(box((640, 40, 150), (0, -10, 75)), "plaster", wall, bevel=1.0)
    bricks(model, -321, 321, 8, 12, 0, 22, BRICK, 11, bevel=0.0)
    gable(model, -320, 320, -30, 10, 150, 62, linear("#A9543C"), 14)
    for x, lit in ((-240, False), (-140, True), (100, False), (240, True)):
        window(model, x, 10.5, 78, 54, 60, 1, lit)
        model.add(box((15, 4, 62), (x - 38, 11.5, 78)), "wood", GREEN * .8, bevel=.4)
        model.add(box((15, 4, 62), (x + 38, 11.5, 78)), "wood", GREEN * .8, bevel=.4)
    model.add(box((60, 3, 100), (-20, 10.5, 50)), "wood", mottled(WOOD_DARK, .15, .05), bevel=.8)
    model.add(box((46, 1, 36), (-20, 12.5, 74)), "glass", linear("#FFD089"))
    model.add(box((74, 6, 108), (-20, 9, 54)), "wood", WHITE * .9, bevel=.6)
    model.add(ball(3, (2, 14, 48), detail=2), "steel", YELLOW)
    model.add(box((110, 26, 4), (-20, 26, 112)), "wood", WOOD_DARK, bevel=.8, angle=40)
    for i in range(10):
        model.add(box((11, 30, 1.6), (-69.5 + i * 11, 26, 116), 0, 0, -.25), "cloth",
                  RED if i % 2 else CREAM, bevel=.3)
    for x in (-315, 318):
        model.add(tube([(x, 14, 0), (x, 14, 146)], 3.0, 10), "steel", STEEL * .8)
    model.add(tube([(-330, 17, 150), (330, 17, 150)], 3.4, 10), "steel", STEEL * .8)
    for x in (-75, 36):
        pot(model, 8.0, 13.0, CLAY, (x, 26, 0))
        foliage(model, (x, 26, 24), 11, 90, 8.0, LEAF, int(x))
    bricks(model, 150, 186, -28, -2, 160, 232, BRICK, 12, cap=STONE, bevel=0.0)
    return model.finish()


def bg_neighbor(name="bg_neighbor", wall="#CDB9A3", roof="#8E5A4A", width=200, height=96):
    model = Model(name)
    half = width / 2
    model.add(box((width, 90, height), (0, 0, height / 2)), "plaster",
              mottled(linear(wall), .06, .02), bevel=1.0)
    gable(model, -half, half, -45, 45, height, 56, linear(roof), 12)
    for face in (-1, 1):
        for x, lit in ((-.6, False), (0, face > 0), (.6, False)):
            window(model, x * half, face * 45.5, height - 40, 30, 34, face, lit)
    return model.finish()


def bg_grove():
    """Arboleda lejana: tres copas y sus troncos en pocas tarjetas grandes."""
    model = Model("bg_grove")
    rng = random.Random(8)
    spots = []
    for x, radius, z in ((-80, 62, 96), (8, 78, 128), (92, 58, 90)):
        model.add(tube([(x, 0, 0), (x, 0, z - radius * .4)], [8.0, 4.0], 8), "bark",
                  linear("#6E543E"))
        spots += clump(rng, (x, 0, z), radius, int(radius * 1.2), .8)
    for x in range(-110, 120, 36):
        spots += clump(rng, (x, 0, 24), 34, 22, .8)
    cards(model, spots, 40.0, LEAF * .62, 9, (0, 0, 60))
    return model.finish()


def bg_shed():
    model = Model("bg_shed")
    for i in range(10):
        x = -27 + i * 6
        for y in (-34, 34):
            model.add(box((5.6, 2.0, 54), (x, y, 27)), "planks",
                      mottled(WOOD * (.85 + .2 * (i % 3) / 3), .12, .1, i), bevel=.3)
    for i in range(11):
        y = -30 + i * 6
        for x in (-29, 29):
            model.add(box((2.0, 5.6, 54), (x, y, 27)), "planks",
                      mottled(WOOD * (.85 + .2 * (i % 3) / 3), .12, .1, i), bevel=.3)
    for side in (-1, 1):
        model.add(box((38, 80, 2.4), (side * 16, 0, 62), 0, side * .46), "painted",
                  mottled(linear("#6F7F6A"), .16, .08), bevel=.5)
    model.add(box((2.0, 30, 44), (30.2, 0, 22)), "wood", WOOD_DARK, bevel=.5)
    model.add(ball(1.6, (31.6, 10, 24), detail=2), "steel", STEEL)
    return model.finish()


def bg_fence():
    """Tramo de cerco de tablas, a lo largo de X."""
    model = Model("bg_fence")
    rng = random.Random(2)
    for i in range(7):
        x = -19.7 + i * 6.57
        height = 34 + rng.uniform(-1.2, 1.2)
        tone = mottled(WOOD_LIGHT * rng.uniform(.8, 1.05), .14, .09, i)
        model.add(box((5.6, 1.6, height - 3), (x, 0, (height - 3) / 2 + 1)), "planks", tone,
                  bevel=.3)
        model.add(box((4.0, 1.6, 4.0), (x, 0, height - 2), 0, math.pi / 4), "planks", tone,
                  bevel=.3)
    for z in (8, 27):
        model.add(box((46, 1.4, 3.2), (0, 1.5, z)), "wood", mottled(WOOD_DARK, .1, .06), bevel=.3)
    model.add(box((4.5, 4.5, 38), (-23, 1.6, 19)), "wood", mottled(WOOD_DARK, .12, .08),
              bevel=.6)
    return model.finish()


def main():
    reset()
    platforms = {item["name"]: item for item in DATA["platforms"]}
    made = [platform_table(platforms["table"]), platform_wall(platforms["wall_west"]),
            platform_wall(platforms["wall_north"]), support_pier(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    made += [build() for build in (
        big_pool, big_bbq, big_jug, big_fruit, big_glass, big_potplant, big_potsmall, big_barrow,
        big_chair, big_watering, big_ball, big_sandtoys, big_hosecoil, big_mower, bg_shed,
        bg_house, bg_neighbor, bg_fence, big_poolwater, bg_grove)]
    made.append(bg_neighbor("bg_neighbor_blue", "#AEBBC2", "#7A4B45", 160, 112))
    made.append(bg_neighbor("bg_neighbor_rose", "#D3AD97", "#5F6670", 240, 80))
    made += [
        tree("big_tree", 170, 74, 7.5, LEAF, 4, 1200, 16.0),
        tree("bg_tree", 190, 82, 8.0, LEAF * .72, 11, 340, 33.0),
        bush("bg_bush", 24, LEAF * .85, 6, 230, 11.0),
        hedge("bg_hedge", 100, 30, 46, LEAF * .68, 21, 190, 15.0),
        tuft("tuft_a", 2.0, TURF, 1, 12, .24, .9),
        tuft("tuft_b", 2.7, TURF * 1.12, 2, 10, .22, .8),
        tuft("tuft_tall", 6.0, TURF * .9, 3, 16, .36, 1.3),
        flower("daisy", 2.6, WHITE, 1, 8),
        flower("flower_red", 7.0, RED, 2),
        flower("flower_violet", 8.0, VIOLET, 3),
    ]
    m = Model("leaf_dry")
    bm = bmesh.new()
    leaf(bm, (-1.2, 0, .08), 2.6, 0, .06, .1)
    m.add(bm, "leaf", mottled(linear("#C79A45"), .3, 1.0), angle=60, sheet=True)
    made.append(m.finish())
    m = Model("stone")
    m.add(ball(1.0, (0, 0, .3), (1, .85, .55), .4, 2, 7.0), "stone",
          mottled(linear("#A8A196"), .25, 1.0))
    made.append(m.finish())
    export(TRACK, made)


main()
