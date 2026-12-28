"""Modelos del Hospital, en tono de juguete. Las medidas de muebles y saltos salen de
client/content/tracks/hospital/hospital.json.

Uso: blender --background --factory-startup --python art/tracks/hospital/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from room_kit import *  # noqa: E402,F403

TRACK = "hospital"
DATA = track_data(TRACK)
RECT = DATA["ground"]["rect"]

WALL, AQUA, METAL = linear("#E4E8E6"), linear("#A9C9BF"), linear("#9BA1A3")
TEAL, BLUE, ROSE = linear("#5F9C93"), linear("#7F9FBC"), linear("#D79E92")
AMBER, GREY, SHEET = linear("#D99A4E"), linear("#6E7678"), linear("#DCE0DB")


def wheel(model, at, radius=2.0):
    x, y, z = at
    model.add(tube([(x, y - .7, z), (x, y + .7, z)], radius, 20), "plastic", BLACK, bevel=.2)
    model.add(tube([(x, y - .85, z), (x, y + .85, z)], radius * .45, 12), "steel", METAL)


def cross(model, center, size, depth, color, axis="Y"):
    """Cruz de primeros auxilios, verde agua: no la roja, que es un emblema protegido."""
    x, y, z = center
    for w, h in ((size, size * .32), (size * .32, size)):
        dims = (w, depth, h) if axis == "Y" else (w, h, depth)
        model.add(box(dims, (x, y, z)), "painted", color)


# --- Muebles ----------------------------------------------------------------
def platform_gurney(spec):
    """Camilla: colchoneta con sábana, bastidor de caños y ruedas."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top, thick = -z1, -z0, spec["top"] - .1, spec["thickness"]
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    nx, ny = 60, 20
    rows = [[(x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny, top
              - .06 * abs(math.sin(i * .9 + math.sin(j * .7) * 1.5)) ** 6) for i in range(nx + 1)]
            for j in range(ny + 1)]
    model.add(grid(rows), "cloth",
              lambda co: AQUA if abs(co.x - x0 - 70) < 5 or abs(co.x - x0 - 88) < 2 else SHEET,
              sheet=True, angle=80)
    model.add(box((x1 - x0, y1 - y0, thick - .2), (mx, my, top - thick / 2 - .1)), "cloth",
              SHEET * .95, bevel=1.2)
    under = top - thick
    for y in (y0 + 3, y1 - 3):
        model.add(tube([(x0 + 2, y, under - 1.6), (x1 - 2, y, under - 1.6)], 1.5, 12), "steel",
                  METAL)
        model.add(tube([(x0 + 12, y, 8), (x1 - 12, y, 8)], 1.2, 12), "steel", METAL)
    for x in (x0 + 3, mx, x1 - 3):
        model.add(tube([(x, y0 + 2, under - 1.6), (x, y1 - 2, under - 1.6)], 1.3, 12), "steel",
                  METAL)
    for x, z, radius in spec["legs"]:
        model.add(tube([(x, -z, 6.5), (x, -z, under - 1)], radius * .5, 14), "steel", METAL)
        model.add(tube([(x, -z, 5), (x, -z, 9)], radius * .8, 14), "plastic", GREY, bevel=.4)
        wheel(model, (x, -z, 4.0), 4.0)
    return model.finish()


