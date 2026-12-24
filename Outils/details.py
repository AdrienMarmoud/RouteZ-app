# Détails de la Z900 (exécuté par moto.py après z900.py) : visserie, freins, câbles, commandes, moteur, béquille.
def orient(mesh, p, d):
    """Place une pièce construite autour de l'axe z au point p, axe tourné vers d."""
    w = norm(d); u = norm(cross((0, 1, 0) if abs(w[1]) < .9 else (1, 0, 0), w)); v = cross(w, u)
    return mesh.map(lambda q: add(p, add(add(mul(u, q[0]), mul(v, q[1])), mul(w, q[2]))))
def turned(g, mat, p0, p1, prof, seg=20, crease=38):
    """Pièce tournée entre deux points ; prof = [(avancement 0..1, rayon)]."""
    l = sqrt(dot(sub(p1, p0), sub(p1, p0)))
    put(g, mat, orient(lathe([(1e-5, prof[0][0]*l)]+[(r, t*l) for t, r in prof]+[(1e-5, prof[-1][0]*l)], seg=seg), p0, sub(p1, p0)), crease=crease)
def bolt(g, p, d, r=.006, h=None, mat="acier", hexa=False):
    h = h or r*.95
    put(g, mat, orient(lathe([(1e-5, 0), (r*1.35, 0), (r*1.35, h*.22), (1e-5, h*.22)], seg=14), p, d))
    if hexa: put(g, mat, orient(lathe([(1e-5, 0), (r, 0), (r, h*.85), (r*.86, h), (1e-5, h)], seg=6), p, d))
    else:
        put(g, mat, orient(lathe([(r*.50, h*.35), (r*.9, h*.1), (r, h*.2), (r, h*.82), (r*.85, h), (r*.50, h)], seg=14), p, d))
        put(g, "creux", orient(lathe([(1e-5, h*.3), (r*.54, h*.3), (r*.54, h*.62), (1e-5, h*.62)], seg=6), p, d))
def ring(g, mat, p, d, r, t=.003, seg=24):
    put(g, mat, orient(lathe([(r+t*cos(a), t*sin(a)) for a in (2*pi*k/8 for k in range(8))], seg=seg), p, d), crease=80)
def collier(g, p, d, r):
    put(g, "acier", orient(lathe([(r-.001, -.005), (r+.0018, -.005), (r+.0018, .005), (r-.001, .005)], seg=24), p, d))
    put(g, "acier", orient(box((r+.004, 0, 0), .008, .014, .010, 0, .001), p, d))
def cable(g, pts, r=.0035, mat="caoutchouc", bouts="acier", seg=8, smooth=7):
    put(g, mat, tube(pts, r, seg, smooth))
    if bouts:
        for a, b in ((pts[0], pts[1]), (pts[-1], pts[-2])):
            d = norm(sub(b, a)); turned(g, bouts, a, add(a, mul(d, .020)), [(0, r*1.7), (.45, r*1.7), (.5, r*1.35), (1, r*1.35)], 10)
def coil(g, mat, A, B, r, n, wire, seg=7, steps=14):
    _, u, v = frames([A, B])[0]
    put(g, mat, tube([add(lerp(A, B, i/(n*steps)), add(mul(u, r*cos(2*pi*i/steps)), mul(v, r*sin(2*pi*i/steps)))) for i in range(n*steps+1)], wire, seg, 0), crease=70)
def label(g, mat, c, ux, uy, w, h):
    m = Mesh(); ux, uy = norm(ux), norm(uy)
    for u, v in ((0, 0), (0, 1), (1, 1), (1, 0)): m.vert(add(c, add(mul(ux, (u-.5)*w), mul(uy, (.5-v)*h))), (u, v))
    m.quad(0, 1, 2, 3); put(g, mat, m)
def loc(c, rz, x, y): return (c[0]+x*cos(rz)-y*sin(rz), c[1]+x*sin(rz)+y*cos(rz))
def plate(g, mat, c, rz, poly, z0, z1, bevel=.004, k=1, crease=30):
    put(g, mat, extrude([loc(c, rz, x*k, y*k) for x, y in poly], min(z0, z1), max(z0, z1), bevel), crease=crease)

