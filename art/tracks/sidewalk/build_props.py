"""Modelos de la Vereda. Las medidas de muebles y saltos salen de
client/content/tracks/sidewalk/sidewalk.json.

Uso: blender --background --factory-startup --python art/tracks/sidewalk/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from outdoor_kit import *  # noqa: E402,F403

TRACK = "sidewalk"
DATA = track_data(TRACK)

TILE, KERB = linear("#B7AB97"), linear("#A9A9A3")
LEAF, IRON = linear("#6F8F50"), linear("#3E4A46")
RED, BLUE, GREEN = linear("#B0503C"), linear("#4F7C9C"), linear("#5F8560")
YELLOW, CREAM, ORANGE = linear("#D9AE48"), linear("#E8DDC4"), linear("#CB7038")
GLASS, CHROME = linear("#56697A"), linear("#B4B9BC")


# --- Muebles ----------------------------------------------------------------
def platform_sidewalk(spec):
    """Vereda de baldosas con paños de tono distinto y cordón de piedra."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top = -z1, -z0, spec["top"] - .1
    edge = 9.0
    nx, ny = 12, 5
    sx, sy = (x1 - x0) / nx, (y1 - edge - y0) / ny
    rng = random.Random(5)
    for i in range(nx):
        for j in range(ny):
            a, b = x0 + sx * i, y0 + sy * j
            rows = [[(a + sx * u / 3, b + sy * v / 3, top) for u in range(4)] for v in range(4)]
            tone = TILE * rng.uniform(.9, 1.06)
            if (i * 7 + j * 3) % 11 == 0:
                tone = linear("#A58F7B")
            model.add(grid(rows), "tiles", mottled(tone, .09, .03, i + j), sheet=True)
    count = round((x1 - x0) / 38)
    step = (x1 - x0) / count
    for i in range(count):
        x = x0 + step * (i + .5)
        model.add(box((step - .5, edge - .3, spec["top"] + .4), (x, y1 - edge / 2, top - (spec["top"] + .4) / 2)),
                  "stone", mottled(KERB * rng.uniform(.88, 1.06), .14, .12, i), bevel=.8)
    return model.finish()


def platform_planter(spec):
    """Cantero de ladrillo; la tierra de arriba la pone una zona de la pista."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    bricks(model, x0, x1, -z1, -z0, 5.0, spec["top"] - .1, linear("#A9705A"), seed=8,
           cap=linear("#C2B7A2"), brick_size=(16.0, 5.4), bevel=.35)
    return model.finish()


def support_crate(spec):
    """Tramo de cajón de madera: se apilan hasta la calzada."""
    model = Model("support_" + spec["kind"])
    w, d = spec["size"]
    model.add(box((w - 1, d - 1, SEGMENT), (0, 0, SEGMENT / 2)), "wood", WOOD_DARK * .7)
    for side in (-1, 1):
        model.add(box((w, .6, SEGMENT - .7), (0, side * (d / 2 - .3), SEGMENT / 2)), "planks",
                  mottled(WOOD_LIGHT, .16, .3, side), bevel=.12, segments=1)
        model.add(box((.6, d - 1.2, SEGMENT - .7), (side * (w / 2 - .3), 0, SEGMENT / 2)), "planks",
                  mottled(WOOD_LIGHT * .94, .16, .3, side + 3), bevel=.12, segments=1)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def newspaper(model, x0, x1, top, half):
    """Diario doblado, con titulares ilegibles."""
    mx, length, width = (x0 + x1) / 2, x1 - x0 + .1, 2 * half + .6
    for k in range(5):
        z = top * (k + .5) / 5 - .02
        inset = .18 * (k % 2)
        model.add(box((length - inset, width - inset * 2, top / 5 - .03), (mx, 0, z)), "paper",
                  mottled(linear("#D9D5C8") * (1 - .03 * (k % 2)), .06, .4, k), bevel=.08)
    ink = linear("#4A4A48")
    model.add(box((1.5, width * .8, .05), (x0 + 1.6, 0, top - .05)), "painted", ink)
    model.add(box((4.4, width * .36, .05), (mx, -width * .22, top - .05)), "painted", linear("#8C8F8C"))
    for i in range(9):
        model.add(box((.24, width * .36, .05), (x0 + 3.4 + i * .8, width * .22, top - .05)), "painted", ink * 1.6)
    model.add(box((.5, width + .1, .1), (mx + .4, 0, top - .06)), "plastic", RED, bevel=.03)


def pizzabox(model, x0, x1, top, half):
    """Dos cajas de cartón una junto a la otra."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .1
    width = (2 * half + .4) / 2
    kraft = linear("#C09A6C")
    for side in (-1, 1):
        y = side * width / 2
        model.add(box((length, width - .2, top - .35), (mx, y, (top - .35) / 2)), "paper",
                  mottled(kraft, .1, .4, side), bevel=.15)
        model.add(box((length, width - .1, .3), (mx, y, top - .2)), "paper", mottled(kraft * 1.08, .1, .4, side),
                  bevel=.1)
        model.add(lathe([(3.6, 0), (3.6, .05), (.001, .05)], (mx, y, top - .07), 36), "painted", RED)
        model.add(lathe([(2.9, 0), (2.9, .07), (.001, .07)], (mx, y, top - .07), 36), "painted", CREAM)
        model.add(box((.8, width - .2, .05), (mx, y, top - .02)), "painted", RED)


