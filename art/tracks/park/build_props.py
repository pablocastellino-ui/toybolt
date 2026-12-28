"""Modelos del Parque. Las medidas de muebles y saltos salen de
client/content/tracks/park/park.json.

Uso: blender --background --factory-startup --python art/tracks/park/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from outdoor_kit import *  # noqa: E402,F403

TRACK = "park"
DATA = track_data(TRACK)

TURF = linear(DATA["ground"]["color"])
LEAF, OCHRE, RUST = linear("#7F9462"), linear("#B99A4A"), linear("#A8683E")
RED, BLUE, GREEN = linear("#B0503C"), linear("#4F7C9C"), linear("#5F8560")
YELLOW, CREAM, IRON = linear("#D9AE48"), linear("#E8DDC4"), linear("#3E4A46")


# --- Muebles ----------------------------------------------------------------
def platform_fort(spec):
    """Tarima del juego de madera: tablones, vigas y patas torneadas."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top, thick = -z1, -z0, spec["top"] - .1, spec["thickness"]
    plank_top(model, x0, x1, y0, y1, top, 1.6, linear("#B48F63"), width=12.0, gap=.5,
              family="planks", seed=3)
    for y in (y0 + 3, (y0 + y1) / 2, y1 - 3):
        model.add(box((x1 - x0 - 4, 3.4, 4.6), ((x0 + x1) / 2, y, top - 4)), "wood",
                  mottled(WOOD_DARK, .12, .06, y), bevel=.4)
    for x, z, radius in spec["legs"]:
        model.add(tube([(x, -z, 0), (x, -z, top - 1.6)], radius * .86, 16), "wood",
                  mottled(WOOD, .14, .1, x), angle=50)
        model.add(lathe([(radius * 1.4, 0), (radius * 1.3, 1.4), (.001, 1.6)], (x, -z, 0), 18),
                  "concrete", linear("#A8A296"), angle=50)
    return model.finish()


