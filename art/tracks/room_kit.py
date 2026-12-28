"""Piezas de interiores que comparten las pistas bajo techo (docs/flujo-escenarios.md): paredes
con vanos, techo, puertas, mesas, sillas, estantes, libros, lápices y lámparas.

Se importa después de track_kit. Las medidas están en unidades (40 = 1 metro).
"""
from track_kit import *  # noqa: F401,F403

WOOD, WOOD_DARK, WOOD_LIGHT = linear("#B98A5E"), linear("#84603F"), linear("#D9C9A8")
STEEL, BLACK, WHITE = linear("#A3A8AB"), linear("#2B2D30"), linear("#EDE9DF")
CREAM = linear("#E8DDC4")


# --- Ambiente ----------------------------------------------------------------
def _wall_pieces(length, height, holes):
    """Rectángulos (u0, u1, v0, v1) que cubren la pared menos los vanos (u0, u1, v0, v1)."""
    cuts = sorted({0.0, length, *[h[0] for h in holes], *[h[1] for h in holes]})
    pieces = []
    for a, b in zip(cuts, cuts[1:]):
        level = 0.0
        for hole in sorted((h for h in holes if h[0] <= a and h[1] >= b), key=lambda h: h[2]):
            if hole[2] > level:
                pieces.append((a, b, level, hole[2]))
            level = hole[3]
        if level < height:
            pieces.append((a, b, level, height))
    return pieces


def room(rect, height, color, holes=None, skirting=None, band=None, family="plaster",
         name="bg_room", rail=None):
    """Cuatro paredes en coordenadas de la pista (rect de Godot: x0, z0, x1, z1).
    holes: {"n"|"s"|"e"|"w": [(desde, hasta, bajo, alto)]} con la coordenada de la pista a lo
    largo de la pared. band: (alto, color, familia) para un revestimiento inferior. rail:
    (altura, color) para una moldura."""
    model = Model(name)
    x0, z0, x1, z1 = rect
    holes = holes or {}
    thick = 6.0
    tint = mottled(color, .05, .012)
    for side in "nsew":
        along_x = side in "ns"
        start, end = (x0, x1) if along_x else (z0, z1)
        fixed = {"n": z0 - thick / 2, "s": z1 + thick / 2, "w": x0 - thick / 2,
                 "e": x1 + thick / 2}[side]
        inward = {"n": 1, "s": -1, "w": 1, "e": -1}[side]
        gaps = [(a - start, b - start, low, high) for a, b, low, high in holes.get(side, [])]

        def put(u0, u1, v0, v1, depth, offset, kind, tone, bevel=0.0):
            middle, z = start + (u0 + u1) / 2, (v0 + v1) / 2
            at = fixed + inward * offset
            size = (u1 - u0, depth, v1 - v0) if along_x else (depth, u1 - u0, v1 - v0)
            center = (middle, -at, z) if along_x else (at, -middle, z)
            model.add(box(size, center), kind, tone, bevel=bevel)

        for u0, u1, v0, v1 in _wall_pieces(end - start, height, gaps):
            put(u0, u1, v0, v1, thick, 0, family, tint)
            if band and v0 < band[0]:
                put(u0, u1, v0, min(v1, band[0]), .6, thick / 2 + .3, band[2], band[1])
            if band and v0 < band[0] <= v1:
                put(u0, u1, band[0], band[0] + 2.0, 1.6, thick / 2 + .8, "wood", band[1] * .8, .3)
            if v0 == 0.0 and skirting is not None:
                put(u0, u1, 0, 5.0, 1.4, thick / 2 + .7, "wood", skirting, .3)
            if rail and v0 <= rail[0] < v1:
                put(u0, u1, rail[0], rail[0] + 3.5, 1.4, thick / 2 + .7, "wood", rail[1], .4)
    return model.finish()


def ceiling(rect, height, color, name="bg_ceiling", beams=0, beam_color=None):
    """Techo; va con "gi": "probe" para que no tape la luz del ambiente al hornear."""
    model = Model(name)
    x0, z0, x1, z1 = rect
    rows = [[(x0 + (x1 - x0) * i / 8, -z1 + (z1 - z0) * j / 8, height) for i in range(9)]
            for j in range(9)]
    model.add(grid(rows), "plaster", color, facing=(0, 0, -1))
    for i in range(beams):
        x = x0 + (x1 - x0) * (i + .5) / beams
        model.add(box((9, z1 - z0, 8), (x, -(z0 + z1) / 2, height - 4)), "wood",
                  mottled(beam_color, .12, .04, i), bevel=.5)
    return model.finish()


