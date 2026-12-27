"""Objetos chicos de la Cocina que refuerzan la escala (RF-80): migas, cereal, fideo, tapita,
broche, escarbadientes, crayón y listones del borde de la pista.

Uso: blender --background --factory-startup --python art/kitchen/build_props.py -- \
         [--out client/assets/kitchen/props] [--render imagen.png]

40 unidades equivalen a 1 metro. Cada objeto apoya en Z = 0 y su lado largo va sobre X.
El color va por vértice; cada material solo define rugosidad y metálico.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def option(name, default):
    return argv[argv.index(name) + 1] if name in argv else default


OUT = os.path.abspath(option("--out", os.path.join(ROOT, "client/assets/kitchen/props")))
MATERIALS = {}


def material(name, roughness, metallic=0.0, coat=0.0):
    if name not in MATERIALS:
        made = bpy.data.materials.new(name)
        made.use_nodes = True
        shader = next(n for n in made.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Roughness"].default_value = roughness
        shader.inputs["Metallic"].default_value = metallic
        shader.inputs["Coat Weight"].default_value = coat
        attribute = made.node_tree.nodes.new("ShaderNodeVertexColor")
        attribute.layer_name = "Color"
        made.node_tree.links.new(attribute.outputs["Color"], shader.inputs["Base Color"])
        MATERIALS[name] = made
    return MATERIALS[name]


def linear(code):
    values = [int(code[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return Vector([v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in values])


def finish(name, bm, surface, paint, angle=40.0, bevel=0.0):
    """paint(posición, normal) devuelve el color lineal del vértice."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    low = min(v.co.z for v in bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, -low))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    if bevel:
        modifier = ob.modifiers.new("Bevel", "BEVEL")
        modifier.width, modifier.segments = bevel, 2
        modifier.limit_method, modifier.angle_limit = "ANGLE", math.radians(40)
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(angle))
    colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    for vertex in mesh.vertices:
        colors.data[vertex.index].color = (*paint(vertex.co, vertex.normal), 1.0)
    mesh.materials.append(surface)
    ob.select_set(False)
    print(name, len(mesh.polygons), "caras", [round(v, 2) for v in ob.dimensions])
    return ob


def crumb(name, seed):
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=.5)
    offset = Vector((seed * 7.1, seed * 3.3, 0))
    stretch = Vector((rng.uniform(.9, 1.2), rng.uniform(.65, .95), rng.uniform(.5, .75)))
    for v in bm.verts:
        d = v.co.normalized()
        big = noise.noise(d * 1.6 + offset) * .28
        holes = max(0.0, noise.noise(d * 5.5 + offset) - .05) * .20
        v.co = Vector([a * b for a, b in zip(d * (.5 + big - holes), stretch)])
    inside, crust = linear("#D9BC8C"), linear("#A8713C")

    def paint(p, n):
        k = min(1, max(0, .5 + noise.noise(p * 3 + offset) * 1.6))
        pore = 1 - max(0, noise.noise(p * 9 + offset)) * .7
        return inside.lerp(crust, k) * pore
    return finish(name, bm, material("Bread", .9), paint, 70)


def torus(major, minor, rings=24, sides=10, wobble=0.0, seed=0):
    bm = bmesh.new()
    grid = []
    for i in range(rings):
        a = math.tau * i / rings
        ring = []
        for j in range(sides):
            b = math.tau * j / sides
            r = minor * (1 + wobble * noise.noise(Vector((math.cos(a) * 3, math.sin(a) * 3,
                                                            b + seed))))
            ring.append(bm.verts.new(((major + r * math.cos(b)) * math.cos(a),
                                      (major + r * math.cos(b)) * math.sin(a), r * math.sin(b))))
        grid.append(ring)
    for i in range(rings):
        for j in range(sides):
            bm.faces.new((grid[i][j], grid[(i + 1) % rings][j],
                          grid[(i + 1) % rings][(j + 1) % sides], grid[i][(j + 1) % sides]))
    return bm


def cereal():
    base, dark = linear("#C99A55"), linear("#8F5F2C")
    return finish("Cereal", torus(.25, .13, wobble=.5), material("Bread", .9),
                  lambda p, n: base.lerp(dark, min(1, max(0, .4 + noise.noise(p * 14)))), 80)


