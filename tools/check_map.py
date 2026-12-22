"""Fairness, movement and exploit checks for a duel map with real height: hills, tunnels, stacked floors.

  lune run build BuerenHill
  python3 -I tools/check_map.py BuerenHill [image_dir]          (well under a minute on 4 cores; needs numpy)

Works on the flat part list the build writes. Every column of a half-stud grid keeps its own stack of solid
intervals, so a street, the tunnel under it and the roof above it are three separate places to stand.

  1. Footprint   everything fits in 250 x 250 studs.
  2. Symmetry    every part that blocks movement or shots has a twin turned 180 degrees about the centre.
  3. Routes      on foot (steps up to 1.3 studs, a 2-stud wide body, 5 studs of headroom): both teams' spawns
                 connect, and the named places can all be reached. Walking times come from the same grid.
  4. Traps       from everywhere a player can get to, there is a way back to a spawn, jumping up 6.5 at most.
  5. Climbing    what a player can get on top of with a jump and a dash, flown as real arcs. Deliberately generous:
                 9 studs up (legs don't collide), a dash thrown in mid-air, a body as thin as a line. Standing on props
                 is fine; getting more than 16 studs above the ground nearby counts as getting out onto the roofs.
  6. Spawns      nowhere outside a team's own court is there a clear shot at one of its pads (head, chest or feet).
  7. Sight       the longest clear eye-to-eye lines, and which places see the most of the map.

Exits non-zero when 1-4 or 6 fail, or when 5 finds a way out of the play area.
"""
import json
import math
import multiprocessing
import sys
import time
from concurrent.futures import ProcessPoolExecutor

import numpy as np

T0 = time.time()
MAP = sys.argv[1] if len(sys.argv) > 1 else 'BuerenHill'
OUT = sys.argv[2] if len(sys.argv) > 2 else None

# Per map: rectangles a team can be shot from in its own spawn court (x0, z0, x1, z1, authored for Red), places that
# must be reachable (x, z, y), and how high a perch may be above the ground next to it before it is worth listing.
MAPS = {
    'BuerenHill': dict(
        safe=[(-30, -116, 30, -94), (-46, -116, -30, -94), (30, -116, 46, -94), (20, -94, 28, -91.4)],   # court, sheds, doorway
        places={
            'square': (8, -75, 0), 'landing': (6, -42, 14), 'crest': (11, -10, 28), 'cistern': (0, -9, 0),
            'tunnel mouth': (0, -65, 0), 'fencing hall': (-53, -37, 8), 'courtyard': (-81, -36, 8),
            'second alley': (-106, -40, 8), 'wall lane': (-75, -11, 16), 'kitchen garden': (60, -56, 4),
            'vineyard': (68, -42.5, 8), 'orchard': (64, -29, 12), 'wall terrace': (66, -14, 16),
            'inner gate': (51, 0, 16), 'breach': (102, 0, 16), 'brewery yard': (-74, -92, 0), 'washhouse yard': (84, -87, 0),
        },
    ),
}
CFG = MAPS[MAP]
P = json.load(open(f'build/parts_{MAP}.json'))
failures = []

HALF, RES = 125, 0.5
N = int(2 * HALF / RES)
STEP, HEAD, RADIUS = 1.3, 5.0, 1.0            # walking
CLIMB = 6.5                                   # a jump onto the next thing, comfortably
JUMP, V0, G = 9.0, math.sqrt(2 * 196.2 * 7.2), 196.2   # exploit search: legs don't collide, so feet clear ~1.8 more
LEGS = 1.8
RUN, DASH, DASH_T = 25.0, 64.0, 0.22
ESCAPE = 16.0                                 # this far above the nearest ground is a roof, not a prop
FORK = multiprocessing.get_context('fork')    # workers share the grids instead of rebuilding them
BIG = 1000.0                                  # separates columns in one sorted key


def stamp(msg):
    print(f'[{time.time() - T0:4.0f}s] {msg}', flush=True)


# ---------------------------------------------------------------- geometry
def rot(p):
    return np.array(p['c'][3:]).reshape(3, 3)


def aabb(p):
    h = np.abs(rot(p)) @ (np.array(p['s']) / 2)
    o = np.array(p['c'][:3])
    return o - h, o + h