# ---------- étriers ----------
LOBE = [(-.027, -.048), (-.021, -.060), (.012, -.062), (.023, -.054), (.027, -.034), (.024, -.012), (.021, 0), (.024, .012), (.027, .034), (.023, .054), (.012, .062), (-.021, .060), (-.027, .048)]
def etrier(g, c, rz, zd, s, k=1, pistons=(-.029, .029), dehors=1):
    """zd : plan du disque ; s : côté extérieur."""
    for a, b, o in ((.007, .036, 1), (-.007, -.028, 0)):
        plate(g, "carter", c, rz, LOBE, zd+s*a, zd+s*b, .005, k)
        plate(g, "laiton", c, rz, [(-.016, -.040), (.018, -.040), (.018, .040), (-.016, .040)], zd+s*(.0035 if o else -.0035), zd+s*(.0072 if o else -.0072), .0008, k)
    for y in (-.050, 0, .050): put(g, "carter", box((*loc(c, rz, -.021*k, y*k), zd+s*.004), .011*k, .017*k, .030, rz, .002))
    for y in pistons:
        x, y2 = loc(c, rz, .001*k, y*k); f = zd+s*.036
        put(g, "carter", orient(lathe([(1e-5, 0), (.0165*k, 0), (.0165*k, .003), (.0145*k, .005), (.0105*k, .005), (.0095*k, .003), (1e-5, .003)], seg=28), (x, y2, f), (0, 0, s)), crease=25)
        put(g, "acier", orient(lathe([(1e-5, 0), (.0045*k, 0), (.0045*k, .0045), (1e-5, .0045)], seg=6), (x, y2, f), (0, 0, s)))
    put(g, "liseret", box((*loc(c, rz, -.0125*k, 0), zd+s*.0362), .003, .030*k, .0012, rz, .0004))
    for y in (-.055, .055): bolt(g, (*loc(c, rz, -.018*k, y*k), zd+s*.035), (0, 0, s), .0058*k)
    x, y = loc(c, rz, .010*k, .060*k); d = (-sin(rz), cos(rz), 0)
    turned(g, "laiton", (x, y, zd+s*.018), add((x, y, zd+s*.018), mul(d, .022)), [(0, .005), (.4, .005), (.45, .003), (.8, .003), (1, .0038)], 8)
    x, y = loc(c, rz, -.012*k, .060*k); q = (x, y, zd+s*.022)
    bolt(g, add(q, mul(d, .008)), d, .007, .008, hexa=True); turned(g, "laiton", q, add(q, mul(d, .008)), [(0, .0095), (1, .0095)], 16)
    return add(q, mul(d, .004))
for s in (-1, 1):
    q = etrier("fourche", (.615, .385), .42, s*.068, s)
    cable("fourche", [add(q, (-.006, .004, s*.004)), (.580, .500, s*.112), (.555, .620, s*.128), (.515, .760, s*.098), (.500, .800, s*.030)], .0048)
    put("fourche", "carter", beam([(.640, .335, s*.098), (.668, .330, s*.100), (.690, .325, s*.100)], .018, .030, up=(0, 0, 1)))
    put("fourche", "carter", beam([(.610, .435, s*.098), (.650, .420, s*.102)], .016, .026, up=(0, 0, 1)))
put("fourche", "carter", box((.497, .800, 0), .022, .022, .070)); bolt("fourche", (.508, .800, 0), (1, 0, 0), .006)
q = etrier("bras", (-.652, .402), .80, .098, 1, .80, (0,))
cable("bras", [add(q, (0, .003, .004)), (-.62, .470, .135), (-.50, .425, .152), (-.30, .435, .150), (-.10, .455, .138), (-.045, .455, .160)], .0042)
for x, y, z in ((-.50, .417, .147), (-.30, .425, .147)): put("bras", "acier", box((x, y, z), .010, .020, .014, 0, .002))
put("bras", "carter", beam([(-.690, .340, .112), (-.672, .375, .112)], .020, .016, up=(0, 0, 1)))

# couronnes ABS et valves
for g, c, z, r in (("roueAv", FRONT, -.0585, .052), ("roueAr", REAR, .0865, .052)):
    p = [(c[0]+(r if i % 4 < 2 else r-.0045)*cos(2*pi*i/192), c[1]+(r if i % 4 < 2 else r-.0045)*sin(2*pi*i/192)) for i in range(192)]
    put(g, "acier", extrude(p, z-.001, z+.001, .0003))
    a = pi/2+.62; e = (cos(a), sin(a), 0); turned(g, "acier", add(c, mul(e, .192)), add(c, mul(e, .158)), [(0, .0045), (.3, .0045), (.35, .003), (.7, .003), (.72, .0042), (1, .0042)], 10)
    for k in range(3): put(g, "acier", box((c[0]+.2015*cos(-.9+k*.055), c[1]+.2015*sin(-.9+k*.055), .012), .006, .010, .018, -.9+k*.055, .001))
for s in (-1, 1): turned("roueAv", "carter", (FRONT[0], FRONT[1], s*.050), (FRONT[0], FRONT[1], s*.092), [(0, .026), (.5, .026), (.6, .020), (1, .020)], 28)
# capteurs ABS et leurs fils
put("fourche", "plastique", box((.690, .345, -.082), .016, .026, .024, .3, .003)); cable("fourche", [(.688, .355, -.088), (.655, .47, -.128), (.60, .62, -.132), (.53, .78, -.10)], .0026, bouts=None)
# écrou de couronne arrière
for i in range(6):
    a = 2*pi*i/6+.3; bolt("roueAr", (REAR[0]+.055*cos(a), REAR[1]+.055*sin(a), -.1095), (0, 0, -1), .0062, hexa=True)
for i in range(6):
    a = 2*pi*(i+.5)/6+.3; put("roueAr", "creux", disc((REAR[0]+.087*cos(a), REAR[1]+.087*sin(a)), .0125, -.1036, -.0964, 20, .0002))

