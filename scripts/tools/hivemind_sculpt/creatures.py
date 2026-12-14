"""Hivemind Host, Tech-Tick, Bio-Wasp and the yellow light barrel. Front is +Z, feet / floor at y = 0."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sdfkit import *
OUT = sys.argv[1] if len(sys.argv) > 1 else '.'

def rx(a): c, s = np.cos(a), np.sin(a); return np.array([[1,0,0],[0,c,-s],[0,s,c]], F)
def ry(a): c, s = np.cos(a), np.sin(a); return np.array([[c,0,s],[0,1,0],[-s,0,c]], F)
def rz(a): c, s = np.cos(a), np.sin(a); return np.array([[c,-s,0],[s,c,0],[0,0,1]], F)

def spike(a, b, r, sides=7, col=(1,1,1,1), bend=None, n=6):
    a = np.array(a, F); b = np.array(b, F); m = (a + b) / 2 + (np.array(bend, F) if bend is not None else 0)
    P = catmull([a, m, b], n); t = np.linspace(0, 1, len(P)); return tube(P, r * (1 - t) ** 0.75 + 0.002, sides, col)

def steel_hose(P, r, col=(0.5, 0.5, 0.55, 0), step=0.16, sway=None, sides=10):
    """Hydraulic tentacle: overlapping steel collars on a thin core. Returns (body, glow windows)."""
    P = catmull(P, 10); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; n = max(int(d[-1] / step), 4)
    Q = []; R = []; W = []
    rr = (lambda t: r[0] + (r[1] - r[0]) * t) if np.ndim(r) else (lambda t: r)
    for i in range(n):
        for f, k in ((0.0, 0.8), (0.1, 1.08), (0.62, 1.0), (0.72, 0.8)):
            t = (i + f) / n; Q.append([np.interp(t*d[-1], d, P[:, a]) for a in range(3)]); R.append(rr(t) * k); W.append(sway(t) if sway else 0)
    body = tube(Q, R, sides, col, sway=W); body.U[:, 1] /= d[-1]; gl = []
    for i in range(2, n - 1, 3):
        a = [[np.interp(q*d[-1], d, P[:, k]) for k in range(3)] for q in ((i+0.2)/n, (i+0.5)/n)]; t = i / n
        g = tube(a, rr(t) * 1.09, sides, (1,1,1,1), u=(i % 5)/5, sway=[sway(t)]*2 if sway else None)
        keep = (np.arange(len(g.T)) % (sides)) < 3; g.T = g.T[keep]; gl.append(g)
    return body, (join(gl) if gl else None)

# ================================================================ HOST
def host():
    rng = np.random.default_rng(5); H = {}
    # ---- head (turns towards the player). Origin = neck axis on the floor.
    g = Grid((-2.0, 1.0, -1.5), (2.0, 5.1, 2.4), 0.027)
    g.ell((0, 3.55, 0.15), (1.2, 1.02, 1.12), 0.2)
    g.ell((0, 2.7, 0.2), (0.95, 0.85, 0.8), 0.35)
    for s in (-1, 1):
        g.ell((s*0.62, 3.2, 0.82), (0.56, 0.46, 0.5), 0.25); g.ell((s*0.5, 2.62, 0.98), (0.42, 0.42, 0.46), 0.25)
        g.ell((s*1.12, 3.0, 0.1), (0.42, 0.5, 0.55), 0.25)
    g.cone((0, 2.95, 0.85), (0, 2.12, 1.5), 0.58, 0.36, 0.25)                              # muzzle
    g.cone((0, 2.05, 0.75), (0, 1.62, 1.28), 0.42, 0.2, 0.2)                                # jaw
    # carapace plates: raised ridges sweeping from the snout over the skull
    for s in (-1, 1):
        g.path(catmull([(s*0.05, 2.35, 1.82), (s*0.22, 2.75, 1.66), (s*0.2, 3.2, 1.5), (s*0.1, 3.75, 1.32), (s*0.16, 4.25, 0.95), (s*0.2, 4.55, 0.3)], 5), 0.075, 0.06, 0.07)
        g.path(catmull([(s*0.3, 2.1, 1.7), (s*0.46, 2.5, 1.52), (s*0.66, 2.78, 1.36), (s*0.98, 2.95, 1.0), (s*1.3, 3.0, 0.5), (s*1.45, 2.8, 0.0)], 5), 0.09, 0.07, 0.07)
        g.path(catmull([(s*0.2, 3.2, 1.5), (s*0.55, 3.0, 1.5), (s*0.98, 2.95, 1.05)], 5), 0.06, 0.06, 0.06)
        g.path(catmull([(s*0.14, 3.75, 1.3), (s*0.55, 3.98, 1.12), (s*0.98, 3.75, 0.85), (s*1.2, 3.35, 0.65), (s*1.3, 3.0, 0.5)], 5), 0.085, 0.07, 0.07)
        g.path(catmull([(s*0.55, 3.98, 1.1), (s*0.72, 4.3, 0.55), (s*0.7, 4.35, -0.1)], 5), 0.07, 0.05, 0.07)
    # maw
    g.ell((0, 2.0, 1.62), (0.24, 0.42, 0.42), 0.08, 'sub'); g.ell((0, 2.05, 1.2), (0.2, 0.3, 0.5), 0.06, 'sub')
    for s in (-1, 1):                                                                        # mandibles hooking forward
        P = catmull([(s*0.46, 2.5, 1.35), (s*0.62, 2.0, 1.55), (s*0.5, 1.45, 1.8), (s*0.24, 1.12, 1.86)], 5); g.path(P, 0.15, 0.03, 0.08)
        P = catmull([(s*0.75, 2.4, 1.1), (s*0.98, 1.9, 1.3), (s*0.86, 1.35, 1.6)], 5); g.path(P, 0.12, 0.025, 0.08)
    def front(x, y, z0=2.3):
        zs = np.arange(z0, -1.2, -0.01); d = g.sample(np.stack([np.full_like(zs, x), np.full_like(zs, y), zs], 1)); k = np.nonzero(d < 0)[0]
        return float(zs[k[0]]) if len(k) else 0.0
    eyes = [(0.5, 3.5, 0.36, 0.48, 0), (-0.42, 3.42, 0.25, 0.21, 0), (-0.86, 3.28, 0.17, 0.13, 0), (0.98, 3.22, 0.15, 0.2, 0), (-0.36, 2.9, 0.14, 0.1, 0), (0.34, 2.84, 0.12, 0.09, 0),
            (-0.72, 2.66, 0.17, 0.15, 1), (0.74, 2.6, 0.14, 0.12, 0), (-0.02, 3.5, 0.07, 0.13, 0), (0.02, 2.95, 0.06, 0.1, 0), (-0.14, 4.06, 0.08, 0.12, 0), (-1.05, 2.86, 0.12, 0.1, 0),
            (1.02, 2.85, 0.1, 0.09, 1), (-0.6, 3.82, 0.11, 0.08, 0), (-0.5, 2.36, 0.1, 0.07, 0), (0.52, 2.3, 0.09, 0.07, 1)]
    pl = []
    for x, y, a, b, m in eyes:
        z = front(x, y); p = np.array([x, y, z], F); e = 0.04
        n = np.array([g.sample([p + np.eye(3)[i]*e])[0] - g.sample([p - np.eye(3)[i]*e])[0] for i in range(3)], F); n /= np.linalg.norm(n); pl.append((p, n, a, b, m))
    for p, n, a, b, m in pl: g.ell(p - n*0.02, (a*1.22, b*1.22, max(a, b)*0.6), 0.1)
    for p, n, a, b, m in pl: g.ell(p + n*0.09, (a*1.0, b*1.0, max(a, b)*0.75), 0.04, 'sub')
    ee = []; em = []
    for i, (p, n, a, b, m) in enumerate(pl):
        # ball() is y-up; build with z as depth then offset
        bb = ball(p - n*0.02, (a*0.95, b*0.95, max(a, b)*0.62), 22, 14, (1 if i == 0 else 0.5, 0, 0, 0), phase=rng.random()); (em if m else ee).append(bb)
    # brain sacs on the crown and sides
    sacs = [(-0.5, 4.32, 0.55, 0.34), (0.02, 4.5, 0.35, 0.34), (0.5, 4.32, 0.45, 0.33), (-0.82, 4.05, -0.05, 0.36), (-0.28, 4.5, -0.3, 0.38), (0.36, 4.5, -0.3, 0.37), (0.86, 4.02, -0.02, 0.36), (-0.6, 4.1, -0.75, 0.4), (0.12, 4.25, -0.85, 0.4), (0.7, 4.0, -0.7, 0.38),
            (-1.4, 3.2, 0.32, 0.4), (1.42, 3.15, 0.3, 0.36), (-1.3, 2.55, 0.45, 0.28), (1.28, 2.5, 0.45, 0.3), (-1.35, 3.3, -0.5, 0.36), (1.35, 3.3, -0.5, 0.36)]
    ss = []
    for x, y, z, r in sacs: g.ell((x*0.93, y - 0.06, z*0.93), r*1.1, 0.12)
    for x, y, z, r in sacs: g.ell((x*1.04, y + 0.08*(y > 3.6), z*1.04), r*1.0, 0.05, 'sub')
    for x, y, z, r in sacs:
        d = np.array([x*0.8, (y - 3.3), z*0.8], F); ss.append(ball((x, y, z), (r*0.9, r*1.02, r*0.9), 20, 13, rot=rot_to(d, rng.uniform(0, 6)), phase=rng.random()))
    # sockets where the hoses plug in
    plugs = [((-0.75, 4.35, 0.2), (-1.5, 5.4, -0.1), 0.15), ((-0.2, 4.6, 0.0), (-0.5, 5.6, -0.3), 0.14), ((0.72, 4.35, 0.1), (1.4, 5.3, 0.0), 0.15), ((0.3, 4.55, -0.55), (0.8, 5.6, -0.8), 0.13), ((-0.65, 4.2, -0.6), (-1.1, 5.5, -1.1), 0.14), ((1.15, 3.7, -0.35), (2.1, 5.0, -0.7), 0.12)]
    for a, b, r in plugs: d = np.array(b) - np.array(a); d = d / np.linalg.norm(d); g.cone(np.array(a) - d*0.25, np.array(a) + d*0.16, r*1.9, r*1.35, 0.08)
    g.add_noise(Waves(8, 1.1), 0.014); g.add_noise(Waves(9, 3.2), 0.006)
    m = g.mesh(); m.ao(g, (0.05, 0.16)); V = m.V
    bone = np.clip((V[:,2] - 0.1) * 0.9 + 0.35*Waves(2, 0.7)(V[:,0], V[:,1], V[:,2]), 0, 1); m.C[:,2] = np.clip(bone * (0.35 + 0.65*m.C[:,0]), 0, 1); m.C[:,1] = np.clip(1.0 - bone*1.1, 0, 1); m.C[:,3] = 0
    H['head_resin'] = m; H['head_eye'] = join(ee); H['head_eyemag'] = join(em); H['head_sac'] = join(ss)
    # teeth
    te = []
    for k in range(11):
        a = np.pi * (k + 0.5) / 11; x = np.cos(a) * 0.24; z = 1.52 + np.sin(a) * 0.27; l = rng.uniform(0.2, 0.32); te.append(spike((x, 2.3, z), (x*0.75, 2.3 - l, z + 0.03), 0.034))
        l = rng.uniform(0.14, 0.24); te.append(spike((x*0.85, 1.66, z - 0.14), (x*0.75, 1.66 + l, z - 0.06), 0.03))
    for s in (-1, 1): te.append(spike((s*0.2, 2.28, 1.78), (s*0.15, 1.8, 1.86), 0.05, bend=(0, 0, 0.05)))
    H['head_tooth'] = join(te)
    # jaw tentacles: thin flesh ones that hang from the chin, and six hydraulic ones
    st = []; gl = []; fl = []; vn = []
    def sway(p): return lambda t: np.clip(t ** 1.6, 0, 1)
    for i, (x, z, out, r) in enumerate([(-0.62, 0.95, 1.5, 0.15), (0.62, 0.95, 1.5, 0.15), (-1.0, 0.55, 2.2, 0.16), (1.0, 0.55, 2.2, 0.16), (-0.3, 0.9, 1.0, 0.12), (0.3, 0.85, 1.0, 0.12)]):
        s = np.sign(x); P = [(x, 2.2, z), (x*1.25, 1.7, z + 0.5), (x*1.35, 1.0, z + 0.75*out*0.6), (x*1.3 + s*0.15*out, 0.35, z + 0.55*out), (x*1.3 + s*0.5*out, 0.12, z + 0.85*out), (x*1.2 + s*0.75*out, 0.2, z + 0.6*out + 0.5)]
        a, b = steel_hose(P, (r, r*0.55), step=0.15, sway=sway(0)); a.U[:,0] = i * 0.17; b.U[:,0] = i*0.17; st.append(a); gl.append(b)
    for i in range(9):
        x = (i - 4) * 0.13; z = 1.25 - abs(x)*0.5; P = [(x, 1.95, z), (x*1.3, 1.55, z + 0.15), (x*1.6 + 0.06*np.sin(i*2), 1.05, z + 0.12), (x*1.9, 0.62 + 0.1*(i % 3), z + 0.3), (x*2.1 + 0.1*np.cos(i), 0.5 + 0.12*(i % 3), z + 0.45)]
        C = catmull(P, 7); t = np.linspace(0, 1, len(C)); q = tube(C, 0.07*(1 - t)**0.7 + 0.008, 7, (0.8, 0.8, 0.45, 0), sway=t**1.3); q.U[:,0] = i*0.13 + 0.05; q.U[:,1] = t.repeat(8); fl.append(q)
    H['head_hose'] = join(st); H['head_hoseglow'] = join(gl); H['head_flesh'] = join(fl)
    # ceiling hoses: alpha = how much they follow the head (1 at the skull, 0 at the ceiling)
    ch = []; cg = []
    for i, (a, b, r) in enumerate(plugs):
        e = (b[0]*1.25, 7.2, b[2]*1.3 - 0.2); P = [a, np.array(a)*0.5 + np.array(b)*0.5, b, (e[0], 6.3, e[2]), e]
        q, w = steel_hose(P, r, step=0.17, sway=lambda t: (1 - t)); q.U[:,0] = i*0.17; w.U[:,0] = i*0.17; ch.append(q); cg.append(w)
    H['crown_hose'] = join(ch); H['crown_hoseglow'] = join(cg)
    # ---- brood mass the head grows out of (does not turn)
    g = Grid((-5.3, -0.15, -5.3), (5.3, 3.5, 5.3), 0.05)
    g.ell((0, 0.55, 0), (1.95, 1.0, 1.95), 0.3); g.ell((0, 1.7, -0.05), (1.25, 1.35, 1.2), 0.5); g.ell((0, 2.6, -0.1), (0.95, 0.8, 0.9), 0.3)
    sac = []; pits = []
    for i in range(15):
        a = i * 2.39996 + 0.4; y = [0.55, 1.15, 1.8][i % 3] + rng.uniform(-0.1, 0.1); R = [1.8, 1.45, 1.15][i % 3]; r = [0.44, 0.34, 0.27][i % 3] * rng.uniform(0.8, 1.1); d = np.array([np.cos(a), 0.35, np.sin(a)], F); pits.append((np.array([np.cos(a)*R, y, np.sin(a)*R], F), d, r, i))
    roots = []
    for i in range(16):
        a = 2*np.pi*(i + rng.uniform(-0.25, 0.25))/16; big = i % 2 == 0; L = rng.uniform(3.2, 4.1) if big else rng.uniform(2.2, 3.2); n = 18; ang = a; q = np.array([np.cos(a), np.sin(a)])*1.0; P = []; b = rng.uniform(-1.1, 1.1)
        for k in range(n + 1):
            t = k / n; P.append((q[0], 0.05 + (1.15 if big else 0.8)*(1 - t)**2.4 + 0.04*np.sin(k*1.3 + i), q[1])); ang += b * 3.4 * t / n; q = q + np.array([np.cos(ang), np.sin(ang)]) * (L - 0.2) / n
        g.path(P, 0.36 if big else 0.22, 0.035, 0.16, 0.8); roots.append(P)
    for i in range(10):                                                                     # strands pulled tight up the trunk
        a = 2*np.pi*i/10 + 0.2; P = catmull([(np.cos(a)*1.9, 0.3, np.sin(a)*1.9), (np.cos(a+.2)*1.5, 1.2, np.sin(a+.2)*1.5), (np.cos(a+.1)*1.1, 2.1, np.sin(a+.1)*1.1), (np.cos(a)*0.85, 2.9, np.sin(a)*0.85)], 5); g.path(P, 0.14, 0.08, 0.1)
    for p, d, r, i in pits: g.ell(p - d*r*0.2, r*1.18, 0.12)
    for p, d, r, i in pits: g.ell(p + d*r*0.35, r*1.05, 0.06, 'sub')
    for p, d, r, i in pits: sac.append(ball(p, (r*0.92, r*1.1, r*0.92), 18, 12, rot=rot_to(d, i), phase=rng.random()))
    g.add_noise(Waves(21, 1.3), 0.02); g.add_noise(Waves(22, 0.5), 0.03)
    m = g.mesh(); m.ao(g, (0.08, 0.28)); w = Waves(23, 0.7)
    m.C[:,2] = np.clip(0.3 + 0.5*m.N[:,1] + 0.35*w(m.V[:,0], m.V[:,1], m.V[:,2]), 0, 1)*m.C[:,0]; m.C[:,1] = np.clip(0.95 - 0.6*m.C[:,2], 0, 1); m.C[:,3] = np.clip(m.V[:,1]/3, 0, 1)
    H['base_resin'] = m; H['base_egg'] = join(sac)
    vm = []
    for P in roots[::1]:
        L = catmull(P, 2)[6:-8]; o = []
        for p in L:
            ys = np.arange(p[1] + 0.7, 0, -0.02); dv = g.sample(np.stack([np.full_like(ys, p[0]), ys, np.full_like(ys, p[2])], 1)); k = np.nonzero(dv < 0)[0]
            o.append((p[0], ys[k[0]] + 0.008 if len(k) else p[1], p[2]))
        o = np.array(o, F); o[1:-1] = (o[:-2] + 2*o[1:-1] + o[2:])/4; t = np.linspace(0.02, 0.98, len(o)); vm.append(tube(o, 0.028*np.sin(np.pi*t)**0.5, 5, u=rng.random()))
    H['base_vein'] = join(vm)
    # curling floor tentacles (animated)
    ft = []; fg = []
    for i in range(8):
        a = 2*np.pi*(i + 0.5)/8; P = []; ang = a; q = np.array([np.cos(a), np.sin(a)])*1.5; b = 1 if i % 2 else -1
        for k in range(8):
            t = k/7; P.append((q[0], 0.55*(1-t) + 0.18 + 0.75*max(t-0.45, 0)**1.2*(1 if i % 2 else 1.7), q[1])); ang += b*0.42*t; q = q + np.array([np.cos(ang), np.sin(ang)])*0.46
        if i % 2:
            s, w = steel_hose(P, (0.17, 0.06), step=0.14, sway=lambda t: t**1.5); s.U[:,0] = i*0.12; w.U[:,0] = i*0.12; ft.append(s); fg.append(w)
        else:
            C = catmull(P, 8); t = np.linspace(0, 1, len(C)); s = tube(C, 0.17*(1-t)**0.8 + 0.015, 9, (0.85, 0.7, 0.6, 0), sway=t**1.5); s.U[:,0] = i*0.12; s.U[:,1] = t.repeat(10); H.setdefault('_f', []).append(s)
    H['base_flesh'] = join(H.pop('_f')); H['base_hose'] = join(ft); H['base_hoseglow'] = join(fg)
    save_glb(OUT + '/hive_host.glb', H)

# ================================================================ TICK
def tick():
    T = {}; g = Grid((-0.72, 0.0, -1.35), (0.72, 1.15, 1.2), 0.017)
    cy = 0.42
    def prof(z):                                            # half width / height along the body, z from tail (-1) to head (+.75)
        t = np.clip((z + 1.15) / 1.9, 0, 1); return 0.17 + 0.36*np.sin(np.pi*np.clip(t, 0, 1)**0.8)**0.8
    g.ell((0, cy + 0.02, -0.15), (0.34, 0.2, 0.85), 0.05)
    zs = [0.52, 0.28, 0.03, -0.22, -0.46, -0.69, -0.89]
    for i, z in enumerate(zs):
        r = float(prof(z)); L = 0.36 if i < 6 else 0.3
        def plate(x, y, zz, r=r, z=z, L=L, i=i):
            u = (z + L*0.35 - zz) / L; yy = y - cy + 0.1
            rr = r * (0.9 + 0.2*np.clip(u, -0.2, 1.1)); q = np.sqrt((x/1.05)**2 + (yy/1.0)**2); peak = 0.05*np.maximum(0, 1 - np.abs(x)/0.1)
            sh = np.abs(q - rr - peak) - 0.026; ed = np.abs(zz - (z - L*0.15) + 0.35*np.abs(x)*0.6) - L*0.5
            return smax(smax(sh, ed, 0.02), -(yy + 0.06), 0.02)
        g.op(plate, (-r-0.2, 0.2, z-L), (r+0.2, cy+r+0.2, z+L), 0.004)
        g.cone((0, cy - 0.1 + r*1.06, z - 0.05), (0, cy + r*1.2, z - L*0.62), 0.05, 0.008, 0.03)
        for s in (-1, 1): g.cone((s*r*0.98, cy, z - 0.02), (s*r*1.22, cy - 0.07, z - L*0.5), 0.045, 0.008, 0.02)
    g.cone((0, cy + 0.02, -0.95), (0, cy - 0.06, -1.3), 0.15, 0.01, 0.03)
    # head: wedge with brow plates and mandibles
    g.ell((0, cy - 0.02, 0.78), (0.24, 0.19, 0.27), 0.04); g.ell((0, cy + 0.12, 0.72), (0.22, 0.1, 0.24), 0.03)
    for s in (-1, 1):
        g.cone((s*0.05, cy + 0.16, 0.98), (s*0.26, cy + 0.12, 0.72), 0.04, 0.05, 0.02); g.ell((s*0.14, cy + 0.02, 0.95), (0.1, 0.09, 0.12), 0.02, 'sub')
        P = catmull([(s*0.13, cy - 0.12, 0.92), (s*0.21, cy - 0.17, 1.06), (s*0.07, cy - 0.2, 1.17)], 5); g.path(P, 0.05, 0.01, 0.02)
        P = catmull([(s*0.04, cy - 0.15, 0.95), (s*0.06, cy - 0.23, 1.04), (s*0.02, cy - 0.28, 1.06)], 4); g.path(P, 0.03, 0.008, 0.02)
        for z in (0.45, 0.15, -0.15, -0.45): g.ell((s*0.3, cy - 0.12, z), (0.1, 0.1, 0.11), 0.05)
    m = g.mesh(); m.ao(g, (0.025, 0.08)); m.C[:,2] = np.clip((m.V[:,1] - 0.35)/0.5, 0, 1); m.C[:,1] = 0; m.C[:,3] = 0
    T['body_armor'] = m; gl = []
    for s in (-1, 1):
        gl.append(ball((s*0.135, cy + 0.02, 0.945), (0.088, 0.075, 0.1), 16, 10, rot=ry(s*0.5), phase=0.1)); gl.append(ball((s*0.225, cy + 0.05, 0.83), 0.032, 8, 6)); gl.append(ball((s*0.045, cy + 0.07, 1.02), 0.026, 8, 6))
        for i, z in enumerate(zs[:6]):
            r = float(prof(z)); a = 0.62; q = r*1.06; gl.append(ball((s*q*np.cos(a)*1.02, cy - 0.1 + q*np.sin(a), z - 0.1), (0.02, 0.028, 0.065), 8, 6, rot=rz(-s*(np.pi/2 - a)), phase=i*0.15))
    T['body_glow'] = join(gl)
    # legs, pointing along +Y, hip at the origin: upper 0.42 long, lower 0.78 long
    g = Grid((-0.12, -0.1, -0.12), (0.12, 0.56, 0.14), 0.009)
    g.cone((0, 0, 0), (0, 0.42, 0), 0.062, 0.04, 0.02); g.ell((0, 0, 0), 0.075, 0.03); g.ell((0, 0.42, 0), 0.06, 0.02); g.ell((0, 0.2, 0.035), (0.05, 0.17, 0.045), 0.015); g.cone((0, 0.36, 0.05), (0, 0.5, 0.1), 0.03, 0.004, 0.01)
    m = g.mesh(); m.ao(g, (0.02, 0.05)); m.C[:,1] = 0; m.C[:,2] = 0.6; m.C[:,3] = 0; T['leg_upper'] = m
    g = Grid((-0.1, -0.08, -0.14), (0.1, 0.82, 0.12), 0.009)
    g.ell((0, 0, 0), 0.052, 0.02); P = catmull([(0, 0, 0), (0, 0.2, 0.035), (0, 0.48, 0.02), (0, 0.78, -0.07)], 6); g.path(P, 0.05, 0.005, 0.02, 1.2); g.ell((0, 0.18, 0.04), (0.035, 0.16, 0.03), 0.015); g.ell((0, 0.4, 0.035), (0.022, 0.13, 0.022), 0.012)
    m = g.mesh(); m.ao(g, (0.02, 0.05)); m.C[:,1] = 0; m.C[:,2] = 0.75; m.C[:,3] = 0; T['leg_lower'] = m
    T['leg_glow'] = ball((0, 0, 0.04), (0.02, 0.035, 0.03), 8, 6)
    save_glb(OUT + '/hive_tick.glb', T)

# ================================================================ WASP
def wasp():
    W = {}; g = Grid((-0.4, -0.72, -1.0), (0.4, 0.45, 0.72), 0.013)
    g.ell((0, 0.04, 0.02), (0.25, 0.24, 0.31), 0.04); g.ell((0, 0.12, 0.05), (0.2, 0.2, 0.22), 0.05)
    g.ell((0, 0.0, 0.43), (0.17, 0.165, 0.15), 0.03); g.cone((0, -0.1, 0.5), (0, -0.18, 0.55), 0.06, 0.03, 0.03)
    for s in (-1, 1): g.path(catmull([(s*0.06, -0.14, 0.53), (s*0.1, -0.21, 0.58), (s*0.03, -0.26, 0.6)], 4), 0.026, 0.006, 0.01); g.ell((s*0.13, 0.03, 0.5), (0.08, 0.1, 0.09), 0.015, 'sub')
    fur = Waves(4, 9.0, 14); g.add_noise(fur, 0.014)
    segs = [((0, -0.03, -0.34), 0.2, 0.0), ((0, -0.09, -0.5), 0.225, 0.22), ((0, -0.18, -0.64), 0.21, 0.5), ((0, -0.3, -0.74), 0.175, 0.8), ((0, -0.42, -0.79), 0.125, 1.1)]
    for c, r, a in segs: g.ell(c, (r, r*0.98, r*0.62), 0.012, rot=rx(-a))
    g.cone((0, 0, -0.2), (0, -0.01, -0.3), 0.09, 0.1, 0.03); g.cone((0, -0.5, -0.82), (0, -0.7, -0.78), 0.045, 0.004, 0.02)
    m = g.mesh(); m.ao(g, (0.02, 0.06)); z = m.V[:,2]
    band = np.zeros(len(z), F)
    for i, (c, r, a) in enumerate(segs):
        n = np.array([0, -np.sin(a), -np.cos(a)], F); u = (m.V - np.array(c, F)) @ n; band = np.where(np.abs(u) < r*0.22, 1, band)
    m.C[:,1] = np.clip(band * (z < -0.22), 0, 1); m.C[:,2] = np.where(z > -0.25, 0.65, 0.35); m.C[:,3] = 0; W['body_fur'] = m
    W['body_eye'] = join([ball((s*0.115, 0.03, 0.49), (0.085, 0.105, 0.095), 18, 12, rot=ry(s*0.5), phase=0.2) for s in (-1, 1)])
    W['body_sac'] = join([ball((0, -0.3, -0.6), (0.15, 0.19, 0.15), 18, 12, rot=rx(0.7), phase=0.4), ball((s_ := 0.0, -0.46, -0.78), (0.085, 0.11, 0.085), 14, 10, rot=rx(0.3), phase=0.6)])
    an = []; lg = []
    for s in (-1, 1):
        P = catmull([(s*0.06, 0.15, 0.5), (s*0.12, 0.34, 0.58), (s*0.22, 0.46, 0.72), (s*0.34, 0.47, 0.84)], 6)
        for i, p in enumerate(P): an.append(ball(p, 0.021 if i % 2 == 0 else 0.013, 8, 5, phase=i/len(P)))
        for i, zz in enumerate((0.2, 0.06, -0.1)):
            P = [(s*0.15, -0.12, zz), (s*0.34, -0.2, zz + 0.1 - i*0.1), (s*0.36, -0.44, zz + 0.1 - i*0.14), (s*0.28, -0.62, zz + 0.16 - i*0.16)]
            lg.append(tube(P, [0.036, 0.034, 0.024, 0.006], 7, (0.8, 0, 0.5, 0))); lg.append(ball(P[1], 0.042, 8, 6, (0.8, 0, 0.6, 0))); lg.append(ball(P[2], 0.03, 8, 6, (0.8, 0, 0.6, 0)))
    W['body_bead'] = join(an); W['body_leg'] = join(lg)
    def wing(L, Wd, n=14, k=6):                              # flat wing along +X, root at origin, UV over the painted wing
        V = []; U = []
        for i in range(n+1):
            for j in range(k+1): u, v = i/n, j/k; V.append((u*L, 0.05*np.sin(u*np.pi)*(1 - abs(v-0.4)), (0.5 - v)*Wd)); U.append((u, v))
        T = []
        for i in range(n):
            for j in range(k): a = i*(k+1)+j; T += [(a, a+1, a+k+1), (a+1, a+k+2, a+k+1)]
        m = Mesh(V, np.zeros((len(V), 3)), T, None, U); m.renormal()
        if m.N[:,1].mean() < 0: m.T = m.T[:, ::-1]; m.renormal()
        return m
    W['wing_fore'] = wing(1.15, 0.52); W['wing_hind'] = wing(0.74, 0.38)
    save_glb(OUT + '/hive_wasp.glb', W)

# ================================================================ BARREL
def barrel():
    R, Ht = 0.56, 1.42; B = {}
    def lathe(pr, sides=40, v=None, col=(1,1,1,1)):
        pr = np.array(pr, F); V = []; U = []; N = []; a = np.arange(sides+1)/sides*2*np.pi; T = []
        for i in range(len(pr)-1):
            p, q = pr[i], pr[i+1]; d = q - p; nn = np.array([d[1], -d[0]]); l = np.linalg.norm(nn)
            if l < 1e-6: continue
            nn /= l; b = len(V)
            for j in range(sides+1):
                for e in (p, q):
                    V.append((np.sin(a[j])*e[0], e[1], np.cos(a[j])*e[0])); N.append((np.sin(a[j])*nn[0], nn[1], np.cos(a[j])*nn[0])); U.append((j/sides, 1 - e[1]/Ht) if abs(nn[1]) < 0.7 else (0.5 + V[-1][0]/R*0.5, 0.5 + V[-1][2]/R*0.5))
            for j in range(sides): k = b + j*2; T += [(k, k+2, k+1), (k+1, k+2, k+3)]
        m = Mesh(V, N, T, np.tile(np.array(col, F), (len(V), 1)), U); f = np.cross(m.V[m.T[:,1]]-m.V[m.T[:,0]], m.V[m.T[:,2]]-m.V[m.T[:,0]])
        if (f*m.N[m.T[:,0]]).sum() < 0: m.T = m.T[:, ::-1]
        return m
    rib = lambda y: [(R, y-0.035), (R+0.028, y-0.015), (R+0.028, y+0.015), (R, y+0.035)]
    B['skin'] = lathe([(R+0.02, 0.0), (R+0.035, 0.03), (R+0.02, 0.07), (R, 0.08)] + rib(0.46) + rib(0.95) + [(R, Ht-0.09), (R+0.02, Ht-0.08), (R+0.04, Ht-0.03), (R+0.03, Ht), (R-0.03, Ht)])
    B['lid'] = lathe([(R-0.03, Ht), (R-0.045, Ht-0.05), (0.0, Ht-0.05)]) + lathe([(0.1, Ht-0.05), (0.1, Ht-0.01), (0.085, Ht+0.0), (0, Ht+0.0)]).move((0.24, 0, 0.14)) + lathe([(0.065, Ht-0.05), (0.065, Ht-0.015), (0.0, Ht-0.01)]).move((-0.26, 0, -0.12))
    # light window: recessed slats bowed to the drum, beside the biohazard label (u = 0.3)
    ph = 0.3*2*np.pi; fr = []; lt = []
    def arc(y0, y1, half, r, m):
        a = np.linspace(-half, half, 7); V = []; 
        for t in a:
            for y in (y0, y1): V.append((np.sin(ph+t)*r, y, np.cos(ph+t)*r))
        T = []
        for i in range(6): k = i*2; T += [(k, k+2, k+1), (k+1, k+2, k+3)]
        q = Mesh(V, np.zeros((len(V), 3)), T); q.renormal()
        if (q.N * (q.V * np.array([1,0,1]))).sum() < 0: q.T = q.T[:, ::-1]; q.renormal()
        m.append(q)
    for k in range(6): y = 0.52 + k*0.068; arc(y, y+0.054, 0.19, R+0.016, lt)
    P = [(np.sin(ph+t)*(R+0.012), y, np.cos(ph+t)*(R+0.012)) for t, y in [(-0.24, 0.5), (-0.24, 0.94), (-0.12, 0.955), (0, 0.955), (0.12, 0.955), (0.24, 0.94), (0.24, 0.5), (0.12, 0.485), (0, 0.485), (-0.12, 0.485), (-0.24, 0.5)]]
    fr.append(tube(P, 0.026, 6))
    for a, y in ((-0.9, 0.22), (2.5, 0.66), (-2.4, 0.3)):     # hose ports
        d = np.array([np.sin(a), 0, np.cos(a)], F); c = d*R + np.array([0, y, 0], F); fr.append(tube([c - d*0.02, c + d*0.05, c + d*0.051, c + d*0.11], [0.09, 0.085, 0.05, 0.045], 10))
    B['trim'] = join(fr); B['light'] = join(lt)
    hs = []
    for a, y, w in ((-0.9, 0.22, -0.5), (2.5, 0.66, 0.6), (-2.4, 0.3, 0.4)):
        d = np.array([np.sin(a), 0, np.cos(a)], F); e = np.array([np.sin(a+w), 0, np.cos(a+w)], F); c = d*R + np.array([0, y, 0], F)
        hs.append(tube(catmull([c + d*0.1, c + d*0.24 + np.array([0,-0.02,0]), e*(R+0.34) + np.array([0, 0.05, 0]), e*(R+0.75)*1.0 + np.array([0.1, 0.035, 0]), e*(R+1.15) + np.array([0.25, 0.03, 0.12])], 7), 0.03, 6))
    B['hose'] = join(hs)
    save_glb(OUT + '/hive_barrel.glb', B)

which = sys.argv[2:] or ['host', 'tick', 'wasp', 'barrel']
for w in which: globals()[w]()
