"""Pasa el .glb de un auto de las unidades del juego a la escala die-cast de 1 m de largo.

Los build_*.py de los autos llaman a finish() al terminar. También se puede usar desde un
Blender abierto: convert(origen, carpeta, nombre, rueda).

Resultado: origen en el centro, a nivel del suelo; Body, Glass y Wheel_FL/FR/RL/RR con el pivote
en el centro de cada rueda; pintura metalizada con ORM de 2048 (R oclusión, G rugosidad,
B metálico) y barniz limitado a la chapa pintada. El juego lo devuelve a sus unidades en
client/presentation/car_model.gd.
"""
import math
import os

import bpy
import numpy as np
from mathutils import Matrix, Vector

LENGTH = 1.0
GROUND = -1.15       # Suelo en las unidades del juego.
METALLIC = .85
ROUGHNESS = (.18, .25)
COAT_ROUGHNESS = .03
WHEELS = {"FL": (-1, 1), "FR": (1, 1), "RL": (-1, -1), "RR": (1, -1)}


def _pixels(path):
    image = bpy.data.images.load(path)
    image.colorspace_settings.name = "Non-Color"
    size = image.size[0]
    values = np.empty(size * size * 4, np.float32)
    image.pixels.foreach_get(values)
    bpy.data.images.remove(image)
    return values.reshape(size, size, 4)[..., :3]


def _image(name, channels, space="Non-Color"):
    size = channels.shape[0]
    old = bpy.data.images.get(name)
    if old:
        bpy.data.images.remove(old)
    image = bpy.data.images.new(name, size, size, alpha=False)
    image.colorspace_settings.name = space
    values = np.ones((size, size, 4), np.float32)
    values[..., :3] = np.clip(channels, 0, 1)
    image.pixels.foreach_set(values.ravel())
    image.update()
    image.pack()
    return image


