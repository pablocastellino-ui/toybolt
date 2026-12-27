"""Piezas comunes de los aviones de metal a escala: fuselaje por secciones, perfiles alares,
cuerpos de revolución, hélices, capas de pintura y vista previa. Las usan build_fighter.py,
build_biplane.py y build_seaplane.py; cada uno define su forma, sus uniones y su decoración.

Ejes de Blender: X derecha, Y frente, Z arriba. El origen es el centro de gravedad.
Opciones tras "--": las de toy_kit.py.
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import toy_kit
from toy_kit import (AMBER, BODY, CHROME, GLASS, INTERIOR, STEEL, TRIM, WELL, Layers, apply, color,
                     fingerprint, join, loft, new_object, noise, smooth, subtract, tube)

WING, TAIL, STRUT, TIP, SPINNER, BLADE, POD, RUBBER, FRAME = range(16, 25)


# --- Fuselaje ------------------------------------------------------------------------

def table_profile(table, y, reach=.045):
    """Columnas de la tabla (la primera es y) en y, con los quiebres suavizados."""
    ys = np.linspace(y - reach, y + reach, 15)
    return [float(np.mean(np.interp(ys, table[:, 0], table[:, k])))
            for k in range(1, table.shape[1])]


def superellipse(table, taper=.22, count=18):
    """Sección de un fuselaje con filas (y, medio ancho, z inferior, z superior, exponente).
    Devuelve section(y, inset): media sección (x, z) de abajo hacia arriba."""
    def section(y, inset=0.0):
        w, low, high, e = table_profile(table, y)
        w, low, high = max(w - inset, .006), low + inset, high - inset
        middle, half = (low + high) / 2, max((high - low) / 2, .006)
        points = []
        for i in range(count + 1):
            a = -math.pi / 2 + math.pi * i / count
            c, s = max(0.0, math.cos(a)), math.sin(a)
            z = middle + half * math.copysign(abs(s) ** (2 / e), s)
            x = w * c ** (2 / e) * (1 - taper * float(smooth(.35, 1.0, s)))
            points.append((0.0 if i in (0, count) else x, z))
        return points
    return section


def fuselage(section, back, front, spacing=.085, extra=(), part=BODY, name="Shell",
             round_back=.03, round_front=.03):
    """Casco macizo entre back y front, con los remates redondeados."""
    ys = [float(y) for y in np.arange(back + .08, front - .05, spacing)
          if all(abs(y - e) > spacing * .4 for e in extra)]
    ys = sorted(ys + list(extra))
    ends = []
    for y, sign, radius in ((back, -1, round_back), (front, 1, round_front)):
        ends.append([(y + sign * radius * math.sin(a), section(y, radius * (1 - math.cos(a))))
                     for a in (0, .6, 1.1, 1.5)])
    return loft(name, ends[0][::-1] + [(y, section(y)) for y in ys] + ends[1], part)


class Shell:
    """Casco al que se le hacen recortes sin que se noten en las normales."""

    def __init__(self, ob):
        self.ob = ob
        self.part = ob.data.attributes["part"].data[0].value
        self.skin = ob.copy()
        self.skin.data = ob.data.copy()
        bpy.context.collection.objects.link(self.skin)

    def cut(self, cutter):
        subtract(self.ob, cutter)

    def socket(self, z):
        """Encastre del soporte de exhibición, bajo el origen."""
        hole = tube("Cut", (0, 0, 0), .045, .10, WELL, segments=16, width=.0001)
        hole.data.transform(Matrix.Translation((0, 0, z)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
        self.cut(hole)

    def finish(self):
        ob = self.ob
        limit = max(abs(v.co.y) for v in self.skin.data.vertices) + .01
        if max(abs(v.co.y) for v in ob.data.vertices) > limit:
            raise RuntimeError("Un recorte del fuselaje falló: quedaron restos de la herramienta")
        group = ob.vertex_groups.new(name="skin")
        parts = ob.data.attributes["part"].data
        group.add(list({v for f in ob.data.polygons if parts[f.index].value == self.part
                        for v in f.vertices}), 1.0, "REPLACE")
        ob.data.set_sharp_from_angle(angle=math.radians(35))
        for f in ob.data.polygons:
            if parts[f.index].value != self.part:
                for loop in f.loop_indices:
                    ob.data.edges[ob.data.loops[loop].edge_index].use_edge_sharp = True
        transfer = ob.modifiers.new("Normals", "DATA_TRANSFER")
        transfer.object = self.skin
        transfer.use_loop_data = True
        transfer.data_types_loops = {"CUSTOM_NORMAL"}
        transfer.loop_mapping = "POLYINTERP_NEAREST"
        transfer.vertex_group = "skin"
        transfer.max_distance = .004
        transfer.use_max_distance = True
        apply(ob)
        bpy.data.objects.remove(self.skin)
        return ob


def keep_faces(ob, keep):
    """Deja solo las caras que cumplen keep(centro, normal): sirve para recortar los vidrios."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces
                               if len(f.verts) > 4 or not keep(f.calc_center_median(), f.normal)],
                     context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    return ob