def corners(p):
    s = np.array(p['s']) / 2
    pts = [(-1, -1, -1), (1, -1, -1), (-1, -1, 1), (1, -1, 1), (-1, 1, 1), (1, 1, 1)]
    if p['k'] != 'Wedge':
        pts += [(-1, 1, -1), (1, 1, -1)]
    return np.array(p['c'][:3]) + (np.array(pts) * s) @ rot(p).T


def columns(p):
    """Grid cells the part covers and its vertical extent in each: (cell ids, bottoms, tops)."""
    a, b = aabb(p)
    x0, x1 = max(int(math.floor((a[0] + HALF) / RES)), 0), min(int(math.ceil((b[0] + HALF) / RES)), N)
    z0, z1 = max(int(math.floor((a[2] + HALF) / RES)), 0), min(int(math.ceil((b[2] + HALF) / RES)), N)
    if x1 <= x0 or z1 <= z0:
        return None
    ix, iz = np.meshgrid(np.arange(x0, x1), np.arange(z0, z1))
    ix, iz = ix.ravel(), iz.ravel()
    xs, zs = (ix + 0.5) * RES - HALF, (iz + 0.5) * RES - HALF
    c, R, s = np.array(p['c'][:3]), rot(p), np.array(p['s']) / 2
    if p['k'] in ('Ball', 'Cylinder'):
        lo, hi = np.full(xs.shape, a[1]), np.full(xs.shape, b[1])
        if p['k'] == 'Ball' or abs(R[1, 0]) > 0.9:        # upright: a round footprint
            r = s[0] if p['k'] == 'Ball' else s[1]
            keep = (xs - c[0]) ** 2 + (zs - c[2]) ** 2 <= r * r
            ix, iz, lo, hi = ix[keep], iz[keep], lo[keep], hi[keep]
        return iz * N + ix, lo, hi
    base = np.stack([xs - c[0], np.full(xs.shape, -c[1]), zs - c[2]], axis=1) @ R
    dy = R[1, :]
    lo, hi = np.full(xs.shape, -1e9), np.full(xs.shape, 1e9)

    def clamp(lo, hi, coef, const, m0, m1):
        if abs(coef) < 1e-9:
            return np.where((const < m0 - 1e-6) | (const > m1 + 1e-6), 1e9, lo), hi
        u, v = (m0 - const) / coef, (m1 - const) / coef
        return np.maximum(lo, np.minimum(u, v)), np.minimum(hi, np.maximum(u, v))

    for i in range(3):
        lo, hi = clamp(lo, hi, dy[i], base[:, i], -s[i], s[i])
    if p['k'] == 'Wedge':
        k = s[1] / s[2]
        lo, hi = clamp(lo, hi, dy[1] - k * dy[2], base[:, 1] - k * base[:, 2], -1e9, 0)
    keep = hi > lo + 1e-3
    return iz[keep] * N + ix[keep], lo[keep], hi[keep]


# ---------------------------------------------------------------- 1. footprint, 2. symmetry
lo = np.min([aabb(p)[0] for p in P], axis=0)
hi = np.max([aabb(p)[1] for p in P], axis=0)
print(f'footprint {hi[0] - lo[0]:.1f} x {hi[2] - lo[2]:.1f} studs')
if hi[0] - lo[0] > 250.01 or hi[2] - lo[2] > 250.01:
    failures.append('the map is larger than 250 x 250')


def shape(p):
    """Centre, half extents and where the mass leans (tells a wedge's direction) - enough to recognise a twin."""
    a, b = aabb(p)
    lean = np.zeros(3) if p['k'] in ('Ball', 'Cylinder') else corners(p).mean(axis=0) - (a + b) / 2
    return np.concatenate([(a + b) / 2, (b - a) / 2, lean])


solid = [p for p in P if (p['col2'] or p['q']) and p['path'] != 'MapLimits']
S = np.array([shape(p) for p in solid])
KIND = np.array([p['k'] for p in solid])
T = S * np.array([-1, 1, -1, 1, 1, 1, -1, 1, -1])
unmatched = [p for i, p in enumerate(solid) if not ((np.abs(S - T[i]).max(axis=1) < 0.02) & (KIND == KIND[i])).any()]
print(f'symmetry: {len(solid)} parts that block movement or shots, {len(unmatched)} without a twin')
for p in unmatched[:10]:
    failures.append(f"no 180-degree twin for {p['n']} in {p['path']} at {np.round(p['c'][:3], 1).tolist()}")


