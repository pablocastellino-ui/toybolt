"""Construye el avión "seaplane": malla, UV y texturas del acabado de metal a escala (RF-79, DT-08).

Uso: blender --background --factory-startup --python art/vehicles/build_seaplane.py -- [opciones]
Las opciones (tamaño, carpeta, caché, vista previa) están en toy_kit.py.

Hidroavión bimotor inventado: parte de las proporciones de un bote volador de los años treinta y
cambia el pilón por una cabina alta bajo el ala, las ampollas por ojos de buey, la cola cruciforme
por dos derivas redondas, y suma proa roma con defensa de goma y flotadores gordos en las puntas.
Medidas en unidades del juego: 40 equivalen a 1 m (docs/flujo-aviones.md).
"""
import math
import os
import sys

import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from toy_kit import *  # noqa: E402,F403
from toy_kit import configure  # noqa: E402
from plane_kit import *  # noqa: E402,F403
from plane_kit import run  # noqa: E402

ENGINE_X, ENGINE_Z, HUB_Y = .98, .57, 1.02
# Casco: y, medio ancho, z de la quilla, z de la cubierta, z del pantoque.
HULL = np.array([
    (-1.72, .05, .00, .16, .08), (-1.42, .15, -.16, .17, -.01), (-1.00, .31, -.40, .14, -.16),
    (-.36, .46, -.57, .12, -.30), (.25, .52, -.63, .11, -.34), (.80, .50, -.61, .11, -.31),
    (1.20, .41, -.52, .13, -.23), (1.48, .28, -.38, .15, -.13), (1.64, .12, -.20, .17, -.03)])
BACK, BOW, STEP = -1.72, 1.64, -.40
# Cabina: y, medio ancho, z inferior, z superior, exponente. El frente cae: ahí van los vidrios.
CABIN = np.array([
    (-.62, .10, .04, .25, 2.6), (-.40, .26, .02, .46, 3.6), (-.15, .35, .00, .58, 4.5),
    (.40, .36, .00, .60, 4.5), (.70, .355, .00, .59, 4.5), (.82, .34, .00, .52, 4.2),
    (1.00, .30, .01, .30, 3.6), (1.08, .25, .02, .22, 3.0)])
cabin = superellipse(CABIN, taper=.10, count=16)
PANE = [(.028, .325), (.235, .325), (.215, .50), (.028, .50)]
PANES = [PANE, [(-x, z) for x, z in PANE[::-1]]]
PORTHOLES, PORT_Z, PORT_R = (.04, .29, .54), .33, .078
WINGS = [(x, lead, trail, .63 + .018 * x) for x, lead, trail in (
    (0, .56, -.43), (.55, .56, -.43), (1.20, .53, -.38), (1.65, .50, -.32), (1.90, .47, -.27),
    (2.07, .43, -.21), (2.16, .37, -.15), (2.22, .26, -.06))]
TIP_FROM = 1.90
STAB = [(x, lead, trail, .42) for x, lead, trail in (
    (0, -1.16, -1.69), (.55, -1.19, -1.70), (.90, -1.24, -1.70))]
FIN_X = .90
# Deriva ovalada de cada extremo, en (y, z).
FIN = [(-1.22, .30), (-1.23, .60), (-1.36, .80), (-1.55, .85), (-1.71, .74), (-1.77, .50),
       (-1.72, .26), (-1.56, .14), (-1.36, .16)]
FLOAT_X, FLOAT_Z = 1.88, .19
BOTTOM = 6   # Puntos del fondo en la media sección del casco.


def hull_values(y):
    w, keel, deck, chine = table_profile(HULL, y)
    if y < STEP:  # Redán: detrás del escalón la quilla sube de golpe.
        keel += .115 * float(smooth(-1.65, -.75, y))
    return w, keel, deck, min(max(chine, keel + .02), deck - .04)


def hull(y, inset=0.0):
    """Media sección: quilla plana angosta, fondo en V suave, pantoque vivo y costado redondo."""
    w, keel, deck, chine = hull_values(y)
    w, keel, deck = max(w - inset, .012), keel + inset, deck - inset
    flat = .17 * w
    points = [(0.0, keel)]
    for i in range(BOTTOM):
        t = i / (BOTTOM - 1)
        points.append((flat + (w - flat) * t, keel + (chine - keel) * t ** 1.35))
    edge = chine + .022
    points.append((w + .014 * min(w * 6, 1), edge))
    for i in range(1, 9):
        a = math.pi / 2 * i / 8
        points.append((0.0 if i == 8 else w * max(math.cos(a), 0) ** (2 / 3.2),
                       edge + max(deck - edge, .01) * math.sin(a) ** (2 / 3.2)))
    return points


