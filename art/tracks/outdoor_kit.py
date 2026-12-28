"""Piezas de exteriores que comparten las pistas al aire libre (docs/flujo-escenarios.md): casas
vecinas, cercos, bancos, faroles, carteles y menudencias para sembrar.

Se importa en lugar de track_kit, que queda incluido. Las medidas están en unidades (40 = 1
metro).
"""
from track_kit import *  # noqa: F401,F403

WOOD, WOOD_DARK, WOOD_LIGHT = linear("#B98A5E"), linear("#84603F"), linear("#D2AE82")
BRICK, STONE = linear("#B07F68"), linear("#CFC6B4")
STEEL, BLACK, WHITE = linear("#A3A8AB"), linear("#2B2D30"), linear("#EDE9DF")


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


def facade_window(model, x, y, z, w, h, face=1, lit=False):
    model.add(box((w + 6, 3, h + 6), (x, y, z)), "wood", WHITE * .92, bevel=.6)
    model.add(box((w, 1, h), (x, y + face * 1.4, z)), "glass",
              linear("#FFD089") if lit else linear("#5E7286"))
    model.add(box((2.0, 1.2, h), (x, y + face * 2.0, z)), "wood", WHITE * .9)
    model.add(box((w, 1.2, 2.0), (x, y + face * 2.0, z)), "wood", WHITE * .9)
    model.add(box((w + 14, 7, 3), (x, y + face * 2, z - h / 2 - 4)), "stone", STONE, bevel=.5)


def neighbor(name="bg_neighbor", wall="#CDB9A3", roof="#8E5A4A", width=200, height=96):
    model = Model(name)
    half = width / 2
    model.add(box((width, 90, height), (0, 0, height / 2)), "plaster",
              mottled(linear(wall), .06, .02), bevel=1.0)
    gable(model, -half, half, -45, 45, height, 56, linear(roof), 12)
    for face in (-1, 1):
        for x, lit in ((-.6, False), (0, face > 0), (.6, False)):
            facade_window(model, x * half, face * 45.5, height - 40, 30, 34, face, lit)
    return model.finish()


def shed():
    """Galponcito de tablas; la puerta mira a +X."""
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


def board_fence():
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


def rail_fence(length=60.0, height=26.0, wood=WOOD):
    """Tramo de cerco de troncos, a lo largo de X: dos postes y tres travesaños."""
    model = Model("bg_railfence")
    model.add(tube([(-length / 2, 0, 0), (-length / 2, 0, height)], [2.6, 2.3], 10), "bark",
              mottled(wood * .8, .25, .2), angle=50)
    for i, z in enumerate((6, 14, 22)):
        model.add(tube([(-length / 2 - 2, (-1) ** i * .8, z), (0, .4, z + .7),
                        (length / 2 + 2, (-1) ** i * .8, z - .3)], [1.5, 1.35, 1.2], 9), "bark",
                  mottled(wood, .25, .2, i), angle=50)
    return model.finish()


def pine(name, height, spread, color, seed=0, count=420, size=20.0, bare=.2):
    """Pino: tronco recto y pisos de ramas que se achican hacia la punta. bare: parte del alto
    sin ramas."""
    rng = random.Random(seed)
    model = Model(name)
    model.add(tube([(0, 0, 0), (0, 0, height * .5), (0, 0, height * .97)],
                   [height * .032, height * .02, height * .004], 12), "bark",
              mottled(linear("#7A5C44"), .35, .2, seed), angle=60)
    spots = []
    levels = 11
    for level in range(levels):
        t = level / (levels - 1)
        z = height * (bare + (.96 - bare) * t)
        reach = spread * (1 - t) ** .8 + spread * .07
        share = max(5, round(count * (1 - t * .85) / (levels * .58)))
        for i in range(share):
            a = rng.uniform(0, math.tau)
            r = reach * rng.uniform(.35, 1.0) ** .6
            out = Vector((math.cos(a), math.sin(a), .25))
            value = rng.uniform(.75, 1.15) * (.55 + .45 * r / reach)
            spots.append((Vector((math.cos(a) * r, math.sin(a) * r,
                                  z - r * .32 + rng.uniform(-.03, .03) * height)), out,
                          Vector((value * rng.uniform(.9, 1.1), value, value))))
    cards(model, spots, size, color, seed + 1, (0, 0, height * (bare + .1)))
    return model.finish()