# ---------- fourche et té ----------
ax = norm((ux, uy, 0))
for s in (-1, 1):
    z = s*.106
    turned("fourche", "caoutchouc", fk(.612, z), fk(.632, z), [(0, .0245), (.6, .0265), (1, .0225)], 24)
    for a, b in ((.555, .560), (.978, .984)): turned("fourche", "acier", fk(a, z), fk(b, z), [(0, .0285), (1, .0285)], 28)
    t = fk(.985, z); turned("fourche", "carter", t, add(t, mul(ax, .010)), [(0, .0255), (.7, .0255), (1, .0225)], 28)
    turned("fourche", "bleu", add(t, mul(ax, .010)), add(t, mul(ax, .019)), [(0, .0135), (.8, .0135), (1, .0115)], 6)
    turned("fourche", "laiton", add(t, mul(ax, .019)), add(t, mul(ax, .024)), [(0, .0055), (1, .0045)], 12)
    for h in (.775, .955): bolt("fourche", fk(h-.004, s*.150, -.030) if h < .9 else fk(h, s*.146, -.028), (-uy, ux, s*.25), .0055)
    for y in (.316, .350): bolt("fourche", (fk(y, 0)[0]-.030, y+.010, s*.112), (-1, -.4, 0), .0052)
    put("fourche", "clignotant", orient(disc((0, 0), .017, 0, .006, 24, .002), fk(.700, s*.134), (0, 0, s)))
    put("fourche", "noir", orient(lathe([(.0165, 0), (.020, 0), (.020, .007), (.0165, .007)], seg=24), fk(.700, s*.133), (0, 0, s)))
    for x, y in ((.625, .598), (.765, .606)): bolt("fourche", (x, y, s*.0745), (0, .2, s), .005)
c = add(fk(.965, 0, -.030), mul(ax, .012)); turned("fourche", "acier", c, add(c, mul(ax, .016)), [(0, .021), (.35, .021), (.4, .0165), (1, .0155)], 6)
put("fourche", "carter", orient(lathe([(1e-5, 0), (.021, 0), (.021, .028), (.017, .034), (1e-5, .034)], seg=28), fk(.962, 0, .022), ax)); c = add(fk(.962, 0, .022), mul(ax, .034))
put("fourche", "acier", orient(disc((0, 0), .012, 0, .003, 20, .001), c, ax)); put("fourche", "creux", orient(box((0, 0, .003), .012, .0028, .0012), c, ax))
put("fourche", "acier", orient(box((0, 0, .018), .010, .0022, .034, 0, .0006), c, ax)); put("fourche", "plastique", orient(box((0, 0, .046), .024, .008, .026, 0, .003), c, ax))

# ---------- poste de pilotage ----------
label("fourche", "ecran", (.4383, 1.0346, 0), (0, 0, 1), (.022, .060, 0), .128, .060)
for z in (-.045, -.030, .030, .045): put("fourche", "caoutchouc", orient(box((0, 0, 0), .010, .005, .003, 0, .001), (.4300, 1.0025, z), (-.94, .34, 0)))
for s in (-1, 1):
    bar = lambda z: (.325-.025*(z-.24)/.135, 1.060-.005*(z-.24)/.135, s*z) if z > .24 else lerp((.325, 1.060, s*.24), (.385, 1.035, s*.11), (.24-z)/.13)
    # poignée striée, embout
    a, b = bar(.258), bar(.378); n = 26
    turned("fourche", "caoutchouc", a, b, [(0, .021), (.03, .021), (.04, .0178)]+[(.05+.90*(k+q)/n, .0178+(.0012 if q in (.3, .6) else 0)) for k in range(n) for q in (.05, .3, .6, .85)]+[(.96, .0178), (.97, .020), (1, .020)], 24, 30)
    turned("fourche", "acier", bar(.384), bar(.410), [(0, .0125), (.1, .0165), (.75, .0175), (1, .013)], 24); bolt("fourche", bar(.410), sub(bar(.41), bar(.38)), .005)
    # brides de guidon
    for x in (-.013, .013): bolt("fourche", (.392+x, 1.0555, s*.045), (0, 1, 0), .0052)
    put("fourche", "carter", box((.392, 1.046, s*.045), .044, .018, .030, 0, .006))
    # levier à lame, bille et molette
    pv = (.352, 1.052, s*.222)
    put("fourche", "acier", beam([pv, (.378, 1.050, s*.258), (.386, 1.046, s*.310), (.374, 1.043, s*.360), (.366, 1.042, s*.392)], [.018, .015, .012, .011, .010], [.011, .009, .0075, .007, .008], up=(0, 1, 0), smooth=7, bevel=.35), crease=50)
    put("fourche", "acier", lathe([(1e-5, -.0085)]+[(.0085*cos(t), .0085*sin(t)) for t in (-pi/2+pi*k/8 for k in range(1, 8))]+[(1e-5, .0085)], (.365, 1.042, s*.396), 14), crease=80)
    put("fourche", "carter", orient(disc((0, 0), .011, -.010, .010, 20, .002), pv, (0, 1, 0))); bolt("fourche", add(pv, (0, .010, 0)), (0, 1, 0), .006, hexa=True)
    put("fourche", "bleu" if s < 0 else "vert", orient(lathe([(1e-5, 0), (.009, 0), (.009, .006), (1e-5, .006)], seg=10), (.368, 1.058, s*.238), (0, 1, 0)))
    put("fourche", "carter", beam([(.330, 1.060, s*.205), (.352, 1.054, s*.212)], .024, .024, bevel=.3))
    for y in (-.009, .009): bolt("fourche", (.314, 1.060+y, s*.205), (-1, 0, 0), .0042)
    # commodo et boutons, face au pilote
    put("fourche", "plastique", beam([(.329, 1.062, s*.219), (.326, 1.061, s*.250)], .046, .044, bevel=.22))
    B = lambda y, z, w, h, m, t=.007: put("fourche", m, box((.3035, y, s*z), t, h, w, 0, .0015))
    if s > 0: B(1.074, .234, .016, .012, "rouge", .010); B(1.052, .234, .012, .010, "caoutchouc")
    else: B(1.076, .235, .018, .008, "caoutchouc"); B(1.062, .232, .010, .009, "gris", .012); B(1.062, .244, .007, .007, "caoutchouc"); B(1.048, .236, .014, .008, "jaune")
    # pied de rétroviseur
    turned("fourche", "carter", (.345, 1.062, s*.213), (.345, 1.082, s*.214), [(0, .011), (.6, .011), (.7, .0085), (1, .0085)], 6)
    turned("fourche", "caoutchouc", (.376, 1.176, s*.322), (.378, 1.186, s*.345), [(0, .0075), (.5, .0125), (1, .010)], 16)
