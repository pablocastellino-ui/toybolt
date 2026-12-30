"""Texturas PBR repetibles que comparten los escenarios temáticos, y las nubes del cielo.

Uso: blender --background --factory-startup --python art/tracks/build_textures.py -- \
         [--only nombre] [--out client/assets/tracks/textures]

Cada familia produce NOMBRE_albedo.png, NOMBRE_orm.png (R oclusión, G rugosidad, B metálico)
y NOMBRE_normal.png (+Y, convención de Godot). El albedo es neutro (gris claro): el color va
por vértice en cada modelo. Las familias madera, acero, cerámica, tela, pintado, plástico,
piedra, papel y pared usan las texturas de art/kitchen/build_textures.py.

Las utilidades se toman de ese script, sin ejecutar su main().
"""
import math
import os
import sys

import bpy
import numpy as np

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def option(name, default):
    return ARGV[ARGV.index(name) + 1] if name in ARGV else default


OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/tracks/textures")))
ONLY = option("--only", "")

with open(os.path.join(ROOT, "art/kitchen/build_textures.py"), encoding="utf-8") as source:
    KITCHEN = {"__file__": source.name, "__name__": "kitchen_textures"}
    exec(compile(source.read().rsplit("\nmain()", 1)[0], source.name, "exec"), KITCHEN)
smooth, noise, fbm, stamp, strokes, mean_to, normal_map, save = (KITCHEN[name] for name in (
    "smooth", "noise", "fbm", "stamp", "strokes", "mean_to", "normal_map", "save"))

N = 512


def pixels():
    """Coordenadas de 0 a 1 de cada píxel."""
    axis = (np.arange(N, dtype=np.float32) + .5) / N
    return axis[None, :].repeat(N, 0), axis[:, None].repeat(N, 1)


def cells(columns, rows, seed, stagger=0.0):
    """Rejilla de piezas: distancia al borde (0 a .5 de pieza) y un valor al azar por pieza."""
    u, v = pixels()
    row = np.floor(v * rows).astype(np.int64) % rows
    shifted = u * columns + stagger * (row % 2)
    column = np.floor(shifted).astype(np.int64) % columns
    edge_u = .5 - np.abs(shifted % 1.0 - .5)
    edge_v = .5 - np.abs((v * rows) % 1.0 - .5)
    value = np.random.default_rng(seed).random((rows, columns), np.float32)[row, column]
    return edge_u, edge_v, value


def voronoi(count, seed):
    """Celdas irregulares periódicas: distancia al borde y valor de cada celda."""
    u, v = pixels()
    rng = np.random.default_rng(seed)
    side = int(math.sqrt(count))
    first = np.full((N, N), 9.0, np.float32)
    second = first.copy()
    value = np.zeros((N, N), np.float32)
    for j in range(side):
        for i in range(side):
            x, y = (i + rng.uniform(.15, .85)) / side, (j + rng.uniform(.15, .85)) / side
            du = np.abs(u - x)
            dv = np.abs(v - y)
            distance = np.hypot(np.minimum(du, 1 - du), np.minimum(dv, 1 - dv)).astype(np.float32)
            nearer = distance < first
            second = np.where(nearer, first, np.minimum(second, distance))
            value = np.where(nearer, rng.random(), value).astype(np.float32)
            first = np.minimum(first, distance)
    return (second - first) * side, value


def draw_blade(rgb, height, base, angle, length, width, bend, tone, lift):
    """Brizna fina y curva que tapa lo que hay debajo, más oscura en la base."""
    steps = max(3, int(length / 2.0))
    x, y = base
    for i in range(steps):
        t = (i + .5) / steps
        a = angle + bend * (t - .5)
        dx, dy = math.cos(a), math.sin(a)
        seg = length / steps
        radius = max(.45, width * (1.0 - .8 * t))
        cx, cy = x + dx * seg / 2, y + dy * seg / 2
        reach = int(seg / 2 + radius) + 2
        ix = np.arange(int(cx) - reach, int(cx) + reach + 1)
        iy = np.arange(int(cy) - reach, int(cy) + reach + 1)
        px, py = ix - cx, (iy - cy)[:, None]
        along = np.clip(px * dx + py * dy, -seg / 2, seg / 2)
        cover = np.clip(radius + .5 - np.hypot(px - along * dx, py - along * dy), 0, 1)
        at = np.ix_(iy % N, ix % N)
        shade = tone * (.8 + .22 * t)
        rgb[at] = rgb[at] * (1 - cover[..., None]) + shade * cover[..., None]
        height[at] = height[at] * (1 - cover) + (lift * (.3 + t)) * cover
        x, y = x + dx * seg, y + dy * seg


