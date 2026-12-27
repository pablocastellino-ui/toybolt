@echo off
rem Mide una carrera fija en las tres calidades y deja el resultado en medicion.txt.
cd /d "%~dp0"
echo Midiendo. Se abrira el juego tres veces; no uses el equipo.
type nul > medicion.txt
for %%q in (low medium high) do "%~dp0Toybolt.exe" -- --bench --quality=%%q --seconds=14 >> medicion.txt 2>&1
findstr /c:"frame_ms" medicion.txt
echo Listo: medicion.txt
pause