def window_frame(name, width, height, color, panes=(3, 2), curtain=None, sill=None):
    """Marco para un vano; origen en el centro de su base, el interior mira a +Y."""
    model = Model(name)
    for x in (-width / 2, width / 2):
        model.add(box((5, 9, height + 5), (x, 0, height / 2)), "wood", color, bevel=.5)
    for z in (0, height):
        model.add(box((width + 5, 9, 5), (0, 0, z)), "wood", color, bevel=.5)
    for i in range(1, panes[0]):
        model.add(box((2.4, 3, height), (-width / 2 + width * i / panes[0], 0, height / 2)),
                  "wood", color, bevel=.3)
    for i in range(1, panes[1]):
        model.add(box((width, 3, 2.4), (0, 0, height * i / panes[1])), "wood", color, bevel=.3)
    model.add(box((width + 18, 15, 2.6), (0, 7, -3.4)), "wood", sill if sill is not None else color,
              bevel=.6)
    if curtain is not None:
        model.add(tube([(-width / 2 - 22, 11, height + 9), (width / 2 + 22, 11, height + 9)], 1.2,
                       10), "steel", STEEL)
        for side in (-1, 1):
            rows = []
            for j in range(9):
                z = height + 8 - (height + 26) * j / 8
                squeeze = 1.0 - .28 * math.sin(math.pi * min(1.0, j / 6)) ** 2
                rows.append([(side * (width / 2 + 20 - 34 * squeeze * i / 40),
                              11 + 2.2 * math.sin(i * .95) * (.7 + .3 * j / 8), z)
                             for i in range(41)])
            model.add(grid(rows), "cloth", mottled(curtain, .1, .06), angle=80,
                      facing=(0, 1, 0))
    return model.finish()


def door(name, width, height, color, frame, glass=False, handle=None):
    """Puerta cerrada contra la pared; origen en el centro de su base, mira a +Y."""
    model = Model(name)
    model.add(box((width, 3, height), (0, 1.5, height / 2)), "wood", mottled(color, .08, .03),
              bevel=.6)
    for z, tall in ((height * .27, height * .36), (height * .72, height * .4)):
        if glass and z > height / 2:
            model.add(box((width * .6, .8, tall), (0, 3.1, z)), "glass", linear("#8FA5AD"))
        else:
            model.add(box((width * .68, 1.0, tall), (0, 3.0, z)), "wood", color * .88, bevel=.4)
    for x in (-width / 2 - 3, width / 2 + 3):
        model.add(box((6, 5, height + 6), (x, 2, height / 2 + 3)), "wood", frame, bevel=.6)
    model.add(box((width + 12, 5, 6), (0, 2, height + 3)), "wood", frame, bevel=.6)
    tone = handle if handle is not None else STEEL
    model.add(tube([(width * .4, 3, height * .45), (width * .4, 7, height * .45),
                    (width * .28, 7, height * .45)], 1.0, 8), "steel", tone)
    return model.finish()


def picture(name, width, height, frame, colors, seed=0):
    """Cuadro con manchas de color (sin imágenes reconocibles); el dorso apoya en Y = 0."""
    model = Model(name)
    model.add(box((width, 1.6, height), (0, .8, height / 2)), "wood", frame, bevel=.4)

    def paint(co):
        value = noise.noise(Vector((co.x * .07, co.z * .07, seed * 3.7)))
        return colors[int((value + 1.0) * 3.5 + co.z / height) % len(colors)]

    rows = [[(-width / 2 + 3 + (width - 6) * i / 28, 1.75, 3 + (height - 6) * j / 20)
             for i in range(29)] for j in range(21)]
    model.add(grid(rows), "paper", paint, facing=(0, 1, 0))
    return model.finish()


