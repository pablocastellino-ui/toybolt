"""Piezas y detalle comunes de los autos de metal a escala. Las usan build_buggy.py,
build_roadster.py y build_pickup.py, sobre las funciones de toy_kit.py.

Mismos ejes que toy_kit: X derecha, Y frente, Z arriba, con el suelo en Z = -1.15.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from toy_kit import *  # noqa: F403

GROUND = -1.15


# --- Formas --------------------------------------------------------------------------

def smoothed(points, y, reach=.04):
    """Valor de un perfil [(y, valor), ...] con las esquinas suavizadas."""
    return float(np.mean(np.interp(np.linspace(y - reach, y + reach, 21), *np.array(points).T)))


def solid(name, sections, part):
    """Como loft(), con tapas de un solo polígono: admite secciones cóncavas."""
    bm = bmesh.new()
    rings = []
    for y, half in sections:
        ring = half + [(-x, z) for x, z in reversed(half[1:-1])]
        rings.append([bm.verts.new((x, y, z)) for x, z in ring])
    for a, b in zip(rings, rings[1:]):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return new_object(name, bm, part)


def body_loft(name, section, back, front, stations, round_=.06, part=BODY):
    """Sólido a partir de section(y, inset) entre back y front, con los extremos redondeados."""
    ys = sorted({round(y, 3) for y in stations if back + round_ + .01 < y < front - round_ - .01})
    ends = []
    for sign, end in ((-1, back), (1, front)):
        arc = []
        for a in (0, 30, 60, 90):
            inset = round_ * (1 - math.sin(math.radians(a)))
            step = round_ * (1 - math.cos(math.radians(a)))
            arc.append((end - sign * step, section(end - sign * round_ * .5, inset)))
        ends.append(arc)
    return solid(name, ends[0] + [(y, section(y, 0.0)) for y in ys] + ends[1][::-1], part)


def copy_of(ob):
    other = ob.copy()
    other.data = ob.data.copy()
    bpy.context.collection.objects.link(other)
    return other


def weighted(ob):
    ob.modifiers.new("Weight", "WEIGHTED_NORMAL").keep_sharp = True
    apply(ob)
    return ob


def finish_shell(shell, skin):
    """Las normales de la chapa se toman de la malla sin cortar, para que no se note el corte."""
    group = shell.vertex_groups.new(name="skin")
    parts = shell.data.attributes["part"].data
    painted = {v for p in shell.data.polygons if parts[p.index].value == BODY for v in p.vertices}
    group.add(list(painted), 1.0, "REPLACE")
    shell.data.set_sharp_from_angle(angle=math.radians(35))
    for p in shell.data.polygons:
        if parts[p.index].value != BODY:
            for loop in p.loop_indices:
                shell.data.edges[shell.data.loops[loop].edge_index].use_edge_sharp = True
    transfer = shell.modifiers.new("Normals", "DATA_TRANSFER")
    transfer.object = skin
    transfer.use_loop_data = True
    transfer.data_types_loops = {"CUSTOM_NORMAL"}
    transfer.loop_mapping = "POLYINTERP_NEAREST"
    transfer.vertex_group = "skin"
    transfer.max_distance = .004
    transfer.use_max_distance = True
    apply(shell)
    bpy.data.objects.remove(skin)
    return shell


def check_bounds(ob, back, front):
    ys = [v.co.y for v in ob.data.vertices]
    if min(ys) < back - .01 or max(ys) > front + .01:
        raise RuntimeError("Un recorte de la carrocería falló: quedaron restos de la herramienta")


def pipe(name, path, radius, part, sides=8, bend=.09, steps=3):
    """Caño de sección redonda a lo largo de una polilínea 3D, con los codos redondeados."""
    path = [tuple(map(float, p)) for p in path]
    if len(path) > 2:
        path = fillet(path, [0] + [bend] * (len(path) - 2) + [0], steps)
    points = [Vector(p) for p in path]
    points = [p for i, p in enumerate(points) if not i or (p - points[i - 1]).length > 1e-4]
    bm = bmesh.new()
    rings, side = [], None
    for i, p in enumerate(points):
        along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        if side is None:
            side = along.orthogonal().normalized()
        side = (side - along * side.dot(along)).normalized()
        other = along.cross(side)
        rings.append([bm.verts.new(p + (side * math.cos(a) + other * math.sin(a)) * radius)
                      for a in (math.tau * k / sides for k in range(sides))])
    for a, b in zip(rings, rings[1:]):
        for i in range(sides):
            bm.faces.new((a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    ob = new_object(name, bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    return ob


def strip(name, path, profile, part):
    """Perfil (x, r) a lo largo de un recorrido lateral (y, z): r se aparta de la línea hacia arriba."""
    bm = bmesh.new()
    points = [Vector((0, y, z)) for y, z in path]
    rings = []
    for i, p in enumerate(points):
        before = (p - points[i - 1]).normalized() if i else None
        after = (points[i + 1] - p).normalized() if i + 1 < len(points) else None
        along = ((before or after) + (after or before)).normalized()
        out = Vector((0, -along.z, along.y))
        if out.z < 0:
            out = -out
        # En los codos se alarga para conservar el espesor.
        miter = 1 / max(.5, along.dot(before or after))
        rings.append([bm.verts.new((x, p.y + out.y * r * miter, p.z + out.z * r * miter))
                      for x, r in profile])
    count = len(profile)
    for a, b in zip(rings, rings[1:]):
        for i in range(count):
            bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    ob = new_object(name, bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(40))
    return ob


def arch(side, axle_y, axle_z, inner, outer, x_in, x_out, part=TRIM, start=-12, stop=192, steps=14):
    """Moldura del guardabarros: arco de sección rectangular con el canto matado."""
    profile = [(inner, x_in), (inner, x_out - .01), (inner + .01, x_out),
               (outer - .015, x_out), (outer, x_out - .018), (outer, x_in)]
    bm = bmesh.new()
    rings = []
    for i in range(steps + 1):
        a = math.radians(start + (stop - start) * i / steps)
        rings.append([bm.verts.new((side * x, axle_y + r * math.cos(a), axle_z + r * math.sin(a)))
                      for r, x in profile])
    for a, b in zip(rings, rings[1:]):
        for i in range(len(profile)):
            j = (i + 1) % len(profile)
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    ob = new_object("Arch", bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    return ob


def lamp(center, radius, segments=16, facing=1):
    """Faro redondo: aro cromado y lente abombada, mirando hacia +Y o -Y."""
    objects = []
    center = Vector(center)
    for name, part, profile in (
            ("Ring", CHROME, [(1.22, -.05), (1.22, .035), (1.10, .05), (.98, .03)]),
            ("Lens", HEADLIGHT, [(1.0, .03), (.72, .052), (0, .064)])):
        ob = lathe([(r * radius, d) for r, d in profile], segments, part, name)
        ob.data.transform(Matrix.Translation(center)
                          @ Matrix.Rotation(facing * math.pi / 2, 4, "Z"))
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
        for face in bm.faces:
            out = face.calc_center_median() - (center - Vector((0, facing * .075, 0)))
            look = face.normal.y * facing if abs(face.normal.y) > .2 else face.normal.dot(out)
            if look < 0:
                face.normal_flip()
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.set_sharp_from_angle(angle=math.radians(40))
        objects.append(ob)
    return objects


def slab(name, target, origin, direction, part, thickness=.012, columns=8, rows=2):
    """Placa pegada a la chapa: proyecta la grilla origin(u, v) sobre target."""
    bpy.context.view_layer.update()
    direction = Vector(direction).normalized()
    bm = bmesh.new()
    top, low = [], []
    for j in range(rows + 1):
        top.append([])
        low.append([])
        for i in range(columns + 1):
            start = Vector(origin(i / columns, j / rows))
            hit, place, _, _ = target.ray_cast(start, direction)
            if not hit:
                raise RuntimeError("La placa %s queda fuera de la chapa en %s" % (name, start))
            top[j].append(bm.verts.new(place - direction * thickness))
            low[j].append(bm.verts.new(place + direction * .012))
    for grid in (top, low):
        for a, b in zip(grid, grid[1:]):
            for i in range(columns):
                bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    edge = [(0, i) for i in range(columns)] + [(j, columns) for j in range(rows)] \
        + [(rows, i) for i in range(columns, 0, -1)] + [(j, 0) for j in range(rows, 0, -1)]
    for (j, i), (k, l) in zip(edge, edge[1:] + edge[:1]):
        bm.faces.new((top[j][i], top[k][l], low[k][l], low[j][i]))
    ob = new_object(name, bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    return ob


def facing(ob, direction):
    """Da vuelta las caras de un vidrio que no miran hacia direction."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for face in bm.faces:
        if face.normal.dot(Vector(direction)) < 0:
            face.normal_flip()
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def seat(x, y, z, width=.36):
    """Butaca: asiento, respaldo y apoyacabeza."""
    return [box("Seat", (x, y, z), (width, .36, .16), INTERIOR, .04, 0, 1),
            box("Back", (x, y - .23, z + .22), (width - .02, .12, .46), INTERIOR, .045, .2, 1),
            box("Head", (x, y - .29, z + .49), (.19, .08, .12), INTERIOR, .025, .2, 1)]


