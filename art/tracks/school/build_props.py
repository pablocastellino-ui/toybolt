"""Modelos de la Escuela. Las medidas de muebles y saltos salen de
client/content/tracks/school/school.json.

Uso: blender --background --factory-startup --python art/tracks/school/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from room_kit import *  # noqa: E402,F403

TRACK = "school"
DATA = track_data(TRACK)
RECT = DATA["ground"]["rect"]

WALL, BOARD, HONEY = linear("#D8CFB8"), linear("#3F5F50"), linear("#C9A66B")
RED, BLUE, GREEN = linear("#A9483A"), linear("#4F7596"), linear("#6E8F62")
YELLOW, ORANGE, VIOLET = linear("#D9AE45"), linear("#C67B45"), linear("#7A6A8F")
METAL, SHEET = linear("#7F8A8C"), linear("#E9E5D8")
BOOKS = (BLUE, RED, GREEN, YELLOW, VIOLET, ORANGE, SHEET)


# --- Muebles ----------------------------------------------------------------
def platform_desk(spec):
    """Pupitre: tapa de madera con canto y ranura para lápices, patas de caño."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top, thick = -z1, -z0, spec["top"] - .1, spec["thickness"]
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    count = max(1, round((x1 - x0) / 140))
    step = (x1 - x0) / count
    for i in range(count):
        a, b = x0 + step * i, x0 + step * (i + 1) - .25
        rows = [[(a + (b - a) * u / 6, y0 + (y1 - y0) * v / 6, top) for u in range(7)]
                for v in range(7)]
        model.add(grid(rows), "wood", mottled(HONEY * (1.0 - .06 * i), .1, .02, i), sheet=True)
        model.add(box((b - a, y1 - y0, thick - .2), ((a + b) / 2, my, top - thick / 2 - .1)), "wood",
                  HONEY * .82, bevel=.5)
        # Tinta y rayones de años de uso.
        rng = random.Random(i + int(x0))
        for _ in range(9):
            x, y = rng.uniform(a + 12, b - 12), rng.uniform(y0 + 8, y1 - 8)
            turn, long = rng.uniform(0, 3), rng.uniform(3, 9)
            model.add(box((long, .14, .02), (x, y, top + .01), turn), "painted", HONEY * .5)
    under = top - thick
    for y in (y0 + 10, y1 - 10):
        model.add(tube([(x0 + 10, y, under - 2), (x1 - 10, y, under - 2)], 1.4, 12), "steel", METAL)
    model.add(box((x1 - x0 - 24, y1 - y0 - 40, 1), (mx, my, under - 6)), "painted", GREEN * .8,
              bevel=.3)
    for x, z, radius in spec["legs"]:
        model.add(tube([(x, -z, 1), (x, -z, under)], radius * .62, 16), "steel", METAL)
        model.add(tube([(x, -z, 0), (x, -z, 2.4)], radius * .95, 16), "plastic", BLACK, bevel=.3)
    return model.finish()


def support_books(spec):
    """Libro acostado: apilados sostienen la rampa."""
    model = Model("support_" + spec["kind"])
    w, d = spec["size"]
    book(model, (w - .2, d - .2, SEGMENT / 2 - .04), (0, 0, 0), 0, BLUE)
    book(model, (d + .4, w - 2.2, SEGMENT / 2 - .04), (0, 0, SEGMENT / 2), math.pi / 2, RED)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def notebooks(model, x0, x1, top, half):
    """Cuadernos espiralados, uno junto al otro."""
    mx = (x0 + x1) / 2
    width = (2 * half + .4) / 2
    for side, tone in ((-1, BLUE), (1, RED)):
        y = side * width / 2
        model.add(box((x1 - x0 - .8, width - .8, top - .5), (mx + .3, y, (top - .1) / 2)), "paper",
                  SHEET)
        for z in (.12, top - .18):
            model.add(box((x1 - x0 - .2, width - .4, .24), (mx, y, z)), "painted",
                      mottled(tone, .08, .4), bevel=.08)
        model.add(box((5.2, 5.5, .05), (mx + 1, y, top - .05)), "paper", SHEET)
        model.add(box((.7, width - .3, .1), (mx, y, top - .05)), "cloth", tone * .5)
        for i in range(15):
            model.add(ring((x0 + .75, y - width / 2 + .9 + i * .59, top / 2 - .05), top / 2 - .08, .07,
                           "Y", 5, 14), "steel", STEEL)