# --- Superficies sustentadoras -------------------------------------------------------

def foil(chord, thickness, edge):
    """Perfil alar cerrado (atrás, arriba). El borde de fuga es grueso: un filo no se funde."""
    xs = [0, .015, .06, .15, .30, .50, .75, 1.0]

    def half(x):
        t = 5 * thickness * (.2969 * math.sqrt(x) - .126 * x - .3516 * x * x + .2843 * x ** 3
                             - .1036 * x ** 4)
        return max(t * chord, edge / 2 * smooth(.3, 1, x)) if x else 0
    upper = [(x * chord, float(half(x)) * 1.15) for x in xs]
    lower = [(x * chord, -float(half(x)) * .85) for x in xs[1:]]
    return upper + lower[::-1]


def lifting(name, sections, part):
    """Une perfiles: cada sección es (origen del borde de ataque, eje de espesor, perfil)."""
    bm = bmesh.new()
    rings = []
    for origin, up, points in sections:
        origin, up = Vector(origin), Vector(up).normalized()
        rings.append([bm.verts.new(origin + Vector((0, -back, 0)) + up * h) for back, h in points])
    count = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(count):
            bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    ob = new_object(name, bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(42))
    return ob


def wing(half, part, thickness, edge=.026, tip_from=None, through=True):
    """Ala simétrica. half: estaciones (x, borde de ataque, borde de fuga, z) de x creciente.
    Desde tip_from las puntas son piezas aparte, roja y verde. Sin through, dos medias alas."""
    def build(name, stations, side, piece):
        sections = []
        for x, lead, trail, z in stations:
            chord = lead - trail
            sections.append(((side * x, lead, z), (0, 0, 1),
                             foil(chord, thickness, min(edge, chord * .3))))
        return lifting(name, sections, piece)

    main = [s for s in half if tip_from is None or s[0] <= tip_from + 1e-6]
    if through:
        mirrored = [(-x, a, b, z) for x, a, b, z in main[::-1] if x > 1e-6]
        objects = [build("Wing", mirrored + main, 1, part)]
    else:
        objects = [build("Wing", main, side, part) for side in (-1, 1)]
    if tip_from is not None:
        tip = [s for s in half if s[0] >= tip_from - 1e-6]
        objects += [build("Tip", tip, side, TIP) for side in (-1, 1)]
    return objects


def edges_at(half, ax):
    """Borde de ataque y de fuga a una distancia ax del centro, para las texturas."""
    xs = [s[0] for s in half]
    return np.interp(ax, xs, [s[1] for s in half]), np.interp(ax, xs, [s[2] for s in half])


# --- Cuerpos de revolución y barridos ------------------------------------------------

def revolve(name, profile, part, center=(0, 0, 0), segments=24, sx=1.0, sz=1.0, sharp=40):
    """Perfil (radio, y) girado sobre un eje paralelo a Y."""
    bm = bmesh.new()
    cx, cy, cz = center

    def ring(r, y):
        if r <= 1e-6:
            return [bm.verts.new((cx, cy + y, cz))] * segments
        return [bm.verts.new((cx + sx * r * math.cos(math.tau * i / segments), cy + y,
                              cz + sz * r * math.sin(math.tau * i / segments)))
                for i in range(segments)]
    rings = [ring(r, y) for r, y in profile]
    for a, b in zip(rings, rings[1:]):
        for i in range(segments):
            quad = list(dict.fromkeys((a[i], a[(i + 1) % segments], b[(i + 1) % segments], b[i])))
            if len(quad) > 2:
                bm.faces.new(quad)
    ob = new_object(name, bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(sharp))
    return ob


