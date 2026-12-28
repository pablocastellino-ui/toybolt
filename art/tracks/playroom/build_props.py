"""Modelos de la Sala de juguetes. Las medidas de muebles y saltos salen de
client/content/tracks/playroom/playroom.json.

Uso: blender --background --factory-startup --python art/tracks/playroom/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from room_kit import *  # noqa: E402,F403

TRACK = "playroom"
DATA = track_data(TRACK)
RECT = DATA["ground"]["rect"]

WALL, MINT, BIRCH = linear("#E0D2B6"), linear("#A3B7A4"), linear("#D3BC92")
RED, BLUE, GREEN = linear("#B25A48"), linear("#5F87A3"), linear("#7B9B6B")
YELLOW, ORANGE, ROSE = linear("#DDB458"), linear("#CB8350"), linear("#C99A90")
SHEET = linear("#ECE7DA")
TOYS = (RED, BLUE, GREEN, YELLOW, ORANGE, ROSE)


# --- Muebles ----------------------------------------------------------------
def platform_table(spec, color):
    """Mesa infantil: tapa con canto de color y patas redondas."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top, thick = -z1, -z0, spec["top"] - .1, spec["thickness"]
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    rows = [[(x0 + (x1 - x0) * i / 4, y0 + (y1 - y0) * j / 12, top) for i in range(5)]
            for j in range(13)]
    model.add(grid(rows), "wood", mottled(BIRCH, .09, .02), sheet=True)
    model.add(box((x1 - x0, y1 - y0, thick - .06), (mx, my, top - thick / 2 - .05)), "painted",
              color, bevel=.6)
    model.add(box((x1 - x0 - 22, y1 - y0 - 22, 4), (mx, my, top - thick - 2)), "wood",
              BIRCH * .8, bevel=.4)
    for x, z, radius in spec["legs"]:
        model.add(tube([(x, -z, 0), (x, -z, top - thick)], [radius * .7, radius], 20), "wood",
                  mottled(BIRCH * .92, .1, .08, x), angle=50)
        model.add(tube([(x, -z, 5), (x, -z, 8)], radius * .84, 20), "painted", color)
        model.add(tube([(x, -z, 0), (x, -z, 1.2)], radius * .82, 16), "plastic", BLACK)
    return model.finish()


def support_column(spec):
    """Taco cilíndrico de madera: se apilan hasta la calzada."""
    model = Model("support_" + spec["kind"])
    r = spec["size"][0] / 2
    model.add(tube([(0, 0, .04), (0, 0, SEGMENT - .04)], r, 24), "wood",
              mottled(BIRCH, .14, .3), bevel=.3, angle=50)
    model.add(tube([(0, 0, SEGMENT * .32), (0, 0, SEGMENT * .68)], r + .06, 24), "painted",
              BLUE * .95)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def rails(model, x0, x1, top, half):
    """Vías de tren de madera, cruzadas en el camino, una al lado de la otra."""
    count = 2
    step = (x1 - x0) / count
    for i in range(count):
        x = x0 + step * (i + .5)
        w = step - .3
        y0, y1 = -half - 3.0 + i * 1.5, half + 2.0 + i * 1.5
        body = top - .35
        model.add(box((w, y1 - y0, body), (x, (y0 + y1) / 2, body / 2)), "wood",
                  mottled(BIRCH, .14, .25, i), bevel=.2)
        # Los rieles: tres tiras que dejan dos ranuras.
        for dx, wide in ((-w * .41, w * .18), (0, w * .4), (w * .41, w * .18)):
            model.add(box((wide, y1 - y0, .5), (x + dx, (y0 + y1) / 2, top - .25)), "wood",
                      mottled(BIRCH * 1.05, .14, .25, i + 3), bevel=.1)
        model.add(tube([(x, y1, body / 2), (x, y1 + 2.0, body / 2)], .55, 12), "wood", BIRCH)
        model.add(tube([(x, y1 + 2.8, 0), (x, y1 + 2.8, body)], 1.2, 20), "wood", BIRCH, bevel=.1)
    model.add(box((1.0, 1.6, .1), ((x0 + x1) / 2, 0, top - .05)), "painted", RED)


def xylophone(model, x0, x1, top, half):
    """Xilofón: láminas de colores sobre dos listones."""
    count = 9
    mx, width = (x0 + x1) / 2, 2 * half + .6
    step = width / count
    for x in (x0 + 2.2, x1 - 2.2):
        model.add(box((1.4, width, top - .5), (x, 0, (top - .5) / 2)), "wood", WOOD, bevel=.15)
    for i in range(count):
        y = -width / 2 + step * (i + .5)
        reach = (x1 - x0) / 2 - .1 - .12 * i
        for side in (-1, 1):
            model.add(box((reach, step - .35, .45), (mx + side * reach / 2, y, top - .25)),
                      "painted", TOYS[i % 6] * 1.05)
            model.add(ball(.24, (mx + side * (reach - 1.4), y, top - .06), (1, 1, .4), detail=1),
                      "steel", STEEL)


