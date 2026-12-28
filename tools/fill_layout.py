"""Completa un recorrido alternativo de un ambiente a partir de sus vértices.

Uso: python tools/fill_layout.py client/content/tracks/<ambiente>_2/<ambiente>_2.json [...]

El archivo trae "base" y "vertices". La herramienta revisa el trazado con las reglas de
docs/flujo-escenarios.md y escribe "jumps", "omit" (objetos del ambiente que estorban),
"loose" y las semillas. El control definitivo es client/tools/track_check.gd.
"""
import json
import math
import pathlib
import sys

STEP = 3.0
SMOOTH = 7
STRAIGHT = 82.0
# Salida: grilla de 16 vehículos por detrás y una recta libre por delante.
GRID, LAUNCH = 70.0, 90.0
ROAD, SHOULDER = 10.0, 12.5


def path(vertices):
    """Igual que theme/track_path.gd: rectas y arcos en planta, altura suavizada."""
    n = len(vertices)
    flat = [(v[0], v[2]) for v in vertices]
    plan, middles, cursor = [], [0] * n, flat[0]
    problems = []

    def line(a, b):
        parts = math.ceil(math.dist(a, b))
        for k in range(parts):
            t = k / parts
            plan.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))

    used = [0.0] * n
    for step in range(1, n + 1):
        i = step % n
        v, p, q = flat[i], flat[i - 1], flat[(i + 1) % n]
        a, b = math.dist(v, p), math.dist(v, q)
        into = ((v[0] - p[0]) / a, (v[1] - p[1]) / a)
        out = ((q[0] - v[0]) / b, (q[1] - v[1]) / b)
        turn = math.atan2(into[0] * out[1] - into[1] * out[0], into[0] * out[0] + into[1] * out[1])
        r = vertices[i][3]
        if r <= 0 or abs(turn) < .01:
            if abs(turn) > .01:
                problems.append(f"vértice {i} con giro y sin radio")
            line(cursor, v)
            middles[i], cursor = len(plan), v
            continue
        tangent = r * math.tan(abs(turn) / 2)
        used[i] = tangent
        start = (v[0] - into[0] * tangent, v[1] - into[1] * tangent)
        line(cursor, start)
        s = math.copysign(1, turn)
        center = (start[0] - into[1] * s * r, start[1] + into[0] * s * r)
        parts = math.ceil(r * abs(turn))
        for k in range(parts):
            c, d = math.cos(turn * k / parts), math.sin(turn * k / parts)
            x, y = start[0] - center[0], start[1] - center[1]
            plan.append((center[0] + x * c - y * d, center[1] + x * d + y * c))
        middles[i] = len(plan) - (parts >> 1)
        cursor = (v[0] + out[0] * tangent, v[1] + out[1] * tangent)
    for i in range(n):
        if used[i] + used[i - 1] > math.dist(flat[i], flat[i - 1]) + .01:
            problems.append(f"curvas {i - 1} y {i} no entran en su recta")
    dist = [0.0]
    for a, b in zip(plan, plan[1:]):
        dist.append(dist[-1] + math.dist(a, b))
    length = dist[-1] + math.dist(plan[-1], plan[0])
    keys = [0.0] + [dist[min(m, len(plan) - 1)] for m in middles[1:]] + [length]
    count = math.ceil(length / STEP)
    gap = length / count
    pts, heights, near, seg = [], [], 0, 0
    for k in range(count):
        o = k * gap
        while near < len(plan) - 1 and dist[near + 1] <= o:
            near += 1
        nxt = dist[near + 1] if near + 1 < len(plan) else length
        t = (o - dist[near]) / (nxt - dist[near]) if nxt > dist[near] else 0
        a, b = plan[near], plan[(near + 1) % len(plan)]
        pts.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        while seg < n - 1 and o >= keys[seg + 1]:
            seg += 1
        w = min(1, max(0, (o - keys[seg]) / (keys[seg + 1] - keys[seg])))
        heights.append(vertices[seg][1] + (vertices[(seg + 1) % n][1] - vertices[seg][1]) * w)
    result = [(pts[k][0], sum(heights[(k + j) % count] for j in range(-SMOOTH, SMOOTH + 1))
               / (2 * SMOOTH + 1), pts[k][1]) for k in range(count)]
    return result, gap, length, problems


def inside(rect, x, z, grow=0.0):
    return rect[0] - grow <= x <= rect[2] + grow and rect[1] - grow <= z <= rect[3] + grow