# maître-cylindre et bocal de frein
turned("fourche", "carter", (.352, 1.066, .150), (.352, 1.060, .212), [(0, .009), (.1, .012), (.8, .012), (.9, .015), (1, .015)], 18)
put("fourche", "carter", beam([(.352, 1.066, .175), (.366, 1.080, .172)], .014, .012))
turned("fourche", "bocal", (.372, 1.074, .168), (.372, 1.106, .168), [(0, .015), (.1, .0205), (.9, .0205), (1, .0205)], 28)
turned("fourche", "plastique", (.372, 1.106, .168), (.372, 1.119, .168), [(0, .0235), (.7, .0235), (1, .020)], 14); bolt("fourche", (.372, 1.119, .168), (0, 1, 0), .003)
cable("fourche", [(.352, 1.066, .148), (.395, 1.050, .118), (.450, .985, .078), (.500, .880, .050), (.497, .812, .015)], .0048)
# câbles : embrayage à gauche, accélérateur à droite, faisceaux
cable("fourche", [(.360, 1.052, -.205), (.405, 1.040, -.165), (.470, .970, -.112), (.470, .870, -.080), (.410, .790, -.085)], .0042)
for d in (0, .011): cable("fourche", [(.335, 1.045-d, .218), (.400, 1.015-d, .165), (.468, .950-d, .108), (.462, .860-d, .078), (.400, .800-d, .080)], .0036)
for s in (-1, 1): cable("fourche", [(.330, 1.040, s*.226), (.378, 1.012, s*.130), (.420, .985, s*.070), (.450, .940, s*.040)], .0045, bouts=None)
for s in (-1, 1): put("fourche", "caoutchouc", orient(disc((0, 0), .0155, -.004, .004, 16), (.358, 1.047, s*.165), (.4, -.2, -s)))

# ---------- réservoir ----------
cap = (.215, 1.0275, 0)
put("reservoir", "carter", orient(lathe([(.0235, 0), (.040, 0), (.040, .005), (.037, .0075), (.0245, .0075)], seg=48), cap, (0, 1, 0)))
put("reservoir", "acier", orient(lathe([(1e-5, 0), (.0225, 0), (.0225, .0085), (.021, .0100), (1e-5, .0100)], seg=40), cap, (0, 1, 0)))
for i in range(7):
    a = 2*pi*i/7; bolt("reservoir", add(cap, (.0315*cos(a), .0072, .0315*sin(a))), (0, 1, 0), .0028)
put("reservoir", "carter", box(add(cap, (-.004, .0108, 0)), .016, .003, .022, 0, .001)); put("reservoir", "creux", box(add(cap, (-.004, .0124, 0)), .010, .0012, .0022, 0, .0003))
for s in (-1, 1): bolt("reservoir", (-.088, .838, s*.030), (-.8, .6, 0), .005)

# ---------- habillage : vis ----------
for s, g in ((1, "ecopeD"), (-1, "ecopeG")):
    for p in ((.335, .840, .2035), (.430, .8095, .2165), (.485, .7095, .2125), (.100, .726, .1735), (.215, .776, .1915)): bolt(g, (p[0], p[1], s*p[2]), (0, .1, s), .0055, mat="carter")
    # ouïes d'écope
    for k in range(4): put(g, "creux", beam([(.300+k*.026, .872-k*.004, s*.2035), (.312+k*.026, .846-k*.004, s*.2065)], .004, .006, up=(0, 0, 1)))
for s in (-1, 1):
    for x, y, z in ((-.345, .7585, .1385), (-.600, .879, .1015), (-.205, .738, .1405)): bolt("arriere", (x, y, s*z), (0, -.4, s), .0055, mat="carter")
    put("arriere", "carter", tube([(-.50, .925, s*.112), (-.60, .955, s*.106), (-.72, .974, s*.090)], .007, 10)); 
# coutures et sangle de selle
def couture(st, k, e=2.8, mid=.5, pas=.011):
    pts = spline(st, 12); q = [(x, b+(t-b)*mid+(t-b)*(1-mid)*(1-k**e)**(1/e)+.0008, w*k) for x, t, b, w in pts]
    acc = 0
    for a, b in zip(q, q[1:]):
        l = sqrt(dot(sub(b, a), sub(b, a))); n = max(1, round(l/pas))
        for i in range(n):
            A, B = lerp(a, b, i/n), lerp(a, b, (i+.62)/n); m = tube([A, B], .0011, 5, 0); put("selle", "couture", m, both=True)
