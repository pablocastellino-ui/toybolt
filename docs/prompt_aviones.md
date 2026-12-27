Actúa como un Technical Artist senior especializado en Blender (usando mcp-for-blender si está disponible para automatizar) y Godot 4.7 GDScript. Necesito que diseñes un flujo de trabajo completo, paso a paso y técnicamente detallado, para crear e integrar un avión tipo die-cast realista en miniatura (escala 1:400 / 1:200 para aviones comerciales o 1:72 para cazas militares, estilo GeminiJets / Herpa / Corgi).

El resultado final debe sentirse indiscutiblemente como una pieza física de metal pesado y pintado sobre una base o escritorio real, como un avión real encogido.

Divide tu respuesta en las siguientes secciones:

En Blender (Modelado y Topología para miniatura metálica):

Dimensiones exactas recomendadas en metros para trabajar en Blender (o si conviene escalarlo en Godot) y cómo ubicar el pivote (centro de gravedad).

Qué detalles exagerar sutilmente para que el ojo lea "die-cast": grosor de los bordes de fuga en alas y estabilizadores (nunca filos imposibles de fundir en zamak), líneas de unión sutiles entre el fuselaje metálico y las alas insertadas, remaches y panel lines ligeramente más marcados, antenas/tubos Pitot gruesos en proporción, y turbinas con aspas sólidas (sin transparencia excesiva).

Conviene hacer las ventanillas de cabina/pasajeros pintadas/tampografiadas (como en 1:400) o con acrílico transparente grueso.

En Blender (Materiales PBR y Texturas):

Configuración de nodos Principled BSDF para la pintura esmaltada / metálica tipo die-cast (uso de Coat Weight, Metallic, Roughness para dar ese efecto de capa gruesa de pintura sobre metal) y para zonas de aluminio pulido/cromado en la panza o bordes de ataque.

Cómo añadir micro-imperfecciones realistas: leve "piel de naranja" en la laca, micro-rayones mínimos en los bordes de las alas, polvo casi imperceptible en la unión del fuselaje y las alas, y calcas/livery (matrículas, logotipos) con un ligero cambio de Roughness respecto a la pintura base.

Checklist de exportación en formato .glb / .gltf (modificadores aplicados, normales, pivote, ejes, jerarquía limpia para poder rotar hélices o tren si aplica).

En Godot 4 (Escena, Iluminación y Shaders):

Configuración del WorldEnvironment (HDRI de interior/estudio, Tonemapper AgX o ACES, Glow/Bloom sutil para los brillos especulares en el fuselaje metálico y bordes cromados).

Truco de cámara macro para vender el efecto miniatura: configuración de Camera3D (FOV, Near/Far) y ajuste de Depth of Field (DOF) en CameraAttributesPractical.

Iluminación (DirectionalLight3D / OmniLight3D con sombras suaves) y ReflectionProbe o SDFGI para que el reflejo alargado a lo largo del cilindro del fuselaje se vea nítido y realista.

Código GDScript para Godot 4 (Exhibición / Base giratoria):

Un script limpio en GDScript (sin asignaciones innecesarias por frame) para un Node3D que permita inspeccionar el avión tipo vitrina sobre su soporte (órbita suave con mouse/touch, zoom limitado y un leve drift o rotación de exhibición automática opcional).

Restricciones:

Sé específico con los nombres de los parámetros y nodos en inglés (como aparecen en la interfaz de Blender 5.3 y Godot 4.7).

Si vas a dar código de Blender Python (bpy) para ejecutar vía MCP o scripting (por ejemplo, para crear la geometría base, el soporte acrílico/metálico o configurar los materiales), hazlo limpio, modular y comentado.

El modelo debe partir de la base de un avión cessna 150 J y darle algunos toques para alejarlo del parecido. Adapta las proporciones, sin tren de aterrizaje.