def pencilcase(model, x0, x1, top, half):
    """Cartuchera de tela con cierre."""
    mx = (x0 + x1) / 2
    rows = []
    for i in range(33):
        v = -1 + i / 16
        y = v * (half + .2)
        end = (1 - abs(v) ** 14)
        row = [(x0 - .05, y, 0)]
        for k in range(17):
            u = -1 + k / 8
            row.append((mx + (x1 - x0 + .1) / 2 * u, y,
                        .05 + (top - .1) * ((1 - abs(u) ** 10) * end) ** .6))
        row.append((x1 + .05, y, 0))
        rows.append(row)
    model.add(grid(rows), "cloth",
              lambda co: YELLOW if abs(abs(co.y) - 6.5) < .7 else mottled(GREEN, .12, .6)(co),
              angle=70)
    model.add(box((.7, 2 * half - 2, .06), (mx, 0, top - .05)), "steel", STEEL)
    model.add(box((1.0, 2.4, .08), (mx + .6, -half + 4, top - .04), .4), "steel", STEEL * 1.1)


def markers(model, x0, x1, top, half):
    """Marcadores acostados con sus tapas."""
    radius = top / 2 - .03
    count = 7
    step = (x1 - x0) / count
    tones = (RED, BLUE, GREEN, ORANGE, VIOLET, YELLOW, BLACK * 2)
    for i in range(count):
        x = x0 + step * (i + .5)
        flip = -1 if i % 2 else 1
        low, high = -half - 1.4, half + 1.4
        model.add(tube([(x, low, radius), (x, 1.0, radius), (x, high, radius)], radius, 16),
                  "plastic", SHEET if i % 2 else tones[i] * .9, angle=50)
        cap = (high - 5.5, high + .4) if flip > 0 else (low - .4, low + 5.5)
        model.add(tube([(x, cap[0], radius + .02), (x, cap[1], radius + .02)], radius + .02, 16),
                  "plastic", tones[i], angle=50)
        model.add(tube([(x, -1.2, radius + .02), (x, 0, radius + .02), (x, 1.2, radius + .02)],
                       radius + .02, 16), "plastic", tones[i], angle=50)


OBSTACLES = {"notebooks": notebooks, "pencilcase": pencilcase, "markers": markers}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_eraser")
    m.add(box((2.4, 1.7, 1.4), (0, -1.25, 0)), "plastic", mottled(SHEET, .12, 1.2), bevel=.3,
          segments=3)
    m.add(box((2.44, 2.6, 1.44), (0, .8, 0)), "paper", BLUE, bevel=.08)
    m.add(box((2.46, .5, 1.46), (0, .2, 0)), "paper", SHEET)
    made.append(loose(m))

    m = Model("loose_sharpener")
    m.add(box((1.8, 2.8, 1.5), (0, 0, 0)), "steel", STEEL * 1.1, bevel=.16)
    m.add(box((1.1, 2.5, .1), (.1, 0, .76), .12), "steel", METAL * .8, bevel=.03)
    m.add(tube([(.1, 0, .78), (.1, 0, .92)], .3, 12), "steel", STEEL)
    m.add(tube([(0, -1.42, 0), (0, -1.38, 0)], .5, 16), "painted", BLACK * .6)
    made.append(loose(m))

    m = Model("loose_chalk")
    m.add(tube([(0, -2.2, 0), (0, -2.0, 0), (0, 2.0, 0), (0, 2.2, 0)], [.42, .5, .46, .32], 14),
          "plaster", mottled(SHEET, .1, 2.0), angle=50)
    made.append(loose(m))

    m = Model("loose_gluestick")
    m.add(lathe([(.9, 0), (1, .1), (1, .9), (.92, 1), (.92, 3.5), (1, 3.55), (1, 5.3), (.9, 5.4),
                 (.001, 5.4)], sides=28), "plastic", lambda co: ORANGE if co.z < 1 or co.z > 3.5
          else SHEET, angle=50)
    m.add(lathe([(.94, 1.5), (.94, 2.9)], sides=28), "paper", BLUE, angle=60)
    made.append(loose(m))

    m = Model("loose_paperball")
    m.add(ball(1.7, (0, 0, 0), (1, 1, 1), .16, 3, 8.0, 3.2), "paper", mottled(SHEET, .15, 1.0),
          angle=12)
    made.append(loose(m))
    return made


