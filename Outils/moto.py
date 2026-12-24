"""Génère le modèle 3D de la moto (Resources/moto.json + moto.bin), sans dépendance.
Repère en mètres : x vers l'avant, y vers le haut, z vers la droite du pilote."""
import json, math, os, struct, sys, zlib
from math import sin, cos, pi, sqrt, hypot, atan2

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "Resources")
REAR, FRONT = (-0.7275, 0.315, 0), (0.7275, 0.300, 0)

# ---------- vecteurs ----------
def add(a, b): return (a[0]+b[0], a[1]+b[1], a[2]+b[2])
def sub(a, b): return (a[0]-b[0], a[1]-b[1], a[2]-b[2])
def mul(a, k): return (a[0]*k, a[1]*k, a[2]*k)
def dot(a, b): return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
def cross(a, b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
def norm(a):
    l = sqrt(dot(a, a)); return mul(a, 1/l) if l > 1e-12 else (0, 1, 0)
def lerp(a, b, t): return tuple(x+(y-x)*t for x, y in zip(a, b))

def spline(pts, n):
    """Catmull-Rom (alpha uniforme) : n segments entre chaque paire de points."""
    out = []
    for i in range(len(pts)-1):
        p0 = pts[i-1] if i else tuple(2*a-b for a, b in zip(pts[0], pts[1]))
        p1, p2 = pts[i], pts[i+1]
        p3 = pts[i+2] if i+2 < len(pts) else tuple(2*b-a for a, b in zip(p1, p2))
        for k in range(n):
            t = k/n
            out.append(tuple(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3)
                             for a, b, c, d in zip(p0, p1, p2, p3)))
    out.append(tuple(pts[-1]))
    return out

# ---------- maillages : (sommets, faces, uv) ----------
class Mesh:
    def __init__(s): s.v, s.f, s.uv = [], [], []
    def vert(s, p, uv=(0, 0)): s.v.append(tuple(p)); s.uv.append(uv); return len(s.v)-1
    def quad(s, a, b, c, d): s.f += [(a, b, c), (a, c, d)]
    def join(s, o):
        k = len(s.v); s.v += o.v; s.uv += o.uv; s.f += [(a+k, b+k, c+k) for a, b, c in o.f]; return s
    def volume(s): return sum(dot(s.v[a], cross(s.v[b], s.v[c])) for a, b, c in s.f)
    def orient(s):
        if s.volume() < 0: s.f = [(a, c, b) for a, b, c in s.f]
        return s
    def map(s, fn): s.v = [tuple(fn(p)) for p in s.v]; return s
    def mirror(s):
        m = Mesh(); m.v = [(x, y, -z) for x, y, z in s.v]; m.uv = list(s.uv); m.f = [(a, c, b) for a, b, c in s.f]; return m

def loft(rings, caps=True, closed=True, uscale=1):
    m, n = Mesh(), len(rings[0])
    for i, r in enumerate(rings):
        for j in range(n+1): m.vert(r[j % n], (j/n, i/(len(rings)-1)*uscale))
    w = n+1
    for i in range(len(rings)-1):
        for j in range(n): m.quad(i*w+j, i*w+j+1, (i+1)*w+j+1, (i+1)*w+j)
    if caps:
        for i, r in ((0, rings[0]), (len(rings)-1, rings[-1])):
            c = m.vert(mul((sum(p[0] for p in r), sum(p[1] for p in r), sum(p[2] for p in r)), 1/n))
            for j in range(n):
                m.f.append((c, i*w+j+1, i*w+j) if i == 0 else (c, i*w+j, i*w+j+1))
    return m.orient()

def frames(path, up=(0, 1, 0)):
    out, prev = [], None
    for i, p in enumerate(path):
        t = norm(sub(path[min(i+1, len(path)-1)], path[max(i-1, 0)]))
        if prev is None:
            a = cross(up, t)
            if dot(a, a) < 1e-4: a = cross((0, 0, 1), t)
            u = norm(a)
        else: u = norm(sub(prev, mul(t, dot(prev, t))))
        prev = u; out.append((p, u, cross(t, u)))
    return out

