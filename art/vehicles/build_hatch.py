"""Construye el auto "hatch": malla, UV y texturas del acabado de metal a escala (RF-79, DT-08).

Uso: blender --background --factory-startup --python art/vehicles/build_hatch.py -- \
         [--size 2048] [--out client/assets/vehicles/hatch] [--cache mapas.npz]
         [--preview imagen] [--blend escena.blend]

Con --cache, los mapas base se guardan la primera vez; si el archivo ya existe, solo se
recalculan las texturas. Borrarlo al cambiar la malla.
--preview dibuja en Cycles tres vistas con el material Principled BSDF equivalente; --blend
guarda esa escena para abrirla en Blender.

Ejes de Blender: X derecha, Y frente, Z arriba. El glTF los convierte a -Z como frente.
El origen es el centro del vehículo; el suelo queda en Z = -1.15.
Compacto de tres puertas inventado: no reproduce ningún modelo real. Medidas en unidades del
juego: 3,3 de largo equivalen a los 58 mm de una miniatura 1:64 (docs/flujo-autos.md).
Uniones, tornillos y desgaste se calculan por texel a partir de su posición.
"""
import math
import os
import sys
import time
from concurrent.futures import ThreadPoolExecutor

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

(BODY, INTERIOR, WELL, TRIM, CHROME, HEADLIGHT, TAILLIGHT, AMBER, BASE, STEEL, TIRE, RIM,
 GLASS, GRILLE, PLATE) = range(1, 16)