# --- Ambiente ----------------------------------------------------------------
def big_blackboard():
    """Pizarrón con marco, repisa y cuentas de tiza; el dorso apoya en Y = 0 y mira a +Y."""
    model = Model("big_blackboard")
    w, h = 300, 72
    rows = [[(-w / 2 + w * i / 60, 1.6, h * j / 16) for i in range(61)] for j in range(17)]
    model.add(grid(rows), "stone", mottled(BOARD, .35, .05, 2.0, BOARD * 1.35), facing=(0, 1, 0))
    for z in (-1.5, h + 1.5):
        model.add(box((w + 8, 4, 4), (0, 1.8, z)), "wood", HONEY * .8, bevel=.5)
    for x in (-w / 2 - 2, w / 2 + 2):
        model.add(box((4, 4, h + 6), (x, 1.8, h / 2)), "wood", HONEY * .8, bevel=.5)
    model.add(box((w, 9, 1.6), (0, 5, -4)), "wood", HONEY * .75, bevel=.4)
    for i in range(5):
        model.add(tube([(-60 + i * 17, 6, -2.6), (-53 + i * 17, 6.5, -2.6)], .7, 8), "plaster",
                  (SHEET, YELLOW, SHEET, ORANGE, SHEET)[i])
    model.add(box((16, 5, 4), (70, 6, -1.2)), "wood", RED, bevel=.6)
    chalk = SHEET * .9

    def line(points, thick=.55, tone=chalk):
        model.add(tube([(-x, 1.75, z) for x, z in points], thick, 5, flat=.4), "plaster", tone)

    # Dibujos: una casa, un sol, una suma con puntos y un circuito con flechas.
    line([(-130, 14), (-130, 40), (-114, 56), (-98, 40), (-98, 14), (-130, 14)])
    line([(-130, 40), (-98, 40)])
    line([(-118, 14), (-118, 28), (-110, 28), (-110, 14)])
    line([(-70 + 8 * math.cos(a), 52 + 8 * math.sin(a)) for a in
          (math.tau * k / 20 for k in range(21))], tone=YELLOW)
    for k in range(8):
        a = math.tau * k / 8
        line([(-70 + 11 * math.cos(a), 52 + 11 * math.sin(a)),
              (-70 + 16 * math.cos(a), 52 + 16 * math.sin(a))], tone=YELLOW)
    line([(-28, 44), (-20, 52), (-20, 28)])
    line([(-4, 40), (8, 40)])
    line([(2, 34), (2, 46)])
    line([(20, 44), (28, 52), (28, 28)])
    line([(42, 43), (54, 43)])
    line([(42, 36), (54, 36)])
    line([(66 + 8 * math.sin(a), 46 + 6 * math.cos(a)) for a in (-1.2, -.6, 0, .6, 1.2, 1.7)]
         + [(64, 28), (78, 28)])
    line([(100 + 26 * math.cos(a) + 4 * math.cos(3 * a), 36 + 17 * math.sin(a)) for a in
          (math.tau * k / 40 for k in range(41))], tone=ORANGE)
    line([(100 + 17 * math.cos(a) + 3 * math.cos(3 * a), 36 + 9 * math.sin(a)) for a in
          (math.tau * k / 40 for k in range(41))], tone=ORANGE)
    return model.finish()