def sweep(path, radius, sides, inner=0.0, cut=0.0):
    """Tubo a lo largo de un camino en el plano XY."""
    bm = bmesh.new()
    shells = []
    for r, direction in ([(radius, 1), (inner, -1)] if inner else [(radius, 1)]):
        rings = []
        for i, point in enumerate(path):
            before, after = path[max(0, i - 1)], path[min(len(path) - 1, i + 1)]
            along = (after - before).normalized()
            side = Vector((-along.y, along.x, 0))
            rings.append([bm.verts.new(point + side * (r * math.cos(math.tau * j / sides))
                                       + Vector((0, 0, r * math.sin(math.tau * j / sides))))
                          for j in range(sides)])
        for a, b in zip(rings, rings[1:]):
            for j in range(sides):
                bm.faces.new((a[j], b[j], b[(j + 1) % sides], a[(j + 1) % sides]))
        shells.append(rings)
    if inner:
        for end in (0, -1):
            a, b = shells[0][end], shells[1][end]
            for j in range(sides):
                bm.faces.new((a[j], a[(j + 1) % sides], b[(j + 1) % sides], b[j]))
    else:
        bm.faces.new(shells[0][0])
        bm.faces.new(shells[0][-1])
    return bm


def pasta():
    path = [Vector((math.sin(a) * 1.0, 1 - math.cos(a), 0)) * .75
            for a in [(-.95 + 1.9 * i / 11) for i in range(12)]]
    color = linear("#D8B25E")
    return finish("Pasta", sweep(path, .26, 16, .17), material("Pasta", .5),
                  lambda p, n: color * (1 + .12 * noise.noise(p * 5)), 50)


def bottle_cap():
    """Tapita corona dada vuelta a medias, sin marca."""
    bm = bmesh.new()
    count = 84
    rings = []
    for radius, height, ruffle in ((.0, .22, 0), (.40, .22, 0), (.50, .19, 0), (.56, .10, .03),
                                   (.62, .0, .05), (.60, .0, .05), (.53, .10, .02),
                                   (.47, .16, 0), (.0, .19, 0)):
        ring = []
        if radius == 0:
            ring = [bm.verts.new((0, 0, height))]
        else:
            for i in range(count):
                a = math.tau * i / count
                r = radius + ruffle * math.cos(21 * a)
                ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), height)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for i in range(count):
            j = (i + 1) % count
            quad = [a[i % len(a)], a[j % len(a)], b[j % len(b)], b[i % len(b)]]
            bm.faces.new(list(dict.fromkeys(quad)))
    sage, steel = linear("#7F9187"), linear("#B9BCBE")

    def paint(p, n):
        worn = noise.noise(p * 7) > .25 and math.hypot(p.x, p.y) > .46
        return steel if n.z < 0 or worn else sage
    return finish("BottleCap", bm, material("PaintedTin", .35, .4), paint, 35)


def toothpick():
    path = [Vector((x, 0, 0)) for x in (-1.3, -1.05, 1.05, 1.3)]
    bm = sweep(path, .045, 8)
    for v in bm.verts:
        if abs(v.co.x) > 1.2:
            v.co.y *= .15
            v.co.z *= .15
    color = linear("#D8BC8E")
    return finish("Toothpick", bm, material("RawWood", .7),
                  lambda p, n: color * (1 + .15 * noise.noise(Vector((p.x * 2, p.y * 40, p.z * 40)))))


def crayon():
    bm = bmesh.new()
    profile = [(-1.8, .0), (-1.8, .16), (-1.76, .18), (1.15, .18), (1.2, .165), (1.35, .165),
               (1.72, .06), (1.75, .0)]
    rings = [[bm.verts.new((x, r * math.cos(math.tau * i / 20), r * math.sin(math.tau * i / 20)))
              for i in range(20)] if r else [bm.verts.new((x, 0, 0))] for x, r in profile]
    for a, b in zip(rings, rings[1:]):
        for i in range(20):
            j = (i + 1) % 20
            quad = [a[i % len(a)], a[j % len(a)], b[j % len(b)], b[i % len(b)]]
            bm.faces.new(list(dict.fromkeys(quad)))
    # La envoltura necesita cortes para que las bandas de color queden nítidas.
    for x in (-1.53, -1.5, -1.42, -1.39, .79, .82, .9, .93):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                               plane_co=(x, 0, 0), plane_no=(1, 0, 0))
    wax, paper, ink = linear("#9A6A5C"), linear("#B58D7E"), linear("#3A3432")

    def paint(p, n):
        if p.x > 1.16 or p.x < -1.77:
            return wax
        return ink if -1.51 < p.x < -1.41 or .81 < p.x < .91 else paper
    return finish("Crayon", bm, material("Wax", .55), paint, 40)


