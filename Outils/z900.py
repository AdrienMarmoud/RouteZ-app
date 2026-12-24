# Description de la Z900 d'Adrien (exécuté par moto.py).
def M(c, metal, rough, **k): return dict(color=c, metal=metal, rough=rough, **k)
MATERIALS = {
    "reservoir": M([1, 1, 1], .55, .30, texture="reservoir"),
    "carenage": M([1, 1, 1], .35, .28, texture="carenage"),
    "gris": M([.36, .345, .33], .85, .34),
    "noir": M([.018, .018, .02], .2, .22),
    "plastique": M([.028, .028, .03], 0, .62),
    "moteur": M([.045, .045, .048], .55, .42),
    "carter": M([.03, .03, .033], .6, .30),
    "vert": M([.36, .58, .03], .55, .32),
    "liseret": M([.55, .85, .02], 0, .45, glow=.25),
    "pneu": M([1, 1, 1], 0, .85, texture="pneu"),
    "acier": M([.62, .62, .63], .9, .36),
    "chrome": M([.82, .82, .84], 1, .10),
    "titane": M([.40, .32, .255], 1, .33),
    "carbone": M([1, 1, 1], .25, .30, texture="carbone"),
    "etiquette": M([1, 1, 1], 0, .45, texture="etiquette"),
    "fourreau": M([1, 1, 1], .2, .30, texture="fourreau"),
    "selle": M([.022, .022, .024], 0, .80),
    "radiateur": M([1, 1, 1], .4, .6, texture="radiateur"),
    "miroir": M([.75, .80, .85], 1, .04),
    "phare": M([.85, .92, 1], 0, .15, glow=.9),
    "feu": M([.65, .01, .01], 0, .25, glow=.7),
    "ecran": M([.03, .10, .06], 0, .15, glow=.8),
    "clignotant": M([.62, .40, .22], .1, .2),
    "optique": M([.30, .32, .35], .9, .18),
}
def livery(p, right):
    u = (p[0]+1.1)/2 if right else (.9-p[0])/2
    v = (1.1-p[1])/.6*.5
    return (u, min(max(v, .002), .498)+(0 if right else .5))

# ---------- roues ----------
def tyre(c, R, W):
    rim, h = .2159, R-.2159
    pr = [(rim-.004, -W*.36), (rim+.012, -W*.40), (rim+h*.35, -W*.485), (rim+h*.62, -W*.50), (R-h*.24, -W*.455), (R-h*.12, -W*.36),
          (R-h*.035, -W*.21), (R, 0)]
    pr = pr+[(r, -z) for r, z in reversed(pr[:-1])]
    out = spline(pr, 3)
    return lathe(out+[(rim-.004, 0)], c, 96)

def wheel(g, c, R, W, hub):
    put(g, "pneu", tyre(c, R, W), crease=60)
    w, r0 = W*.40, .2159
    put(g, "noir", lathe([(r0+.002, -w), (r0+.006, -w+.004), (r0-.004, -w+.012), (r0-.016, -w*.55), (r0-.026, 0), (r0-.016, w*.55), (r0-.004, w-.012),
                          (r0+.006, w-.004), (r0+.002, w), (r0-.010, w), (r0-.022, w*.62), (r0-.040, .012), (r0-.040, -.012), (r0-.022, -w*.62), (r0-.010, -w)], c, 96))
    for s in (-1, 1):
        for a in (.35, .35+pi):
            put(g, "liseret", lathe([(r0-.011, s*(w-.001)), (r0-.011, s*(w+.002)), (r0-.002, s*(w+.002)), (r0-.002, s*(w-.001))], c, 48, a, a+2.35))
    put(g, "noir", lathe([(.012, -hub), (.030, -hub), (.036, -hub*.8), (.030, -hub*.3), (.030, hub*.3), (.036, hub*.8), (.030, hub), (.012, hub)], c, 32))
    for i in range(5):
        a = 2*pi*i/5+pi/2; d = lambda r, da=0: (c[0]+r*cos(a+da), c[1]+r*sin(a+da), c[2])
        put(g, "noir", beam([d(.024), d(.09), d(.15), d(.190)], [.030, .022, .019, .032], [.052, .030, .024, .040], up=(0, 0, 1), smooth=4, bevel=.3))
    put(g, "acier", disc(c, .013, -hub-.03, hub+.03, 20))

