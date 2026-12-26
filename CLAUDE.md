# Toybolt

Juego de carreras con combate entre vehículos en miniatura, para Steam y Epic Games Store.

- Qué hace el juego: `docs/especificacion-funcional.md` (requisitos `RF-xx`).
- Cómo se construye: `docs/especificacion-tecnica.md` (decisiones `DT-xx`).
- Cómo se ve: `docs/direccion-visual.md` (paleta, materiales y referencias).

Si un cambio modifica un requisito o una decisión, actualizar el documento correspondiente en la misma tarea.

## Orquestación

La sesión principal coordina: habla con el usuario, decide la arquitectura, divide el trabajo, delega y revisa. El usuario autorizó delegar en estos agentes sin pedirlo cada vez:

| Agente | Modelo | Delegar |
|---|---|---|
| `Explore` | Haiku | Búsquedas que recorren varios archivos |
| `implementer` | Sonnet | Cambios de código con alcance y criterio de aceptación claros |

La sesión principal hace directamente lo que resuelve en pocos pasos: leer un archivo conocido, un cambio de pocas líneas o editar documentación.

### Reglas

1. Los agentes no ven esta conversación. Cada encargo incluye objetivo, archivos, requisitos `RF`/`DT`, límites, criterio de aceptación y comprobaciones.
2. Si falta ubicar código, usar primero `Explore` y pasar las rutas encontradas a `implementer`.
3. Las búsquedas independientes pueden ir en paralelo. Dos `implementer` a la vez solo si no tocan los mismos archivos.
4. No indicar `model` al invocarlos: reemplazaría al definido en el agente.
5. El informe de un agente no es prueba. Revisar los cambios y las comprobaciones antes de dar la tarea por terminada.
6. Para corregir un trabajo, continuar con el mismo agente mediante `SendMessage`, porque conserva su contexto.
7. Si `implementer` se bloquea, la sesión principal diagnostica y redefine el encargo.