def lumber(model, x0, x1, top, half):
    """Tablas de obra apiladas."""
    rng = random.Random(6)
    layers, count = 2, 4
    step = (x1 - x0) / count
    for k in range(layers):
        for i in range(count):
            slide = rng.uniform(-1.6, 1.6)
            model.add(box((step - .15, 2 * half + 3.4, top / layers - .05),
                          (x0 + step * (i + .5), slide, top / layers * (k + .5) - .01)), "wood",
                      mottled(WOOD_LIGHT * rng.uniform(.82, 1.05), .14, .3, i + k * 5), bevel=.12)
    for y in (-half * .5, 0, half * .5):
        model.add(box((.9, .9, .04), ((x0 + x1) / 2, y, top - .03)), "painted", ORANGE)


OBSTACLES = {"newspaper": newspaper, "pizzabox": pizzabox, "lumber": lumber}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_bottlecap")
    rows = []
    for r, z, wave in ((.001, .6, 0), (.8, .6, 0), (.98, .5, .02), (1.1, .1, .07), (1.12, 0, .08)):
        rows.append([((r + wave * math.cos(21 * a)) * math.cos(a), (r + wave * math.cos(21 * a)) * math.sin(a), z)
                     for a in (math.tau * i / 84 for i in range(85))])
    m.add(grid(rows), "painted", lambda co: CREAM if math.hypot(co.x, co.y) < .55 else RED, angle=60,
          facing=(0, 0, 1))
    m.add(lathe([(.001, .5), (1.0, .4), (1.06, .02)], sides=32), "steel", STEEL)
    made.append(loose(m))

    m = Model("loose_sodacan")
    m.add(lathe([(.95, 0), (1.3, .35), (1.3, 4.3), (1.08, 4.65), (1.08, 4.8), (.98, 4.8), (.95, 4.68),
                 (.001, 4.66)], sides=36), "steel",
          lambda co: STEEL if co.z < .3 or co.z > 4.35 else (CREAM if 1.7 < co.z + .6 * math.sin(
              math.atan2(co.y, co.x) * 2) < 2.6 else BLUE), angle=50)
    m.add(ring((.2, 0, 4.74), .3, .07, sides=6, count=16), "steel", STEEL)
    made.append(loose(m))

    m = Model("loose_coffeecup")
    m.add(lathe([(1.05, 0), (1.1, .1), (1.42, 3.7), (1.42, 3.8)], sides=32), "paper", CREAM, angle=50)
    m.add(lathe([(1.19, 1.1), (1.24, 1.12), (1.37, 2.7), (1.33, 2.72)], sides=32), "paper", linear("#A27A50"),
          angle=50)
    m.add(lathe([(1.5, 3.7), (1.5, 3.85), (1.32, 4.0), (1.28, 4.2), (1.16, 4.2), (1.12, 4.05), (.001, 4.05)],
                sides=32), "plastic", linear("#4B3A30"), angle=50)
    made.append(loose(m))

    m = Model("loose_key")
    brass = linear("#C2A052")
    m.add(ring((0, 1.05, 0), .45, .16, sides=8, count=24), "steel", brass)
    m.add(box((.3, 2.2, .2), (0, -.55, 0)), "steel", brass, bevel=.05)
    for y, w in ((-1.5, .4), (-1.15, .3), (-.8, .42)):
        m.add(box((w, .2, .18), (w / 2, y, 0)), "steel", brass, bevel=.03)
    m.add(tube([(0, 1.05, -.2), (0, 1.05, .24)], .34, 6), "plastic", RED)
    made.append(loose(m))

    m = Model("loose_cone")
    cone_model(m, 1.0 / 4.6)
    made.append(loose(m))

    m = Model("loose_tennisball")
    m.add(ball(1.35, (0, 0, 0), detail=4), "cloth", mottled(linear("#C9CE4A"), .08, 2.5), angle=80)
    made.append(loose(m))

    m = Model("loose_chestnut")
    m.add(ball(.95, (0, 0, 0), (1, 1, .88), .08, 3, 2.0), "ceramic",
          lambda co: linear("#CBB08A") if co.z < -.55 else mottled(linear("#7A3F22"), .2, 1.6)(co), angle=80)
    made.append(loose(m))

    m = Model("loose_pebble")
    m.add(ball(.7, (0, 0, 0), (1, .9, .8), .35, 2, 4.0), "stone", mottled(linear("#9C968C"), .25, 1.4))
    made.append(loose(m))
    return made


