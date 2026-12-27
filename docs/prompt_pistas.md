Actúa como un Environment Artist y Technical Artist senior especializado en Blender (usando mcp-for-blender si está disponible para automatizar) y Godot 4.x (GDScript). Necesito que diseñes un flujo de trabajo completo, paso a paso y técnicamente detallado, para crear e integrar un escenario realista de una pista de carreras improvisada en una cocina con rampas y saltos (pensado para autos tipo die-cast en miniatura, estilo Micro Machines / Hot Wheels).



Parámetros del escenario:



Tipo de ambiente: Pista de carreras improvisada en la cocina (sobre mesada/encimera, con tramos modulares, rampas de lanzamiento, huecos de salto sobre objetos cotidianos y zonas de aterrizaje).



Escala: Miniatura 1:64 (todo el entorno de la cocina debe verse gigantesco alrededor de la pista para vender la ilusión de tamaño real).



Hora del día / Clima: Luz de interior natural entrando por una ventana lateral (mañana/tarde) combinada con luces cálidas bajo la alacena.



Plataforma objetivo: PC (optimizado sin perder realismo visual).



Divide tu respuesta en las siguientes secciones:



En Blender (Blockout, Rampas, Saltos y Composición):



Dimensiones exactas en metros y cómo estructurar la escena en colecciones limpias: tramos planos, rampas de despegue (ángulos recomendados, radios de curvatura para evitar golpes secos), huecos de salto (ej. sobre una tabla de cortar, un trapo o entre dos sectores de la mesada), rampas de recepción y protecciones laterales.



Cómo evitar enganches en las uniones de rampa (biseles de transición, snapping, espesor del plástico) y qué detalles geométricos venden la escala de miniatura (hero props gigantes como taza, tostadora, frascos, azulejos con juntas).



Optimización de topología y colisiones (-col / -colonly o mallas de colisión simplificadas y continuas en las rampas para que la física de los autos no rebote de forma errática).



En Blender (Materiales PBR, Texturas y Micro-imperfecciones):



Configuración de nodos Principled BSDF para los 4 materiales principales: mesada (granito, mármol o madera barnizada), azulejos/cerámica, acero inoxidable (electrodomésticos/canilla) y plástico de la pista/rampas (con ligero brillo y marcas de derrape/rodadura en las zonas de aterrizaje).



Cómo romper la repetición y dar vida a la cocina: marcas de frenado/desgaste en el labio de la rampa, rayones en la recepción, leves variaciones de Roughness en la mesada y Coat Weight en los azulejos.



Checklist de exportación en formato .glb / .gltf (escala aplicada, normales orientadas, pivotes en su lugar y texturas empaquetadas).



En Godot 4 (Iluminación, Atmósfera y Post-Procesado):



Configuración del WorldEnvironment: HDRI de cocina/interior, Tonemapper (AgX o ACES), Glow/Bloom sutil para los reflejos en el acero inoxidable y la cerámica, y ajuste de exposición.



Esquema de iluminación realista (DirectionalLight3D entrando como luz de ventana con sombras suaves, OmniLight3D / SpotLight3D cálidas bajo alacenas, y elección entre SDFGI, VoxelGI o LightmapGI).



Truco de cámara macro para reforzar el efecto miniatura: configuración de Camera3D (FOV, Near/Far), Depth of Field (DOF) en CameraAttributesPractical, encuadre lateral en los saltos y ReflectionProbe para integrar autos y rampas.



Código GDScript para Godot 4 (Vida, Saltos y Atmósfera del Escenario):



Un script limpio en GDScript para un Node3D que añada dinamismo al escenario: variación sutil de luz de ventana, un Area3D en el labio de las rampas para detectar saltos (tiempo en el aire / cámara dinámica opcional) y un modo de recorrido o inspección sobre el trazado.



Restricciones:



Sé específico con los nombres de los parámetros y nodos en inglés (como aparecen en la interfaz de Blender 5.3 y Godot 4.7).



Si incluyes código Python de Blender (bpy) para generar el blockout de la cocina, las rampas/saltos o los materiales base vía MCP, hazlo modular, limpio y comentado.