def platform_counter(spec):
    """Mostrador de enfermería: frente verde agua, zócalo y tapa clara."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top = -z1, -z0, spec["top"] - .1
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    model.add(box((x1 - x0 - 6, y1 - y0 - 6, 4), (mx, my, 2)), "plastic", GREY)
    model.add(box((x1 - x0 - 3, y1 - y0 - 3, top - 6), (mx, my, 4 + (top - 6) / 2)), "painted",
              mottled(AQUA, .06, .03), bevel=.4)
    rows = [[(x0 + (x1 - x0) * i / 8, y0 + (y1 - y0) * j / 3, top) for i in range(9)]
            for j in range(4)]
    model.add(grid(rows), "stone", mottled(SHEET, .06, .06), sheet=True)
    model.add(box((x1 - x0, y1 - y0, 2.4), (mx, my, top - 1.25)), "stone", SHEET * .95, bevel=.5)
    count = 7
    step = (x1 - x0 - 8) / count
    for i in range(count):
        x = x0 + 4 + step * (i + .5)
        for y, side in ((y0 + 1.4, -1), (y1 - 1.4, 1)):
            model.add(box((step - 2, .8, 19), (x, y, 15)), "painted", WALL, bevel=.3)
            model.add(tube([(x - 5, y + side * 1.3, 22.4), (x + 5, y + side * 1.3, 22.4)], .5, 8),
                      "steel", METAL)
    return model.finish()


def support_steel(spec):
    model = Model("support_" + spec["kind"])
    model.add(tube([(0, 0, 0), (0, 0, SEGMENT)], 2.2, 18, caps=False), "steel", METAL)
    model.add(tube([(0, 0, SEGMENT - .5), (0, 0, SEGMENT)], 2.7, 18), "plastic", AQUA * .8)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def tubing(model, x0, x1, top, half):
    """Tubos corrugados atados, de lado a lado."""
    radius = top / 2
    count = 7
    step = (x1 - x0) / count
    for i in range(count):
        x = x0 + step * (i + .5)
        points = [(x, -half - 1.0 + (2 * half + 2) * k / 60, radius) for k in range(61)]
        radii = [radius * (1.0 if k % 2 else .86) for k in range(61)]
        model.add(tube(points, radii, 12), "plastic", (WALL, AQUA, BLUE)[i % 3], angle=20)
    for y in (-5.0, 1.0, 6.0):
        model.add(box((x1 - x0 - .4, 1.2, .12), ((x0 + x1) / 2, y, top - .06)), "plastic", TEAL)


def towels(model, x0, x1, top, half):
    """Toallas dobladas, una al lado de la otra."""
    count = 3
    width = (2 * half + .4) / count
    mx = (x0 + x1) / 2
    for i in range(count):
        y = -half - .2 + width * (i + .5)
        tone = (SHEET, AQUA, BLUE)[i]
        for k in range(3):
            tall = (top - .05) / 3
            model.add(box((x1 - x0 + .1, width - .25, tall - .02), (mx, y, tall * (k + .5))), "cloth",
                      mottled(tone, .1, .6, i), bevel=.22, segments=3)
        for x in (x0 + 1.5, x1 - 1.5):
            model.add(box((.6, width - .5, .05), (x, y, top - .05)), "cloth", tone * .7)
        model.add(box((1.2, width - .2, .1), (mx, y, top - .05)), "cloth", tone * .7)


def tray(model, x0, x1, top, half):
    """Bandeja de acero con gasas y curitas."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .6
    model.add(box((length, 2 * half + .6, .2), (mx, 0, .1)), "steel", METAL)
    for side in (-1, 1):
        model.add(box((.5, 2 * half + .6, top), (mx + side * (length / 2 - .25), 0, top / 2)),
                  "steel", METAL * 1.1, bevel=.12)
        model.add(box((length - 1, .5, top), (mx, side * (half + .05), top / 2)), "steel",
                  METAL * 1.1, bevel=.12)
    for i in range(3):
        for j in range(5):
            model.add(box((2.3, 3.3, top - .28), (mx - 2.7 + i * 2.7, -7.6 + j * 3.8, .16 + top / 2 - .1),
                          .04 * (i - j)), "cloth", (SHEET, SHEET * .95, AQUA)[(i + j) % 3], bevel=.15)