def cone_model(model, k=1.0):
    """Cono de tránsito de unas 19 u por k."""
    model.add(box((14 * k, 14 * k, 1.5 * k), (0, 0, .75 * k)), "plastic", BLACK * 1.3, bevel=.4 * k)
    for z0, z1, tone in ((1.5, 7, ORANGE), (7, 10, CREAM), (10, 13.5, ORANGE), (13.5, 15.5, CREAM),
                         (15.5, 19, ORANGE)):
        width = lambda z: 5.4 - (z - 1.5) * .235
        model.add(lathe([(width(z0) * k, z0 * k), (width(z1) * k, z1 * k)], sides=28), "plastic", tone, angle=50)


# --- Calle -------------------------------------------------------------------
def car(name, paint):
    """Auto estacionado, de tres volúmenes y sin marca; mira a +X. 176 u de largo."""
    model = Model(name)
    # Secciones a lo largo: x, media anchura, altura del capó o baúl.
    body = [(-87, 26, 27, 13), (-84, 31, 33, 9), (-70, 34, 36, 8), (-48, 35, 37, 7.5), (0, 35.5, 37, 7.5),
            (36, 35, 36.5, 7.5), (56, 34.5, 34, 8), (78, 32, 30, 9), (86, 28, 25, 11), (88, 24, 21, 14)]
    fine = []
    for a, b in zip(body, body[1:]):
        n = max(1, round((b[0] - a[0]) / 6))
        for i in range(n):
            t = i / n
            fine.append(tuple(p + (q - p) * t for p, q in zip(a, b)))
    fine.append(body[-1])
    wheels = (-54, 54)
    rows = []
    for x, half, high, low in fine:
        arch = low
        for w in wheels:
            if abs(x - w) < 17.5:
                arch = max(arch, 13 + math.sqrt(17.5 ** 2 - (x - w) ** 2) * .78)
        side = [(half * .86, low), (half * .985, max(low + 2, arch)), (half, max((low + high) / 2, arch + 1.4)),
                (half * .985, high - 4.5), (half * .93, high - 1.2), (half * .8, high), (half * .4, high + .8)]
        points = [(x, -y, z) for y, z in side] + [(x, 0, high + 1)] + [(x, y, z) for y, z in reversed(side)]
        rows.append(points)
    model.add(grid(rows), "painted", paint, angle=45, facing=(0, 0, 1))
    for end, way in ((rows[0], -1), (rows[-1], 1)):
        bm = bmesh.new()
        bm.faces.new([bm.verts.new(p) for p in end])
        model.add(bm, "painted", paint * .9, facing=(way, 0, 0))
    model.add(box((168, 58, 4), (0, 0, 10)), "plastic", BLACK)
    # Cabina.
    cabin = [(-58, 29, 37), (-44, 25.5, 55), (-34, 24.5, 57.5), (4, 24.5, 58), (14, 25, 56), (42, 29.5, 37)]
    shell = [[(x, -w, 36), (x, -w * .995, z), (x, -w * .8, z + .8), (x, 0, z + 1.4), (x, w * .8, z + .8),
              (x, w * .995, z), (x, w, 36)] for x, w, z in cabin]
    model.add(grid(shell), "glass", GLASS, angle=40, facing=(0, 0, 1))
    roof = [[(x, y * 1.01, z + .5) for x, y, z in row[1:-1]] for row in shell[1:5]]
    model.add(grid(roof), "painted", paint, angle=50, facing=(0, 0, 1))
    for side in (-1, 1):
        for path in ([cabin[0], cabin[1]], [cabin[5], cabin[4]]):
            model.add(tube([(p[0], side * p[1] * .99, p[2]) for p in path], 1.6, 8), "painted", paint)
        model.add(tube([(-8, side * 29.6, 37), (-7, side * 25.1, 57)], 1.7, 8), "painted", paint)
        for x in (-30, -6, 22):
            model.add(box((.35, .5, 22), (x, side * 35.4, 24)), "plastic", BLACK)
        for x in (-22, 4):
            model.add(box((7, 1.2, 1.6), (x, side * 35.8, 31)), "steel", CHROME, bevel=.4)
        model.add(box((5, 8, 5.4), (27, side * 36, 40)), "painted", paint, bevel=1.4)
        model.add(box((112, 1.0, 1.6), (0, side * 35.4, 20)), "plastic", BLACK * 1.3, bevel=.3)
        for x in wheels:
            y = side * 29.5
            model.add(ring((x, y, 13), 9.6, 3.5, "Y", 14, 40), "plastic", BLACK, angle=80)
            model.add(tube([(x, y - 3.8, 13), (x, y + 3.8, 13)], 8.6, 32), "steel", CHROME * .8, bevel=.6)
            for k in range(5):
                a = math.tau * k / 5
                model.add(tube([(x + 5.2 * math.cos(a), y + side * 3.6, 13 + 5.2 * math.sin(a)),
                                (x + 5.2 * math.cos(a), y + side * 4.0, 13 + 5.2 * math.sin(a))], 1.5, 14),
                          "plastic", BLACK)
        model.add(ball(4.4, (83.4, side * 22, 24), (.55, 1.1, .8), detail=3), "ceramic", CREAM * 1.1, angle=80)
        model.add(box((2.2, 9, 6), (-86.4, side * 21, 26)), "plastic", RED, bevel=.7)
    for x, w in ((88, 50), (-88, 52)):
        model.add(box((5, w, 6), (x, 0, 14.6)), "plastic", BLACK * 1.6, bevel=1.6)
        model.add(box((.6, 20, 5), (x + (2.6 if x > 0 else -2.6), 0, 15.6)), "painted", CREAM, bevel=.3)
    model.add(box((1.6, 30, 5), (88.4, 0, 21.4)), "plastic", BLACK, bevel=.5)
    return model.finish()