def side_x(section, y, z):
    """Medio ancho de una sección a la altura z."""
    points = section(y)
    widest = max(range(len(points)), key=lambda i: points[i][0])
    upper = points[widest:]
    return float(np.interp(z, [p[1] for p in upper], [p[0] for p in upper]))


def build_hull():
    ob = fuselage(hull, BACK, BOW, spacing=.098, extra=(STEP - .004, STEP + .004), round_front=.05)
    ob.data.set_sharp_from_angle(angle=math.radians(38))
    shell = Shell(ob)
    shell.socket(hull_values(0)[1])
    return shell.finish()


def build_cabin():
    ob = fuselage(cabin, -.62, 1.08, spacing=.085, part=POD, name="Cabin")
    shell = Shell(ob)
    inner = [cabin(float(y), .04) for y in np.arange(-.34, 1.01, .075)]
    ys = np.arange(-.34, 1.01, .075)
    shell.cut(loft("Cavity", [(float(y), half) for y, half in zip(ys, inner)], INTERIOR))
    for pane in PANES:
        shell.cut(prism("Cut", pane, "Y", .60, 1.30, TRIM, .045))
    for y in PORTHOLES:
        shell.cut(tube("Cut", (0, y, PORT_Z), PORT_R, 1.0, TRIM, "X", 16, .0001))
    return shell.finish()


def build_glass():
    """El mismo volumen de la cabina, metido por detrás de la chapa."""
    ys = np.arange(-.20, 1.05, .0625)
    glass = loft("Glass", [(float(y), cabin(float(y), .022)) for y in ys], GLASS)
    return keep_faces(glass, lambda c, n: c.z > .19 and abs(n.y) < .98
                      and not (n.z > .85 and c.y < .66))


def build_wing():
    return wing(WINGS, WING, .165, .032, TIP_FROM)


def build_tail():
    pylon = [((0, lead, z), (1, 0, 0), foil(lead - trail, .17, .03))
             for z, lead, trail in ((.04, -1.02, -1.66), (.20, -1.14, -1.68), (.42, -1.20, -1.68))]
    objects = [lifting("Pylon", pylon, TAIL)] + wing(STAB, TAIL, .11, .028)
    for side in (-1, 1):
        a, b = sorted((side * (FIN_X - .038), side * (FIN_X + .038)))
        objects.append(bevel(prism("Fin", FIN, "X", a, b, TAIL, .13), .026, 1))
    return objects


def build_engines():
    objects = []
    for side in (-1, 1):
        x = side * ENGINE_X
        objects.append(revolve("Nacelle", [(0, -.66), (.06, -.60), (.14, -.36), (.225, .05),
                                           (.268, .48), (.278, .82), (.262, .91), (.232, .945),
                                           (.20, .935)], POD, (x, 0, ENGINE_Z), 20))
        objects.append(revolve("Intake", [(.20, .935), (.185, .87), (0, .86)], WELL,
                               (x, 0, ENGINE_Z), 20))
        objects.append(revolve("Gearbox", [(.11, .85), (.105, .945), (.07, .97), (0, .97)], STEEL,
                               (x, 0, ENGINE_Z), 16))
        out = side * (ENGINE_X + .22)
        path = [(out - side * .04, .52, ENGINE_Z - .10), (out + side * .035, .30, ENGINE_Z - .13),
                (out + side * .035, .12, ENGINE_Z - .13)]
        objects.append(sweep("Exhaust", path, .048, STEEL, 8))
        objects.append(sweep("Bore", [(out + side * .035, .14, ENGINE_Z - .13),
                                      (out + side * .035, .116, ENGINE_Z - .13)], .031, WELL, 8))
        # Flotador gordo con su pata corta.
        x = side * FLOAT_X
        objects.append(revolve("Float", [(0, -.38), (.055, -.33), (.11, -.18), (.142, .06),
                                         (.138, .26), (.10, .39), (.05, .45), (0, .47)], POD,
                               (x, 0, FLOAT_Z), 18, sx=.95))
        leg = [((x, .20 - .02 * k, z), (1, 0, 0), foil(.27 - .02 * k, .24, .03))
               for k, z in enumerate((FLOAT_Z + .09, .44, .66))]
        objects.append(lifting("Leg", leg, STRUT))
    return objects