OBSTACLES = {"tubing": tubing, "towels": towels, "tray": tray}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_pill")
    outline = [(.001, -1.7), (.4, -1.6), (.62, -1.35), (.7, -1.0), (.7, 0)]
    for sign, tone in ((1, AMBER), (-1, SHEET)):
        bm = lathe([(r, z) for r, z in outline] if sign > 0 else
                   [(r, -z) for r, z in reversed(outline)], sides=24)
        bm.transform(Matrix.Rotation(math.pi / 2, 4, "X"))
        m.add(bm, "plastic", tone, angle=60)
    made.append(loose(m))

    m = Model("loose_pillbottle")
    m.add(lathe([(1.45, 0), (1.55, .15), (1.55, 3.7), (1.2, 4.0), (1.2, 4.2)], sides=32), "plastic",
          AMBER, angle=50)
    m.add(lathe([(1.6, 3.9), (1.6, 5.1), (1.5, 5.2), (.001, 5.2)], sides=32), "plastic", SHEET,
          angle=50)
    m.add(lathe([(1.58, .8), (1.58, 3.1)], sides=32), "paper",
          lambda co: SHEET if abs(co.z - 2) > .3 else TEAL, angle=60)
    made.append(loose(m))

    m = Model("loose_gauze")
    m.add(lathe([(.5, 0), (1.6, 0), (1.7, .15), (1.7, 2.45), (1.6, 2.6), (.5, 2.6)], sides=36),
          "cloth", mottled(SHEET, .1, 1.5), angle=50)
    m.add(box((1.8, .12, 2.4), (.9, 1.62, 1.3)), "cloth", SHEET)
    m.add(tube([(0, 0, -.0), (0, 0, 2.6)], .52, 16), "cloth", GREY)
    made.append(loose(m))

    m = Model("loose_bandage")
    m.add(box((1.8, 5.0, .22), (0, 0, 0)), "plastic", linear("#D9A57E"), bevel=.1)
    m.add(box((1.7, 1.7, .4), (0, 0, 0)), "cloth", SHEET, bevel=.08)
    for y in (-1.9, -1.4, 1.4, 1.9):
        for x in (-.5, 0, .5):
            m.add(tube([(x, y, .1), (x, y, .13)], .1, 8), "painted", linear("#A87450"))
    made.append(loose(m))

    m = Model("loose_cotton")
    m.add(ball(1.4, (0, 0, 0), (1, 1, 1), .13, 4, 6.0, 3.0), "cloth", mottled(SHEET, .12, 1.4),
          angle=80)
    made.append(loose(m))

    m = Model("loose_medbox")
    m.add(box((4.4, 6.0, 2.4), (0, 0, 0)), "paper", mottled(SHEET, .06, .4), bevel=.12)
    m.add(box((4.44, 1.1, 2.44), (0, -1.9, 0)), "painted", TEAL)
    cross(m, (0, .9, 1.2), 1.7, .06, TEAL, "Z")
    made.append(loose(m))
    return made


# --- Ambiente ----------------------------------------------------------------
def wall_part(name, length, holes=(), height=130):
    """Tabique con zócalo, friso y paños de vidrio, a lo largo de X."""
    model = Model(name)
    glass = [(a + length / 2, b + length / 2, 46, 92) for a, b in holes]
    from room_kit import _wall_pieces
    for u0, u1, v0, v1 in _wall_pieces(length, height, glass):
        model.add(box((u1 - u0, 8, v1 - v0), ((u0 + u1) / 2 - length / 2, 0, (v0 + v1) / 2)),
                  "plaster", mottled(WALL, .05, .012))
    for side in (-1, 1):
        model.add(box((length, .6, 38), (0, side * 4.2, 19)), "painted", mottled(AQUA, .05, .02))
        model.add(box((length + 1, 2.0, 4), (0, side * 5, 40)), "wood", WOOD_LIGHT, bevel=.5)
        model.add(box((length + 1, 1.6, 5), (0, side * 4.8, 2.5)), "plastic", GREY, bevel=.3)
    for a, b in holes:
        model.add(box((b - a, .8, 46), ((a + b) / 2, 0, 69)), "glass", linear("#A9C0C4"))
        for z in (46, 92):
            model.add(box((b - a + 4, 9.4, 2.4), ((a + b) / 2, 0, z)), "steel", METAL, bevel=.3)
        count = max(1, round((b - a) / 50))
        for i in range(count + 1):
            model.add(box((2.4, 9.4, 46), (a + (b - a) * i / count, 0, 69)), "steel", METAL,
                      bevel=.3)
    for x in (-length / 2, length / 2):
        model.add(box((3, 9.6, height), (x, 0, height / 2)), "plastic", AQUA * .85, bevel=.6)
    return model.finish()


def bg_lights():
    """Tubos fluorescentes en el techo, siguiendo los pasillos."""
    spots = [(x, -330) for x in range(-400, 401, 100)] + [(x, -120) for x in range(100, 401, 100)] \
        + [(x, 60) for x in range(100, 401, 100)] + [(x, 310) for x in range(-400, 401, 100)] \
        + [(x, y) for x in (-380, -260, -140) for y in (-140, -20, 100, 210)] \
        + [(20, y) for y in (-100, 0, 100)]
    return ceiling_lights(spots, 130)


