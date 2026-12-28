"""Modelos del Barco. Las medidas de muebles y saltos salen de
client/content/tracks/ship/ship.json.

Uso: blender --background --factory-startup --python art/tracks/ship/build_props.py -- \
         [--render hoja.png]
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.dont_write_bytecode = True
from outdoor_kit import *  # noqa: E402,F403

TRACK = "ship"
DATA = track_data(TRACK)

IVORY, TEAK, SEA = linear("#D8CBB8"), linear("#A9825C"), linear("#6F8796")
RED, YELLOW, GREEN = linear("#B0503C"), linear("#D9AE48"), linear("#4F7F6A")
BRASS, NAVY, ORANGE = linear("#C2A052"), linear("#3F5873"), linear("#CB7038")
ROPE = linear("#C7AE7F")


def porthole(model, at, radius, normal, glass="#58707E"):
    """Ojo de buey con aro de bronce. normal: hacia dónde mira, en planta."""
    x, y, z = at
    nx, ny = normal
    turn_axis = "Y" if ny else "X"
    model.add(ring((x + nx * .4, y + ny * .4, z), radius, radius * .16, turn_axis, 8, 28), "steel", BRASS)
    model.add(tube([(x - nx * .4, y - ny * .4, z), (x + nx * .5, y + ny * .5, z)], radius * .95, 28), "glass",
              linear(glass))
    for k in range(6):
        a = math.tau * k / 6
        c, s = radius * 1.0 * math.cos(a), radius * 1.0 * math.sin(a)
        model.add(ball(radius * .1, (x + (c if ny else 0) + nx * .9, y + (c if nx else 0) + ny * .9, z + s), detail=1),
                  "steel", BRASS)


# --- Muebles ----------------------------------------------------------------
def platform_cabins(spec):
    """Camarotes: bloque blanco con ojos de buey y puertas; el techo es de tablas."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    y0, y1, top = -z1, -z0, spec["top"] - .1
    model.add(box((x1 - x0 - 4, y1 - y0 - 4, top - 2.4), ((x0 + x1) / 2, (y0 + y1) / 2, (top - 2.4) / 2)), "painted",
              mottled(IVORY, .05, .02), bevel=.6)
    count = 14
    step = (y1 - y0) / count
    for i in range(count):
        rows = [[(x0 + (x1 - x0) * u / 8, y0 + step * (i + v), top) for u in range(9)] for v in (0, 1)]
        model.add(grid(rows), "planks", mottled(TEAK * (.92 + .12 * ((i * 5) % 3) / 2), .1, .05, i),
                  facing=(0, 0, 1))
    for size, at in (((x1 - x0, 2.4, 2.4), ((x0 + x1) / 2, y0 + 1.2, top - 1.25)),
                     ((x1 - x0, 2.4, 2.4), ((x0 + x1) / 2, y1 - 1.2, top - 1.25)),
                     ((2.4, y1 - y0, 2.4), (x0 + 1.2, (y0 + y1) / 2, top - 1.25)),
                     ((2.4, y1 - y0, 2.4), (x1 - 1.2, (y0 + y1) / 2, top - 1.25))):
        model.add(box(size, at), "wood", WOOD, bevel=.4)
    for length, fixed, normal in ((x1 - x0, y0 + 2, (0, -1)), (y1 - y0, x1 - 2, (1, 0))):
        n = round(length / 32)
        start = x0 if normal[1] else y0
        for i in range(n):
            along = start + length * (i + .5) / n
            at = (along, fixed) if normal[1] else (fixed, along)
            if i % 4 == 2:
                door = (13, 1.4, 21) if normal[1] else (1.4, 13, 21)
                model.add(box(door, (at[0] + normal[0] * .4, at[1] + normal[1] * .4, 11.6)), "wood",
                          mottled(WOOD, .1, .1, i), bevel=1.6)
                porthole(model, (at[0] + normal[0] * 1.2, at[1] + normal[1] * 1.2, 16.5), 2.6, normal, "#E8C98A")
                knob = 4.6
                model.add(ball(.8, (at[0] + normal[0] * 1.8 + (knob if normal[1] else 0),
                                    at[1] + normal[1] * 1.8 + (knob if normal[0] else 0), 10.5), detail=2), "steel",
                          BRASS)
            else:
                porthole(model, (*at, 14.5), 4.4, normal, "#E8C98A" if i % 5 == 0 else "#58707E")
        band = (length - 3.6, .5, 2.2) if normal[1] else (.5, length - 3.6, 2.2)
        mid = ((x0 + x1) / 2, fixed) if normal[1] else (fixed, (y0 + y1) / 2)
        model.add(box(band, (mid[0] + normal[0] * .1, mid[1] + normal[1] * .1, 4)), "painted", NAVY)
    return model.finish()


def support_pillar(spec):
    """Tramo de puntal de hierro remachado."""
    model = Model("support_" + spec["kind"])
    model.add(tube([(0, 0, 0), (0, 0, SEGMENT)], 2.5, 18, caps=False), "painted", IVORY)
    for z in (.5, SEGMENT - .5):
        model.add(tube([(0, 0, z - .5), (0, 0, z + .5)], 3.4, 18), "painted", NAVY, bevel=.15)
        for k in range(6):
            a = math.tau * k / 6
            model.add(ball(.3, (2.95 * math.cos(a), 2.95 * math.sin(a), z + (.5 if z < 3 else -.5)), detail=1), "steel",
                      STEEL)
    return model.finish()