def build_details():
    objects = []
    # Defensa de goma que abraza la proa.
    ys = [.92, 1.05, 1.18, 1.30, 1.42, 1.52, 1.60, 1.655]
    right = [(side_x(hull, y, hull_values(y)[2] - .055) + .012, y, hull_values(y)[2] - .055)
             for y in ys]
    bow = (0, 1.718, hull_values(BOW)[2] - .065)
    path = right + [bow] + [(-x, y, z) for x, y, z in right[::-1]]
    radius = [.028] + [.05] * (len(path) - 2) + [.028]
    objects.append(sweep("Fender", path, radius, RUBBER, 10))
    # Ojos de buey y marcos de los parabrisas.
    for side in (-1, 1):
        for y in PORTHOLES:
            x = side_x(cabin, y, PORT_Z) + .006
            ring = [(side * x, y + (PORT_R + .012) * math.cos(a), PORT_Z + (PORT_R + .012) * math.sin(a))
                    for a in np.linspace(0, math.tau, 15)[:-1]]
            objects.append(sweep("Porthole", ring, .019, CHROME, 6, closed=True))
        # Cornamusa en la cubierta de proa.
        deck = hull_values(1.30)[2]
        objects.append(box("Post", (side * .17, 1.30, deck + .01), (.035, .05, .06), STEEL, .01, 0, 1))
        objects.append(sweep("Cleat", [(side * .17, 1.23, deck + .045), (side * .17, 1.37, deck + .045)],
                             .017, STEEL, 8))
    objects.append(box("Floor", (0, .35, .12), (.60, 1.0, .04), INTERIOR, .01, 0, 1))
    for side in (-1, 1):
        objects.append(box("Seat", (side * .14, .52, .20), (.20, .20, .10), TRIM, .03, 0, 1))
        objects.append(box("Back", (side * .14, .40, .31), (.19, .07, .24), TRIM, .03, .12, 1))
    objects.append(box("Panel", (0, .80, .25), (.46, .09, .16), TRIM, .02, -.4, 1))
    for y in (.62, -.95):
        objects.append(rivet((0, y, hull_values(y)[1] + .004)))
    return objects


def build_body():
    return join([build_hull(), build_cabin()] + build_wing() + build_tail() + build_engines()
                + build_details(), "Body")


def build_propeller():
    """Tres palas por motor: la misma pieza se monta en las dos góndolas."""
    spinner = [(0, .19), (.04, .18), (.085, .13), (.115, .06), (.125, -.01), (.125, -.05),
               (0, -.05)]
    return propeller(spinner, 3, ((.08, .07, 50, .040), (.16, .12, 38, .034),
                                  (.29, .145, 27, .028), (.40, .13, 21, .024),
                                  (.47, .095, 17, .022), (.498, .05, 16, .018)),
                     math.radians(20))