def tube(pts, r, seg=14, smooth=8):
    path = spline(pts, smooth) if len(pts) > 2 and smooth else [tuple(p) for p in pts]
    fr, rings = frames(path), []
    for i, (p, u, v) in enumerate(fr):
        rr = r(i/(len(fr)-1)) if callable(r) else r
        rings.append([add(p, add(mul(u, cos(a)*rr), mul(v, sin(a)*rr))) for a in (2*pi*j/seg for j in range(seg))])
    return loft(rings)

def beam(pts, w, h, up=(0, 1, 0), smooth=0, bevel=.25):
    """Poutre à section rectangulaire chanfreinée ; w et h peuvent être des listes."""
    path = spline(pts, smooth) if smooth else [tuple(p) for p in pts]
    n, rings = len(path), []
    pick = lambda q, i: q if not isinstance(q, (list, tuple)) else lerp_list(q, i/(n-1))
    for i, (p, u, v) in enumerate(frames(path, up)):
        a, b = pick(w, i)/2, pick(h, i)/2; c = min(a, b)*bevel*2
        sec = [(a, b-c), (a-c, b), (c-a, b), (-a, b-c), (-a, c-b), (c-a, -b), (a-c, -b), (a, c-b)]
        rings.append([add(p, add(mul(u, x), mul(v, y))) for x, y in sec])
    return loft(rings)

def lerp_list(q, t):
    k = t*(len(q)-1); i = min(int(k), len(q)-2); return q[i]+(q[i+1]-q[i])*(k-i)

def lathe(profile, c=(0, 0, 0), seg=64, a0=0, a1=2*pi, closed=True):
    """Révolution autour de z ; profil fermé [(rayon, z)]."""
    m, n = Mesh(), len(profile)
    full = abs(a1-a0-2*pi) < 1e-6
    for i in range(seg+1):
        a = a0+(a1-a0)*i/seg
        for j in range(n+1):
            r, z = profile[j % n]; m.vert((c[0]+r*cos(a), c[1]+r*sin(a), c[2]+z), (i/seg, j/n))
    for i in range(seg):
        for j in range(n): m.quad(i*(n+1)+j, i*(n+1)+j+1, (i+1)*(n+1)+j+1, (i+1)*(n+1)+j)
    if not full:
        for i in (0, seg):
            k = m.vert(mul(tuple(sum(m.v[i*(n+1)+j][q] for j in range(n)) for q in range(3)), 1/n))
            for j in range(n):
                t = (k, i*(n+1)+j, i*(n+1)+j+1); m.f.append(t if i else (t[0], t[2], t[1]))
    return m.orient()

def disc(c, r, z0, z1, seg=40, bevel=.004):
    b = min(bevel, r*.4, abs(z1-z0)*.4)
    lo, hi = min(z0, z1), max(z0, z1)
    return lathe([(1e-5, lo), (r-b, lo), (r, lo+b), (r, hi-b), (r-b, hi), (1e-5, hi)], (c[0], c[1], 0), seg)

def extrude(poly, z0, z1, bevel=.006):
    """Extrude un contour (x, y) étoilé autour de son centre."""
    n = len(poly); cx, cy = sum(p[0] for p in poly)/n, sum(p[1] for p in poly)/n
    def ring(z, k):
        return [(cx+(x-cx)*(1-k/max(hypot(x-cx, y-cy), 1e-6)), cy+(y-cy)*(1-k/max(hypot(x-cx, y-cy), 1e-6)), z) for x, y in poly]
    return loft([ring(z0, bevel), ring(z0+bevel, 0), ring(z1-bevel, 0), ring(z1, bevel)])

def panel(top, bottom, thick=.006, bulge=.0, n=8, k=8):
    """Tôle courbe entre deux courbes 3D ; épaisseur vers l'intérieur (z)."""
    a, b = spline(top, n), spline(bottom, n)
    s = 1 if a[0][2] >= 0 else -1
    grid = [[add(lerp(p, q, j/k), (0, 0, s*bulge*sin(pi*j/k))) for j in range(k+1)] for p, q in zip(a, b)]
    rings = [row+[add(p, (0, 0, -s*thick)) for p in reversed(row)] for row in grid]
    return loft(rings)