# --- Muebles ----------------------------------------------------------------
def table(spec, top_color, leg_color, family="wood", leg="square", apron=5.0, planks=None,
          leg_family=None):
    """Mesa de "platforms": tapa lisa o de tablones, faja y patas hasta el piso."""
    model = Model("platform_" + spec["name"])
    x0, z0, x1, z1 = spec["rect"]
    top, thick = spec["top"] - .1, spec["thickness"]
    y0, y1 = -z1, -z0
    if planks:
        plank_top(model, x0, x1, y0, y1, top, thick, top_color, width=planks, gap=.3,
                  family=family)
    else:
        nx, ny = max(1, round((x1 - x0) / 60)), max(1, round((y1 - y0) / 60))
        rows = [[(x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny, top) for i in range(nx + 1)]
                for j in range(ny + 1)]
        model.add(grid(rows), family, mottled(top_color, .07, .02), sheet=True)
        model.add(box((x1 - x0, y1 - y0, thick - .06), ((x0 + x1) / 2, (y0 + y1) / 2,
                                                       top - thick / 2 - .05)),
                  family, top_color * .92, bevel=min(.5, thick * .25))
    under = top - thick
    legs = leg_family or family
    if apron:
        for y in (y0 + 4, y1 - 4):
            model.add(box((x1 - x0 - 10, 2, apron), ((x0 + x1) / 2, y, under - apron / 2)), legs,
                      mottled(leg_color, .08, .05), bevel=.3)
        for x in (x0 + 4, x1 - 4):
            model.add(box((2, y1 - y0 - 8, apron), (x, (y0 + y1) / 2, under - apron / 2)), legs,
                      mottled(leg_color, .08, .05), bevel=.3)
    for x, z, radius in spec["legs"]:
        if leg == "round":
            model.add(tube([(x, -z, 0), (x, -z, under)], [radius * .75, radius], 16), legs,
                      leg_color, angle=50)
            model.add(tube([(x, -z, 0), (x, -z, 2)], radius * .95, 16), "plastic", BLACK)
        else:
            side = radius * 1.5
            model.add(box((side, side, under), (x, -z, under / 2)), legs,
                      mottled(leg_color, .12, .08, x), bevel=.8)
    return model.finish()


def chair(name, seat, wood, height=18.0, width=18.0, metal=False, back=20.0):
    model = Model(name)
    half = width / 2 - 1.2
    family, tone = ("steel", STEEL * .8) if metal else ("wood", wood)
    for x in (-half, half):
        model.add(tube([(x * 1.06, -half * 1.06, 0), (x, -half, height)], .9, 10), family, tone)
        model.add(tube([(x * 1.06, half * 1.15, 0), (x, half, height),
                        (x, half + 2.5, height + back)], .9, 10), family, tone)
        model.add(tube([(x, -half, height * .4), (x, half, height * .4)], .6, 8), family, tone)
    model.add(box((width, width, 1.8), (0, 0, height + .6)), "wood", seat, bevel=.8)
    for z in (height + back * .55, height + back * .92):
        model.add(box((width, 1.2, back * .22), (0, half + 1.4 + (z - height) * .08, z)), "wood",
                  seat, bevel=.5)
    return model.finish()


def shelf(name, width, height, depth, wood, colors, rows=4, seed=0, back=True):
    """Biblioteca con libros y cajas; origen en el centro de su base, abre hacia -Y."""
    rng = random.Random(seed)
    model = Model(name)
    tint = mottled(wood, .1, .03, seed)
    for x in (-width / 2 + 1, width / 2 - 1):
        model.add(box((2, depth, height), (x, 0, height / 2)), "wood", tint, bevel=.3)
    if back:
        model.add(box((width - 2, .8, height), (0, depth / 2 - .4, height / 2)), "wood",
                  wood * .75)
    step = (height - 4) / rows
    for r in range(rows + 1):
        model.add(box((width - 3, depth, 1.8), (0, 0, 3 + r * step - (1 if r == rows else 0))),
                  "wood", tint, bevel=.3)
    for r in range(rows):
        x, z = -width / 2 + 3, 3.9 + r * step
        while x < width / 2 - 8:
            if rng.random() < .16:
                w = rng.uniform(9, 13)
                if x + w > width / 2 - 3:
                    break
                model.add(box((w, depth * .7, step * .5), (x + w / 2, 0, z + step * .25)), "paper",
                          rng.choice(colors) * .9, bevel=.5)
                x += w + 1.5
                continue
            w, h = rng.uniform(1.6, 4.0), step * rng.uniform(.6, .84)
            lean = rng.uniform(-.02, .02)
            tone = rng.choice(colors) * rng.uniform(.75, 1.1)
            model.add(box((w - .15, depth * .66, h), (x + w / 2, -depth * .1, z + h / 2), 0, lean),
                      "paper", tone, bevel=.2, segments=1)
            model.add(box((w * .7, .1, h * .1), (x + w / 2, -depth * .43 - .03, z + h * .78)),
                      "painted", CREAM)
            x += w
    return model.finish()