def bg_doors():
    """Puerta vaivén doble con ojos de buey; el dorso apoya en Y = 0 y mira a +Y."""
    model = Model("bg_doors")
    for side in (-1, 1):
        x = side * 23.5
        model.add(box((46, 3, 100), (x, 1.5, 50)), "painted", mottled(TEAL, .06, .03), bevel=.5)
        model.add(tube([(x, 2.8, 68), (x, 3.6, 68)], 9.0, 32), "steel", METAL)
        model.add(tube([(x, 3.5, 68), (x, 3.8, 68)], 7.4, 32), "glass", linear("#B5C9CE"))
        model.add(box((42, .8, 16), (x, 3.2, 12)), "steel", METAL)
        model.add(box((8, .8, 20), (side * 6, 3.2, 46)), "steel", METAL, bevel=.2)
        model.add(box((6, 6, 106), (side * 50, 2, 53)), "steel", METAL, bevel=.4)
    model.add(box((106, 6, 6), (0, 2, 104)), "steel", METAL, bevel=.4)
    model.add(box((56, 4, 12), (0, 2, 116)), "plastic", SHEET, bevel=.5)
    model.add(box((50, 1, 8), (0, 4, 116)), "glow", linear("#6FC2A8") * .7)
    return model.finish()


def bg_sign():
    """Cartel colgado con flecha y cruz, sin texto; mira a +Y."""
    model = Model("bg_sign")
    model.add(box((56, 1.6, 20), (0, .8, 10)), "plastic", TEAL, bevel=.4)
    cross(model, (-17, 1.7, 10), 11, .3, SHEET)
    model.add(box((20, .3, 3), (8, 1.7, 10)), "painted", SHEET)
    for turn in (.8, -.8):
        model.add(box((9, .3, 2.6), (16, 1.7, 10 + (2.8 if turn > 0 else -2.8)), 0, turn),
                  "painted", SHEET)
    return model.finish()


# --- Objetos grandes ---------------------------------------------------------
def big_bed():
    """Cama de hospital con cabecera, barandas y ruedas."""
    model = Model("big_bed")
    for x in (-34, 34):
        for y in (-15, 15):
            wheel(model, (x, y, 2.4), 2.4)
            model.add(tube([(x, y, 3), (x * .8, y, 13)], 1.0, 10), "steel", METAL)
    model.add(box((84, 36, 3), (0, 0, 14)), "steel", METAL, bevel=.5)
    model.add(box((54, 35, 6), (14, 0, 18.4)), "cloth", SHEET, bevel=1.6, segments=3)
    model.add(box((34, 35, 6), (-26, 0, 23.0), 0, .38), "cloth", SHEET, bevel=1.6, segments=3)
    model.add(ball(8, (-32, 0, 30), (.75, 1.6, .42), .05, 3), "cloth", WALL, angle=80)
    model.add(box((40, 37.4, 3.4), (20, 0, 20.6)), "cloth", mottled(AQUA, .1, .1), bevel=1.4,
              segments=3)
    model.add(box((5, 37.6, 3.6), (0, 0, 20.7)), "cloth", SHEET, bevel=1.2)
    for x, tall in ((-45, 26), (45, 16)):
        model.add(box((2.4, 38, tall), (x, 0, 14 + tall / 2)), "plastic", WOOD_LIGHT, bevel=1.1,
                  segments=3)
        model.add(box((2.8, 26, tall * .3), (x, 0, 14 + tall * .72)), "plastic", TEAL, bevel=.6)
    for y in (-18.6, 18.6):
        for z in (23, 27.4):
            model.add(tube([(-14, y, z), (18, y, z)], .7, 8), "steel", METAL)
        for x in (-14, 2, 18):
            model.add(tube([(x, y, 14), (x, y, 27.4)], .7, 8), "steel", METAL)
    return model.finish()