# --- Troncos y piedras -------------------------------------------------------
def log(model, start, end, radius, seed=0, sides=18, tone="#80614A", bumps=.06):
    """Tronco con corteza y los cortes a la vista, con sus anillos."""
    start, end = Vector(start), Vector(end)
    count = max(2, round((end - start).length / (radius * 1.6)))
    points = [start.lerp(end, i / count) for i in range(count + 1)]
    rng = random.Random(seed)
    radii = [radius * (1 + rng.uniform(-bumps, bumps)) for _ in points]
    radii[0] = radii[-1] = radius
    model.add(tube(points, radii, sides), "bark", mottled(linear(tone), .3, .3 / max(.4, radius * .2),
                                                          seed), angle=50)
    along = (end - start).normalized()
    for at, way in ((start, -1), (end, 1)):
        rings = lambda co, c=at: linear("#CFA873") * (.82 + .18 * math.sin((co - c).length
                                                                          / radius * 26))
        steps = [tube([at + along * way * .02, at + along * way * (.03 + .01 * k)],
                      radius * (.94 - k * .13), sides) for k in range(7)]
        for piece in steps:
            model.add(piece, "wood", rings)


def rock(name, size, seed=0, color="#A39C90", stretch=(1.2, 1, .75), moss=None):
    """Piedra grande, con musgo arriba si se pide."""
    model = Model(name)
    stone = mottled(linear(color), .28, .5 / size * 4, seed)

    def tint(co):
        base = stone(co)
        if moss is None:
            return base
        cover = noise.noise(co * (2.2 / size)) + (co.z / size - .55)
        return base.lerp(moss, min(1.0, max(0.0, cover * 2.2)))

    model.add(ball(size, (0, 0, size * .45), stretch, .5, 4, seed, 1.7), "stone", tint, angle=70)
    return model.finish()


# --- Mobiliario urbano -------------------------------------------------------
def bench(name, length=66.0, wood=WOOD, iron=None, back=True):
    """Banco de listones con costados de hierro; se mira desde -Y."""
    iron = iron if iron is not None else linear("#3E4A46")
    model = Model(name)
    for i in range(4):
        model.add(box((length, 3.6, 1.6), (0, -7 + i * 4.3, 17.6)), "wood",
                  mottled(wood * (.92 + .05 * (i % 3)), .14, .06, i), bevel=.4)
    if back:
        for i in range(3):
            model.add(box((length, 1.4, 4.2), (0, 9.6 + i * .9, 23.5 + i * 5.4), 0, 0, -.16), "wood",
                      mottled(wood * (.92 + .05 * (i % 3)), .14, .06, i + 5), bevel=.4)
    for x in (-length * .4, length * .4):
        model.add(tube([(x, -9, 0), (x, -8, 9), (x, -8.5, 16)], [1.5, 1.0, 1.4], 10), "steel", iron)
        model.add(tube([(x, 11, 0), (x, 8.5, 9), (x, 8.6, 17), (x, 11.8, 37)],
                       [1.5, 1.0, 1.3, .9], 10), "steel", iron)
        model.add(tube([(x, -9, 16), (x, 8.6, 16)], 1.0, 8), "steel", iron)
        if back:
            model.add(tube([(x, -8.5, 16), (x, -9.5, 25), (x, -5, 26.6), (x, 10, 26)], .9, 8),
                      "steel", iron)
    return model.finish()


def street_lamp(name, height=120.0, iron=None, lit=False):
    """Farol de columna con globo."""
    iron = iron if iron is not None else linear("#3E4A46")
    model = Model(name)
    model.add(lathe([(8, 0), (8.4, 1), (7.4, 4), (5.4, 6), (4.6, 14), (3.2, 17), (2.4, 24),
                     (1.8, height * .8), (2.8, height * .81), (2.0, height * .84),
                     (1.6, height * .9), (4.6, height * .92), (.001, height * .93)], sides=20),
              "steel", iron, angle=45)
    glow = linear("#FFE2AE") if lit else linear("#EDE8DC")
    model.add(ball(8, (0, 0, height * .98), detail=3), "glow" if lit else "ceramic", glow, angle=80)
    model.add(lathe([(4.6, height * 1.035), (2, height * 1.06), (.6, height * 1.1),
                     (.001, height * 1.1)], sides=20), "steel", iron, angle=45)
    return model.finish()