def book(model, size, center, turn, color, pages=None):
    """Libro acostado: tapas, lomo redondo y hojas. center: el de su base."""
    w, d, h = size
    cos, sin = math.cos(turn), math.sin(turn)

    def at(x, y, z):
        return (center[0] + x * cos - y * sin, center[1] + x * sin + y * cos, center[2] + z)

    cover = min(.5, h * .14)
    model.add(box((w - .8, d - .8, h - 2 * cover), at(.3, 0, h / 2), turn), "paper",
              pages if pages is not None else CREAM)
    for z in (cover / 2, h - cover / 2):
        model.add(box((w, d, cover), at(0, 0, z), turn), "painted", mottled(color, .08, .1),
                  bevel=cover * .3)
    model.add(box((cover, d, h - .02), at(-w / 2 + cover / 2, 0, h / 2), turn), "painted", color,
              bevel=cover * .3)
    model.add(box((w * .5, d * .16, .06), at(0, d * .2, h + .01), turn), "painted", CREAM)
    model.add(box((w * .3, d * .05, .06), at(0, 0, h + .01), turn), "painted", CREAM)


def book_stack(name, count, colors, size=(26, 34), seed=0):
    rng = random.Random(seed)
    model = Model(name)
    z = 0.0
    for i in range(count):
        h = rng.uniform(2.6, 5.2)
        k = 1.0 - i * .05
        book(model, (size[0] * k, size[1] * k, h), (rng.uniform(-1, 1), rng.uniform(-1, 1), z),
             rng.uniform(-.25, .25), colors[i % len(colors)])
        z += h
    return model.finish()


def pencil(model, start, end, radius, color, tip=True, sides=6):
    """Lápiz hexagonal entre dos puntos, con punta y goma."""
    start, end = Vector(start), Vector(end)
    along = (end - start).normalized()
    cone = radius * 4.2 if tip else 0.0
    model.add(tube([start + along * radius * 1.6, end - along * cone], radius, sides), "painted",
              color, angle=30)
    model.add(tube([start + along * radius * .9, start + along * radius * 1.9], radius * 1.04, 12),
              "steel", STEEL)
    model.add(tube([start, start + along * radius], radius * .92, 12), "plastic",
              linear("#C98A86"))
    if tip:
        model.add(tube([end - along * cone, end - along * cone * .28], [radius * .98, radius * .3],
                       12), "wood", WOOD_LIGHT)
        model.add(tube([end - along * cone * .28, end], [radius * .3, radius * .04], 8), "painted",
                  color * .7)


def pencil_cup(name, radius, height, color, colors, seed=0):
    rng = random.Random(seed)
    model = Model(name)
    model.add(lathe([(radius, 0), (radius * 1.04, .4), (radius * 1.04, height), (radius * .94, height),
                     (radius * .92, .8), (.001, .8)]), "ceramic", color, angle=50)
    for i in range(7):
        a = i * 2.4
        low = Vector((math.cos(a + 2.6) * radius * .5, math.sin(a + 2.6) * radius * .5, 1.2))
        high = Vector((math.cos(a) * radius * .85, math.sin(a) * radius * .85,
                       height * rng.uniform(1.45, 1.9)))
        pencil(model, low, high, radius * .11, colors[i % len(colors)])
    return model.finish()


def table_lamp(name, base, shade, height=34.0, lit=True):
    model = Model(name)
    model.add(lathe([(6.5, 0), (7, .5), (6.6, 1.6), (2.0, 2.6), (3.4, 7), (4.4, 12), (3.0, 17),
                     (1.0, 19), (.9, height * .74), (.001, height * .75)]), "ceramic", base,
              angle=50)
    glow = shade * (1.7 if lit else 1.0)
    model.add(lathe([(11.5, height * .56), (7.4, height)], sides=40), "cloth", glow, angle=60)
    model.add(ball(2.6, (0, 0, height * .72), detail=2), "ceramic", linear("#FFE9C0") * 1.4)
    return model.finish()


def clock(name, radius, rim):
    """Reloj de pared; el dorso apoya en Y = 0 y mira a -Y."""
    model = Model(name)
    model.add(tube([(0, 0, 0), (0, -2.4, 0)], radius, 48), "plastic", rim, angle=50)
    model.add(tube([(0, -2.3, 0), (0, -2.6, 0)], radius * .9, 48), "paper", WHITE)
    for i in range(12):
        a = math.tau * i / 12
        model.add(box((radius * .05, .2, radius * .14),
                      (math.sin(a) * radius * .76, -2.7, math.cos(a) * radius * .76), 0, a),
                  "painted", BLACK)
    for a, reach, w in ((1.0, .5, .07), (-1.1, .72, .045)):
        model.add(box((radius * w, .2, radius * reach),
                      (math.sin(a) * radius * reach / 2, -2.8, math.cos(a) * radius * reach / 2),
                      0, a), "painted", BLACK)
    return model.finish()