def big_scooter():
    """Monopatín de dos ruedas parado en su pie; mira a +X."""
    model = Model("big_scooter")
    for x in (-26, 28):
        model.add(ring((x, 0, 5.4), 3.9, 1.5, "Y", 10, 28), "plastic", BLACK, angle=80)
        model.add(tube([(x, -1.4, 5.4), (x, 1.4, 5.4)], 3.0, 20), "plastic", CREAM)
    model.add(box((42, 9.4, 2.2), (-4, 0, 6.4)), "painted", BLUE, bevel=.7)
    model.add(box((34, 8, .5), (-4, 0, 7.7)), "plastic", BLACK)
    model.add(tube([(17, 0, 6.6), (24, 0, 11)], 1.6, 10), "painted", BLUE)
    model.add(tube([(28, 0, 6), (24, 0, 14), (18, 0, 43)], 1.3, 12), "steel", STEEL)
    model.add(tube([(18, -10, 43.6), (18, 10, 43.6)], .9, 10), "steel", STEEL)
    for y in (-10, 10):
        model.add(tube([(18, y - 3 * (y > 0) , 43.6), (18, y + 3 * (y < 0), 43.6)], 1.4, 12), "plastic", RED)
    model.add(tube([(-8, 4, 5.4), (-10, 9, .4)], .6, 8), "steel", STEEL)
    return model.finish()


def big_barrier():
    """Valla de obra con franjas."""
    model = Model("big_barrier")
    for z in (14, 26):
        for i in range(8):
            model.add(box((8, 1.8, 7), (-28 + i * 8, 0, z)), "painted", ORANGE if i % 2 else CREAM)
    for x in (-24, 24):
        for y in (-7, 7):
            model.add(tube([(x, y, 0), (x, 0, 31)], 1.1, 8), "steel", STEEL)
        model.add(ball(2.6, (x, 0, 33), detail=2), "glow", linear("#FFB347"))
    return model.finish()


def big_manhole():
    """Tapa de hierro con dibujo de rombos."""
    model = Model("big_manhole")
    iron = linear("#6A6864")
    model.add(lathe([(14, 0), (14, .25), (12.8, .25), (12.7, .1), (.001, .1)], sides=48), "steel", iron, angle=40)
    for i in range(-5, 6):
        for j in range(-5, 6):
            x, y = i * 2.2 + (j % 2) * 1.1, j * 2.1
            if math.hypot(x, y) < 11.6:
                model.add(box((1.4, 1.4, .2), (x, y, .16), math.pi / 4), "steel", iron * 1.15)
    return model.finish()


def big_drain():
    """Boca de tormenta junto al cordón."""
    model = Model("big_drain")
    model.add(box((32, 12, .3), (0, 0, .1)), "steel", linear("#5E5C58"), bevel=.1)
    for i in range(10):
        model.add(box((1.7, 9.4, .1), (-13.5 + i * 3, 0, .24)), "painted", BLACK * .4)
    return model.finish()


# --- Vereda ------------------------------------------------------------------
def big_hydrant():
    model = Model("big_hydrant")
    red = mottled(RED, .1, .3)
    model.add(lathe([(8, 0), (8, 1.6), (5.6, 2), (5.4, 19), (6.6, 19.6), (6.6, 21.4), (5.6, 22), (4.6, 26),
                     (2.2, 28.4), (1.4, 28.6), (1.4, 30.4), (.001, 30.4)], sides=28), "painted", red, angle=45)
    for a in (0, math.pi / 2, math.pi):
        c, s = math.cos(a), math.sin(a)
        model.add(tube([(c * 4, s * 4, 14), (c * 9, s * 9, 14)], 2.7, 18), "painted", red, bevel=.3)
        model.add(tube([(c * 9, s * 9, 14), (c * 10.2, s * 10.2, 14)], 3.2, 6), "painted", CREAM, bevel=.3)
    for i in range(8):
        a = math.tau * i / 8
        model.add(tube([(math.cos(a) * 6.9, math.sin(a) * 6.9, 1.4), (math.cos(a) * 6.9, math.sin(a) * 6.9, 2.4)],
                       .7, 6), "steel", STEEL)
    return model.finish()


