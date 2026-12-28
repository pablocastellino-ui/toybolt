"""Modelos de la Habitación. Las medidas de muebles y saltos salen de
client/content/tracks/bedroom/bedroom.json.

Uso: blender --background --factory-startup --python art/tracks/bedroom/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from room_kit import *  # noqa: E402,F403

TRACK = "bedroom"
DATA = track_data(TRACK)
RECT = DATA["ground"]["rect"]

WALL, TERRA = linear("#A8B8BD"), linear("#C58F6A")
BLUE, RED, GREEN = linear("#6F8DA3"), linear("#A9553F"), linear("#7E9A74")
YELLOW, NAVY, ROSE = linear("#D9B25A"), linear("#4C6076"), linear("#C99A8E")
BOOKS = (BLUE, RED, GREEN, YELLOW, NAVY, ROSE, CREAM, TERRA)


# --- Muebles ----------------------------------------------------------------
def platform_bed(spec):
    """Cama con patas: bastidor de madera, colchón y acolchado de parches con caída a los
    lados. Debajo queda lugar para la pista."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top = -z1, -z0, spec["top"] - .1
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    under = spec["top"] - spec["thickness"]
    model.add(box((x1 - x0 - 2, y1 - y0 - 2, 4), (mx, my, under + 2)), "wood",
              mottled(WOOD_LIGHT, .1, .03), bevel=.6)
    # Listones a la vista desde abajo.
    for i in range(9):
        y = y0 + (y1 - y0) * (i + .5) / 9
        model.add(box((x1 - x0 - 12, 9, .8), (mx, y, under - .2)), "wood",
                  mottled(WOOD, .12, .1, i), bevel=.15)
    model.add(box((x1 - x0 - 6, y1 - y0 - 6, top - under - 4), (mx, my, (top + under + 3.6) / 2)),
              "cloth", WHITE, bevel=2.0)
    for x, z, radius in spec["legs"]:
        model.add(lathe([(radius * .62, 0), (radius * .72, 1), (radius * .7, under * .3),
                         (radius, under * .55), (radius * .72, under * .7), (radius, under * .8),
                         (radius, under)], (x, -z, 0), 20), "wood", mottled(WOOD, .12, .08, x),
                  angle=50)
    colors = (WALL * .9, CREAM, TERRA * .95, BLUE, WHITE * .95, ROSE * .9)
    cell = 25.4
    nx, ny = round((x1 - x0) / cell), round((y1 - y0) / cell)
    sx, sy = (x1 - x0) / nx, (y1 - y0) / ny
    rng = random.Random(4)
    for i in range(nx):
        for j in range(ny):
            tone = colors[(i * 2 + j * 3 + rng.randrange(2)) % len(colors)] * rng.uniform(.9, 1.05)
            rows = []
            for b in range(9):
                row = []
                for a in range(9):
                    u, v = a / 8, b / 8
                    seam = min(u, 1 - u, v, 1 - v)
                    row.append((x0 + sx * (i + u), y0 + sy * (j + v),
                                top - .35 * max(0.0, 1 - seam * 9)))
                rows.append(row)
            model.add(grid(rows), "cloth", mottled(tone, .06, .2, i + j), sheet=True, angle=80)
    # Caída del acolchado con pliegues.
    hang = 10.0
    for along, fixed, sign, a0, a1 in (("x", y0, -1, x0, x1), ("y", x1, 1, y0, y1),
                                       ("x", y1, 1, x0, x1)):
        count = int((a1 - a0) / 2.5)
        rows = []
        for k in range(7):
            t = k / 6
            row = []
            for i in range(count + 1):
                s = a0 + (a1 - a0) * i / count
                wave = math.sin(s * .33) * .9 + math.sin(s * .13 + 1) * .7
                out = fixed + sign * (.15 + math.sqrt(t) * .9 + wave * t)
                z = top - .3 - hang * t
                row.append((s, out, z) if along == "x" else (out, s, z))
            rows.append(row)
        model.add(grid(rows), "cloth", mottled(BLUE * .85, .1, .05), angle=80,
                  facing=(0, sign, 0) if along == "x" else (sign, 0, 0))
    return model.finish()