def _maps(folder, name, paint):
    """Compone los mapas finales: el glTF no admite la mezcla por máscara del juego."""
    albedo, orm, normal, mask = (_pixels(os.path.join(folder, "%s_%s.png" % (name, kind)))
                                 for kind in ("albedo", "orm", "normal", "mask"))
    painted, stripe, coat = mask[..., 0], mask[..., 1], mask[..., 2]
    code = np.array([int(paint[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)
    cream = np.array([0xF6, 0xEF, 0xE0], np.float32) / 255
    k, s = painted[..., None], stripe[..., None]
    albedo = albedo * (1 - k) + (code * (1 - s) + cream * s) * k
    solid = painted > .9
    low, high = np.percentile(orm[..., 1][solid], (5, 95))
    span = np.clip((orm[..., 1] - low) / max(high - low, 1e-4), 0, 1)
    rough = ROUGHNESS[0] + (ROUGHNESS[1] - ROUGHNESS[0]) * span
    orm[..., 1] = orm[..., 1] * (1 - painted) + rough * painted
    # La franja impresa es tinta: no lleva metal.
    metal = painted * (1 - stripe)
    orm[..., 2] = orm[..., 2] * (1 - metal) + METALLIC * metal
    # El exportador descarta la rugosidad del barniz si no viene de una textura.
    coat = np.stack([coat, np.full_like(coat, COAT_ROUGHNESS), np.zeros_like(coat)], -1)
    return (_image("diecast_albedo", albedo, "sRGB"), _image("diecast_orm", orm),
            _image("diecast_normal", normal), _image("diecast_coat", coat))


def _occlusion_group():
    group = bpy.data.node_groups.get("glTF Material Output")
    if group is None:
        group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        group.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
        group.nodes.new("NodeGroupInput")
    return group


def _material(name, images=None):
    old = bpy.data.materials.get(name)
    if old:
        bpy.data.materials.remove(old)
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    material.use_backface_culling = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    if images is None:
        shader.inputs["Base Color"].default_value = (.30, .36, .38, 1)
        shader.inputs["Roughness"].default_value = .06
        shader.inputs["Alpha"].default_value = .35
        material.surface_render_method = "BLENDED"
        return material
    textures = []
    for image in images:
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        textures.append(node.outputs["Color"])
    albedo, orm, normal, coat = textures
    links.new(albedo, shader.inputs["Base Color"])
    split = nodes.new("ShaderNodeSeparateColor")
    links.new(orm, split.inputs[0])
    links.new(split.outputs[1], shader.inputs["Roughness"])
    links.new(split.outputs[2], shader.inputs["Metallic"])
    occlusion = nodes.new("ShaderNodeGroup")
    occlusion.node_tree = _occlusion_group()
    links.new(split.outputs[0], occlusion.inputs["Occlusion"])
    bend = nodes.new("ShaderNodeNormalMap")
    links.new(normal, bend.inputs["Color"])
    links.new(bend.outputs[0], shader.inputs["Normal"])
    clear = nodes.new("ShaderNodeSeparateColor")
    links.new(coat, clear.inputs[0])
    links.new(clear.outputs[0], shader.inputs["Coat Weight"])
    links.new(clear.outputs[1], shader.inputs["Coat Roughness"])
    return material


def _bounds(objects):
    points = [ob.matrix_world @ v.co for ob in objects for v in ob.data.vertices]
    return [(min(p[i] for p in points), max(p[i] for p in points)) for i in range(3)]


def convert(source, folder, name, wheel, paint="#AD0D13"):
    """wheel: centro de la rueda derecha delantera, en unidades del juego y ejes de Blender."""
    scene = bpy.data.scenes.new("Diecast_" + name)
    window = bpy.context.window or bpy.context.window_manager.windows[0]
    window.scene = scene
    bpy.ops.import_scene.gltf(filepath=source)
    parts = {ob.name.split(".")[0]: ob for ob in scene.objects if ob.type == "MESH"}
    if "Wheel" in parts:  # Si no, ya está convertido y solo se rehacen los materiales.
        body, glass, base = parts["Body"], parts["Glass"], parts["Wheel"]
        size = _bounds([body])
        factor = LENGTH / (size[1][1] - size[1][0])
        for ob in (body, glass):
            ob.data.transform(ob.matrix_world)
            ob.matrix_world = Matrix()
            ob.data.transform(Matrix.Scale(factor, 4) @ Matrix.Translation((0, 0, -GROUND)))
        base.data.transform(Matrix.Scale(factor, 4) @ base.matrix_world)
        left = base.data.copy()
        left.transform(Matrix.Rotation(math.pi, 4, "Z"))
        for tag, (side, end) in WHEELS.items():
            ob = bpy.data.objects.new("Wheel_" + tag, base.data if side > 0 else left)
            ob.location = Vector((side * wheel[0], end * wheel[1], wheel[2] - GROUND)) * factor
            scene.collection.objects.link(ob)
            parts[ob.name.split(".")[0]] = ob
        bpy.data.objects.remove(parts.pop("Wheel"))
    images = _maps(folder, name, paint)
    clear = _material("Glass")
    opaque, lamp = _material("Opaque", images), _material("Lamp", images)
    done = set()
    bpy.ops.object.select_all(action="DESELECT")
    for key, ob in parts.items():
        # El modelado, u otro auto, puede ocupar el nombre: el nodo del .glb debe llamarse así.
        other = bpy.data.objects.get(key)
        if other and other != ob:
            other.name = "source_" + key
        ob.name = key
        ob.select_set(True)
        if ob.data in done:
            continue
        done.add(ob.data)
        ob.data.name = key
        if key == "Body":
            ob.data.materials[0], ob.data.materials[1] = opaque, lamp
        else:
            ob.data.materials[0] = clear if key == "Glass" else opaque
    bpy.context.view_layer.objects.active = parts["Body"]
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(filepath=os.path.join(folder, name + ".glb"), export_format="GLB",
                              use_selection=True, use_active_scene=True,
                              export_yup=True, export_normals=True, export_tangents=True,
                              export_materials="EXPORT",
                              export_animations=False)
    print("die-cast:", name, [[round(v, 4) for v in axis] for axis in _bounds(parts.values())])
    # Libera los nombres, para convertir otro auto en la misma sesión.
    for block in [*parts.values(), *done, clear, opaque, lamp, *images]:
        block.name = name + "_" + block.name
    return parts


def finish(name, wheel_x, axle_y, axle_z):
    """Último paso de un build_*.py: convierte el .glb que acaba de exportar toy_kit."""
    import toy_kit
    convert(os.path.join(toy_kit.OUT, name + ".glb"), toy_kit.OUT, name,
            (wheel_x, axle_y, axle_z))