def rotor(g, c, R, z, inner, holes=True):
    n = 160; a = lambda i: 2*pi*i/n
    def ring(z):
        return [(c[0]+(R*(1-.060*(.5+.5*cos(10*a(i)))**2))*cos(a(i)), c[1]+(R*(1-.060*(.5+.5*cos(10*a(i)))**2))*sin(a(i)), z) for i in range(n)]
    def hole(z): return [(c[0]+inner*cos(a(i)), c[1]+inner*sin(a(i)), z) for i in range(n)]
    put(g, "acier", loft([hole(z-.0025), ring(z-.0025), ring(z+.0025), hole(z+.0025), hole(z-.0025)], caps=False))
    for i in range(40):
        t = 2*pi*i/40; r = inner+(R*.95-inner)*(.22+.28*(i % 3))
        put(g, "plastique", disc((c[0]+r*cos(t), c[1]+r*sin(t)), .0036, z-.0029, z+.0029, 8, .0002))
    for i in range(10):
        t = 2*pi*i/10
        put(g, "carter", beam([(c[0]+.035*cos(t), c[1]+.035*sin(t), z), (c[0]+(inner+.004)*cos(t+.16), c[1]+(inner+.004)*sin(t+.16), z)], .016, .006, up=(0, 0, 1)))
        put(g, "acier", disc((c[0]+(inner+.002)*cos(t+.16), c[1]+(inner+.002)*sin(t+.16)), .0065, z-.005, z+.005, 12, .001))
    put(g, "carter", disc(c, .042, z-.006, z+.006, 28))

wheel("roueAr", REAR, .315, .180, .075)
rotor("roueAr", REAR, .125, .098, .088)
wheel("roueAv", FRONT, .300, .120, .050)
for s in (-1, 1): rotor("roueAv", FRONT, .150, s*.068, .108)
# couronne et chaîne (à gauche)
teeth = []
for i in range(44*4):
    a = 2*pi*i/(44*4); r = .110+(.007 if i % 4 in (1, 2) else 0); teeth.append((REAR[0]+r*cos(a), REAR[1]+r*sin(a)))
put("roueAr", "acier", extrude(teeth, -.103, -.097, .001))
put("roueAr", "carter", disc(REAR, .070, -.110, -.092, 32))

# ---------- bras oscillant, amortisseur, chaîne ----------
PIV = (.015, .425)
for s in (-1, 1):
    put("bras", "carter", beam([(PIV[0]+.02, PIV[1], s*.105), (-.16, .405, s*.125), (-.42, .355, s*.128), (-.80, .312, s*.128)],
                               [.034, .036, .034, .026], [.085, .088, .072, .052], smooth=5, bevel=.28))
    put("bras", "acier", box((-.735, .315, s*.144), .075, .040, .008))
    put("bras", "chrome", disc((REAR[0], REAR[1]), .017, s*.146, s*.160, 6, .002))
    put("bras", "plastique", disc((-.60, .318), .018, s*.140, s*.175, 20))
put("bras", "carter", beam([(-.20, .41, -.12), (-.20, .41, .12)], .09, .07))
put("bras", "plastique", beam([(-.36, .640, 0), (-.50, .655, 0), (-.63, .635, 0), (-.70, .60, 0)], .17, .008, smooth=5))
put("bras", "plastique", beam([(-.36, .640, .06), (-.33, .52, .08), (-.30, .43, .11)], .012, .05, smooth=4))
put("bras", "plastique", beam([(-.14, .515, -.112), (-.45, .475, -.112), (-.70, .445, -.112)], .035, .012, smooth=4))
cl = []
r1, r2, sp = .040, .112, (PIV[0]+.055, .425)
for k in range(9): a = -pi/2+pi*k/8; cl.append((sp[0]+r1*cos(a), sp[1]+r1*sin(a)))
for k in range(15): a = pi/2+pi*k/14; cl.append((REAR[0]+r2*cos(a), REAR[1]+r2*sin(a)))
pts, tot = [], 0
seglen = [hypot(cl[(i+1) % len(cl)][0]-cl[i][0], cl[(i+1) % len(cl)][1]-cl[i][1]) for i in range(len(cl))]
total = sum(seglen); N = 116
for k in range(N):
    d = total*k/N; i = 0
    while d > seglen[i]: d -= seglen[i]; i += 1
    a, b = cl[i], cl[(i+1) % len(cl)]; t = d/seglen[i]
    put("bras", "acier", box((a[0]+(b[0]-a[0])*t, a[1]+(b[1]-a[1])*t, -.100), .0165, .013, .014 if k % 2 else .020, atan2(b[1]-a[1], b[0]-a[0]), .003))
# caliper arrière
put("bras", "carter", box((-.655, .405, .105), .095, .058, .045, .75, .012))
put("bras", "plastique", box((-.665, .415, .131), .05, .03, .01, .75, .006))
# amortisseur horizontal
A, B = (-.27, .60, .045), (.0, .555, .045)
put("bras", "acier", tube([A, B], .013))
put("bras", "carter", tube([lerp(A, B, .62), B], .027))
coil, F = [], frames([A, B])
for i in range(7*14+1):
    t = i/(7*14); c = lerp(A, B, .06+.62*t); a = 2*pi*7*t; _, u, v = F[0]
    coil.append(add(c, add(mul(u, .031*cos(a)), mul(v, .031*sin(a)))))
put("bras", "plastique", tube(coil, .0052, 8, 0))