def bg_map():
    """Mapa inventado en rollo."""
    model = Model("bg_map")

    def land(co):
        value = noise.fractal(Vector((co.x * .045 + 5, co.z * .06, 2.0)), 1.0, 2.0, 4)
        if value < .02:
            return BLUE.lerp(SHEET, .45)
        return (GREEN, YELLOW, ORANGE, GREEN * 1.2)[int((value + noise.noise(co * .03) + 2) * 5) % 4]

    rows = [[(-48 + 96 * i / 64, 1.0, 4 + 56 * j / 40) for i in range(65)] for j in range(41)]
    model.add(grid(rows), "paper", land, facing=(0, 1, 0))
    model.add(box((102, .8, 62), (0, .5, 32)), "paper", SHEET)
    for z in (1, 63):
        model.add(tube([(-54, 1.4, z), (54, 1.4, z)], 1.6, 12), "wood", HONEY * .8)
    return model.finish()


def bg_chart():
    """Lámina de formas y colores."""
    model = Model("bg_chart")
    model.add(box((60, 1, 62), (0, .5, 31)), "paper", SHEET, bevel=.2)
    for i in range(3):
        for j in range(3):
            x, z = -18 + i * 18, 14 + j * 18
            tone = (RED, BLUE, YELLOW, GREEN, ORANGE, VIOLET)[(i * 2 + j) % 6]
            sides = (3, 4, 32, 6, 5)[(i + j * 3) % 5]
            model.add(tube([(x, 1.0, z), (x, 1.5, z)], 6.4, sides), "painted", tone, angle=30)
    return model.finish()