# ---------------------------------------------------------------- the stacks: what is solid in each column
def stacks(parts):
    cells, los, his = zip(*[c for c in map(columns, parts) if c is not None])
    cell, lo, hi = np.concatenate(cells), np.concatenate(los), np.concatenate(his)
    order = np.lexsort((lo, cell))
    cell, lo, hi = cell[order], lo[order], hi[order]
    run = np.maximum.accumulate(hi + cell * BIG) - cell * BIG      # running top within each column
    new = np.ones(len(cell), bool)
    new[1:] = (cell[1:] != cell[:-1]) | (lo[1:] > run[:-1] + 0.05)
    first = np.flatnonzero(new)
    last = np.append(first[1:], len(cell)) - 1
    return cell[first], lo[first], run[last]


walls = [p for p in P if p['col2'] and p['path'] != 'MapLimits']
C, LO, HI = stacks(walls)
KEY_HI = C * BIG + HI
nxt_lo = np.full(len(C), 1e9)                              # underside of whatever is above each top
same = C[1:] == C[:-1]
nxt_lo[:-1][same] = LO[1:][same]
M = len(C)
IX, IZ = C % N, C // N
X, Z = (IX + 0.5) * RES - HALF, (IZ + 0.5) * RES - HALF
inside = (np.abs(X) < HALF - 1.2) & (np.abs(Z) < HALF - 1.2)     # the limits are walls
stand = (nxt_lo - HI >= HEAD) & inside
stamp(f'{len(walls)} solid parts, {M} surfaces, {int(stand.sum())} of them with headroom')


def shifted(dx, dz, idx):
    """Column id next to each surface (or -1 outside the grid)."""
    x, z = IX[idx] + dx, IZ[idx] + dz
    ok = (x >= 0) & (x < N) & (z >= 0) & (z < N)
    return np.where(ok, z * N + x, -1)


def body_fits(idx, y, radius):
    """No solid between shin and head height within `radius` of the surface's centre."""
    ok = np.ones(len(idx), bool)
    k = int(math.ceil(radius / RES))
    for dx in range(-k, k + 1):
        for dz in range(-k, k + 1):
            if (dx or dz) and (dx * dx + dz * dz) * RES * RES <= radius * radius + 1e-6:
                c2 = shifted(dx, dz, idx)
                j = np.searchsorted(KEY_HI, c2 * BIG + y + 1.6, side='right')
                hit = (j < M)
                hit[hit] = C[j[hit]] == c2[hit]
                blocked = np.zeros(len(idx), bool)
                blocked[hit] = LO[j[hit]] < y[hit] + HEAD - 0.4
                ok &= ~blocked
    return ok


walkable = np.zeros(M, bool)
si = np.flatnonzero(stand)
walkable[si] = body_fits(si, HI[si], RADIUS)


def links(nodes, step):
    """For each node and each of 4 neighbours: the surface you end up on (step up, walk or drop), or -1."""
    out = []
    ii = np.flatnonzero(nodes)
    for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        c2 = shifted(dx, dz, ii)
        y = HI[ii]
        j = np.searchsorted(KEY_HI, c2 * BIG + y + step, side='right') - 1
        ok = (j >= 0) & (c2 >= 0)
        ok[ok] = C[j[ok]] == c2[ok]
        ok[ok] = (nxt_lo[j[ok]] >= np.maximum(y[ok], HI[j[ok]]) + HEAD - 0.3) & nodes[j[ok]]
        t = np.full(M, -1)
        t[ii[ok]] = j[ok]
        out.append(t)
    return out


def flood(starts, nb, seen=None):
    seen = np.zeros(M, bool) if seen is None else seen.copy()
    front = np.asarray(starts)
    front = front[~seen[front]]
    seen[front] = True
    while len(front):
        nxt = np.unique(np.concatenate([t[front] for t in nb]))
        nxt = nxt[nxt >= 0]
        front = nxt[~seen[nxt]]
        seen[front] = True
    return seen


def surface_at(x, z, y, nodes, tol=1.6, reach=2.0):
    d = np.hypot(X - x, Z - z)
    ok = nodes & (np.abs(HI - y) <= tol) & (d <= reach)
    if not ok.any():
        return None
    k = np.flatnonzero(ok)
    return int(k[np.argmin(d[k])])