def support_blocks(spec):
    """Bloque de madera de juguete: se apilan hasta la calzada."""
    model = Model("support_" + spec["kind"])
    w, d = spec["size"]
    model.add(box((w - .3, d - .3, SEGMENT - .08), (0, 0, SEGMENT / 2)), "wood",
              mottled(WOOD_LIGHT, .16, .3), bevel=.35)
    for y in (-1, 1):
        model.add(tube([(0, y * (d / 2 - .2), SEGMENT / 2), (0, y * (d / 2 - .1), SEGMENT / 2)], .9,
                       16), "painted", TERRA)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def pencils(model, x0, x1, top, half):
    """Lápices de colores acostados, atravesados en el camino."""
    radius = top / 2
    count = int((x1 - x0) / (radius * 2))
    step = (x1 - x0) / count
    colors = (RED, YELLOW, GREEN, BLUE, TERRA, NAVY)
    for i in range(count):
        x = x0 + step * (i + .5)
        shift = [.6, -.9, 1.3, -.3, .2, -1.2, .9][i % 7]
        a, b = (x, -half - 1.6 + shift, radius), (x, half + 4.5 + shift, radius)
        pencil(model, *((a, b) if i % 2 else (b, a)), radius * .98, colors[i % 6])
        model.add(tube([(x, 1.5, radius), (x, 5.0, radius)], radius, 12), "painted", CREAM)


def storybook(model, x0, x1, top, half):
    """Libro de cuentos acostado."""
    book(model, (x1 - x0 + .2, 2 * half + .4, top - .07), ((x0 + x1) / 2, 0, 0), 0, NAVY)
    mx = (x0 + x1) / 2
    model.add(lathe([(.001, 0), (2.6, 0)], (mx, 1.5, top - .05), 32), "painted", YELLOW)


def slipper(model, x0, x1, top, half):
    """Par de pantuflas chatas, una junto a la otra."""
    mx, width = (x0 + x1) / 2, (x1 - x0) / 2
    for side in (-1, 1):
        cx = mx + side * width / 2
        rows = []
        for i in range(33):
            v = i / 32
            y = -half - .2 + (2 * half + .4) * v
            w = width * .5 * (math.sin(math.pi * min(.985, max(.015, v))) ** .28)
            row = [(cx - w, y, 0)]
            for k in range(13):
                u = -1 + k / 6
                puff = (1 - abs(u) ** 9) * (.62 + .38 * min(1.0, max(0.0, (v - .42) * 12)))
                row.append((cx + w * u, y, .25 + (top - .27) * puff))
            row.append((cx + w, y, 0))
            rows.append(row)
        rows.insert(0, [(p[0], p[1], 0) for p in rows[0]])
        rows.append([(p[0], p[1], 0) for p in rows[-1]])
        model.add(grid(rows), "cloth",
                  lambda co: mottled(TERRA, .15, .6)(co) if co.y > -half * .16 else CREAM * .9,
                  angle=70)