def steering(x, y, z, radius=.13):
    wheel = pipe("Steering", [(x + radius * math.cos(a), y + radius * .42 * math.sin(a),
                               z + radius * .9 * math.sin(a))
                              for a in np.linspace(0, math.tau, 15)], .018, INTERIOR, 6, .001, 1)
    column = pipe("Column", [(x, y, z), (x, y + .2, z - .09)], .022, INTERIOR, 6)
    spoke = box("Spoke", (x, y, z), (radius * 1.9, .022, .026), INTERIOR, .006, 0, 1)
    return [wheel, column, spoke]


def casting_base(z, plates, axle_y, axle_z, axle_span, rivets):
    """Base de fundición sin pintar, remaches y ejes de alambre. plates: (y, ancho, largo)."""
    objects = [box("Base", (0, y, z), (width, length, .07), BASE, .02, 0, 1)
               for y, width, length in plates]
    for y in rivets:
        rivet = lathe([(.0, .03), (.03, .026), (.052, .012), (.058, 0)], 10, STEEL, "Rivet")
        rivet.data.transform(Matrix.Translation((0, y, z - .035))
                             @ Matrix.Rotation(math.pi / 2, 4, "Y"))
        objects.append(rivet)
    for end in (-1, 1):
        objects.append(tube("Axle", (0, end * axle_y, axle_z), .032, axle_span, STEEL, axis="X",
                            segments=10, width=.004))
    return objects