def big_mailbox():
    """Buzón de chapa sobre patas; el frente mira a -Y."""
    model = Model("big_mailbox")
    tone = mottled(BLUE, .08, .1)
    model.add(box((24, 22, 28), (0, 0, 22)), "painted", tone, bevel=1.0)
    rows = [[(-12, 11 * math.cos(a), 36 + 9 * math.sin(a)), (12, 11 * math.cos(a), 36 + 9 * math.sin(a))]
            for a in (math.pi * k / 16 for k in range(17))]
    model.add(grid(rows), "painted", tone, angle=50, facing=(0, 0, 1))
    for x in (-12, 12):
        bm = bmesh.new()
        bm.faces.new([bm.verts.new((x, y, z)) for _, y, z in [r[0] for r in rows]])
        model.add(bm, "painted", BLUE, facing=(x, 0, 0))
    model.add(box((17, 1.4, 5), (0, -10.6, 38), 0, 0, -.4), "steel", STEEL, bevel=.4)
    model.add(box((12, .5, 7), (0, -11.1, 25)), "painted", CREAM, bevel=.1)
    for x in (-9, 9):
        for y in (-8, 8):
            model.add(box((2.4, 2.4, 9), (x, y, 4.5)), "steel", IRON, bevel=.3)
    return model.finish()


def big_bin():
    """Cesto de residuos con tapa."""
    model = Model("big_bin")
    model.add(lathe([(8, 0), (8.4, 1), (9.4, 23), (9.4, 24)], sides=28), "painted", mottled(GREEN, .1, .2), angle=50)
    model.add(lathe([(10, 23.6), (10, 25), (8, 29), (4, 31), (.001, 31.4)], sides=28), "painted", GREEN * .8, angle=50)
    model.add(box((10, 1.6, 4), (0, -8.4, 27), 0, 0, -.5), "plastic", BLACK, bevel=.4)
    for z in (7, 17):
        model.add(ring((0, 0, z), 8.7 + z * .03, .35), "steel", STEEL)
    return model.finish()


def big_cafetable():
    model = Model("big_cafetable")
    model.add(lathe([(16, 26.4), (16.4, 27), (16, 27.6), (.001, 27.6)], sides=44), "stone", mottled(CREAM, .12, .3),
              angle=50)
    model.add(tube([(0, 0, 2), (0, 0, 26.4)], 1.4, 12), "steel", IRON)
    for i in range(3):
        a = math.tau * i / 3
        model.add(tube([(0, 0, 6), (math.cos(a) * 7, math.sin(a) * 7, 4), (math.cos(a) * 11, math.sin(a) * 11, .8)],
                       [1.2, 1.1, 1.4], 8), "steel", IRON)
    for x, y, tone in ((-6, 3, BLUE), (6, -4, RED)):
        model.add(lathe([(2.6, 27.6), (3.6, 28.2), (3.6, 28.4), (.001, 28)], (x, y, 0), 24), "ceramic", WHITE)
        model.add(lathe([(1.2, 28), (1.9, 30.6), (1.7, 30.6), (1.1, 28.6), (.001, 28.6)], (x, y, 0), 24), "ceramic",
                  tone, angle=50)
        model.add(lathe([(.001, 30.1), (1.66, 30.1)], (x, y, 0), 20), "water", linear("#5A3A26"))
    return model.finish()


def big_cafechair():
    """Silla de café de hierro y listones; mira a -Y."""
    model = Model("big_cafechair")
    for x in (-8, 8):
        model.add(tube([(x * 1.1, -9, 0), (x, -8, 18)], .8, 8), "steel", IRON)
        model.add(tube([(x * 1.1, 10, 0), (x, 8, 18), (x * .95, 10.5, 39)], .8, 8), "steel", IRON)
    for i in range(6):
        model.add(box((18, 2.4, 1), (0, -7.5 + i * 3, 18.6)), "wood", mottled(GREEN, .1, .2, i), bevel=.3)
    for z in (28, 32.5, 37):
        model.add(box((16.6, .9, 3), (0, 9.4 + (z - 28) * .1, z)), "wood", mottled(GREEN, .1, .2, z), bevel=.3)
    return model.finish()