# ---------- cadre treillis ----------
for s in (-1, 1):
    put("cadre", "vert", beam([(.450, .870, s*.050), (.370, .775, s*.145), (.255, .690, s*.182), (.150, .598, s*.180), (.085, .545, s*.166)], [.030, .032, .030, .030], [.050, .062, .056, .044], smooth=5, bevel=.3))
    put("cadre", "vert", tube([(.445, .800, s*.045), (.37, .715, s*.135), (.30, .60, s*.165)], .014))
    put("cadre", "vert", tube([(.10, .575, s*.168), (.02, .520, s*.150), (.0, .420, s*.142), (.045, .235, s*.128)], .0195))
    put("cadre", "vert", tube([(-.40, .800, s*.118), (-.24, .745, s*.140), (.0, .690, s*.160), (.12, .665, s*.166)], .0135))
    put("cadre", "vert", tube([(-.38, .775, s*.118), (-.22, .672, s*.140), (.03, .555, s*.158)], .0165))
    put("cadre", "vert", tube([(-.055, .700, s*.155), (-.035, .590, s*.152)], .0105))
    put("cadre", "carter", extrude([(.13, .60), (.19, .645), (.225, .62), (.17, .53), (.09, .44), (.055, .30), (.0, .30), (.0, .46), (.05, .54)], s*.150, s*.176, .008))
    for p in ((.185, .615), (.03, .335), (.03, .44)): put("cadre", "acier", disc(p, .011, s*.172, s*.184, 6, .002))
put("cadre", "vert", tube([(.045, .245, -.128), (.045, .245, .128)], .0195))
put("cadre", "carter", tube([(.485, .760, 0), (.395, .955, 0)], .036, 24))
# repose-pieds, platines
for s in (-1, 1):
    put("cadre", "acier", extrude([(-.17, .43), (-.07, .455), (.005, .43), (-.03, .37), (-.10, .325), (-.145, .345)], s*.178, s*.186, .004))
    put("cadre", "chrome", tube([(-.085, .345, s*.186), (-.085, .345, s*.275)], .0115, 12))
    put("cadre", "acier", tube([(-.085, .345, s*.205), (-.085, .345, s*.268)], .0140, 8))
    put("cadre", "acier", beam([(-.085, .335, s*.200), (.05, .315, s*.205), (.10, .322, s*.215)], .010, .018, smooth=4))
    put("cadre", "plastique", tube([(.10, .322, s*.205), (.10, .322, s*.248)], .008, 10))
    put("cadre", "carter", beam([(-.20, .72, s*.150), (-.27, .62, s*.165), (-.33, .565, s*.175)], .012, .035, smooth=4))
    put("cadre", "carter", beam([(-.36, .755, s*.135), (-.36, .66, s*.160), (-.33, .565, s*.175)], .012, .026, smooth=4))
    put("cadre", "acier", tube([(-.33, .565, s*.175), (-.35, .570, s*.265)], .012, 10))
put("cadre", "chrome", box((-.055, .505, .172), .034, .052, .034, .1, .008))
put("cadre", "plastique", box((-.055, .537, .172), .038, .014, .038, .1, .005))
put("cadre", "carter", tube([(.03, .25, -.13), (-.02, .13, -.19), (-.05, .015, -.235)], .011, 10))
put("cadre", "carter", box((-.055, .012, -.24), .06, .010, .045))

# ---------- moteur ----------
put("moteur", "moteur", extrude([(-.02, .36), (.03, .27), (.12, .235), (.32, .235), (.40, .30), (.405, .43), (.34, .515), (.12, .545), (.0, .50)], -.145, .145, .02))
cyl = lambda y0, y1, w, d, m: put("moteur", m, beam([(.235+(y0-.5)*.30, y0, 0), (.235+(y1-.5)*.30, y1, 0)], w, d, up=(1, 0, 0), bevel=.12), crease=30)
cyl(.49, .60, .37, .185, "moteur")
cyl(.585, .675, .385, .205, "moteur"); cyl(.668, .728, .350, .165, "carter")
for s in (-1, 1):
    # puits de distribution nervuré, bien visible sur le côté
    ax0, ax1 = (.262, .470), (.322, .690)
    put("moteur", "carter", beam([(*ax0, s*.165), (*lerp(ax0, ax1, .5), s*.178), (*ax1, s*.172)], [.050, .058, .050], [.120, .128, .108], up=(1, 0, 0), smooth=6, bevel=.35))
    for k in (-.036, -.012, .012, .036):
        put("moteur", "moteur", beam([(ax0[0]+.02+k, ax0[1]+.035, s*.196), (lerp(ax0, ax1, .5)[0]+k, lerp(ax0, ax1, .5)[1], s*.206), (ax1[0]-.012+k, ax1[1]-.035, s*.199)], .010, .011, up=(1, 0, 0), smooth=5))
    put("moteur", "carter", disc((.338, .640), .030, s*.18, s*.212, 28, .008))
    for p in ((.20, .665), (.27, .725), (.375, .69), (.385, .60), (.215, .565)): put("moteur", "acier", disc(p, .0068, s*.186, s*.200, 6, .001))
    for z in (.05, .14): put("moteur", "plastique", tube([(.29, .720, s*z), (.305, .765, s*z)], .017))
    put("moteur", "plastique", tube([(.40, .66, s*.17), (.36, .54, s*.215), (.27, .485, s*.212), (.16, .52, s*.195), (.08, .60, s*.15)], .0055, 8))
    put("moteur", "plastique", tube([(.02, .62, s*.13), (.10, .60, s*.175), (.18, .63, s*.165)], .008, 8))