couture([(-.10, .838, .775, .105), (-.20, .832, .770, .135), (-.30, .850, .785, .140), (-.385, .895, .820, .125)], .80)
couture([(-.46, .962, .895, .100), (-.58, .985, .915, .098), (-.72, 1.000, .945, .080)], .80)

# ---------- arrière ----------
put("arriere", "noir", body([(-.900, .992, .935, .050), (-.945, .990, .944, .048), (-.957, .986, .950, .042)], 4, 28, 4))
for a, b in (((.979, -.034), (.979, .034)), ((.979, .034), (.957, -.034)), ((.957, -.034), (.957, .034))):
    put("arriere", "feu", beam([(-.9585, a[0], a[1]), (-.9585, b[0], b[1])], .006, .006, up=(1, 0, 0)))
pu = norm((.080, .120, 0)); pn = (-pu[1], pu[0], 0); pc = add((-.970, .825, 0), mul(pn, .0050))
label("arriere", "plaque", pc, (0, 0, -1) if False else (0, 0, 1), pu, .170, .112)
for z in (-.055, .055): bolt("arriere", add(pc, add(mul(pu, .046), (0, 0, z))), pn, .0045)
put("arriere", "plastique", box((-.950, .905, 0), .030, .018, .070, -.4, .004)); put("arriere", "led", box((-.962, .895, 0), .006, .004, .040, -.4, .001))
put("arriere", "rouge", orient(disc((0, 0), .022, 0, .005, 28, .002), add(add((-.970, .825, 0), mul(pu, -.092)), mul(pn, .004)), pn))
put("arriere", "plastique", beam([add((-.970, .825, 0), mul(pu, -.06)), add((-.970, .825, 0), mul(pu, -.115))], .050, .005))

# ---------- cadre : soudures, fixations, platines ----------
for s in (-1, 1):
    for p, d, r in (((.02, .520, .150), (.3, 1, 0), .0205), ((-.055, .698, .155), (0, 1, 0), .0115), ((-.036, .596, .152), (0, 1, 0), .0115), ((.118, .666, .166), (1, -.2, 0), .0145), ((.026, .557, .158), (1, -.5, 0), .0175),
                    ((-.24, .745, .140), (1, -.3, .1), .0145), ((.045, .240, .128), (0, 1, 0), .0205), ((.36, .705, .140), (.5, .8, 0), .0150)):
        ring("cadre", "vert", (p[0], p[1], s*p[2]), (d[0], d[1], s*d[2]), r, .0024, 22)
    for p, z in (((.185, .615), .176), ((.03, .335), .176), ((.03, .44), .176)): put("cadre", "acier", orient(lathe([(.012, 0), (.0185, 0), (.0185, .003), (.012, .003)], seg=24), (*p, s*z), (0, 0, s)))
    bolt("cadre", (.330, .752, s*.186), (0, .3, s), .009, hexa=True); bolt("cadre", (.262, .690, s*.199), (0, .3, s), .008, hexa=True)
    # platine ajourée en aluminium
    A, Bp, C, D = (-.170, .438), (-.055, .456), (.012, .428), (-.085, .345)
    for p, q in ((A, Bp), (Bp, C), (C, D), (D, A), (Bp, D)): put("cadre", "gris", beam([(*p, s*.182), (*q, s*.182)], .012, .019, up=(0, 0, 1), bevel=.25))
    for p in (A, Bp, C, D): put("cadre", "gris", disc(p, .0155, s*.175, s*.189, 20, .002))
    for p in (Bp, C, A): bolt("cadre", (*p, s*.189), (0, 0, s), .0068)
    # protège-talon en carbone
    put("cadre", "carbone", extrude([(-.158, .428), (-.075, .442), (-.092, .372), (-.140, .395)], s*.172, s*.176, .001), uv=lambda p, sd: (p[0]*14, p[1]*14))
    # repose-pied à crans
    turned("cadre", "acier", (-.085, .345, s*.196), (-.085, .345, s*.276), [(0, .0125), (.10, .0125)]+[(.12+.80*(k+q)/11, .0125+(.0028 if q > .4 else 0)) for k in range(11) for q in (.1, .45, .8)]+[(.95, .014), (1, .011)], 16, 25)
    put("cadre", "carter", box((-.085, .345, s*.196), .026, .030, .014, .3, .004))
    turned("cadre", "acier", (-.085, .335, s*.266), (-.085, .312, s*.268), [(0, .004), (.7, .004), (1, .006)], 8)
    put("cadre", "caoutchouc", tube([(.10, .322, s*.212), (.10, .322, s*.250)], .0095, 14))
    # repose-pied passager
    turned("cadre", "caoutchouc", (-.336, .566, s*.195), (-.350, .570, s*.268), [(0, .012)]+[(.05+.9*(k+q)/9, .0128+(.002 if q > .4 else 0)) for k in range(9) for q in (.1, .45, .8)]+[(1, .012)], 14, 25)
    bolt("cadre", (-.33, .565, s*.183), (0, 0, s), .007)