def sweep(name, path, radius, part, segments=10, closed=False):
    """Caño macizo a lo largo de una polilínea; radius es un número o uno por punto."""
    points = [Vector(p) for p in path]
    count = len(points)
    radii = radius if isinstance(radius, (list, tuple)) else [radius] * count
    bm = bmesh.new()
    rings = []
    side = None
    for i, point in enumerate(points):
        before = points[(i - 1) % count] if closed or i else point
        after = points[(i + 1) % count] if closed or i < count - 1 else point
        along = (after - before).normalized()
        if side is None:
            side = along.orthogonal().normalized()
        side = (side - along * side.dot(along)).normalized()
        up = along.cross(side)
        rings.append([bm.verts.new(point + (side * math.cos(a) + up * math.sin(a)) * radii[i])
                      for a in (math.tau * k / segments for k in range(segments))])
    pairs = list(zip(rings, rings[1:]))
    if closed:
        # Empalma el final con el principio sin retorcer la última tira.
        first, last = rings[0], rings[-1]
        turn = min(range(segments), key=lambda k: (last[0].co - first[k].co).length)
        pairs.append((last, first[turn:] + first[:turn]))
    for a, b in pairs:
        for i in range(segments):
            bm.faces.new((a[i], a[(i + 1) % segments], b[(i + 1) % segments], b[i]))
    if not closed:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    ob = new_object(name, bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    return ob


def rivet(at, toward=(0, 0, -1), radius=.042):
    """Cabeza de remache que sobresale hacia toward."""
    r = radius
    ob = revolve("Rivet", [(r, 0), (r * .9, r * .2), (r * .52, r * .45), (0, r * .52)], STEEL,
                 segments=12)
    ob.data.transform(Matrix.Translation(at) @ Vector((0, 1, 0)).rotation_difference(
        Vector(toward)).to_matrix().to_4x4())
    return ob


def propeller(spinner, count, stations, phase=0.0, sides=12):
    """Palas macizas (radio, cuerda, torsión, espesor) y cono (radio, y). Gira sobre Y."""
    objects = [revolve("Spinner", spinner, SPINNER, segments=24)]
    for k in range(count):
        bm = bmesh.new()
        rings = []
        for r, chord, twist, thick in stations:
            a = math.radians(twist)
            ring = []
            for i in range(sides):
                q = math.tau * i / sides
                u, v = chord / 2 * math.cos(q), thick / 2 * math.sin(q)
                ring.append(bm.verts.new((u * math.cos(a) - v * math.sin(a),
                                          u * math.sin(a) + v * math.cos(a), r)))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for i in range(sides):
                bm.faces.new((a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]))
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
        bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.tau * k / count + phase, 4, "Y"),
                            verts=bm.verts)
        blade = new_object("Blade", bm, BLADE)
        blade.data.set_sharp_from_angle(angle=math.radians(50))
        objects.append(blade)
    return join(objects, "Propeller")


# --- Detalle por texel ---------------------------------------------------------------