# --- Juguetes ----------------------------------------------------------------
def teddy(name, bow):
    """Oso de peluche sentado; mira a -Y."""
    model = Model(name)
    fur = mottled(linear("#9C7350"), .3, .5)
    light = mottled(linear("#CBAA82"), .2, .5)

    def part(radius, center, stretch=(1, 1, 1), tint=fur, seed=0.0):
        model.add(ball(radius, center, stretch, .05, 3, seed, 6.0), "cloth", tint, angle=80)

    part(11, (0, 0, 11), (1, .88, 1.05))
    part(7.6, (0, -3.6, 11.5), (1, .82, 1.1), light)
    part(8.6, (0, -1, 27), (1.05, .95, .95), fur, 2.0)
    part(4.0, (0, -7.6, 25), (1.1, .9, .8), light)
    for side in (-1, 1):
        part(3.3, (side * 7.0, 0, 33.5), (1, .6, 1))
        part(2.1, (side * 7.0, -1.4, 33.4), (1, .5, 1), light)
        part(4.3, (side * 11.2, -5, 15.5), (.8, 1.5, .9))
        part(5.0, (side * 8.6, -12, 5), (.95, 1.7, .95))
        part(3.4, (side * 8.8, -20, 5.2), (1, .3, 1), light)
        model.add(ball(.95, (side * 3.1, -8.2, 28.6), detail=2), "ceramic", BLACK)
    model.add(ball(1.4, (0, -11, 26.2), (1.3, .8, .9), detail=2), "ceramic", BLACK)
    for side in (-1, 1):
        model.add(ball(3.0, (side * 3.4, -8.6, 19.2), (1.25, .45, .8), .1), "cloth", bow, angle=80)
    model.add(ball(1.2, (0, -9.4, 19.2), detail=2), "cloth", bow * .8)
    return model.finish()


def toybox(name, wood, lid, colors):
    """Baúl abierto lleno de juguetes; el frente mira a -Y."""
    model = Model(name)
    for y in (-18, 18):
        plank_top(model, -32, 32, y - 1, y + 1, 21, 20, wood, width=9)
    for x in (-32, 32):
        model.add(box((2, 36, 20), (x, 0, 11)), "wood", mottled(wood, .1, .1), bevel=.3)
    model.add(box((62, 34, 14), (0, 0, 7.5)), "wood", WOOD_DARK)
    model.add(box((66, 2.4, 37), (0, 27.5, 37), 0, 0, -.45), "wood", mottled(lid, .08, .05),
              bevel=.6)
    rng = random.Random(12)
    for i in range(26):
        at = (rng.uniform(-26, 26), rng.uniform(-13, 13), rng.uniform(15.5, 20))
        if i % 3 == 0:
            model.add(ball(rng.uniform(3, 5), at, detail=3), "plastic", colors[i % 6], angle=80)
        else:
            s = rng.uniform(5, 8)
            model.add(box((s, s, s), at, rng.random() * 3, rng.random(), rng.random()), "wood",
                      mottled(colors[i % 6], .1, .3), bevel=.4)
    for x in (-20, 20):
        model.add(box((5, .6, 5), (x, -19.3, 17)), "steel", STEEL * .8, bevel=.2)
    return model.finish()


def beach_ball(name, colors, pole):
    """Pelota de gajos (seis colores) con casquetes."""
    model = Model(name)
    model.add(ball(9, (0, 0, 9), detail=5), "plastic",
              lambda co: colors[int((math.atan2(co.y, co.x) / math.tau + 1) * 6) % 6]
              if abs(co.z - 9) < 8.4 else pole, angle=80)
    return model.finish()


# --- Menudencias para "scatter" -----------------------------------------------
def clip():
    model = Model("clip")
    model.add(tube([(0, 0, .14), (2.2, 0, .14), (2.6, .35, .14), (2.2, .7, .14), (-.4, .7, .14),
                    (-.75, .3, .14), (-.4, -.2, .14), (1.8, -.2, .14)], .09, 5), "steel", STEEL)
    return model.finish()


def dust(color=STEEL):
    model = Model("dust")
    model.add(ball(.35, (0, 0, .1), (1.3, 1, .4), .7, 1, 5.0), "cloth", color)
    return model.finish()


def ceiling_lights(spots, height, color="#EDF5FF", size=(64, 26)):
    """Plafones con dos tubos; spots: [(x, z)] de la pista. Con "gi": "probe"."""
    model = Model("bg_lights")
    for x, z in spots:
        model.add(box((*size, 2.4), (x, -z, height - 1)), "plastic", WHITE, bevel=.4)
        for dy in (-size[1] * .27, size[1] * .27):
            model.add(tube([(x - size[0] * .44, -z + dy, height - 2.6),
                            (x + size[0] * .44, -z + dy, height - 2.6)], 2.0, 10), "glow",
                      linear(color))
    return model.finish()