def bg_drawings():
    """Cartelera de corcho con dibujos de los chicos."""
    model = Model("bg_drawings")
    model.add(box((190, 1.6, 52), (0, .8, 26)), "hay", linear("#A8825A"))
    for x in (-96, 96):
        model.add(box((3, 3, 56), (x, 1.4, 26)), "wood", HONEY * .8, bevel=.3)
    for z in (-1, 53):
        model.add(box((195, 3, 3), (0, 1.4, z)), "wood", HONEY * .8, bevel=.3)
    rng = random.Random(9)
    tones = (RED, BLUE, YELLOW, GREEN, ORANGE, VIOLET)
    for i in range(12):
        x, z = -80 + (i % 6) * 32, 15 + (i // 6) * 23
        turn = rng.uniform(-.08, .08)
        model.add(box((25, .3, 18), (x, 1.9, z), 0, turn), "paper", SHEET * rng.uniform(.88, 1.0))
        a, b = rng.choice(tones), rng.choice(tones)
        model.add(box((21, .2, 4), (x, 2.1, z - 5.5), 0, turn), "painted", GREEN)
        model.add(tube([(x - 5, 2.0, z + 1), (x - 5, 2.25, z + 1)], 4, 4 if i % 2 else 20), "painted", a,
                  angle=30)
        model.add(tube([(x + 6, 2.0, z + 3), (x + 6, 2.25, z + 3)], 2.6, 16), "painted", b, angle=30)
        model.add(ball(.8, (x, 2.4, z + 8), detail=1), "plastic", RED)
    return model.finish()


# --- Objetos grandes ---------------------------------------------------------
def big_teacherdesk():
    model = Model("big_teacherdesk")
    model.add(box((130, 62, 2.4), (0, 0, 30.8)), "wood", mottled(HONEY * .8, .1, .03), bevel=.6)
    for x in (-46, 46):
        model.add(box((34, 54, 27), (x, 0, 16)), "wood", mottled(HONEY * .7, .1, .04), bevel=.5)
        for z in (8, 17, 25):
            for y in (-27.4, 27.4):
                model.add(box((29, 1, 7.4), (x, y, z)), "wood", HONEY * .78, bevel=.4)
                model.add(tube([(x - 4, y * 1.05, z), (x + 4, y * 1.05, z)], .6, 8), "steel", METAL)
    model.add(box((60, 1.6, 22), (0, -22, 19)), "wood", HONEY * .72)
    return model.finish()


def big_pupil():
    """Pupitre común, del tamaño real."""
    model = Model("big_pupil")
    model.add(box((66, 40, 1.8), (0, 0, 27)), "wood", mottled(HONEY, .1, .05), bevel=.6)
    model.add(box((58, 32, .8), (0, 0, 21)), "painted", GREEN * .85, bevel=.2)
    for x in (-29, 29):
        for y in (-16, 16):
            model.add(tube([(x, y, 0), (x, y, 26)], 1.0, 12), "steel", METAL)
            model.add(tube([(x, y, 0), (x, y, 1.6)], 1.4, 12), "plastic", BLACK)
        model.add(tube([(x, -16, 21), (x, 16, 21)], .8, 10), "steel", METAL)
    book(model, (15, 20, 2.0), (-14, 0, 27.9), .2, RED)
    book(model, (13, 17, 1.6), (-13, 0, 29.9), -.1, YELLOW)
    model.add(box((17, 22, .3), (12, -2, 28.05), -.15), "paper", SHEET)
    pencil(model, (18, -10, 28.6), (24, 6, 28.6), .5, YELLOW)
    return model.finish()


def big_backpack(name, tone, trim):
    model = Model(name)
    fabric = mottled(tone, .14, .3)

    def lump(size, center, tint, seed=0.0):
        rows = []
        for j in range(17):
            v = j / 16
            row = []
            for i in range(33):
                a = math.tau * i / 32
                c, s = math.cos(a), math.sin(a)
                puff = (abs(c) ** 4 + abs(s) ** 4) ** -.25
                shrink = (1 - abs(2 * v - 1) ** 5) ** .4 if 0 < v < 1 else .05
                sag = 1 + .05 * noise.noise((c * 2, s * 2 + seed, v * 3))
                row.append((center[0] + c * puff * size[0] / 2 * shrink * sag,
                            center[1] + s * puff * size[1] / 2 * shrink * sag,
                            center[2] + size[2] * (v - .5)))
            rows.append(row)
        model.add(grid(rows), "cloth", tint, angle=80)

    lump((23, 13, 31), (0, 0, 15.6), fabric)
    lump((18, 7, 13), (0, -7.4, 9.5), mottled(trim, .12, .3), 3.0)
    model.add(tube([(math.cos(a) * 9.4, -6.6, 17 + math.sin(a) * 10.4)
                    for a in (math.pi * k / 16 for k in range(17))], .32, 6), "steel", STEEL)
    model.add(tube([(-7, -11, 14.2), (7, -11, 14.2)], .3, 6), "steel", STEEL)
    model.add(box((.9, .4, 3), (5, -11.4, 12.8)), "plastic", BLACK, bevel=.1)
    model.add(tube([(-3, 3, 30.4), (-2, 3, 34), (2, 3, 34), (3, 3, 30.4)], .8, 8), "cloth", trim)
    for x in (-6.5, 6.5):
        model.add(tube([(x * .8, 6, 28), (x, 9.6, 23), (x * 1.1, 9.6, 12), (x * 1.3, 6, 4)], 1.5, 8,
                       flat=.45), "cloth", trim)
    return model.finish()


def big_apple():
    model = Model("big_apple")
    rows = []
    for j in range(21):
        t = math.pi * j / 20
        r = 4.0 * math.sin(t) * (1.06 - .1 * math.cos(t))
        z = 4 - 3.7 * math.cos(t) - (1.3 * math.exp(-(math.sin(t) * 3) ** 2) if j > 10 else
                                    -.6 * math.exp(-(math.sin(t) * 3) ** 2))
        rows.append((max(r, .001), z))
    model.add(lathe(rows, sides=32), "ceramic", mottled(RED, .3, .5, 2.0), angle=80)
    model.add(tube([(0, 0, 6.2), (.4, 0, 8.6)], .26, 6), "bark", WOOD_DARK)
    bm = bmesh.new()
    leaf(bm, (.3, 0, 7.8), 3.4, .5, .3)
    model.add(bm, "leaf", GREEN, sheet=True)
    return model.finish()


def big_bin():
    model = Model("big_bin")
    model.add(lathe([(7, 0), (7.2, .4), (9, 21.4), (9.4, 21.8), (9, 22.2), (8.6, 21.4), (6.8, .9),
                     (.001, .9)]), "painted", BLUE * .8, angle=50)
    rng = random.Random(1)
    for i in range(9):
        model.add(ball(3.4, (rng.uniform(-4, 4), rng.uniform(-4, 4), 17 + i * .7), (1, 1, 1), .16, 2,
                       i, 3.0), "paper", SHEET, angle=12)
    return model.finish()


def big_abacus():
    model = Model("big_abacus")
    for x in (-19, 19):
        model.add(box((2.6, 4, 28), (x, 0, 14)), "wood", HONEY, bevel=.5)
        model.add(box((4, 12, 2.4), (x, 0, 1.2)), "wood", HONEY, bevel=.5)
    model.add(box((40, 4, 2.4), (0, 0, 27.6)), "wood", HONEY, bevel=.5)
    tones = (RED, YELLOW, GREEN, BLUE, ORANGE)
    for r in range(5):
        z = 5 + r * 4.6
        model.add(tube([(-19, 0, z), (19, 0, z)], .3, 8), "steel", STEEL)
        split = (3, 6, 2, 7, 5)[r]
        for i in range(9):
            x = -15.6 + i * 2.7 if i < split else 16 - (9 - i - 1) * 2.7
            model.add(ball(1.9, (x, 0, z), (.68, 1, 1), 0, 3), "wood", tones[r], angle=80)
    return model.finish()


def big_lunchbox():
    model = Model("big_lunchbox")
    model.add(box((26, 18, 13), (0, 0, 6.6)), "plastic", ORANGE, bevel=2.2, segments=4)
    model.add(box((26.4, 18.4, .7), (0, 0, 9)), "plastic", SHEET)
    for x in (-6, 6):
        model.add(box((3.4, 1.2, 4), (x, -9.4, 9)), "plastic", SHEET, bevel=.4)
    model.add(tube([(-7, 0, 13), (-6.4, 0, 16.4), (6.4, 0, 16.4), (7, 0, 13)], .9, 10), "plastic",
              SHEET)
    return model.finish()


def big_geometry():
    """Escuadra y compás sobre el pupitre."""
    model = Model("big_geometry")
    for a, b in (((-16, -9), (18, -9)), ((-16, -9), (-16, 13)), ((-16, 13), (18, -9))):
        dx, dy = b[0] - a[0], b[1] - a[1]
        long = math.hypot(dx, dy)
        model.add(box((long + 2, 3.2, .5), ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, .3),
                      math.atan2(dy, dx)), "plastic", YELLOW, bevel=.1)
    for i in range(16):
        model.add(box((.2, 1.2 if i % 5 else 2.0, .04), (-14 + i * 2, -9.8, .58)), "painted", BLACK)
    for end in ((22, 6), (14, 10)):
        model.add(tube([(8, -2, 1), (end[0], end[1], .7)], [.7, .25], 8), "steel", STEEL)
    model.add(ball(1.2, (8, -2, 1), detail=2), "steel", STEEL)
    return model.finish()