# ---------------------------------------------------------------- 3. routes
spawns = [p for p in P if p['path'] == 'TeamSpawns']
walk_nb = links(walkable, STEP)
start = {}
for p in spawns:
    n = surface_at(p['c'][0], p['c'][2], p['c'][1] - 0.5, walkable)
    if n is None:
        failures.append(f"spawn {p['team']} {p['slot']} is not on ground a player can stand on")
    elif p['slot'] == 1:
        start[p['team']] = n
walk = flood([start['Red']], walk_nb)
print(f'routes: {walk.sum() * RES * RES:.0f} square studs reachable on foot from the Red spawn')
for p in spawns:
    n = surface_at(p['c'][0], p['c'][2], p['c'][1] - 0.5, walkable)
    if n is not None and not walk[n]:
        failures.append(f"spawn {p['team']} {p['slot']} cannot be reached on foot from Red 1")
back = flood([start['Blue']], walk_nb)
if not back[start['Red']]:
    failures.append("Red's spawn cannot be reached on foot from Blue's")


def distances(src):
    """Walking distance to every reachable surface (8 directions, slopes measured flat, as the game moves you)."""
    dist = np.full(M, np.inf)
    dist[src] = 0
    diag = []
    for a in (0, 1):
        for b in (2, 3):
            t1, t2 = walk_nb[a], walk_nb[b]
            u = np.where(t1 >= 0, t2[np.maximum(t1, 0)], -1)
            v = np.where(t2 >= 0, t1[np.maximum(t2, 0)], -1)
            diag.append(np.where(u == v, u, -1))
    edges = [(t, RES) for t in walk_nb] + [(t, RES * math.sqrt(2)) for t in diag]
    front = np.array([src])
    while len(front):
        cand, cost = [], []
        for t, w in edges:
            j = t[front]
            ok = j >= 0
            cand.append(j[ok])
            cost.append(dist[front[ok]] + w)
        cand, cost = np.concatenate(cand), np.concatenate(cost)
        better = cost < dist[cand] - 1e-6
        cand, cost = cand[better], cost[better]
        np.minimum.at(dist, cand, cost)
        front = np.unique(cand)
    return dist


red_d, blue_d = distances(start['Red']), distances(start['Blue'])
for name, (x, z, y) in CFG['places'].items():
    r = surface_at(x, z, y, walkable)
    if r is None or not walk[r]:
        failures.append(f'{name} ({x}, {z}, y {y}) is not reachable on foot')
        continue
    print(f'  {name:15s} Red {red_d[r]:4.0f} studs, {red_d[r] / RUN:4.1f} s sprinting   Blue {blue_d[r]:4.0f} studs, {blue_d[r] / RUN:4.1f} s')
print(f"  spawn to spawn  {red_d[start['Blue']]:.0f} studs, {red_d[start['Blue']] / RUN:.1f} s sprinting")
stamp('routes done')

# ---------------------------------------------------------------- 5. climbing (before traps: traps need everything reachable)
foothold = stand & (HI > -5)
climb_nb = links(foothold, 2.2)
reach = flood(np.flatnonzero(walk), climb_nb)


def spread(img, studs):
    for _ in range(int(studs / RES)):
        img = np.maximum.reduce([img, np.roll(img, 1, 0), np.roll(img, -1, 0), np.roll(img, 1, 1), np.roll(img, -1, 1)])
    return img


ground = np.full((N, N), -1e9)
w = np.flatnonzero(walk)
np.maximum.at(ground, (IZ[w], IX[w]), HI[w])
above_ground = HI - spread(ground, 10)[IZ, IX]          # against the highest ground within 10 studs
roof = foothold & ~reach & (above_ground > ESCAPE)


def reach_of(v, dy):
    """Flight time and range of a jump (v = V0) or a run off the edge (v = 0) that lands dy higher."""
    q = v * v - 2 * G * (dy - LEGS)
    t = (v + np.sqrt(np.maximum(q, 0))) / G
    return np.where(q >= 0, t, 0), np.where(q >= 0, RUN * t + (DASH - RUN) * np.minimum(DASH_T, t) + 1.0, -1)