def paint_maps(m):
    s = Paint(m)
    x, y, z, ax, n = s.x, s.y, s.z, s.ax, s.n
    hulls, wings, tail = s.of(BODY), s.of(WING), s.of(TAIL)
    pod, strut = s.of(POD), s.of(STRUT)
    s.base(hulls | wings | tail | pod | strut)
    house = pod & (ax < .40) & (z < .66) & (y > -.65) & (y < 1.12)
    nacelle = pod & (np.abs(ax - ENGINE_X) < .30) & (z > .27)
    floats = pod & (np.abs(ax - FLOAT_X) < .17) & (z < .36)

    # Línea de flotación, lomo, bandas del ala, de las góndolas y de la cola.
    chine = np.interp(y, HULL[:, 0], HULL[:, 4])
    s.decal(hulls, s.band(z - chine - .115, .040))
    s.decal(hulls, s.band(z - chine - .190, .012))
    s.decal(hulls & s.top & (y < -.55), s.band(x, .055))
    s.decal(hulls & s.top & (y > 1.02) & (y < 1.55), s.band(ax - .065, .030))
    s.decal(wings, s.band(ax - 1.60, .085))
    s.decal(wings, s.band(ax - 1.44, .022))
    s.decal(wings & s.top & (ax < 1.42), s.band(y - .33, .050))
    s.decal(nacelle, s.band(y - .66, .050))
    s.decal(floats, s.band(y - .24, .040))
    fins = tail & (ax > FIN_X - .06)
    s.decal(fins, s.band(z - .62, .065))
    s.decal(fins, s.band(z - .50, .016))
    s.decal(tail & ~(ax > FIN_X - .06) & (z > .34), s.band(ax - .45, .060))
    s.decal(house & s.top, s.band(y + .28, .040))
    flank = np.where(x < 0, -y, y)
    word = stamp(flank, z, code, np.where(x < 0, .62, -.62), .018, .10)
    s.decal(hulls & s.side, word)
    s.decal(wings & s.top & (x < 0), stamp(x, y, code, -.37, .04, .13))
    s.decal(wings & s.top & (x > 0), stamp(x, y, maker, .37, .04, .105))
    s.decal(wings & s.below, stamp(-x, y, code, .37, .08, .13))

    # Casco: cuadernas, escotillas, remaches y línea de molde.
    for seam in (1.02, -.78, -1.30):
        s.groove(y - seam, hulls, .012, .012)
    s.groove(rounded(x, y, 0, 1.30, .11, .12, .04), hulls & s.top, .010, .010)
    s.groove(rounded(x, y, 0, -.90, .10, .16, .04), hulls & s.top, .009, .009)
    s.groove(z - chine - .022, hulls, .010, .008)
    for frame in (.96, 1.08, -.72, -1.36):
        s.rivets(z, y, frame, .06, hulls)
    s.rivets(y, z - chine, .065, .06, hulls & s.side & (y > -1.2) & (y < 1.1))
    s.height += np.where(hulls & (ax < .02) & s.below, smooth(.006, .002, ax) * .005, 0)

    # Cabina, góndolas y flotadores.
    for pane in PANES:
        s.seal(house & (n[..., 1] > .2) & (y > .62), outline_distance(x, z, pane))
    for seam in (-.14, .66):
        s.groove(y - seam, house & (z < .55), .010, .010)
    s.rivets(y, z, .50, .065, house & s.side & (y > -.2) & (y < .66))
    s.groove(y - .50, nacelle, .012, .012)
    s.groove(y - .10, nacelle, .010, .010)
    s.rivets(np.arctan2(z - ENGINE_Z, ax - ENGINE_X) * .27, y, .76, .06, nacelle)
    s.polished(nacelle & (y > .855 + s.edge))
    s.groove(y - .02, floats, .010, .010)
    s.polished(floats & (z < FLOAT_Z - .055 + s.edge))

    # Ala: alerones, flaps y largueros.
    lead, trail = edges_at(WINGS, ax)
    surface = wings & (np.abs(n[..., 2]) > .5)
    hinge = y - trail - .20
    engine = np.abs(ax - ENGINE_X) < .29
    s.groove(hinge, surface & (ax > .45) & (ax < 1.86) & ~engine, .012, .014)
    for cut in (.45, ENGINE_X - .29, ENGINE_X + .29, 1.86):
        s.groove(ax - cut, surface & (hinge < 0), .010, .012)
    for spar in (.15, .50):
        s.rivets(x, y, lead - spar, .065, surface & (ax > .40) & (ax < 1.86) & (hinge > .02))
    for rib in (.36, .70, 1.30, 1.75):
        s.rivets(y, ax, rib, .065, surface & (hinge > .02))
    s.ridges(surface & (hinge < -.03) & (ax > 1.29) & (ax < 1.84), ax)
    s.groove(np.hypot(x, y + .24) - .085, wings & s.top, .009, .010)
    s.polished(wings & (y > lead - .065 + s.edge) & (ax > .40))

    # Cola.
    s.groove(y + 1.52, tail & (np.abs(n[..., 2]) > .5) & (ax > .12) & (ax < .82), .010, .012)
    s.groove(y + 1.57 - .05 * (z - .5), fins & (z > .22) & (z < .78), .010, .012)
    s.polished(fins & (y > -1.29 + s.edge) & (z > .24) & (z < .70))

    # Quilla de aluminio pulido.
    s.polished(hulls & (z < chine - .17 + s.edge) & (y > -1.2) & (y < 1.35))
    s.belly_marks(hulls & s.below, maker, -.27)
    s.groove(rounded(x, y, 0, .32, .075, .14, .03), hulls & s.below, .008, .009)

    s.common(2.22, TIP_FROM)
    s.fill(s.of(INTERIOR), "#57534A", .65)
    blade = s.of(BLADE)
    s.fill(blade, "#232427", .36, 0, .3)
    s.fill(blade & (np.hypot(x, z) > .425 + s.edge), "#F7C019", .35, 0, .3)
    s.groove(y - .01, s.of(SPINNER), .008, .008)
    return s.finish([((-1.9, -.3, .65), (1.9, .5, .75)), ((-1.9, -.3, .65), (1.9, .5, .75)),
                     ((-.55, -1.2, -.4), (.55, 1.3, .2))])


configure("seaplane")
code, maker = lettering("TB-058"), lettering("TOYBOLT")
run(lambda: (build_body(), build_propeller(), build_glass()), paint_maps,
    [((-ENGINE_X, HUB_Y, ENGINE_Z), 0), ((ENGINE_X, HUB_Y, ENGINE_Z), 0)])
