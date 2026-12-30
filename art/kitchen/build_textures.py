"""Genera las texturas PBR repetibles del escenario Cocina (RF-80, RF-81, DT-08).

Uso: blender --background --factory-startup --python art/kitchen/build_textures.py -- \
         [--only nombre] [--out client/assets/kitchen/textures]

Cada material produce NOMBRE_albedo.png, NOMBRE_orm.png (R oclusión, G rugosidad,
B metálico) y NOMBRE_normal.png (+Y, convención de Godot). Las versiones "_macro" son de la
Cocina: los demás ambientes comparten las básicas.

Escala: 40 unidades (u) = 1 metro. Las alturas se calculan en u y la normal sale de ellas.
Los arreglos se tratan como se ve la imagen (fila 0 arriba, V hacia abajo) y se invierten
al guardar, porque Blender pone la fila 0 abajo. Todo el ruido es periódico.
"""
import math
import os
import sys
import time

import bpy
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def option(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/kitchen/textures")))
ONLY = option("--only", "")


# --- Utilidades periódicas -----------------------------------------------------------

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def color(code):
    return np.array([int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)


def noise(n, fx, fy, seed):
    """Ruido de valor periódico entre 0 y 1, con fx por fy celdas en toda la imagen."""
    grid = np.random.default_rng(seed).random((fy, fx), np.float32)

    def axis(f):
        q = (np.arange(n, dtype=np.float32) + .5) * f / n
        i = q.astype(np.int64)
        t = q - i
        return i % f, (i + 1) % f, t * t * (3 - 2 * t)

    x0, x1, tx = axis(fx)
    y0, y1, ty = axis(fy)
    a, b = grid[:, x0], grid[:, x1]
    rows = a + (b - a) * tx
    top, bottom = rows[y0], rows[y1]
    return top + (bottom - top) * ty[:, None]


def fbm(n, fx, fy, seed, octaves=4, gain=.5):
    total, weight, norm = np.zeros((n, n), np.float32), 1.0, 0.0
    for i in range(octaves):
        total += weight * noise(n, min(fx << i, n), min(fy << i, n), seed + i * 101)
        norm += weight
        weight *= gain
    return total / norm


def stamp(canvas, x, y, angle, length, radius, value):
    """Trazo suave de extremos redondeados (en píxeles) que da la vuelta por los bordes.

    Combina por máximo. Con length 0 es un punto.
    """
    n = canvas.shape[0]
    dx, dy = math.cos(angle), math.sin(angle)
    reach_x = int(abs(dx) * length / 2 + radius) + 2
    reach_y = int(abs(dy) * length / 2 + radius) + 2
    ix = np.arange(int(x) - reach_x, int(x) + reach_x + 1)
    iy = np.arange(int(y) - reach_y, int(y) + reach_y + 1)
    px, py = ix - x, (iy - y)[:, None]
    along = np.clip(px * dx + py * dy, -length / 2, length / 2)
    distance = np.hypot(px - along * dx, py - along * dy)
    alpha = np.clip(radius + .5 - distance, 0, 1) * value
    where = np.ix_(iy % n, ix % n)
    canvas[where] = np.maximum(canvas[where], alpha)


def strokes(n, seed, count, length, radius, value=(.5, 1.0), angle=None, spread=math.pi,
            bend=0.0):
    """Muchos trazos al azar; length, radius y value son rangos."""
    rng = np.random.default_rng(seed)
    canvas = np.zeros((n, n), np.float32)
    for _ in range(count):
        x, y = rng.uniform(0, n, 2)
        a = rng.uniform(0, math.tau) if angle is None else angle + rng.uniform(-spread, spread)
        size, r, v = rng.uniform(*length), rng.uniform(*radius), rng.uniform(*value)
        parts = 3 if bend else 1
        for _ in range(parts):
            step = size / parts
            stamp(canvas, x, y, a, step, r, v)
            turn = a + rng.uniform(-bend, bend)
            x += step / 2 * (math.cos(a) + math.cos(turn))
            y += step / 2 * (math.sin(a) + math.sin(turn))
            a = turn
    return canvas


def mean_to(field, target):
    """Desplaza el campo para que su media sea la pedida."""
    out = field + (target - field.mean())
    return np.clip(out + (target - np.clip(out, 0, 1).mean()), 0, 1)


def tinted(gray, tint):
    return np.clip(gray[..., None] * np.array(tint, np.float32), 0, 1)


def normal_map(height, span):
    """Normal +Y desde la altura en u, con derivadas periódicas."""
    pixel = span / height.shape[0]
    du = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * pixel)
    # Las filas crecen hacia abajo y la normal +Y apunta hacia arriba.
    dv = (np.roll(height, 1, 0) - np.roll(height, -1, 0)) / (2 * pixel)
    vector = np.stack([-du, -dv, np.ones_like(du)], -1)
    vector /= np.linalg.norm(vector, axis=-1, keepdims=True)
    return vector * .5 + .5


def save(name, channels):
    n = channels.shape[0]
    image = bpy.data.images.new(name, n, n, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    pixels = np.ones((n, n, 4), np.float32)
    pixels[..., :3] = np.clip(channels[::-1], 0, 1)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = os.path.join(OUT, name + ".png")
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


# --- Materiales ----------------------------------------------------------------------
# Cada función devuelve (albedo RGB, oclusión, rugosidad, metálico, altura en u, lado en u).

def floor():
    n, span, tiles = 4096, 48.0, 4
    size = span / tiles
    px = span / n
    rng = np.random.default_rng(11)
    pos = (np.arange(n, dtype=np.float32) + .5) * px
    index = (pos // size).astype(int)
    local = pos - index * size - size / 2  # Desde el centro de la baldosa.
    u, v = local, local[:, None]

    # Distancia con signo a la baldosa: negativa dentro de la cerámica.
    half, corner = size / 2 - .25, .32
    qx, qy = np.abs(u) - half + corner, np.abs(v) - half + corner
    edge = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) \
        + np.minimum(np.maximum(qx, qy), 0) - corner
    edge = edge + (fbm(n, 96, 96, 12, 3) - .5) * .06

    # Esquinas cachadas: un bocado irregular en pocas baldosas.
    chip = np.zeros((n, n), np.float32)
    ragged = fbm(n, 160, 160, 13, 3) - .5
    for _ in range(5):
        col, row = rng.integers(0, tiles, 2)
        sx, sy = rng.choice((-1, 1), 2)
        cx = (col + .5) * size + sx * (half - .06)
        cy = (row + .5) * size + sy * (half - .06)
        dx = (pos - cx + span / 2) % span - span / 2
        dy = (pos - cy + span / 2) % span - span / 2
        d = np.hypot(dx, dy[:, None] * 1.3) + ragged * .7
        reach = rng.uniform(.45, .7)
        chip = np.maximum(chip, smooth(reach + .02, reach - .02, d))
    chip *= smooth(.02, -.02, edge)
    tile = smooth(.012, -.012, edge)

    # Color por baldosa en damero; la de arriba a la izquierda es crema.
    ids = index[:, None], index[None, :]
    odd = (ids[0] + ids[1]) % 2
    base = np.stack([color("#E8E2D6"), color("#A9BCC9")])[odd]
    darken = rng.uniform(.085, .135, (tiles, tiles)).astype(np.float32)
    albedo = base * (1 - darken[ids])[..., None]
    mottle = fbm(n, 24, 24, 14, 5) - .5
    speck = fbm(n, 1024, 1024, 15, 2) - .5
    albedo *= (1 + mottle * .045 + speck * .030)[..., None]

    # Picaduras y rayones finos del esmalte.
    pits = strokes(n, 16, 2600, (0, 2), (.6, 2.2)) * tile
    scratch = strokes(n, 17, 420, (20, 190), (.35, .9), (.3, 1.0), bend=.12) * tile
    albedo *= (1 - pits * .22)[..., None]
    albedo += (scratch * .045)[..., None]

    # Junta: arena y suciedad irregular.
    sand = fbm(n, 768, 768, 18, 3) - .5
    grime = smooth(.42, .72, fbm(n, 40, 40, 19, 4))
    grout = color("#8E8B84") * (1 + sand * .28 - grime * .17)[..., None]
    albedo = albedo * tile[..., None] + grout * (1 - tile)[..., None]
    # Cerámica cruda en las cachaduras.
    biscuit = color("#B7A58E") * (1 + sand * .25 - grime * .12)[..., None]
    albedo = albedo * (1 - chip)[..., None] + biscuit * chip[..., None]

    # Polvo acumulado junto a las juntas.
    dust = smooth(-.55, -.02, edge) * tile * smooth(.35, .75, fbm(n, 64, 64, 20, 4))
    albedo += (color("#968A75") - albedo) * (dust * .38)[..., None]

    smear = smooth(.45, .75, fbm(n, 12, 20, 21, 5))
    prints = np.zeros((n, n), np.float32)
    for _ in range(14):
        x, y = rng.uniform(0, n, 2)
        stamp(prints, x, y, rng.uniform(0, math.pi), rng.uniform(20, 40), rng.uniform(20, 32), 1)
    ridges = smooth(.35, .65, fbm(n, 512, 512, 22, 2))
    prints *= .45 + .55 * ridges

    rough = .22 + smear * .20 + prints * .16 + scratch * .22 + pits * .30 + speck * .05
    rough = rough * tile + (.9 + sand * .08) * (1 - tile)
    rough = rough * (1 - chip) + .78 * chip
    rough += dust * .3

    # Altura: canto redondeado, cuerpo levemente combado y ondulación del esmalte.
    bevel = np.sqrt(np.clip(1 - (1 - np.clip(-edge / .22, 0, 1)) ** 2, 0, 1))
    tilt = rng.uniform(-.0012, .0012, (2, tiles, tiles)).astype(np.float32)
    body = .085 * bevel + tilt[0][ids] * u + tilt[1][ids] * v \
        + (fbm(n, 20, 20, 23, 2) - .5) * .040
    body += -pits * .018 - scratch * .006
    joint = sand * .050 + (fbm(n, 192, 192, 24, 2) - .5) * .012
    height = np.where(edge < 0, body, joint)
    height = height * (1 - chip) + (.035 + ragged * .06) * chip

    ao = 1 - (1 - tile) * .28 - np.clip(1 - np.abs(edge) / .12, 0, 1) * .12 - chip * .1 \
        - pits * .2
    return albedo, ao, rough, 0.0, height, span


def wood(macro=False):
    n, span = 2048, 24.0
    rng = np.random.default_rng(31)
    y, x = (np.mgrid[0:n, 0:n].astype(np.float32) + .5) / n

    # Nudos: empujan la veta a su alrededor.
    warp = (fbm(n, 3, 4, 32, 3) - .5) * .085 + (fbm(n, 8, 32, 33, 3) - .5) * .012
    knot = np.zeros((n, n), np.float32)
    rings = np.zeros((n, n), np.float32)
    for cx, cy, r in ((.22, .31, .016), (.71, .77, .011), (.55, .08, .007)):
        dx = (x - cx + .5) % 1 - .5
        dy = (y - cy + .5) % 1 - .5
        d = np.hypot(dx / 2.4, dy) + (fbm(n, 48, 96, 34, 3) - .5) * r * .5
        push = np.exp(-(dx / .11) ** 2 - (dy / (r * 2.6)) ** 2)
        warp -= np.tanh(dy / (r * .7)) * push * r * 1.3
        core = smooth(r * 1.05, r * .6, d)
        knot = np.maximum(knot, core)
        rings += smooth(r * 2.4, r, d) * (1 - core) * np.sin(d / r * 9)

    # Anillos: separación irregular, con la madera tardía oscura de un lado.
    spacing = noise(n, 1, 14, 35)[:, :1]
    phase = (y + warp) * 19 + (spacing[:, 0][((y + warp) % 1 * n).astype(int) % n] - .5) * 2.4
    cycle = phase % 1
    late = smooth(.45, .86, cycle) * smooth(1.0, .91, cycle)
    strength = .45 + .9 * fbm(n, 4, 24, 36, 2)

    # Fibras finas, estiradas a lo largo de la veta y deformadas como los anillos.
    rows = (((y + warp) % 1) * n).astype(int) % n
    cols = np.arange(n)[None, :]
    fiber = fbm(n, 24, 640, 37, 2)[rows, cols] - .5
    streak = fbm(n, 6, 160, 38, 3)[rows, cols] - .5
    pores = strokes(n, 39, 9000, (5, 22), (.5, 1.3), (.3, 1.0), angle=0.0, spread=.03)
    pores *= .35 + .65 * late
    broad = fbm(n, 2, 5, 40, 3) - .5

    gray = -late * strength * .105 + fiber * .075 + streak * .10 + broad * .07 \
        - pores * .12 - knot * (.27 + fiber * .2) + rings * .045
    albedo = tinted(mean_to(gray, .85), (1.008, 1.0, .988))
    wear = strokes(n, 41, 160, (30, 260), (.4, .9), (.2, 1.0), bend=.15)
    if macro:
        # Barniz gastado: la veta tardía brilla y el poro queda mate.
        rough = .46 + (fbm(n, 6, 10, 42, 4) - .5) * .32 + pores * .26 - late * strength * .10 \
            + fiber * .12 + wear * .18 + knot * .08
        height = late * strength * .016 + fiber * .014 + streak * .010 - pores * .030 \
            - wear * .005 + (fbm(n, 5, 8, 43, 2) - .5) * .03
    else:
        rough = .43 + (fbm(n, 6, 10, 42, 4) - .5) * .18 + pores * .12 + late * .03 \
            + wear * .14 + knot * .05
        height = late * strength * .006 + fiber * .006 + streak * .004 - pores * .012 \
            - wear * .002 + (fbm(n, 5, 8, 43, 2) - .5) * .03
    ao = 1 - pores * .15
    return albedo, ao, rough, 0.0, height, span


def paper():
    n, span = 2048, 16.0
    light = strokes(n, 51, 9000, (8, 34), (.4, 1.0), bend=.6)
    dark = strokes(n, 52, 7000, (8, 30), (.4, 1.0), bend=.6)
    motes = strokes(n, 53, 1500, (0, 5), (.7, 2.0), (.3, 1.0))
    pulp = fbm(n, 256, 256, 54, 3) - .5
    cloudy = fbm(n, 12, 12, 55, 4) - .5
    # Manchas de grasa: ruido con bordes difusos, para que no parezcan objetos.
    grease = smooth(.56, .80, fbm(n, 9, 9, 56, 5)) * (.75 + .5 * fbm(n, 64, 64, 59, 2))
    yy, xx = np.mgrid[0:n, 0:n]
    gray = light * .075 - dark * .085 - motes * .22 + pulp * .075 + cloudy * .055 \
        - grease * .045
    albedo = tinted(mean_to(gray, .87), (1.006, 1.0, .99))

    # Pliegues suaves: líneas largas difuminadas con deformación.
    crease = np.zeros((n, n), np.float32)
    for k, (a, b, phase) in enumerate(((1, 1, .13), (-1, 2, .57), (2, 1, .81))):
        wave = (a * xx + b * yy) / n + phase + (fbm(n, 4, 4, 60 + k, 3) - .5) * .25
        d = ((wave + .5) % 1 - .5) / math.hypot(a, b) * span
        crease += np.exp(-np.abs(d) / .22) * smooth(.35, .65, fbm(n, 3, 3, 70 + k, 2)) \
            * (1 if k % 2 else -1)
    albedo += (crease * .018)[..., None]
    rough = .8 - grease * .22 + pulp * .08
    height = crease * .035 + (light + dark) * .004 + pulp * .012 \
        + (fbm(n, 24, 24, 80, 3) - .5) * .040
    return albedo, 1.0, rough, 0.0, height, span


def steel():
    n, span = 1024, 16.0
    brush = fbm(n, 6, 512, 91, 2) - .5
    long_ = fbm(n, 3, 128, 92, 3) - .5
    lines = strokes(n, 93, 2600, (40, 320), (.3, .6), (.2, 1.0), angle=0.0, spread=.006)
    scratch = strokes(n, 94, 130, (20, 170), (.35, .8), (.3, 1.0), bend=.1)
    prints = np.zeros((n, n), np.float32)
    rng = np.random.default_rng(95)
    for _ in range(9):
        x, y = rng.uniform(0, n, 2)
        stamp(prints, x, y, rng.uniform(0, math.pi), rng.uniform(10, 24), rng.uniform(11, 18), 1)
    prints *= smooth(.3, .7, fbm(n, 256, 256, 96, 2))
    smudge = smooth(.45, .75, fbm(n, 6, 8, 97, 4))

    gray = brush * .10 + long_ * .065 + lines * .045 + scratch * .09 - prints * .03 \
        - smudge * .02
    albedo = tinted(mean_to(gray, .85), (.997, 1.0, 1.004))
    rough = .29 + brush * .09 + long_ * .05 + smudge * .05 + prints * .08 - scratch * .04
    rough = np.clip(rough, .25, .4)
    height = brush * .0035 + long_ * .003 - lines * .0012 - scratch * .003
    return albedo, 1.0, rough, 1.0, height, span


def plaster():
    n, span = 1024, 32.0
    stipple = fbm(n, 160, 160, 101, 3) - .5
    roller = fbm(n, 48, 32, 102, 3) - .5
    bands = fbm(n, 12, 3, 103, 3) - .5
    blobs = smooth(.52, .72, fbm(n, 192, 192, 104, 2))
    gray = stipple * .030 + roller * .020 + bands * .030 + blobs * .010
    albedo = tinted(mean_to(gray, .93), (1.002, 1.0, .997))
    rough = .8 + stipple * .1 + bands * .06
    height = blobs * .022 + stipple * .030 + roller * .030
    return albedo, 1.0, rough, 0.0, height, span


def ceramic(macro=False):
    n, span = 1024, 24.0
    cloudy = fbm(n, 5, 5, 111, 4) - .5
    spots = strokes(n, 112, 320, (0, 1.5), (.5, 1.4), (.3, 1.0))
    smear = smooth(.48, .75, fbm(n, 8, 8, 113, 5))
    gray = cloudy * .035 - spots * .14 - smear * .010
    albedo = tinted(mean_to(gray, .95), (1.0, 1.0, .998))
    if macro:
        rough = .13 + smear * .22 + spots * .20 + cloudy * .06
        rough = np.clip(rough, .10, .42)
        height = (fbm(n, 9, 9, 114, 2) - .5) * .09 + (fbm(n, 48, 48, 115, 2) - .5) * .018 \
            - spots * .014
    else:
        rough = .13 + smear * .10 + spots * .05 + cloudy * .02
        rough = np.clip(rough, .12, .25)
        height = (fbm(n, 9, 9, 114, 2) - .5) * .09 + (fbm(n, 48, 48, 115, 2) - .5) * .007 \
            - spots * .004
    return albedo, 1.0, rough, 0.0, height, span


def stone(macro=False):
    n, span = 1024, 24.0
    gray = (fbm(n, 24, 24, 121, 4) - .5) * .11 + (fbm(n, 320, 320, 122, 2) - .5) * .10
    pale = np.zeros((n, n), np.float32)
    # Motas grandes, medianas y finas, claras y oscuras.
    for k, (count, length, radius, value) in enumerate((
            (650, (2, 11), (2.5, 6.0), -.13), (900, (1, 9), (2.0, 5.0), .10),
            (4200, (0, 4), (1.0, 2.6), -.19), (4200, (0, 4), (1.0, 2.4), .11),
            (1100, (0, 2), (.7, 1.5), -.34))):
        layer = strokes(n, 123 + k, count, length, radius, (.45, 1.0))
        gray = gray * (1 - layer * .5) + layer * value
        if value > 0:
            pale = np.maximum(pale, layer)
    albedo = tinted(mean_to(gray, .82), (1.004, 1.0, .994))
    if macro:
        # Las motas claras quedan pulidas y el fondo, mate.
        rough = .43 + (fbm(n, 8, 8, 130, 4) - .5) * .26 - pale * .14 \
            + (fbm(n, 192, 192, 131, 2) - .5) * .14
        rough = np.clip(rough, .24, .65)
        height = (fbm(n, 256, 256, 132, 2) - .5) * .020 + pale * .004 \
            + (fbm(n, 16, 16, 133, 2) - .5) * .02
    else:
        rough = .37 + (fbm(n, 8, 8, 130, 4) - .5) * .14 - pale * .05 \
            + (fbm(n, 192, 192, 131, 2) - .5) * .06
        rough = np.clip(rough, .3, .45)
        height = (fbm(n, 256, 256, 132, 2) - .5) * .006 + (fbm(n, 16, 16, 133, 2) - .5) * .02
    return albedo, 1.0, rough, 0.0, height, span


def cloth():
    n, span, threads = 1024, 8.0, 40
    yy, xx = (np.mgrid[0:n, 0:n].astype(np.float32) + .5) / n * threads
    # Los hilos no son rectos.
    xx = xx + (fbm(n, 20, 20, 141, 3) - .5) * .45
    yy = yy + (fbm(n, 20, 20, 142, 3) - .5) * .45
    i, j = np.floor(xx).astype(int), np.floor(yy).astype(int)
    fx, fy = xx - i, yy - j
    over = np.where((i + j) % 2 == 0, 1.0, -1.0).astype(np.float32)
    round_x = np.sqrt(np.clip(1 - (2 * fx - 1) ** 2 * .92, 0, 1))
    round_y = np.sqrt(np.clip(1 - (2 * fy - 1) ** 2 * .92, 0, 1))
    # Hilo vertical (urdimbre) y horizontal (trama), que se cruzan por turnos.
    warp_h = round_x * (.62 + .38 * over * np.sin(fy * math.pi))
    weft_h = round_y * (.62 - .38 * over * np.sin(fx * math.pi))
    top = np.maximum(warp_h, weft_h)
    mix = smooth(-.08, .08, warp_h - weft_h)
    tone = np.random.default_rng(143).random((2, threads)).astype(np.float32) - .5
    thread = tone[0][i % threads] * mix + tone[1][j % threads] * (1 - mix)
    twist_x = np.sin((yy * 3 + xx * 2) * math.tau)
    twist_y = np.sin((xx * 3 - yy * 2) * math.tau)
    twist = twist_x * mix + twist_y * (1 - mix)
    fuzz = fbm(n, 384, 384, 144, 2) - .5
    gray = (top - .7) * .30 + thread * .055 + twist * .018 + fuzz * .085
    albedo = tinted(mean_to(gray, .85), (1.003, 1.0, .996))
    rough = .95 + fuzz * .06
    height = top * .055 + twist * .003 + fuzz * .012
    ao = .72 + .28 * smooth(.25, .85, top)
    return albedo, ao, rough, 0.0, height, span


def painted():
    n, span = 1024, 24.0
    cloudy = fbm(n, 5, 5, 151, 5) - .5
    peel = fbm(n, 128, 128, 152, 2) - .5
    scratch = strokes(n, 153, 150, (12, 130), (.35, .8), (.3, 1.0), bend=.15)
    smudge = smooth(.46, .74, fbm(n, 7, 7, 154, 5))
    dots = strokes(n, 155, 180, (0, 1), (.5, 1.2), (.3, 1.0))
    gray = cloudy * .020 + peel * .008 + scratch * .045 - smudge * .008 - dots * .08
    albedo = tinted(mean_to(gray, .93), (1.0, 1.0, 1.0))
    rough = .39 + smudge * .09 + cloudy * .06 + scratch * .1
    rough = np.clip(rough, .35, .5)
    height = peel * .007 - scratch * .004 + (cloudy * .02)
    return albedo, 1.0, rough, 0.0, height, span


def plastic():
    """Rampas: rayones a lo largo (U es el avance), roces y polvo asentado."""
    n, span = 1024, 16.0
    cloudy = fbm(n, 5, 5, 161, 5) - .5
    grain = fbm(n, 256, 256, 162, 2) - .5
    long_ = strokes(n, 163, 520, (40, 330), (.3, .7), (.15, 1.0), angle=0.0, spread=.09)
    deep = strokes(n, 164, 34, (30, 180), (.7, 1.6), (.4, 1.0), angle=0.0, spread=.25, bend=.08)
    cross = strokes(n, 165, 90, (10, 90), (.35, .7), (.2, .8), bend=.15)
    dust = smooth(.44, .8, fbm(n, 10, 7, 166, 5)) * (.6 + .4 * fbm(n, 200, 200, 167, 2))
    motes = strokes(n, 168, 420, (0, 3), (.5, 1.3), (.3, 1.0))
    # El plástico rayado se ve más claro.
    scratch = np.maximum(np.maximum(long_ * .6, cross * .5), deep)
    gray = cloudy * .03 + scratch * .13 + dust * .05 + motes * .06 - deep * .04
    albedo = tinted(mean_to(gray, .86), (1.0, 1.0, 1.0))
    albedo += (color("#CDBFA8") * .92 - albedo) * (dust * .14)[..., None]
    rough = .31 + scratch * .22 + dust * .24 + motes * .1 + cloudy * .06 + grain * .03
    rough = np.clip(rough, .26, .75)
    height = grain * .003 - long_ * .0025 - cross * .002 - deep * .010 + motes * .004 \
        + (fbm(n, 6, 6, 169, 2) - .5) * .03
    return albedo, 1.0, rough, 0.0, height, span


def wood_macro():
    """Madera con más relieve y contraste de brillo, solo para la Cocina."""
    return wood(True)


def ceramic_macro():
    return ceramic(True)


def stone_macro():
    return stone(True)


MATERIALS = (floor, wood, paper, steel, plaster, ceramic, stone, cloth, painted, plastic,
             wood_macro, ceramic_macro, stone_macro)
# Comparten el albedo con su versión base: solo guardan rugosidad y normal.
MACRO = "_macro"


def seam(channels):
    """Salto en el borde dividido por el salto típico entre vecinos, por eje."""
    ratios = []
    for axis in (0, 1):
        a = np.moveaxis(channels, axis, 0)
        inner = np.abs(np.diff(a, axis=0)).reshape(a.shape[0] - 1, -1).mean(1)
        ratios.append(np.abs(a[0] - a[-1]).mean() / max(np.percentile(inner, 99), 1e-6))
    return max(ratios)


def main():
    os.makedirs(OUT, exist_ok=True)
    names = [m.__name__ for m in MATERIALS]
    if ONLY and ONLY not in names:
        raise SystemExit("--only debe ser uno de: " + ", ".join(names))
    total = time.time()
    for material in MATERIALS:
        name = material.__name__
        if ONLY and name != ONLY:
            continue
        start = time.time()
        albedo, ao, rough, metal, height, span = material()
        orm = np.empty(height.shape + (3,), np.float32)
        orm[..., 0], orm[..., 1], orm[..., 2] = np.clip(ao, 0, 1), np.clip(rough, 0, 1), metal
        normal = normal_map(height, span)
        albedo = np.clip(albedo, 0, 1)
        for suffix, channels in (("albedo", albedo), ("orm", orm), ("normal", normal)):
            if suffix != "albedo" or not name.endswith(MACRO):
                save("%s_%s" % (name, suffix), channels)
        print("%-8s media albedo %.3f rugosidad %.3f costura %.2f/%.2f/%.2f  %.1f s" % (
            name, albedo.mean(), orm[..., 1].mean(), seam(albedo), seam(orm), seam(normal),
            time.time() - start), flush=True)
    print("total %.1f s" % (time.time() - total))


main()