def surf(rows, nu=8, nv=6, thick=.006, smooth=False):
    """Tôle sculptée : rangées de points de contrôle. Les rangées forment des arêtes vives, sauf si smooth."""
    fine = [spline(r, nu) for r in rows]
    if smooth: grid = [list(g) for g in zip(*[spline(list(c), nv) for c in zip(*fine)])]
    else:
        grid = []
        for a, b in zip(fine, fine[1:]): grid += [[lerp(x, y, k/nv) for x, y in zip(a, b)] for k in range(nv)]
        grid.append(fine[-1])
    s = 1 if sum(q[2] for r in rows for q in r) >= 0 else -1
    n = len(grid[0])
    return loft([[g[j] for g in grid]+[add(g[j], (0, 0, -s*thick)) for g in reversed(grid)] for j in range(n)])

def shell(stations, nu=8, nv=4, smooth=False):
    """Coque symétrique fermée. Station : (x, [(y, z), ...]) du sommet au dessous, z >= 0."""
    cols = [spline([(x,)+q for x, q in zip([s[0] for s in stations], [st[1][k] for st in stations])], nu) for k in range(len(stations[0][1]))]
    rings = []
    for i in range(len(cols[0])):
        half = [c[i] for c in cols]
        half = spline(half, nv) if smooth else [lerp(a, b, k/nv) for a, b in zip(half, half[1:]) for k in range(nv)]+[half[-1]]
        half = [(x, y, max(z, 0)) for x, y, z in half]
        rings.append(half+[(x, y, -z) for x, y, z in reversed(half) if z > 1e-5])
    n = min(len(r) for r in rings); assert all(len(r) == n for r in rings), {len(r) for r in rings}
    return loft(rings)

def inside(poly, x, y):
    """Distance signée (positive dedans) à un polygone."""
    d, c = 9, False
    for (x1, y1), (x2, y2) in zip(poly, poly[1:]+poly[:1]):
        t = max(0, min(1, ((x-x1)*(x2-x1)+(y-y1)*(y2-y1))/((x2-x1)**2+(y2-y1)**2)))
        d = min(d, hypot(x-x1-t*(x2-x1), y-y1-t*(y2-y1)))
        if (y1 > y) != (y2 > y) and x < (x2-x1)*(y-y1)/(y2-y1)+x1: c = not c
    return d if c else -d

def body(st, n=6, seg=40, e=2.3, mid=.45):
    """Volume caréné : stations (x, haut, bas, demi-largeur)."""
    rings = []
    for x, t, b, w in spline(st, n):
        y0 = b+(t-b)*mid; r = []
        for j in range(seg):
            a = 2*pi*j/seg; c, s = cos(a), sin(a)
            r.append((x, y0+math.copysign(abs(s)**(2/e), s)*((t-y0) if s > 0 else (y0-b)), math.copysign(abs(c)**(2/e), c)*w))
        rings.append(r)
    return loft(rings)

def box(c, sx, sy, sz, rz=0, bevel=.004):
    p = [(-sx/2, -sy/2), (sx/2, -sy/2), (sx/2, sy/2), (-sx/2, sy/2)]
    b = min(bevel, sx*.3, sy*.3)
    q = []
    for i, (x, y) in enumerate(p):
        gx, gy = (1 if x > 0 else -1), (1 if y > 0 else -1)
        two = [(x-gx*b, y), (x, y-gy*b)]
        q += two[::-1] if i in (0, 2) else two
    q = [(x*cos(rz)-y*sin(rz)+c[0], x*sin(rz)+y*cos(rz)+c[1]) for x, y in q]
    return extrude(q, c[2]-sz/2, c[2]+sz/2, min(b, sz*.3))

# ---------- scène ----------
PARTS = []
def put(group, mat, mesh, both=False, crease=38, uv=None):
    if both: mesh = Mesh().join(mesh).join(mesh.mirror())
    PARTS.append((group, mat, mesh, crease, uv))