def clothespin():
    wood, steel = linear("#C9A878"), linear("#A3A8AB")
    pieces = []
    for side in (-1, 1):
        bm = bmesh.new()
        outline = [(-1.45, .02), (-1.45, .16), (-1.2, .2), (.2, .24), (1.45, .34), (1.45, .22),
                   (.35, .05), (.25, .09), (.12, .05), (-.7, .02), (-.8, .06), (-.95, .02)]
        lower = [bm.verts.new((x, y * side, 0)) for x, y in outline]
        upper = [bm.verts.new((x, y * side, .4)) for x, y in outline]
        bm.faces.new(lower)
        bm.faces.new(upper)
        for i in range(len(outline)):
            j = (i + 1) % len(outline)
            bm.faces.new((lower[i], lower[j], upper[j], upper[i]))
        pieces.append(finish("Half", bm, material("RawWood", .7), lambda p, n: wood * (
            1 + .2 * noise.noise(Vector((p.x * 1.5, p.y * 25, p.z * 25)))), 40, .02))
    for level in (.12, .2, .28):
        bm = torus(.16, .035, 18, 6)
        ring = finish("Coil", bm, material("Steel", .3, 1.0), lambda p, n: steel, 80)
        ring.data.transform(Matrix.Translation((.24, 0, level - .035)))
        pieces.append(ring)
    for ob in pieces:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = ob.data.name = "Clothespin"
    ob.select_set(False)
    return ob


def rim_stick(name, seed):
    """Listón del borde: 7,9 de largo, 0,9 de ancho y 1,2 de alto, con puntas gastadas."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((7.9, .9, 1.2, 1)), verts=bm.verts)
    ob = finish(name, bm, material("RimWood", .45), lambda p, n: Vector((1, 1, 1)), 40, .16)
    offset = Vector((seed * 5.7, 0, 0))
    mesh = ob.data
    for vertex in mesh.vertices:
        vertex.co += Vector((0, noise.noise(vertex.co * .6 + offset) * .03,
                             noise.noise(vertex.co * .5 + offset) * .03))
    # UV en unidades del mundo: la veta corre por U.
    uv = mesh.uv_layers.new(name="UVMap")
    for polygon in mesh.polygons:
        n = polygon.normal
        for loop in polygon.loop_indices:
            p = mesh.vertices[mesh.loops[loop].vertex_index].co
            across = p.y if abs(n.z) > .7 else p.z if abs(n.y) > .5 else p.y + p.z
            uv.data[loop].uv = ((p.x + seed * 9.3) / 24, (across + seed * 3.1) / 24)
    return ob


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    objects = [crumb("CrumbA", 1), crumb("CrumbB", 2), crumb("CrumbC", 3), cereal(), pasta(),
               bottle_cap(), toothpick(), crayon(), clothespin(), rim_stick("RimA", 1),
               rim_stick("RimB", 2)]
    for ob in objects:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "props.glb"), export_format="GLB",
                              use_selection=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    render = option("--render", "")
    if render:
        preview(objects, os.path.abspath(render))


def preview(objects, path):
    for i, ob in enumerate(objects[:9]):
        ob.location = ((i % 3) * 3.6 - 3.6, (i // 3) * -1.8 + 1.6, 0)
    for i, ob in enumerate(objects[9:]):
        ob.location = (-4 + i * 8.1, 3.2, 0)
    bpy.ops.mesh.primitive_plane_add(size=60)
    bpy.ops.object.light_add(type="SUN", rotation=(.7, .5, 0))
    bpy.context.object.data.energy = 3
    world = bpy.data.worlds.new("W")
    bpy.context.scene.world = world
    world.color = (.4, .4, .42)
    bpy.ops.object.camera_add(location=(0, -11, 8.5), rotation=(math.radians(52), 0, 0))
    scene = bpy.context.scene
    scene.camera = bpy.context.object
    scene.camera.data.lens = 48
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = 1400, 900
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


main()
