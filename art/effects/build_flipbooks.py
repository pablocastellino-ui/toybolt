"""Texturas animadas de explosión y humo para los efectos (RF-84), simuladas con Mantaflow.

Uso: blender --background --factory-startup --python art/effects/build_flipbooks.py -- \
         [--out client/assets/effects] [--cache carpeta] [--res 128] [--only explosion|smoke]

La simulación deja rejillas de densidad y llama que se integran con numpy, mirando desde el
frente. Los canales guardan datos, no colores: los colores los pone el sombreador del juego.
  explosion.png (8x8): R calor, G humo iluminado desde arriba, B desde los costados, A opacidad.
  smoke.png (6x6):     R luz desde la derecha, G desde arriba, B desde la izquierda, A opacidad.
La caché de la simulación ocupa mucho y no va al repositorio.
"""
import os
import struct
import sys
import tempfile
import zlib

import bpy
import numpy as np

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def option(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/effects")))
CACHE = os.path.abspath(option("--cache", os.path.join(tempfile.gettempdir(), "toybolt_fx")))
RES = int(option("--res", "128"))
TILE = 256


def simulate(name, frames, domain_values, flow_values, inflow_frames, radius, height):
    """Hornea una nube de gas y devuelve, por fotograma, densidad y llama como (z, y, x)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, frames
    bpy.ops.mesh.primitive_cube_add(size=4)
    domain = bpy.context.object
    modifier = domain.modifiers.new("fluid", "FLUID")
    modifier.fluid_type = "DOMAIN"
    settings = modifier.domain_settings
    settings.domain_type = "GAS"
    settings.resolution_max = RES
    settings.cache_directory = os.path.join(CACHE, name)
    settings.cache_type = "ALL"
    settings.cache_frame_start, settings.cache_frame_end = 1, frames
    for key, value in domain_values.items():
        setattr(settings, key, value)

    # Fuente irregular: rompe la simetría de la nube.
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=radius, location=(0, 0, height))
    source = bpy.context.object
    random = np.random.default_rng(11)
    for vertex in source.data.vertices:
        vertex.co *= 1.0 + random.uniform(-0.45, 0.45)
    fluid = source.modifiers.new("fluid", "FLUID")
    fluid.fluid_type = "FLOW"
    flow = fluid.flow_settings
    flow.flow_behavior = "INFLOW"
    for key, value in flow_values.items():
        setattr(flow, key, value)
    texture = bpy.data.textures.new("turbulence", "CLOUDS")
    texture.noise_scale = 0.35
    flow.use_texture = True
    flow.noise_texture = texture
    flow.texture_map_type = "AUTO"
    flow.use_inflow = True
    flow.keyframe_insert("use_inflow", frame=1)
    flow.use_inflow = False
    flow.keyframe_insert("use_inflow", frame=inflow_frames + 1)

    bpy.context.view_layer.objects.active = domain
    with bpy.context.temp_override(active_object=domain, object=domain):
        bpy.ops.fluid.bake_all()
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
        baked = domain.evaluated_get(bpy.context.evaluated_depsgraph_get())
        data = baked.modifiers["fluid"].domain_settings
        shape = tuple(data.domain_resolution)[::-1]
        grids = []
        for grid in ("density_grid", "flame_grid"):
            values = np.zeros(shape[0] * shape[1] * shape[2], np.float32)
            raw = getattr(data, grid)
            if len(raw) == values.size:
                raw.foreach_get(values) if hasattr(raw, "foreach_get") else values.__setitem__(
                    slice(None), raw)
            grids.append(values.reshape(shape))
        yield grids


def shadow(density, axis, from_end, strength):
    """Luz que llega a cada celda desde un lado."""
    if from_end:
        total = np.flip(np.cumsum(np.flip(density, axis), axis=axis), axis)
    else:
        total = np.cumsum(density, axis=axis)
    # Una parte de la luz se dispersa: las sombras no llegan a negro.
    depth = (total - density * 0.5) * strength
    return 0.8 * np.exp(-depth) + 0.2 * np.exp(-depth * 0.2)


def march(density, volumes, extinction):
    """Integra de adelante (y mínimo) hacia atrás; devuelve opacidad y medias (fila, columna)."""
    alpha = 1.0 - np.exp(-density * extinction)
    through = np.cumprod(1.0 - alpha, axis=1)
    before = np.concatenate([np.ones_like(through[:, :1]), through[:, :-1]], axis=1)
    weight = before * alpha
    cover = 1.0 - through[:, -1]
    means = [(weight * volume).sum(axis=1) / np.maximum(weight.sum(axis=1), 1e-5)
             for volume in volumes]
    return cover, means, before


def resize(image, size):
    """Reescalado bicúbico (Catmull-Rom) de una imagen cuadrada."""
    for axis in (0, 1):
        n = image.shape[axis]
        x = (np.arange(size) + 0.5) * n / size - 0.5
        base = np.floor(x).astype(int)
        t = x - base
        weights = [((-0.5 * t + 1.0) * t - 0.5) * t, (1.5 * t - 2.5) * t * t + 1.0,
                   ((-1.5 * t + 2.0) * t + 0.5) * t, (0.5 * t - 0.5) * t * t]
        result = 0.0
        for offset, weight in enumerate(weights):
            part = np.take(image, np.clip(base + offset - 1, 0, n - 1), axis=axis)
            shape = [1, 1]
            shape[axis] = size
            result = result + part * weight.reshape(shape)
        image = result
    return np.clip(image, 0.0, 1.0)


def noise(size, cell, seed):
    random = np.random.default_rng(seed)
    coarse = random.uniform(-1.0, 1.0, (size // cell, size // cell))
    return resize(coarse * 0.5 + 0.5, size) * 2.0 - 1.0


def detail(channels, amount, seed):
    """Suma volutas finas deformando la imagen con ruido; la rejilla sola queda blanda."""
    dx = noise(TILE, 16, seed) * 3.0 + noise(TILE, 6, seed + 1) * 1.6
    dy = noise(TILE, 16, seed + 2) * 3.0 + noise(TILE, 6, seed + 3) * 1.6
    y, x = np.mgrid[0:TILE, 0:TILE]
    xs = np.clip((x + dx * amount).round().astype(int), 0, TILE - 1)
    ys = np.clip((y + dy * amount).round().astype(int), 0, TILE - 1)
    return [channel[ys, xs] for channel in channels]


def window():
    """Apaga los bordes del cuadro para que la nube nunca se corte."""
    axis = (np.arange(TILE) + 0.5) / TILE * 2.0 - 1.0
    radius = np.hypot(*np.meshgrid(axis, axis))
    fade = np.clip((0.98 - radius) / 0.22, 0.0, 1.0)
    return fade * fade * (3.0 - 2.0 * fade)


def framing(frames):
    """Un cuadrado por fotograma que sigue a la nube. Se ajusta en parte a su tamaño: aprovecha
    la resolución del cuadro y deja algo del crecimiento real (el resto lo pone el juego)."""
    boxes = []
    for density, flame in frames:
        seen = 1.0 - np.exp(-(density + flame).sum(axis=1) * 0.3 * 128.0 / RES)
        rows, columns = np.nonzero(seen > 0.15)
        boxes.append(((rows.min() + rows.max()) / 2.0, (columns.min() + columns.max()) / 2.0,
                      max(rows.max() - rows.min(), columns.max() - columns.min())))
    boxes = np.array(boxes)
    largest = boxes[:, 2].max()
    boxes[:, 2] = np.maximum.accumulate(boxes[:, 2] * 0.75 + largest * 0.25)
    # Sin saltos entre cuadros.
    smooth = np.array([boxes[max(i - 3, 0):i + 4].mean(axis=0) for i in range(len(boxes))])
    return [(int(round(row - side * 0.59)), int(round(column - side * 0.59)),
             int(round(side * 1.18))) for row, column, side in smooth]


def crop(image, frame):
    row, column, side = frame
    pad = side + image.shape[0]
    padded = np.pad(image, pad)
    cut = padded[row + pad:row + pad + side, column + pad:column + pad + side]
    # La rejilla crece hacia arriba; la imagen, hacia abajo.
    return resize(cut[::-1], TILE)


def save_png(path, pixels):
    height, width, _ = pixels.shape
    raw = b"".join(b"\0" + pixels[row].tobytes() for row in range(height))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    with open(path, "wb") as file:
        file.write(b"\x89PNG\r\n\x1a\n")
        file.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)))
        file.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        file.write(chunk(b"IEND", b""))


def sheet(name, columns, tiles):
    atlas = np.zeros((columns * TILE, columns * TILE, 4), np.uint8)
    for index, channels in enumerate(tiles):
        row, column = divmod(index, columns)
        atlas[row * TILE:(row + 1) * TILE, column * TILE:(column + 1) * TILE] = (
            np.dstack(channels) * 255.0 + 0.5).astype(np.uint8)
    os.makedirs(OUT, exist_ok=True)
    save_png(os.path.join(OUT, name), atlas)
    print("listo", name)


def explosion():
    frames = list(simulate("explosion", 64, {
        "alpha": 0.4, "beta": 1.2, "vorticity": 0.25, "burning_rate": 0.55,
        "flame_vorticity": 1.2, "flame_smoke": 2.2, "flame_max_temp": 3.0,
        "time_scale": 0.75, "use_dissolve_smoke": True, "dissolve_speed": 70,
        "use_dissolve_smoke_log": True,
    }, {
        "flow_type": "BOTH", "fuel_amount": 1.6, "density": 1.0, "temperature": 2.5,
        "use_initial_velocity": True, "velocity_normal": 1.8, "velocity_random": 1.2,
        "surface_distance": 1.0, "volume_density": 1.0,
    }, 5, 0.45, -0.5))
    area = framing(frames)
    edge = window()
    tiles = []
    for index, (density, flame) in enumerate(frames):
        cell = 128.0 / RES
        top = shadow(density, 0, True, 0.35 * cell)
        sides = 0.5 * (shadow(density, 2, True, 0.25 * cell)
                       + shadow(density, 1, False, 0.25 * cell))
        cover, (lit_top, lit_side), before = march(density, [top, sides], 0.3 * cell)
        # El fuego brilla a través del humo delgado; el humo de adelante lo oculta.
        heat = (before ** 0.7 * flame ** 2.5).sum(axis=1) * 0.17 * cell
        heat = 1.0 - np.exp(-heat)
        heat *= 1.0 + 0.45 * resize(noise(128, 4, 3 + index // 6) * 0.5 + 0.5, heat.shape[1])[:heat.shape[0]] - 0.22
        channels = [crop(c, area[index]) for c in (heat, lit_top, lit_side, cover)]
        channels = detail(channels, 1.0 + index * 0.02, 21)
        channels[0] *= edge
        channels[3] *= edge
        tiles.append(channels)
    sheet("explosion.png", 8, tiles)


def smoke():
    frames = list(simulate("smoke", 80, {
        "alpha": 0.15, "beta": 0.6, "vorticity": 0.2, "time_scale": 0.8,
        "use_dissolve_smoke": True, "dissolve_speed": 90, "use_dissolve_smoke_log": True,
    }, {
        "flow_type": "SMOKE", "density": 1.0, "temperature": 0.6,
        "use_initial_velocity": True, "velocity_normal": 1.0, "velocity_random": 1.0,
        "surface_distance": 1.0, "volume_density": 1.0,
    }, 6, 0.5, -0.45))
    # Desde que la bocanada ya tiene cuerpo hasta que se deshace.
    chosen = [frames[int(round(i))] for i in np.linspace(5, 79, 36)]
    area = framing(chosen)
    edge = window()
    tiles = []
    for index, (density, _) in enumerate(chosen):
        cell = 128.0 / RES
        lights = [shadow(density, 2, True, 0.3 * cell), shadow(density, 0, True, 0.3 * cell),
                  shadow(density, 2, False, 0.3 * cell)]
        cover, means, _ = march(density, lights, 0.22 * cell)
        channels = [crop(c, area[index]) for c in means + [cover]]
        channels = detail(channels, 1.5 + index * 0.05, 51)
        channels[3] *= edge
        tiles.append(channels)
    sheet("smoke.png", 6, tiles)


only = option("--only", "")
if only != "smoke":
    explosion()
if only != "explosion":
    smoke()