# carter d'embrayage à droite, alternateur à gauche
def cover(p, r, z0, z1, s, m="carter", bolts=8):
    put("moteur", m, lathe([(1e-5, s*z0), (r, s*z0), (r, s*(z1-.020)), (r*.93, s*(z1-.007)), (r*.80, s*(z1-.004)), (r*.76, s*z1), (r*.30, s*(z1+.002)), (1e-5, s*(z1+.002))], (p[0], p[1], 0), 56), crease=25)
    for i in range(bolts):
        a = 2*pi*i/bolts+.2
        put("moteur", "acier", disc((p[0]+r*.97*cos(a), p[1]+r*.97*sin(a)), .0062, s*(z1-.022), s*(z1-.010), 6, .001))
cover((.130, .395), .100, .13, .205, 1, bolts=10)
cover((.300, .405), .058, .13, .190, 1, bolts=6)
put("moteur", "acier", disc((.130, .395), .016, .206, .211, 24, .002))
put("moteur", "liseret", disc((.130, .395), .008, .2105, .2125, 3, .0005))
cover((.250, .395), .085, .13, .200, -1, bolts=9)
cover((.075, .415), .062, .13, .165, -1, "plastique", 5)
put("moteur", "acier", disc((.250, .395), .014, -.202, -.207, 24, .002))
# boîte à air, admission
put("moteur", "plastique", body([(-.10, .73, .60, .10), (.05, .80, .60, .115), (.22, .82, .69, .115), (.33, .80, .73, .10)], e=4))
for z in (-.15, -.05, .05, .15): put("moteur", "carter", tube([(.21, .655, z), (.10, .665, z*.9)], .027))
put("moteur", "plastique", body([(-.40, .775, .66, .085), (-.25, .75, .62, .10), (-.08, .72, .60, .11)], e=5))
# radiateur
def rad(w, h, d, off, m, uv=None):
    c = (.478+off, .575); dx, dy = -.36*h/2, .93*h/2
    put("moteur", m, beam([(c[0]-dx, c[1]-dy, 0), (c[0]+dx, c[1]+dy, 0)], w, d, up=(1, 0, 0), bevel=.08), crease=30, uv=uv)
rad(.330, .270, .026, 0, "plastique")
rad(.300, .225, .030, .001, "radiateur", lambda p, s: ((p[2]+.15)/.30*4, (p[1]-.45)/.25*3))
put("moteur", "plastique", tube([(.45, .47, .15), (.42, .43, .205), (.345, .445, .205), (.30, .50, .185)], .016))
put("moteur", "plastique", tube([(.42, .68, -.14), (.36, .69, -.20), (.30, .62, -.205)], .016))
put("moteur", "acier", disc((.385, .275), .035, -.035, .035, 32))
# sabot à arête vive
for s in (-1, 1):
    put("moteur", "gris", surf([[(.035, .232, s*.138), (.16, .240, s*.158), (.30, .285, s*.160), (.415, .318, s*.120)],
                                [(.030, .205, s*.140), (.16, .205, s*.166), (.31, .235, s*.158), (.430, .262, s*.102)],
                                [(.070, .178, s*.112), (.17, .160, s*.118), (.31, .160, s*.108), (.405, .185, s*.070)]], 6, 4), crease=18)
    put("moteur", "plastique", panel([(.20, .222, s*.164), (.29, .238, s*.163)], [(.19, .212, s*.165), (.29, .222, s*.161)], .004))

# ---------- échappement ----------
for i, z in enumerate((-.145, -.05, .05, .145)):
    q = (-.055, -.02, .02, .055)[i]
    put("echappement", "titane", tube([(.345, .600, z), (.415, .565, z*1.02), (.440, .470, z*1.0), (.425, .330, z*.92), (.375, .210, z*.75), (.28, .165, q*1.3), (.17, .160, q)], .0195, 16))
put("echappement", "titane", body([(.20, .200, .120, .075), (.12, .200, .120, .060), (.05, .185, .125, .035)], e=2))
put("echappement", "titane", tube([(.07, .155, .0), (-.03, .155, .045), (-.14, .165, .110), (-.215, .185, .155), (-.250, .235, .178), (-.285, .300, .190)], .0275, 20))
put("echappement", "acier", tube([(-.13, .164, .105), (-.150, .167, .117)], .031, 20))
E0, E1 = (-.290, .315, .200), (-.570, .630, .232)
def can(t0, t1, k0, k1, m, n=6, cut=0, uv=None):
    ax = norm(sub(E1, E0)); w = norm(cross(ax, (0, 0, 1))); w = w if w[1] > 0 else mul(w, -1); v = norm(cross(ax, w)); v = v if v[2] > 0 else mul(v, -1)
    rings = []
    for i in range(n+1):
        t = i/n; c = lerp(E0, E1, t0+(t1-t0)*t); k = k0+(k1-k0)*t; r = []
        for x, y in [(-.074, .012), (-.056, .046), (.050, .052), (.072, .030), (.072, -.026), (.050, -.050), (-.050, -.050), (-.074, -.020)]:
            for q in (-.12, .12):  # arêtes légèrement arrondies
                a = atan2(y, x)+q*.6; l = hypot(x, y)*1.10
                r.append(add(add(c, add(mul(w, l*cos(a)*k), mul(v, l*sin(a)*k))), mul(ax, cut*t*(x*k))))
        rings.append(r)
    put("echappement", m, loft(rings), crease=30, uv=uv)
