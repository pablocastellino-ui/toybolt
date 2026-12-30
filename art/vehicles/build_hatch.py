"""Construye el auto "hatch": malla, UV y texturas del acabado de metal a escala (RF-79, DT-08).

Uso: blender --background --factory-startup --python art/vehicles/build_hatch.py -- \
         [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Ejes de Blender: X derecha, Y frente, Z arriba. El glTF los convierte a -Z como frente.
El origen es el centro del vehículo; el suelo queda en Z = -1.15.
Compacto de tres puertas inventado: no reproduce ningún modelo real. Medidas en unidades del
juego: 3,3 de largo equivalen a los 58 mm de una miniatura 1:64 (docs/flujo-autos.md).
Uniones, tornillos y desgaste se calculan por texel a partir de su posición.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toy_kit import *  # noqa: E402,F403
from toy_kit import configure, run  # noqa: E402
import diecast  # noqa: E402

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


# --- Carrocería ----------------------------------------------------------------------

TOP = [(-END, -.25), (-1.57, -.21), (-1.37, .22), (-1.10, .26), (-.30, ROOF_Z), (.22, .235),
       (.74, -.165), (1.38, -.235), (END, -.31)]


def top_z(y, reach=.05):
    """Perfil superior con las esquinas suavizadas."""
    points = np.array(TOP)
    return float(np.mean(np.interp(np.linspace(y - reach, y + reach, 21), *points.T)))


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

# --- Detalle por texel ---------------------------------------------------------------


def paint_maps(m):
    p, n, part = m["p"], m["n"], m["part"]
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    ax = np.abs(x)
    shape = x.shape
    layers = Layers(p)
    albedo, rough, metal, coat = layers.albedo, layers.rough, layers.metal, layers.coat
    paint, stripe, height, cavity = layers.paint, layers.stripe, layers.height, layers.cavity
    fill, groove, screw = layers.fill, layers.groove, layers.screw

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
    cavity[:] = np.maximum(cavity, np.where(tread, cut * .7, 0))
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


configure("hatch")
run(lambda: (build_body(), build_wheel(), build_glass()), paint_maps,
    [((side * WHEEL_X, end * AXLE_Y, AXLE_Z), math.pi if side < 0 else 0)
     for side in (-1, 1) for end in (-1, 1)])
# El .glb final va a escala die-cast de 1 m, con materiales propios (docs/flujo-autos.md).
diecast.finish("hatch", WHEEL_X, AXLE_Y, AXLE_Z)
