# Toybolt: registro de origen del arte

Cumple el paso 4 de la sección 11 de la [dirección visual](direccion-visual.md). Sirve para declarar el uso de IA en Steam.

| Recurso | Fecha | Herramienta | Pedido | Licencia | Cambios |
|---|---|---|---|---|---|
| Auto "coupe" (`client/assets/vehicles/coupe/`) | 27/12/2026 | Script `art/vehicles/build_coupe.py`, escrito con Claude Code (IA) y ejecutado en Blender 5.3.1 | Auto genérico de metal a escala, con franjas y alerón, sin marcas ni modelos reales | Propia; sin recursos de terceros | Forma de los guardabarros y color de las uniones, corregidos tras revisarlo en el juego |
| Objetos chicos de Cocina (`client/assets/kitchen/props/`) | 27/12/2026 | Script `art/kitchen/build_props.py`, escrito con Claude Code (IA) y ejecutado en Blender 5.3.1 | Migas, cereal, fideo, tapita, broche, escarbadientes, crayón y listones, sin marcas | Propia; sin recursos de terceros | Envoltura del crayón y forma de las migas |
| Texturas de Cocina (`client/assets/kitchen/textures/`) | 27/12/2026 | Script `art/kitchen/build_textures.py`, escrito con Claude Code (IA) y ejecutado en Blender 5.3.1 | Piso, madera, papel, acero, pared, cerámica, piedra, tela y superficie pintada, calculadas por código | Propia; sin fotos ni recursos de terceros | Manchas y repeticiones demasiado visibles |

No se usaron generadores de imágenes o modelos 3D ni bibliotecas de recursos. Falta que una persona revise que el auto no se parezca a un producto reconocible (sección 11, paso 3).