# --- Rueda ---------------------------------------------------------------------------

def _oriented(ob, sign):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for face in bm.faces:
        if face.normal.x * sign < 0:
            face.normal_flip()
    bmesh.ops.dissolve_degenerate(bm, dist=.0005, edges=bm.edges)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def _welded(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def _block(radius_in, radius_out, angle, x_in, x_out, arc, part):
    """Taco de la banda de rodadura: seis caras, sin bisel."""
    bm = bmesh.new()
    verts = []
    for x in (x_in, x_out):
        for r, a in ((radius_in, -.62), (radius_out, -.5), (radius_out, .5), (radius_in, .62)):
            t = angle + a * arc
            verts.append(bm.verts.new((x, r * math.cos(t), r * math.sin(t))))
    for face in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3),
                 (3, 7, 4, 0)):
        bm.faces.new([verts[i] for i in face])
    ob = new_object("Lug", bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(30))
    return ob


def wheel(radius, half, rim_radius, style="holes", count=5, lugs=0, segments=28):
    """Neumático de goma y llanta de plástico duro. El lado exterior mira a +X.

    style: "holes" (disco con agujeros) o "spokes" (rayos dobles). lugs: tacos por vuelta.
    """
    crown = radius - (.028 if lugs else 0)
    wall = rim_radius - .005
    tire = lathe([(wall, -half * .8), (rim_radius + .06, -half), (crown - .015, -half * .9),
                  (crown, -half * .68), (crown, half * .68), (crown - .015, half * .9),
                  (rim_radius + .06, half), (wall, half * .8)], segments, TIRE, "Tire")
    tire.data.set_sharp_from_angle(angle=math.radians(60))
    objects = [tire]
    for i in range(lugs):
        a = math.tau * i / lugs
        for sign, shift in ((-1, 0), (1, .5)):
            x = sorted((sign * .012, sign * half * .9))
            objects.append(_block(crown - .02, radius, a + shift * math.tau / lugs, x[0], x[1],
                                  math.tau / lugs * .58, TIRE))
    face = half * .76
    if style == "holes":
        r = rim_radius / .24
        rim = lathe([(rim_radius, face), (rim_radius + .006, face + .013),
                     (rim_radius - .008, face + .017), (rim_radius - .025, face - .025),
                     (.10 * r, face - .01), (.085 * r, face + .005), (.05, face + .01),
                     (0, face + .011), (0, face - .055), (rim_radius - .025, face - .055),
                     (rim_radius, face - .035), (rim_radius, face)], segments, RIM, "Rim")
        _welded(rim)
        for i in range(count):
            a = math.tau * i / count
            subtract(rim, tube("Slot", (face - .02, .158 * r * math.cos(a), .158 * r * math.sin(a)),
                               .23 / count * r, .2, WELL, axis="X", segments=10, width=.0001))
        rim.data.set_sharp_from_angle(angle=math.radians(35))
        objects += [rim, _oriented(lathe([(rim_radius - .004, face - .075), (0, face - .075)], 12,
                                         WELL, "Back"), 1)]
    else:
        ring = lathe([(rim_radius - .035, face - .05), (rim_radius - .03, face + .012),
                      (rim_radius - .006, face + .028), (rim_radius + .006, face + .006),
                      (rim_radius + .006, face - .05)], 24, RIM, "Rim")
        ring.data.set_sharp_from_angle(angle=math.radians(45))
        objects.append(ring)
        for i in range(count):
            for split in (-1, 1):
                a = math.tau * i / count + split * .17
                length = rim_radius - .075
                spoke = box("Spoke", (face - .012, 0, .045 + length / 2), (.034, .03, length),
                            RIM, .007, split * -.035, 1)
                spoke.data.transform(Matrix.Rotation(a, 4, "X"))
                objects.append(spoke)
        hub = lathe([(.075, face - .05), (.072, face + .006), (.04, face + .022), (0, face + .024)],
                    12, RIM, "Hub")
        _welded(hub)
        hub.data.set_sharp_from_angle(angle=math.radians(45))
        disc = _oriented(lathe([(rim_radius - .02, face - .06), (0, face - .06)], 16, WELL, "Back"),
                         1)
        objects += [hub, disc]
    inner = _oriented(lathe([(rim_radius - .004, -half * .72), (0, -half * .56)], 12, WELL, "Inner"),
                      -1)
    # Cabeza del eje de alambre, aplastada contra la llanta.
    top = face + (.011 if style == "holes" else .024)
    pin = _oriented(lathe([(.030, top - .006), (.028, top + .01), (.016, top + .018),
                           (0, top + .02)], 10, STEEL, "Pin"), 1)
    return join(objects + [inner, pin], "Wheel")