def object_gap(item, points):
    """Distancia en planta del eje a la colisión de un objeto, a la altura de quien pasa."""
    scale = item.get("scale", 1.0)
    turn = math.radians(item.get("turn", 0.0))
    c, s = math.cos(turn), math.sin(turn)
    solids = [(b[0], b[1], b[2], b[3] / 2, b[4] / 2, b[5] / 2) for b in item.get("boxes", [])]
    solids += [(b[0], b[1], b[2], b[3], b[4] / 2, b[3]) for b in item.get("cylinders", [])]
    best = math.inf
    for x, y, z in points:
        dx, dz = x - item["at"][0], z - item["at"][2]
        lx, lz = (dx * c - dz * s) / scale, (dx * s + dz * c) / scale
        for b in solids:
            low = item["at"][1] + (b[1] - b[4]) * scale
            high = item["at"][1] + (b[1] + b[4]) * scale
            if high < y - 1 or low > y + 20:
                continue
            best = min(best, math.hypot(max(abs(lx - b[0]) - b[3], 0),
                                        max(abs(lz - b[2]) - b[5], 0)) * scale)
        if not solids and abs(item["at"][1] - y) < 15:
            best = min(best, math.hypot(dx, dz) - 4)
    return best


def zone_name(base, height):
    """Lista de sueltos de una altura: la que usa el recorrido original ahí."""
    points, gap, length, _ = path(base["vertices"])
    names = {}
    for zone in base["loose"]["zones"]:
        y = points[int((zone["from"] + zone["to"]) / 2 / gap) % len(points)][1]
        names.setdefault(zone["zone"], []).append(y)
    order = sorted(names, key=lambda k: min(abs(y - height) for y in names[k]))
    close = [k for k in order if min(abs(y - height) for y in names[k]) < 4]
    return close or order[:1]