# sélecteur : biellette à rotules
for p, q in (((.055, .316, -.222), (.006, .388, -.190)),):
    turned("cadre", "acier", p, q, [(0, .003), (.18, .003), (.2, .005), (.32, .005), (.34, .0038), (.66, .0038), (.68, .005), (.8, .005), (.82, .003), (1, .003)], 8)
    for e in (p, q): put("cadre", "carter", orient(disc((0, 0), .009, -.005, .005, 18, .002), e, (0, 0, 1))); bolt("cadre", add(e, (0, 0, -.005)), (0, 0, -1), .0045, hexa=True)
put("cadre", "carter", beam([(.006, .388, -.180), (.045, .392, -.172)], .010, .014, up=(0, 0, 1)))
# maître-cylindre arrière, durite et bocal
turned("cadre", "carter", (-.030, .405, .200), (-.048, .470, .200), [(0, .008), (.1, .0115), (.75, .0115), (.8, .014), (1, .014)], 18)
turned("cadre", "acier", (-.018, .352, .200), (-.030, .405, .200), [(0, .004), (1, .004)], 8)
turned("cadre", "bocal", (-.055, .488, .176), (-.052, .530, .176), [(0, .012), (.12, .0175), (1, .0175)], 24); turned("cadre", "plastique", (-.052, .530, .176), (-.051, .543, .176), [(0, .020), (.7, .020), (1, .017)], 14)
cable("cadre", [(-.055, .486, .176), (-.066, .468, .186), (-.050, .455, .196)], .005, bouts=None)

# ---------- moteur ----------
for k in range(6): cyl(.498+k*.0165, .503+k*.0165, .384, .200, "moteur")
for s in (-1, 1):
    # plan de joint, nervures et vis de carter
    put("moteur", "moteur", beam([(-.012, .418, s*.1445), (.398, .372, s*.1445)], .006, .010, up=(0, 0, 1)))
    for x0, y0, x1, y1 in ((.02, .30, .06, .345), (.06, .27, .085, .30), (.215, .245, .215, .300), (.255, .243, .262, .320), (.350, .27, .345, .34), (.385, .31, .365, .375), (.33, .505, .33, .465), (.10, .53, .12, .495), (.17, .53, .18, .492)):
        put("moteur", "moteur", beam([(x0, y0, s*.1445), (x1, y1, s*.1445)], .008, .014, up=(0, 0, 1)))
    for p in ((.045, .285), (.13, .250), (.235, .250), (.315, .252), (.385, .310), (.388, .400), (.345, .495), (.215, .522), (.120, .528), (.020, .485)): bolt("moteur", (*p, s*.1445), (0, 0, s), .0058)
    # vis du couvre-culasse et passages d'eau
    for t in (.12, .38, .62, .88): bolt("moteur", (.225+.16*t, .722, s*.176), (0, .3, s), .0055)
    # brides, écrous et cordons de soudure des collecteurs
for z in (-.145, -.05, .05, .145):
    put("echappement", "acier", orient(extrude([(-.034, 0), (-.026, .016), (0, .026), (.026, .016), (.034, 0), (.026, -.016), (0, -.026), (-.026, -.016)], 0, .007, .001), (.345, .601, z), (.9, -.42, 0)))
    for d in (-.028, .028): bolt("echappement", (.351, .598, z+d), (.9, -.42, 0), .0052, .009, hexa=True)
    ring("echappement", "titane", (.440, .470, z), (0, 1, 0), .0195, .0016); ring("echappement", "titane", (.425, .330, z*.92), (.1, 1, 0), .0195, .0016); ring("echappement", "titane", (.4165, .560, z*1.02), (.3, -.9, 0), .0195, .0016)
ring("echappement", "titane", (-.03, .1555, .045), (1, 0, -.6), .0275, .0018); ring("echappement", "titane", (-.215, .185, .155), (-.7, .6, .5), .0275, .0018)
bolt("echappement", (-.142, .197, .111), (0, 1, 0), .0052, hexa=True); collier("echappement", (-.272, .280, .187), sub((-.285, .300, .190), (-.250, .235, .178)), .029)
# sonde lambda
turned("echappement", "acier", (.02, .178, .045), (.015, .222, .062), [(0, .009), (.25, .009), (.3, .0062), (1, .0062)], 10); cable("echappement", [(.015, .222, .062), (-.01, .30, .10), (-.03, .40, .11)], .003, bouts=None)
# vis du silencieux : colliers rivetés
Ea = norm(sub(E1, E0)); Ew = norm(cross((0, 0, 1), Ea)); Ev = norm(cross(Ea, Ew)); Ev = Ev if Ev[2] > 0 else mul(Ev, -1)
for t in (.075, .795):
    for k in (-.032, 0, .032): bolt("echappement", add(add(lerp(E0, E1, t), mul(Ev, .0585 if t < .5 else .0615)), mul(Ew, k)), Ev, .0035)
# couvercle d'embrayage : jonc, nervures, bouchon d'huile, hublot
ring("moteur", "acier", (.130, .395, .2035), (0, 0, 1), .078, .0016, 56)
for i in range(18):
    a = 2*pi*i/18; put("moteur", "moteur", beam([(.130+.034*cos(a), .395+.034*sin(a), .2055), (.130+.070*cos(a), .395+.070*sin(a), .2055)], .004, .004, up=(0, 0, 1)))