class Paint:
    """Capas de un avión. Orden de uso: base(), decoración y uniones, common(), finish()."""

    def __init__(self, m):
        self.m = m
        self.p, self.n, self.part = m["p"], m["n"], m["part"]
        self.x, self.y, self.z = self.p[..., 0], self.p[..., 1], self.p[..., 2]
        self.ax = np.abs(self.x)
        self.layers = Layers(self.p)
        for name in ("albedo", "rough", "metal", "coat", "paint", "stripe", "height", "cavity"):
            setattr(self, name, getattr(self.layers, name))
        self.fill, self.groove = self.layers.fill, self.layers.groove
        self.top, self.below = self.n[..., 2] > .4, self.n[..., 2] < -.4
        self.side = np.abs(self.n[..., 0]) > .45
        self.dust = noise(self.p, 30, 11) * .6 + noise(self.p, 85, 12) * .4
        # Borde irregular de las impresiones.
        self.edge = (noise(self.p, 40, 3) - .5) * .002

    def of(self, *parts):
        return np.isin(self.part, parts)

    def base(self, painted):
        """Superficies con el color del participante."""
        self.painted = painted
        self.paint[painted], self.coat[painted] = 1, 1
        grime = smooth(.5, .85, self.dust)[..., None] * .35
        self.albedo[painted] = (color("#1A1512") * (1 - grime) + color("#8C8272") * grime)[painted]

    def band(self, distance, half):
        """Cobertura de una franja de medio ancho half."""
        return smooth(.004, -.004, np.abs(distance) - half + self.edge)

    def decal(self, mask, coverage):
        self.stripe[:] = np.maximum(self.stripe, np.where(mask, coverage, 0))

    def rivets(self, u, v, line, step, mask, radius=.0085):
        """Hilera de remaches a lo largo de u, sobre v = line. Más grandes que a escala."""
        d = np.hypot(np.mod(u, step) - step / 2, v - line)
        self.height[:] += np.where(mask, smooth(radius, radius * .4, d) * .005, 0)

    def polished(self, mask):
        """Metal a la vista: pulido, con el rayado fino del trapo."""
        self.fill(mask, "#D2D5D9", .15, 1.0, .25)
        self.rough[:] += np.where(mask, (noise(self.p * (90, 6, 90), 1, 31) - .5) * .10, 0)

    def ridges(self, mask, along):
        """Chapa ondulada de timones y alerones."""
        self.height[:] += np.where(mask, np.sin(along * 105) * .0015, 0)

    def seal(self, mask, distance):
        """Burlete impreso: distance es la distancia con signo al borde del vidrio."""
        d = distance + self.edge * .7
        self.fill(mask & (d < .022), "#1C1C1E", .6)
        self.height[:] += np.where(mask, smooth(.026, .019, d) * .005, 0)

    def belly_marks(self, mask, stamp_ink, y):
        """Texto en relieve y punto de colada en la panza."""
        x = self.x
        self.height[:] += np.where(mask, toy_kit.stamp(-x, self.y, stamp_ink, 0, y, .055) * .008, 0)
        gate = np.hypot(x - .10, self.y - y + .19)
        self.height[:] += np.where(mask, smooth(.03, .025, gate) * .006
                                   - smooth(.016, .01, gate) * .008, 0)

    def common(self, span, tip_from):
        """Piezas comunes, puntas roja y verde, cono pulido y vidrio."""
        x, y, z, part, fill = self.x, self.y, self.z, self.part, self.fill
        fill(part == INTERIOR, "#4A443D", .7)
        fill(part == WELL, "#101112", .85)
        fill(part == TRIM, "#232427", .5)
        fill(part == RUBBER, "#1C1C1E", .82)
        fill(part == CHROME, "#C9CCD1", .14, 1.0)
        fill(part == STEEL, "#B9BCC1", .28, 1.0)
        fill(part == AMBER, "#8E0B10", .09, 0, 1.0)
        # Rojo a la izquierda y verde a la derecha en cualquier color de fuselaje.
        tip = part == TIP
        fill(tip & (x < 0), "#AD0D13", .30, 0, 1.0)
        fill(tip & (x > 0), "#25945C", .30, 0, 1.0)
        self.groove(self.ax - tip_from - .006, tip, .010, .010)
        self.polished(part == SPINNER)
        glass = part == GLASS
        fill(glass, "#1A2024", .05)
        prints = np.maximum.reduce([
            fingerprint(x * 1.3, z * 1.8, .13, .9, .5, 21, self.p),
            fingerprint(y * 1.3, z * 1.3, -.30, .55, .2, 27, self.p),
            fingerprint(y * 1.3, z * 1.3, .55, .50, -.3, 29, self.p)])
        self.rough += np.where(glass, prints * .16 + smooth(.62, .8, self.dust) * .05, 0)

    def finish(self, spots):
        """Uso leve, piel de naranja y suciedad. spots: cajas (mínimo, máximo) de los rayones."""
        m, p, x = self.m, self.p, self.x
        albedo, rough, metal, coat = self.albedo, self.rough, self.metal, self.coat
        paint, stripe, height, cavity = self.paint, self.stripe, self.height, self.cavity
        glass = self.part == GLASS
        coated = self.painted & (paint > .5)
        broad, fine = noise(p, 5, 1), noise(p, 46, 2) * .6 + noise(p, 110, 5) * .4
        bare = coated & (m["edge"] * .62 + fine * .40 + (broad - .5) * .55
                         > np.where(self.of(WING, TAIL), 1.10, .99)) & (m["ao"] > .92)
        scratch = np.zeros(x.shape, np.float32)
        rng = np.random.default_rng(9)
        for i in range(34):
            low, high = spots[i % len(spots)]
            center = rng.uniform(low, high)
            direction = rng.normal(size=3) * (1.2, 1.2, .2)
            direction /= np.linalg.norm(direction)
            q = p - center
            s = q @ direction
            away = np.linalg.norm(q - s[..., None] * direction, axis=-1)
            scratch = np.maximum(scratch, smooth(.003, .001, away)
                                 * (np.abs(s) < rng.uniform(.03, .11)) * .5)
        scratch = np.where(coated, scratch, 0)
        albedo[bare] = color("#A3A6AB")
        metal[bare], rough[bare], coat[bare], paint[bare], stripe[bare] = 1, .42, 0, 0, 0
        height -= bare * .003
        coat *= 1 - scratch
        height += np.where(coated, (noise(p, 22, 14) - .5) * .0008
                           + (noise(p, 60, 15) - .5) * .0003, 0)
        decal = stripe * (paint > 0)
        rough += decal * .10
        coat *= 1 - decal * .35
        height += decal * .0008
        vary = (noise(p, 9, 8) - .5) * .10 + (noise(p, 70, 9) - .5) * .04
        rough += scratch * .2 + np.where(glass, 0, vary * (metal < .5))

        dirt = np.clip(cavity * .75 + smooth(.5, .15, m["ao"]) * .25, 0, 1)
        dirt[glass] = 0
        ao = np.where(glass, 1, m["ao"] * (1 - cavity * .5))
        albedo *= (1 - dirt * .55)[..., None]
        rough = np.clip(rough + dirt * .25, .04, 1)
        coat *= 1 - dirt
        paint *= 1 - cavity * .6
        return albedo, ao, rough, metal, paint, stripe * (paint > 0), coat, height, bare