OBSTACLES = {"pencils": pencils, "storybook": storybook, "slipper": slipper}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_crayon")
    m.add(tube([(0, -2.4, 0), (0, 1.6, 0)], .45, 16), "paper",
          lambda co: BLUE if abs(abs(co.y + .4) - 1.6) > .2 else NAVY * .6, angle=50)
    m.add(tube([(0, 1.6, 0), (0, 1.75, 0), (0, 2.4, 0)], [.4, .38, .16], 16), "plastic", BLUE)
    made.append(loose(m))

    m = Model("loose_die")
    m.add(box((2.4, 2.4, 2.4), (0, 0, 0)), "plastic", WHITE, bevel=.3, segments=3)
    spots = {(0, 0, 1): 1, (1, 0, 0): 3, (0, 1, 0): 2, (-1, 0, 0): 4, (0, -1, 0): 5, (0, 0, -1): 6}
    layout = {1: [(0, 0)], 2: [(-1, -1), (1, 1)], 3: [(-1, -1), (0, 0), (1, 1)],
              4: [(-1, -1), (1, 1), (-1, 1), (1, -1)],
              5: [(-1, -1), (1, 1), (-1, 1), (1, -1), (0, 0)],
              6: [(-1, -1), (1, 1), (-1, 1), (1, -1), (-1, 0), (1, 0)]}
    for normal, count in spots.items():
        n = Vector(normal)
        side = n.orthogonal().normalized()
        up = n.cross(side)
        for a, b in layout[count]:
            at = n * 1.18 + (side * a + up * b) * .62
            m.add(tube([at, at + n * .035], .24, 12), "painted", BLACK)
    made.append(loose(m))

    m = Model("loose_sock")
    m.add(ball(1.7, (0, 0, 0), (1, 1, .95), .14, 4, 2.0, 2.4), "cloth",
          lambda co: CREAM if math.sin(co.z * 5.0 + co.x * 1.6) > .2 else RED, angle=80)
    m.add(ring((.2, .1, .4), 1.25, .42, "X", 8, 28), "cloth", CREAM * .9, angle=80)
    made.append(loose(m))

    m = Model("loose_domino")
    m.add(box((2.2, 4.4, .7), (0, 0, 0)), "wood", mottled(BLACK * 1.6, .2, .6), bevel=.12)
    m.add(box((1.8, .1, .03), (0, 0, .35)), "painted", CREAM)
    for x, y in ((-.5, 1.6), (.5, .7), (-.5, .7), (.5, 1.6), (0, -1.15), (-.5, -1.7), (.5, -.6)):
        m.add(tube([(x, y, .34), (x, y, .37)], .2, 10), "painted", CREAM)
    made.append(loose(m))

    m = Model("loose_marble")
    m.add(ball(.8, (0, 0, 0), detail=3), "ceramic",
          lambda co: BLUE.lerp(WHITE, max(0.0, math.sin(co.x * 4 + co.z * 5)) ** 2), angle=80)
    made.append(loose(m))

    m = Model("loose_ball")
    m.add(ball(2.2, (0, 0, 0), detail=4), "plastic",
          lambda co: CREAM if abs(co.z) < .5 else RED if co.z > 0 else NAVY, angle=80)
    made.append(loose(m))
    return made


# --- Objetos grandes ---------------------------------------------------------
def big_pillow():
    model = Model("big_pillow")
    for face in (1, -1):
        rows = []
        for j in range(21):
            row = []
            for i in range(33):
                u, v = -1 + i / 16, -1 + j / 10
                puff = ((1 - abs(u) ** 3.2) * (1 - abs(v) ** 3.2)) ** .5
                pinch = 1 - .06 * (1 - abs(u * v))
                row.append((38 * u * pinch, 17 * v * pinch, 5.4 + face * 5.4 * puff))
            rows.append(row)
        model.add(grid(rows), "cloth",
                  lambda co: WHITE if int((co.x + 60) / 4) % 3 else WALL * 1.1, angle=80)
    return model.finish()


def big_headboard():
    model = Model("big_headboard")
    model.add(box((350, 5, 58), (0, 0, 59)), "wood", mottled(WOOD_LIGHT, .1, .03), bevel=1.5)
    for i in range(7):
        model.add(box((42, 1.4, 36), (-147 + i * 49, 3, 66)), "wood", WOOD_LIGHT * .9, bevel=.5)
    for x in (-176, 176):
        model.add(box((8, 8, 92), (x, 0, 46)), "wood", mottled(WOOD, .1, .05), bevel=1.0)
        model.add(ball(5.4, (x, 0, 95), detail=3), "wood", WOOD)
    return model.finish()


def big_globe():
    model = Model("big_globe")

    def land(co):
        value = noise.fractal(Vector((co.x, co.y, co.z)) * .13 + Vector((3, 1, 7)), 1.0, 2.0, 4)
        return mottled(GREEN, .3, .4)(co) if value > .12 else BLUE

    model.add(ball(9.2, (0, 0, 15.5), detail=5), "painted", land, angle=80)
    model.add(lathe([(7.0, 0), (7.4, .6), (6.0, 1.8), (1.4, 2.8), (1.0, 5.2), (.001, 5.4)]), "wood",
              WOOD_DARK, angle=50)
    arch = [(math.sin(a) * 10.6, 0, 15.5 - math.cos(a) * 10.6)
            for a in (math.pi * k / 20 * 1.05 for k in range(21))]
    model.add(tube(arch, .55, 8), "steel", YELLOW)
    model.add(tube([(0, 0, 4.8), (0, 0, 26.2)], .35, 8), "steel", STEEL)
    return model.finish()


