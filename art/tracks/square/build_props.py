"""Modelos de la Plaza. Las medidas de muebles y saltos salen de
client/content/tracks/square/square.json.

Uso: blender --background --factory-startup --python art/tracks/square/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from outdoor_kit import *  # noqa: E402,F403

TRACK = "square"
DATA = track_data(TRACK)

SAND_STONE, BRONZE = linear("#B5A48C"), linear("#8FA59A")
LEAF, IRON = linear("#728C50"), linear("#3F4A46")
RED, BLUE, GREEN = linear("#B0503C"), linear("#4F7C9C"), linear("#5F8560")
YELLOW, CREAM, PINK = linear("#D9AE48"), linear("#E8DDC4"), linear("#C98A92")


# --- Muebles ----------------------------------------------------------------
def platform_terrace(spec):
    """Terraza de piedra del monumento: losas arriba, bloques al costado y balaustrada atrás."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top = -z1, -z0, spec["top"] - .1
    rng = random.Random(4)
    nx, ny = 7, 9
    sx, sy = (x1 - x0) / nx, (y1 - y0) / ny
    for i in range(nx):
        for j in range(ny):
            model.add(box((sx - .4, sy - .4, 3), (x0 + sx * (i + .5), y0 + sy * (j + .5), top - 1.5)), "stone",
                      mottled(SAND_STONE * rng.uniform(.9, 1.1), .14, .1, i + j * 7), bevel=.4)
    model.add(box((x1 - x0 - 3, y1 - y0 - 3, top - 3.2), ((x0 + x1) / 2, (y0 + y1) / 2, (top - 3.2) / 2)), "stone",
              SAND_STONE * .55)
    rows, tall = 3, (top - 3.4) / 3
    for k in range(rows):
        for length, fixed, axis in ((x1 - x0, y0, 0), (x1 - x0, y1, 0), (y1 - y0, x0, 1), (y1 - y0, x1, 1)):
            count = round(length / 30)
            step = length / count
            for i in range(count):
                along = (x0 if axis == 0 else y0) + step * (i + .5)
                at = (along, fixed, tall * (k + .5)) if axis == 0 else (fixed, along, tall * (k + .5))
                size = (step - .5, 2.6, tall - .4) if axis == 0 else (2.6, step - .5, tall - .4)
                model.add(box(size, at), "stone", mottled(SAND_STONE * rng.uniform(.8, 1.0), .16, .12, i + k * 9),
                          bevel=.5, segments=1)
    # Balaustrada en los dos lados que dan afuera.
    for a, b in (((x0 + 4, y1 - 5), (x1 - 5, y1 - 5)), ((x1 - 5, y1 - 5), (x1 - 5, y0 + 4))):
        a, b = Vector(a), Vector(b)
        length = (b - a).length
        turn = math.atan2(b.y - a.y, b.x - a.x)
        mid = (a + b) / 2
        for z, w, h in ((top + 1.2, 6, 2.4), (top + 21, 6.4, 2.8)):
            model.add(box((length + 5, w, h), (mid.x, mid.y, z), turn), "stone", mottled(SAND_STONE, .12, .08),
                      bevel=.6)
        count = round(length / 11)
        for i in range(count + 1):
            at = a.lerp(b, i / count)
            if i % 6 == 0:
                model.add(box((6, 6, 18), (at.x, at.y, top + 11), turn), "stone", mottled(SAND_STONE, .12, .1),
                          bevel=.4)
            else:
                model.add(lathe([(1.8, 2.4), (1.2, 4), (2.6, 8.5), (1.2, 14), (1.1, 16.5), (1.9, 19.6)],
                                (at.x, at.y, top), 12), "stone", SAND_STONE * .96, angle=60)
    return model.finish()


def support_stool(spec):
    """Tramo de columna de cajones de feria."""
    model = Model("support_" + spec["kind"])
    w, d = spec["size"]
    model.add(box((w - 1.4, d - 1.4, SEGMENT), (0, 0, SEGMENT / 2)), "wood", WOOD_DARK * .6)
    for side in (-1, 1):
        for k in range(2):
            z = SEGMENT * (k + .5) / 2
            model.add(box((w, .6, SEGMENT / 2 - .6), (0, side * (d / 2 - .3), z)), "planks",
                      mottled(WOOD_LIGHT, .16, .3, side + k), bevel=.12, segments=1)
            model.add(box((.6, d - 1.2, SEGMENT / 2 - .6), (side * (w / 2 - .3), 0, z)), "planks",
                      mottled(WOOD_LIGHT * .94, .16, .3, side + 3 + k), bevel=.12, segments=1)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def awning(model, x0, x1, top, half):
    """Toldo de feria doblado, a franjas."""
    mx, length, width = (x0 + x1) / 2, x1 - x0 + .1, 2 * half + .8
    for k in range(3):
        z = top * (k + .5) / 3 - .01
        count = 9
        for i in range(count):
            y = -width / 2 + width * (i + .5) / count
            model.add(box((length - .25 * (k % 2), width / count - .02, top / 3 - .04), (mx, y, z)), "cloth",
                      RED if i % 2 else CREAM, bevel=.1)
    for y in (-half * .5, half * .5):
        model.add(box((1.0, .7, .08), (mx, y, top - .04)), "cloth", WOOD_DARK)
    model.add(box((.9, width + .1, .08), (mx, 0, top - .04)), "cloth", linear("#C9B48A"), bevel=.02)