def big_ivpole():
    model = Model("big_ivpole")
    for i in range(5):
        a = math.tau * i / 5
        model.add(tube([(0, 0, 4), (math.cos(a) * 11, math.sin(a) * 11, 3)], .8, 8), "steel", METAL)
        wheel(model, (math.cos(a) * 11, math.sin(a) * 11, 1.6), 1.6)
    model.add(tube([(0, 0, 3), (0, 0, 72)], .8, 12), "steel", METAL)
    for side in (-1, 1):
        model.add(tube([(0, 0, 72), (side * 6, 0, 72), (side * 7, 0, 74)], .5, 8), "steel", METAL)
        model.add(ball(4, (side * 6, 0, 62), (.95, .45, 1.7), .05, 3, side), "plastic",
                  linear("#CFE3E6") if side > 0 else linear("#E9D7A6"), angle=80)
    model.add(tube([(6, 0, 55), (7, -2, 40), (2, -4, 24), (6, -6, 14), (12, -8, 10)], .3, 8),
              "plastic", linear("#CFE3E6"))
    model.add(box((6, 5, 10), (0, -3, 42)), "plastic", SHEET, bevel=.6)
    model.add(box((4, .3, 3), (0, -5.6, 44)), "glow", linear("#5FC7A5") * .7)
    return model.finish()


def big_monitor():
    """Monitor en un carro; la pantalla mira a -Y."""
    model = Model("big_monitor")
    for x in (-8, 8):
        for y in (-7, 7):
            wheel(model, (x, y, 2), 2)
    model.add(box((22, 18, 2.4), (0, 0, 5)), "plastic", GREY, bevel=.6)
    model.add(tube([(0, 0, 6), (0, 0, 34)], 2.0, 14), "steel", METAL)
    model.add(box((20, 15, 1.6), (0, 0, 21)), "steel", METAL, bevel=.4)
    model.add(box((14, 10, 6), (0, 0, 25)), "plastic", SHEET, bevel=.8)
    model.add(box((30, 7, 22), (0, 0, 45)), "plastic", SHEET, bevel=1.4, segments=3)
    model.add(box((25, .4, 16), (0, -3.6, 46)), "painted", linear("#1C2B2E"))
    beat = [(-12, 0), (-7, 0), (-6, 1), (-5, 0), (-3.5, -1), (-2.5, 6), (-1.4, -3), (-.4, 0), (4, 0),
            (5, 1), (6, 0), (12, 0)]
    for z, tone in ((48, linear("#6FE0A8")), (42, linear("#6FC2E0"))):
        model.add(tube([(x, -3.9, z + h * (.6 if z == 42 else .75)) for x, h in beat], .28, 6), "glow",
                  tone)
    for i in range(4):
        model.add(ball(.8, (-9 + i * 3, -3.6, 36.2), detail=2), "plastic", (TEAL, AMBER, BLUE, ROSE)[i])
    return model.finish()


def big_wheelchair():
    """Silla de ruedas vacía; mira a -Y."""
    model = Model("big_wheelchair")
    for x in (-12, 12):
        model.add(ring((x, 3, 12), 11.4, .7, "X", 8, 48), "plastic", BLACK, angle=70)
        model.add(ring((x * 1.12, 3, 12), 9.6, .35, "X", 6, 40), "steel", METAL)
        for i in range(12):
            a = math.tau * i / 12
            model.add(tube([(x, 3, 12), (x, 3 + math.cos(a) * 11, 12 + math.sin(a) * 11)], .12, 4),
                      "steel", METAL)
        model.add(ring((x * .85, -12, 3), 2.4, .7, "X", 8, 20), "plastic", BLACK, angle=70)
        model.add(tube([(x * .85, 9, 37), (x * .85, 7, 34), (x * .85, 5, 16), (x * .85, -9, 15),
                        (x * .85, -13, 5)], .8, 8), "steel", METAL)
        model.add(tube([(x * .85, 9, 37), (x * .85, 13, 37.4)], 1.1, 10), "plastic", BLACK)
        model.add(box((2.6, 15, 1.6), (x * .88, -1, 23)), "plastic", BLACK, bevel=.5)
        model.add(tube([(x * .85, -8, 15), (x * .85, -8, 22)], .6, 8), "steel", METAL)
        model.add(box((8, 5, .8), (x * .45, -15, 3.4), 0, 0, .3), "plastic", GREY, bevel=.3)
    model.add(box((20, 17, 2.4), (0, -1, 15.6)), "cloth", TEAL, bevel=.9)
    model.add(box((20, 1.8, 18), (0, 6.6, 26), 0, 0, -.1), "cloth", TEAL, bevel=.7)
    return model.finish()