def fly(pairs):
    """Which (from, to) pairs of surfaces can really be flown: the arc has to clear everything on the way."""
    a, b = pairs
    d = np.hypot(X[b] - X[a], Z[b] - Z[a])
    dy = HI[b] - HI[a]
    ok = np.zeros(len(a), bool)
    u = np.linspace(0, 1, 34)[1:-1]
    for v in (V0, 0.0):
        t, rng_ = reach_of(v, dy)
        # late: straight up first, over the edge once the hips clear it; even: one smooth arc
        rise = np.where(dy > LEGS, (v - np.sqrt(np.maximum(v * v - 2 * G * (dy - LEGS), 0))) / G, 0)
        left = t - rise
        late = RUN * left + (DASH - RUN) * np.minimum(DASH_T, left) + 1.0
        for start_t, lim in ((np.zeros(len(a)), rng_), (rise, late)):
            k = np.flatnonzero(~ok & (d <= lim) & (d <= rng_))
            if not len(k):
                continue
            tt = u[None, :] * t[k, None]
            feet = HI[a[k], None] + v * tt - G * tt * tt / 2
            f = np.clip((tt - start_t[k, None]) / np.maximum(t[k] - start_t[k], 1e-6)[:, None], 0, 1)
            cx = np.clip(((X[a[k], None] + (X[b[k]] - X[a[k]])[:, None] * f + HALF) / RES).astype(np.int64), 0, N - 1)
            cz = np.clip(((Z[a[k], None] + (Z[b[k]] - Z[a[k]])[:, None] * f + HALF) / RES).astype(np.int64), 0, N - 1)
            cid = cz * N + cx
            low = feet + LEGS + 0.1
            j = np.minimum(np.searchsorted(KEY_HI, cid * BIG + low, side='right'), M - 1)
            hit = (C[j] == cid) & (HI[j] > low) & (LO[j] < feet + HEAD - 0.4)
            ok[k] = ~hit.any(axis=1)
    return ok


COARSE = 2                                                # one take-off / landing per square stud
thin = (IX % COARSE == 0) & (IZ % COARSE == 0)
NB = [(dx, dz) for dx in range(-24, 25, COARSE) for dz in range(-24, 25, COARSE) if dx or dz]   # up to 12 studs in 1-stud steps
NB += [(dx, dz) for dx in range(-46, 47, 6) for dz in range(-46, 47, 6) if max(abs(dx), abs(dz)) > 24]
fresh, escapes = reach.copy(), []
came_from, landing = np.full(M, -1), np.full(M, -1)       # take-off of each landing; the landing each surface was walked to from


def walk_on(starts, nb, seen):
    seen = seen.copy()
    front = np.unique(starts)
    landing[front] = front
    seen[front] = True
    while len(front):
        src_, dst_ = np.tile(front, len(nb)), np.concatenate([t[front] for t in nb])
        ok = dst_ >= 0
        src_, dst_ = src_[ok], dst_[ok]
        dst_, first = np.unique(dst_, return_index=True)
        ok = ~seen[dst_]
        front = dst_[ok]
        landing[front] = landing[src_[first][ok]]
        seen[front] = True
    return seen


def chain(k):
    """How a player got to surface k: the jumps, latest last."""
    out = []
    while landing[k] >= 0 and len(out) < 8:
        k = came_from[landing[k]]
        out.append(f'({X[k]:.0f}, {Z[k]:.0f}, y {HI[k]:.1f})')
    return ' > '.join(reversed(out))