def instrument(model, x0, x1, top, half):
    """Teclado de músico callejero: cuerpo negro y teclas."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .1
    model.add(box((length, 2 * half + .8, top - .3), (mx, 0, (top - .3) / 2)), "plastic", BLACK * 1.4, bevel=.25)
    count = 21
    step = (2 * half) / count
    for i in range(count):
        y = -half + step * (i + .5)
        model.add(box((length * .56, step - .07, .3), (mx + length * .16, y, top - .16)), "ceramic", CREAM, bevel=.06)
        if i % 7 not in (2, 6):
            model.add(box((length * .3, step * .5, .16), (mx + length * .02, y + step / 2, top - .02)), "plastic",
                      BLACK, bevel=.04)
    model.add(box((1.0, 2 * half - 1, .1), (x0 + 1.5, 0, top - .28)), "plastic", RED)
    # Marco central entre octavas: da la altura exacta en el medio del salto.
    for y in (-half - .15, 0, half + .15):
        model.add(box((1.0, .34, .5), (mx, y, top - .25)), "plastic", RED, bevel=.05)


OBSTACLES = {"awning": awning, "instrument": instrument}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_coin")
    gold = linear("#C9A24E")
    m.add(lathe([(.001, 0), (1.12, 0), (1.2, .06), (1.2, .24), (1.12, .3), (1.02, .3), (1.0, .22), (.001, .22)],
                sides=40), "steel", gold, angle=40)
    for k in range(5):
        a = math.tau * k / 5
        m.add(box((.44, .2, .08), (.34 * math.cos(a), .34 * math.sin(a), .25), a), "steel", gold * 1.1)
    made.append(loose(m))

    m = Model("loose_apple")
    m.add(lathe([(.001, .5), (.5, .1), (.95, .2), (1.35, .8), (1.5, 1.55), (1.36, 2.2), (.95, 2.6), (.4, 2.6),
                 (.12, 2.25), (.001, 2.2)], sides=28), "ceramic",
          lambda co: linear("#B43A2C").lerp(YELLOW, max(0, min(.7, noise.noise(co * .9) + .15))), angle=80)
    m.add(tube([(0, 0, 2.2), (.1, 0, 2.6), (.25, .05, 3.0)], [.07, .1], 6), "bark", linear("#5B4330"))
    made.append(loose(m))

    m = Model("loose_coffeecup")
    m.add(lathe([(1.05, 0), (1.1, .1), (1.42, 3.7), (1.42, 3.8)], sides=32), "paper", CREAM, angle=50)
    m.add(lathe([(1.19, 1.1), (1.24, 1.12), (1.37, 2.7), (1.33, 2.72)], sides=32), "paper", GREEN, angle=50)
    m.add(lathe([(1.5, 3.7), (1.5, 3.85), (1.32, 4.0), (1.28, 4.2), (1.16, 4.2), (1.12, 4.05), (.001, 4.05)],
                sides=32), "plastic", CREAM * .9, angle=50)
    made.append(loose(m))

    m = Model("loose_bottlecap")
    rows = []
    for r, z, wave in ((.001, .6, 0), (.8, .6, 0), (.98, .5, .02), (1.1, .1, .07), (1.12, 0, .08)):
        rows.append([((r + wave * math.cos(21 * a)) * math.cos(a), (r + wave * math.cos(21 * a)) * math.sin(a), z)
                     for a in (math.tau * i / 84 for i in range(85))])
    m.add(grid(rows), "painted", lambda co: YELLOW if math.hypot(co.x, co.y) < .55 else GREEN, angle=60,
          facing=(0, 0, 1))
    m.add(lathe([(.001, .5), (1.0, .4), (1.06, .02)], sides=32), "steel", STEEL)
    made.append(loose(m))

    m = Model("loose_chestnut")
    m.add(ball(.95, (0, 0, 0), (1, 1, .88), .08, 3, 2.0), "ceramic",
          lambda co: linear("#CBB08A") if co.z < -.55 else mottled(linear("#7A3F22"), .2, 1.6)(co), angle=80)
    made.append(loose(m))

    m = Model("loose_pebble")
    m.add(ball(.7, (0, 0, 0), (1, .9, .8), .35, 2, 4.0), "stone", mottled(linear("#9C968C"), .25, 1.4))
    made.append(loose(m))
    return made


# --- Fuente y monumento -------------------------------------------------------
def big_fountain():
    """Fuente de tres tazas, con el agua cayendo de una a otra."""
    model = Model("big_fountain")
    stone = mottled(SAND_STONE * 1.02, .16, .08)
    water = linear("#9CC1CC")
    model.add(lathe([(86, 0), (86, 3), (80, 3), (79, 11), (82, 12), (82, 14.4), (72, 14.4), (71, 12), (71, 3),
                     (.001, 3)], sides=8), "stone", stone, angle=30)
    model.add(lathe([(71.4, 10.4), (.001, 10.4)], sides=48), "water", water)
    model.add(lathe([(17, 3), (17, 13), (12, 16), (8, 22), (9, 34), (12, 37), (30, 41), (38, 45), (38.6, 47.4),
                     (35, 47.4), (30, 44.6), (.001, 43)], sides=48), "stone", stone, angle=45)
    model.add(lathe([(35.4, 46.2), (.001, 46.2)], sides=48), "water", water)
    model.add(lathe([(7, 43), (5, 50), (6, 62), (9, 65), (17, 68), (21, 71), (21.4, 72.8), (19, 72.8), (15, 71),
                     (.001, 70)], sides=40), "stone", stone, angle=45)
    model.add(lathe([(19.2, 72), (.001, 72)], sides=40), "water", water)
    model.add(lathe([(4.4, 70), (3, 76), (4.4, 82), (2, 86), (.001, 87)], sides=24), "steel", BRONZE * .9, angle=50)
    # Hilos de agua: arcos finos desde cada taza.
    for r0, z0, r1, z1, count in ((38, 47, 52, 11, 16), (21, 72.6, 29, 47, 12), (2, 86, 13, 73, 8)):
        for i in range(count):
            a = math.tau * (i + .5) / count
            pts = []
            for k in range(10):
                t = k / 9
                r = r0 + (r1 - r0) * t
                z = z0 + 5 * t * (1 - t) * 2 - (z0 - z1) * t * t
                pts.append((r * math.cos(a), r * math.sin(a), z))
            model.add(tube(pts, [.5 + .5 * k / 9 for k in range(10)], 6), "water", WHITE)
            model.add(lathe([(2.6, .0), (1.4, .7), (.001, .3)], (pts[-1][0], pts[-1][1], z1 - .4), 10), "water",
                      WHITE)
    for i in range(24):
        a, r = i * 2.4, 56 + (i * 7) % 12
        model.add(lathe([(1.1, 0), (1.1, .2), (.001, .2)], (r * math.cos(a), r * math.sin(a), 10.3), 10), "steel",
                  linear("#C9A24E"))
    return model.finish()


def big_monument():
    """Pedestal de piedra con una esfera armilar de bronce."""
    model = Model("big_monument")
    stone = mottled(SAND_STONE * .98, .16, .1)
    for w, z0, z1 in ((60, 0, 5), (50, 5, 9), (38, 9, 40), (44, 40, 44), (34, 44, 48)):
        model.add(box((w, w, z1 - z0), (0, 0, (z0 + z1) / 2)), "stone", stone, bevel=1.0)
    for a in range(4):
        c, s = math.cos(a * math.pi / 2), math.sin(a * math.pi / 2)
        model.add(box((22, 1, 14), (19.2 * s, -19.2 * c, 26), a * math.pi / 2), "steel", BRONZE, bevel=.4)
        for k in range(3):
            model.add(box((15 - k * 3, .5, 1), (19.9 * s, -19.9 * c, 30 - k * 3.4), a * math.pi / 2), "steel",
                      BRONZE * 1.25)
    model.add(lathe([(12, 48), (10, 50), (3, 54), (2.4, 62), (4, 65), (2, 67)], sides=28), "steel", BRONZE, angle=50)
    middle = (0, 0, 89)
    for axis, major in (("Z", 21), ("X", 22.4), ("Y", 23.8)):
        model.add(ring(middle, major, .9, axis, 8, 64), "steel", BRONZE)
    tilted = [(21 * math.cos(math.tau * k / 48), 21 * math.sin(math.tau * k / 48) * .9,
               89 + 21 * math.sin(math.tau * k / 48) * .42) for k in range(49)]
    model.add(tube(tilted, 1.3, 8, flat=.4), "steel", BRONZE * 1.1)
    model.add(tube([(-9, 0, 64), (9, 0, 115)], .7, 8), "steel", BRONZE)
    model.add(ball(6.4, middle, detail=4), "steel", linear("#C9A24E"), angle=80)
    model.add(tube([(9, 0, 114), (10.6, 0, 119)], [1.8, .05], 8), "steel", BRONZE)
    return model.finish()


# --- Feria --------------------------------------------------------------------
def big_stall(name, tone, goods):
    """Puesto de feria con toldo a franjas; el mostrador mira a -Y."""
    model = Model(name)
    for x in (-35, 35):
        for y, h in ((-18, 62), (18, 76)):
            model.add(tube([(x, y, 0), (x, y, h)], 1.3, 8), "wood", WOOD)
    count = 10
    for i in range(count):
        w = 78 / count
        cx = -39 + w * (i + .5)
        color = tone if i % 2 else CREAM
        rows = [[(cx - w / 2 + w * u, -28 + 50 * v / 8, 60 + 17 * v / 8 - 2.6 * math.sin(math.pi * v / 8))
                 for u in (0, 1)] for v in range(9)]
        model.add(grid(rows), "cloth", color, sheet=True, angle=60)
        model.add(box((w - .3, .6, 7), (cx, -28.2, 56.8)), "cloth", color, bevel=.2)
    model.add(box((72, 32, 1.6), (0, -2, 22)), "planks", mottled(WOOD_LIGHT, .12, .1), bevel=.3)
    for i in range(9):
        model.add(box((7.6, .8, 20), (-32 + i * 8, -17.4, 11)), "planks", mottled(WOOD_LIGHT * .9, .16, .1, i),
                  bevel=.2, segments=1)
    for x in (-34, 34):
        model.add(box((1, 30, 20), (x, -2, 11)), "planks", mottled(WOOD_LIGHT * .85, .16, .1, x), bevel=.2)
    rng = random.Random(len(name))
    for i in range(4):
        x = -26 + i * 17.4
        for side in (-1, 1):
            model.add(box((16, .7, 5), (x, -2 + side * 12, 25.4)), "wood", WOOD, bevel=.15)
            model.add(box((.7, 24, 5), (x + side * 7.8, -2, 25.4)), "wood", WOOD, bevel=.15)
        color, radius = goods[i % len(goods)]
        step = radius * 1.86
        nx, ny = int(14 / step), int(22 / step)
        for a in range(nx):
            for b in range(ny):
                at = (x - (nx - 1) * step / 2 + a * step, -2 - (ny - 1) * step / 2 + b * step,
                      26.4 + rng.uniform(-.2, .8))
                model.add(ball(radius, at, (1, 1, .95), .06, 2, a + b * 3), "painted", color * rng.uniform(.85, 1.12),
                          angle=80)
    return model.finish()


def big_flowercart():
    """Carro de flores de dos ruedas."""
    model = Model("big_flowercart")
    model.add(box((56, 28, 2), (0, 0, 17)), "planks", mottled(GREEN, .1, .1), bevel=.4)
    for y in (-14, 14):
        model.add(box((56, 1.2, 9), (0, y, 22)), "planks", mottled(GREEN, .1, .1, y), bevel=.3)
        model.add(ring((-6, y * 1.25, 13), 12, 1.0, "Y", 8, 40), "wood", WOOD)
        for k in range(8):
            a = math.pi * k / 8
            model.add(tube([(-6 - 12 * math.cos(a), y * 1.25, 13 - 12 * math.sin(a)),
                            (-6 + 12 * math.cos(a), y * 1.25, 13 + 12 * math.sin(a))], .5, 6), "wood", WOOD_LIGHT)
        model.add(tube([(26, y * .8, 17), (48, y * .7, 22)], .9, 8), "wood", WOOD)
        model.add(tube([(22, y * .8, 16), (24, y * .8, 0)], .9, 8), "wood", WOOD)
    model.add(tube([(-6, -19, 13), (-6, 19, 13)], 1.2, 10), "steel", STEEL)
    rng = random.Random(8)
    petals = (RED, YELLOW, PINK, CREAM, linear("#8B78A8"))
    for i in range(5):
        for j in range(2):
            x, y = -22 + i * 11, -6.5 + j * 13
            pot(model, 4.6, 7, linear("#9A8F84"), (x, y, 18), soil=False)
            foliage(model, (x, y, 28), 6.2, 34, 5.6, LEAF, i * 3 + j)
            for k in range(13):
                d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), abs(rng.gauss(0, 1.2)))).normalized()
                model.add(ball(1.5, Vector((x, y, 28.4)) + d * 6.4, (1, 1, .7), .5, 1, k), "painted",
                          petals[(i + j * 2) % 5])
    return model.finish()


def big_cart():
    """Carrito de pochoclos con techo."""
    model = Model("big_cart")
    model.add(box((44, 26, 20), (0, 0, 20)), "painted", RED, bevel=1.0)
    model.add(box((45, 27, 2), (0, 0, 31)), "painted", CREAM, bevel=.5)
    for x in (-20, 20):
        for y in (-11, 11):
            model.add(tube([(x, y, 31), (x, y, 58)], .9, 8), "steel", YELLOW)
    for i in range(6):
        model.add(box((8.4, 32, 1.4), (-21 + i * 8.4, 0, 59)), "cloth", RED if i % 2 else CREAM, bevel=.3)
        for y in (-16, 16):
            model.add(box((8, .7, 6), (-21 + i * 8.4, y, 56)), "cloth", RED if i % 2 else CREAM, bevel=.2)
    rng = random.Random(3)
    for k in range(130):
        r, a = 14 * math.sqrt(rng.random()), rng.random() * math.tau
        model.add(ball(1.5, (r * math.cos(a) * 1.1, r * math.sin(a) * .6, 33 + (1 - r / 14) * 9 * rng.random()), (1, 1, 1), .5, 1, k),
                  "paper", CREAM * rng.uniform(.95, 1.15))
    for y in (-15, 15):
        model.add(ring((-9, y, 11), 10, 1.0, "Y", 8, 36), "steel", STEEL)
        for k in range(6):
            a = math.pi * k / 6
            model.add(tube([(-9 - 10 * math.cos(a), y, 11 - 10 * math.sin(a)),
                            (-9 + 10 * math.cos(a), y, 11 + 10 * math.sin(a))], .35, 6), "steel", STEEL)
        model.add(tube([(16, y * .7, 10), (16, y * .7, 0)], 1.1, 8), "steel", STEEL)
    model.add(tube([(22, -10, 26), (32, -10, 29), (32, 10, 29), (22, 10, 26)], .9, 8), "steel", STEEL)
    return model.finish()


def big_balloons():
    """Ramo de globos atado a un peso."""
    model = Model("big_balloons")
    model.add(lathe([(5, 0), (5, 5), (4, 6.4), (.001, 6.4)], sides=24), "painted", BLUE, angle=50)
    rng = random.Random(12)
    tones = (RED, YELLOW, BLUE, GREEN, PINK, linear("#CB7038"))
    for k in range(13):
        a, r = k * 2.4, 3.6 * math.sqrt(k) + 1
        at = (r * math.cos(a), r * math.sin(a), 92 - r * .8 + rng.uniform(-6, 5))
        tone = tones[k % 6]
        model.add(lathe([(.001, -8.6), (1.2, -8.4), (4.4, -4.4), (6.6, 1), (6.2, 5), (3.8, 8), (.001, 9.2)], at, 20),
                  "ceramic", tone, angle=80)
        model.add(tube([(at[0], at[1], at[2] - 8.4), (at[0], at[1], at[2] - 9.8)], [.3, 1.0], 8), "ceramic", tone)
        model.add(tube([(0, 0, 6), (at[0] * .4, at[1] * .4, 45), (at[0], at[1], at[2] - 9.4)], .14, 5), "cloth",
                  CREAM)
    return model.finish()


def big_basket():
    """Canasto de mimbre con frutas."""
    model = Model("big_basket")
    wicker = linear("#B98F58")
    model.add(lathe([(6.6, 0), (7, .4), (8.6, 8.4), (8, 8.4), (6.4, 1), (.001, 1)], sides=32), "wood", wicker * .7,
              angle=50)
    for k in range(8):
        z = .7 + k
        r = 7.1 + k * .21
        wave = [((r + .3 * math.cos(16 * a + math.pi * (k % 2))) * math.cos(a),
                 (r + .3 * math.cos(16 * a + math.pi * (k % 2))) * math.sin(a), z)
                for a in (math.tau * i / 64 for i in range(65))]
        model.add(tube(wave, .55, 6, caps=False), "wood", mottled(wicker, .2, .5, k))
    model.add(ring((0, 0, 8.6), 8.6, .8), "wood", wicker)
    model.add(tube([(-8.6, 0, 8.6), (-7, 0, 15), (0, 0, 18.4), (7, 0, 15), (8.6, 0, 8.6)], .7, 8), "wood", wicker)
    for k in range(14):
        a, r = k * 2.4, 1.7 * math.sqrt(k)
        model.add(ball(2.2, (r * math.cos(a), r * math.sin(a), 8.4 + (6 - r) * .25), (1, 1, .95), .06, 2, k), "painted",
                  (RED, YELLOW, linear("#8FA83C"))[k % 3], angle=80)
    return model.finish()


# --- Músico callejero ----------------------------------------------------------
def big_musicstand():
    model = Model("big_musicstand")
    for i in range(3):
        a = math.tau * i / 3
        model.add(tube([(0, 0, 9), (11 * math.cos(a), 11 * math.sin(a), 0)], .5, 6), "steel", IRON)
    model.add(tube([(0, 0, 4), (0, 0, 42)], .6, 8), "steel", IRON)
    model.add(box((22, .8, 15), (0, 1.4, 45), 0, 0, -.4), "steel", IRON, bevel=.2)
    for x in (-5.2, 5.2):
        model.add(box((10, .3, 13), (x, .7, 45.6), 0, 0, -.4), "paper", CREAM)
        for k in range(4):
            model.add(box((8, .1, .5), (x, .1 + (k - 1.5) * 1.05, 45.6 + (k - 1.5) * 2.6), 0, 0, -.4), "painted",
                      BLACK)
    return model.finish()


def big_cellocase():
    """Estuche de instrumento abierto, con monedas."""
    model = Model("big_cellocase")
    outline = [(-26, 6), (-22, 10), (-12, 9.6), (-6, 7), (0, 7.6), (6, 8.4), (10, 5), (24, 3.6), (26, 2)]
    fine = [(a[0] + (b[0] - a[0]) * t / 4, a[1] + (b[1] - a[1]) * t / 4) for a, b in zip(outline, outline[1:])
            for t in range(4)] + [outline[-1]]
    floor = [[(x, w * v / 4, 1) for v in range(-4, 5)] for x, w in fine]
    model.add(grid(floor), "cloth", RED * .8, facing=(0, 0, 1))
    loop = [(x, w) for x, w in fine] + [(x, -w) for x, w in reversed(fine)]
    loop.append(loop[0])
    model.add(tube([(x, y, 2.6) for x, y in loop], 2.4, 10), "plastic", BLACK * 1.5)
    model.add(grid([[(x, 13 + (w * v / 4) * .3, 13 + w * v / 4 * 1.05) for v in range(-4, 5)] for x, w in fine]),
              "cloth", RED * .8, sheet=True)
    model.add(tube([(x, 13 + y * .3, 13 + y * 1.05) for x, y in loop], 1.3, 8), "plastic", BLACK * 1.5)
    for k in range(16):
        a = k * 2.4
        model.add(lathe([(1.2, 0), (1.2, .3), (.001, .3)], (-14 + 2.1 * math.sqrt(k) * math.cos(a),
                                                            1.6 * math.sqrt(k) * math.sin(a), 1 + .1 * (k % 3)), 16),
                  "steel", linear("#C9A24E"))
    return model.finish()


def big_stool():
    model = Model("big_stool")
    model.add(lathe([(7.4, 17), (7.8, 17.8), (7.4, 19), (.001, 19.4)], sides=28), "wood", WOOD, angle=50)
    for i in range(3):
        a = math.tau * i / 3
        model.add(tube([(4 * math.cos(a), 4 * math.sin(a), 17), (7 * math.cos(a), 7 * math.sin(a), 0)], .9, 8), "wood",
                  WOOD_DARK)
    return model.finish()


def big_pigeon():
    """Paloma picoteando; mira a +X. Unas 11 u de largo."""
    model = Model("big_pigeon")
    grey = linear("#8A93A0")
    sections = [(-5.6, .5, 4.6), (-3.4, 1.3, 4.4), (-1, 2.4, 4.3), (1.4, 2.5, 4.6), (3, 1.8, 5.4), (4, 1.2, 6.8),
                (4.5, 1.1, 7.9)]
    rows = [[(x + (z - 4.6) * .1, r * .86 * math.cos(a), z + r * math.sin(a)) for a in
             (math.tau * k / 14 for k in range(15))] for x, r, z in sections]
    model.add(grid(rows), "painted", lambda co: linear("#5F8A7C") if co.x > 3.2 and co.z > 5.4 else
              mottled(grey, .12, .8)(co), sheet=True, angle=80)
    model.add(ball(1.35, (4.9, 0, 8.5), detail=3), "painted", grey * .8, angle=80)
    model.add(tube([(6, 0, 8.4), (7.3, 0, 8.0)], [.42, .08], 8), "ceramic", linear("#4A4744"))
    for side in (-1, 1):
        model.add(ball(.26, (5.5, side * 1.05, 8.8), detail=2), "ceramic", linear("#D9702F"))
        model.add(ball(2.5, (-1.2, side * 1.75, 4.8), (1.55, .35, .8), .05, 3), "painted",
                  lambda co: linear("#4D545E") if -3.4 < co.x < -2.6 or -1.6 < co.x < -.9 else grey * .95)
        model.add(tube([(.8, side * .9, 2.6), (1, side * 1, .2)], .22, 6), "ceramic", linear("#B5655A"))
        model.add(tube([(1.9, side * 1.1, .15), (.2, side * .9, .15)], .2, 5), "ceramic", linear("#B5655A"))
    model.add(box((4.4, 2.2, .5), (-6.6, 0, 4.3), 0, .1), "painted", grey * .7, bevel=.15)
    return model.finish()


# --- Fondo -------------------------------------------------------------------
def bg_post():
    """Mojón de piedra."""
    model = Model("bg_post")
    model.add(lathe([(5, 0), (5, 2), (4, 3), (3.6, 17), (4.4, 18), (4, 21), (2, 23), (.001, 23.4)], sides=14), "stone",
              mottled(SAND_STONE, .16, .2), angle=45)
    return model.finish()


def arches(model, width, count, y, height, tone):
    """Recova: columnas y arcos al frente (+Y)."""
    step = width / count
    for i in range(count + 1):
        x = -width / 2 + step * i
        model.add(lathe([(7, 0), (7, 4), (5, 6), (4.6, height - 6), (7, height - 2), (7, height)], (x, y, 0), 16),
                  "stone", tone, angle=45)
    for i in range(count):
        cx, r = -width / 2 + step * (i + .5), step / 2 - 5
        rows = [[(cx - r * math.cos(a), y + 6, height + r * .8 * math.sin(a)),
                 (cx - (step / 2) * (math.cos(a) if abs(math.cos(a)) > .02 else 0), y + 6, height + step * .52)]
                for a in (math.pi * k / 14 for k in range(15))]
        model.add(grid(rows), "stone", tone, facing=(0, 1, 0))
        inner = [[(cx - r * math.cos(a), y + s, height + r * .8 * math.sin(a)) for s in (-6, 6)]
                 for a in (math.pi * k / 14 for k in range(15))]
        model.add(grid(inner), "stone", tone * .9, sheet=True, angle=60)
    return height + step * .52


def bg_arcade():
    """Casa larga con recova y techo de tejas; mira a -Z del mundo hacia la plaza (+Y)."""
    model = Model("bg_arcade")
    tone = SAND_STONE * 1.02
    width = 380
    top = arches(model, width, 7, 24, 58, tone)
    model.add(box((width, 60, 210 - top), (0, 0, (210 + top) / 2)), "plaster", mottled(linear("#CDB28C"), .07, .01),
              bevel=.8)
    model.add(box((width, 10, top), (0, -28, top / 2)), "plaster", linear("#A58F72"))
    for i in range(7):
        x = -width / 2 + width * (i + .5) / 7
        model.add(box((24, 2, 50), (x, -22, 25)), "wood", GREEN * .6, bevel=.5)
        facade_window(model, x, 30.6, 158, 26, 44, 1, i % 3 == 1)
        for side in (-1, 1):
            model.add(box((10, 1.6, 46), (x + side * 21, 31, 158)), "wood", GREEN * .85, bevel=.3)
    model.add(box((width + 6, 68, 6), (0, 0, 211)), "stone", tone, bevel=1.0)
    gable(model, -width / 2, width / 2, -30, 30, 214, 40, linear("#9A5E48"))
    return model.finish()


def bg_townhall():
    """Edificio principal con torre y reloj; mira a +Y."""
    model = Model("bg_townhall")
    tone = SAND_STONE * 1.06
    model.add(box((250, 60, 200), (0, 0, 100)), "plaster", mottled(linear("#D3C3A4"), .06, .01), bevel=1.0)
    model.add(box((258, 66, 10), (0, 0, 5)), "stone", tone * .8, bevel=1.0)
    for z in (92, 200):
        model.add(box((258, 68, 7), (0, 0, z)), "stone", tone, bevel=1.4)
    for i in range(6):
        x = -103 + i * 41.2
        if i not in (2, 3):
            facade_window(model, x, 30.6, 52, 26, 48, 1, i == 1)
        facade_window(model, x, 30.6, 145, 26, 52, 1, i == 4)
    model.add(box((46, 3, 66), (0, 31, 34)), "wood", WOOD_DARK, bevel=.8)
    model.add(box((58, 5, 6), (0, 32, 72)), "stone", tone, bevel=1.0)
    model.add(box((70, 66, 120), (0, 0, 262)), "plaster", mottled(linear("#D3C3A4"), .06, .01), bevel=1.0)
    model.add(box((78, 74, 7), (0, 0, 322)), "stone", tone, bevel=1.4)
    model.add(tube([(0, 33, 278), (0, 36, 278)], 24, 48), "stone", tone, bevel=.8)
    model.add(tube([(0, 35.6, 278), (0, 37, 278)], 20, 48), "ceramic", CREAM)
    for k in range(12):
        a = math.tau * k / 12
        model.add(box((1.6, .6, 4.6), (16.4 * math.sin(a), 37.2, 278 + 16.4 * math.cos(a)), 0, a), "painted", BLACK)
    model.add(box((2, .8, 15), (0, 37.4, 285)), "painted", BLACK)
    model.add(box((2.4, .8, 10), (0, 37.6, 283), 0, .4), "painted", BLACK)
    rows = [[(c * r, s * r, z) for c, s in ((-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1))]
            for r, z in ((38, 325), (28, 345), (4, 392), (.1, 400))]
    model.add(grid(rows), "steel", BRONZE * .9, sheet=True, angle=20)
    model.add(tube([(0, 0, 396), (0, 0, 424)], .9, 8), "steel", YELLOW)
    return model.finish()


def town_house(name, wall, shutter, floors):
    """Casa angosta de la plaza, con techo de tejas; mira a +Y."""
    model = Model(name)
    height = 70 + floors * 74
    width = 216
    model.add(box((width, 90, height), (0, -45, height / 2)), "plaster", mottled(linear(wall), .07, .012), bevel=1.0)
    model.add(box((width, 4, 12), (0, 1, 6)), "stone", SAND_STONE * .8, bevel=.5)
    for i in range(4):
        x = -width / 2 + width * (i + .5) / 4
        for j in range(floors):
            facade_window(model, x, .8, 106 + j * 74, 24, 40, 1, (i * 3 + j + floors) % 6 == 0)
            for side in (-1, 1):
                model.add(box((9, 1.6, 42), (x + side * 19, 1.2, 106 + j * 74)), "wood", linear(shutter), bevel=.3)
            if j == 0:
                model.add(box((34, 8, 5), (x, 5, 80)), "wood", WOOD, bevel=.5)
                foliage(model, (x, 6, 86), 12, 14, 9.0, LEAF, i, flatten=.45)
        model.add(box((34, 2, 54), (x, 1, 32)), "wood", linear(shutter) * .8, bevel=.6)
        model.add(box((24, 1.2, 34), (x, 2.4, 38)), "glass", linear("#66777F"))
    gable(model, -width / 2, width / 2, -90, 0, height, 46, linear("#9A5E48"))
    return model.finish()


def small_models():
    made = [dry_leaf(), pebble_bit("stone", "#A6A299")]
    m = Model("seed")
    m.add(ball(.4, (0, 0, .15), (1.4, .8, .5), .1, 1), "painted", YELLOW)
    made.append(m.finish())
    m = Model("petal")
    m.add(grid([[(-.9, 0, .1), (-.9, 0, .1)], [(0, -.6, .22), (0, .6, .22)], [(.9, -.15, .1), (.9, .15, .1)]]), "leaf",
          PINK, sheet=True, angle=60)
    made.append(m.finish())
    return made


def main():
    reset()
    made = [platform_terrace(DATA["platforms"][0]), support_stool(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    made += [
        big_fountain(), big_monument(),
        big_stall("big_stall_red", RED, [(linear("#C4452F"), 2.1), (linear("#D9902F"), 2.3), (YELLOW, 2.1)]),
        big_stall("big_stall_green", GREEN, [(linear("#8FA83C"), 2.2), (linear("#B9794A"), 2.7), (RED, 1.9)]),
        big_stall("big_stall_blue", BLUE, [(linear("#D0A268"), 3.0), (linear("#B98348"), 2.5)]),
        big_flowercart(), big_cart(), big_balloons(), big_basket(), big_musicstand(), big_cellocase(), big_stool(),
        big_pigeon(), bench("big_bench", 68), street_lamp("big_lamp"), bg_post(), bg_arcade(), bg_townhall(),
        town_house("bg_house_a", "#D2B08A", "#5F8560", 2), town_house("bg_house_b", "#C98F72", "#4F7C9C", 3),
        town_house("bg_house_c", "#D8CDB2", "#8E5148", 2),
        tree("big_planetree", 190, 70, 8.0, LEAF, 6, 1000, 16.0), grove(LEAF * .66),
        tuft("tuft", 3.0, LEAF * .9, 2, 11, .26, .8), flower("flower_red", 7.0, RED, 2),
        flower("flower_white", 6.4, CREAM, 3),
    ]
    made += small_models()
    export(TRACK, made)


main()