def big_seats():
    """Cuatro asientos de sala de espera; miran a -Y."""
    model = Model("big_seats")
    for x in (-40, 40):
        model.add(tube([(x, 0, 14), (x, 0, 1)], 1.3, 10), "steel", METAL)
        model.add(tube([(x, -11, 1), (x, 11, 1)], 1.2, 10), "steel", METAL)
    model.add(box((104, 3, 3), (0, 0, 14.4)), "steel", METAL, bevel=.4)
    for i in range(4):
        x = -39 + i * 26
        tone = TEAL if i % 3 else BLUE
        rows = []
        for j in range(17):
            t = j / 16
            y = -10 + 20 * min(1.0, t * 1.9) + max(0.0, t - .53) * 9
            z = 17.2 - 1.2 * math.sin(min(1.0, t * 1.9) * math.pi) + max(0.0, t - .5) * 42
            rows.append([(x + 11.4 * u, y - .9 * u * u * (t > .5), z + 1.3 * u * u * (t <= .5))
                         for u in (-1, -.7, -.35, 0, .35, .7, 1)])
        for shift in (0, -.9):
            model.add(grid([[(p[0], p[1], p[2] + shift) for p in row] for row in rows]), "plastic",
                      tone, angle=70, facing=(0, -1, 1) if shift == 0 else (0, 1, -1))
    return model.finish()


def big_plant():
    model = Model("big_plant")
    pot(model, 9.0, 15.0, WALL)
    bm = bmesh.new()
    rng = random.Random(2)
    for i in range(34):
        a = i * 2.4
        blade(bm, (math.cos(a) * 2.5, math.sin(a) * 2.5, 13), a, .12 + .02 * (i % 9),
              rng.uniform(22, 36), 4.4, rng.uniform(.15, .5))
    model.add(bm, "leaf", mottled(linear("#5E8A57"), .4, .16), angle=70, sheet=True)
    return model.finish()


def big_cabinet():
    """Vitrina de remedios; abre hacia -Y."""
    model = Model("big_cabinet")
    rng = random.Random(6)
    model.add(box((80, 2, 76), (0, 12, 38)), "painted", WALL * .9)
    for x in (-39, 39):
        model.add(box((2.4, 26, 76), (x, 0, 38)), "painted", WALL, bevel=.3)
    for z in (1.5, 24, 42, 59, 75):
        model.add(box((78, 26, 2), (0, 0, z)), "painted", WALL, bevel=.3)
    for side in (-1, 1):
        model.add(box((38, 1.2, 21), (side * 19.4, -12.6, 12.6)), "painted", AQUA, bevel=.4)
        model.add(tube([(side * 4, -14.4, 9), (side * 4, -14.4, 17)], .6, 8), "steel", METAL)
    colors = (AMBER, SHEET, TEAL, BLUE, ROSE, SHEET)
    for z in (25, 43, 60):
        x = -34.0
        while x < 33:
            w = rng.uniform(4, 7.5)
            tall = rng.uniform(7, 13)
            tone = rng.choice(colors)
            if rng.random() < .5:
                model.add(lathe([(w * .42, 0), (w * .45, .4), (w * .45, tall * .72),
                                 (w * .3, tall * .8), (w * .32, tall), (.001, tall)],
                                (x + w / 2, -3, z), 18), "plastic", tone, angle=50)
            else:
                model.add(box((w * .9, 9, tall), (x + w / 2, -2, z + tall / 2)), "paper", tone,
                          bevel=.2)
                cross(model, (x + w / 2, -6.6, z + tall * .6), w * .4, .1,
                      TEAL if tone is not TEAL else SHEET)
            x += w + 1.2
    return model.finish()