turned("moteur", "plastique", (.218, .318, .150), (.218, .318, .196), [(0, .019), (.75, .019), (.8, .016), (1, .015)], 28); put("moteur", "plastique", box((.218, .318, .199), .030, .008, .010, .5, .002))
put("moteur", "chrome", orient(lathe([(.0125, 0), (.0175, 0), (.0175, .008), (.0125, .008)], seg=28), (.075, .278, .1445), (0, 0, 1))); put("moteur", "huile", disc((.075, .278), .013, .145, .150, 24, .001))
ring("moteur", "acier", (.300, .405, .188), (0, 0, 1), .043, .0014, 40)
ring("moteur", "acier", (.250, .395, -.1985), (0, 0, 1), .064, .0015, 48)
for i in range(12):
    a = 2*pi*i/12; put("moteur", "moteur", beam([(.250+.026*cos(a), .395+.026*sin(a), -.2005), (.250+.056*cos(a), .395+.056*sin(a), -.2005)], .004, .004, up=(0, 0, 1)))
for i in range(5):
    a = 2*pi*i/5+.5; put("moteur", "creux", disc((.075+.036*cos(a), .415+.036*sin(a)), .010, -.1642, -.1675, 18, .0004))
# commande d'embrayage
put("moteur", "acier", beam([(.150, .505, .160), (.195, .520, .168)], .012, .006, up=(0, 0, 1))); put("moteur", "carter", orient(disc((0, 0), .011, -.012, .014, 18), (.150, .505, .160), (0, 0, 1)))
cable("moteur", [(.195, .520, .168), (.262, .555, .222), (.330, .640, .222), (.390, .740, .165)], .0042)
# bobines, rampe d'injection, injecteurs
for z in (-.14, -.05, .05, .14):
    turned("moteur", "caoutchouc", (.287, .722, z), (.303, .776, z), [(0, .019), (.3, .019), (.35, .0145), (.8, .0145), (.85, .018), (1, .018)], 16)
    cable("moteur", [(.303, .776, z), (.280, .792, z*.95), (.240, .800, z*.8)], .003, bouts=None)
    turned("moteur", "acier", (.150, .688, z*.94), (.166, .722, z*.94), [(0, .006), (.5, .006), (.55, .009), (1, .009)], 12); put("moteur", "vert", box((.176, .716, z*.94), .014, .012, .014, .3, .002))
    collier("moteur", (.150, .661, z*.94), (1, -.1, 0), .0285)
put("moteur", "acier", tube([(.166, .726, -.165), (.166, .726, .165)], .0075, 12))
# durites : colliers
for p, d, r in (((.436, .452, .180), (-1, -1.2, 1.2), .017), ((.405, .4315, .2075), (-1, 0, 0), .017), ((.315, .485, .190), (-.8, .9, -.3), .017), ((.405, .683, -.158), (-1, .1, -1), .017), ((.312, .635, -.205), (-.6, -.8, 0), .017)): collier("moteur", p, d, r)
# démarreur, pompe à eau
turned("moteur", "acier", (.060, .555, -.11), (.060, .555, .06), [(0, .024), (.05, .030), (.7, .030), (.72, .026), (1, .026)], 26)
turned("moteur", "carter", (.330, .300, -.130), (.330, .300, -.172), [(0, .038), (.6, .038), (.8, .030), (1, .016)], 30); put("moteur", "caoutchouc", tube([(.330, .300, -.165), (.365, .335, -.190), (.400, .430, -.190), (.430, .470, -.150)], .0135, 14)); collier("moteur", (.350, .318, -.181), (1, 1, -.7), .0135)
for i in range(4): bolt("moteur", (.330+.034*cos(pi/4+i*pi/2), .300+.034*sin(pi/4+i*pi/2), -.154), (0, 0, -1), .0045)
# radiateur : boîtes latérales, bouchon, ventilateur, vis
R = lambda h, z, o=0: (.478-.36*h+.93*o, .575+.93*h+.36*o, z)
for s in (-1, 1):
    put("moteur", "plastique", beam([R(-.125, s*.158), R(.125, s*.158)], .022, .036, up=(1, 0, 0), bevel=.35))
    for h in (-.115, .115): bolt("moteur", R(h, s*.158, .018), (.93, .36, 0), .005)
    for k in range(9): put("moteur", "plastique", beam([R(-.108+k*.027, s*.147, .0165), R(-.108+k*.027, 0, .0165)], .0022, .0030, up=(0, 1, 0)))
for k in range(7): put("moteur", "plastique", beam([R(-.112, -.12+k*.04, .0165), R(.112, -.12+k*.04, .0165)], .0022, .0030, up=(1, 0, 0)))
turned("moteur", "acier", R(.128, .115), R(.158, .115), [(0, .012), (.4, .012), (.45, .019), (.85, .019), (1, .015)], 20)
put("moteur", "plastique", orient(lathe([(.080, 0), (.090, 0), (.090, .024), (.080, .024)], seg=36), R(0, 0, -.040), (.93, .36, 0)))
turned("moteur", "plastique", R(0, 0, -.052), R(0, 0, -.018), [(0, .024), (.8, .024), (1, .018)], 20)
# bas moteur : bouchon de vidange, filtre strié
turned("moteur", "carter", (.385, .275, -.040), (.385, .275, .040), [(0, .030)]+[(.04+.92*(k+q)/10, .0365 if q > .4 else .0345) for k in range(10) for q in (.1, .45, .85)]+[(1, .030)], 30, 25)
for s in (-1, 1):
    for p in ((.120, .222, .1545), (.330, .273, .1595)): bolt("moteur", (p[0], p[1], s*p[2]), (0, 0, s), .0055)