CARB = lambda p, s: ((p[0]*.612+p[1]*.79)*12, (p[0]*.79-p[1]*.612+p[2])*12)
can(-.04, .06, .45, .86, "titane")
can(.06, .80, .87, 1.06, "carbone", uv=CARB)
can(.055, .095, .885, .895, "acier", 2); can(.775, .815, 1.07, 1.075, "acier", 2)
can(.80, 1.00, 1.05, .93, "carbone", cut=.35, uv=CARB)
can(.985, 1.012, .78, .78, "plastique", 2, cut=.35)
# plaque SC-Project (face extérieure)
ax = norm(sub(E1, E0)); ww = norm(cross((0, 0, 1), ax)); vv = norm(cross(ax, ww)); vv = vv if vv[2] > 0 else mul(vv, -1)
m = Mesh(); cc = add(lerp(E0, E1, .43), mul(vv, .0578))
for u, a in ((0, .5), (1, -.5)):
    for v, b in ((0, 1), (1, -1)): m.vert(add(cc, add(mul(ax, a*.180), add(mul(ww, -b*.048), mul(vv, -b*.0022)))), (u, v))
m.quad(0, 1, 3, 2)
nrm = cross(sub(m.v[m.f[0][1]], m.v[m.f[0][0]]), sub(m.v[m.f[0][2]], m.v[m.f[0][0]]))
if dot(nrm, vv) < 0: m.f = [(a, c, b) for a, b, c in m.f]
put("echappement", "etiquette", m)
put("echappement", "carter", beam([(-.36, .565, .175), (-.44, .52, .165)], .012, .03))

# ---------- réservoir ----------
CREUX = [(.150, .972), (.215, .990), (.330, .962), (.400, .905), (.345, .876), (.255, .893), (.190, .930)]
def creuser(p):  # empreinte noire « Kawasaki » en creux sur l'épaule du réservoir
    d = inside(CREUX, p[0], p[1]); k = max(0, min(1, (d+.002)/.008))
    return (p[0], p[1]-.004*k, p[2]*(1-.075*k*k*(3-2*k)))
put("reservoir", "reservoir", shell([
    (-.100, [(.832, 0), (.829, .040), (.812, .072), (.775, .068), (.77, 0)]),
    (-.065, [(.893, 0), (.884, .055), (.846, .102), (.772, .098), (.76, 0)]),
    (.020, [(.966, 0), (.950, .076), (.888, .138), (.772, .122), (.76, 0)]),
    (.110, [(1.014, 0), (.994, .090), (.922, .163), (.790, .142), (.77, 0)]),
    (.200, [(1.030, 0), (1.006, .098), (.928, .174), (.815, .152), (.79, 0)]),
    (.290, [(1.014, 0), (.988, .097), (.915, .171), (.835, .152), (.81, 0)]),
    (.370, [(.968, 0), (.946, .082), (.898, .150), (.840, .140), (.82, 0)]),
    (.430, [(.905, 0), (.892, .056), (.872, .098), (.840, .090), (.83, 0)])], 16, 14, True).map(creuser), crease=32, uv=livery)
put("reservoir", "noir", disc((0, 0), .034, 0, .006, 32).map(lambda p: (.215+p[0], 1.027+p[2], p[1])))
put("reservoir", "acier", disc((0, 0), .020, 0, .009, 32).map(lambda p: (.215+p[0], 1.027+p[2], p[1])))