def grass():
    """Césped corto visto desde arriba: briznas densas, peinadas hacia un lado.

    Al doble de resolución: con la cámara a ras, briznas más grandes parecen paja.
    """
    global N
    before, N = N, 1024
    rng = np.random.default_rng(11)
    rgb = np.zeros((N, N, 3), np.float32)
    rgb[:] = (.44, .50, .38)
    height = np.zeros((N, N), np.float32)
    warm, cool = np.array((1.07, 1.02, .76)), np.array((.9, 1.0, .82))
    total = 62000
    for i in range(total):
        layer = i / total
        mix = rng.random()
        tone = (warm * mix + cool * (1 - mix)) * rng.uniform(.8, 1.0) * (.84 + .16 * layer)
        draw_blade(rgb, height, rng.uniform(0, N, 2), 1.9 + rng.normal(0, .55),
                   rng.uniform(9, 19), rng.uniform(.8, 1.5), rng.uniform(-1.1, 1.1), tone, layer)
    clumps = fbm(N, 5, 5, 13, 4) - .5
    rgb *= (1.0 + clumps[..., None] * .22)
    gray = rgb @ np.array((.2126, .7152, .0722), np.float32)
    rgb = np.clip(rgb * (.6 / gray.mean()), 0, 1)
    N = before
    return rgb, .95, height * .045, 40.0, np.clip(.8 + height * .2, 0, 1)


def soil():
    lumps = fbm(N, 14, 14, 21, 5)
    stones = strokes(N, 22, 700, (0, 4), (1.0, 3.2), (.3, 1.0))
    grain = fbm(N, 200, 200, 23, 2) - .5
    gray = .62 + (lumps - .5) * .5 + stones * .2 + grain * .14
    return mean_to(gray, .84), .96, lumps * .9 + stones * .3 + grain * .08, 20.0, .7 + lumps * .5


def tiles():
    edge_u, edge_v, value = cells(2, 2, 31)
    joint = smooth(.012, .022, np.minimum(edge_u, edge_v))
    speck = fbm(N, 180, 180, 32, 2) - .5
    blotch = fbm(N, 5, 5, 33, 5) - .5
    gray = (.88 + (value - .5) * .1 + blotch * .12 + speck * .1) * joint + .62 * (1 - joint)
    height = joint * .22 + speck * .02 + blotch * .03
    return mean_to(gray, .87), .72 + (1 - joint) * .2, height, 24.0, .72 + joint * .28


def concrete():
    speck = fbm(N, 150, 150, 41, 3) - .5
    blotch = fbm(N, 6, 6, 42, 5) - .5
    pits = strokes(N, 43, 900, (0, 1), (.6, 1.6), (.3, 1.0))
    gray = .9 + blotch * .16 + speck * .12 - pits * .2
    return mean_to(gray, .87), .86, speck * .03 - pits * .05 + blotch * .06, 24.0, 1.0


def brick():
    edge_u, edge_v, value = cells(4, 8, 51, .5)
    joint = smooth(.03, .055, edge_u) * smooth(.06, .1, edge_v)
    grain = fbm(N, 90, 90, 52, 3) - .5
    blotch = fbm(N, 12, 12, 53, 4) - .5
    gray = (.8 + (value - .5) * .26 + blotch * .14 + grain * .14) * joint + 1.0 * (1 - joint)
    height = joint * .3 + grain * .05 * joint + blotch * .04
    return mean_to(gray, .83), .9, height, 16.0, .65 + joint * .35


def cobble():
    edge, value = voronoi(64, 61)
    joint = smooth(.03, .16, edge)
    grain = fbm(N, 100, 100, 62, 3) - .5
    gray = (.82 + (value - .5) * .3 + grain * .16) * joint + .45 * (1 - joint)
    height = smooth(0.0, .45, edge) * .9 + grain * .08
    return mean_to(gray, .8), .78, height, 24.0, .6 + joint * .4


def asphalt():
    stones = strokes(N, 71, 4200, (0, 2), (.8, 2.2), (.2, 1.0))
    grain = fbm(N, 220, 220, 72, 2) - .5
    blotch = fbm(N, 6, 6, 73, 5) - .5
    gray = .72 + stones * .34 + grain * .2 + blotch * .12
    return mean_to(gray, .84), .9, stones * .1 + grain * .05, 24.0, 1.0


def bark():
    ridges = fbm(N, 28, 5, 81, 4)
    cracks = smooth(.02, .14, np.abs(ridges - .5))
    grain = fbm(N, 180, 60, 82, 2) - .5
    gray = .55 + cracks * .35 + (ridges - .5) * .3 + grain * .15
    return mean_to(gray, .82), .95, cracks * .5 + grain * .06, 16.0, .6 + cracks * .4