def big_notebook():
    model = Model("big_notebook")
    for side in (-1, 1):
        rows = [[(side * (24 * i / 12), -16 + 32 * j / 8,
                  .5 + 1.1 * math.sin(math.pi * min(1.0, (i / 12) * 1.15)) ** .6)
                 for i in range(13)] for j in range(9)]
        model.add(grid(rows), "paper", SHEET, sheet=True, angle=80)
        model.add(box((24.6, 33, .4), (side * 12.4, 0, .2)), "painted", GREEN, bevel=.1)
        for k in range(9):
            model.add(box((18, .22, .05), (side * 12.5, -12 + k * 3, 1.66)), "painted", BLUE)
    pencil(model, (-14, -9, 2.4), (9, 7, 2.4), .75, RED)
    return model.finish()


def big_globe():
    model = Model("big_globe")

    def land(co):
        value = noise.fractal(Vector((co.x, co.y, co.z)) * .13 + Vector((3, 1, 7)), 1.0, 2.0, 4)
        return mottled(YELLOW * .8, .3, .4)(co) if value > .12 else BLUE

    model.add(ball(9.2, (0, 0, 15.5), detail=5), "painted", land, angle=80)
    model.add(lathe([(7.0, 0), (7.4, .6), (6.0, 1.8), (1.4, 2.8), (1.0, 5.2), (.001, 5.4)]), "wood",
              WOOD_DARK, angle=50)
    arch = [(math.sin(a) * 10.6, 0, 15.5 - math.cos(a) * 10.6)
            for a in (math.pi * k / 20 * 1.05 for k in range(21))]
    model.add(tube(arch, .55, 8), "steel", STEEL)
    model.add(tube([(0, 0, 4.8), (0, 0, 26.2)], .35, 8), "steel", STEEL)
    return model.finish()


