Actúa como un Technical Artist senior especializado en Blender y Godot 4. Necesito que diseñes un flujo de trabajo completo, paso a paso y técnicamente detallado, para crear e integrar un auto tipo die-cast realista en miniatura (escala 1:64, estilo Hot Wheels premium / Mini GT / Tomica Limited Vintage).

El resultado final debe sentirse indiscutiblemente como un objeto físico pequeño sobre una superficie real, no como un auto real encogido.

Divide tu respuesta en las siguientes secciones:

En Blender (Modelado y Topología para escala 1:64):

Dimensiones exactas recomendadas en metros para trabajar en Blender (o si conviene escalarlo en Godot).

Qué detalles exagerar sutilmente para que el ojo lea "miniatura" (grosor de pintura, separación de paneles o panel lines, remaches en el chasis inferior, ejes de alambre metálico, uniones de moldes sutiles).

Recomendaciones para las ruedas (goma con banda de rodadura simple vs. plástico duro brillante) y los cristales (plástico grueso con ligero índice de refracción).

En Blender (Materiales PBR y Texturas):

Configuración de nodos Principled BSDF para la pintura metálica tipo die-cast (uso de Coat Weight, Metallic, Roughness y cómo simular el metal flake sutil sin que parezca un auto escala 1:1).

Cómo añadir micro-imperfecciones realistas: huellas dactilares muy tenues en los cristales, polvo mínimo en las hendiduras y ligeras variaciones de rugosidad en la laca.

Checklist de exportación en formato .glb / .gltf (modificadores, normales, pivote, ejes).

En Godot 4 (Escena, Iluminación y Shaders):

Configuración del WorldEnvironment (HDRI, Tonemapper ACES o AgX, Glow/Bloom sutil para los reflejos en el metal).

Truco de cámara para lograr el efecto miniatura: configuración de Camera3D (FOV, Near/Far), y cómo ajustar el Depth of Field (DOF) en CameraAttributesPractical para simular una lente macro real.

Ajustes de sombras (DirectionalLight3D / OmniLight3D) y ReflectionProbe o SDFGI para que los reflejos sobre la carrocería sean nítidos pero coherentes con una habitación real.

Código GDScript (Opcional pero recomendado):

Un script limpio para un Node3D que permita inspeccionar el auto tipo vitrina (órbita suave con el mouse, zoom limitado y un leve balanceo de cámara) o alternar entre distintas luces de estudio.

Restricciones:

Sé específico con los nombres de los parámetros y nodos en inglés (como aparecen en la interfaz de Blender 5.3 y Godot 4.7).

Si vas a dar código de Blender Python (bpy) para automatizar algún paso repetitivo (como el material base o la exportación), hazlo limpio y comentado.

El modelo específico es parecido a un Ford Mustang GT, así que adapta las proporciones y el acabado de pintura a ese estilo.