def big_cart():
    """Carro de curaciones de tres estantes."""
    model = Model("big_cart")
    for x in (-20, 20):
        for y in (-11, 11):
            wheel(model, (x, y, 2.2), 2.2)
            model.add(tube([(x, y, 3), (x, y, 38)], .9, 10), "steel", METAL)
    for z in (8, 21, 34):
        model.add(box((42, 24, 1.4), (0, 0, z)), "steel", METAL * 1.1, bevel=.4)
        for y in (-12, 12):
            model.add(tube([(-20, y, z + 3), (20, y, z + 3)], .5, 8), "steel", METAL)
    for i, (x, z) in enumerate(((-13, 8.8), (0, 8.8), (12, 8.8), (-12, 21.8), (4, 21.8))):
        model.add(box((10, 14, 8), (x, 0, z + 4)), "plastic", (TEAL, SHEET, BLUE, AMBER, AQUA)[i],
                  bevel=.7)
    for i in range(3):
        model.add(lathe([(3.4, 0), (3.6, .3), (3.6, 4.6), (3.4, 5), (1.0, 5)],
                        (-13 + i * 8, 4, 34.8), 24), "cloth", SHEET, angle=50)
    model.add(lathe([(4, 0), (6.4, 3), (6.8, 3.2), (3.8, .5), (.001, .5)], (12, -2, 34.8), 28), "steel",
              METAL * 1.1, angle=50)
    return model.finish()


def big_scale():
    """Balanza con tallímetro."""
    model = Model("big_scale")
    model.add(box((20, 24, 3.4), (0, 0, 1.9)), "painted", WALL, bevel=.8)
    model.add(box((17, 17, .5), (0, -2, 3.8)), "plastic", GREY, bevel=.2)
    model.add(tube([(0, 10, 3), (0, 10, 66)], 1.4, 12), "steel", METAL)
    model.add(tube([(0, 10, 38), (0, 6, 38)], 6.8, 32), "painted", TEAL, bevel=.5)
    model.add(tube([(0, 6.2, 38), (0, 5.8, 38)], 5.8, 32), "paper", SHEET)
    model.add(box((.6, .3, 5), (1.2, 5.6, 39.6), 0, .6), "painted", BLACK)
    model.add(box((3, .4, 24), (0, 8.4, 54)), "paper", SHEET)
    for i in range(12):
        model.add(box((1.6, .2, .3), (.4, 8.1, 44 + i * 1.8)), "painted", BLACK)
    model.add(box((3, 14, 1.0), (0, 3, 63)), "steel", METAL, bevel=.2)
    return model.finish()


def big_bin():
    model = Model("big_bin")
    model.add(lathe([(7.4, 0), (7.8, .5), (8.8, 20), (9.2, 20.4), (9.2, 22), (8.6, 23.4), (4, 24.6),
                     (.001, 24.8)]), "plastic", mottled(AQUA, .05, .1), angle=50)
    model.add(box((7, 5, 1.2), (0, -9.4, 1.4)), "plastic", BLACK, bevel=.4)
    cross(model, (0, -8.9, 13), 6, .5, SHEET)
    return model.finish()


def big_crutches():
    model = Model("big_crutches")
    for x in (-7, 7):
        for dx in (-2.4, 2.4):
            model.add(tube([(x + dx, 3, 52), (x + dx, 0, 24), (x, -5, 8)], .8, 8), "wood", WOOD)
        model.add(tube([(x, -5, 8), (x, -7, 0)], [.9, 1.2], 8), "plastic", BLACK)
        model.add(box((8, 2.6, 2.8), (x, 3, 52)), "cloth", GREY, bevel=1.0)
        model.add(tube([(x - 2.4, 1.2, 34), (x + 2.4, 1.2, 34)], 1.0, 8), "plastic", GREY)
    return model.finish()


def big_computer():
    """Pantalla y teclado de la recepción; miran a -Y."""
    model = Model("big_computer")
    model.add(box((26, 1.8, 16), (0, 0, 12)), "plastic", GREY, bevel=.6)
    model.add(box((24, .2, 14), (0, -1.0, 12)), "glow", linear("#7FB6BE") * .6)
    for i in range(4):
        model.add(box((9 + i * 2, .2, 1), (-4 + i * .8, -1.2, 16 - i * 2.4)), "glow", SHEET * .7)
    model.add(box((3, 2, 6), (0, 1, 3)), "plastic", GREY)
    model.add(box((11, 8, .8), (0, 0, .4)), "plastic", GREY, bevel=.3)
    model.add(box((22, 7, 1), (0, -9, .5)), "plastic", SHEET, bevel=.3)
    for r in range(4):
        for c in range(12):
            model.add(box((1.4, 1.2, .3), (-9 + c * 1.65, -11.2 + r * 1.5, 1.1)), "plastic",
                      WALL * .8)
    return model.finish()