# --- Lo que se salta ---------------------------------------------------------
def sail(model, x0, x1, top, half):
    """Vela doblada, atada con cabos."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .1
    for k in range(4):
        z = top * (k + .5) / 4 - .02
        model.add(box((length - .2 * (k % 2), 2 * half + .7 - .3 * (k % 2), top / 4 - .02), (mx, 0, z)), "cloth",
                  mottled(IVORY * (1.05 - .05 * (k % 2)), .06, .3, k), bevel=.14)
    model.add(box((.5, 2 * half + .9, .06), (x0 + 1.5, 0, top - .05)), "cloth", RED)
    for y in (-half * .6, 0, half * .6):
        model.add(tube([(x0 - .05, y, .1), (x0 - .05, y, top - .1), (mx, y, top - .1), (x1 + .05, y, top - .1),
                        (x1 + .05, y, .1)], .14, 8), "cloth", ROPE)


def chain(model, points_at, count, size, color):
    """Cadena: eslabones alternados sobre una curva (función de 0 a 1)."""
    for i in range(count):
        a, b = Vector(points_at(i / count)), Vector(points_at((i + 1) / count))
        mid, along = (a + b) / 2, (b - a).normalized()
        side = along.cross(Vector((0, 0, 1))).normalized() if i % 2 else along.cross(
            along.cross(Vector((0, 0, 1)))).normalized()
        reach = (b - a).length * .82
        pts = []
        for k in range(17):
            t = math.tau * k / 16
            pts.append(mid + along * math.cos(t) * reach + side * math.sin(t) * size)
        model.add(tube(pts, size * .34, 7, caps=False), "steel", color)


def chains(model, x0, x1, top, half):
    """Tablones con una cadena de ancla encima."""
    mx, length = (x0 + x1) / 2, x1 - x0 + .1
    for i in range(5):
        w = (2 * half + .8) / 5
        model.add(box((length, w - .1, top - .5), (mx, -half - .4 + w * (i + .5), (top - .5) / 2)), "planks",
                  mottled(WOOD * (.85 + .1 * (i % 2)), .16, .3, i), bevel=.12)
    tone = linear("#7C7F80")
    for y0 in (-half * .55, half * .55):
        chain(model, lambda t, y=y0: (x0 + .7 + (x1 - x0 - 1.4) * t, y + 1.6 * math.sin(t * 7), top - .58), 12, .42, tone)
    model.add(box((1.0, half, .5), (mx, 0, top - .25)), "wood", WOOD_LIGHT)


OBSTACLES = {"sail": sail, "chains": chains}


# --- Obstáculos sueltos ------------------------------------------------------
def loose_models():
    made = []
    m = Model("loose_lifering")
    for k in range(8):
        pts = [(1.86 * math.cos(math.tau * (k + j / 6) / 8), 1.86 * math.sin(math.tau * (k + j / 6) / 8), .6)
               for j in range(7)]
        m.add(tube(pts, .6, 12, caps=False), "plastic", RED if k % 2 else IVORY * 1.05, angle=80)
    m.add(ring((0, 0, .6), 2.42, .07, sides=6), "cloth", ROPE)
    made.append(loose(m))

    m = Model("loose_rope")
    coil = [((1.15 + .3 * (k // 40 % 2)) * math.cos(math.tau * k / 20), (1.15 + .3 * (k // 40 % 2)) * math.sin(math.tau * k / 20),
             .24 + k * .0092) for k in range(101)]
    m.add(tube(coil, .26, 7), "cloth", mottled(ROPE, .16, 3.0), angle=80)
    m.add(tube([(1.9 * math.cos(a), 1.9 * math.sin(a), .22) for a in (math.tau * k / 40 for k in range(39))], .22, 7),
          "cloth", mottled(ROPE, .16, 3.0), angle=80)
    for a in (.4, 2.6):
        c, s = math.cos(a), math.sin(a)
        m.add(tube([(c * .8, s * .8, .2), (c * .85, s * .85, 1.3), (c * 1.8, s * 1.8, 1.3), (c * 1.9, s * 1.9, .2)], .17, 6),
              "cloth", RED)
    made.append(loose(m))

    m = Model("loose_cork")
    m.add(lathe([(.001, 0), (.82, 0), (.9, .1), (1.0, 2.7), (.92, 2.8), (.001, 2.8)], sides=24), "wood",
          mottled(linear("#C49A68"), .3, 2.6), angle=50)
    made.append(loose(m))

    m = Model("loose_bolt")
    m.add(tube([(0, 1.0, 0), (0, 1.7, 0)], 1.0, 6), "steel", STEEL, bevel=.08)
    m.add(tube([(0, -1.7, 0), (0, 1.0, 0)], .5, 16), "steel", STEEL)
    for k in range(9):
        m.add(ring((0, -1.5 + k * .24, 0), .5, .07, "Y", 5, 18), "steel", STEEL)
    m.add(tube([(0, -.6, 0), (0, .1, 0)], .95, 6), "steel", BRASS, bevel=.06)
    made.append(loose(m))

    m = Model("loose_shackle")
    u = [(-1.2, 1.6, 0), (-1.45, .4, 0)] + [(-1.45 * math.cos(a), -.5 - 1.45 * math.sin(a), 0)
                                            for a in (math.pi * k / 12 for k in range(13))] + [(1.45, .4, 0), (1.2, 1.6, 0)]
    m.add(tube(u, .36, 10), "steel", STEEL)
    m.add(tube([(-1.7, 1.6, 0), (1.7, 1.6, 0)], .34, 12), "steel", BRASS)
    for x in (-1.2, 1.2):
        m.add(tube([(x, 1.6, -.44), (x, 1.6, .44)], .62, 14), "steel", STEEL, bevel=.06)
    made.append(loose(m))

    m = Model("loose_battery")
    m.add(tube([(0, -1.8, 0), (0, 1.8, 0)], .7, 24), "plastic", lambda co: BRASS if co.y > .9 else BLACK, bevel=.08)
    m.add(tube([(0, 1.8, 0), (0, 2.02, 0)], .26, 14), "steel", STEEL)
    made.append(loose(m))

    m = Model("loose_bottlecap")
    rows = []
    for r, z, wave in ((.001, .6, 0), (.8, .6, 0), (.98, .5, .02), (1.1, .1, .07), (1.12, 0, .08)):
        rows.append([((r + wave * math.cos(21 * a)) * math.cos(a), (r + wave * math.cos(21 * a)) * math.sin(a), z)
                     for a in (math.tau * i / 84 for i in range(85))])
    m.add(grid(rows), "painted", lambda co: IVORY if math.hypot(co.x, co.y) < .55 else NAVY, angle=60, facing=(0, 0, 1))
    m.add(lathe([(.001, .5), (1.0, .4), (1.06, .02)], sides=32), "steel", STEEL)
    made.append(loose(m))

    m = Model("loose_tennisball")
    m.add(ball(1.35, (0, 0, 0), detail=4), "cloth", mottled(linear("#C9CE4A"), .08, 2.5), angle=80)
    made.append(loose(m))
    return made


# --- Puente --------------------------------------------------------------------
def big_wheelhouse():
    """Puente de mando: ventanas alrededor; mira a -Y. 150 x 100 u."""
    model = Model("big_wheelhouse")
    model.add(box((146, 96, 30), (0, 0, 15)), "painted", mottled(IVORY, .05, .03), bevel=1.0)
    model.add(box((147, 97, 3), (0, 0, 6)), "painted", NAVY, bevel=.3)
    model.add(box((138, 88, 26), (0, 0, 42)), "glass", linear("#6D8794"))
    for x in (-70, -42, -14, 14, 42, 70):
        for y in (-45, 45):
            model.add(box((4, 4, 26), (x, y, 42)), "wood", WOOD, bevel=.5)
    for y in (-22, 0, 22):
        for x in (-70, 70):
            model.add(box((4, 4, 26), (x, y, 42)), "wood", WOOD, bevel=.5)
    model.add(box((160, 110, 5), (0, 0, 57)), "painted", mottled(IVORY, .05, .03), bevel=1.6)
    model.add(box((161, 111, 1.6), (0, 0, 55.4)), "wood", WOOD, bevel=.3)
    for x in (-52, 52):
        porthole(model, (x, -48.2, 18), 6, (0, -1), "#E8C98A")
    model.add(box((20, 1.6, 27), (0, -48.4, 14.6)), "wood", WOOD, bevel=2.2)
    model.add(ball(1.2, (6, -50, 14), detail=2), "steel", BRASS)
    # Timón de adorno al frente, sobre la puerta.
    model.add(tube([(-54, 30, 60), (-54, 30, 96)], 1.0, 8), "steel", IVORY)
    model.add(box((34, 3, 3), (-54, 30, 96)), "painted", IVORY, bevel=.6)
    model.add(box((30, 5, 5), (-54, 30, 100)), "painted", IVORY, bevel=1.2)
    model.add(lathe([(9, 60), (10, 66), (7, 72), (.001, 74)], (44, 26, 0), 28), "painted", IVORY, angle=60)
    model.add(tube([(20, -40, 60), (20, -40, 68)], 1.2, 8), "steel", STEEL)
    model.add(tube([(20, -44, 72), (20, -33, 72)], [7, 5], 24), "steel", BRASS, bevel=.6)
    model.add(tube([(20, -44.6, 72), (20, -44, 72)], 6, 24), "glow", linear("#FFE7B0"))
    model.add(ring((-22, -52.6, 40), 11, .9, "Y"), "wood", WOOD)
    for k in range(8):
        a = math.tau * k / 8
        model.add(tube([(-22, -52.6, 40), (-22 + 15 * math.cos(a), -52.6, 40 + 15 * math.sin(a))], .7, 8), "wood", WOOD)
    model.add(tube([(-22, -54, 40), (-22, -47, 40)], 2.6, 16), "steel", BRASS, bevel=.4)
    return model.finish()


def big_funnel():
    """Chimenea con franjas."""
    model = Model("big_funnel")
    rows = lambda r0, z0, r1, z1: grid([[(r * 1.18 * math.cos(a) + z * .1, r * .9 * math.sin(a), z) for a in
                                         (math.tau * k / 40 for k in range(41))] for r, z in ((r0, z0), (r1, z1))])
    for r0, z0, r1, z1, tone in ((25, 0, 23.6, 46, RED), (23.6, 46, 23, 62, IVORY), (23, 62, 22.6, 76, RED),
                                 (22.6, 76, 22, 92, NAVY)):
        model.add(rows(r0, z0, r1, z1), "painted", mottled(tone, .06, .05), sheet=True, angle=60)
    model.add(tube([(22 * 1.18 * math.cos(a) + 9.2, 22 * .9 * math.sin(a), 92) for a in
                    (math.tau * k / 40 for k in range(41))], 1.4, 8), "steel", STEEL)
    model.add(lathe([(20, 88), (.001, 88)], (8.8, 0, 0), 32), "painted", BLACK * .4)
    model.add(lathe([(30, 0), (30, 3), (26, 5)], sides=40), "painted", IVORY, angle=40)
    for y in (-9, 9):
        model.add(tube([(-30, y * .4, 0), (-26, y * .4, 40), (-19, y * .4, 98)], 1.4, 10), "steel", BRASS)
    return model.finish()


def big_vent():
    """Manguera de ventilación; la boca mira a -Y."""
    model = Model("big_vent")
    path = [(0, 0, 0), (0, 0, 16), (0, -1, 22), (0, -5, 27), (0, -12, 28)]
    model.add(tube(path, [5, 5, 5.6, 7.6, 9.6], 28, caps=False), "painted", IVORY, sheet=True, angle=70)
    model.add(tube([(0, -10.4, 28), (0, -11.6, 28)], 9, 28), "painted", RED * .8)
    model.add(ring((0, -12, 28), 9.6, .8, "Y"), "steel", BRASS)
    model.add(lathe([(8, 0), (8, 1.6), (5.4, 2.4)], sides=28), "painted", IVORY, angle=40)
    return model.finish()


def ring_buoy(model, at, r):
    for k in range(8):
        pts = [(at[0] + r * math.cos(math.tau * (k + j / 5) / 8), at[1], at[2] + r * math.sin(math.tau * (k + j / 5) / 8))
               for j in range(6)]
        model.add(tube(pts, r * .28, 12, caps=False), "plastic", RED if k % 2 else IVORY * 1.05, angle=80)
    model.add(ring(at, r * 1.26, .3, "Y", 6), "cloth", ROPE)


def big_lifebuoyrack():
    model = Model("big_lifebuoyrack")
    for x in (-20, 20):
        model.add(box((2, 6, 26), (x, 0, 13)), "wood", WOOD, bevel=.4)
    for z in (4, 24):
        model.add(box((42, 2, 2.4), (0, 0, z)), "wood", WOOD, bevel=.4)
    for x in (-10, 10):
        ring_buoy(model, (x, -2, 13.4), 6.6)
    return model.finish()


# --- Sala de máquinas ------------------------------------------------------------
def big_engine():
    """Motor grande de seis cilindros, con volante y pasarela. 130 x 50 u."""
    model = Model("big_engine")
    paint = mottled(GREEN, .08, .06)
    model.add(box((128, 46, 8), (0, 0, 4)), "steel", linear("#54595C"), bevel=1.0)
    model.add(box((112, 34, 20), (0, 0, 18)), "painted", paint, bevel=1.6)
    for i in range(6):
        x = -45 + i * 18
        model.add(tube([(x, 0, 28), (x, 0, 42)], 7.6, 28), "painted", paint, bevel=.6)
        model.add(tube([(x, 0, 42), (x, 0, 45)], 8.6, 28), "steel", STEEL, bevel=.5)
        for k in range(6):
            a = math.tau * k / 6
            model.add(tube([(x + 6.8 * math.cos(a), 6.8 * math.sin(a), 45), (x + 6.8 * math.cos(a), 6.8 * math.sin(a), 46.6)],
                           .9, 6), "steel", BRASS)
        model.add(tube([(x, 0, 45), (x, 0, 51)], 2.4, 14), "steel", BRASS, bevel=.4)
        model.add(tube([(x, 7, 36), (x, 13, 36), (x, 17, 40)], 1.8, 12), "steel", linear("#B87850"))
        model.add(tube([(x, -7, 38), (x, -14, 38), (x, -17.6, 30)], 1.0, 10), "steel", BRASS)
        model.add(box((12, 1.2, 10), (x, -17.2, 17)), "steel", STEEL, bevel=.6)
        for dx in (-4.6, 4.6):
            for dz in (-3.6, 3.6):
                model.add(ball(.7, (x + dx, -18, 17 + dz), detail=1), "steel", BRASS)
    model.add(tube([(-54, 17, 41), (54, 17, 41)], 3.4, 18), "steel", linear("#B87850"))
    model.add(tube([(54, 17, 41), (60, 17, 41), (62, 17, 48), (62, 17, 74)], 3.4, 18), "steel", linear("#B87850"))
    model.add(tube([(-62, 0, 20), (-56, 0, 20)], 19, 44), "painted", RED, bevel=.8)
    model.add(ring((-59, 0, 20), 17.4, 2.0, "X"), "steel", STEEL)
    model.add(tube([(-65, 0, 20), (-55, 0, 20)], 4.4, 20), "steel", BRASS, bevel=.6)
    model.add(tube([(-52, -20, 27), (52, -20, 27)], .8, 8), "steel", BRASS)
    return model.finish()


def big_boiler():
    """Caldera acostada con remaches y puerta de fuego; mira a +X."""
    model = Model("big_boiler")
    tone = mottled(linear("#5E6468"), .12, .08)
    z = 26
    model.add(tube([(-38, 0, z), (-34, 0, z), (34, 0, z), (38, 0, z)], [17, 21, 21, 17], 44), "steel", tone, angle=40)
    for x in (-32, -11, 11, 32):
        model.add(tube([(x - 1.4, 0, z), (x + 1.4, 0, z)], 21.6, 44, caps=False), "steel", tone, sheet=True)
        for k in range(28):
            a = math.tau * k / 28
            model.add(ball(.6, (x, 21.7 * math.cos(a), z + 21.7 * math.sin(a)), detail=1), "steel", BRASS * .9)
    for x in (-24, 24):
        model.add(box((8, 34, 10), (x, 0, 5)), "painted", RED * .8, bevel=.8)
    model.add(tube([(38, 0, z - 4), (40, 0, z - 4)], 9, 28), "painted", BLACK * 1.4, bevel=.5)
    for k in range(5):
        model.add(box((.8, 11 - abs(k - 2) * 2, 1.3), (40.4, 0, z - 8 + k * 2)), "glow", linear("#FF9A3C"))
    model.add(box((2, 3, 4), (41, 8.4, z - 4)), "steel", BRASS, bevel=.4)
    model.add(tube([(38, 0, z + 10), (40, 0, z + 10)], 4, 24), "ceramic", IVORY, bevel=.3)
    model.add(ring((40, 0, z + 10), 4, .6, "X"), "steel", BRASS)
    model.add(tube([(40.4, 0, z + 10), (40.4, 2, z + 12.2)], .3, 5), "painted", RED)
    model.add(tube([(-10, 0, z + 20), (-10, 0, 62), (-10, 6, 68), (-10, 14, 70)], 3.4, 16), "steel", linear("#B87850"))
    model.add(tube([(16, 0, z + 20), (16, 0, z + 28)], 4.6, 20), "steel", BRASS, bevel=.6)
    return model.finish()


def big_gauges():
    """Tablero de relojes y luces; mira a -Y."""
    model = Model("big_gauges")
    model.add(box((46, 8, 34), (0, 0, 27)), "painted", mottled(GREEN, .06, .1), bevel=1.4)
    for x in (-18, 18):
        model.add(box((4, 8, 12), (x, 0, 6)), "steel", STEEL, bevel=.5)
    for i, (x, z, r) in enumerate(((-13, 34, 6.4), (2, 34, 6.4), (15, 35, 4.6), (-14, 20, 4.4), (-3, 20, 4.4))):
        model.add(tube([(x, -3.6, z), (x, -4.8, z)], r, 32), "ceramic", IVORY * 1.05, bevel=.2)
        model.add(ring((x, -4.6, z), r, r * .13, "Y"), "steel", BRASS)
        a = -.8 + i * .7
        model.add(tube([(x, -5, z), (x + r * .7 * math.sin(a), -5, z + r * .7 * math.cos(a))], [.45, .15], 6), "painted",
                  RED)
        for k in range(9):
            b = -2.2 + 4.4 * k / 8
            model.add(box((.35, .2, r * .2), (x + r * .76 * math.sin(b), -4.9, z + r * .76 * math.cos(b)), 0, b), "painted",
                      BLACK)
    for k, tone in enumerate((RED, YELLOW, linear("#7FCB7A"))):
        model.add(ball(1.5, (8 + k * 5, -4.4, 24), detail=2), "glow", tone)
        model.add(tube([(8 + k * 5, -4, 17), (8 + k * 5, -6.6, 18.4)], [.8, .5], 8), "steel", STEEL)
    return model.finish()


def big_valves():
    """Caños con volantes de colores."""
    model = Model("big_valves")
    copper = linear("#B87850")
    for x in (-36, 36):
        model.add(box((3, 10, 28), (x, 0, 14)), "steel", linear("#54595C"), bevel=.5)
    for z, tone in ((8, copper), (16, GREEN), (24, copper)):
        model.add(tube([(-38, 0, z), (38, 0, z)], 2.2, 16), "steel" if tone is copper else "painted", tone)
        for x in (-20, 6, 27):
            model.add(tube([(x - 1, 0, z), (x + 1, 0, z)], 3.2, 16), "steel", STEEL, bevel=.3)
    for x, z, tone in ((-26, 16, RED), (-8, 8, YELLOW), (0, 24, RED), (18, 16, NAVY)):
        model.add(tube([(x, 0, z), (x, -7, z)], .9, 10), "steel", BRASS)
        model.add(ring((x, -7, z), 4.6, .7, "Y"), "painted", tone)
        for k in range(3):
            a = math.pi * k / 3
            model.add(tube([(x - 4.6 * math.cos(a), -7, z - 4.6 * math.sin(a)),
                            (x + 4.6 * math.cos(a), -7, z + 4.6 * math.sin(a))], .45, 6), "painted", tone)
    return model.finish()


def big_toolbox():
    model = Model("big_toolbox")
    model.add(box((30, 13, 9), (0, 0, 4.5)), "painted", mottled(RED, .1, .2), bevel=.8)
    model.add(box((30.6, 13.6, 2), (0, 0, 10)), "painted", RED * .85, bevel=.6)
    model.add(tube([(-7, 0, 11), (-7, 0, 14), (7, 0, 14), (7, 0, 11)], .8, 8), "steel", STEEL)
    for x in (-9, 9):
        model.add(box((3, 1, 4), (x, -6.9, 9)), "steel", STEEL, bevel=.3)
    model.add(box((26, 2, .8), (4, -13, .4), .3), "steel", STEEL, bevel=.2)
    model.add(ring((17.5, -9, .5), 2, .8), "steel", STEEL)
    return model.finish()


# --- Cubierta -------------------------------------------------------------------
def big_hatch():
    """Escotilla de carga con lona atada."""
    model = Model("big_hatch")
    model.add(box((130, 84, 12), (0, 0, 6)), "painted", mottled(IVORY * .95, .06, .05), bevel=.8)
    for i in range(6):
        model.add(box((20.6, 80, 3), (-53.5 + i * 21.4, 0, 13.4)), "planks", mottled(WOOD, .14, .08, i), bevel=.5)
    rows = [[(-20 + 82 * u / 16, -44 + 88 * v / 14, 16.2 + .7 * math.sin(u * 1.1) * math.sin(v * .9) if 0 < v < 14
              else 8) for v in range(15)] for u in range(17)]
    model.add(grid(rows), "cloth", mottled(SEA * .8, .08, .06), sheet=True, angle=60)
    for x in (-14, 6, 26, 46):
        model.add(tube([(x, -45, 5), (x, -43, 16.4), (x, -20, 17.2), (x, 20, 17.2), (x, 43, 16.4), (x, 45, 5)], .7, 7),
                  "cloth", ROPE)
    for x in (-60, -30, 0, 30, 60):
        for y in (-42.6, 42.6):
            model.add(box((3, 2, 9), (x, y, 5)), "steel", STEEL, bevel=.4)
    return model.finish()


def big_pool():
    """Pileta de cubierta con borde de madera y escalerita."""
    model = Model("big_pool")
    for size, at in (((170, 12, 12), (0, -49, 6)), ((170, 12, 12), (0, 49, 6)), ((12, 86, 12), (-79, 0, 6)),
                     ((12, 86, 12), (79, 0, 6))):
        model.add(box(size, at), "tiles", mottled(linear("#9DBAC0"), .1, .1), bevel=.6)
        model.add(box((size[0] + 2, size[1] + 2, 1.6), (at[0], at[1], 12.4)), "wood", mottled(TEAK, .1, .1), bevel=.5)
    model.add(grid([[(-73, -43, 9), (-73, 43, 9)], [(73, -43, 9), (73, 43, 9)]]), "water", linear("#8CC0CC"),
              facing=(0, 0, 1))
    for y in (-6, 6):
        model.add(tube([(64, y, 9), (70, y, 24), (80, y, 24), (86, y, 13)], 1.1, 10), "steel", STEEL)
    for k in range(8):
        pts = [(-30 + 9 * math.cos(math.tau * (k + j / 5) / 8), 12 + 9 * math.sin(math.tau * (k + j / 5) / 8), 10.6)
               for j in range(6)]
        model.add(tube(pts, 3, 12, caps=False), "plastic", YELLOW if k % 2 else IVORY * 1.05, angle=80)
    stripes = (RED, IVORY * 1.05, NAVY)
    for k in range(9):
        a0, a1 = math.tau * k / 9, math.tau * (k + 1) / 9
        rows = [[(24 + 6 * math.sin(b) * math.cos(a), -14 + 6 * math.sin(b) * math.sin(a), 13 - 6 * math.cos(b))
                 for a in (a0 + (a1 - a0) * j / 4 for j in range(5))] for b in (math.pi * i / 10 for i in range(11))]
        mid = (a0 + a1) / 2
        model.add(grid(rows), "plastic", stripes[k % 3], angle=80, facing=(math.cos(mid), math.sin(mid), 0))
    return model.finish()


def big_deckchair():
    """Reposera de lona; la cabecera queda hacia +Y."""
    model = Model("big_deckchair")
    for x in (-9, 9):
        model.add(tube([(x, -20, 3), (x, 21, 21)], 1.0, 8), "wood", WOOD)
        model.add(tube([(x * .86, 16, 1), (x * .86, -14, 14)], 1.0, 8), "wood", WOOD)
        model.add(tube([(x, -20, 3), (x, 2, 1)], .9, 8), "wood", WOOD)
    count = 6
    for i in range(count):
        a, b = -8.4 + 16.8 * i / count, -8.4 + 16.8 * (i + 1) / count
        rows = [[(x, -16 + 36 * t, 5 + 16 * t - 5.4 * math.sin(math.pi * min(1, t * 1.15)) * (1 - t * .5)) for x in (a, b)]
                for t in (k / 12 for k in range(13))]
        model.add(grid(rows), "cloth", NAVY if i % 2 else IVORY, sheet=True, angle=70)
    for y, z in ((-17, 4.4), (20, 20.6)):
        model.add(tube([(-9, y, z), (9, y, z)], .9, 8), "wood", WOOD)
    return model.finish()


def big_umbrella():
    model = Model("big_umbrella")
    model.add(lathe([(8, 0), (8, 2), (3, 4), (1.6, 8)], sides=24), "stone", STONE, angle=40)
    model.add(tube([(0, 0, 0), (0, 0, 78)], 1.1, 10), "wood", WOOD_LIGHT)
    for i in range(8):
        rows = [[(math.cos(math.tau * (i + k / 6) / 8) * r * (1 - .05 * math.sin(math.pi * k / 6)),
                  math.sin(math.tau * (i + k / 6) / 8) * r * (1 - .05 * math.sin(math.pi * k / 6)), z)
                 for k in range(7)] for r, z in ((36, 56), (36, 60), (26, 67), (13, 73), (.5, 76))]
        model.add(grid(rows), "cloth", NAVY if i % 2 else IVORY, angle=50, sheet=True)
    return model.finish()


def boat_shell(model, length, beam, depth, base, tone, inside, keel):
    """Casco de bote abierto a lo largo de X, con su interior y la borda."""
    outer, inner, rim_a, rim_b = [], [], [], []
    for i in range(25):
        t = i / 24
        x = -length / 2 + length * t
        w = beam / 2 * (1 - abs(2 * t - 1) ** 2.6) + .3
        rise = depth * .28 * (2 * t - 1) ** 2
        floor = base + depth * .34 * abs(2 * t - 1) ** 4
        high = base + depth + rise
        section = lambda k, inset: (x, (w - inset) * math.sin(k * math.pi / 2),
                                    floor + inset + (high - floor - inset) * (1 - math.cos(abs(k) * math.pi / 2)) ** 1.0)
        outer.append([section(k / 6, 0) for k in range(-6, 7)])
        inner.append([section(k / 6, min(1.4, w * .5)) for k in range(-6, 7)])
        rim_a.append(outer[-1][0])
        rim_b.append(outer[-1][-1])
    model.add(grid(outer), "painted", tone, sheet=True, angle=60)
    model.add(grid(inner), "wood", inside, sheet=True, angle=60)
    for rim in (rim_a, rim_b):
        model.add(tube(rim, 1.2, 8), "wood", keel)


def big_lifeboat():
    """Bote salvavidas sobre calzas."""
    model = Model("big_lifeboat")
    band = lambda co: RED if co.z > 27 else (IVORY * 1.05)
    boat_shell(model, 116, 40, 26, 6, band, mottled(TEAK, .1, .1), WOOD)
    for x in (-28, -8, 12, 32):
        model.add(box((7, 33 if abs(x) < 20 else 29, 1.8), (x, 0, 24)), "wood", WOOD_LIGHT, bevel=.4)
    for x in (-30, 30):
        model.add(box((7, 30, 7), (x, 0, 3.5)), "wood", WOOD_DARK, bevel=.6)
        for y in (-13, 13):
            model.add(box((6, 5, 10), (x, y, 8), 0, 0, .3 * (1 if y > 0 else -1)), "wood", WOOD_DARK, bevel=.5)
    for y in (-6, 6):
        model.add(tube([(-40, y, 26.4), (40, y * 1.3, 27.4)], .9, 8), "wood", WOOD_LIGHT)
        model.add(box((15, 4.6, .8), (46, y * 1.3, 27.6)), "wood", WOOD_LIGHT, bevel=.3)
    return model.finish()


def big_crates():
    """Cajones de carga con refuerzos y una red."""
    model = Model("big_crates")
    for (x, y, z, s, t) in ((0, 0, 0, 24, 0), (1, 1, 24, 17, .3), (-3, -23, 0, 15, .15)):
        c, n = math.cos(t), math.sin(t)
        model.add(box((s - 1.4, s - 1.4, s - .6), (x, y, z + s / 2), t), "planks", mottled(WOOD_LIGHT, .16, .12, s),
                  bevel=.2)
        for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            px, py = dx * (s / 2 - 1), dy * (s / 2 - 1)
            model.add(box((2.4, 2.4, s - .1), (x + px * c - py * n, y + px * n + py * c, z + s / 2), t), "wood", WOOD,
                      bevel=.25, segments=1)
        for k in (z + 1.3, z + s - 1.3):
            for side in (-1, 1):
                off = side * (s / 2 - 1)
                model.add(box((s, 2.2, 2.4), (x - off * n, y + off * c, k), t), "wood", WOOD, bevel=.25, segments=1)
                model.add(box((2.2, s, 2.4), (x + off * c, y + off * n, k), t), "wood", WOOD, bevel=.25, segments=1)
    return model.finish()


def big_ropecoil():
    """Rollo de cabo grueso."""
    model = Model("big_ropecoil")
    for layer in range(5):
        r = 16.6 - .5 * layer
        pts = [(r * math.cos(a), r * math.sin(a), 1.5 + layer * 2.7 + a / math.tau * .4) for a in
               (math.tau * k / 44 for k in range(45))]
        twist = lambda co, l=layer: ROPE * (.86 + .2 * math.sin(math.atan2(co.y, co.x) * 52 + co.z * 2.4 + l))
        model.add(tube(pts, 1.5, 9), "cloth", twist, angle=80)
        inner = [(p[0] * .8, p[1] * .8, p[2]) for p in pts]
        model.add(tube(inner, 1.5, 9), "cloth", twist, angle=80)
    model.add(tube([(16, 0, 13), (19, 6, 8), (21, 14, 1.5), (16, 24, 1.4), (4, 27, 1.4)], 1.5, 9), "cloth", ROPE,
              angle=80)
    return model.finish()


def big_winch():
    """Cabrestante con cabo enrollado."""
    model = Model("big_winch")
    model.add(box((64, 34, 4), (0, 0, 2)), "steel", linear("#54595C"), bevel=.8)
    for x in (-24, 24):
        model.add(box((5, 26, 24), (x, 0, 15)), "painted", NAVY, bevel=1.6)
    model.add(tube([(-30, 0, 18), (30, 0, 18)], 2.4, 16), "steel", STEEL)
    model.add(tube([(-20, 0, 18), (20, 0, 18)], 7, 28), "steel", STEEL)
    for k in range(13):
        model.add(ring((-17.6 + k * 2.9, 0, 18), 8.4, 1.5, "X", 8, 30), "cloth", ROPE * (.9 + .12 * (k % 2)))
    for x in (-19.4, 19.4):
        model.add(tube([(x - .8, 0, 18), (x + .8, 0, 18)], 12, 32), "painted", RED, bevel=.4)
    model.add(tube([(30, 0, 18), (33, 0, 18)], 8, 24), "steel", BRASS, bevel=.5)
    model.add(tube([(33, 0, 18), (33, 0, 30), (38, 0, 30)], 1.1, 8), "steel", STEEL)
    model.add(box((14, 12, 14), (-34, 0, 11)), "painted", GREEN, bevel=1.4)
    return model.finish()


def big_barrel():
    model = Model("big_barrel")
    count = 18
    for i in range(count):
        a0, a1 = math.tau * (i + .03) / count, math.tau * (i + .97) / count
        rows = [[(r * math.cos(a), r * math.sin(a), z) for a in (a0, (a0 + a1) / 2, a1)]
                for r, z in ((9, 0), (10.2, 7), (10.8, 14), (10.2, 21), (9, 28))]
        c, s = math.cos((a0 + a1) / 2), math.sin((a0 + a1) / 2)
        model.add(grid(rows), "wood", mottled(WOOD * (.85 + .2 * ((i * 7) % 5) / 5), .12, .2, i), facing=(c, s, 0),
                  angle=60)
    model.add(lathe([(9, 0), (8.8, 26.6), (.001, 26.6)], sides=28), "wood", WOOD_DARK)
    for z, r in ((3, 9.7), (9, 10.6), (19, 10.6), (25, 9.7)):
        model.add(tube([(0, 0, z - .9), (0, 0, z + .9)], r + .1, 36, caps=False), "steel", STEEL)
    return model.finish()


def big_anchor():
    """Ancla acostada con un tramo de cadena."""
    model = Model("big_anchor")
    iron = mottled(linear("#5C6468"), .14, .12)
    model.add(tube([(-26, 0, 4), (22, 0, 6)], [2.6, 2.2], 14), "steel", iron)
    arms = [(-26 + 14 * (1 - math.cos(a)), 21 * math.sin(a), 4) for a in (-1.25 + 2.5 * k / 16 for k in range(17))]
    model.add(tube(arms, [1.4 + 1.6 * math.cos((k - 8) / 8 * 1.3) for k in range(17)], 12), "steel", iron)
    for side in (-1, 1):
        model.add(box((9, 7, 1.6), (-15.6, side * 19, 4), side * 1.0), "steel", iron, bevel=.5)
    model.add(tube([(15, -13, 5.6), (15, 13, 5.6)], 1.5, 12), "wood", WOOD)
    for y in (-13, 13):
        model.add(ball(2.2, (15, y, 5.6), detail=2), "steel", iron)
    model.add(ring((25.6, 0, 6), 3.6, 1.0), "steel", iron)
    chain(model, lambda t: (29 + 30 * t, 10 * math.sin(t * 4.4), 5.4 - 3.6 * min(1, t * 4)), 14, 1.5, linear("#5C6468"))
    return model.finish()


def big_mast():
    """Palo con verga, jarcias y banderines."""
    model = Model("big_mast")
    model.add(tube([(0, 0, 0), (0, 0, 110), (0, 0, 230)], [5, 4, 2.4], 20), "wood", mottled(WOOD, .1, .06))
    model.add(lathe([(12, 0), (12, 3), (8, 6), (6, 14), (5, 15)], sides=28), "painted", IVORY, angle=40)
    model.add(tube([(-52, 0, 168), (0, 0, 172), (52, 0, 168)], [1.4, 2.4, 1.4], 12), "wood", WOOD)
    model.add(tube([(-49, 0, 165), (0, 0, 168.4), (49, 0, 165)], [2.4, 3.6, 2.4], 12), "cloth", IVORY)
    for x in (-34, -12, 12, 34):
        model.add(ring((x, 0, 167.4), 3.6, .5, "X"), "cloth", ROPE)
    for x, y in ((-20, -20), (20, -20), (20, 20), (-20, 20)):
        model.add(tube([(x, y, 0), (0, 0, 164)], .5, 6), "cloth", ROPE)
        model.add(box((3, 3, 4), (x, y, 2)), "steel", STEEL, bevel=.4)
    for k in range(9):
        z = 14 + k * 14
        r = 20 * (1 - z / 164)
        model.add(tube([(-r, -r, z), (r, -r, z)], .4, 5), "cloth", ROPE)
    tones = (RED, YELLOW, NAVY, IVORY, GREEN)
    line = lambda t: Vector((0 + 46 * t, 40 * t, 226 - 130 * t - 22 * math.sin(math.pi * t)))
    model.add(tube([line(k / 14) for k in range(15)], .3, 5), "cloth", ROPE)
    for k in range(12):
        a, b = line((k + .2) / 12), line((k + .9) / 12)
        model.add(grid([[a, b], [(a + b) / 2 + Vector((0, 0, -9)), (a + b) / 2 + Vector((0, 0, -9))]]), "cloth",
                  tones[k % 5], sheet=True)
    model.add(tube([(0, 0, 228), (0, 0, 236)], .8, 6), "steel", BRASS)
    return model.finish()


def big_bitts():
    """Bitas de amarre con un cabo en ocho."""
    model = Model("big_bitts")
    model.add(box((38, 14, 2.4), (0, 0, 1.2)), "steel", linear("#54595C"), bevel=.6)
    for x in (-10, 10):
        model.add(lathe([(4.4, 2), (4.4, 14), (6, 15.4), (6, 17), (4, 18.4), (.001, 18.6)], (x, 0, 0), 24), "painted",
                  NAVY, angle=45)
    for k in range(3):
        pts = [(15.2 * math.sin(a), 6.0 * math.sin(2 * a), 4.6 + k * 2.6 + .7 * math.cos(a)) for a in
               (math.tau * i / 48 for i in range(49))]
        model.add(tube(pts, 1.2, 8), "cloth", ROPE * (.92 + .08 * k), angle=80)
    return model.finish()


# --- Alrededor -------------------------------------------------------------------
def bg_rail():
    """Tramo de baranda blanca con pasamanos de madera, de 60 u hacia +X."""
    model = Model("bg_rail")
    for x in (0, 20, 40):
        model.add(tube([(x, 0, 0), (x, 0, 33)], 1.1 if x else 1.6, 10), "painted", IVORY)
        model.add(lathe([(2.6, 0), (2.6, 1), (1.2, 2)], (x, 0, 0), 12), "painted", IVORY)
    for z in (9, 17, 25):
        model.add(tube([(0, 0, z), (60, 0, z)], .7, 8), "painted", IVORY)
    model.add(box((60, 4, 2.4), (30, 0, 34)), "wood", mottled(WOOD, .1, .08), bevel=.8)
    return model.finish()


def bg_hull():
    """Costado del barco bajo la cubierta."""
    model = Model("bg_hull")
    x, y = 474, 414
    for z0, z1, tone in ((-6, 1.0, WOOD), (-60, -6, IVORY), (-66, -60, YELLOW), (-100, -66, NAVY)):
        for a, b, n in (((-x, -y), (x, -y), (0, -1)), ((x, -y), (x, y), (1, 0)), ((x, y), (-x, y), (0, 1)),
                        ((-x, y), (-x, -y), (-1, 0))):
            model.add(grid([[(*a, z0), (*b, z0)], [(*a, z1), (*b, z1)]]), "painted", tone, facing=(*n, 0))
    for size, at in (((2 * x, 14, 1.2), (0, -y + 7, .2)), ((2 * x, 14, 1.2), (0, y - 7, .2)),
                     ((14, 2 * y, 1.2), (-x + 7, 0, .2)), ((14, 2 * y, 1.2), (x - 7, 0, .2))):
        model.add(box(size, at), "wood", WOOD)
    return model.finish()


def bg_sea():
    model = Model("bg_sea")
    n, far = 32, 3900
    rows = [[(-far + 2 * far * i / n, -far + 2 * far * j / n, 0) for j in range(n + 1)] for i in range(n + 1)]
    model.add(grid(rows), "water", SEA, facing=(0, 0, 1))
    return model.finish()


def island(name, size, seed):
    """Isla con playa y palmeras."""
    model = Model(name)
    rows = []
    for r, z in ((1.0, -4), (.86, 4), (.7, 12), (.5, 34), (.3, 62), (.12, 78), (.001, 82)):
        rows.append([(size * r * math.cos(a) * (1 + .16 * math.sin(3 * a + seed)),
                      size * .7 * r * math.sin(a) * (1 + .12 * math.cos(2 * a + seed)), z * size / 260)
                     for a in (math.tau * k / 40 for k in range(41))])
    model.add(grid(rows), "sand", lambda co: linear("#D8C79C") if co.z < 14 * size / 260 else mottled(
        linear("#7F9258"), .25, .02)(co), angle=80, facing=(0, 0, 1))
    rng = random.Random(seed)
    for k in range(12):
        a, r = rng.random() * math.tau, size * rng.uniform(.3, .66)
        x, y, z = r * math.cos(a), r * .7 * math.sin(a), 16 * size / 260
        lean = rng.uniform(-14, 14)
        model.add(tube([(x, y, z - 6), (x + lean * .4, y, z + 40), (x + lean, y, z + 74)], [4, 3, 2.4], 7), "bark",
                  WOOD)
        for j in range(8):
            b = math.tau * j / 8 + k
            c, s = math.cos(b), math.sin(b)
            model.add(grid([[(x + lean + c * 40 * t - s * w * v, y + s * 40 * t + c * w * v,
                              z + 74 + 12 * t - 34 * t * t - 2 * abs(v)) for v in (-1, 0, 1)]
                            for t, w in ((0, 1), (.3, 6), (.7, 5), (1, .4))]), "leaf", linear("#6F8F48") * rng.uniform(.8, 1.1),
                      sheet=True, angle=60)
    return model.finish()


def bg_sailboat():
    model = Model("bg_sailboat")
    boat_shell(model, 130, 38, 22, -6, IVORY, TEAK, WOOD)
    model.add(tube([(8, 0, 4), (8, 0, 170)], 1.6, 8), "wood", WOOD)
    model.add(tube([(8, 0, 30), (-54, 0, 30)], 1.3, 8), "wood", WOOD)
    for pts, tone in ((((6, 34), (-52, 33), (6, 164)), IVORY * 1.05), (((11, 30), (62, 24), (10, 146)), RED)):
        a, b, c = pts
        rows = []
        for i in range(9):
            t = i / 8
            p = (a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t)
            q = (b[0] + (c[0] - b[0]) * t, b[1] + (c[1] - b[1]) * t)
            rows.append([(p[0] + (q[0] - p[0]) * u, 12 * math.sin(math.pi * u) * (1 - t), p[1] + (q[1] - p[1]) * u)
                         for u in (0, .25, .5, .75, 1)])
        model.add(grid(rows), "cloth", tone, sheet=True, angle=80)
    return model.finish()


def bg_lighthouse():
    model = Model("bg_lighthouse")
    for k in range(5):
        r0, r1 = 26 - k * 2.6, 26 - (k + 1) * 2.6
        model.add(lathe([(r0, k * 34), (r1, (k + 1) * 34)], sides=28), "painted", RED if k % 2 else IVORY * 1.05, angle=60)
    model.add(lathe([(18, 170), (18, 175), (12, 175)], sides=28), "steel", STEEL, angle=30)
    model.add(lathe([(10, 175), (10, 195)], sides=20), "glow", linear("#FFE3A0"))
    model.add(lathe([(13, 195), (8, 206), (.001, 212)], sides=24), "painted", RED, angle=40)
    return model.finish()


def small_models():
    made = []
    m = Model("drop")
    m.add(lathe([(.9, 0), (.7, .12), (.001, .18)], sides=12), "glass", linear("#8CA7B2"))
    made.append(m.finish())
    m = Model("shell")
    rows = [[(r * math.cos(a), r * math.sin(a), .1 + .5 * math.sin(math.pi * min(1, r / 1.7)) + .07 * math.cos(a * 14))
             for a in (math.radians(20 + 140 * k / 28) for k in range(29))] for r in (.15, .6, 1.1, 1.5, 1.7)]
    m.add(grid(rows), "ceramic", lambda co: linear("#E6CDB4").lerp(linear("#C98A78"), min(1, co.y / 2)), sheet=True,
          angle=60)
    made.append(m.finish())
    m = Model("splinter")
    m.add(box((1.8, .22, .12), (0, 0, .08), .3), "wood", WOOD_LIGHT)
    made.append(m.finish())
    m = Model("bolthead")
    m.add(tube([(0, 0, 0), (0, 0, .35)], .6, 6), "steel", STEEL)
    made.append(m.finish())
    return made


def main():
    reset()
    made = [platform_cabins(DATA["platforms"][0]), support_pillar(DATA["supports"])]
    made += [jump(item, OBSTACLES[item["model"]]) for item in DATA["jumps"]]
    made += loose_models()
    made += [
        big_wheelhouse(), big_funnel(), big_vent(), big_lifebuoyrack(), big_engine(), big_boiler(), big_gauges(),
        big_valves(), big_toolbox(), big_hatch(), big_pool(), big_deckchair(), big_umbrella(), big_lifeboat(),
        big_crates(), big_ropecoil(), big_winch(), big_barrel(), big_anchor(), big_mast(), big_bitts(), bg_rail(),
        bg_hull(), bg_sea(), island("bg_island", 330, 2), island("bg_island_b", 240, 5), bg_sailboat(), bg_lighthouse(),
    ]
    made += small_models()
    export(TRACK, made)


main()
