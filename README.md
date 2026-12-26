# Toybolt

Juego de carreras con combate entre vehículos en miniatura. Las especificaciones están en `docs/`.

## Requisitos

- Godot 4.7.2 estable (versión estándar, sin .NET).
- Git LFS para los archivos de arte y audio.
- PowerShell 5.1 o posterior para `tools/check.ps1`.

## Abrir

En el administrador de proyectos de Godot, importar `client/project.godot`.

## Probar

```powershell
tools/check.ps1 -Godot "ruta/al/ejecutable_console.exe"
```

Importa el proyecto, corre las pruebas y simula una carrera. La ruta también puede definirse en la variable `GODOT`.

## Carrera headless

Requiere haber importado el proyecto (`godot --headless --path client --import`).

```powershell
godot --headless --no-header --path client res://server/server_main.tscn -- --seed=1 --participants=8 --ticks=14400
```

Con `--realtime` avanza a 60 pasos por segundo. Imprime una línea JSON; el código de salida es 0 al terminar y 2 si un argumento no es válido.