def big_pillbottle():
    model = Model("big_pillbottle")
    model.add(lathe([(5.4, 0), (5.7, .5), (5.7, 13), (4.4, 14), (4.4, 15)]), "plastic", AMBER,
              angle=50)
    model.add(lathe([(5.6, 14.2), (5.6, 18), (5.2, 18.6), (.001, 18.6)]), "plastic", SHEET, angle=50)
    model.add(lathe([(5.78, 3), (5.78, 11.4)]), "paper",
              lambda co: TEAL if co.z > 10 else SHEET, angle=60)
    return model.finish()


def big_stethoscope():
    model = Model("big_stethoscope")
    path = [(0, 0, .7), (8, 5, .7), (18, 3, .7), (24, -6, .7), (18, -14, .7), (6, -14, .7), (-4, -8, .7)]
    smooth = []
    for i in range(len(path) - 1):
        p0, p1 = Vector(path[max(0, i - 1)]), Vector(path[i])
        p2, p3 = Vector(path[i + 1]), Vector(path[min(len(path) - 1, i + 2)])
        for k in range(6):
            t = k / 6
            smooth.append(.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                                + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    model.add(tube(smooth, .65, 8), "plastic", TEAL, angle=70)
    for side in (-1, 1):
        model.add(tube([(-4, -8, .7), (-10, -8 + side * 4, .8), (-18, -8 + side * 5, .8),
                        (-22, -8 + side * 2, 1.0)], .45, 8), "steel", METAL)
        model.add(ball(1.0, (-22, -8 + side * 2, 1.0), detail=2), "plastic", BLACK)
    model.add(lathe([(2.6, 0), (3, .4), (3, 1.4), (2.4, 1.9), (.001, 1.9)], (-1.5, .5, 0)), "steel",
              METAL * 1.1, angle=50)
    return model.finish()


def big_pillow():
    model = Model("big_pillow")
    model.add(ball(20, (0, 0, 5.4), (1.9, .85, .27), .03, 4), "cloth", SHEET, angle=80)
    return model.finish()


def small_models():
    made = []
    m = Model("cottonbit")
    m.add(ball(.7, (0, 0, .4), (1.2, 1, .7), .6, 2, 3.0, 3.0), "cloth", SHEET, angle=80)
    made.append(m.finish())
    m = Model("tablet")
    m.add(lathe([(.62, 0), (.7, .12), (.7, .32), (.6, .42), (.001, .44)], sides=14), "plastic",
          ROSE.lerp(SHEET, .4))
    made.append(m.finish())
    made.append(dust())
    made.append(clip())
    return made


def main():
    reset()
    platforms = {item["name"]: item for item in DATA["platforms"]}
    made = [platform_gurney(platforms["gurney"]), platform_counter(platforms["counter"]),
            support_steel(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    made += [
        room(RECT, 130, WALL, {"n": [(-355, -245, 48, 102), (45, 155, 48, 102)],
                               "s": [(95, 205, 48, 102)], "e": [(145, 255, 48, 102)],
                               "w": [(-85, 25, 48, 102)]}, skirting=GREY, band=(38, AQUA, "painted")),
        ceiling(RECT, 130, linear("#DDE2E0")), bg_lights(),
        wall_part("wall_a", 450, [(-190, -100), (120, 200)]),
        wall_part("wall_b", 390, [(80, 170)]),
        wall_part("wall_c", 394, [(-170, -110), (100, 180)]),
        wall_part("wall_d", 340, [(-140, -20), (40, 150)]),
        window_frame("bg_window", 110, 54, WHITE, panes=(4, 1), curtain=AQUA),
        door("bg_door", 50, 98, WOOD_LIGHT, METAL, glass=True), bg_doors(), bg_sign(),
        clock("wall_clock", 9, TEAL),
        big_bed(), big_ivpole(), big_monitor(), big_wheelchair(), big_seats(), big_plant(),
        big_cabinet(), big_cart(), big_scale(), big_bin(), big_crutches(), big_computer(),
        big_pillbottle(), big_stethoscope(), big_pillow(),
    ]
    made += small_models()
    export(TRACK, made)


main()
