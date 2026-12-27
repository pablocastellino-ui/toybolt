"""Piezas comunes de las naves espaciales de juguete: toberas, bases de flotación, luces de
navegación, cabinas y texturas. Las usan build_interceptor.py, build_shuttle.py, build_saucer.py y
build_freighter.py; cada uno define su forma, sus uniones y su decoración.

Ejes de Blender: X derecha, Y frente, Z arriba. El origen es el centro de la nave.
La pieza "Glow" reúne lo que brilla (bocas de tobera y bases): el juego le pone su material.
Opciones tras "--": las de toy_kit.py.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

from toy_kit import (AMBER, BODY, CHROME, GLASS, INTERIOR, STEEL, TAILLIGHT, TRIM, WELL, box, color,
                     join, new_object)
from plane_kit import FRAME, POD, SPINNER, Paint, revolve, sweep

GLOW = 25


def upright(ob, at=(0, 0, 0)):
    """Pasa un cuerpo girado sobre Y a girar sobre Z, y lo lleva a su lugar."""
    ob.data.transform(Matrix.Translation(at) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    return ob


def nozzle(at, radius, depth, segments=24):
    """Tobera hacia atrás: campana de acero, garganta oscura y boca que brilla.
    at es el centro de la boca. Devuelve (piezas de la carrocería, brillo)."""
    x, y, z = at
    r = radius
    bell = revolve("Nozzle", [(r * .78, depth), (r * .88, depth * .6), (r, .03), (r * .96, 0),
                              (r * .80, 0), (r * .66, depth * .35)], STEEL, (x, y, z), segments)
    throat = revolve("Throat", [(r * .66, depth * .35), (r * .5, depth * .55), (0, depth * .55)],
                     WELL, (x, y, z), segments)
    ring = sweep("Band", [(x + r * .93 * math.cos(a), y + depth * .34, z + r * .93 * math.sin(a))
                          for a in np.linspace(0, math.tau, segments, endpoint=False)],
                 r * .09, CHROME, 6, closed=True)
    glow = revolve("Flame", [(r * .72, depth * .2), (r * .45, depth * .12), (0, depth * .1)], GLOW,
                   (x, y, z), segments)
    return [bell, throat, ring], glow


def pad(at, radius, segments=24):
    """Base de flotación bajo la nave: aro de acero y disco que brilla. at: centro, en la panza."""
    r = radius
    rim = upright(revolve("Pad", [(r * 1.08, .09), (r * 1.14, .0), (r, -.05), (r * .76, -.04),
                                  (r * .70, .03)], STEEL, segments=segments), at)
    glow = upright(revolve("Lens", [(r * .73, -.005), (r * .5, -.03), (0, -.04)], GLOW,
                           segments=segments), at)
    return [rim], glow


def nav_light(at, side, radius=.075, long=2.0):
    """Luz de navegación: roja a la izquierda y verde a la derecha."""
    x, y, z = at
    r = radius
    part = TAILLIGHT if side < 0 else AMBER
    lamp = revolve("Lamp", [(0, -r * long), (r * .6, -r * long * .8), (r, -r * .5), (r, r * .5),
                            (r * .6, r * long * .8), (0, r * long)], part, (x, y, z), 12)
    return lamp


def canopy(table, count=14):
    """Burbuja sobre un habitáculo. table: (y, medio ancho, z de la base, z del techo).
    Devuelve (sección(y), vidrio)."""
    def section(y, grow=0.0):
        w, base, top = (float(np.interp(y, table[:, 0], table[:, k])) for k in (1, 2, 3))
        points = []
        for i in range(count + 1):
            a = math.pi * i / count
            c, s = math.cos(a), math.sin(a)
            points.append(((w + grow) * math.copysign(abs(c) ** .8, c), y,
                           base + (top - base + grow) * s ** .85))
        return points

    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in section(float(y))]
             for y in np.linspace(table[0, 0], table[-1, 0], 18)]
    for a, b in zip(rings, rings[1:]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    return section, new_object("Glass", bm, GLASS)


def canopy_frame(table, section, arches, radius=.028):
    """Zócalo y arcos de la burbuja."""
    ys = np.linspace(table[0, 0], table[-1, 0], 16)
    rail = [section(float(y))[0] for y in ys] + [section(float(y))[-1] for y in ys[::-1]]
    objects = [sweep("Sill", rail, radius, FRAME, 8, closed=True)]
    return objects + [sweep("Arch", section(y, .004), radius * .9, FRAME, 8) for y in arches]


def pilot_bay(y, z):
    """Butaca y tablero que se ven a través del vidrio."""
    return [box("Seat", (0, y - .08, z), (.24, .24, .08), TRIM, .025, 0, 1),
            box("Back", (0, y - .22, z + .12), (.22, .07, .24), TRIM, .03, .18, 1),
            box("Panel", (0, y + .30, z + .06), (.28, .09, .12), INTERIOR, .02, -.3, 1)]


class ShipPaint(Paint):
    """Capas de una nave sobre las de un avión."""

    def ship(self, spots):
        """Piezas comunes, luces, brillo, uso leve y suciedad."""
        x, fill = self.x, self.fill
        self.common(9.0, 9.0)
        fill((self.part == TAILLIGHT), "#D0121B", .1, 0, 1.0)
        fill((self.part == AMBER), "#17B35E", .1, 0, 1.0)
        fill(self.part == GLOW, "#FFD9A0", .2)
        self.polished(self.of(SPINNER))
        return self.finish(spots)


def glow(pieces):
    return join(pieces, "Glow")