# ---------- bras oscillant ----------
for s in (-1, 1):
    put("bras", "acier", tube([(-.775, .315, s*.128), (-.822, .311, s*.128)], .0045, 10)); bolt("bras", (-.808, .312, s*.128), (-1, 0, 0), .0085, hexa=True)
    for k in range(6): put("bras", "creux", box((-.765+k*.012, .331, s*.1484), .0012, .007 if k % 2 else .011, .0008, 0, .0002))
    turned("bras", "chrome", (*REAR[:2], s*.148), (*REAR[:2], s*.164), [(0, .023), (.25, .023), (.3, .0175), (1, .0165)], 6)
    ring("bras", "carter", (-.20, .41, s*.090), (0, 0, 1), .042, .003, 26)
    turned("bras", "acier", (PIV[0], PIV[1], s*.170), (PIV[0], PIV[1], s*.188), [(0, .020), (.4, .020), (.45, .015), (1, .0145)], 6)
    put("bras", "carter", beam([(-.30, .335, s*.120), (-.46, .322, s*.122)], .010, .012)); bolt("bras", (-.655, .345, s*.143), (0, 0, s), .0055)
for x, y in ((-.18, .511), (-.45, .476), (-.66, .451)): bolt("bras", (x, y, -.128), (0, 0, -1), .0052)
for x, y, z in ((-.33, .52, .087), (-.40, .652, .070), (-.40, .652, -.070)): bolt("bras", (x, y, z), (0, 1, 0) if y > .6 else (0, 0, 1), .0055)
# amortisseur : bagues, œillets, vis de détente, bielles
A, B = (-.27, .60, .045), (.0, .555, .045); dA = norm(sub(B, A))
for t in (.665, .70): put("bras", "acier", orient(lathe([(.020, 0), (.0365, 0), (.0365, .007), (.020, .007)], seg=12), lerp(A, B, t), dA))
put("bras", "acier", orient(lathe([(.010, 0), (.036, 0), (.036, .005), (.010, .005)], seg=28), lerp(A, B, .05), dA))
for p in (A, B): put("bras", "carter", orient(disc((0, 0), .021, -.016, .016, 26, .003), p, (0, 0, 1))); bolt("bras", add(p, (0, 0, .016)), (0, 0, 1), .009, hexa=True)
turned("bras", "carter", (-.10, .605, .060), (.0, .588, .060), [(0, .012), (.08, .0165), (.92, .0165), (1, .012)], 22); put("bras", "bleu", orient(disc((0, 0), .010, 0, .006, 10), (-.10, .605, .060), mul(dA, -1)))
for z in (.015, .078): put("bras", "acier", beam([(-.27, .60, z), (-.225, .500, z), (-.20, .425, z)], .007, .024, up=(0, 0, 1), smooth=4))
# pignon de sortie de boîte
p = [(sp[0]+(.040 if i % 4 in (1, 2) else .034)*cos(2*pi*i/60), sp[1]+(.040 if i % 4 in (1, 2) else .034)*sin(2*pi*i/60)) for i in range(60)]
put("bras", "acier", extrude(p, -.103, -.097, .001))

# ---------- béquille latérale : groupe à part, repliée par l'appli quand la moto roule ----------
K = GROUPS["bequille"][0]
put("cadre", "carter", beam([(.045, .285, -.128), (.028, .268, -.134)], .034, .030)); put("cadre", "plastique", box((.034, .284, -.150), .022, .018, .012, .3, .003))
cable("cadre", [(.034, .290, -.152), (.020, .33, -.155), (.012, .40, -.148)], .0026, bouts=None)
put("bequille", "carter", orient(disc((0, 0), .017, -.013, .013, 26, .003), K, (0, 0, 1))); bolt("bequille", add(K, (0, 0, -.013)), (0, 0, -1), .0085, hexa=True)
J1, J2 = (-.020, .135, -.182), (-.052, .024, -.230)
put("bequille", "carter", tube([K, J1, J2], lambda t: .0125-.003*t, 16)); ring("bequille", "carter", lerp(K, J1, .25), sub(J1, K), .0125, .0022)
put("bequille", "carter", box((-.055, .014, -.236), .066, .009, .046, 0, .003)); put("bequille", "caoutchouc", box((-.055, .0085, -.236), .058, .004, .038, 0, .001))
put("bequille", "carter", tube([J1, add(J1, (-.026, -.006, -.018))], .0045, 8))
Sa, Sb = add(K, (.012, .004, -.022)), add(J1, (.010, .030, -.012)); coil("bequille", "acier", lerp(Sa, Sb, .15), lerp(Sa, Sb, .85), .0055, 14, .0012, 5, 10); put("bequille", "acier", tube([Sa, Sb], .0014, 6))