def planks():
    edge_u, edge_v, value = cells(2, 6, 91, .5)
    joint = smooth(.015, .03, edge_v) * smooth(.003, .008, edge_u)
    grain = fbm(N, 5, 160, 92, 4) - .5
    rings = fbm(N, 3, 22, 93, 3) - .5
    gray = (.86 + (value - .5) * .2 + grain * .22 + rings * .2) * joint + .4 * (1 - joint)
    height = joint * .2 + grain * .03
    return mean_to(gray, .85), .62 + grain * .1, height, 24.0, .65 + joint * .35


def vinyl():
    edge_u, edge_v, value = cells(4, 4, 101)
    seam = smooth(.004, .01, np.minimum(edge_u, edge_v))
    chips = strokes(N, 102, 2600, (0, 3), (.8, 2.0), (.3, 1.0))
    light = strokes(N, 103, 1400, (0, 2), (.8, 1.8), (.3, 1.0))
    blotch = fbm(N, 6, 6, 104, 4) - .5
    gray = (.86 - chips * .12 + light * .1 + blotch * .06 + (value - .5) * .05) * (.85 + seam * .15)
    return mean_to(gray, .88), .34, blotch * .008 + seam * .02, 24.0, 1.0


def carpet():
    loops = strokes(N, 111, 9000, (2, 5), (.8, 1.4), (.2, 1.0))
    blotch = fbm(N, 8, 8, 112, 4) - .5
    gray = .7 + loops * .34 + blotch * .1
    return mean_to(gray, .84), .98, loops * .18 + blotch * .05, 12.0, .72 + loops * .28


def sand():
    grain = noise(N, 256, 256, 121) - .5
    ripples = fbm(N, 5, 9, 122, 3) - .5
    pebbles = strokes(N, 123, 350, (0, 1), (.8, 2.0), (.4, 1.0))
    gray = .88 + grain * .2 + ripples * .12 - pebbles * .14
    return mean_to(gray, .88), .95, ripples * .5 + grain * .03 + pebbles * .05, 24.0, 1.0


def hay():
    straw = strokes(N, 131, 2400, (20, 70), (.7, 1.6), (.3, 1.0))
    across = strokes(N, 132, 900, (14, 44), (.6, 1.3), (.3, 1.0), angle=0.0, spread=.3)
    gray = .48 + straw * .4 + across * .24
    return mean_to(gray, .82), .9, straw * .3 + across * .2, 16.0, .55 + np.maximum(straw, across) * .45


# Relieve (multiplica la altura) y contraste de brillo de cada familia: a ras del piso y a escala
# de miniatura, sin ellos las superficies se ven planas. Lo saliente brilla más y lo hundido queda
# mate; la rugosidad media no cambia.
DETAIL = {
    "grass": (1.0, .08), "soil": (1.2, .10), "tiles": (1.5, .26), "concrete": (2.0, .18),
    "brick": (1.4, .14), "cobble": (1.2, .30), "asphalt": (1.6, .20), "bark": (1.3, .10),
    "planks": (2.0, .24), "vinyl": (2.0, .18), "carpet": (1.2, .06), "sand": (1.2, .08),
    "hay": (1.2, .12),
}


def polish(rough, height, contrast):
    """Rugosidad que baja en lo saliente y varía en manchas suaves de desgaste."""
    low, high = np.percentile(height, (5, 95))
    raised = np.clip((height - low) / max(high - low, 1e-6), 0, 1)
    size = height.shape[0]
    worn = fbm(size, 5, 5, 151, 4) - .5
    return rough - (raised - raised.mean()) * contrast + (worn - worn.mean()) * contrast * 1.2


FAMILIES = (grass, soil, tiles, concrete, brick, cobble, asphalt, bark, planks, vinyl, carpet,
            sand, hay)