def puzzle(model, x0, x1, top, half):
    """Bandeja de rompecabezas con las piezas puestas."""
    mx, length, width = (x0 + x1) / 2, x1 - x0 + .1, 2 * half + .4
    model.add(box((length, width, top - .3), (mx, 0, (top - .3) / 2)), "wood", BIRCH * .85,
              bevel=.12)
    nx, ny = 4, 8
    for i in range(nx):
        for j in range(ny):
            x = x0 + .2 + (length - .5) * (i + .5) / nx
            y = -width / 2 + .2 + (width - .4) * (j + .5) / ny
            sx, sy = (length - .5) / nx - .1, (width - .4) / ny - .1
            tone = TOYS[(i + j * 2) % 6]
            model.add(box((sx, sy, .3), (x, y, top - .16)), "painted", mottled(tone, .1, .5),
                      bevel=.07, segments=1)
            if i < nx - 1:
                model.add(tube([(x + sx / 2, y, top - .3), (x + sx / 2, y, top - .005)], .42, 14),
                          "painted", tone)


OBSTACLES = {"rails": rails, "xylophone": xylophone, "puzzle": puzzle}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_block")
    m.add(box((2.6, 2.6, 2.6), (0, 0, 0)), "wood", mottled(BIRCH, .12, .6), bevel=.22)
    for i, (n, tone) in enumerate((((1, 0, 0), RED), ((-1, 0, 0), BLUE), ((0, 1, 0), YELLOW),
                                   ((0, -1, 0), GREEN), ((0, 0, 1), ORANGE), ((0, 0, -1), BLUE))):
        size = [1.7 if not v else .06 for v in n]
        m.add(box(size, Vector(n) * 1.3), "painted", tone, bevel=.02, segments=1)
        inner = [.8 if not v else .08 for v in n]
        m.add(box(inner, Vector(n) * 1.31), "painted", SHEET)
    made.append(loose(m))

    m = Model("loose_duck")
    yellow = linear("#E8BE3E")
    m.add(ball(1.3, (0, 0, 0), (.95, 1.15, .75), .04, 3), "plastic", yellow, angle=80)
    m.add(ball(.82, (0, -.65, 1.25), detail=3), "plastic", yellow, angle=80)
    m.add(ball(.42, (0, -1.4, 1.15), (.9, 1, .4), detail=2), "plastic", ORANGE)
    m.add(tube([(0, 1.1, .3), (0, 1.75, .9)], [.6, .1], 12), "plastic", yellow)
    for side in (-1, 1):
        m.add(ball(.13, (side * .38, -1.3, 1.5), detail=1), "ceramic", BLACK)
        m.add(ball(.7, (side * 1.0, .2, .2), (.4, 1.1, .6), detail=2), "plastic", yellow * .95)
    made.append(loose(m))

    m = Model("loose_stackring")
    m.add(ring((0, 0, 0), 1.15, .55, sides=16, count=40), "plastic", BLUE, angle=80)
    made.append(loose(m))

    m = Model("loose_pawn")
    m.add(lathe([(.8, 0), (.8, .3), (.62, .5), (.4, 1.4), (.34, 2.0), (.58, 2.15), (.3, 2.3)],
                sides=24), "wood", mottled(RED, .1, .6), angle=50)
    m.add(ball(.56, (0, 0, 2.75), detail=3), "wood", mottled(RED, .1, .6), angle=80)
    made.append(loose(m))

    m = Model("loose_spinningtop")
    m.add(lathe([(.02, 0), (.2, .3), (1.2, 1.2), (1.2, 1.4), (.5, 1.85), (.16, 1.95), (.16, 2.7),
                 (.001, 2.75)], sides=32), "wood",
          lambda co: YELLOW if 1.05 < co.z < 1.5 else BLUE if co.z < 1.05 else RED, angle=50)
    made.append(loose(m))

    m = Model("loose_marble")
    m.add(ball(.8, (0, 0, 0), detail=3), "ceramic",
          lambda co: GREEN.lerp(SHEET, max(0.0, math.sin(co.x * 4 + co.z * 5)) ** 2), angle=80)
    made.append(loose(m))
    return made


# --- Trencito ----------------------------------------------------------------
def big_track():
    """Vía de madera en óvalo: piezas con dos ranuras, juntas a la vista."""
    model = Model("big_track")
    rx, half_z, radius = 97.5, 50.0, 57.5
    # Contorno: rectas al norte y sur, esquinas redondas. Medias anchuras 97.5 x 107.5.
    path = []
    hx, hy, r = rx, radius + half_z, radius
    corners = ((hx - r, hy - r, 0), (-hx + r, hy - r, 90), (-hx + r, -hy + r, 180),
               (hx - r, -hy + r, 270))
    for cx, cy, start in corners:
        path += [(cx + r * math.cos(math.radians(start + a)), cy + r * math.sin(math.radians(start + a)))
                 for a in range(0, 91, 9)]
    path.append(path[0])
    fine = [path[0]]
    for a, b in zip(path, path[1:]):
        n = max(1, round(math.dist(a, b) / 10))
        fine += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(1, n + 1)]
    outline = [(-6, 0), (-6, 1.2), (-4.6, 1.2), (-4.6, .8), (-3.2, .8), (-3.2, 1.2), (3.2, 1.2),
               (3.2, .8), (4.6, .8), (4.6, 1.2), (6, 1.2), (6, 0)]
    rows = []
    for i, (x, y) in enumerate(fine):
        a, b = fine[i - 1 if i else -2], fine[(i + 1) if i < len(fine) - 1 else 1]
        d = Vector((b[0] - a[0], b[1] - a[1])).normalized()
        rows.append([(x - d.y * u, y + d.x * u, z) for u, z in outline])
    grain = mottled(BIRCH, .16, .1)
    model.add(grid(rows), "wood", lambda co: grain(co), angle=30)
    for i in range(0, len(rows) - 1, 5):
        (x, y), row = fine[i], rows[i]
        across = Vector((row[-1][0] - row[0][0], row[-1][1] - row[0][1]))
        model.add(box((12.1, .25, .3), (x, y, 1.12), math.atan2(across.y, across.x)), "wood",
                  WOOD_DARK * .6)
    return model.finish()