# --- Vista previa y medidas ----------------------------------------------------------

_studio = toy_kit.preview


def _preview(body, moving, glass, places, image, blend):
    """El estudio de toy_kit, con cámaras que abarcan toda la envergadura."""
    _studio(body, moving, glass, places, "", "")
    scene = bpy.context.scene
    camera = scene.camera
    camera.data.lens = 70
    views = {"frente": (-6.2, 7.2, 2.6), "atras": (6.0, -7.4, 3.0), "lado": (-10, 0, .4),
             "abajo": (-3.5, 2.5, -9), "carrera": (0, -9.2, 3.6), "arriba": (0, -.05, 10.5),
             "proa": (0, 10, .5)}
    for name, place in views.items():
        camera.location = place
        camera.rotation_euler = (Vector((0, 0, 0)) - camera.location) \
            .to_track_quat("-Z", "Y").to_euler()
        bpy.data.objects["Plane"].hide_render = name == "abajo"
        if image:
            scene.render.filepath = "%s_%s.png" % (os.path.splitext(image)[0], name)
            bpy.ops.render.render(write_still=True)
    if blend:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(blend))


def _bounds(objects, places):
    """Imprime la caja envolvente, con cada hélice en su lugar."""
    body, moving, glass = objects
    points = [v.co for ob in (body, glass) for v in ob.data.vertices]
    reach = max(math.hypot(v.co.x, v.co.z) for v in moving.data.vertices)
    for place, _ in places:
        points += [Vector(place) + v.co for v in moving.data.vertices]
        print("hélice en", tuple(round(c, 3) for c in place), "radio", round(reach, 3))
    low = [round(min(p[k] for p in points), 3) for k in range(3)]
    high = [round(max(p[k] for p in points), 3) for k in range(3)]
    print("caja", low, high, "envergadura, largo y alto",
          [round(b - a, 3) for a, b in zip(low, high)])


def run(build, paint_maps, places):
    """toy_kit.run con la vista previa propia y el control de medidas."""
    def built():
        objects = build()
        _bounds(objects, places)
        return objects
    toy_kit.preview = _preview
    toy_kit.run(built, paint_maps, places)