with ProcessPoolExecutor(4, mp_context=FORK) as pool:
    for _ in range(8):
        # landings not reached yet, paired with take-offs reached in the last round
        targets = np.flatnonzero(foothold & ~reach & thin)
        col_first = np.searchsorted(C, np.arange(N * N))
        col_last = np.searchsorted(C, np.arange(N * N), side='right')
        pa, pb = [], []
        src = fresh & (thin | ~thin)
        for dx, dz in NB:
            c2 = shifted(dx, dz, targets)
            ok = c2 >= 0
            t = targets[ok]
            f, l = col_first[c2[ok]], col_last[c2[ok]]
            for lvl in range(4):                          # stacked floors in the take-off column
                m = f + lvl < l
                if not m.any():
                    break
                a = f[m] + lvl
                b = t[m]
                dy = HI[b] - HI[a]
                keep = src[a] & (dy <= JUMP) & (dy > -40)
                a, b, dy = a[keep], b[keep], dy[keep]
                far = np.hypot(X[b] - X[a], Z[b] - Z[a]) <= reach_of(V0, dy)[1]
                pa.append(a[far])
                pb.append(b[far])
        if not pa:
            break
        pa, pb = np.concatenate(pa), np.concatenate(pb)
        if not len(pa):
            break
        size = max(1, len(pa) // 32 + 1)
        good = np.concatenate(list(pool.map(fly, [(pa[i:i + size], pb[i:i + size]) for i in range(0, len(pa), size)])))
        pa, pb = pa[good], pb[good]
        if not len(pa):
            break
        out = roof[pb]
        escapes += list(zip(pa[out].tolist(), pb[out].tolist()))
        inner_nb = [np.where((t >= 0) & ~roof[np.maximum(t, 0)], t, -1) for t in climb_nb]
        before = reach.copy()
        came_from[pb[~out]] = pa[~out]
        reach = walk_on(pb[~out], inner_nb, reach)
        # walking up a slope can also lead onto a roof
        for t in climb_nb:
            k = np.flatnonzero(reach & ~before)
            j = t[k]
            m = (j >= 0) & roof[np.maximum(j, 0)]
            escapes += list(zip(k[m].tolist(), j[m].tolist()))
        fresh = reach & ~before
        if not fresh.any():
            break


def groups(mask):
    """Connected patches of a set of surfaces: (area, mean x, mean z, min y, max y)."""
    left, out = mask.copy(), []
    nb = [np.where((t >= 0) & mask[np.maximum(t, 0)], t, -1) for t in climb_nb]
    while left.any():
        s = np.flatnonzero(left)[0]
        g = flood([s], nb) & mask
        g[s] = True
        left &= ~g
        out.append((g.sum() * RES * RES, X[g].mean(), Z[g].mean(), HI[g].min(), HI[g].max()))
    return sorted(out, key=lambda q: -q[4])


perch = reach & ~walk & (HI - spread(ground, 8)[IZ, IX] > 4.8) & (Z < 1)
pg = [g for g in groups(perch) if g[0] >= 0.5]
print(f'climbing: {len(pg)} perches (Red half) more than 4.8 studs above the ground around them')
for area, x, z, y0, y1 in pg[:16]:
    k = np.flatnonzero(perch & (np.abs(HI - y1) < 0.01) & (np.hypot(X - x, Z - z) < 12))
    print(f'  y {y0:5.1f}..{y1:5.1f}  around x {x:6.1f}, z {z:6.1f}   {area:6.1f} square studs   {("from " + chain(k[0])) if len(k) else ""}')
if escapes:
    e = np.array(escapes)
    e = e[Z[e[:, 0]] < 1]
    used = []
    for a, b in e[np.argsort(HI[e[:, 0]])]:
        if all(math.hypot(X[a] - x, Z[a] - z) > 7 or math.hypot(X[b] - x2, Z[b] - z2) > 12 for x, z, x2, z2 in used):
            used.append((X[a], Z[a], X[b], Z[b]))
            how = chain(a)
            failures.append(f"way onto the roofs: {how + ' > ' if how else ''}({X[a]:.0f}, {Z[a]:.0f}, y {HI[a]:.1f}) > ({X[b]:.0f}, {Z[b]:.0f}, y {HI[b]:.1f})")
stamp('climbing done')

# ---------------------------------------------------------------- 4. traps
esc_nb = links(foothold, CLIMB)
rev_src, rev_dst = [], []
for t in esc_nb:
    k = np.flatnonzero(t >= 0)
    rev_src.append(t[k])
    rev_dst.append(k)
rs, rd = np.concatenate(rev_src), np.concatenate(rev_dst)
o = np.argsort(rs, kind='stable')
rs, rd = rs[o], rd[o]
ptr = np.searchsorted(rs, np.arange(M + 1))
home = np.zeros(M, bool)
front = np.array([start['Red'], start['Blue']])
home[front] = True
while len(front):
    n = ptr[front + 1] - ptr[front]
    idx = np.repeat(ptr[front] - np.append(0, np.cumsum(n)[:-1]), n) + np.arange(n.sum())
    nxt = np.unique(rd[idx])
    front = nxt[~home[nxt]]
    home[front] = True
stuck = reach & ~home & (Z < 1)
sg = [g for g in groups(stuck) if g[0] >= 1.0]
print(f'traps: {len(sg)} places you can get into but not back out of')
for area, x, z, y0, y1 in sg[:8]:
    failures.append(f'trap: ({x:.0f}, {z:.0f}), y {y0:.1f}..{y1:.1f}, {area:.0f} square studs')

# ---------------------------------------------------------------- lines of fire
Y0, YN = -2.0, int((60 + 2) / RES)
occ = np.zeros((YN, N, N), bool)
for p in P:
    if not p['q'] or p['path'] == 'MapLimits':
        continue
    c = columns(p)
    if c is None:
        continue
    j0 = np.clip(np.ceil((c[1] - Y0) / RES - 0.5).astype(int), 0, YN)
    j1 = np.clip(np.ceil((c[2] - Y0) / RES - 0.5).astype(int), 0, YN)
    cz, cx = c[0] // N, c[0] % N
    for v in np.unique(np.stack([j0, j1]), axis=1).T:
        k = (j0 == v[0]) & (j1 == v[1])
        occ[v[0]:v[1], cz[k], cx[k]] = True


def visible(src, targets, step=0.6):
    d = targets - src
    L = np.linalg.norm(d, axis=1)
    alive = np.ones(len(targets), bool)
    # march in blocks so that lines blocked early stop costing anything
    s0 = 0.9
    while True:
        k = np.flatnonzero(alive & (L > s0 + 0.9))
        if not len(k):
            break
        s = s0 + np.arange(24) * step
        u = np.minimum(s[None, :], (L[k] - 0.9)[:, None]) / L[k][:, None]
        pts = src + u[:, :, None] * d[k][:, None, :]
        ix = np.clip(((pts[..., 0] + HALF) / RES).astype(int), 0, N - 1)
        iz = np.clip(((pts[..., 2] + HALF) / RES).astype(int), 0, N - 1)
        iy = np.clip(((pts[..., 1] - Y0) / RES).astype(int), 0, YN - 1)
        alive[k[occ[iy, iz, ix].any(axis=1)]] = False
        s0 = s[-1] + step
    return alive


w = np.flatnonzero(reach & (IX % 2 == 0) & (IZ % 2 == 0))
eyes = np.stack([X[w], HI[w] + 4.6, Z[w]], axis=1)
hip = np.stack([X[w], HI[w] + 3.2, Z[w]], axis=1)


def shot_at(args):
    base, h, mask = args
    k = np.flatnonzero(mask)
    return k[visible(base + np.array([0, h, 0]), eyes[k])]


def seen_from(i):
    g = targets_i
    v = visible(eyes[i], eyes[g])
    d = np.linalg.norm(eyes[g] - eyes[i], axis=1)
    far = np.where(v, d, 0)
    j = int(far.argmax())
    return i, v.mean(), float(far[j]), g[j], float((v & (d <= 60)).mean())


rng = np.random.default_rng(7)
targets_i = np.flatnonzero((IX[w] % 6 == 0) & (IZ[w] % 6 == 0))
viewers = rng.choice(np.flatnonzero(eyes[:, 2] < 0), size=520, replace=False)

if __name__ == '__main__':
    with ProcessPoolExecutor(4, mp_context=FORK) as pool:
        # ------------------------------------------------ 6. spawn safety
        jobs, tags = [], []
        for p in spawns:
            s = -1 if p['team'] == 'Blue' else 1
            own = np.zeros(len(eyes), bool)
            for x0, z0, x1, z1 in CFG['safe']:
                own |= (s * eyes[:, 0] >= x0) & (s * eyes[:, 0] <= x1) & (s * eyes[:, 2] >= z0) & (s * eyes[:, 2] <= z1)
            base = np.array([p['c'][0], 0.0, p['c'][2]])
            for h in (4.6, 3.0, 1.0):
                jobs.append((base, h, ~own))
                tags.append((p['team'], p['slot']))
        res = list(pool.map(shot_at, jobs))
        exposed = {}
        for tag, r in zip(tags, res):
            exposed.setdefault(tag, set()).update(r.tolist())
        print('spawns: ' + ', '.join(f'{t} {s}: {len(v)}' for (t, s), v in sorted(exposed.items())) + ' places outside with a shot')
        for (t, s), v in sorted(exposed.items()):
            used = []
            for i in sorted(v):
                if all(np.linalg.norm(eyes[i] - eyes[u]) > 10 for u in used):
                    used.append(i)
            if v:
                spots = ', '.join(f'({eyes[u][0]:.0f}, {eyes[u][2]:.0f}, y {eyes[u][1] - 4.6:.0f})' for u in used[:6])
                failures.append(f'spawn {t} {s} can be shot from {len(v)} places outside its court: {spots}')
        # ------------------------------------------------ 7. sight lines
        seen = list(pool.map(seen_from, viewers, chunksize=8))
    frac = np.array([s[1] for s in seen])
    print(f'sight: from a typical spot you can see {np.median(frac) * 100:.0f}% of the map; the most open 5% of spots see {np.quantile(frac, 0.95) * 100:.0f}% or more')
    longest, used = sorted(seen, key=lambda s: -s[2]), []
    for i, f, d, j, _ in longest:
        a, b = eyes[i], eyes[j]
        if all(np.linalg.norm(a - u) > 14 for u in used):
            used.append(a)
            print(f'  {d:5.0f} studs: ({a[0]:.0f}, {a[2]:.0f}, y {a[1] - 4.6:.0f}) -> ({b[0]:.0f}, {b[2]:.0f}, y {b[1] - 4.6:.0f})')
        if len(used) >= 7:
            break
    print('  most open spots:')
    used = []
    for i, f, d, j, _ in sorted(seen, key=lambda s: -s[1]):
        a = eyes[i]
        if all(np.linalg.norm(a - u) > 12 for u in used):
            used.append(a)
            print(f'    ({a[0]:.0f}, {a[2]:.0f}, y {a[1] - 4.6:.0f}) sees {f * 100:.0f}%')
        if len(used) >= 5:
            break
    stamp('sight done')

    if OUT:
        from PIL import Image
        spots = np.stack([X[w], HI[w], Z[w]], axis=1)[(IX[w] % 6 == 0) & (IZ[w] % 6 == 0)]
        json.dump(np.round(spots, 2).tolist(), open(f'{OUT}/stand_{MAP}.json', 'w'))      # a grid of standing places, for preview cameras
        img = np.full((N, N, 3), 28, np.uint8)
        order = np.argsort(HI)
        for mask, base in ((stand & ~reach, (52, 52, 60)), (reach & ~walk, (235, 80, 60))):
            k = order[mask[order]]
            img[IZ[k], IX[k]] = base
        k = order[(walk)[order]]
        h = np.clip(HI[k] / 28, 0, 1)[:, None]
        img[IZ[k], IX[k]] = ((1 - h) * np.array([40, 90, 120]) + h * np.array([250, 225, 150])).astype(np.uint8)
        for p in spawns:
            x, z = int((p['c'][0] + HALF) / RES), int((p['c'][2] + HALF) / RES)
            img[z - 3:z + 4, x - 3:x + 4] = (255, 60, 60) if p['team'] == 'Red' else (90, 140, 255)
        Image.fromarray(img).resize((1000, 1000), Image.NEAREST).save(f'{OUT}/walk_{MAP}.png')
        low = np.full((N, N, 3), 28, np.uint8)            # the same, tunnels first
        k = order[::-1][walk[order[::-1]]]
        h = np.clip(HI[k] / 28, 0, 1)[:, None]
        low[IZ[k], IX[k]] = ((1 - h) * np.array([40, 90, 120]) + h * np.array([250, 225, 150])).astype(np.uint8)
        Image.fromarray(low).resize((1000, 1000), Image.NEAREST).save(f'{OUT}/walk_low_{MAP}.png')
        sight = np.full((N, N, 3), 28, np.uint8)
        for i, f, d, j, _ in seen:
            x, z = int((eyes[i][0] + HALF) / RES), int((eyes[i][2] + HALF) / RES)
            v = min(1, f / 0.25)
            sight[max(z - 3, 0):z + 4, max(x - 3, 0):x + 4] = (int(60 + 195 * v), int(200 - 150 * v), 60)
        Image.fromarray(sight).resize((1000, 1000), Image.NEAREST).save(f'{OUT}/sight_{MAP}.png')

    if failures:
        print('\n'.join(failures[:40]))
        print(f'{len(failures)} PROBLEM(S)')
        sys.exit(1)
    print(f'{MAP} OK')