def _wheels(model, spots, tone):
    for x in spots:
        for y in (-4.6, 4.6):
            model.add(tube([(x, y - .8, 2.2), (x, y + .8, 2.2)], 2.2, 24), "wood", tone, bevel=.2)
            model.add(tube([(x, y - .95, 2.2), (x, y + .95, 2.2)], .7, 12), "steel", STEEL)


def big_loco():
    model = Model("big_loco")
    _wheels(model, (-8, 0, 8), BLUE * .7)
    model.add(box((26, 8.4, 2.4), (0, 0, 3.6)), "wood", mottled(BIRCH, .1, .3), bevel=.4)
    model.add(tube([(-2, 0, 8.6), (12, 0, 8.6)], 4.0, 28), "wood", mottled(RED, .08, .3), bevel=.4)
    model.add(tube([(12, 0, 8.6), (12.8, 0, 8.6)], 3.2, 28), "painted", YELLOW, bevel=.2)
    model.add(box((9, 8.8, 11), (-7.5, 0, 10)), "wood", mottled(BLUE, .08, .3), bevel=.5)
    model.add(box((5, 9, 4.4), (-7.5, 0, 12.2)), "painted", SHEET, bevel=.3)
    model.add(box((11.5, 11, 1.4), (-7.5, 0, 16)), "wood", YELLOW, bevel=.5)
    model.add(lathe([(1.2, 0), (1.2, 2.4), (2.3, 5), (1.7, 5), (.001, 3)], (8.4, 0, 12.2), 20),
              "wood", BLACK * 1.6)
    model.add(ball(1.6, (2.6, 0, 12.6), (1, 1, .9), detail=2), "steel", YELLOW)
    return model.finish()