def platform_planter(spec):
    """Cantero de piedra con tierra; el césped de arriba lo pone una zona de la pista."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    bricks(model, x0, x1, -z1, -z0, 0.0, spec["top"] - .1, linear("#B1A58F"), seed=6,
           cap=linear("#BFB49E"), brick_size=(19.0, 7.0), bevel=.5)
    return model.finish()


def support_post(spec):
    """Tramo de poste cuadrado con zunchos."""
    model = Model("support_" + spec["kind"])
    w, d = spec["size"]
    model.add(box((w - .4, d - .4, SEGMENT), (0, 0, SEGMENT / 2)), "wood", mottled(WOOD, .12, .2))
    model.add(box((w, d, .6), (0, 0, SEGMENT / 2)), "steel", IRON * 1.6, bevel=.1)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def branches(model, x0, x1, top, half):
    """Ramas caídas, una al lado de la otra."""
    count = round((x1 - x0) / (top * .92))
    step = (x1 - x0) / count
    for i in range(count):
        x = x0 + step * (i + .5)
        radius = (top / 2 - .03) * (1 if i % 2 else .92)
        slide = [1.2, -.8, .4, -1.6, 1.8, -.2, .9][i % 7]
        path = [(x + .12 * math.sin(k * 1.3 + i), -half - .8 + slide + (2 * half + 1.8) * k / 10, radius)
                for k in range(11)]
        model.add(tube(path, [radius * (1 - .02 * k * (i % 2)) for k in range(11)], 12), "bark",
                  mottled(linear("#8A6B4D" if i % 2 else "#74583F"), .3, .7, i), angle=60)
        for end, way in ((path[0], -1), (path[-1], 1)):
            model.add(tube([end, (end[0], end[1] + way * .04, end[2])], radius * .8, 12), "wood",
                      linear("#CDAE7E"))
        tip = path[8 if i % 2 else 2]
        model.add(tube([tip, (tip[0] + .3, tip[1] + (3.4 if i % 2 else -3.4) , .4)], [.4, .14], 7),
                  "bark", linear("#74583F"))
    # Hilo de barrilete enganchado encima: da además la altura exacta en el medio del salto.
    span = x1 - x0 - .4
    for y in (-half * .3, half * .35):
        model.add(tube([(x0 + .2 + span * k / 16, y + .25 * math.sin(k * .9), top - .07) for k in range(17)],
                       .08, 8), "cloth", CREAM)


def kite(model, x0, x1, top, half):
    """Barrilete caído: dos paños sobre su armazón."""
    mx, length = (x0 + x1) / 2, x1 - x0
    model.add(box((length, 2 * half + .4, top - .5), (mx, 0, (top - .5) / 2)), "paper",
              mottled(CREAM, .08, .3), bevel=.3)
    colors = (RED, YELLOW, BLUE, CREAM)
    for i, (sx, sy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        rows = [[(mx + sx * length / 2 * u / 4, sy * (half + .2) * v / 8,
                  top - .06 - .3 * math.sin(math.pi * u / 4) * math.sin(math.pi * v / 8))
                 for u in range(5)] for v in range(9)]
        model.add(grid(rows), "cloth", mottled(colors[i], .08, .4), sheet=True, angle=80)
    model.add(tube([(mx, -half - 1.0, top - .1), (mx, 0, top - .1), (mx, half + 1.0, top - .1)], .1, 6),
              "wood", WOOD_LIGHT)
    model.add(tube([(x0 - .1, 0, top - .12), (x1, 0, top - .12)], .1, 6), "wood", WOOD_LIGHT)
    tail = [(mx + 1.6 * math.sin(k * .9), half + 1 + k * 1.3, .3) for k in range(11)]
    model.add(tube(tail, .1, 5), "cloth", CREAM)
    for k in range(2, 11, 2):
        x, y, z = tail[k]
        model.add(box((1.8, .7, .16), (x, y, z), k * .7), "cloth", colors[k % 3], bevel=.05)


OBSTACLES = {"branches": branches, "kite": kite}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_chestnut")
    m.add(ball(.95, (0, 0, 0), (1, 1, .88), .08, 3, 2.0), "ceramic",
          lambda co: linear("#CBB08A") if co.z < -.55 else mottled(linear("#7A3F22"), .2, 1.6)(co),
          angle=80)
    made.append(loose(m))

    m = Model("loose_frisbee")
    m.add(lathe([(2.3, 0), (2.36, .2), (2.2, .55), (1.7, .68), (.001, .7)], sides=40), "plastic", RED,
          angle=60)
    for r in (.6, 1.1, 1.5):
        m.add(ring((0, 0, .69), r, .05, sides=5, count=32), "plastic", CREAM)
    m.add(lathe([(.001, .45), (2.1, .3)], sides=40), "plastic", RED * .7)
    made.append(loose(m))

    m = Model("loose_tennisball")
    m.add(ball(1.35, (0, 0, 0), detail=4), "cloth", mottled(linear("#C9CE4A"), .08, 2.5), angle=80)
    seam = []
    for k in range(65):
        t = math.tau * k / 64
        v = Vector((math.cos(t) + .28 * math.cos(3 * t), math.sin(t) - .28 * math.sin(3 * t),
                    .9 * math.sin(2 * t))).normalized()
        seam.append(v * 1.35)
    m.add(tube(seam, .07, 5, caps=False), "plastic", CREAM)
    made.append(loose(m))

    m = Model("loose_paperboat")
    for flip in (1, -1):
        for s in (-1, 1):
            m.add(grid([[(0, -2.3, 1.1), (s * .95, 0, .75), (0, 2.3, 1.1)],
                        [(0, -1.2, 0), (s * .5, 0, 0), (0, 1.2, 0)]]), "paper", linear("#ECE8DC"),
                  facing=(s * flip, 0, 0), angle=20)
            m.add(grid([[(0, -1.3, .75), (s * .5, 0, .6), (0, 1.3, .75)], [(0, 0, 1.75)] * 3]), "paper",
                  linear("#E4DFD0"), facing=(s * flip, 0, .4), angle=20)
    made.append(loose(m))

    m = Model("loose_twig")
    bark = mottled(linear("#8A6744"), .3, 1.5)
    m.add(tube([(0, -2.7, 0), (.08, -1.0, .05), (-.06, .9, -.04), (.05, 2.7, .02)],
               [.3, .28, .24, .14], 7), "bark", bark)
    m.add(tube([(0, -.3, 0), (.2, .5, .12)], [.16, .07], 6), "bark", bark)
    made.append(loose(m))

    m = Model("loose_pebble")
    m.add(ball(.7, (0, 0, 0), (1, .9, .8), .35, 2, 4.0), "stone",
          mottled(linear("#9C968C"), .25, 1.4))
    made.append(loose(m))
    return made


# --- Naturaleza --------------------------------------------------------------
def big_oak():
    """Árbol viejo: raíces a la vista, tronco ancho, ramas gruesas y copa tupida."""
    rng = random.Random(17)
    model = Model("big_oak")
    bark = mottled(linear("#7D624A"), .4, .12)
    model.add(tube([(0, 0, -1), (0, 0, 8), (1, 0, 26), (2, 1, 60), (0, 3, 100), (0, 2, 122)],
                   [23, 18.5, 14, 12, 9.5, 5], 24), "bark", bark, angle=70)
    for i in range(10):
        a = math.tau * i / 10 + rng.uniform(-.2, .2)
        reach = rng.uniform(42, 66)
        bend = rng.uniform(-.5, .5)
        path, radii = [], []
        for k in range(9):
            t = k / 8
            r = 12 + reach * t
            path.append((math.cos(a + bend * t) * r, math.sin(a + bend * t) * r,
                         9 * (1 - t) ** 2.2 + 1.6 * math.sin(t * 9 + i) * (1 - t) - 1.3 * t))
            radii.append(6.6 * (1 - t) ** .8 + .7)
        model.add(tube(path, radii, 12), "bark", bark, angle=70)
    ends = []
    for i in range(9):
        a = math.tau * i / 9 + rng.uniform(-.2, .2)
        start = Vector((0, 2, rng.uniform(76, 108)))
        end = Vector((math.cos(a) * rng.uniform(55, 82), math.sin(a) * rng.uniform(55, 82),
                      rng.uniform(128, 176)))
        mid = start.lerp(end, .5) + Vector((0, 0, 7))
        model.add(tube([start, mid, end], [6, 3.6, 1.2], 10), "bark", bark, angle=70)
        ends.append(end)
    spots = []
    for end in ends:
        spots += clump(rng, end, 44, 105, .7)
    spots += clump(rng, (0, 0, 172), 62, 330, .7)
    cards(model, spots, 21.0, LEAF.lerp(OCHRE, .3), 18, (0, 0, 140))
    return model.finish()


def big_leafpile():
    """Montón de hojas secas."""
    rng = random.Random(4)
    model = Model("big_leafpile")
    model.add(ball(22, (0, 0, 0), (1.1, 1, .45), .25, 3, 3.0), "soil", linear("#8A5E36"), angle=80)
    for tone in (OCHRE, RUST, linear("#C2B59B")):
        bm = bmesh.new()
        for _ in range(130):
            a, r = rng.uniform(0, math.tau), 26 * math.sqrt(rng.random())
            z = 10.5 * max(0.0, 1 - (r / 24) ** 2) + .4
            leaf(bm, (math.cos(a) * r * 1.1, math.sin(a) * r, z), rng.uniform(4.0, 6.4),
                 rng.uniform(0, math.tau), rng.uniform(-.1, .5), rng.uniform(-.5, .5))
        model.add(bm, "leaf", mottled(tone, .25, .3), sheet=True, angle=60)
    return model.finish()


def big_pond():
    """Estanque con borde de piedras y plantas."""
    rng = random.Random(8)
    model = Model("big_pond")
    model.add(lathe([(74, 0), (75, 5.0), (70, 5.4), (68, .3), (.001, .2)], sides=56), "concrete",
              linear("#8E8778"), angle=40)
    for i in range(36):
        a = math.tau * i / 36
        size = rng.uniform(6.2, 7.6)
        model.add(ball(size, (math.cos(a) * 74, math.sin(a) * 74, 3.4), (1, 1, .62), .35, 2, i), "stone",
                  mottled(linear("#B1A892") * rng.uniform(.85, 1.08), .2, .2, i), angle=70)
    for a in (.6, 2.4, 2.7, 4.6):
        bm = bmesh.new()
        for k in range(16):
            at = (math.cos(a) * 62 + rng.uniform(-6, 6), math.sin(a) * 62 + rng.uniform(-6, 6), 2)
            blade(bm, at, rng.uniform(0, math.tau), .1, rng.uniform(16, 27), 1.3, rng.uniform(.1, .4))
        model.add(bm, "leaf", mottled(GREEN, .2, .1), sheet=True, angle=60)
        for k in range(3):
            x, y = math.cos(a) * 62 + k * 3 - 3, math.sin(a) * 62 + k
            model.add(tube([(x, y, 2), (x, y, 26 + k * 2)], .35, 6), "leaf", GREEN)
            model.add(tube([(x, y, 25 + k * 2), (x, y, 31 + k * 2)], 1.1, 10), "cloth",
                      linear("#6E4A30"), bevel=.3)
    for x, y, r in ((-30, 20, 9), (-18, 30, 7), (34, -18, 8), (24, -34, 6.4), (-40, -20, 7)):
        pad = [(x, y, 4.7)] + [(x + r * math.cos(b), y + r * math.sin(b), 4.6)
                              for b in (.3 + 5.7 * k / 20 for k in range(21))]
        bm = bmesh.new()
        v = [bm.verts.new(p) for p in pad]
        for k in range(1, 21):
            bm.faces.new((v[0], v[k], v[k + 1]))
        model.add(bm, "leaf", mottled(LEAF, .2, .2, x), sheet=True)
    for x, y in ((-28, 19), (33, -17)):
        for layer in range(2):
            bm = bmesh.new()
            for k in range(8):
                leaf(bm, (x, y, 5.2), 4.4 - layer, math.tau * k / 8 + layer * .4, .5 + layer * .5)
            model.add(bm, "painted", linear("#E3C3BC") if layer == 0 else CREAM, sheet=True)
    return model.finish()


def big_pondwater():
    """Agua aparte: no entra al mapa de luz."""
    model = Model("big_pondwater")
    rows = [[(math.cos(math.tau * i / 64) * r, math.sin(math.tau * i / 64) * r, 4.3)
             for i in range(65)] for r in (71, 60, 48, 36, 24, 12, .5)]
    model.add(grid(rows), "water", linear("#6FA39C"), sheet=True, angle=60)
    return model.finish()


def big_duckhouse():
    """Casita flotante con dos patos de juguete."""
    model = Model("big_duckhouse")
    model.add(box((34, 28, 2), (0, 0, .6)), "planks", mottled(WOOD, .12, .1), bevel=.4)
    model.add(box((18, 16, 12), (3, 2, 7.6)), "wood", mottled(CREAM, .06, .1), bevel=.4)
    model.add(tube([(3, -6.1, 5.4), (3, -6.4, 5.4)], 3.6, 20), "painted", BLACK)
    for side in (-1, 1):
        model.add(box((13.5, 21, 1.4), (3 + side * 5.4, 2, 16.6), 0, side * .6), "wood",
                  mottled(RED, .1, .1), bevel=.3)
    for x, y, turn in ((-26, -14, .5), (28, -20, 2.3)):
        c, s = math.cos(turn), math.sin(turn)
        at = lambda a, b, z: (x + a * c - b * s, y + a * s + b * c, z)
        model.add(ball(4.6, at(0, 0, 1.6), (1.1, 1.1, .7), .04, 3), "plastic", CREAM, angle=80)
        model.add(ball(2.7, at(3.6, 0, 6.6), detail=3), "plastic", GREEN, angle=80)
        model.add(tube([at(3, 0, 3), at(3.6, 0, 6)], [2.2, 1.7], 14), "plastic", GREEN, angle=80)
        model.add(ball(1.3, at(6.2, 0, 6.2), (1.2, 1.2, .4), detail=2), "plastic", YELLOW)
        for side in (-1, 1):
            model.add(ball(.42, at(5.0, side * 1.7, 7.6), detail=1), "ceramic", BLACK)
    return model.finish()


# --- Juegos ------------------------------------------------------------------
def big_slide():
    """Tobogán: arranca en el origen, a la altura de la tarima, y baja hacia +X."""
    model = Model("big_slide")
    high = 29.0
    line = []
    for k in range(25):
        t = k / 24
        x = -1 + 92 * t
        z = high if t < .08 else 3.0 + (high - 3.0) * (.5 + .5 * math.cos(math.pi * min(1, (t - .08) / .8)))
        line.append((x, z))
    shape = [(-12.4, 6.5), (-11.4, 7.0), (-10.4, 6.5), (-10, 1.2), (-8.5, .1), (8.5, .1), (10, 1.2),
             (10.4, 6.5), (11.4, 7.0), (12.4, 6.5)]
    top = [[(x, y, z + up) for y, up in shape] for x, z in line]
    model.add(grid(top), "plastic", mottled(RED, .06, .06), angle=60, facing=(0, 0, 1))
    under = [[(x, y * 1.01, z + up - .9) for y, up in shape] for x, z in line]
    model.add(grid(under), "plastic", RED * .8, angle=60, facing=(0, 0, -1))
    for row in (top[-1],):
        model.add(tube(row, .7, 8), "plastic", RED)
    for x in (34, 66):
        z = min(line, key=lambda p: abs(p[0] - x))[1]
        for y in (-8, 8):
            model.add(tube([(x, y * 1.4, 0), (x, y, z - .4)], 1.1, 10), "steel", YELLOW)
        model.add(tube([(x, -9, z * .5), (x, 9, z * .5)], .8, 8), "steel", YELLOW)
    return model.finish()


def big_fortroof():
    """Postes, techo a cuatro aguas y banderín de la torre; el origen es el centro de la tarima."""
    model = Model("big_fortroof")
    for x in (-52, 52):
        for y in (-62, 62):
            model.add(tube([(x, y, 0), (x, y, 72)], 2.8, 14), "wood", mottled(WOOD, .14, .1, x + y),
                      angle=50)
    for y in (-62, 62):
        model.add(box((110, 3, 5), (0, y, 68)), "wood", WOOD_DARK, bevel=.5)
    for x in (-52, 52):
        model.add(box((3, 126, 5), (x, 0, 68)), "wood", WOOD_DARK, bevel=.5)
    corners = [(-64, -74), (64, -74), (64, 74), (-64, 74)]
    for i in range(4):
        a, b = corners[i], corners[(i + 1) % 4]
        face = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 60)
        for flip, drop in ((1, 0), (-1, .9)):
            rows = [[(a[0] + (b[0] - a[0]) * u / 10 * (1) * 1.0, a[1] + (b[1] - a[1]) * u / 10, 68 - drop)
                     for u in range(11)]]
            for k in range(1, 9):
                t = k / 8 * .985
                rows.append([(p[0] * (1 - t), p[1] * (1 - t), 68 - drop + 44 * t + (.7 if k % 2 else 0))
                             for p in rows[0]])
            model.add(grid(rows), "wood", mottled(GREEN if flip > 0 else WOOD_LIGHT, .14, .06, i),
                      facing=[v * flip for v in face], angle=20)
    model.add(tube([(0, 0, 108), (0, 0, 136)], .9, 8), "steel", STEEL)
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(p) for p in ((.6, 0, 134), (.6, 0, 122), (21, 1.5, 128))])
    model.add(bm, "cloth", YELLOW, facing=(0, -1, 0))
    # Barandas en los costados que no cruza la calzada (el este), con un timón.
    for z in (9, 19):
        model.add(tube([(52, -62, z), (52, 62, z)], 1.2, 10), "wood", YELLOW)
    for k in range(9):
        y = -50 + k * 12.5
        model.add(tube([(52, y, 0), (52, y, 19)], .9, 8), "wood", RED if k % 2 else BLUE)
    model.add(ring((48.6, 0, 24), 6.4, .8, "X", 8, 32), "plastic", RED)
    for k in range(4):
        a = math.pi * k / 4
        model.add(tube([(48.6, -8.6 * math.cos(a), 24 - 8.6 * math.sin(a)),
                        (48.6, 8.6 * math.cos(a), 24 + 8.6 * math.sin(a))], .5, 6), "plastic", RED)
    return model.finish()


def big_swing():
    """Hamacas de caño con dos asientos."""
    model = Model("big_swing")
    for x in (-62, 62):
        for y in (-24, 24):
            model.add(tube([(x * 1.04, y, 0), (x, 0, 84)], 2.0, 12), "steel", mottled(BLUE, .1, .1))
        model.add(tube([(x * 1.02, -13, 38), (x * 1.02, 13, 38)], 1.3, 10), "steel", BLUE)
    model.add(tube([(-66, 0, 84), (66, 0, 84)], 2.2, 14), "steel", BLUE)
    for x, sway in ((-24, .16), (24, -.1)):
        for dx in (-8, 8):
            points = [(x + dx, 62 * t * math.sin(sway), 83 - 62 * t * math.cos(sway))
                      for t in (0, .5, 1)]
            model.add(tube(points, .5, 6), "steel", STEEL)
            model.add(ring((x + dx, 0, 83), 2.6, .5, "X", 6, 16), "steel", STEEL)
        y, z = 62 * math.sin(sway), 83 - 62 * math.cos(sway)
        model.add(box((20, 8.4, 1.6), (x, y, z), 0, 0, sway), "wood", RED if x < 0 else YELLOW, bevel=.6)
    return model.finish()


def big_seesaw():
    model = Model("big_seesaw")
    model.add(tube([(0, -7, 0), (0, -5, 13)], 1.6, 10), "steel", BLUE)
    model.add(tube([(0, 7, 0), (0, 5, 13)], 1.6, 10), "steel", BLUE)
    model.add(tube([(0, -7.4, 13), (0, 7.4, 13)], 1.8, 12), "steel", BLUE)
    slope = .17
    model.add(box((130, 9, 2.4), (0, 0, 15), 0, slope), "wood", mottled(YELLOW, .1, .06), bevel=.7)
    for x in (-50, 50):
        z = 16.4 - x * math.sin(slope)
        model.add(box((13, 11, 1.6), (x * 1.08, 0, z), 0, slope), "wood", RED, bevel=.6)
        h = x * .84
        hz = 16 - h * math.sin(slope)
        for y in (-4, 4):
            model.add(tube([(h, y, hz), (h, y, hz + 9)], .8, 8), "steel", STEEL)
        model.add(tube([(h, -5.4, hz + 9), (h, 5.4, hz + 9)], .9, 8), "plastic", BLACK)
    for x in (-60, 60):
        model.add(ring((x, 0, 0), 5.0, 1.8, "Y", 10, 24), "plastic", BLACK)
    return model.finish()


def big_carousel():
    """Calesita de empuje: plato de color y barandas."""
    model = Model("big_carousel")
    colors = (RED, YELLOW, BLUE, CREAM)
    model.add(lathe([(30, 2.4), (33, 3.0), (33, 5.4), (32, 6)], sides=48), "steel", STEEL, angle=40)
    for wedge in range(8):
        rows = [[(math.cos(math.tau * (wedge + i / 8) / 8) * r, math.sin(math.tau * (wedge + i / 8) / 8) * r, 6)
                 for i in range(9)] for r in (32, 22, 12, 1)]
        model.add(grid(rows), "painted", mottled(colors[wedge % 4], .08, .2), sheet=True)
    model.add(tube([(0, 0, 0), (0, 0, 30)], [4, 2.6], 18), "steel", BLUE)
    model.add(ball(4.4, (0, 0, 31), detail=3), "plastic", YELLOW, angle=80)
    for i in range(4):
        a = math.tau * i / 4 + .4
        c, s = math.cos(a), math.sin(a)
        model.add(tube([(c * 30, s * 30, 6), (c * 30, s * 30, 23), (c * 25, s * 25, 27), (c * 3, s * 3, 27)],
                       1.1, 10), "steel", RED, angle=60)
        model.add(tube([(c * 29.6, s * 29.6, 16), (c * 3, s * 3, 16)], .8, 8), "steel", RED)
    return model.finish()


def big_bucketset():
    """Balde, pala y castillo en el arenero."""
    model = Model("big_bucketset")
    model.add(lathe([(4.8, 0), (6.8, 9), (7.2, 9.6), (6.6, 9.8), (4.5, 1), (.001, 1)], sides=28), "plastic",
              BLUE, angle=50)
    model.add(tube([(-7, 0, 9), (-5, -6, 6), (0, -8, 5), (5, -6, 6), (7, 0, 9)], .45, 6), "plastic", YELLOW)
    sand = mottled(linear("#CDB88C"), .1, .3)
    for x, y, r, h in ((24, 4, 6, 12), (35, 4, 6, 12), (24, 15, 6, 12), (35, 15, 6, 12), (29.5, 9.5, 7, 18)):
        model.add(lathe([(r, 0), (r * .8, h), (.001, h)], (x, y, 0), 20), "sand", sand, angle=40)
        for k in range(5):
            a = math.tau * k / 5
            model.add(box((1.8, 1.8, 2.2), (x + math.cos(a) * r * .62, y + math.sin(a) * r * .62, h + 1), a),
                      "sand", sand, bevel=.2)
    model.add(tube([(29.5, 9.5, 18), (29.5, 9.5, 30)], .35, 6), "wood", WOOD_LIGHT)
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(p) for p in ((29.8, 9.5, 30), (29.8, 9.5, 25), (37, 9.5, 27.5))])
    model.add(bm, "cloth", RED, facing=(0, -1, 0))
    model.add(tube([(-4, -16, 1), (10, -19, 1.4)], .8, 8), "plastic", RED)
    model.add(box((7.6, 6, .7), (13.6, -19.8, .9), -.2), "plastic", RED, bevel=.3)
    return model.finish()


# --- Otros -------------------------------------------------------------------
def big_bin():
    """Papelero de listones."""
    model = Model("big_bin")
    model.add(lathe([(7.6, 1), (8.2, 24), (7.6, 24), (7.0, 2), (.001, 2)], sides=24), "steel", IRON, angle=50)
    for i in range(16):
        a = math.tau * i / 16
        model.add(box((2.4, .9, 22), (math.cos(a) * 8.7, math.sin(a) * 8.7, 13), a + math.pi / 2), "wood",
                  mottled(GREEN, .12, .2, i), bevel=.25, segments=1)
    for z in (4, 24):
        model.add(ring((0, 0, z), 9.0, .6), "steel", IRON)
    model.add(ball(5, (0, 0, 22), (1, 1, .5), .5, 2, 3.0, 3.0), "paper", CREAM, angle=30)
    return model.finish()


def big_basketball():
    model = Model("big_basketball")
    model.add(ball(9.5, (0, 0, 9.5), detail=5), "plastic", mottled(linear("#BF6B35"), .1, .6), angle=80)
    for axis in "XYZ":
        model.add(ring((0, 0, 9.5), 9.46, .2, axis, 6, 56), "plastic", BLACK)
    return model.finish()


def big_picnic():
    """Mantel a cuadros con plato, termo y sándwich."""
    model = Model("big_picnic")
    rows = [[(-34 + 68 * i / 34, -26 + 52 * j / 26,
              .25 + .35 * (noise.noise((i * .3, j * .3, 1.0)) + .5)) for i in range(35)] for j in range(27)]
    model.add(grid(rows), "cloth", lambda co: RED * (.75 if int(co.y / 6 + 40) % 2 and int(co.x / 6 + 40) % 2
              else 1.0) if int(co.y / 6 + 40) % 2 or int(co.x / 6 + 40) % 2 else CREAM, sheet=True, angle=80)
    model.add(lathe([(5, .9), (8.4, 1.9), (8.2, 2.3), (4.6, 1.4), (.001, 1.4)], (-8, 4, 0)), "ceramic", CREAM,
              angle=50)
    model.add(box((9, 8, 1.4), (-8, 4, 2.4), .4), "painted", linear("#D2A05A"), bevel=.6)
    model.add(box((9.4, 8.4, .5), (-8, 4, 3.3), .5), "leaf", GREEN, bevel=.2)
    model.add(box((9, 8, 1.4), (-8, 4, 4.2), .44), "painted", linear("#D2A05A"), bevel=.6)
    model.add(lathe([(4, 1), (4.2, 14), (3, 16), (3, 19), (.001, 19.4)], (15, 8, 0), 28), "painted",
              lambda co: STEEL if co.z > 16 else BLUE, angle=50)
    for x, y in ((8, -9), (14, -12), (6, -15)):
        model.add(ball(2.8, (x, y, 3.2), (1, 1, .94), .05, 3, x), "painted", linear("#B23A2C"), angle=80)
        model.add(tube([(x, y, 5.4), (x + .4, y, 7)], .2, 5), "bark", WOOD_DARK)
    return model.finish()


# --- Fondo -------------------------------------------------------------------
def bg_ironfence():
    """Tramo de reja con pilar de piedra, a lo largo de X."""
    model = Model("bg_ironfence")
    model.add(box((60, 5, 6), (0, 0, 3)), "stone", mottled(STONE * .8, .12, .1), bevel=.6)
    model.add(box((9, 9, 38), (-30, 0, 19)), "stone", mottled(STONE * .85, .12, .1), bevel=.8)
    model.add(box((11, 11, 3), (-30, 0, 39)), "stone", STONE, bevel=.8)
    for z in (9, 30):
        model.add(box((60, 1.2, 1.4), (0, 0, z)), "steel", IRON)
    for i in range(9):
        x = -21 + i * 5.6
        model.add(tube([(x, 0, 6), (x, 0, 34)], .65, 6), "steel", IRON)
        model.add(tube([(x, 0, 34), (x, 0, 37.5)], [1.3, .05], 6), "steel", IRON)
    return model.finish()


def bg_kiosk():
    """Glorieta octogonal con escalones."""
    model = Model("bg_kiosk")
    model.add(lathe([(74, 0), (74, 10), (66, 10), (66, 18), (.001, 18)], sides=8), "stone",
              mottled(STONE, .1, .05), angle=20)
    for i in range(8):
        a = math.tau * i / 8
        b = math.tau * (i + 1) / 8
        p, q = Vector((math.cos(a), math.sin(a), 0)) * 58, Vector((math.cos(b), math.sin(b), 0)) * 58
        model.add(tube([p + Vector((0, 0, 18)), p + Vector((0, 0, 104))], 3.0, 12), "wood", WHITE)
        if i != 5:
            for z in (26, 42):
                model.add(tube([p + Vector((0, 0, z)), q + Vector((0, 0, z))], 1.4, 8), "wood", WHITE)
        model.add(tube([p + Vector((0, 0, 100)), q + Vector((0, 0, 100))], 2.6, 8), "wood", WHITE)
    model.add(lathe([(74, 100), (74, 104), (40, 130), (12, 146), (6, 160), (.001, 176)], sides=8), "painted",
              mottled(GREEN, .1, .04), angle=20)
    return model.finish()


def main():
    reset()
    platforms = {item["name"]: item for item in DATA["platforms"]}
    made = [platform_fort(platforms["fort"]), platform_planter(platforms["planter"]),
            support_post(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    crown = LEAF * .8
    made += [
        big_oak(), big_leafpile(), big_pond(), big_pondwater(), big_duckhouse(), big_slide(), big_fortroof(),
        big_swing(), big_seesaw(), big_carousel(), big_bucketset(), bench("big_bench", 68), street_lamp("big_lamp"),
        big_bin(), bicycle("big_bike", RED), big_basketball(), big_picnic(), rock("big_rock", 24, 3, moss=LEAF * .8),
        bg_ironfence(), bg_kiosk(), neighbor("bg_neighbor", "#CDB9A3", "#8E5A4A", 180, 130),
        neighbor("bg_neighbor_b", "#B9BDB4", "#6B5A58", 220, 110),
        tree("bg_tree", 200, 84, 8.0, crown, 11, 320, 33.0),
        tree("bg_tree_ochre", 190, 80, 8.0, OCHRE * .85, 12, 320, 33.0),
        tree("bg_tree_red", 180, 76, 8.0, RUST * .9, 13, 320, 33.0),
        hedge("bg_hedge", 100, 30, 48, LEAF * .7, 21, 190, 15.0), grove(LEAF * .72),
        tuft("tuft_a", 2.0, TURF, 1, 12, .24, .9), tuft("tuft_b", 2.7, TURF * 1.12, 2, 10, .22, .8),
        flower("daisy", 2.6, WHITE, 1, 8), dry_leaf(), dry_leaf("leaf_red", "#A85F38"),
        dry_leaf("leaf_pale", "#C2B59B"), pebble_bit(),
    ]
    export(TRACK, made)


main()