def clouds():
    """Cielo equirrectangular: nubes suaves, más densas hacia el horizonte."""
    size = 1024
    field = fbm(size, 7, 9, 141, 6, .55)
    wisps = fbm(size, 14, 36, 142, 4)
    cover = smooth(.5, .78, field * .8 + wisps * .2)
    # Fila 0 es el cenit y la mitad de la imagen, el horizonte.
    latitude = (np.arange(size, dtype=np.float32) + .5) / size
    band = smooth(.04, .24, latitude) * (1.0 - smooth(.44, .5, latitude))
    alpha = (cover * band[:, None])[:size]
    half = alpha[::2]
    image = bpy.data.images.new("clouds", size, size // 2, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    rgba = np.zeros((size // 2, size, 4), np.float32)
    rgba[..., :3] = 1.0
    rgba[..., 3] = half[::-1]
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw = os.path.join(OUT, "clouds.png")
    image.file_format = "PNG"
    image.save()


def sprig(seed, size):
    """Ramito de hojas anchas sobre fondo transparente: luminancia y cobertura."""
    rng = np.random.default_rng(seed)
    gray = np.zeros((size, size), np.float32)
    alpha = np.zeros((size, size), np.float32)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)

    def paint(cover, value):
        gray[...] = gray * (1 - cover) + value * cover
        alpha[...] = np.maximum(alpha, cover)

    # Tallitos desde el centro.
    for i in range(7):
        angle = i * math.tau / 7 + rng.uniform(-.3, .3)
        dx, dy = math.cos(angle), math.sin(angle)
        along = np.clip((xx - size / 2) * dx + (yy - size / 2) * dy, 0, size * .33)
        far = np.hypot(xx - size / 2 - along * dx, yy - size / 2 - along * dy)
        paint(np.clip(size * .006 + .5 - far, 0, 1), .42)
    # Hojas desde atrás hacia adelante: las de atrás, más oscuras.
    total = 30
    for i in range(total):
        layer = i / (total - 1)
        length = size * rng.uniform(.17, .25)
        spread = rng.uniform(0, math.tau)
        away = math.sqrt(rng.random()) * size * .24
        bx = size / 2 + math.cos(spread) * away - math.cos(spread) * size * .03
        by = size / 2 + math.sin(spread) * away - math.sin(spread) * size * .03
        angle = spread + rng.uniform(-.8, .8)
        dx, dy = math.cos(angle), math.sin(angle)
        u = ((xx - bx) * dx + (yy - by) * dy) / length
        v = (-(xx - bx) * dy + (yy - by) * dx) / length
        half = .3 * np.maximum(np.sin(np.pi * np.clip(u, 0, 1)), 0) ** .8 * (1.0 - .25 * np.clip(u, 0, 1))
        cover = np.clip((half - np.abs(v)) * length + .5, 0, 1) * (u > 0) * (u < 1)
        tone = (.5 + .42 * layer) * rng.uniform(.85, 1.15)
        side = np.where(v > 0, 1.08, .9)
        midrib = np.clip(1.6 - np.abs(v) * length, 0, 1) * (u < .9)
        veins = np.clip(1.0 - np.abs(((u - np.abs(v) * .9) * 7.0) % 1.0 - .5) * 7.0, 0, 1)
        value = tone * side * (1.0 + .3 * midrib + .12 * veins * (np.abs(v) < half * .8))
        # Sombra suave alrededor para separar una hoja de la de abajo.
        halo = np.clip((half + .06 - np.abs(v)) * length, 0, 1) * (u > 0) * (u < 1.05)
        gray[...] = gray * (1 - .3 * halo * (1 - cover))
        paint(cover, value)
    return gray, alpha


def leaves():
    """Atlas de 2 x 2 ramitos para las copas (RGBA)."""
    size = N
    gray = np.zeros((size * 2, size * 2), np.float32)
    alpha = np.zeros_like(gray)
    for k in range(4):
        r, c = divmod(k, 2)
        gray[r * size:(r + 1) * size, c * size:(c + 1) * size], \
            alpha[r * size:(r + 1) * size, c * size:(c + 1) * size] = sprig(200 + k, size)
    mean = float(gray[alpha > .5].mean())
    gray = np.clip(gray * (.7 / mean), 0, 1)
    # El fondo lleva el tono medio para que los mipmaps no oscurezcan los bordes.
    gray = np.where(alpha > .02, gray, .6)
    image = bpy.data.images.new("leaves", size * 2, size * 2, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    rgba = np.zeros((size * 2, size * 2, 4), np.float32)
    rgba[..., :3] = gray[..., None]
    rgba[..., 3] = alpha
    image.pixels.foreach_set(rgba[::-1].ravel())
    image.filepath_raw = os.path.join(OUT, "leaves_albedo.png")
    image.file_format = "PNG"
    image.save()
    print("leaves media %.3f" % gray[alpha > .5].mean(), flush=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    KITCHEN["OUT"] = OUT
    for family in FAMILIES:
        name = family.__name__
        if ONLY and name != ONLY:
            continue
        albedo, rough, height, span, ao = family()
        relief, contrast = DETAIL[name]
        height = height.astype(np.float32)
        rough = polish(rough, height, contrast)
        height = height * relief
        albedo = np.clip(albedo, 0, 1).astype(np.float32)
        size = albedo.shape[0]
        orm = np.zeros((size, size, 3), np.float32)
        orm[..., 0] = np.clip(ao, 0, 1)
        orm[..., 1] = np.clip(rough, 0, 1)
        save(name + "_albedo",
             albedo if albedo.ndim == 3 else np.repeat(albedo[..., None], 3, 2))
        save(name + "_orm", orm)
        save(name + "_normal", normal_map(height, span))
        print("%-9s media %.3f" % (name, albedo.mean()), flush=True)
    if not ONLY or ONLY == "leaves":
        leaves()
    if not ONLY or ONLY == "clouds":
        clouds()


main()