def big_wagon():
    model = Model("big_wagon")
    _wheels(model, (-7, 7), RED * .8)
    model.add(box((23, 8.4, 2.4), (0, 0, 3.6)), "wood", mottled(BIRCH, .1, .3), bevel=.4)
    for y in (-3.9, 3.9):
        model.add(box((22, .9, 5), (0, y, 7)), "wood", GREEN, bevel=.25)
    for x in (-10.6, 10.6):
        model.add(box((.9, 8.6, 5), (x, 0, 7)), "wood", GREEN, bevel=.25)
    rng = random.Random(6)
    for i in range(9):
        s = rng.uniform(3, 4)
        model.add(box((s, s, s), (-8 + (i % 5) * 4, -1.6 + 3.2 * (i // 5), 7.6 + i % 3 * .7),
                      rng.random() * 3, rng.random() * .5), "wood", TOYS[i % 6], bevel=.3)
    return model.finish()


def big_tunnel():
    """Túnel de bloques sobre la vía; la vía pasa a lo largo de X."""
    model = Model("big_tunnel")
    rows = []
    for k in range(25):
        a = math.pi * k / 24
        rows.append([(x, math.cos(a) * 10.5, 9.5 + math.sin(a) * 10.5) for x in (-20, 20)])
    # Cuerpo: bloque con arco; caras del frente como abanico entre arco y contorno.
    contour = [(18, 0), (18, 14), (18, 28), (9, 28), (0, 28), (-9, 28), (-18, 28), (-18, 14), (-18, 0)]
    inner = [(10.5, 0), (10.5, 9.5), (7.4, 16.9), (4, 19.2), (0, 20), (-4, 19.2), (-7.4, 16.9),
             (-10.5, 9.5), (-10.5, 0)]
    tint = mottled(GREEN, .14, .12)
    for x, face in ((-20, -1), (20, 1)):
        model.add(grid([[(x, y, z) for y, z in inner], [(x, y, z) for y, z in contour]]), "wood",
                  tint, facing=(face, 0, 0), angle=20)
    outside = grid([[(x, y, z) for y, z in contour] for x in (-20, 20)])
    model.add(outside, "wood", tint, angle=30, facing=(0, 0, 1))
    model.add(grid([[(x, y, z) for y, z in inner] for x in (-20, 20)]), "wood", GREEN * .5,
              angle=60, facing=(0, 0, -1))
    for x in (-20.4, 20.4):
        for k in range(9):
            a = math.pi * k / 8
            model.add(box((1.2, 4.6, 3.2), (x, math.cos(a) * 12.4, 9.4 + math.sin(a) * 12.4),
                          0, 0, a - math.pi / 2), "wood", YELLOW if k % 2 else RED, bevel=.3)
    for x, y in ((-10, 6), (6, -5), (13, 8)):
        model.add(lathe([(4.6, 0), (.2, 10), (.001, 10)], (x, y, 28), 20), "wood",
                  mottled(GREEN * .85, .12, .2), angle=50)
    return model.finish()


def big_station():
    """Estación de madera con andén, techo y reloj."""
    model = Model("big_station")
    model.add(box((64, 34, 3), (0, 0, 1.5)), "wood", mottled(BIRCH, .1, .06), bevel=.5)
    model.add(box((36, 18, 17), (0, 5, 11.5)), "wood", mottled(SHEET, .05, .1), bevel=.5)
    for x in (-11, 0, 11):
        tall = 11 if x == 0 else 7
        model.add(box((6, .8, tall), (x, -4.2, 3 + tall / 2 + (0 if x == 0 else 3))), "painted",
                  RED if x == 0 else BLUE, bevel=.2)
    for side in (-1, 1):
        model.add(box((42, 14, 1.8), (0, 5 + side * 5.6, 23), 0, 0, -side * .5), "wood",
                  mottled(RED, .1, .15), bevel=.4)
    model.add(box((5, 5, 8), (0, 5, 28)), "wood", SHEET, bevel=.4)
    model.add(tube([(0, 2.4, 28.5), (0, 2, 28.5)], 1.9, 24), "painted", BLACK)
    model.add(tube([(0, 2.1, 28.5), (0, 1.8, 28.5)], 1.6, 24), "painted", SHEET)
    for x in (-27, 27):
        model.add(tube([(x, -8, 3), (x, -8, 17)], 1.0, 12), "wood", BLUE)
        model.add(box((9, 15, 1.4), (x, -6, 17.5)), "wood", YELLOW, bevel=.4)
        model.add(box((12, 3.4, 1), (x, 2, 7)), "wood", WOOD, bevel=.3)
        for dx in (-4, 4):
            model.add(box((1.2, 3, 4), (x + dx, 2, 4.8)), "wood", WOOD, bevel=.2)
    return model.finish()


def big_town(name, body, roof, size, seed):
    """Casita de bloques: cuerpo, techo a dos aguas y puerta."""
    model = Model(name)
    w, d, h = size
    model.add(box((w, d, h), (0, 0, h / 2)), "wood", mottled(body, .1, .2, seed), bevel=.6)
    bm = bmesh.new()
    pts = [(x, y, z) for x in (-w / 2 - 1, w / 2 + 1)
           for y, z in ((-d / 2 - 1.4, h), (d / 2 + 1.4, h), (0, h + d * .55))]
    v = [bm.verts.new(p) for p in pts]
    for f in ((0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)):
        bm.faces.new([v[i] for i in f])
    model.add(bm, "wood", mottled(roof, .1, .2, seed), bevel=.5)
    model.add(box((w * .22, .5, h * .5), (0, -d / 2 - .1, h * .25)), "painted", roof * .8, bevel=.1)
    for x in (-w * .3, w * .3):
        model.add(box((w * .18, .5, h * .22), (x, -d / 2 - .1, h * .6)), "painted", SHEET, bevel=.1)
    return model.finish()


# --- Objetos grandes ---------------------------------------------------------
def big_toyshelf():
    """Mueble bajo de cubos con cajones de tela, juguetes y libros; abre hacia -Y."""
    model = Model("big_toyshelf")
    wood = mottled(BIRCH, .1, .03)
    w, d, h = 180, 28, 70
    for z in (3, 25, 47, 69):
        model.add(box((w, d, 2), (0, 0, z)), "wood", wood, bevel=.3)
    for i in range(6):
        model.add(box((2, d, h - 3), (-w / 2 + 1 + i * (w - 2) / 5, 0, h / 2 + 1)), "wood", wood,
                  bevel=.3)
    model.add(box((w - 2, .8, h - 4), (0, d / 2 - .4, h / 2)), "wood", BIRCH * .7)
    rng = random.Random(21)
    step = (w - 2) / 5
    for r in range(3):
        for c in range(5):
            x, z = -w / 2 + 1 + step * (c + .5), 4 + 22 * r
            kind = (c * 2 + r * 3) % 5
            tone = TOYS[(c + r * 2) % 6]
            if kind in (0, 3):
                model.add(box((step - 5, d - 5, 17), (x, -1, z + 8.6)), "cloth",
                          mottled(tone * .9, .1, .2), bevel=1.2)
                model.add(tube([(x - 5, -d / 2 + 1, z + 12), (x, -d / 2 - 1, z + 10.6),
                                (x + 5, -d / 2 + 1, z + 12)], .6, 6), "cloth", CREAM)
            elif kind == 1:
                at = x - step / 2 + 4
                while at < x + step / 2 - 5:
                    t, tall = rng.uniform(1.6, 3.6), rng.uniform(12, 17)
                    model.add(box((t - .15, d * .62, tall), (at + t / 2, -2, z + tall / 2)), "paper",
                              rng.choice(TOYS) * rng.uniform(.8, 1.1), bevel=.2, segments=1)
                    at += t
            elif kind == 2:
                for k in range(6):
                    s = 6.0
                    model.add(box((s, s, s), (x - 7 + (k % 3) * 6.4 + (k // 3) * 3 * (k < 5),
                                              -4, z + 3 + (k // 3) * 6.1), rng.uniform(-.15, .15)),
                              "wood", mottled(TOYS[k % 6], .1, .3), bevel=.4)
            else:
                model.add(ball(7.4, (x - 4, -2, z + 7.4), detail=4), "plastic",
                          lambda co, t=tone: t if math.sin(co.z * .9 + co.x * .5) > 0 else CREAM,
                          angle=80)
                model.add(lathe([(4, 0), (5.4, 11), (4.8, 11), (3.6, 1), (.001, 1)],
                                (x + 10, 0, z), 24), "plastic", tone * .8, angle=50)
    # Arriba, un barco y una pila de cajas.
    model.add(box((26, 10, 5), (-50, 0, 73)), "wood", RED, bevel=1.4)
    model.add(tube([(-50, 0, 75), (-50, 0, 98)], .7, 8), "wood", WOOD)
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(p) for p in ((-49, 0, 77.5), (-36, 0, 78.5), (-49, 0, 96))])
    bm.faces.new([bm.verts.new(p) for p in ((-51, 0, 77.5), (-51, 0, 92), (-61, 0, 78.5))])
    model.add(bm, "cloth", CREAM, facing=(0, -1, 0))
    for i, (s, x) in enumerate(((22, 40), (16, 42), (11, 39))):
        model.add(box((s, s * .8, 7), (x, 0, 73.6 + i * 7.1), .1 * i), "paper",
                  mottled(TOYS[i + 1], .08, .2), bevel=.5)
    return model.finish()


def big_teepee():
    """Carpa india de tela a franjas con cuatro varas; la entrada mira a -Y."""
    model = Model("big_teepee")
    base, high = 34.0, 74.0
    corners = [Vector((math.cos(a) * base, math.sin(a) * base, 0))
               for a in (math.radians(45 + 90 * i) for i in range(4))]
    apex = Vector((0, 0, high))
    for i, c in enumerate(corners):
        out = c.normalized()
        model.add(tube([c + out * 1.4, apex + out * 1.0, apex + (apex - c) * .22], [1.5, 1.2, 1.0],
                       10), "wood", mottled(BIRCH, .1, .2, i), angle=60)
    stripes = lambda co: ROSE if int(co.z / 6.0) % 3 == 1 else SHEET * .96
    for i in range(4):
        a, b = corners[i], corners[(i + 1) % 4]
        door_side = i == 2      # Entre 225 y 315 grados: mira a -Y.
        rows = []
        for j in range(15):
            t = j / 14 * .96
            left, right = a.lerp(apex, t), b.lerp(apex, t)
            row = []
            for k in range(13):
                u = k / 12
                p = left.lerp(right, u)
                p += (a + b).normalized() * -1.6 * math.sin(math.pi * u) * (1 - t)
                row.append(p)
            rows.append(row)
        face = (a + b).normalized() + Vector((0, 0, .4))
        if door_side:
            # Dos paños recogidos: el hueco se cierra hacia arriba.
            for part in (range(0, 7), range(6, 13)):
                half = []
                for j, row in enumerate(rows):
                    t = j / 14
                    pull = max(0.0, 1 - t / .72) * .8
                    pts = []
                    for k in part:
                        u = k / 12
                        edge = 0.0 if part[0] == 0 else 1.0
                        u2 = edge + (u - edge) * (1 - pull)
                        p = row[0].lerp(row[-1], u2)
                        pts.append(p + face.normalized() * .8 * math.sin(k * 2.4) * pull)
                    half.append(pts)
                for flip in (1, -1):
                    bm = grid(half)
                    model.add(bm, "cloth", stripes, angle=80, facing=face * flip)
        else:
            for flip in (1, -1):
                bm = grid([[p + face.normalized() * (.12 * flip) for p in row] for row in rows])
                model.add(bm, "cloth", stripes, angle=80, facing=face * flip)
    model.add(lathe([(.001, .5), (24, .5)], sides=32), "cloth", mottled(BLUE * .9, .1, .1))
    for x, y, tone in ((-9, 6, YELLOW), (8, 8, GREEN)):
        model.add(ball(8, (x, y, 5), (1.1, .9, .6), .06, 3), "cloth", tone, angle=80)
    return model.finish()


def big_beanbag():
    model = Model("big_beanbag")
    model.add(ball(22, (0, 0, 11), (1.05, 1, .52), .16, 4, 2.0, 1.4), "cloth",
              mottled(GREEN, .1, .1), angle=80)
    model.add(ball(15, (0, 10, 21), (1.1, .7, .75), .14, 4, 5.0, 1.6), "cloth",
              mottled(GREEN, .1, .1), angle=80)
    model.add(ball(1.4, (0, 12, 32), (1, 1, .5), detail=2), "plastic", CREAM)
    return model.finish()


def big_blocks():
    """Bloques de encastre de madera apilados: arco, cilindros y prismas."""
    model = Model("big_blocks")
    rng = random.Random(5)

    def put(size, at, tone, turn=0.0):
        model.add(box(size, at, turn), "wood", mottled(tone, .1, .2, at[0]), bevel=.5)

    put((10, 12, 12), (-17, 0, 6), BLUE)
    put((10, 12, 12), (13, 0, 6), RED)
    put((42, 12, 6), (-2, 0, 15), YELLOW)
    put((12, 12, 12), (-8, 0, 24), GREEN, .2)
    model.add(tube([(8, 0, 18), (8, 0, 30)], 5.4, 28), "wood", mottled(ORANGE, .1, .2), bevel=.5)
    put((12, 12, 12), (3, -11, 6), BIRCH, .5)
    model.add(tube([(22, -9, 4.4), (12, -14, 4.4)], 4.4, 28), "wood", mottled(ROSE, .1, .2),
              bevel=.5)
    return model.finish()


def big_dollhouse():
    """Casa de muñecas abierta por el frente (-Y): tres pisos con muebles."""
    model = Model("big_dollhouse")
    w, d = 80, 36
    wall = mottled(ROSE, .06, .05)
    for z in (1, 24, 46):
        model.add(box((w, d, 2), (0, 0, z)), "wood", mottled(BIRCH, .1, .05), bevel=.3)
    for x in (-w / 2 + 1, w / 2 - 1):
        model.add(box((2, d, 46), (x, 0, 24)), "wood", wall, bevel=.3)
    model.add(box((2, d - 2, 44), (6, 1, 24)), "wood", SHEET, bevel=.2)
    model.add(box((w, 1.4, 46), (0, d / 2 - .7, 24)), "wood", MINT, bevel=.2)
    for side in (-1, 1):
        model.add(box((50, d + 8, 2.4), (side * 21, 0, 58.6), 0, side * .52), "wood",
                  mottled(BLUE, .1, .08), bevel=.6)
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(p) for p in ((-w / 2, d / 2 - 1, 47), (w / 2, d / 2 - 1, 47),
                                            (0, d / 2 - 1, 69))])
    model.add(bm, "wood", SHEET, facing=(0, -1, 0))
    model.add(box((7, 7, 14), (22, 6, 64)), "wood", RED, bevel=.5)
    for x, z in ((-18, 36), (24, 36), (-18, 13), (24, 13)):
        model.add(box((12, .6, 11), (x, d / 2 - 1.6, z + 1)), "painted", SHEET)
        model.add(box((9.4, .7, 8.6), (x, d / 2 - 1.8, z + 1)), "glass", linear("#9DB7C4"))
    # Muebles: cama, mesa, sillón y ropero.
    model.add(box((20, 12, 4), (-22, 4, 27.5)), "wood", WOOD, bevel=.4)
    model.add(box((14, 11.6, 2.4), (-19, 4, 30.4)), "cloth", RED, bevel=.6)
    model.add(box((5, 9, 2.4), (-29, 4, 30.6)), "cloth", SHEET, bevel=.8)
    model.add(box((12, 8, 16), (28, 8, 33.4)), "wood", YELLOW, bevel=.4)
    model.add(tube([(-20, 0, 9.4), (-20, 0, 10.4)], 8, 28), "wood", BIRCH, bevel=.2)
    model.add(tube([(-20, 0, 2), (-20, 0, 9.4)], 1.4, 12), "wood", BIRCH)
    for x in (-31, -9):
        model.add(box((5, 5, 5), (x, 0, 4.6)), "wood", GREEN, bevel=.5)
    model.add(box((18, 9, 5), (24, 4, 5)), "cloth", BLUE, bevel=1.2)
    model.add(box((18, 3, 9), (24, 9, 8)), "cloth", BLUE, bevel=1.2)
    model.add(ball(5, (-4, 0, 50.5), (1, 1, .9), .06, 3), "cloth", YELLOW, angle=80)
    return model.finish()


def big_horse():
    """Caballo mecedor de madera; mira a +X."""
    model = Model("big_horse")
    wood = mottled(BIRCH, .12, .08)
    for y in (-8, 8):
        path = [(x, y, 1.2 + (x / 34) ** 2 * 8) for x in range(-34, 35, 4)]
        model.add(tube(path, 1.3, 10), "wood", mottled(RED, .1, .1), angle=60)
        for x, foot in ((-13, -19), (13, 19)):
            model.add(tube([(foot, y, 3.6), (x, y * .7, 21)], [1.7, 2.6], 12), "wood", wood,
                      angle=60)
    for x in (-17, 17):
        model.add(tube([(x, -8, 3.6), (x, 8, 3.6)], 1.1, 10), "wood", BLUE)
    model.add(ball(12, (0, 0, 25), (1.6, .72, .7), detail=4), "wood", wood, angle=80)
    model.add(tube([(13, 0, 27), (19, 0, 35), (21, 0, 42)], [6.6, 5.2, 4.2], 16), "wood", wood,
              angle=60)
    model.add(ball(5.4, (24, 0, 42.5), (1.6, .75, .85), detail=3), "wood", wood, angle=80)
    for y in (-2.4, 2.4):
        model.add(tube([(20.5, y, 45), (19.8, y * 1.2, 49)], [1.4, .3], 8), "wood", wood)
        model.add(ball(.75, (26, y * 1.7, 44), detail=2), "ceramic", BLACK)
    for i in range(9):
        t = i / 8
        model.add(ball(2.8, (17.5 - t * 6 + math.sin(t * 3) * 2, 0, 46 - t * 14), (.9, .8, 1.2), .2,
                       2, i), "cloth", linear("#8A5B3C"), angle=80)
    model.add(tube([(-18, 0, 27), (-24, 0, 25), (-26, 0, 16)], [2.4, 2.8, .8], 10), "cloth",
              linear("#8A5B3C"))
    model.add(ball(9, (-1, 0, 30.6), (1.1, .9, .42), detail=3), "cloth", mottled(BLUE, .1, .2),
              angle=80)
    model.add(tube([(17, -8, 40), (17, 8, 40)], .9, 10), "wood", RED)
    return model.finish()


def big_abacus():
    model = Model("big_abacus")
    for x in (-19, 19):
        model.add(box((2.4, 4, 30), (x, 0, 15)), "wood", mottled(BIRCH, .1, .1), bevel=.4)
        model.add(box((3.4, 14, 2.4), (x, 0, 1.2)), "wood", BIRCH, bevel=.5)
    model.add(box((41, 4, 2.4), (0, 0, 29.4)), "wood", BIRCH, bevel=.5)
    rng = random.Random(3)
    for r in range(5):
        z = 5 + r * 5
        model.add(tube([(-19, 0, z), (19, 0, z)], .35, 8), "steel", STEEL)
        gap = rng.randrange(2, 8)
        for i in range(9):
            x = -16.4 + i * 3.1 + (4.6 if i >= gap else 0)
            model.add(ball(1.9, (x, 0, z), (.76, 1, 1), detail=2), "wood", TOYS[r], angle=80)
    return model.finish()


def big_stool():
    model = Model("big_stool")
    model.add(lathe([(10, 0), (10.6, .5), (10.6, 1.8), (10, 2.3), (.001, 2.3)], (0, 0, 17.6)),
              "wood", mottled(BIRCH, .1, .08), angle=50)
    model.add(lathe([(8.4, 0), (8.0, .9), (.001, 1.4)], (0, 0, 19.8)), "cloth", RED, angle=60)
    for i in range(3):
        a = math.tau * i / 3
        model.add(tube([(math.cos(a) * 9.6, math.sin(a) * 9.6, 0),
                        (math.cos(a) * 6, math.sin(a) * 6, 18)], [1.1, 1.6], 12), "wood",
                  BIRCH * .9)
    return model.finish()


def big_stacker():
    """Torre de aros de mayor a menor."""
    model = Model("big_stacker")
    model.add(lathe([(8.6, 0), (9, .5), (9, 1.6), (8.4, 2.1), (.001, 2.1)]), "wood", BIRCH, angle=50)
    z = 2.0
    for i in range(5):
        r = 2.2 - i * .16
        model.add(ring((0, 0, z + r), 6.4 - i * .95, r, sides=14), "plastic", TOYS[i], angle=80)
        z += r * 1.75
    model.add(tube([(0, 0, 2), (0, 0, z + 1)], 1.3, 12), "wood", BIRCH)
    model.add(ball(2.6, (0, 0, z + 2.2), detail=3), "wood", ORANGE, angle=80)
    return model.finish()


def big_paint():
    """Caja de acuarelas con pincel."""
    model = Model("big_paint")
    model.add(box((34, 20, 1.4), (0, 0, .7)), "plastic", SHEET, bevel=.4)
    for side in (-1, 1):
        model.add(box((34, 1, 2.4), (0, side * 9.6, 1.4)), "plastic", SHEET, bevel=.3)
        model.add(box((1, 20, 2.4), (side * 16.6, 0, 1.4)), "plastic", SHEET, bevel=.3)
    for i in range(10):
        at = (-12 + (i % 5) * 6, 3.6 - (i // 5) * 6, 1.4)
        model.add(lathe([(2.5, 0), (2.5, .5), (1.7, .7), (.001, .35)], at, 24), "painted",
                  mottled((*TOYS, SHEET * .9, BLACK, MINT, RED * .6)[i], .2, .9), angle=50)
    model.add(tube([(-14, -7.4, 2.2), (6, -6.6, 2.2)], [.35, .6], 10), "wood", BLUE)
    model.add(tube([(6, -6.6, 2.2), (8.6, -6.5, 2.2)], .65, 10), "steel", STEEL)
    model.add(tube([(8.6, -6.5, 2.2), (10.6, -6.4, 2.2), (12.4, -6.3, 2.1)], [.6, .75, .06], 10),
              "cloth", linear("#6B4A35"))
    return model.finish()


def big_drawing():
    """Hoja con un dibujo infantil: casa, sol y pasto."""
    model = Model("big_drawing")
    model.add(box((30, 21, .1), (0, 0, .06)), "paper", SHEET)

    def stroke(points, tone, r=.28):
        model.add(tube([(x, y, .14) for x, y in points], r, 5, flat=.3), "painted", tone)

    stroke([(-9, -6), (-9, 1), (-1, 1), (-1, -6), (-9, -6)], RED)
    stroke([(-10, 1), (-5, 6), (0, 1)], BLUE)
    stroke([(-6, -6), (-6, -2.4), (-4, -2.4), (-4, -6)], BLUE)
    stroke([(8 + 2.4 * math.cos(a), 5 + 2.4 * math.sin(a)) for a in
            (math.tau * k / 16 for k in range(17))], YELLOW, .36)
    for k in range(8):
        a = math.tau * k / 8
        stroke([(8 + 3 * math.cos(a), 5 + 3 * math.sin(a)),
                (8 + 4.4 * math.cos(a), 5 + 4.4 * math.sin(a))], YELLOW)
    stroke([(-13 + k, -7.6 + (.9 if k % 2 else 0)) for k in range(27)], GREEN)
    return model.finish()


def big_shape():
    """Cubo de encajar formas."""
    model = Model("big_shape")
    model.add(box((20, 20, 12), (0, 0, 6)), "wood", mottled(BIRCH, .1, .1), bevel=.7)
    model.add(box((20.2, 20.2, 1.6), (0, 0, 11.4)), "wood", BLUE, bevel=.4)
    model.add(tube([(-5, 5, 12.1), (-5, 5, 12.3)], 3, 24), "painted", BLACK * .7)
    model.add(box((5.4, 5.4, .2), (5, 5, 12.25)), "painted", BLACK * .7)
    model.add(tube([(-5, -5, 12.1), (-5, -5, 12.3)], 3.4, 3), "painted", BLACK * .7)
    model.add(tube([(5, -5, 11), (5, -5, 16.5)], 2.9, 6), "wood", RED, bevel=.3)
    return model.finish()


def bg_garland():
    """Banderines contra la pared; el dorso apoya en Y = 0 y el frente mira a +Y."""
    model = Model("bg_garland")
    path = [(x, 1.0, 12 * (x / 90) ** 2) for x in range(-90, 91, 9)]
    model.add(tube(path, .4, 5), "cloth", CREAM)
    for i, (a, b) in enumerate(zip(path[::2], path[2::2])):
        bm = bmesh.new()
        mid = Vector(a).lerp(Vector(b), .5)
        bm.faces.new([bm.verts.new(p) for p in ((a[0] + 1.5, 1.3, a[2]), (b[0] - 1.5, 1.3, b[2]),
                                                (mid.x, 1.3, mid.z - 17))])
        model.add(bm, "cloth", TOYS[i % 6] * .9, facing=(0, 1, 0))
    return model.finish()


def small_models():
    made = []
    m = Model("confetti")
    m.add(box((1.1, .8, .05), (0, 0, .05), .3), "paper", mottled(ORANGE, .2, .5))
    made.append(m.finish())
    m = Model("bead")
    m.add(ring((0, 0, .3), .3, .26, sides=8, count=14), "wood", BLUE, angle=80)
    made.append(m.finish())
    m = Model("puzzlebit")
    m.add(box((2.0, 2.0, .3), (0, 0, .15)), "painted", mottled(GREEN, .15, .6), bevel=.06, segments=1)
    m.add(tube([(1.3, 0, 0), (1.3, 0, .3)], .45, 12), "painted", GREEN)
    m.add(tube([(0, 1.3, 0), (0, 1.3, .3)], .45, 12), "painted", GREEN)
    made.append(m.finish())
    made.append(dust(BIRCH * .8))
    return made


def main():
    reset()
    platforms = {item["name"]: item for item in DATA["platforms"]}
    made = [platform_table(platforms["table_a"], BLUE), platform_table(platforms["table_b"], RED),
            support_column(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    windows = [(c - 60, c + 60, 44, 102) for c in (-190, 10, 260)]
    made += [
        room(RECT, 130, WALL, {"s": windows}, skirting=SHEET, band=(40, MINT, "painted")),
        ceiling(RECT, 130, linear("#DAD6CA")),
        window_frame("bg_window", 120, 58, SHEET, curtain=YELLOW * .8),
        door("bg_door", 54, 98, SHEET, BLUE * .9),
        bg_garland(), picture("bg_picture", 60, 42, BIRCH, (BLUE, YELLOW, SHEET, GREEN), 1),
        picture("bg_picture_b", 46, 46, RED, (ORANGE, SHEET, MINT, ROSE), 4),
        big_toyshelf(), big_track(), big_loco(), big_wagon(), big_tunnel(), big_station(),
        big_town("big_town_a", YELLOW, RED, (18, 18, 18), 1),
        big_town("big_town_b", SHEET, BLUE, (24, 16, 15), 2),
        big_teepee(), teddy("big_bear", BLUE), big_beanbag(), big_blocks(), big_dollhouse(),
        big_horse(), big_abacus(), toybox("big_toybox", BIRCH, MINT, TOYS),
        beach_ball("big_ball", (SHEET, RED, SHEET, BLUE, SHEET, YELLOW), GREEN), big_stool(),
        big_stacker(), big_paint(), big_drawing(), big_shape(),
        pencil_cup("big_cup", 5.4, 12, YELLOW, TOYS), grove(linear("#6F8F45") * .62),
    ]
    made += small_models()
    export(TRACK, made)


main()