# ---------- écopes et flancs ----------
for s, g in ((1, "ecopeD"), (-1, "ecopeG")):
    # genou en carbone
    put(g, "carenage", surf([[(-.035, .782, s*.120), (.08, .800, s*.160), (.19, .845, s*.182), (.30, .878, s*.184)],
                             [(-.005, .742, s*.134), (.09, .750, s*.176), (.20, .800, s*.196), (.32, .845, s*.194)],
                             [(.055, .672, s*.130), (.13, .702, s*.170), (.22, .752, s*.186), (.335, .800, s*.188)]], 8, 6, .010, True), crease=30, uv=livery)
    # écope noire à arête, prolongée par la pointe grise
    put(g, "carenage", surf([[(.235, .905, s*.170), (.320, .928, s*.176), (.410, .910, s*.182), (.500, .852, s*.170)],
                             [(.225, .876, s*.180), (.320, .880, s*.202), (.420, .855, s*.216), (.520, .802, s*.200)],
                             [(.275, .822, s*.184), (.350, .800, s*.204), (.425, .764, s*.216), (.512, .738, s*.204)]], 8, 6, .012), crease=16, uv=livery)
    put(g, "gris", surf([[(.415, .772, s*.217), (.470, .752, s*.217), (.520, .742, s*.207), (.562, .748, s*.182)],
                         [(.462, .692, s*.212), (.500, .668, s*.213), (.535, .665, s*.203), (.562, .680, s*.180)],
                         [(.515, .598, s*.186), (.524, .588, s*.184), (.534, .582, s*.180), (.545, .580, s*.172)]], 8, 6, .010), crease=16)
    put(g, "plastique", surf([[(.330, .800, s*.180), (.420, .765, s*.198)], [(.400, .660, s*.178), (.440, .640, s*.190)], [(.440, .600, s*.165), (.470, .590, s*.176)]], 2, 3, .008))
    put(g, "plastique", surf([[(.500, .850, s*.165), (.550, .835, s*.130)], [(.515, .745, s*.192), (.560, .750, s*.140)]], 2, 3, .006))

# ---------- selle et arrière ----------
put("selle", "selle", body([(-.035, .840, .795, .070), (-.10, .838, .775, .105), (-.20, .832, .770, .135), (-.30, .850, .785, .140), (-.385, .895, .820, .125), (-.42, .905, .850, .105)], 6, 36, 2.8, .5), crease=60)
put("selle", "selle", body([(-.41, .925, .885, .080), (-.46, .962, .895, .100), (-.58, .985, .915, .098), (-.72, 1.000, .945, .080), (-.80, 1.000, .965, .055)], 6, 36, 2.8, .5), crease=60)
put("arriere", "carenage", shell([
    (-.050, [(.792, 0), (.792, .100), (.768, .134), (.722, .118), (.715, 0)]),
    (-.200, [(.788, 0), (.792, .118), (.766, .150), (.706, .130), (.70, 0)]),
    (-.340, [(.830, 0), (.838, .122), (.802, .152), (.715, .124), (.71, 0)]),
    (-.460, [(.890, 0), (.900, .112), (.862, .140), (.768, .104), (.76, 0)]),
    (-.600, [(.944, 0), (.952, .094), (.916, .120), (.842, .082), (.835, 0)]),
    (-.780, [(.984, 0), (.988, .068), (.960, .090), (.906, .058), (.90, 0)]),
    (-.955, [(1.002, 0), (1.003, .030), (.988, .044), (.968, .024), (.965, 0)])], 8, 4), crease=16, uv=livery)
put("arriere", "feu", body([(-.905, .972, .945, .040), (-.945, .978, .955, .036), (-.955, .976, .962, .026)], 4, 24, 3))
put("arriere", "plastique", beam([(-.72, .915, 0), (-.83, .905, 0), (-.935, .872, 0)], [.090, .055, .070], .016, smooth=5))
put("arriere", "plastique", beam([(-.930, .885, 0), (-1.010, .765, 0)], .180, .006))
put("arriere", "clignotant", box((-.945, .885, 0), .018, .012, .060))
for s in (-1, 1):
    put("arriere", "plastique", tube([(-.875, .895, 0), (-.88, .892, s*.085)], .007, 8))
    put("arriere", "plastique", box((-.880, .892, s*.118), .034, .026, .062, 0, .009))
    put("arriere", "clignotant", box((-.892, .892, s*.120), .016, .016, .050, 0, .004))

# ---------- fourche, guidon, tête de fourche ----------
ux, uy = -.4147, .9100
fk = lambda h, z, o=0: (.7160+ux*(h-.30)/uy+o*uy, h-o*ux, z)
for s in (-1, 1):
    z = s*.106
    put("fourche", "chrome", tube([fk(.33, z), fk(.62, z)], .0205, 24))
    # fourreau noir avec lettrage : u autour du tube, v le long
    a, b = fk(.545, z), fk(.985, z)
    put("fourche", "fourreau", tube([a, b], .0275, 32))
    put("fourche", "carter", tube([fk(.530, z), fk(.552, z)], .0300, 24))
    put("fourche", "carter", beam([fk(.375, z), fk(.325, z), (.722, .296, z)], [.046, .050, .050], [.050, .058, .062], up=(0, 0, 1), smooth=3))
    put("fourche", "chrome", disc((FRONT[0], FRONT[1]), .015, s*.120, s*.138, 6, .002))
    # étrier radial
    put("fourche", "carter", box((.615, .385, s*.082), .060, .125, .052, .42, .014))
    put("fourche", "plastique", box((.612, .387, s*.110), .034, .080, .008, .42, .006))
    for d in (-.03, .03): put("fourche", "acier", disc((.615-d*.41, .385+d*.91), .010, s*.108, s*.116, 6, .002))
    put("fourche", "plastique", tube([(.60, .44, s*.10), (.56, .60, s*.125), (.50, .78, s*.10), (.46, .90, s*.05)], .0045, 8))