AXLE_Y, AXLE_Z, WHEEL_X, WHEEL_R = 1.0, -0.79, 0.66, 0.36
ARCH_R = 0.43
END = 1.65          # Medio largo de la carrocería, sin paragolpes.
SILL_Z, BELT_Z, ROOF_Z = -0.95, -0.22, 0.27
BELT_W, ROOF_W = 0.80, 0.62
LAMPS = ((.60, .088), (.385, .058))  # x y radio de los faros, a cada lado.
LAMP_Z = -.445
# Contorno de las ventanillas laterales (y, z) y de los vidrios de frente y atrás (x, z).
DOOR_WINDOW = [(.52, -.16), (.21, .15), (-.23, .15), (-.23, -.16)]
REAR_WINDOW = [(-.33, -.16), (-.33, .15), (-1.10, .15), (-.96, -.16)]
WINDSHIELD = [(-.635, -.10), (.635, -.10), (.56, .175), (-.56, .175)]
HATCH_GLASS = [(-.60, -.11), (.60, -.11), (.54, .155), (-.54, .155)]

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def option(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


SIZE = int(option("--size", "2048"))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/vehicles/hatch")))
CACHE = option("--cache", "")
START = time.time()


def log(text):
    print("[%5.1f s] %s" % (time.time() - START, text), flush=True)


# --- Malla ---------------------------------------------------------------------------

def new_object(name, bm, part):
    layer = bm.faces.layers.int.get("part") or bm.faces.layers.int.new("part")
    for face in bm.faces:
        face[layer] = part
        face.smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    return ob


def apply(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    for modifier in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def bevel(ob, width, segments=2):
    modifier = ob.modifiers.new("Bevel", "BEVEL")
    modifier.width = width
    modifier.segments = segments
    modifier.limit_method = "ANGLE"
    modifier.angle_limit = math.radians(40)
    modifier.harden_normals = True
    apply(ob)
    return ob


def box(name, center, size, part, width=0.02, tilt=0.0, segments=2):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    matrix = Matrix.Translation(center) @ Matrix.Rotation(tilt, 4, "X") \
        @ Matrix.Diagonal((*size, 1.0))
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
    return bevel(new_object(name, bm, part), width, segments)


def tube(name, center, radius, depth, part, axis="Y", segments=20, width=0.012, hollow=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius,
                          radius2=radius, depth=depth)
    turn = Matrix.Rotation(math.pi / 2, 4, "X" if axis == "Y" else "Y")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ turn, verts=bm.verts)
    if hollow:
        caps = [f for f in bm.faces if len(f.verts) > 4]
        for cap in caps:
            bmesh.ops.inset_region(bm, faces=[cap], thickness=radius * 0.25, depth=0.0)
            bmesh.ops.translate(bm, verts=cap.verts, vec=-cap.normal * hollow)
    return bevel(new_object(name, bm, part), width, 1)


def lathe(profile, segments, part, name):
    """Perfil (radio, x) girado sobre el eje X."""
    bm = bmesh.new()
    rings = []
    for i in range(segments):
        a = math.tau * i / segments
        rings.append([bm.verts.new((x, r * math.cos(a), r * math.sin(a))) for r, x in profile])
    for i in range(segments):
        a, b = rings[i], rings[(i + 1) % segments]
        for j in range(len(profile) - 1):
            bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
    return new_object(name, bm, part)


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = ob.data.name = name
    return ob


# --- Carrocería ----------------------------------------------------------------------

TOP = [(-END, -.25), (-1.57, -.21), (-1.37, .22), (-1.10, .26), (-.30, ROOF_Z), (.22, .235),
       (.74, -.165), (1.38, -.235), (END, -.31)]


def top_z(y, reach=.05):
    """Perfil superior con las esquinas suavizadas."""
    points = np.array(TOP)
    return float(np.mean(np.interp(np.linspace(y - reach, y + reach, 21), *points.T)))


def fillet(points, radii, steps=3):
    """Polilínea con esquinas redondeadas; steps es un número o uno por esquina."""
    out = [points[0]]
    for i in range(1, len(points) - 1):
        a, p, b = (np.array(points[i + k], float) for k in (-1, 0, 1))
        r = min(radii[i], .45 * np.linalg.norm(a - p), .45 * np.linalg.norm(b - p))
        a, b = p + (a - p) / np.linalg.norm(a - p) * r, p + (b - p) / np.linalg.norm(b - p) * r
        for t in np.linspace(0, 1, (steps[i] if isinstance(steps, list) else steps) + 1):
            out.append(tuple((1 - t) ** 2 * a + 2 * t * (1 - t) * p + t * t * b))
    return out + [points[-1]]


def section(y, inset=0.0, floor=None):
    """Media sección (x, z), de abajo hacia arriba."""
    top = top_z(y)
    taper = .06 * smooth(.8, END, abs(y))
    t = np.clip((top - BELT_Z) / (ROOF_Z - BELT_Z), 0, 1)
    belt = min(BELT_Z, top - .035)
    bottom = SILL_Z if floor is None else floor
    points = [(0, bottom + inset), (.80 - taper - inset, bottom + inset),
              (.83 - taper - inset, -.52), (BELT_W - taper - inset, belt),
              (BELT_W - taper - .035 + (ROOF_W - BELT_W + .035) * t - inset, top - .02 - inset),
              (0, top - inset)]
    return fillet(points, [0, .06, .14, .05, .10, 0], [0, 1, 2, 2, 3, 0])


def loft(name, sections, part):
    """Une secciones (y, media sección) en un sólido cerrado."""
    bm = bmesh.new()
    rings = []
    for y, half in sections:
        ring = half + [(-x, z) for x, z in reversed(half[1:-1])]
        rings.append([bm.verts.new((x, y, z)) for x, z in ring])
    count = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(count):
            bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
    for ring in (rings[0], rings[-1]):
        # La base es recta: su punto medio va en la primera tira, sin un triángulo nulo.
        bm.faces.new([ring[0], ring[1], ring[2], ring[-2], ring[-1]])
        for i in range(2, count // 2):
            quad = [ring[i], ring[i + 1], ring[(count - i - 1) % count], ring[(count - i) % count]]
            bm.faces.new(list(dict.fromkeys(quad)))
    return new_object(name, bm, part)


def prism(name, outline, axis, low, high, part, radius=.045):
    """Contorno redondeado extruido sobre X o Y."""
    closed = [outline[-1]] + outline + [outline[0]]
    points = fillet(closed, [radius] * len(closed))[1:-1]
    bm = bmesh.new()
    rings = []
    for d in (low, high):
        rings.append([bm.verts.new((d, a, b) if axis == "X" else (a, d, b)) for a, b in points])
    count = len(points)
    for i in range(count):
        bm.faces.new((rings[0][i], rings[0][(i + 1) % count], rings[1][(i + 1) % count],
                      rings[1][i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[1])
    return new_object(name, bm, part)


def subtract(target, cutter):
    modifier = target.modifiers.new("Cut", "BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.solver = "EXACT"
    modifier.object = cutter
    apply(target)
    bpy.data.objects.remove(cutter)


def build_shell():
    ys = {-1.47, -.6, 0.0, .48, 1.05, 1.24}
    for y, _ in TOP[1:-1]:
        ys |= {round(y + d, 3) for d in (-.05, -.025, 0, .025, .05)}
    ys = sorted(y for y in ys if abs(y) < END - .07)
    sections = []
    for sign in (-1, 1):  # Remate redondeado de cada extremo.
        arc = []
        for a in (0, 30, 60, 90):
            inset = .06 * (1 - math.sin(math.radians(a)))
            back = .06 * (1 - math.cos(math.radians(a)))
            arc.append((sign * (END - back), section(sign * (END - .03), inset)))
        sections.append(arc)
    shell = loft("Shell", sections[0] + [(y, section(y)) for y in ys] + sections[1][::-1], BODY)
    for v in shell.data.vertices:  # Trompa y cola apenas inclinadas.
        lean = .07 * float(smooth(-.62, -.25, v.co.z) * smooth(1.35, END, abs(v.co.y)))
        v.co.y -= math.copysign(lean, v.co.y)
    shell.modifiers.new("Weight", "WEIGHTED_NORMAL").keep_sharp = True
    apply(shell)
    skin = shell.copy()
    skin.data = shell.data.copy()
    bpy.context.collection.objects.link(skin)

    # Habitáculo hueco: la chapa queda con espesor, como una pieza de fundición.
    inner = [y for y in ys if -1.50 < y < .70]
    cavity = loft("Cavity", [(y, section(y, .055, -.70)) for y in inner], INTERIOR)
    for side in (-1, 1):  # Los pasarruedas quedan cerrados hacia el habitáculo.
        for end in (-1, 1):
            subtract(cavity, tube("Tub", (side * .94, end * AXLE_Y, AXLE_Z), ARCH_R + .035, .97,
                                  INTERIOR, axis="X", segments=24, width=.0001))
    subtract(shell, cavity)
    for side in (-1, 1):
        for outline in (DOOR_WINDOW, REAR_WINDOW):
            low, high = sorted((side * .45, side * 1.2))
            subtract(shell, prism("Cut", outline, "X", low, high, TRIM))
        for end in (-1, 1):
            subtract(shell, tube("Cut", (side * .94, end * AXLE_Y, AXLE_Z), ARCH_R, .9, WELL,
                                 axis="X", segments=28, width=.0001))
    subtract(shell, prism("Cut", WINDSHIELD, "Y", .18, 1.2, TRIM))
    subtract(shell, prism("Cut", HATCH_GLASS, "Y", -1.9, -1.205, TRIM))
    for end in (-1, 1):  # Canal que deja ver el eje de alambre desde abajo.
        subtract(shell, box("Cut", (0, end * AXLE_Y, -.87), (1.2, .22, .3), WELL, .0001))

    if max(abs(v.co.y) for v in shell.data.vertices) > END + .01:
        raise RuntimeError("Un recorte de la carrocería falló: quedaron restos de la herramienta")

    # Las normales de la chapa se toman de la malla sin cortar, para que no se note el corte.
    group = shell.vertex_groups.new(name="skin")
    parts = shell.data.attributes["part"].data
    painted = {v for p in shell.data.polygons if parts[p.index].value == BODY for v in p.vertices}
    group.add(list(painted), 1.0, "REPLACE")
    shell.data.set_sharp_from_angle(angle=math.radians(35))
    for p in shell.data.polygons:
        if parts[p.index].value != BODY:
            for loop in p.loop_indices:
                shell.data.edges[shell.data.loops[loop].edge_index].use_edge_sharp = True
    # Solo los polígonos pintados: se separan por material y se vuelven a unir.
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


def patch(name, corner, columns=6, rows=3):
    """Vidrio: malla rectangular a partir de corner(u, v), con u y v entre 0 y 1."""
    bm = bmesh.new()
    grid = [[bm.verts.new(corner(i / columns, j / rows)) for i in range(columns + 1)]
            for j in range(rows + 1)]
    for a, b in zip(grid, grid[1:]):
        for i in range(columns):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    return new_object(name, bm, GLASS)


def build_glass():
    """Una pieza de plástico por detrás de la chapa, apenas curva."""
    def bulge(u, v):
        return .012 * math.sin(math.pi * u) * math.sin(math.pi * v)

    objects = []
    for side in (-1, 1):
        def flank(u, v, side=side):
            z = -.185 + .365 * v
            back, front = -1.01 - .13 * v, .62 - .37 * v
            x = BELT_W + (ROOF_W - BELT_W) * (z - BELT_Z) / (ROOF_Z - .02 - BELT_Z)
            return side * (x - .026 + bulge(u, v)), back + (front - back) * u, z
        objects.append(patch("Flank", flank, 8))

    def slope(low, high, z_low, z_high, sign):
        """Vidrio de frente o de atrás, paralelo al perfil de la carrocería."""
        (y0, z0), (y1, z1) = low, high
        def corner(u, v):
            z = z_low + (z_high - z_low) * v
            half = .67 - .08 * v
            y = y0 + (y1 - y0) * (z - z0) / (z1 - z0)
            return (2 * u - 1) * half, y - sign * (.035 - bulge(u, v)), z
        return corner

    objects.append(patch("Windshield", slope(TOP[6], TOP[5], -.125, .20, 1)))
    objects.append(patch("Hatch", slope(TOP[1], TOP[2], -.135, .18, -1)))
    glass = join(objects, "Glass")
    # Las caras miran hacia afuera.
    bm = bmesh.new()
    bm.from_mesh(glass.data)
    for face in bm.faces:
        c = face.calc_center_median()
        if face.normal.dot(Vector((c.x if abs(c.x) > .6 and abs(face.normal.x) > .5 else 0,
                                   c.y + .4, .3))) < 0:
            face.normal_flip()
    bm.to_mesh(glass.data)
    bm.free()
    return glass


# --- Piezas --------------------------------------------------------------------------

def sweep(name, path, profile, part):
    """Perfil (hacia afuera, z) a lo largo de una curva en planta (x, y)."""
    bm = bmesh.new()
    path = [Vector(p) for p in path]
    rings = []
    for i, p in enumerate(path):
        along = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        out = Vector((along.y, -along.x))
        rings.append([bm.verts.new((p.x + out.x * d, p.y + out.y * d, z)) for d, z in profile])
    count = len(profile)
    for a, b in zip(rings, rings[1:]):
        for i in range(count):
            bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    ob = new_object(name, bm, part)
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    ob.modifiers.new("Weight", "WEIGHTED_NORMAL").keep_sharp = True
    apply(ob)
    return ob


def bumper(end):
    corner = [(-.85, 1.46), (-.85, 1.73), (.85, 1.73), (.85, 1.46)]
    path = fillet(corner, [0, .15, .15, 0], 4)
    path = [(-x * end, y * end) for x, y in path]
    profile = [(-.12, -.79), (-.03, -.79), (0, -.765), (0, -.71), (-.012, -.70), (-.012, -.675),
               (0, -.665), (0, -.61), (-.03, -.585), (-.12, -.585)]
    return sweep("Bumper", path, profile, BODY)


def arch(side, end):
    """Moldura del guardabarros: arco de sección rectangular con el canto matado."""
    profile = [(.420, .74), (.420, .842), (.430, .852), (.458, .852), (.470, .838), (.470, .74)]
    bm = bmesh.new()
    rings = []
    for i in range(15):
        a = math.radians(-13 + 206 * i / 14)
        rings.append([bm.verts.new((side * x, end * AXLE_Y + r * math.cos(a),
                                    AXLE_Z + r * math.sin(a))) for r, x in profile])
    for a, b in zip(rings, rings[1:]):
        for i in range(len(profile) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    ob = new_object("Arch", bm, TRIM)
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    return ob


def lamp(x, radius, segments):
    """Faro redondo: aro cromado y lente abombada."""
    objects = []
    for name, part, profile in (
            ("Ring", CHROME, [(1.22, -.05), (1.22, .035), (1.10, .05), (.98, .03)]),
            ("Lens", HEADLIGHT, [(1.0, .03), (.72, .052), (0, .064)])):
        ob = lathe([(r * radius, d) for r, d in profile], segments, part, name)
        ob.data.transform(Matrix.Translation((x, 1.625, LAMP_Z)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
        for face in bm.faces:
            out = face.calc_center_median() - Vector((x, 1.55, LAMP_Z))
            facing = face.normal.y if abs(face.normal.y) > .2 else face.normal.dot(out)
            if facing < 0:
                face.normal_flip()
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.set_sharp_from_angle(angle=math.radians(40))
        objects.append(ob)
    return objects


def build_interior():
    objects = []
    for side in (-1, 1):
        objects.append(box("Seat", (side * .33, .02, -.55), (.40, .40, .20), INTERIOR, .04, 0, 1))
        objects.append(box("Back", (side * .33, -.24, -.33), (.38, .12, .48), INTERIOR, .04, .2, 1))
        objects.append(box("Head", (side * .33, -.30, -.045), (.20, .07, .12), INTERIOR, .02, .2, 1))
    objects.append(box("Bench", (0, -.78, -.56), (1.10, .36, .18), INTERIOR, .04, 0, 1))
    objects.append(box("BenchBack", (0, -1.02, -.36), (1.10, .12, .42), INTERIOR, .04, .25, 1))
    objects.append(box("Dash", (0, .56, -.30), (1.34, .22, .24), INTERIOR, .04, 0, 1))
    wheel = lathe([(.115 + .014 * math.cos(a), .014 * math.sin(a))
                   for a in np.linspace(0, math.tau, 5)], 12, INTERIOR, "Steering")
    wheel.matrix_world = Matrix.Translation((-.33, .38, -.21)) @ Matrix.Rotation(
        math.radians(-25), 4, "X") @ Matrix.Rotation(math.pi / 2, 4, "Z")
    bpy.context.view_layer.update()
    objects.append(wheel)
    return objects


def build_body():
    objects = [build_shell()] + build_interior() + [bumper(1), bumper(-1)]
    for side in (-1, 1):
        for end in (-1, 1):
            objects.append(arch(side, end))
        objects.append(box("Handle", (side * .818, -.16, -.29), (.03, .13, .035), TRIM, .01, 0, 1))
        objects.append(box("Mirror", (side * .875, .45, -.125), (.13, .075, .10), TRIM, .022, 0, 2))
        objects.append(box("Stalk", (side * .80, .46, -.165), (.08, .05, .04), TRIM, .008, 0, 1))
        for (x, radius), segments in zip(LAMPS, (18, 14)):
            objects.extend(lamp(side * x, radius, segments))
        objects.append(box("Blinker", (side * .55, 1.725, -.688), (.17, .03, .06), AMBER, .01, 0, 1))
        objects.append(box("Tail", (side * .655, -1.625, -.41), (.13, .07, .27), TAILLIGHT, .016, 0, 2))
        objects.append(box("Wiper", (side * .28 - .06, .678, -.105), (.44, .018, .014), TRIM, .004, 0, 1))
    objects.append(box("Grille", (0, 1.61, -.475), (.60, .06, .085), GRILLE, .02, 0, 1))
    objects.append(box("Bar", (0, 1.642, -.475), (.56, .02, .014), CHROME, .004, 0, 1))
    objects.append(box("Spoiler", (0, -1.42, .222), (1.10, .26, .036), BODY, .014, 0, 1))
    objects.append(box("PlateF", (0, 1.735, -.688), (.39, .022, .125), PLATE, .008, 0, 1))
    objects.append(box("PlateR", (0, -1.632, -.43), (.39, .03, .125), PLATE, .008, 0, 1))
    objects.append(tube("Pipe", (.42, -1.68, -.94), .04, .2, STEEL, segments=14, hollow=.06))
    # Base de metal sin pintar, remaches y ejes de alambre.
    objects.append(box("Base", (0, 0, -.965), (1.36, 1.10, .07), BASE, .02, 0, 1))
    for end in (-1, 1):
        objects.append(box("BaseEnd", (0, end * 1.36, -.965), (1.10, .44, .07), BASE, .02, 0, 1))
        objects.append(box("Bridge", (0, end * .84, -.965), (.62, .64, .07), BASE, .02, 0, 1))
        rivet = lathe([(.0, .03), (.03, .026), (.052, .012), (.058, 0)], 10, STEEL, "Rivet")
        rivet.matrix_world = Matrix.Translation((0, end * 1.36, -1.0)) \
            @ Matrix.Rotation(math.pi / 2, 4, "Y")
        bpy.context.view_layer.update()
        objects.append(rivet)
        objects.append(tube("Axle", (0, end * AXLE_Y, AXLE_Z), .032, 1.2, STEEL, axis="X",
                            segments=10, width=.004))
    return join(objects, "Body")


def build_wheel():
    """Neumático de goma y llanta de plástico duro. El lado exterior mira a +X."""
    tire = lathe([(.235, -.10), (.30, -.125), (.345, -.11), (.36, -.085), (.36, .085),
                  (.345, .11), (.30, .125), (.235, .10)], 28, TIRE, "Tire")
    tire.data.set_sharp_from_angle(angle=math.radians(60))
    rim = lathe([(.24, .095), (.246, .108), (.232, .112), (.215, .07), (.10, .085), (.085, .10),
                 (.05, .105), (0, .106), (0, .04), (.215, .04), (.24, .06), (.24, .095)],
                24, RIM, "Rim")
    bm = bmesh.new()
    bm.from_mesh(rim.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(rim.data)
    bm.free()
    for i in range(5):
        a = math.tau * i / 5
        subtract(rim, tube("Slot", (.07, .158 * math.cos(a), .158 * math.sin(a)), .046, .2, WELL,
                           axis="X", segments=10, width=.0001))
    rim.data.set_sharp_from_angle(angle=math.radians(35))
    back = lathe([(.236, .03), (0, .03)], 12, WELL, "Back")
    inner = lathe([(.236, -.09), (0, -.07)], 12, WELL, "Inner")
    # Cabeza del eje de alambre, aplastada contra la llanta.
    pin = lathe([(.030, .10), (.028, .116), (.016, .124), (0, .126)], 10, STEEL, "Pin")
    for disc, sign in ((back, 1), (inner, -1), (pin, 1)):
        bm = bmesh.new()
        bm.from_mesh(disc.data)
        for face in bm.faces:
            if face.normal.x * sign < 0:
                face.normal_flip()
        bmesh.ops.dissolve_degenerate(bm, dist=.0005, edges=bm.edges)
        bm.to_mesh(disc.data)
        bm.free()
    return join([tire, rim, back, inner, pin], "Wheel")

# --- Mapas base ----------------------------------------------------------------------

def unwrap(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
        if not ob.data.uv_layers:
            ob.data.uv_layers.new(name="UVMap")
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=8 / SIZE, margin_method="FRACTION", rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(objects, build, samples, name, kind="EMIT"):
    """Hornea la salida de build(nodos, enlaces) y devuelve la imagen como arreglo RGBA."""
    scene = bpy.context.scene
    scene.cycles.samples = samples
    image = bpy.data.images.new(name, SIZE, SIZE, float_buffer=True, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    emission = nodes.new("ShaderNodeEmission")
    links.new(emission.outputs[0], output.inputs["Surface"])
    links.new(build(nodes, links), emission.inputs["Color"])
    target = nodes.new("ShaderNodeTexImage")
    target.image = image
    nodes.active = target
    for ob in objects:
        ob.data.materials.clear()
        ob.data.materials.append(material)
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.bake(type=kind, margin=12, margin_type="EXTEND", use_clear=True)
    pixels = np.empty(SIZE * SIZE * 4, np.float32)
    image.pixels.foreach_get(pixels)
    log("horneado " + name)
    return pixels.reshape(SIZE, SIZE, 4)


def math_node(nodes, links, socket, scale, offset):
    node = nodes.new("ShaderNodeVectorMath")
    node.operation = "MULTIPLY_ADD"
    links.new(socket, node.inputs[0])
    node.inputs[1].default_value = (scale,) * 3
    node.inputs[2].default_value = (offset,) * 3
    return node.outputs[0]


def base_maps(objects):
    def position(nodes, links):
        node = nodes.new("ShaderNodeTexCoord")
        return math_node(nodes, links, node.outputs["Object"], .2, .5)

    def normal(nodes, links):
        node = nodes.new("ShaderNodeNewGeometry")
        return math_node(nodes, links, node.outputs["Normal"], .5, .5)

    def part(nodes, links):
        node = nodes.new("ShaderNodeAttribute")
        node.attribute_name = "part"
        return math_node(nodes, links, node.outputs["Color"], 1 / 16, 0)

    def occlusion(nodes, links):
        node = nodes.new("ShaderNodeAmbientOcclusion")
        node.samples = 8
        node.inputs["Distance"].default_value = .5
        return node.outputs["AO"]

    def edges(nodes, links):
        round_ = nodes.new("ShaderNodeBevel")
        round_.samples = 8
        round_.inputs["Radius"].default_value = .05
        geometry = nodes.new("ShaderNodeNewGeometry")
        dot = nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        links.new(round_.outputs[0], dot.inputs[0])
        links.new(geometry.outputs["Normal"], dot.inputs[1])
        return dot.outputs["Value"]

    raw = bake(objects, position, 1, "position")
    return {
        "covered": raw[..., 3] > .5,
        "p": (raw[..., :3] - .5) * 5,
        "n": bake(objects, normal, 1, "normal")[..., :3] * 2 - 1,
        "part": np.rint(bake(objects, part, 1, "part")[..., 0] * 16).astype(int),
        "ao": np.clip(bake(objects, occlusion, 48, "ao")[..., 0], 0, 1),
        "edge": np.clip((1 - bake(objects, edges, 24, "edge")[..., 0]) * 9, 0, 1),
    }


# --- Detalle por texel ---------------------------------------------------------------

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(p, scale, seed=0):
    """Ruido de valor en 3D, entre 0 y 1."""
    q = p * scale + seed * 17.3
    cell = np.floor(q).astype(np.int64)
    f = q - cell
    f = f * f * (3 - 2 * f)
    total = np.zeros(p.shape[:-1], np.float32)
    for corner in range(8):
        o = [(corner >> k) & 1 for k in range(3)]
        h = (cell[..., 0] + o[0]) * 374761393 + (cell[..., 1] + o[1]) * 668265263 \
            + (cell[..., 2] + o[2]) * 2147483647 + seed * 1274126177
        h = (h ^ (h >> 13)) * 1274126177 & 0x7FFFFFFF
        h = (h ^ (h >> 16)) & 0xFFFF
        weight = np.ones(p.shape[:-1], np.float32)
        for k in range(3):
            weight = weight * (f[..., k] if o[k] else 1 - f[..., k])
        total += weight * (h / 65535.0)
    return total


def rounded(u, v, cu, cv, hu, hv, r):
    """Distancia con signo a un rectángulo redondeado."""
    du, dv = np.abs(u - cu) - hu + r, np.abs(v - cv) - hv + r
    return np.hypot(np.maximum(du, 0), np.maximum(dv, 0)) + np.minimum(np.maximum(du, dv), 0) - r


def color(code):
    return np.array([int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)


FONT = {"T": "1f04040404", "O": "0e1111110e", "Y": "110a040404", "B": "1e111e111e",
        "L": "101010101f", "0": "0e1315190e", "1": "040c04040e", "4": "0a121f0202",
        "6": "0e101e110e", ":": "0004000400", " ": "0000000000"}


def text(u, v, words, cu, cv, height):
    """Máscara de un texto de puntos de 5 x 5, centrado en (cu, cv)."""
    cell = height / 5
    column = np.floor((u - cu) / cell + len(words) * 3 - .5).astype(int)
    row = np.floor((cv + height / 2 - v) / cell).astype(int)
    inside = (column >= 0) & (column < len(words) * 6) & (row >= 0) & (row < 5)
    bits = np.zeros((5, len(words) * 6))
    for i, letter in enumerate(words):
        for r in range(5):
            value = int(FONT[letter][r * 2:r * 2 + 2], 16)
            for c in range(5):
                bits[r, i * 6 + c] = value >> (4 - c) & 1
    return np.where(inside, bits[np.clip(row, 0, 4), np.clip(column, 0, bits.shape[1] - 1)], 0)


def outline_distance(u, v, points):
    """Distancia con signo a un polígono convexo; negativa adentro."""
    center = np.mean(points, axis=0)
    distance = np.full(u.shape, -10, np.float32)
    for a, b in zip(points, points[1:] + points[:1]):
        normal = np.array([b[1] - a[1], a[0] - b[0]]) / math.dist(a, b)
        if normal @ (center - a) > 0:
            normal = -normal
        distance = np.maximum(distance, (u - a[0]) * normal[0] + (v - a[1]) * normal[1])
    return distance


def fingerprint(u, v, cu, cv, turn, seed, p):
    """Huella: óvalo con crestas curvas y borde irregular."""
    du, dv = u - cu, v - cv
    a = du * math.cos(turn) + dv * math.sin(turn)
    b = -du * math.sin(turn) + dv * math.cos(turn)
    oval = np.hypot(a / .075, b / .10)
    ridges = .5 + .5 * np.sin(np.hypot(a, (b + .03) * .75) * 620 + noise(p, 14, seed) * 9)
    pressure = smooth(.25, .6, noise(p, 22, seed + 1))
    return smooth(1, .7, oval) * (.35 + .65 * ridges) * pressure


def paint_maps(m):
    p, n, part = m["p"], m["n"], m["part"]
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ax = np.abs(x)
    shape = x.shape
    albedo = np.zeros(shape + (3,), np.float32) + color("#6E747C")
    rough = np.full(shape, .35, np.float32)
    metal = np.zeros(shape, np.float32)
    coat = np.zeros(shape, np.float32)
    paint = np.zeros(shape, np.float32)
    stripe = np.zeros(shape, np.float32)
    height = np.zeros(shape, np.float32)
    cavity = np.zeros(shape, np.float32)

    def fill(mask, code, roughness, metallic=0.0, clear=0.0):
        k = mask.astype(np.float32)
        albedo[:] = albedo * (1 - k[..., None]) + color(code) * k[..., None]
        for channel, value in ((rough, roughness), (metal, metallic), (coat, clear)):
            channel[:] = channel * (1 - k) + value * k
        paint[:] = paint * (1 - k)
        stripe[:] = stripe * (1 - k)

    def groove(distance, mask, width=.013, depth=.014):
        """Unión ancha y de fondo redondeado: la pintura gruesa rellena el canto."""
        k = (1 - smooth(width * .3, width, np.abs(distance))) * mask
        height[:] -= k * depth
        cavity[:] = np.maximum(cavity, k)

    def screw(u, v, cu, cv, radius, mask, turn=.5):
        du, dv = u - cu, v - cv
        d = np.hypot(du, dv)
        inside = (d < radius * 1.25) & mask
        ru = du * math.cos(turn) + dv * math.sin(turn)
        rv = -du * math.sin(turn) + dv * math.cos(turn)
        cross = np.minimum(np.maximum(np.abs(ru) - radius * .16, np.abs(rv) - radius * .62),
                           np.maximum(np.abs(rv) - radius * .16, np.abs(ru) - radius * .62))
        slot = smooth(.004, -.004, cross) * inside
        height[:] += np.where(inside, smooth(radius, radius * .8, d) * .012, 0) - slot * .02
        cavity[:] = np.maximum(cavity, slot)
        cavity[:] = np.maximum(cavity, np.where(inside, smooth(radius * .85, radius * 1.05, d)
                                                * smooth(radius * 1.25, radius * 1.05, d), 0))

    dust = noise(p, 30, 11) * .6 + noise(p, 85, 12) * .4
    body = part == BODY
    top, side = n[..., 2] > .55, np.abs(n[..., 0]) > .5
    front, back = n[..., 1] > .4, n[..., 1] < -.4
    paint[body], coat[body] = 1, 1
    # Debajo de la pintura: sombra con algo de polvo, que asoma en las uniones.
    grime = smooth(.5, .85, dust)[..., None] * .35
    albedo[body] = (color("#1A1512") * (1 - grime) + color("#8C8272") * grime)[body]

    # Franja doble impresa (tampografía) sobre capó, techo y portón, corrida a un lado.
    print_edge = (noise(p, 40, 3) - .5) * .002
    band = np.maximum(smooth(.004, -.004, np.abs(x + .30) - .085 + print_edge),
                      smooth(.004, -.004, np.abs(x + .175) - .014 + print_edge))
    stripe[:] = np.where(body & ~side & (z > -.60), band, 0)
    fill(body & (np.abs(z + .6875) < .019) & (np.abs(y) > 1.46), "#232427", .5)

    # Uniones: puertas, capó, portón, canaleta del techo y rejillas.
    door = rounded(y, z, .12, -.35, .40, .54, .05)
    groove(door, body & side & ((y < .3) | (z < -.19)))
    groove(rounded(x, y, 0, 1.12, .66, .33, .12), body & top & (y > .5))
    groove(rounded(x, z, 0, -.17, .70, .385, .06), body & (back | top) & (y < -1.05))
    groove(z - .20, body & side & (y < .26) & (y > -1.08), .010, .010)
    vents = np.where(np.abs(y - .86) < .030, np.abs(np.mod(x + 5, .05) - .025) - .010, 1)
    louver = body & top & (np.abs(ax - .30) < .15) & (vents < 0)
    fill(louver, "#121214", .8)
    height -= louver * .02
    lock = np.hypot(y + .16, z + .345)
    fill(body & side & (lock < .014), "#C9CCD1", .2, 1.0)
    cap = rounded(y, z, -1.22, -.29, .055, .045, .012)
    groove(cap, body & side & (x > 0), .009, .010)
    latch = np.hypot(x, z + .30)
    fill(body & back & (latch < .022), "#C9CCD1", .2, 1.0)

    # Burlete de goma alrededor de los vidrios: impreso, como en una miniatura.
    seals = ((side, y, z, DOOR_WINDOW), (side, y, z, REAR_WINDOW),
             (front & (y < .7), x, z, WINDSHIELD), (back & (y > -1.6), x, z, HATCH_GLASS))
    for mask, u, v, outline in seals:
        d = outline_distance(u, v, outline) + print_edge * .7
        seal = body & mask & (d < .026)
        fill(seal, "#1C1C1E", .6)
        height += np.where(body & mask, smooth(.030, .022, d) * .006, 0)
    fill(part == INTERIOR, "#4A443D", .7)
    ribs = np.sin(x * 95) * .5 + .5
    height += np.where((part == INTERIOR) & (z < -.03) & (np.abs(n[..., 0]) < .4), ribs * .003, 0)
    fill(part == WELL, "#17181A", .85)

    # Plástico negro: grano fino y línea de molde.
    trim = (part == TRIM) | (part == GRILLE)
    fill(trim, "#232427", .52)
    height += np.where(trim, (noise(p, 150, 6) - .5) * .0009, 0)
    height += np.where(trim & (np.abs(y) > 1.45), smooth(.006, .002, np.abs(x - .31)) * .006, 0)
    fill(part == GRILLE, "#0E0F10", .7)
    fill((part == TRIM) & (ax > .82) & (np.abs(y - .45) < .06) & (z > -.18) & back
         & (rounded(ax, z, .875, -.125, .05, .036, .01) < 0), "#C9CCD1", .08, 1.0)

    # Ópticas.
    fill(part == CHROME, "#C9CCD1", .14, 1.0)
    lamp = part == HEADLIGHT
    fill(lamp, "#DDE2E6", .07, .35, 1.0)
    height += np.where(lamp & front, np.cos(x * 230) * .0022, 0)
    for center, radius in LAMPS:
        bulb = np.hypot(ax - center, z - LAMP_Z) / radius
        albedo[lamp] *= (1 - .45 * smooth(.42, .28, bulb))[lamp][:, None]
    tail = part == TAILLIGHT
    fill(tail, "#8E0B10", .09, 0, 1.0)
    fill(tail & (z > -.345), "#D9730F", .09, 0, 1.0)
    fill(tail & (z < -.475), "#E9E4DA", .09, 0, 1.0)
    height += np.where(tail, np.cos(x * 190) * .0025, 0)
    for v in (-.345, -.475):
        groove(z - v, tail, .009, .008)
    fill(part == AMBER, "#D9730F", .10, 0, 1.0)
    height += np.where(part == AMBER, np.cos(x * 190) * .002, 0)

    plate = part == PLATE
    fill(plate, "#F6EFE0", .35, 0, .4)
    u, cz = np.where(y > 0, -x, x), np.where(y > 0, -.688, -.43)
    face = plate & (np.abs(n[..., 1]) > .7)
    fill(face & (np.abs(rounded(u, z, 0, cz, .175, .045, .01)) < .004), "#1B2430", .35)
    fill(face & (text(u, z - cz, "TB 064", 0, 0, .046) > .5), "#1B2430", .35)

    # Base de fundición sin pintar: grano, textos en relieve y punto de colada.
    base = part == BASE
    fill(base, "#9A9CA0", .42, 1.0)
    below = base & (n[..., 2] < -.6)
    height += np.where(base, (noise(p, 75, 4) - .5) * .006, 0)
    raised = np.maximum(text(-x, y, "TOYBOLT", 0, .16, .15), text(-x, y, "1:64", 0, -.12, .13))
    height += np.where(below, raised * .014, 0)
    groove(rounded(x, y, 0, 0, .60, .46, .06), below, .012, .012)
    gate = np.hypot(x - .40, y + .32)
    height += np.where(below, smooth(.05, .042, gate) * .01 - smooth(.03, .02, gate) * .012, 0)
    for sx in (-.50, .50):
        screw(x, y, sx, .34, .045, below, sx)
    fill(part == STEEL, "#B9BCC1", .28, 1.0)

    # Goma: banda de rodadura simple, línea de molde y letras en relieve inventadas.
    tire = part == TIRE
    radius, angle = np.hypot(y, z), np.arctan2(z, y)
    fill(tire, "#1C1C1E", .82)
    tread = tire & (radius > .345)
    cut = np.maximum(smooth(.010, .005, np.abs(ax - .035)),
                     smooth(.75, .9, np.sin(angle * 40 + np.sign(x) * .8)) * (ax > .058))
    height -= np.where(tread, cut * .014, 0)
    cavity = np.maximum(cavity, np.where(tread, cut * .7, 0))
    height += np.where(tread, smooth(.004, .001, np.abs(x)) * .004, 0)
    wall = tire & (radius < .345) & (x > 0)
    height += np.where(wall & (np.abs(radius - .325) < .004), .005, 0)
    height += np.where(wall & (np.abs(radius - .287) < .014)
                       & (np.mod(angle * 2 / math.tau, 1) < .36)
                       & (np.mod(angle * 50 / math.tau, 1) < .6), .006, 0)
    rim = part == RIM
    fill(rim, "#C9CCD1", .20, .85, .3)
    groove(radius - .102, rim & (x > .06), .007, .006)

    # Vidrio: el color base es el tinte; la rugosidad lleva las huellas y el polvo.
    glass = part == GLASS
    fill(glass, "#1A2024", .05)
    lateral = np.abs(n[..., 0]) > .5
    prints = np.maximum.reduce([
        np.where(~lateral & (y > 0), fingerprint(x, z * 1.4, .34, .02, .5, 21, p), 0),
        np.where(~lateral & (y > 0), fingerprint(x, z * 1.4, .20, .07, .3, 23, p), 0),
        np.where(~lateral & (y < 0), fingerprint(x, z * 1.4, -.28, .0, -.4, 25, p), 0),
        np.where(lateral & (x < 0), fingerprint(y, z, .02, .0, .2, 27, p), 0),
        np.where(lateral & (x > 0), fingerprint(y, z, -.62, .02, -.3, 29, p), 0)])
    rough += np.where(glass, prints * .16 + smooth(.62, .8, dust) * .05, 0)

    # Uso muy leve: pintura saltada solo en cantos y pelos de lustrado en la laca.
    broad, fine = noise(p, 5, 1), noise(p, 46, 2) * .6 + noise(p, 110, 5) * .4
    coated = body & (paint > .5)
    # En las uniones con otras piezas la oclusión es alta: ahí no hay roce.
    contact = m["edge"] * .62 + fine * .40 + (broad - .5) * .55
    bare = coated & (contact > .84) & (m["ao"] > .92)
    scratch = np.zeros(shape, np.float32)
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
    # La laca gruesa ondula apenas y su rugosidad varía: nada es perfectamente liso a 1:64.
    height += np.where(body, (noise(p, 7, 14) - .5) * .0012 + (noise(p, 26, 15) - .5) * .0004, 0)
    vary = (noise(p, 9, 8) - .5) * .10 + (noise(p, 70, 9) - .5) * .04
    rough += scratch * .2 + np.where(glass, 0, vary * (metal < .5))

    dirt = np.clip(cavity * .75 + smooth(.5, .15, m["ao"]) * .25, 0, 1)
    dirt[glass] = 0
    ao = np.where(glass, 1, m["ao"] * (1 - cavity * .5))
    shade = 1 - dirt * .55
    albedo *= shade[..., None]
    rough = np.clip(rough + dirt * .25, .04, 1)
    coat *= 1 - dirt
    # En el fondo de la unión se ve la suciedad, no la pintura.
    paint *= 1 - cavity * .6
    return albedo, ao, rough, metal, paint, stripe * (paint > 0), coat, height, bare

def texel_size(p, covered):
    """Unidades por texel: las islas tienen la misma densidad."""
    step = np.linalg.norm(p[:, 1:] - p[:, :-1], axis=-1)
    good = covered[:, 1:] & covered[:, :-1] & (step > 0) & (step < .02)
    return float(np.median(step[good]))


def normal_map(height, unit):
    dv, du = np.gradient(height, unit)
    # Un salto grande es el borde entre dos islas.
    limit = 1.6
    du, dv = np.clip(du, -limit, limit), np.clip(dv, -limit, limit)
    vector = np.stack([-du, -dv, np.ones_like(du)], -1)
    vector /= np.linalg.norm(vector, axis=-1, keepdims=True)
    return vector * .5 + .5


def save(name, channels):
    image = bpy.data.images.new(name, SIZE, SIZE, alpha=channels.shape[-1] == 4)
    image.colorspace_settings.name = "Non-Color"
    pixels = np.ones((SIZE, SIZE, 4), np.float32)
    pixels[..., :channels.shape[-1]] = np.clip(channels, 0, 1)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = os.path.join(OUT, name + ".png")
    image.file_format = "PNG"
    image.save()
    return image


def write_textures(maps):
    # Solo los texels ocupados, en tiras repartidas entre hilos (numpy libera el GIL).
    used = np.flatnonzero(maps["covered"])
    flat = {key: value.reshape(SIZE * SIZE, *value.shape[2:]) for key, value in maps.items()}
    strips = [{key: value[k] for key, value in flat.items()} for k in np.array_split(used, 24)]
    with ThreadPoolExecutor(6) as pool:
        results = list(pool.map(paint_maps, strips))
    layers = []
    for pieces in zip(*results):
        layer = np.zeros((SIZE * SIZE,) + pieces[0].shape[1:], np.float32)
        layer[used] = np.concatenate(pieces)
        layers.append(layer.reshape((SIZE, SIZE) + pieces[0].shape[1:]))
    albedo, ao, rough, metal, paint, stripe, coat, height, chips = layers
    print("pintura saltada: %.1f %% de la superficie pintada"
          % (100 * chips.sum() / (maps["part"][maps["covered"]] == BODY).sum()))
    log("detalle")
    save("hatch_albedo", albedo)
    save("hatch_orm", np.stack([ao, rough, metal], -1))
    save("hatch_normal", normal_map(height, texel_size(maps["p"], maps["covered"])))
    save("hatch_mask", np.stack([paint, stripe, coat], -1))
    log("texturas")


# --- Vista previa --------------------------------------------------------------------

def principled(name, paint_code, glass=False):
    """Material Principled BSDF con los mismos mapas que usa el sombreador del juego."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")

    def texture(suffix, space="Non-Color"):
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(OUT, "hatch_%s.png" % suffix),
                                          check_existing=True)
        node.image.colorspace_settings.name = space
        return node.outputs["Color"]

    def split(socket):
        node = nodes.new("ShaderNodeSeparateColor")
        links.new(socket, node.inputs[0])
        return node.outputs

    def calc(operation, a, b):
        node = nodes.new("ShaderNodeMath")
        node.operation = operation
        for i, value in enumerate((a, b)):
            if isinstance(value, (int, float)):
                node.inputs[i].default_value = value
            else:
                links.new(value, node.inputs[i])
        return node.outputs[0]

    def mix(factor, a, b):
        node = nodes.new("ShaderNodeMix")
        node.data_type = "RGBA"
        links.new(factor, node.inputs[0])
        for i, value in ((6, a), (7, b)):
            if isinstance(value, tuple):
                node.inputs[i].default_value = value
            else:
                links.new(value, node.inputs[i])
        return node.outputs[2]

    def linear(code):
        return tuple(float(((c + .055) / 1.055) ** 2.4 if c > .04045 else c / 12.92)
                     for c in color(code)) + (1.0,)

    orm, mask = split(texture("orm")), split(texture("mask"))
    normal = nodes.new("ShaderNodeNormalMap")
    links.new(texture("normal"), normal.inputs["Color"])
    links.new(orm[1], shader.inputs["Roughness"])
    links.new(normal.outputs[0], shader.inputs["Normal"])
    if glass:
        shader.inputs["Base Color"].default_value = (.55, .62, .64, 1)
        shader.inputs["Transmission Weight"].default_value = 1
        shader.inputs["IOR"].default_value = 1.49
        return material
    # Escamas: celdas diminutas que inclinan la normal y varían el metálico.
    cells = nodes.new("ShaderNodeTexVoronoi")
    cells.inputs["Scale"].default_value = 160
    place = nodes.new("ShaderNodeTexCoord")
    links.new(place.outputs["Object"], cells.inputs["Vector"])
    flake = split(cells.outputs["Color"])
    painted = mix(mask[1], linear(paint_code), linear("#F6EFE0"))
    links.new(mix(mask[0], texture("albedo", "sRGB"), painted), shader.inputs["Base Color"])
    solid = calc("MULTIPLY", mask[0], calc("SUBTRACT", 1, mask[1]))
    sparkle = calc("MULTIPLY", solid, calc("ADD", .25, calc("MULTIPLY", flake[0], .35)))
    links.new(calc("MAXIMUM", orm[2], sparkle), shader.inputs["Metallic"])
    links.new(mask[2], shader.inputs["Coat Weight"])
    shader.inputs["Coat Roughness"].default_value = .06
    shader.inputs["Coat IOR"].default_value = 1.5
    return material


def preview(body, wheel, glass, image, blend):
    scene = bpy.context.scene
    paint = principled("Pintura", "#AD0D13")
    for ob, material in ((body, paint), (wheel, paint), (glass, principled("Vidrio", "", True))):
        ob.data.materials.clear()
        ob.data.materials.append(material)
    for side in (-1, 1):
        for end in (-1, 1):
            copy = wheel.copy()
            copy.location = (side * WHEEL_X, end * AXLE_Y, AXLE_Z)
            copy.rotation_euler.z = math.pi if side < 0 else 0
            bpy.context.collection.objects.link(copy)
    wheel.hide_render = True
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -1.15))
    table = bpy.data.materials.new("Mesa")
    table.use_nodes = True
    surface = next(node for node in table.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    surface.inputs["Base Color"].default_value = (.42, .33, .24, 1)
    surface.inputs["Roughness"].default_value = .45
    bpy.context.object.data.materials.append(table)
    world = bpy.data.worlds.new("Estudio")
    scene.world = world
    world.use_nodes = True
    next(node for node in world.node_tree.nodes if node.type == "BACKGROUND") \
        .inputs["Color"].default_value = (.16, .17, .19, 1)
    for place, size, power in (((-4, 3, 6), 5, 420), ((5, 2, 3), 2.5, 120), ((0, -6, 4), 3, 160)):
        lamp = bpy.data.objects.new("Softbox", bpy.data.lights.new("Softbox", "AREA"))
        lamp.data.energy, lamp.data.size = power, size
        lamp.location = place
        lamp.rotation_euler = (-Vector(place)).to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(lamp)
    camera = bpy.data.objects.new("Macro", bpy.data.cameras.new("Macro"))
    camera.data.lens = 85
    bpy.context.collection.objects.link(camera)
    scene.camera = camera
    scene.render.resolution_x, scene.render.resolution_y = 1100, 700
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    views = {"frente": (-6.2, 7.2, 2.6), "atras": (6.0, -7.4, 3.0), "lado": (-10, 0, .5),
             "abajo": (-3.5, 2.5, -9)}
    for name, place in views.items():
        camera.location = place
        camera.rotation_euler = (Vector((0, 0, -.45)) - camera.location) \
            .to_track_quat("-Z", "Y").to_euler()
        bpy.data.objects["Plane"].hide_render = name == "abajo"
        if image:
            scene.render.filepath = "%s_%s.png" % (os.path.splitext(image)[0], name)
            bpy.ops.render.render(write_still=True)
    if blend:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(blend))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    preferences = bpy.context.preferences.addons["cycles"].preferences
    preferences.compute_device_type = "OPTIX"
    preferences.refresh_devices()
    for device in preferences.devices:
        device.use = device.type == "OPTIX"
    scene.cycles.device = "GPU"
    os.makedirs(OUT, exist_ok=True)

    image, blend = option("--preview", ""), option("--blend", "")
    if CACHE and os.path.exists(CACHE) and not (image or blend):
        write_textures(dict(np.load(CACHE)))
        return
    objects = body, wheel, glass = build_body(), build_wheel(), build_glass()
    for ob in objects:
        ob.modifiers.new("Triangulate", "TRIANGULATE").keep_custom_normals = True
        apply(ob)
        print(ob.name, "triangulos", len(ob.data.polygons), "medidas",
              [round(v, 2) for v in ob.dimensions])
    print("total con 4 ruedas", len(body.data.polygons) + len(glass.data.polygons)
          + 4 * len(wheel.data.polygons))
    unwrap(objects)
    log("malla")
    if CACHE and os.path.exists(CACHE):
        maps = dict(np.load(CACHE))
    else:
        wheel.location.x, glass.location.x = 20, 40  # Lejos, para que no se ocluyan entre sí.
        maps = base_maps(objects)
        wheel.location.x = glass.location.x = 0
        if CACHE:
            np.savez(CACHE, **maps)
    write_textures(maps)

    # Dos materiales: el opaco, compartido por carrocería y ruedas, y el del vidrio.
    opaque, clear = bpy.data.materials.new("Hatch"), bpy.data.materials.new("HatchGlass")
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.data.materials.clear()
        ob.data.materials.append(clear if ob == glass else opaque)
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "hatch.glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True,
                              export_normals=True, export_tangents=True,
                              export_materials="PLACEHOLDER", export_animations=False)
    if image or blend:
        preview(body, wheel, glass, image, blend)
        log("vista previa")


main()
