# Toybolt: registro de origen del arte

Cumple el paso 4 de la sección 11 de la [dirección visual](direccion-visual.md). Sirve para declarar el uso de IA en Steam.

| Recurso | Fecha | Herramienta | Pedido | Licencia | Cambios |
|---|---|---|---|---|---|
| Auto "hatch" (`client/assets/vehicles/hatch/`) | 27/12/2026 | Script `art/vehicles/build_hatch.py`, escrito con Claude Code (IA) y ejecutado en Blender 5.3.1 | Miniatura 1:64 de metal, "parecida a un Fiat Spazio", a pedido del responsable del proyecto. Texto completo en [prompt_autos.md](prompt_autos.md) | Propia; sin recursos de terceros | Sin marcas, logotipos ni nombres reales; patente y textos inventados. Tras la primera versión se cambiaron trompa, faros, techo, portón, ventanillas, luces, paragolpes y llantas para alejarla del modelo nombrado. Reemplaza al auto "coupe" del mismo día |
| Objetos chicos de Cocina (`client/assets/kitchen/props/`) | 27/12/2026 | Script `art/kitchen/build_props.py`, escrito con Claude Code (IA) y ejecutado en Blender 5.3.1 | Migas, cereal, fideo, tapita, broche, escarbadientes, crayón y listones, sin marcas | Propia; sin recursos de terceros | Envoltura del crayón y forma de las migas |
| Texturas de Cocina (`client/assets/kitchen/textures/`) | 27/12/2026 | Script `art/kitchen/build_textures.py`, escrito con Claude Code (IA) y ejecutado en Blender 5.3.1 | Piso, madera, papel, acero, pared, cerámica, piedra, tela y superficie pintada, calculadas por código | Propia; sin fotos ni recursos de terceros | Manchas y repeticiones demasiado visibles |

No se usaron generadores de imágenes o modelos 3D ni bibliotecas de recursos. Falta que una persona revise que el auto no se parezca a un producto reconocible (sección 11, paso 3). El primer pedido del auto "hatch" nombró un vehículo real, contra el paso 1 de esa sección; por eso se rediseñó y su revisión importa más.