def big_notebook():
    """Cuaderno abierto con un lápiz encima."""
    model = Model("big_notebook")
    for side in (-1, 1):
        rows = [[(side * (24 * i / 12), -16 + 32 * j / 8,
                  .5 + 1.1 * math.sin(math.pi * min(1.0, (i / 12) * 1.15)) ** .6)
                 for i in range(13)] for j in range(9)]
        model.add(grid(rows), "paper", WHITE, sheet=True, angle=80)
        model.add(box((24.6, 33, .4), (side * 12.4, 0, .2)), "painted", RED, bevel=.1)
        for k in range(9):
            model.add(box((18, .22, .05), (side * 12.5, -12 + k * 3, 1.66 - .0 * k)), "painted",
                      BLUE)
    pencil(model, (-14, -9, 2.4), (9, 7, 2.4), .75, YELLOW)
    return model.finish()


def big_nightstand():
    model = Model("big_nightstand")
    tint = mottled(WOOD_LIGHT, .1, .05)
    model.add(box((44, 37, 21), (0, 0, 16)), "wood", tint, bevel=.6)
    model.add(box((47, 40, 1.8), (0, 0, 27)), "wood", tint, bevel=.5)
    for z in (11, 21):
        model.add(box((38, 1.4, 8.6), (0, -18.8, z)), "wood", WALL * .85, bevel=.5)
        model.add(ball(1.3, (0, -20.6, z), detail=2), "steel", STEEL)
    for x in (-19, 19):
        for y in (-15, 15):
            model.add(tube([(x, y, 0), (x, y, 6)], [1.2, 2.0], 10), "wood", WOOD)
    return model.finish()


def big_wardrobe():
    """Ropero de dos puertas; el frente mira a -Y."""
    model = Model("big_wardrobe")
    tint = mottled(WOOD_LIGHT, .1, .02)
    model.add(box((114, 40, 96), (0, 1, 51)), "wood", tint, bevel=.8)
    model.add(box((120, 46, 5), (0, 0, 101)), "wood", tint, bevel=1.4)
    model.add(box((116, 43, 5), (0, 0, 2.5)), "wood", WOOD, bevel=.6)
    for side in (-1, 1):
        model.add(box((54, 2, 88), (side * 28, -20, 52)), "wood", mottled(WALL, .07, .04), bevel=.6)
        for z, tall in ((30, 34), (74, 34)):
            model.add(box((42, 1, tall), (side * 28, -21.3, z)), "wood", WALL * .84, bevel=.4)
        model.add(tube([(side * 4.5, -21, 46), (side * 4.5, -24, 48), (side * 4.5, -24, 56),
                        (side * 4.5, -21, 58)], .8, 8), "steel", STEEL)
    return model.finish()


def big_castle():
    """Castillo de bloques de madera a medio armar."""
    model = Model("big_castle")
    tones = (WOOD_LIGHT, TERRA, BLUE, YELLOW, GREEN, WOOD_LIGHT * .9)
    rng = random.Random(3)

    def block(size, at, turn=0.0):
        model.add(box(size, at, turn), "wood", mottled(rng.choice(tones), .12, .3), bevel=.4)

    for x in (-20, 20):
        for level in range(3):
            block((9, 9, 6.4), (x, 0, 3.2 + level * 6.5), rng.uniform(-.06, .06))
        model.add(lathe([(6.2, 0), (.2, 8.5), (.001, 8.6)], (x, 0, 19.6), 28), "wood",
                  mottled(RED, .1, .3), angle=50)
    for x in (-10, 0, 10):
        for level in range(2 if x else 0):
            block((9.4, 6, 6.4), (x, 0, 3.2 + level * 6.5))
    block((30, 6.4, 3.6), (0, 0, 15.0))
    for x in (-10, 0, 10):
        block((5, 5, 5), (x, 0, 19.4))
    for at, turn in (((-13, 11, 3.2), .5), ((8, 13, 3.2), 1.1), ((17, 10, 3.2), .2)):
        block((9, 5, 6.2), at, turn)
    return model.finish()