for h, r in ((.775, .040), (.955, .030)):
    put("fourche", "carter", beam([fk(h, -.135), fk(h, 0, -.02), fk(h, .135)], .075, r, up=(1, 0, 0), smooth=4))
# garde-boue
rings = []
for i in range(29):
    a = math.radians(40+(140-40)*i/28); k = .62+.38*sin(pi*min(1, (i+3)/20)) if i < 14 else 1-.35*((i-14)/14)**2; r = []
    for j in range(17):
        q = -1+2*j/16; r.append((FRONT[0]+(.322-.030*q*q)*cos(a), FRONT[1]+(.322-.030*q*q)*sin(a), q*.074*k))
    r += [(FRONT[0]+(.317-.030*q*q)*cos(a), FRONT[1]+(.317-.030*q*q)*sin(a), q*.072*k) for q in (1-2*j/16 for j in range(17))]
    rings.append(r)
put("fourche", "noir", loft(rings), crease=60)
for s in (-1, 1): put("fourche", "noir", panel([(.60, .615, s*.070), (.70, .628, s*.070), (.80, .615, s*.070)], [(.585, .50, s*.088), (.635, .485, s*.088), (.67, .50, s*.086)], .006, .004))
# guidon
put("fourche", "carter", tube([(.300, 1.055, -.375), (.325, 1.060, -.24), (.385, 1.035, -.11), (.392, 1.030, 0), (.385, 1.035, .11), (.325, 1.060, .24), (.300, 1.055, .375)], .0125, 16))
for s in (-1, 1):
    G0, G1 = (.323, 1.060, s*.255), (.300, 1.055, s*.385)
    put("fourche", "plastique", tube([G0, G1], .0175, 20)); put("fourche", "carter", tube([lerp(G0, G1, .98), lerp(G0, G1, 1.1)], .0165, 20))
    put("fourche", "carter", box((.392, 1.005, s*.045), .034, .055, .026))
    put("fourche", "acier", tube([(.345, 1.055, s*.235), (.375, 1.055, s*.27), (.385, 1.045, s*.33), (.370, 1.040, s*.395)], lambda t: .0075-.0025*t, 10))
    put("fourche", "plastique", box((.33, 1.062, s*.228), .045, .045, .034, 0, .010))
    put("fourche", "carter", tube([(.345, 1.075, s*.215), (.375, 1.125, s*.245), (.385, 1.165, s*.300), (.375, 1.180, s*.335)], .0065, 10))
    M6 = [(-.072, -.008), (-.050, .030), (.028, .044), (.086, .020), (.074, -.024), (-.020, -.038)]
    def miroir(x, k):
        c = (.004, .001); q = []
        for (a, b), (e, f) in zip(M6, M6[1:]+M6[:1]):
            for t in (.08, .92): q.append((x, 1.200+c[1]+(b+(f-b)*t-c[1])*k, s*(.392+c[0]+(a+(e-a)*t-c[0])*k)))
        return q
    put("fourche", "carter", loft([miroir(.370, .90), miroir(.374, 1), miroir(.384, 1), miroir(.406, .55), miroir(.412, .15)]), crease=14)
    put("fourche", "miroir", loft([miroir(.3690, .86), miroir(.3702, .86)]), crease=14)
put("fourche", "plastique", box((.372, 1.092, .175), .052, .042, .058, -.15, .010)); put("fourche", "carter", box((.372, 1.068, .200), .030, .026, .070))
# écran, tête de fourche, phare
scr = lambda p: (.475+(p[0])*.55-(p[2])*.83, 1.015+(p[0])*.83*-.35+p[2]*.62, p[1])
put("fourche", "plastique", beam([(.440, 1.000, 0), (.462, 1.060, 0)], .150, .024, up=(1, 0, 0)))
put("fourche", "ecran", beam([(.4275, 1.010, 0), (.4455, 1.052, 0)], .122, .003, up=(1, 0, 0)))
PROF = [(.70, .640), (.735, .672), (.765, .692), (.80, .704), (.84, .698), (.875, .664), (.91, .612), (.95, .550), (1.0, .50)]
def N(z, h, o=0):  # surface avant : avance selon la hauteur, fuyante vers les côtés
    k = 0
    while k < len(PROF)-2 and h > PROF[k+1][0]: k += 1
    (a, xa), (b, xb) = PROF[k], PROF[k+1]
    return (xa+(xb-xa)*(h-a)/(b-a)+o-4.4*z*z, h, z)
def plaque(pts, s, o, e=.005, n=5):  # facette à 4 coins posée sur la surface avant
    a, b, c, d = pts
    q = lambda p, o: N(s*p[0], p[1], o)
    g = lambda o: [[q(lerp(lerp(a, b, i/n), lerp(d, c, i/n), j/n), o) for j in range(n+1)] for i in range(n+1)]
    F, B = g(o), g(o-e)
    return loft([f+bk[::-1] for f, bk in zip(F, B)])