# --- Detalle por texel ---------------------------------------------------------------

class Paint:
    """Texels de una tira y las operaciones comunes de los autos."""

    def __init__(self, m):
        self.m, self.p, self.n, self.part = m, m["p"], m["n"], m["part"]
        self.x, self.y, self.z = self.p[..., 0], self.p[..., 1], self.p[..., 2]
        self.ax = np.abs(self.x)
        self.layers = Layers(self.p)
        self.fill, self.groove = self.layers.fill, self.layers.groove
        self.height, self.cavity = self.layers.height, self.layers.cavity
        self.dust = noise(self.p, 30, 11) * .6 + noise(self.p, 85, 12) * .4
        self.body, self.glass = self.part == BODY, self.part == GLASS
        nx, ny, nz = self.n[..., 0], self.n[..., 1], self.n[..., 2]
        self.top, self.under = nz > .55, nz < -.6
        self.side = np.abs(nx) > .5
        self.front, self.back = ny > .4, ny < -.4
        self.edge_noise = (noise(self.p, 40, 3) - .5) * .002

    def underlay(self):
        layers, body = self.layers, self.body
        layers.paint[body], layers.coat[body] = 1, 1
        # Debajo de la pintura: sombra con algo de polvo, que asoma en las uniones.
        grime = smooth(.5, .85, self.dust)[..., None] * .35
        layers.albedo[body] = (color("#1A1512") * (1 - grime) + color("#8C8272") * grime)[body]

    def stripes(self, mask, center=-.30):
        """Franja doble impresa (tampografía) a lo largo, corrida a un lado."""
        d = self.x - center
        band = np.maximum(smooth(.004, -.004, np.abs(d) - .085 + self.edge_noise),
                          smooth(.004, -.004, np.abs(d - .125) - .014 + self.edge_noise))
        self.layers.stripe[:] = np.where(self.body & mask, band, self.layers.stripe)

    def seal(self, mask, u, v, outline):
        """Burlete de goma alrededor de una ventanilla."""
        d = outline_distance(u, v, outline) + self.edge_noise * .7
        self.fill(self.body & mask & (d < .026), "#1C1C1E", .6)
        self.height += np.where(self.body & mask, smooth(.030, .022, d) * .006, 0)

    def plate(self, u, v, cu, cv, words, face):
        plate = (self.part == PLATE) & face
        u_, v_ = u - cu, v - cv
        self.fill(plate & (np.abs(rounded(u_, v_, 0, 0, .19, .048, .01)) < .003), "#1B2430", .35)
        self.fill(plate & (text(u_, v_, words, 0, 0, .052) > .5), "#1B2430", .35)

    def base_marks(self, y_name, y_scale, screws, height=.14):
        """Textos en relieve, punto de colada y tornillos de la base."""
        x, y = self.x, self.y
        below = (self.part == BASE) & self.under
        raised = np.maximum(text(-x, y, "TOYBOLT", 0, y_name, height),
                            text(-x, y, "1:64", 0, y_scale, height * .9))
        self.height += np.where(below, raised * .014, 0)
        gate = np.hypot(x - .36, y - y_scale + .2)
        self.height += np.where(below, smooth(.05, .042, gate) * .01 - smooth(.03, .02, gate) * .012, 0)
        for sx, sy in screws:
            self.layers.screw(x, y, sx, sy, .045, below, sx)

    def materials(self, radius, rim_radius, bulbs=(), lugs=0):
        """Todo lo que no es pintura. bulbs: (|x|, z, radio) de cada faro redondo."""
        p, part, x, y, z, ax, n = self.p, self.part, self.x, self.y, self.z, self.ax, self.n
        fill, height, rough = self.fill, self.height, self.layers.rough
        fill(part == INTERIOR, "#4A443D", .7)
        ribs = np.sin(x * 95) * .5 + .5
        height += np.where((part == INTERIOR) & (np.abs(n[..., 0]) < .4), ribs * .003, 0)
        fill(part == WELL, "#17181A", .85)
        # Plástico negro: grano fino.
        fill(part == TRIM, "#232427", .52)
        fill(part == GRILLE, "#0E0F10", .7)
        height += np.where(part == TRIM, (noise(p, 150, 6) - .5) * .0009, 0)

        fill(part == CHROME, "#C9CCD1", .14, 1.0)
        head = part == HEADLIGHT
        fill(head, "#DDE2E6", .07, .35, 1.0)
        height += np.where(head, np.cos(x * 230) * .0022, 0)
        for center, level, size in bulbs:
            bulb = np.hypot(ax - center, z - level) / size
            self.layers.albedo[head] *= (1 - .45 * smooth(.42, .28, bulb))[head][:, None]
        tail = part == TAILLIGHT
        fill(tail, "#8E0B10", .09, 0, 1.0)
        height += np.where(tail, np.cos(x * 190) * .0025, 0)
        fill(part == AMBER, "#D9730F", .10, 0, 1.0)
        height += np.where(part == AMBER, np.cos(x * 190) * .002, 0)
        fill(part == PLATE, "#F6EFE0", .35, 0, .4)

        base = part == BASE
        fill(base, "#9A9CA0", .42, 1.0)
        height += np.where(base, (noise(p, 75, 4) - .5) * .006, 0)
        fill(part == STEEL, "#B9BCC1", .28, 1.0)

        # Goma: banda de rodadura, línea de molde y letras en relieve inventadas.
        tire = part == TIRE
        r, angle = np.hypot(y, z), np.arctan2(z, y)
        fill(tire, "#1C1C1E", .82)
        if not lugs:
            tread = tire & (r > radius - .015)
            cut = np.maximum(smooth(.010, .005, np.abs(ax - .035)),
                             smooth(.75, .9, np.sin(angle * 40 + np.sign(x) * .8)) * (ax > .058))
            height -= np.where(tread, cut * .014, 0)
            self.cavity[:] = np.maximum(self.cavity, np.where(tread, cut * .7, 0))
        wall = tire & (r < radius - .035) & (x > 0)
        outer, inner = rim_radius + .085, rim_radius + .047
        height += np.where(wall & (np.abs(r - outer) < .004), .005, 0)
        height += np.where(wall & (np.abs(r - inner) < .014)
                           & (np.mod(angle * 2 / math.tau, 1) < .36)
                           & (np.mod(angle * 50 / math.tau, 1) < .6), .006, 0)
        fill(part == RIM, "#C9CCD1", .20, .85, .3)

        # Vidrio: el color base es el tinte; la rugosidad lleva las huellas y el polvo.
        fill(self.glass, "#1A2024", .05)
        rough += np.where(self.glass, smooth(.62, .8, self.dust) * .05, 0)

    def prints(self, mask, u, v, cu, cv, turn, seed):
        self.layers.rough += np.where(self.glass & mask,
                                      fingerprint(u, v, cu, cv, turn, seed, self.p) * .16, 0)

    def finish(self):
        """Uso muy leve, suciedad en las uniones y salida para write_textures."""
        p, m, layers = self.p, self.m, self.layers
        albedo, rough, metal, coat = layers.albedo, layers.rough, layers.metal, layers.coat
        paint, stripe, height, cavity = layers.paint, layers.stripe, layers.height, layers.cavity
        body, glass = self.body, self.glass
        broad, fine = noise(p, 5, 1), noise(p, 46, 2) * .6 + noise(p, 110, 5) * .4
        coated = body & (paint > .5)
        # En las uniones con otras piezas la oclusión es alta: ahí no hay roce.
        contact = m["edge"] * .62 + fine * .40 + (broad - .5) * .55
        bare = coated & (contact > .84) & (m["ao"] > .92)
        scratch = np.zeros(self.x.shape, np.float32)
        rng = np.random.default_rng(5)
        for _ in range(26):
            center = np.array([rng.uniform(-.8, .8), rng.uniform(-1.5, 1.5), rng.uniform(-.6, .3)])
            along = rng.normal(size=3) * (.5, 1.6, .3)
            along /= np.linalg.norm(along)
            q = p - center
            s = q @ along
            away = np.linalg.norm(q - s[..., None] * along, axis=-1)
            scratch = np.maximum(scratch, smooth(.003, .001, away)
                                 * (np.abs(s) < rng.uniform(.04, .15)) * .5)
        scratch = np.where(coated, scratch, 0)
        albedo[bare] = color("#A3A6AB")
        metal[bare], rough[bare], coat[bare] = 1, .42, 0
        paint[bare], stripe[bare] = 0, 0
        height -= bare * .004
        coat *= 1 - scratch
        # La laca gruesa ondula apenas y su rugosidad varía.
        height += np.where(body, (noise(p, 7, 14) - .5) * .0012 + (noise(p, 26, 15) - .5) * .0004, 0)
        vary = (noise(p, 9, 8) - .5) * .10 + (noise(p, 70, 9) - .5) * .04
        rough += scratch * .2 + np.where(glass, 0, vary * (metal < .5))

        dirt = np.clip(cavity * .75 + smooth(.5, .15, m["ao"]) * .25, 0, 1)
        dirt[glass] = 0
        ao = np.where(glass, 1, m["ao"] * (1 - cavity * .5))
        albedo *= (1 - dirt * .55)[..., None]
        rough = np.clip(rough + dirt * .25, .04, 1)
        coat *= 1 - dirt
        # En el fondo de la unión se ve la suciedad, no la pintura.
        paint *= 1 - cavity * .6
        return albedo, ao, rough, metal, paint, stripe * (paint > 0), coat, height, bare


def places(wheel_x, axle_y, axle_z):
    """Posición y giro de las cuatro ruedas, para la vista previa."""
    return [((side * wheel_x, end * axle_y, axle_z), math.pi if side < 0 else 0)
            for side in (-1, 1) for end in (-1, 1)]


def report(body, wheel_ob, radius, wheel_x, axle_y):
    """Medidas del auto completo, para comparar con el contrato."""
    co = np.array([v.co for v in body.data.vertices])
    low, high = co.min(0), co.max(0)
    print("carroceria x %.3f..%.3f  y %.3f..%.3f  z %.3f..%.3f" %
          (low[0], high[0], low[1], high[1], low[2], high[2]))
    print("largo %.2f  alto desde el suelo %.2f" % (high[1] - low[1], high[2] - GROUND))
    w = np.array([v.co for v in wheel_ob.data.vertices])
    print("rueda radio %.3f (pedido %.3f), x %.3f..%.3f, centro (%.2f, %.2f), ancho total %.3f"
          % (np.hypot(w[:, 1], w[:, 2]).max(), radius, w[:, 0].min(), w[:, 0].max(), wheel_x,
             axle_y, 2 * (wheel_x + w[:, 0].max())))