def big_train():
    """Tren de madera de tres vagones."""
    model = Model("big_train")

    def car(x, length, color):
        model.add(box((length, 9, 2.2), (x, 0, 3.2)), "wood", mottled(WOOD_LIGHT, .1, .3), bevel=.4)
        for dx in (-length * .3, length * .3):
            for y in (-4.8, 4.8):
                model.add(tube([(x + dx, y - .8, 2.3), (x + dx, y + .8, 2.3)], 2.3, 24), "wood",
                          color * .8, bevel=.2)

    car(-21, 18, RED)
    model.add(tube([(-29, 0, 7.4), (-18, 0, 7.4)], 3.7, 28), "wood", RED, bevel=.3)
    model.add(box((7, 8.4, 9), (-15.4, 0, 8.6)), "wood", BLUE, bevel=.5)
    model.add(box((9, 10, 1.2), (-15.4, 0, 13.6)), "wood", YELLOW, bevel=.4)
    model.add(lathe([(1.2, 0), (1.2, 2), (2.2, 4.2), (.001, 4.2)], (-26, 0, 10.4), 20), "wood",
              YELLOW)
    car(1, 18, GREEN)
    for dx in (-5, 5):
        model.add(tube([(1 + dx, -4, 6.6), (1 + dx, 4, 6.6)], 2.5, 20), "wood", WOOD, bevel=.2)
    car(22, 18, BLUE)
    model.add(box((14, 8, 6), (22, 0, 7.2)), "wood", TERRA, bevel=.6)
    for x in (-10.2, 11.5):
        model.add(tube([(x - 2, 0, 3.2), (x + 2, 0, 3.2)], .6, 8), "steel", STEEL)
    return model.finish()


def big_shoe():
    """Zapatilla de lona."""
    model = Model("big_shoe")
    outline = []
    for i in range(29):
        v = i / 28
        half = 4.6 * (math.sin(math.pi * min(.97, .06 + v * .92)) ** .35) * (1 - .12 * math.sin(v * 6))
        outline.append((-13 + 26 * v, half))
    for z0, z1, grow, tone, family in ((0, 2.0, 1.06, WHITE, "plastic"),):
        rows = [[(x, -h * grow, z0), (x, -h * grow, z1), (x, h * grow, z1), (x, h * grow, z0)]
                for x, h in outline]
        model.add(grid(rows), family, tone, angle=40)
    rows = []
    for x, h in outline:
        v = (x + 13) / 26
        tall = 9.6 - 5.8 * min(1.0, max(0.0, (v - .28) / .5)) ** .8
        open_top = v < .42
        rows.append([(x, math.cos(a) * h, 1.9 + (tall - 1.9) * (math.sin(a) ** .6 if not open_top
                                                             else min(1.0, math.sin(a) * 1.7)))
                     for a in (math.pi * k / 14 for k in range(15))])
    model.add(grid(rows), "cloth", lambda co: WHITE if co.x > 8.8 else mottled(NAVY, .15, .6)(co),
              angle=80)
    model.add(ball(3.0, (-7.2, 0, 9.0), (1.7, .95, .3), detail=3), "cloth", BLACK * .7, angle=80)
    for i in range(5):
        x = -1.6 + i * 1.9
        z = 8.9 - i * .95
        model.add(tube([(x, -2.4, z - .8), (x + .5, 0, z + .25), (x, 2.4, z - .8)], .32, 6),
                  "cloth", WHITE)
    return model.finish()