def bicycle(name, paint):
    """Bicicleta con canasto apoyada en su pie; mira a +X."""
    model = Model(name)
    for x in (-23, 23):
        model.add(ring((x, 0, 13), 12.2, .9, "Y", 10, 48), "plastic", BLACK, angle=80)
        model.add(ring((x, 0, 13), 11.0, .5, "Y", 8, 48), "steel", STEEL)
        for k in range(8):
            a = math.pi * k / 8
            model.add(tube([(x - 11 * math.cos(a), 0, 13 - 11 * math.sin(a)),
                            (x + 11 * math.cos(a), 0, 13 + 11 * math.sin(a))], .14, 5), "steel", STEEL)
        model.add(tube([(x, -2, 13), (x, 2, 13)], 1.2, 12), "steel", STEEL)
    joints = {"crank": (-3, 0, 11), "seat": (-9, 0, 30), "head": (15, 0, 32), "low": (16.6, 0, 27)}
    for a, b, r in (("crank", "seat", 1.1), ("crank", "low", 1.2), ("seat", "head", 1.0), ("head", "low", 1.3)):
        model.add(tube([joints[a], joints[b]], r, 12), "painted", paint)
    for side in (-1.8, 1.8):
        model.add(tube([(-3, side * .4, 11), (-23, side, 13)], .6, 8), "painted", paint)
        model.add(tube([(-9, side * .4, 29), (-23, side, 13)], .5, 8), "painted", paint)
        model.add(tube([(16.6, side * .5, 27), (18, side, 23), (23, side, 13)], .7, 8), "steel", STEEL)
    model.add(tube([(-9, 0, 30), (-10, 0, 35)], .7, 8), "steel", STEEL)
    model.add(ball(4.6, (-11, 0, 36), (1.5, .85, .4), .05, 3), "plastic", linear("#6B4630"), angle=80)
    model.add(tube([(15, 0, 32), (14, 0, 39)], .8, 8), "steel", STEEL)
    model.add(tube([(7, -11, 40), (14, -8, 41), (15, 0, 39.4), (14, 8, 41), (7, 11, 40)], .7, 8), "steel",
              STEEL)
    for y in (-11, 11):
        model.add(tube([(9, y * .97, 40.3), (4, y * 1.02, 39.6)], 1.1, 10), "plastic", linear("#6B4630"))
    model.add(box((13, 17, 10), (24, 0, 35)), "hay", linear("#B08A55"), bevel=1.2)
    model.add(box((11, 15, 1), (24, 0, 40.2)), "hay", linear("#5E4528"))
    model.add(tube([(-3, -1.4, 11), (-3, -2.2, 11)], 3.9, 24), "steel", STEEL)
    for y, dx in ((-3.6, 5.4), (3.6, -5.4)):
        model.add(tube([(-3, y * .7, 11), (-3 + dx, y, 7)], .5, 6), "steel", STEEL)
        model.add(box((4, 3.4, 1), (-3 + dx, y * 1.5, 7)), "plastic", BLACK, bevel=.2)
    model.add(tube([(-7, 2, 12), (-10, 9, .4)], .6, 8), "steel", STEEL)
    return model.finish()


# --- Menudencias para "scatter" ----------------------------------------------
def dry_leaf(name="leaf_dry", color="#C79A45"):
    model = Model(name)
    bm = bmesh.new()
    leaf(bm, (-1.2, 0, .08), 2.6, 0, .06, .1)
    model.add(bm, "leaf", mottled(linear(color), .3, 1.0), angle=60, sheet=True)
    return model.finish()


def pebble_bit(name="stone", color="#A8A196"):
    model = Model(name)
    model.add(ball(1.0, (0, 0, .3), (1, .85, .55), .4, 2, 7.0), "stone",
              mottled(linear(color), .25, 1.0))
    return model.finish()