def big_umbrella():
    """Sombrilla de gajos sobre la mesa."""
    model = Model("big_umbrella")
    model.add(tube([(0, 0, 0), (0, 0, 92)], 1.0, 10), "steel", STEEL)
    for i in range(8):
        rows = [[(math.cos(math.tau * (i + k / 6) / 8) * r * (1 - .05 * math.sin(math.pi * k / 6)),
                  math.sin(math.tau * (i + k / 6) / 8) * r * (1 - .05 * math.sin(math.pi * k / 6)),
                  z) for k in range(7)] for r, z in ((42, 66), (42, 71), (30, 79), (15, 86), (.5, 90))]
        model.add(grid(rows), "cloth", RED if i % 2 else CREAM, angle=50, sheet=True)
    model.add(ball(1.8, (0, 0, 93), detail=2), "wood", WOOD)
    return model.finish()


def big_board():
    """Pizarra de vereda en caballete, con un dibujo de tiza."""
    model = Model("big_board")
    for side in (-1, 1):
        model.add(box((25, 1.4, 33), (0, side * 4.6, 16), 0, 0, side * .27), "wood", mottled(WOOD, .1, .1), bevel=.5)
        model.add(box((20.6, .4, 26), (0, side * 5.5, 17), 0, 0, side * .27), "painted", linear("#38463F"))
    chalk = linear("#DDE0D4")
    cup = [(-5, 14), (-4, 9), (4, 9), (5, 14), (-5, 14)]
    front = lambda x, z: (x, -5.9 + (z - 17) * .277, z)
    model.add(tube([front(x, z + 3) for x, z in cup], .35, 5), "painted", chalk)
    model.add(tube([front(5, 16), front(8, 15), front(7, 13), front(4.6, 13)], .3, 5), "painted", chalk)
    for x in (-2, 0, 2):
        model.add(tube([front(x, 19), front(x + .8, 20.6), front(x, 22), front(x + .8, 23.6)], .26, 5), "painted", chalk)
    model.add(tube([front(-7, 27), front(7, 27)], .3, 5), "painted", YELLOW)
    return model.finish()


def big_skateboard():
    model = Model("big_skateboard")
    rows = []
    for i in range(25):
        x = -17 + 34 * i / 24
        half = 4.4 * min(1, math.sqrt(max(0.02, 1 - (abs(x) / 17.05) ** 6)))
        lift = max(0, (abs(x) - 11.5)) ** 1.5 * .28
        rows.append([(x, -half + 2 * half * j / 6, 4.4 + lift + .25 * abs(j - 3) / 3) for j in range(7)])
    model.add(grid(rows), "plastic", BLACK * 1.3, sheet=True, angle=60)
    model.add(grid([[(x, y, z - .5) for x, y, z in row] for row in rows]), "painted", ORANGE, angle=60,
              facing=(0, 0, -1))
    model.add(tube([(r[0][0], r[0][1], r[0][2] - .25) for r in rows], .3, 6), "wood", WOOD_LIGHT)
    model.add(tube([(r[-1][0], r[-1][1], r[-1][2] - .25) for r in rows], .3, 6), "wood", WOOD_LIGHT)
    for x in (-9.5, 9.5):
        model.add(box((3, 3, 1.6), (x, 0, 3.4)), "steel", STEEL, bevel=.3)
        model.add(tube([(x, -3.6, 1.6), (x, 3.6, 1.6)], .5, 8), "steel", STEEL)
        for y in (-3.4, 3.4):
            model.add(tube([(x, y - .9, 1.6), (x, y + .9, 1.6)], 1.6, 20), "plastic", CREAM, bevel=.3)
    return model.finish()


def big_hopscotch():
    """Rayuela dibujada con tiza."""
    model = Model("big_hopscotch")
    tones = (CREAM, linear("#D9A7A0"), linear("#9DB9C9"), linear("#D9C985"))

    def square(cx, cy, tone, s=9.0):
        p = [(cx - s, cy - s), (cx + s, cy - s), (cx + s, cy + s), (cx - s, cy + s), (cx - s, cy - s)]
        for a, b in zip(p, p[1:]):
            model.add(box((math.dist(a, b) + .8, .9, .06), ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, .03),
                          math.atan2(b[1] - a[1], b[0] - a[0])), "paper", mottled(tone, .3, 1.5))
        model.add(box((1.0, 7, .06), (cx, cy, .03)), "paper", mottled(tone, .3, 1.5))

    for i, (x, y) in enumerate(((-60, 0), (-42, 0), (-24, -9), (-24, 9), (-6, 0), (12, -9), (12, 9), (30, 0))):
        square(x, y, tones[i % 4])
    arc_points = [(39 + 11 * math.sin(a), -11 * math.cos(a), .04) for a in (math.pi * k / 16 for k in range(17))]
    model.add(tube(arc_points, .45, 4, flat=.1), "paper", CREAM)
    return model.finish()


def big_potplant():
    model = Model("big_potplant")
    pot(model, 11.0, 19.0, linear("#8C8F88"))
    foliage(model, (0, 0, 29), 13.0, 210, 7.6, LEAF, 3)
    rng = random.Random(9)
    for k in range(14):
        d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), abs(rng.gauss(0, 1)))).normalized()
        model.add(ball(1.8, Vector((0, 0, 29)) + d * 12.5, (1, 1, .7), .5, 1, k), "painted", YELLOW)
    return model.finish()