def big_fan():
    """Ventilador de pie bajo."""
    model = Model("big_fan")
    model.add(lathe([(9, 0), (9.4, .6), (8.2, 1.8), (1.6, 2.8), (1.2, 22), (.001, 22)]), "plastic",
              WHITE, angle=50)
    model.add(tube([(0, 3, 29), (0, -2, 29)], [3.6, 2.8], 24), "plastic", WHITE * .9, bevel=.4)
    for radius, y in ((14, -2), (14, -5.5), (9.5, -7), (5, -7.6)):
        model.add(ring((0, y, 29), radius, .28, "Y", 6, 56), "steel", STEEL)
    for i in range(24):
        a = math.tau * i / 24
        c, s = math.cos(a), math.sin(a)
        model.add(tube([(c * 2, -7.8, 29 + s * 2), (c * 9.5, -7, 29 + s * 9.5),
                        (c * 14, -5, 29 + s * 14), (c * 14, -2, 29 + s * 14)], .14, 5), "steel",
                  STEEL)
    for i in range(4):
        a = math.tau * i / 4 + .3
        rows = []
        for r in range(7):
            radius = 2.4 + 10 * r / 6
            wide = .2 + .3 * math.sin(math.pi * (.2 + .7 * r / 6))
            rows.append([(math.cos(a + wide * (k - .5) * 2) * radius, -4.2 + (k - .5) * 2.4,
                          29 + math.sin(a + wide * (k - .5) * 2) * radius) for k in (0, .5, 1)])
        model.add(grid(rows), "plastic", BLUE, angle=80)
    model.add(ball(2.4, (0, -4.2, 29), (1, .9, 1), detail=3), "plastic", BLUE * .8)
    return model.finish()


# --- Menudencias -------------------------------------------------------------
def small_models():
    made = []
    m = Model("crumb")
    m.add(ball(.32, (0, 0, .2), (1.2, .9, .7), .5, 1, 3.0), "painted", linear("#C2A06C"))
    made.append(m.finish())
    m = Model("lint")
    m.add(ball(.6, (0, 0, .2), (1.4, 1, .35), .9, 1, 5.0, 4.0), "cloth", linear("#A9A7A2"))
    made.append(m.finish())
    made.append(clip())
    m = Model("confetti")
    m.add(box((1.8, .9, .6), (0, 0, .3)), "plastic", YELLOW, bevel=.08)
    for x in (-.45, .45):
        m.add(tube([(x, 0, .6), (x, 0, .8)], .26, 10), "plastic", YELLOW)
    made.append(m.finish())
    return made


def main():
    reset()
    platforms = {item["name"]: item for item in DATA["platforms"]}
    made = [table(platforms["desk"], WOOD_LIGHT, WALL * .95), platform_bed(platforms["bed"]),
            support_blocks(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    made += [
        room(RECT, 130, WALL, {"n": [(195, 305, 52, 106), (-85, 25, 52, 106)],
                               "w": [(75, 185, 52, 106)]}, skirting=WHITE,
             rail=(122, WHITE)),
        ceiling(RECT, 130, linear("#D8D5CC")),
        window_frame("bg_window", 110, 54, WHITE, curtain=TERRA),
        door("bg_door", 52, 100, WHITE, WHITE * .92),
        picture("bg_picture", 60, 40, WOOD, (BLUE, WALL, CREAM, GREEN), 1),
        picture("bg_picture_b", 44, 34, WHITE, (TERRA, YELLOW, CREAM, RED), 2),
        picture("bg_picture_c", 70, 46, WOOD_DARK, (NAVY, BLUE, WALL, CREAM), 3),
        big_pillow(), teddy("big_bear", RED), big_headboard(),
        table_lamp("big_lamp", WALL * .9, linear("#F1D3A2")), big_globe(),
        book_stack("big_books", 5, BOOKS, seed=2), book_stack("big_storypile", 4, BOOKS[3:], seed=7),
        pencil_cup("big_cup", 5.4, 12, TERRA, BOOKS), big_notebook(),
        chair("big_chair", WOOD_LIGHT, WALL), big_nightstand(),
        shelf("big_shelf", 130, 92, 26, WOOD_LIGHT, BOOKS, 4, 5), big_wardrobe(),
        toybox("big_toybox", WOOD_LIGHT, WALL, (RED, BLUE, YELLOW, GREEN, CREAM, TERRA)),
        big_castle(), beach_ball("big_ball", (CREAM, BLUE, CREAM, TERRA, CREAM, GREEN), RED), big_train(), big_shoe(), big_fan(), grove(linear("#6F8F45") * .62),
    ]
    made += small_models()
    export(TRACK, made)


main()