GROUPS = {  # pivot, déplacement en vue éclatée
    "roueAr": (REAR, (-.42, 0, 0)), "roueAv": (FRONT, (.50, 0, 0)),
    "fourche": ((0, 0, 0), (.34, .10, 0)), "cadre": ((0, 0, 0), (0, 0, 0)),
    "moteur": ((0, 0, 0), (.02, -.02, 0)), "echappement": ((0, 0, 0), (0, -.06, .42)),
    "reservoir": ((0, 0, 0), (.02, .38, 0)), "ecopeD": ((0, 0, 0), (.06, .10, .34)),
    "ecopeG": ((0, 0, 0), (.06, .10, -.34)), "selle": ((0, 0, 0), (-.14, .34, 0)),
    "arriere": ((0, 0, 0), (-.30, .16, 0)), "bras": ((0, 0, 0), (-.20, 0, 0)),
    "bequille": ((.020, .262, -.135), (0, -.02, -.22)),
}
# Béquille repliée : rotation qui amène la jambe de sa position sortie vers l'arrière, le long du cadre.
FOLD = {"bequille": ((-.072, -.238, -.095), (-.265, .012, -.030))}
def quat(a, b):
    a, b = norm(a), norm(b); c = cross(a, b); w = 1+dot(a, b); l = sqrt(dot(c, c)+w*w)
    return [round(q/l, 6) for q in (*c, w)]

for name in ("z900.py", "details.py"): exec(open(os.path.join(HERE, name), encoding="utf-8").read())

# ---------- normales et écriture ----------
def finish(mesh, crease):
    lim, fn, at = cos(math.radians(crease)), [], {}
    for i, (a, b, c) in enumerate(mesh.f):
        n = cross(sub(mesh.v[b], mesh.v[a]), sub(mesh.v[c], mesh.v[a]))
        fn.append((n, norm(n)))
        for k in (a, b, c): at.setdefault(tuple(round(q*2e4) for q in mesh.v[k]), []).append(i)
    verts, idx, seen = [], [], {}
    for i, f in enumerate(mesh.f):
        if dot(fn[i][0], fn[i][0]) < 1e-18: continue
        for k in f:
            p = mesh.v[k]; n = (0, 0, 0)
            for j in set(at[tuple(round(q*2e4) for q in p)]):
                if dot(fn[j][1], fn[i][1]) > lim: n = add(n, fn[j][0])
            side = sum(mesh.v[q][2] for q in f) >= 0
            n = norm(n); key = (k, side, round(n[0]*200), round(n[1]*200), round(n[2]*200))
            if key not in seen: seen[key] = len(verts); verts.append((p, n, mesh.uv[k], side))
            idx.append(seen[key])
    return verts, idx

def main():
    os.makedirs(OUT, exist_ok=True)
    blob, parts, tris = bytearray(), [], 0
    merged = {}
    for g, mat, mesh, crease, uv in PARTS:
        verts, idx = finish(mesh, crease)
        verts = [(p, n, uv(p, side) if uv else t) for p, n, t, side in verts]
        V, I = merged.setdefault((g, mat), ([], []))
        k = len(V); V += verts; I += [i+k for i in idx]
    for (g, mat), (V, I) in merged.items():
        px, py, pz = GROUPS[g][0]
        off = len(blob)
        for p, n, t in V: blob += struct.pack("<8f", p[0]-px, p[1]-py, p[2]-pz, *n, *t)
        ioff = len(blob); blob += struct.pack("<%dI" % len(I), *I)
        parts.append(dict(group=g, material=mat, vertexOffset=off, vertexCount=len(V), indexOffset=ioff, indexCount=len(I)))
        tris += len(I)//3
    doc = dict(groups=[dict(name=k, pivot=v[0], explode=v[1], **({"fold": quat(*FOLD[k])} if k in FOLD else {})) for k, v in GROUPS.items()], materials=MATERIALS, parts=parts)
    json.dump(doc, open(os.path.join(OUT, "moto.json"), "w"), indent=1)
    z = zlib.compressobj(9, zlib.DEFLATED, -15)  # deflate brut, lu tel quel par NSData.decompressed(using: .zlib)
    open(os.path.join(OUT, "moto.bin"), "wb").write(z.compress(bytes(blob))+z.flush())
    print(len(parts), "pièces,", tris, "triangles,", len(blob)//1024, "Ko")
main()