def big_crates():
    """Cajones de fruta del almacén."""
    model = Model("big_crates")
    rng = random.Random(11)
    fruit = (linear("#C4452F"), linear("#D9902F"), linear("#8FA83C"))
    for i, (x, z) in enumerate(((-19, 0), (0, 0), (19, 0), (-9.5, 12), (9.5, 12))):
        for side in (-1, 1):
            for k in range(2):
                model.add(box((18, .8, 4), (x, side * 12, z + 3 + k * 4.8)), "planks",
                          mottled(WOOD_LIGHT, .14, .2, i + k), bevel=.15, segments=1)
            model.add(box((.8, 24, 9.6), (x + side * 8.6, 0, z + 5.2)), "planks", mottled(WOOD_LIGHT * .9, .14, .2, i),
                      bevel=.15, segments=1)
        model.add(box((17, 23, 1), (x, 0, z + .8)), "planks", WOOD)
        if i > 2 or i in (0, 2):
            for k in range(20):
                at = (x - 6.4 + (k % 4) * 4.2, -9 + (k // 4) * 4.5, z + 8.6 + rng.uniform(-.4, .5))
                model.add(ball(2.3, at, (1, 1, .95), .05, 2, k), "painted", fruit[i % 3] * rng.uniform(.85, 1.1),
                          angle=80)
    return model.finish()


# --- Fondo -------------------------------------------------------------------
def shopfront(name, width, wall, trim, awning, seed=0):
    """Frente de local con vidriera, puerta y toldo; mira a +Y."""
    model = Model(name)
    height = 210
    model.add(box((width, 40, height), (0, -20, height / 2)), "plaster", mottled(linear(wall), .06, .015), bevel=1.0)
    model.add(box((width, 3, 12), (0, 1, 6)), "stone", mottled(STONE * .7, .12, .06), bevel=.4)
    span = width - 90
    model.add(box((span, 2.4, 66), (-32, .8, 50)), "wood", linear(trim), bevel=.8)
    for k in range(3):
        x = -32 - span / 2 + span * (k + .5) / 3
        model.add(box((span / 3 - 7, 1.4, 54), (x, 1.8, 50)), "glass", linear("#6B7F88"))
        for j in range(3):
            tall = 9 + (j * 5 + k * 3 + seed) % 9
            model.add(box((8, .6, tall), (x - 14 + j * 14, 2.4, 25 + tall / 2)), "painted",
                      (RED, YELLOW, BLUE, GREEN, CREAM)[(j + k * 2 + seed) % 5], bevel=.1)
    x = width / 2 - 28
    model.add(box((40, 3, 84), (x, 1.2, 42)), "wood", linear(trim) * .85, bevel=.6)
    model.add(box((26, 1.4, 44), (x, 2.8, 56)), "glass", linear("#FFD9A0"))
    model.add(ball(2.2, (x - 15, 5, 40), detail=2), "steel", YELLOW)
    stripes = max(6, round(width / 16))
    for i in range(stripes):
        w = (width - 14) / stripes
        cx = -width / 2 + 7 + w * (i + .5)
        tone = linear(awning) if i % 2 else CREAM
        model.add(box((w, 36, 1.2), (cx, 17, 97), 0, 0, -.34), "cloth", tone)
        model.add(box((w - .4, .8, 7), (cx, 34, 87.6)), "cloth", tone, bevel=.2)
    model.add(box((width * .55, 3, 15), (-20, 2, 118)), "wood", linear(trim), bevel=1.0)
    for i in range(7):
        model.add(box((width * .035, .8, 7), (-20 - width * .18 + i * width * .06, 4, 118)), "painted", CREAM, bevel=.2)
    for k in range(max(2, round(width / 80))):
        n = max(2, round(width / 80))
        facade_window(model, -width / 2 + width * (k + .5) / n, .8, 165, 36, 48, 1, (k + seed) % 3 == 0)
    model.add(box((width + 6, 10, 8), (0, 2, height)), "stone", mottled(STONE, .1, .05), bevel=1.5)
    return model.finish()


def building(name, wall, width, height, seed=0):
    """Edificio de la vereda de enfrente; mira a +Y."""
    model = Model(name)
    model.add(box((width, 120, height), (0, -60, height / 2)), "brick" if seed % 2 else "plaster",
              mottled(linear(wall), .08, .01), bevel=1.0)
    columns, floors = max(3, round(width / 66)), round((height - 80) / 78)
    for i in range(columns):
        x = -width / 2 + width * (i + .5) / columns
        for j in range(floors):
            facade_window(model, x, .8, 118 + j * 78, 34, 46, 1, (i * 3 + j * 5 + seed) % 7 == 0)
        model.add(box((width / columns - 12, 2, 62), (x, 1, 36)), "wood", (GREEN, BLUE, RED)[(i + seed) % 3] * .7,
                  bevel=.8)
        model.add(box((width / columns - 22, 1.4, 44), (x, 2.4, 38)), "glass", linear("#66777F"))
    for z in (78, height):
        model.add(box((width + 8, 12, 7), (0, 1, z)), "stone", mottled(STONE, .1, .04), bevel=1.2)
    return model.finish()


def bg_kerb():
    """Vereda de enfrente: una franja con su cordón, a lo largo de X."""
    model = Model("bg_kerb")
    model.add(box((2800, 130, 6), (0, 66, 3)), "tiles", mottled(TILE * .92, .1, .01))
    for i in range(46):
        model.add(box((60, 9, 7), (-1350 + i * 60.6, -2, 3.4)), "stone", mottled(KERB, .12, .05, i), bevel=.6,
                  segments=1)
    return model.finish()


def bg_bollard():
    """Bolardo con cadena: cierra el borde de la pista."""
    model = Model("bg_bollard")
    model.add(lathe([(4.4, 0), (4.4, 2), (3.4, 3), (3.2, 24), (4.0, 25), (3.8, 28), (2, 30.4), (.001, 31)], sides=18),
              "steel", IRON, angle=45)
    for z in (18, 21):
        model.add(ring((0, 0, z), 3.3, .5, sides=6, count=18), "painted", CREAM)
    sag = [(30 * k / 12, 0, 22 - 7 * math.sin(math.pi * k / 12)) for k in range(13)]
    model.add(tube(sag, .9, 6), "steel", STEEL * .8)
    return model.finish()


def bg_signpole():
    """Señal de estacionamiento inventada: flecha y disco."""
    model = Model("bg_signpole")
    model.add(tube([(0, 0, 0), (0, 0, 104)], 1.3, 10), "steel", STEEL)
    model.add(tube([(0, -1.4, 92), (0, -2.4, 92)], 12, 36), "painted", BLUE, bevel=.2)
    model.add(ring((0, -2.4, 92), 11, .8, "Y", 6, 40), "painted", CREAM)
    model.add(box((11, .5, 3), (-1, -2.8, 92)), "painted", CREAM)
    for sign in (-1, 1):
        model.add(box((8, .5, 3), (4, -2.8, 92 + sign * 2), 0, sign * .75), "painted", CREAM)
    return model.finish()


def small_models():
    made = [dry_leaf(), pebble_bit("stone", "#8F8D88")]
    m = Model("gum")
    m.add(lathe([(.7, 0), (.6, .08), (.001, .1)], sides=10), "plastic", linear("#6E6A66"))
    made.append(m.finish())
    m = Model("ticket")
    m.add(grid([[(-1.1 + .55 * i, -.7, .05 + .12 * (i % 2)), (-1.1 + .55 * i, .7, .05 + .12 * (i % 2))]
                for i in range(5)]), "paper", CREAM, sheet=True, angle=20)
    made.append(m.finish())
    return made


def main():
    reset()
    platforms = {item["name"]: item for item in DATA["platforms"]}
    made = [platform_sidewalk(platforms["sidewalk"]), platform_planter(platforms["planter"]),
            support_crate(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    m = Model("big_cone")
    cone_model(m)
    made.append(m.finish())
    made += [
        car("big_car", mottled(RED, .04, .02)(Vector())), car("big_car_b", linear("#8FA7AE")), big_scooter(),
        big_barrier(), big_manhole(), big_drain(), big_hydrant(), big_mailbox(), big_bin(), big_cafetable(),
        big_cafechair(), big_umbrella(), big_board(), bicycle("big_bike", BLUE), big_skateboard(), big_hopscotch(),
        big_potplant(), big_crates(), bench("big_bench", 68), street_lamp("big_lamp"),
        shopfront("bg_shop", 360, "#CDB79C", "#4F6B5C", "#A9503C", 0),
        shopfront("bg_shop_b", 330, "#B9BDB4", "#6B4A3A", "#4F7C9C", 2),
        shopfront("bg_shop_c", 270, "#D2A890", "#3F4F5C", "#5F8560", 4),
        building("bg_building", "#C2A58E", 280, 330, 0), building("bg_building_b", "#B07F68", 280, 410, 1),
        building("bg_building_c", "#BFC0B4", 290, 260, 2), bg_kerb(), bg_bollard(), bg_signpole(),
        tree("big_streettree", 165, 58, 6.0, LEAF, 4, 900, 15.0), tree("bg_tree", 180, 68, 7.0, LEAF * .78, 11, 320, 30.0),
        grove(LEAF * .66), tuft("tuft", 3.0, LEAF * .9, 2, 11, .26, .8),
        flower("flower_red", 7.0, RED, 2), flower("flower_yellow", 6.4, YELLOW, 3),
    ]
    made += small_models()
    export(TRACK, made)


main()