def fill(file):
    file = pathlib.Path(file)
    data = json.loads(file.read_text(encoding="utf8"))
    base = json.loads((file.parent.parent / data["base"] / (data["base"] + ".json")).read_text(encoding="utf8"))
    merged = {**base, **{k: v for k, v in data.items() if k in ("platforms", "patches")}}
    points, gap, length, problems = path(data["vertices"])
    n = len(points)

    def at(offset):
        return points[int(round(offset / gap)) % n]

    def apart(i, j):
        d = abs(i - j) * gap
        return min(d, length - d)

    if not 3600 <= length <= 4600:
        problems.append(f"largo {length:.0f}")
    worst = max(range(n), key=lambda k: abs(points[(k + 1) % n][1] - points[k - 1][1]))
    slope = abs(points[(worst + 1) % n][1] - points[worst - 1][1]) / (2 * gap)
    if slope > .245:
        problems.append(f"pendiente {slope:.3f} en {worst * gap:.0f}")
    side = {}
    for i in range(0, n, 2):
        for j in range(i + 1, n, 2):
            if apart(i, j) < 80:
                continue
            flat = math.hypot(points[i][0] - points[j][0], points[i][2] - points[j][2])
            rise = abs(points[i][1] - points[j][1])
            if rise < 8 and flat < 36 or flat < 25 and 8 <= rise < 21:
                side.setdefault((int(i * gap // 100), int(j * gap // 100)), (flat, rise))
    for (i, j), (flat, rise) in side.items():
        problems.append(f"tramos {i}00 y {j}00 a {flat:.0f} u con desnivel {rise:.0f}")
    for k in range(n):
        x, y, z = points[k]
        if not inside(base["ground"]["rect"], x, z, -18):
            problems.append(f"fuera del piso en {k * gap:.0f}")
        ax, _, az = points[(k + 1) % n]
        d = math.hypot(ax - x, az - z)
        for lateral in (-SHOULDER, 0, SHOULDER):
            px, pz = x - (az - z) / d * lateral, z + (ax - x) / d * lateral
            for p in merged.get("platforms", []):
                bottom = -1 if p.get("block") else p["top"] - p.get("thickness", 2) - 20
                if inside(p["rect"], px, pz) and bottom < y < p["top"] - .1:
                    problems.append(f"choca con {p['name']} en {k * gap:.0f} (altura {y:.1f})")
        for p in merged.get("platforms", []):
            if p.get("block") or y > p["top"] - 4:
                continue
            for leg in p.get("legs", []):
                if math.hypot(leg[0] - x, leg[1] - z) < leg[2] + ROAD + 4:
                    problems.append(f"pata de {p['name']} en {k * gap:.0f}")

    def ground(x, y, z):
        top = 0.0
        for p in merged.get("platforms", []):
            if y > p["top"] - 4 and inside(p["rect"], x, z):
                top = max(top, p["top"])
        return top

    flat = []
    for k in range(n):
        x, y, z = points[k]
        level = all(abs(points[(k + j) % n][1] - y) < .02 for j in (-3, 3))
        flat.append(level and abs(ground(x, y, z) - y) < .05)

    def heading(k):
        a, b = points[k % n], points[(k + 1) % n]
        return math.atan2(b[2] - a[2], b[0] - a[0])

    def slow(x, z):
        """Superficie especial (alfombra, arena) bajo la calzada: ahí no va un salto."""
        for patch in merged.get("patches", []):
            if "surface" not in patch:
                continue
            if "circle" in patch:
                cx, cz, r = patch["circle"]
                if math.hypot(x - cx, z - cz) < r + ROAD:
                    return True
            elif inside(patch["rect"], x, z, ROAD):
                return True
        return False

    # "drop": objetos que se quitan a mano, además de los que estorban.
    omit = [list(spot) for spot in data.get("drop", [])]
    for item in merged["objects"]:
        if [item["at"][0], item["at"][2]] in omit:
            continue
        if item["model"].startswith("bg_"):
            continue
        distance = object_gap(item, points)
        if distance < ROAD + 6:
            omit.append([item["at"][0], item["at"][2]])
            print(f"   quita {item['model']} {item['at']} a {distance:.0f}")

    # Saltos: rectas a nivel, lo más repartidos posible.
    jumps, taken = [], []
    for spec in base["jumps"]:
        span = spec["length"] * 2 + spec["gap"]
        options = []
        for k in range(n):
            start = k * gap
            if start < LAUNCH + STRAIGHT or start + span + STRAIGHT > length - GRID:
                continue
            reach = range(k - int(STRAIGHT / gap) - 1, k + int((span + STRAIGHT) / gap) + 2)
            h = heading(k)
            if any(abs(math.sin(heading(j) - h)) > .02 for j in reach):
                continue
            if any(abs(points[j % n][1] - points[k][1]) > .02 for j in reach):
                continue
            if any(not flat[j % n] for j in range(k - 8, k + int(span / gap) + 14)):
                continue
            if any(slow(points[j % n][0], points[j % n][2]) and points[j % n][1] < 1
                   for j in range(k - 8, k + int(span / gap) + 14)):
                continue
            # Nada pasa por encima ni por debajo del vuelo.
            if any(apart(j, k) > span + 90 and math.hypot(points[j][0] - points[k][0],
                                                         points[j][2] - points[k][2]) < 60
                   for j in range(0, n, 3)):
                continue
            near = min([abs(start - t) for t in taken] or [length])
            options.append((min(near, 900), -abs(start - length * (len(taken) + .7) / 3.2), start))
        if not options:
            continue
        spot = max(options)
        if taken and spot[0] < 300:
            continue
        taken.append(spot[2])
        jumps.append({**spec, "at": [round(v, 2) for v in at(spot[2])]})
    if len(jumps) < 2:
        problems.append(f"solo {len(jumps)} saltos")

    # Sueltos: tramos a nivel lejos de los saltos y de la salida.
    blocked = [(0, LAUNCH), (length - GRID, length)]
    blocked += [(t - 45, t + 70 + STRAIGHT + 20) for t in taken]
    zones, start = [], None
    for k in range(n + 1):
        offset = k * gap
        free = k < n and flat[k] and not any(a <= offset <= b for a, b in blocked)
        if free and start is not None and abs(at(offset)[1] - at(start)[1]) > 1:
            free = False
        if free and start is None:
            start = offset
        if start is not None and (not free or offset - start >= 330):
            if offset - start >= 70:
                names = zone_name(base, at(start + 10)[1])
                zones.append({"from": round(start + 8), "to": round(offset - 8),
                              "zone": names[len(zones) % len(names)]})
            start = None
    total = sum(max(1, round((z["to"] - z["from"]) / 110)) * 3 + 1 for z in zones)
    if total < 38:
        problems.append(f"solo {total} sueltos previstos")
    number = int(file.stem.rsplit("_", 1)[1])
    data["jumps"] = jumps
    data["omit"] = omit
    data["capsules"] = {**base["capsules"], "seed": base["capsules"]["seed"] + number * 100}
    data["loose"] = {**{k: v for k, v in base["loose"].items() if k != "zones"},
                     "seed": base["loose"]["seed"] + number * 100, "zones": zones}
    lines = []
    for key, value in data.items():
        if isinstance(value, list) and value and isinstance(value[0], (list, dict)):
            rows = ",\n".join("\t\t" + json.dumps(v, ensure_ascii=False) for v in value)
            lines.append(f"\t{json.dumps(key)}: [\n{rows}\n\t]")
        else:
            lines.append(f"\t{json.dumps(key)}: {json.dumps(value, ensure_ascii=False)}")
    file.write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf8", newline="\n")
    seen = []
    for text in problems:
        head = text.split(" en ")[0]
        if head not in seen:
            seen.append(head)
            print("  FALLA:", text)
    print(f"{file.stem}: {length:.0f} u, {len(jumps)} saltos, {total} sueltos, "
          f"alturas {round(min(p[1] for p in points))} a "
          f"{round(max(p[1] for p in points))}, {len(seen)} problemas")
    return not seen


if __name__ == "__main__":
    results = [fill(name) for name in sys.argv[1:]]
    sys.exit(0 if all(results) else 1)