def small_models():
    made = [clip(), dust()]
    m = Model("shaving")
    rows = [[(math.cos(a) * r, math.sin(a) * r, .1 + a * .12 + (r - .5) * .4)
             for r in (.5, .9, 1.25)] for a in (k * .45 for k in range(13))]
    m.add(grid(rows), "wood", lambda co: RED if co.x ** 2 + co.y ** 2 > 1.3 else HONEY * 1.2, sheet=True)
    made.append(m.finish())
    m = Model("chalkbit")
    m.add(ball(.35, (0, 0, .2), (1.3, 1, .8), .4, 1, 2.0), "plaster", SHEET)
    made.append(m.finish())
    return made


def main():
    reset()
    platforms = {item["name"]: item for item in DATA["platforms"]}
    made = [platform_desk(item) for item in platforms.values()]
    made.append(support_books(DATA["supports"]))
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    spots = [(x, z) for x in range(-360, 361, 180) for z in (-300, -150, 0, 150, 300)]
    made += [
        room(RECT, 130, WALL, {"s": [(c - 55, c + 55, 46, 100) for c in (-300, -100, 100, 300)]},
             skirting=HONEY * .7, band=(34, GREEN * .95, "painted")),
        ceiling(RECT, 130, linear("#DAD6CA")), ceiling_lights(spots, 130, "#FFF3DE", (70, 24)),
        window_frame("bg_window", 110, 54, SHEET, panes=(3, 2)),
        door("bg_door", 54, 98, HONEY * .85, HONEY * .7, glass=True),
        big_blackboard(), bg_map(), bg_chart(), bg_drawings(), clock("wall_clock", 9, BLACK),
        big_teacherdesk(), big_globe(), big_apple(), book_stack("big_books", 5, BOOKS, seed=4),
        chair("big_chair", HONEY, METAL, metal=True), big_pupil(),
        big_backpack("big_backpack", BLUE, YELLOW), big_backpack("big_backpack_b", RED, GREEN),
        shelf("big_shelf", 120, 80, 26, HONEY * .85, BOOKS, 3, 8), big_bin(), big_abacus(),
        pencil_cup("big_cup", 5.4, 12, BLUE, BOOKS), big_notebook(), big_lunchbox(),
        big_geometry(), grove(linear("#6F8F45") * .62),
    ]
    made += small_models()
    export(TRACK, made)


main()