# coque noire derrière les optiques
put("fourche", "noir", shell([(.440, [(.985, 0), (.975, .060), (.930, .095), (.780, .085), (.760, 0)]), (.520, [(.960, 0), (.950, .075), (.900, .126), (.760, .105), (.735, 0)]),
                              (.590, [(.905, 0), (.900, .070), (.870, .122), (.745, .092), (.722, 0)]), (.650, [(.862, 0), (.858, .045), (.840, .082), (.748, .060), (.735, 0)]),
                              (.680, [(.835, 0), (.832, .022), (.820, .045), (.765, .030), (.755, 0)])], 5, 3), crease=16)
for s in (-1, 1):
    P = lambda *q: [N(s*z, h, o) for z, h, o in q]
    # casquette grise en V, entre les optiques et le saute-vent
    put("fourche", "gris", surf([P((0, .836, .012), (.040, .852, .012), (.085, .874, .012), (.128, .893, .012)),
                                 P((0, .872, .018), (.038, .880, .016), (.082, .894, .014), (.134, .906, .012)),
                                 P((0, .945, .010), (.034, .938, .012), (.074, .905, .014), (.126, .936, .010))], 6, 5, .006), crease=16)
    put("fourche", "gris", surf([[N(s*.128, .893, .012), (.520, .885, s*.142), (.470, .880, s*.138)], [N(s*.134, .906, .012), (.515, .910, s*.146), (.465, .915, s*.140)],
                                 [N(s*.126, .936, .010), (.500, .945, s*.134), (.455, .950, s*.126)]], 5, 4, .006), crease=16)
    # double optique : cuvelage chromé, barrettes LED, projecteur bas
    put("fourche", "optique", plaque([(.008, .834), (.118, .880), (.112, .832), (.008, .796)], s, .000))
    for k in range(7):
        a, b = .012+k*.0148, .012+k*.0148+.0112
        top = lambda z: .834+(z-.008)*.418-.006; bot = lambda z: .796+(z-.008)*.346+.005
        put("fourche", "phare", plaque([(a, top(a)), (b, top(b)), (b, bot(b)), (a, bot(a))], s, .004, .004, 2))
    put("fourche", "optique", plaque([(.034, .796), (.109, .822), (.092, .770), (.052, .748)], s, .000))
    put("fourche", "phare", plaque([(.043, .791), (.100, .811), (.086, .773), (.056, .756)], s, .004, .004, 3))
    # feux de position en griffe
    put("fourche", "noir", plaque([(.128, .838), (.150, .828), (.110, .715), (.094, .722)], s, .004, .012))
    put("fourche", "phare", plaque([(.134, .828), (.143, .824), (.107, .726), (.100, .729)], s, .007, .004))
    # menton en arche et joues
    put("fourche", "plastique", surf([P((0, .792, .004), (.030, .790, .004), (.050, .744, .004), (.094, .745, .002)), P((0, .772, .014), (.032, .764, .012), (.062, .722, .008), (.098, .712, .004))], 5, 4, .008), crease=20)
    put("fourche", "noir", surf([[N(s*.128, .890, 0), (.500, .885, s*.138), (.450, .880, s*.120)], [N(s*.140, .820, -.004), (.505, .815, s*.142), (.450, .820, s*.122)], [N(s*.104, .725, -.006), (.530, .745, s*.112), (.470, .765, s*.100)]], 5, 4, .006), crease=18)
    # filets verts sur la joue
    for d in (0, .016): put("fourche", "liseret", panel([(.470, .872-d, s*.1435), (.545, .868-d, s*.1445)], [(.478, .863-d, s*.1440), (.548, .859-d, s*.1450)], .003))
    # clignotants d'origine, à l'horizontale
    put("fourche", "plastique", beam([(.505, .975, s*.050), (.512, .972, s*.110), (.516, .968, s*.165)], [.030, .022, .018], [.028, .020, .016], smooth=4))
    put("fourche", "plastique", beam([(.516, .968, s*.160), (.518, .967, s*.205), (.514, .966, s*.250)], [.014, .032, .010], [.028, .036, .018], bevel=.35))
    put("fourche", "clignotant", beam([(.523, .968, s*.172), (.526, .967, s*.205), (.522, .966, s*.238)], [.010, .024, .008], [.026, .032, .020], bevel=.3))
# saute-vent
put("fourche", "noir", surf([[(.470, 1.090, z*.055) for z in (-1, -.5, 0, .5, 1)], [(.515+.012*(1-z*z), 1.025, z*.088) for z in (-1, -.5, 0, .5, 1)], [(.560+.022*(1-z*z), .945+.012*abs(z), z*.066) for z in (-1, -.5, 0, .5, 1)]], 4, 6, .004, True), crease=30)
for s in (-1, 1):
    for h, z in ((1.03, .072), (.975, .062)): put("fourche", "acier", disc((0, 0), .006, 0, .006, 10, .001).map(lambda p, h=h, z=z, s=s: (.527+(1.03-h)*.60+p[2], h+p[1], s*z+p[0])))
