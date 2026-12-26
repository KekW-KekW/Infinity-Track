"""Hivemind car resin: webs stretched over floor, walls and ceiling, brood clusters, egg nests, conduits. World coordinates."""
import sys, os, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sdfkit import *
OUT = sys.argv[1] if len(sys.argv) > 1 else '.'
S = 0.042
def X(py): return (py - 967.5) * S          # picture up = left of the train (-X)
def Z(px): return 14.0 - (px - 210) * S     # picture right = forward (-Z)
HW, FLOOR, YH, RX, RY = 9.77, -0.8, 3.2, 3.3, 2.9
RF = 0.95
# alcoves: side, outer x, z of the outer wall ends, z of the openings
ALC = [(-1, 13.5, (385, 640), (345, 682)), (1, 13.5, (708, 965), (668, 1003))]

def wall_x(side, z):
    px = 210 + (14.0 - z) / S; x = np.full(np.shape(z), HW, F)
    for sd, xo, (a, b), (a0, b0) in ALC:
        if sd != side: continue
        t = np.clip(np.minimum((px - a0) / (a - a0), (b0 - px) / (b0 - b)), 0, 1)
        x = np.maximum(x, HW + (xo - HW) * t)
    return x.astype(F)

def s_wall(side, z): return wall_x(side, z) - RF + RF * np.pi / 2      # s where the straight wall starts (y = FLOOR+RF)
def s_at(side, z, y):                                                   # s of a height on the wall
    return s_wall(side, z) + (y - FLOOR - RF)

def wrap(side, s, z, d):
    """(s along floor -> wall -> arch -> ceiling, z, d off the surface) -> world."""
    xw = wall_x(side, z); al = np.clip((xw - HW) / 3.7, 0, 1); rx = RX + (1.7 - RX) * al; ry = RY + (1.35 - RY) * al
    s0 = xw - RF; s1 = s0 + RF * np.pi / 2; s2 = s1 + (YH - FLOOR - RF); L = np.pi / 2 * np.sqrt((rx*rx + ry*ry) / 2); s3 = s2 + L
    x = np.zeros_like(s); y = np.zeros_like(s)
    m = s <= s0; x[m] = s[m]; y[m] = FLOOR + d[m]
    m = (s > s0) & (s <= s1); a = (s[m] - s0[m]) / RF; r = RF - d[m]
    x[m] = s0[m] + np.sin(a) * r; y[m] = FLOOR + RF - np.cos(a) * r
    m = (s > s1) & (s <= s2); x[m] = xw[m] - d[m]; y[m] = FLOOR + RF + s[m] - s1[m]
    m = (s > s2) & (s <= s3); a = (s[m] - s2[m]) / L[m] * np.pi / 2; c, n = np.cos(a), np.sin(a)
    nx, ny = c / rx[m], n / ry[m]; l = np.sqrt(nx*nx + ny*ny)
    x[m] = xw[m] - rx[m] + c * rx[m] - nx / l * d[m]; y[m] = YH + n * ry[m] - ny / l * d[m]
    m = s > s3; x[m] = xw[m] - rx[m] - (s[m] - s3[m]); y[m] = YH + ry[m] - d[m]
    return np.stack([x * side, y, z], 1).astype(F)

def segdist(px, py, a, b):
    d = b - a; t = np.clip(((px - a[0]) * d[0] + (py - a[1]) * d[1]) / max(d @ d, 1e-9), 0, 1)
    return np.hypot(px - a[0] - t * d[0], py - a[1] - t * d[1]), t

class Web:
    """Resin sheet with rounded holes over an (s, z) patch. `mask(s, z)` 1 = thick core, 0 = gone."""
    def __init__(w, seed, s0, s1, z0, z1, mask, spacing=0.62, h=0.056, base=0.07, rise=0.22, strands=(), thick=1.0, fine=True, eggs=0.22, dmax=0.95):
        rng = w.rng = np.random.default_rng(seed); w.h = h; w.box = (s0, s1, z0, z1)
        w.map = wrap
        g = w.g = Grid((s0, z0, -0.1), (s1, z1, dmax), h)
        ss, zz = np.meshgrid(g.ax[0], g.ax[1], indexing='ij'); w.ss, w.zz = ss, zz
        m = w.m = np.clip(mask(ss, zz), 0, 1).astype(F)
        n1 = Waves(seed + 1, 0.22); n2 = Waves(seed + 2, 0.9); n3 = Waves(seed + 3, 2.4)
        wob = 0.16
        w.warp = lambda a, b: (a + wob * n2(a, b, 0 * a), b + wob * n2(a + 7.3, b - 2.1, 0 * a))
        u, v = w.warp(ss, zz)
        def cells(sp, jit, seed2, kk):
            r = np.random.default_rng(seed2); P = []
            ns, nz = int((s1 - s0 + 2*sp) / sp), int((z1 - z0 + 2*sp) / sp)
            for i in range(ns):
                for j in range(nz):
                    P.append((s0 - sp + (i + (0.5 if j % 2 else 0) + r.uniform(-jit, jit)) * sp, z0 - sp + (j + r.uniform(-jit, jit)) * sp))
            P = np.array(P, F)
            best = np.full(u.shape, 1e9, F); lab = np.zeros(u.shape, int)
            for i, p in enumerate(P):
                q = (u - p[0])**2 + (v - p[1])**2; c = q < best; best[c] = q[c]; lab[c] = i
            acc = np.zeros(u.shape, F); pn = P[lab]
            for i, p in enumerate(P):
                dx, dz = p[0] - pn[..., 0], p[1] - pn[..., 1]; l = np.hypot(dx, dz)
                c = (lab != i) & (l < sp * 3.2)
                if not c.any(): continue
                e = ((pn[..., 0][c] + p[0]) * 0.5 - u[c]) * dx[c] / l[c] + ((pn[..., 1][c] + p[1]) * 0.5 - v[c]) * dz[c] / l[c]
                acc[c] += np.exp(-e / kk)
            return P, lab, np.maximum(-kk * np.log(np.maximum(acc, 1e-30)), 0)
        P, lab, e1 = cells(spacing, 0.36, seed + 10, spacing * 0.09)
        w.P, w.lab = P, lab
        rs = n1(ss, zz, 0 * ss)
        h0 = w.h0 = (base + rise * (0.35 + 0.65 * m) * (0.75 + 0.5 * rs)).astype(F)
        wd = spacing * 0.15 * thick * (0.28 + 1.0 * m) * (1 + 0.45 * n2(ss, zz, 0*ss + 3)) * np.clip(m * 5 - 0.15, 0, 1)
        d = g.ax[2][None, None, :]
        tex = 0.006 * n3(ss, zz, 0 * ss)[:, :, None]
        sheet = np.sqrt(e1[:, :, None]**2 + (1.15 * (d - h0[:, :, None]))**2) - wd[:, :, None] + tex
        # ridge pulls in towards the middle of each strand so it reads as stretched
        g.D = np.where(wd[:, :, None] > 0.004, sheet, 1.0).astype(F)
        if fine:
            _, _, e2 = cells(spacing * 0.5, 0.36, seed + 20, spacing * 0.05)
            wf = spacing * 0.075 * np.clip(m * 2.2 - 0.75, 0, 1) * (1 + 0.5 * n2(ss, zz, 0*ss + 9))
            f = np.sqrt(e2[:, :, None]**2 + (1.1 * (d - (0.35 * h0)[:, :, None]))**2) - wf[:, :, None]
            g.D = smin(g.D, np.where(wf[:, :, None] > 0.004, f, 1.0).astype(F), 0.05)
        w.paths = []
        for st in strands: w.strand(*st)
        w.eggs = []; w.put_eggs(eggs, spacing)
    def depth(w, s, z):
        i = np.clip(((np.asarray(s) - w.box[0]) / w.h).astype(int), 0, w.g.n[0]-1); j = np.clip(((np.asarray(z) - w.box[2]) / w.h).astype(int), 0, w.g.n[1]-1)
        return w.h0[i, j]
    def strand(w, pts, r0, r1, lift=0.0, mid=0.0):
        """Thick pulled strand: pts = [(s, z), ...], lift = extra height in the middle."""
        C = catmull([(p[0], p[1], 0) for p in pts], 7); n = len(C); t = np.linspace(0, 1, n)
        q = np.stack([C[:,0], C[:,1], w.depth(C[:,0], C[:,1]) * (1 - t * 0.55) + lift * np.sin(np.pi * t)], 1)
        wv = Waves(int(abs(pts[0][0]*100 + pts[-1][1]*37)) + 5, 0.5); off = wv(q[:,0], q[:,1], q[:,2]); q[:,0] += 0.1*off; q[:,1] += 0.1*np.roll(off, 3)
        r = r0 + (r1 - r0) * t; r = r * (1 - mid * np.sin(np.pi * t)); r[-1] = r1
        for i in range(n-1): w.g.cone(q[i], q[i+1], r[i], r[i+1], 0.13)
        w.paths.append(q)
    def put_eggs(w, frac, sp):
        for i, p in enumerate(w.P):
            c = w.lab == i; k = int(c.sum())
            if k < 20 or w.rng.random() > frac: continue
            s, z = float(w.ss[c].mean()), float(w.zz[c].mean())
            ii = int((s - w.box[0]) / w.h); jj = int((z - w.box[2]) / w.h)
            if w.m[ii, jj] < 0.5: continue
            r = 0.5 * np.sqrt(k * w.h * w.h / np.pi) * 1.25
            an = w.rng.uniform(0, np.pi); e = w.rng.uniform(0.75, 1.0)
            w.eggs.append((s, z, float(w.h0[ii, jj]) * 0.75, r, r * e, an))
    def build(w, side, veins=10, vein_len=26, vein_r=0.017):
        g = w.g; m = g.mesh(); m.ao(g)
        tip = np.clip((m.V[:,2] - 0.02) / 0.4, 0, 1)
        m.C[:,2] = tip; m.C[:,1] = np.clip(1.05 - tip * 1.25 + 0.25 * Waves(3, 0.8)(m.V[:,0], m.V[:,1], m.V[:,2]), 0, 1); m.C[:,3] = 0
        web = w.place(m, side)
        # glowing veins run on top of the strands
        vs = []
        def top(s, z):
            i = int(np.clip((s - w.box[0]) / w.h, 0, g.n[0]-1)); j = int(np.clip((z - w.box[2]) / w.h, 0, g.n[1]-1))
            c = g.D[i, j]; k = np.nonzero(c < 0)[0]
            return None if not len(k) else g.ax[2][k[-1]] - c[k[-1]] * 0.6
        for q in w.paths: vs.append([(a[0], a[1]) for a in q[: int(len(q) * 0.8)]])
        vs += w.walks(veins, vein_len)
        out = []
        for line in vs:
            run = []
            L = catmull([(a, b, 0) for a, b in line], 3) if len(line) > 2 else []
            for a, b, _ in L:
                t = top(a, b)
                if t is None or w.rng.random() < 0.035:
                    if len(run) > 5: out.append(run)
                    run = []
                else: run.append((a, b, t + 0.004))
            if len(run) > 5: out.append(run)
        vm = []
        for r in out:
            r = np.array(r, F); r[1:-1] = (r[:-2] + r[1:-1] * 2 + r[2:]) / 4; n = len(r); t = np.linspace(0, 1, n)
            P = w.map(side, r[:,0].copy(), r[:,1].copy(), r[:,2].copy())
            vm.append(tube(P, vein_r * (0.35 + np.sin(np.pi * t)**0.6) * w.rng.uniform(0.7, 1.25), 5, (1,1,1,1), u=w.rng.random()))
        em = []
        for s, z, d, r, r2, an in w.eggs:
            c = np.array([s, z, d], F); P = w.map(side, *[np.array([q], F) for q in c])[0]; Pn = w.map(side, np.array([s], F), np.array([z], F), np.array([d + 0.05], F))[0]
            nrm = (Pn - P) / np.linalg.norm(Pn - P); em.append(ball(P, (r, r * 0.62, r2), 14, 8, rot=rot_to(nrm, an), phase=w.rng.random()))
        return web, join(vm), join(em)
    def walks(w, n, length):
        """Random walks along the cell borders, starting near the core."""
        L = w.lab; nodes = {}; a = L[:-1, :-1]; b = L[1:, :-1]; c = L[:-1, 1:]; d = L[1:, 1:]
        four = np.sort(np.stack([a, b, c, d], -1), -1); uniq = 1 + (np.diff(four, axis=-1) > 0).sum(-1)
        for i, j in np.argwhere(uniq >= 3):
            key = tuple(sorted(set(four[i, j])))
            nodes.setdefault(key, []).append((i, j))
        keys = list(nodes); pos = {k: np.mean(nodes[k], 0) * w.h + np.array([w.box[0], w.box[2]]) for k in keys}
        adj = {k: [q for q in keys if q != k and len(set(k) & set(q)) >= 2] for k in keys}
        def mm(p): return w.m[int(np.clip((p[0]-w.box[0])/w.h,0,w.m.shape[0]-1)), int(np.clip((p[1]-w.box[2])/w.h,0,w.m.shape[1]-1))]
        st = [k for k in keys if mm(pos[k]) > 0.45]; out = []
        if not st: return out
        used = set()
        for _ in range(n):
            k = st[w.rng.integers(len(st))]; line = [pos[k]]; seen = {k}
            for _ in range(length):
                nx = [q for q in adj[k] if q not in seen and (k, q) not in used and mm(pos[q]) > 0.15]
                if not nx: break
                if len(line) > 1:
                    di = line[-1] - line[-2]; nx.sort(key=lambda q: -((pos[q]-pos[k]) @ di) / max(np.linalg.norm(pos[q]-pos[k]), 1e-6)); nx = nx[:2]
                q = nx[w.rng.integers(len(nx))]; used.add((k, q)); used.add((q, k)); seen.add(q); line.append(pos[q]); k = q
            if len(line) > 2: out.append(line)
        return out
    def place(w, m, side):
        P = w.map(side, m.V[:,0].copy(), m.V[:,1].copy(), m.V[:,2].copy()); m.V = P; m.renormal()
        f = side if True else 1
        return fix(m, side)

def fix(m, side):
    """wrap() mirrors for one side: keep faces pointing at the room."""
    if side > 0: m.T = m.T[:, ::-1]; m.N = -m.N
    return m

def ell_mask(cs, cz, rs, rz, seed=0, rough=0.25, soft=0.35):
    n = Waves(seed, 0.35)
    def f(s, z):
        q = np.hypot((s - cs) / rs, (z - cz) / rz) + rough * n(s, z, 0 * s)
        return np.clip((1 - q) / soft, 0, 1)
    return f
def mor(*f): return lambda s, z: np.maximum.reduce([g(s, z) for g in f])

# ---------------------------------------------------------------- free-standing lumps

def cluster(seed, c, R, eggs, height=1.0, arms=9, arm_len=2.6, lean=(0, 0), h=0.045, egg_r=0.42, floor=FLOOR, squat=0.8, spread=1.0, arm_r=0.2, curl=1.0):
    """Brood cluster: a knot of big eggs held in resin sockets with tendrils running off over the floor."""
    rng = np.random.default_rng(seed); cx, cz = c; hi = R * 1.9 * height + egg_r + 0.3; ext = R + arm_len * spread + 0.3
    g = Grid((cx-ext, floor-0.12, cz-ext), (cx+ext, floor+hi, cz+ext), h)
    g.ell((cx, floor + R*0.35*height, cz), (R*1.05, R*0.75*height, R*1.0), 0.2)
    g.ell((cx+lean[0]*0.5, floor + R*0.6*height, cz+lean[1]*0.5), (R*0.72, R*0.6*height, R*0.72), 0.3)
    sm = []; pts = []; gold = np.pi * (3 - 5**0.5); ctr = np.array([cx + lean[0]*0.4, floor + R*0.62*height, cz + lean[1]*0.4], F)
    for i in range(eggs):
        y = 1 - (i + 0.35) / eggs * 1.02; r = np.sqrt(max(1 - y*y, 0)); a = i * gold + rng.uniform(-0.15, 0.15)
        d = np.array([np.cos(a)*r, max(y, -0.05), np.sin(a)*r], F); er = egg_r * rng.uniform(0.78, 1.15) * (1.1 if i == 0 else 1)
        p = ctr + d * np.array([R*0.92, R*0.95*height, R*0.92], F); pts.append((p, d, er))
        g.ell(p - d*er*0.35, er*1.12, 0.12)
    for p, d, er in pts: g.ell(p + d*er*0.28, er*1.02, 0.06, 'sub')
    for p, d, er in pts: sm.append(ball(p, (er*0.93, er*rng.uniform(1.0, 1.18), er*0.93), 20, 13, rot=rot_to(d, rng.uniform(0, 6)), phase=rng.random()))
    ve = []
    for i in range(arms):
        a = 2*np.pi*(i + rng.uniform(-0.25, 0.25))/arms; ln = arm_len * rng.uniform(0.6, 1.0) * spread; n = 16; P = []; ang = a; bend = rng.uniform(-1, 1) * curl
        q = np.array([cx + np.cos(a)*R*0.55, cz + np.sin(a)*R*0.55]); y0 = R * 0.5 * height
        for k in range(n + 1):
            t = k / n; P.append((q[0], floor + 0.03 + y0 * (1-t)**2.6 + arm_r*0.35*(1-t) + 0.03*np.sin(k*1.1+i), q[1])); ang += bend * 2.6 * t / n * 2; q = q + np.array([np.cos(ang), np.sin(ang)]) * (R*0.4 + ln) / n
        g.path(P, arm_r * rng.uniform(0.8, 1.2), 0.025, 0.11, 0.8)
        if rng.random() < 0.75: ve.append((P, arm_r))
        if rng.random() < 0.6:
            j = rng.integers(5, 9); b = np.array(P[j]); da = ang + rng.choice([-1, 1]) * 1.0; Q = [b + np.array([np.cos(da), 0, np.sin(da)]) * ln * 0.09 * k * np.array([1, 1, 1]) - np.array([0, max(b[1]-floor-0.03, 0) * min(k/4, 1), 0]) for k in range(6)]
            g.path(Q, arm_r * 0.45, 0.02, 0.08)
    w = Waves(seed, 1.6); g.add_noise(w, 0.016); g.add_noise(Waves(seed+1, 0.6), 0.02)
    m = g.mesh(); m.ao(g, (0.07, 0.25)); t = np.clip((m.V[:,1] - floor) / hi, 0, 1)
    m.C[:,2] = np.clip(0.25 + 0.6*m.N[:,1] + 0.3*w(m.V[:,0]*.4, m.V[:,1]*.4, m.V[:,2]*.4), 0, 1); m.C[:,1] = np.clip(0.9 - 0.45*m.C[:,2], 0, 1); m.C[:,3] = np.clip(t*0.8, 0, 1)
    vm = []
    for P, ar in ve:
        L = catmull(P, 2)[3:-6]; out = []
        for p in L:
            ys = np.arange(p[1] + 0.6, floor, -0.02); dv = g.sample(np.stack([np.full_like(ys, p[0]), ys, np.full_like(ys, p[2])], 1)); k = np.nonzero(dv < 0)[0]
            out.append((p[0], ys[k[0]] + 0.006 if len(k) else p[1], p[2]))
        out = np.array(out, F); out[1:-1] = (out[:-2] + 2*out[1:-1] + out[2:]) / 4; tt = np.linspace(0, 1, len(out))
        vm.append(tube(out, 0.024 * np.sin(np.pi*np.clip(tt, 0.02, 0.98))**0.5, 5, (1,1,1,1), u=rng.random()))
    return m, join(vm), join(sm)

def conduit(pts, r=0.09, rings=0.11, glow=True, sides=10):
    """Segmented organic hose: ribbed body plus glowing collars."""
    P = catmull(pts, 14); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; n = max(int(d[-1] / rings), 4)
    Q = []; R = []
    for i in range(n):
        for f, k in ((0.0, 0.82), (0.16, 1.06), (0.5, 1.12), (0.84, 1.06)):
            t = (i + f) / n * d[-1]; Q.append([np.interp(t, d, P[:, a]) for a in range(3)]); R.append(r * k)
    body = tube(Q, R, sides, (0.9, 0.35, 0.5, 0)); gl = []
    for i in range(1, n, 2 if glow else 99999):
        t = np.array([i - 0.1, i + 0.1]) / n * d[-1]; a = [[np.interp(q, d, P[:, k]) for k in range(3)] for q in t]
        gl.append(tube(a, r * 0.98, sides, (1,1,1,1), u=(i % 7) / 7))
    return body, (join(gl) if glow and gl else None)

if __name__ == '__main__':
    t0 = time.time()
    W = {}
    def add(name, w, v, e):
        W[name + '_resin'] = w; W[name + '_vein'] = v; W[name + '_egg'] = e; print(name, round(time.time()-t0, 1), 's'); 
    # 1. left alcove: big brood + web over the bay floor, walls and roof
    sd = -1; zc = Z(520); sw = lambda z: float(s_wall(sd, np.array([z], F))[0])
    core = sw(zc)
    m = mor(ell_mask(core + 0.8, zc, 4.6, 5.0, 1), ell_mask(6.2, Z(400), 2.6, 2.0, 2), ell_mask(5.9, Z(640), 2.6, 2.2, 3))
    w = Web(11, 3.0, core + 6.6, Z(700), Z(300), m, 0.74, strands=[
        ([(core+0.3, zc), (8.5, Z(440)), (5.6, Z(385)), (3.2, Z(345))], 0.24, 0.07, 0.35), ([(core+0.3, zc), (8.6, Z(590)), (5.8, Z(632)), (3.2, Z(655))], 0.24, 0.07, 0.35),
        ([(core, zc), (core+3.0, Z(470)), (core+6.2, Z(440))], 0.2, 0.05, 0.2), ([(core, zc), (core+3.2, Z(575)), (core+6.3, Z(610))], 0.2, 0.05, 0.2),
        ([(core-.5, zc), (8.2, Z(520)), (5.5, Z(505))], 0.2, 0.05, 0.25)])
    add('alcove_l', *w.build(sd, 26))
    # 2. right alcove
    sd = 1; zc = Z(837); core = float(s_wall(1, np.array([zc], F))[0])
    m = mor(ell_mask(core + 0.8, zc, 4.6, 5.0, 4), ell_mask(5.6, Z(722), 2.9, 2.2, 5), ell_mask(5.4, Z(948), 3.0, 2.2, 6))
    w = Web(12, 2.8, core + 6.6, Z(1030), Z(612), m, 0.76, strands=[
        ([(core+0.3, zc), (8.6, Z(760)), (5.6, Z(722)), (2.9, Z(662))], 0.25, 0.07, 0.35), ([(core+0.3, zc), (8.4, Z(905)), (5.4, Z(945)), (2.9, Z(1005))], 0.25, 0.07, 0.35),
        ([(core, zc), (core+3.0, Z(785)), (core+6.2, Z(750))], 0.2, 0.05, 0.2), ([(core, zc), (core+3.1, Z(890)), (core+6.3, Z(930))], 0.2, 0.05, 0.2),
        ([(core-.4, zc), (8.0, Z(838)), (4.6, Z(850))], 0.2, 0.05, 0.25)])
    add('alcove_r', *w.build(1, 26))
    # 3. left wall web reaching the host platform (the X-shaped web under the window)
    m = mor(ell_mask(9.6, Z(1165), 2.6, 4.2, 7), ell_mask(6.0, Z(1163), 3.2, 1.9, 8), ell_mask(13.6, Z(1090), 3.4, 2.2, 9), ell_mask(13.8, Z(1262), 3.2, 1.8, 10))
    w = Web(13, 3.4, 17.6, Z(1300), Z(1010), m, 0.66, strands=[
        ([(5.4, Z(1163)), (7.4, Z(1110)), (10.6, Z(1072)), (14.5, Z(1048))], 0.22, 0.05, 0.4), ([(5.4, Z(1163)), (7.4, Z(1205)), (10.6, Z(1250)), (14.8, Z(1276))], 0.22, 0.05, 0.4),
        ([(5.4, Z(1163)), (8.0, Z(1160)), (11.8, Z(1150))], 0.16, 0.05, 0.25)])
    add('mid_l', *w.build(-1, 20))
    # 4. left rear bay
    m = mor(ell_mask(10.4, Z(1532), 4.4, 4.6, 11), ell_mask(6.0, Z(1600), 2.6, 2.4, 12))
    w = Web(14, 3.2, 16.8, Z(1685), Z(1418), m, 0.66, strands=[
        ([(9.2, Z(1532)), (7.0, Z(1600)), (4.4, Z(1650))], 0.2, 0.05, 0.3), ([(9.2, Z(1532)), (12.5, Z(1480)), (15.6, Z(1450))], 0.2, 0.05, 0.2), ([(9.2, Z(1532)), (12.6, Z(1580)), (15.8, Z(1625))], 0.2, 0.05, 0.2)])
    add('rear_l', *w.build(-1, 18))
    # 5. right front bay (single glowing egg)
    m = mor(ell_mask(5.4, Z(322), 3.0, 2.8, 13), ell_mask(10.4, Z(255), 3.4, 2.4, 14))
    w = Web(15, 2.8, 15.2, Z(425), Z(170), m, 0.6, strands=[([(5.0, Z(318)), (3.6, Z(268)), (2.9, Z(240))], 0.14, 0.04, 0.1), ([(5.0, Z(318)), (7.6, Z(268)), (11.4, Z(225)), (14.4, Z(205))], 0.17, 0.04, 0.2), ([(5.0, Z(318)), (3.6, Z(372)), (2.9, Z(410))], 0.14, 0.04, 0.1)])
    add('front_r', *w.build(1, 12))
    # 6. left front corner above the entrance (the big web in the upper left of the street view)
    m = mor(ell_mask(12.6, Z(270), 4.6, 3.0, 15), ell_mask(6.5, Z(345), 2.4, 2.0, 16))
    w = Web(16, 4.2, 18.6, Z(352), Z(168), m, 0.7, strands=[([(8.6, Z(318)), (12.5, Z(285)), (17.6, Z(220))], 0.2, 0.05, 0.25), ([(12.5, Z(285)), (14.8, Z(325)), (17.8, Z(342))], 0.16, 0.04, 0.2), ([(8.6, Z(318)), (6.4, Z(345)), (4.6, Z(348))], 0.16, 0.04, 0.2)])
    add('front_l', *w.build(-1, 16))
    # 7. right side behind the platform
    m = mor(ell_mask(9.2, Z(1170), 3.4, 4.0, 17), ell_mask(5.4, Z(1172), 2.2, 2.2, 18), ell_mask(13.6, Z(1225), 3.2, 1.8, 19))
    w = Web(17, 3.4, 17.0, Z(1285), Z(1045), m, 0.64, strands=[([(5.2, Z(1172)), (7.2, Z(1125)), (9.6, Z(1075))], 0.2, 0.05, 0.35), ([(5.2, Z(1172)), (7.4, Z(1215)), (11.0, Z(1255)), (15.8, Z(1268))], 0.2, 0.05, 0.35)])
    add('mid_r', *w.build(1, 16))
    # 8. right rear bay + the corner by the exit
    m = mor(ell_mask(9.8, Z(1600), 3.4, 2.6, 20), ell_mask(6.0, Z(1675), 2.8, 2.6, 21), ell_mask(13.8, Z(1690), 3.4, 2.6, 22))
    w = Web(18, 3.0, 17.2, Z(1775), Z(1560), m, 0.64, strands=[([(8.8, Z(1600)), (6.6, Z(1655)), (4.4, Z(1715))], 0.18, 0.05, 0.3), ([(8.8, Z(1600)), (12.0, Z(1660)), (16.2, Z(1735))], 0.18, 0.05, 0.2)])
    add('rear_r', *w.build(1, 14))
    # 9. ceiling scraps
    for i, (sd, px, s, rs, rz) in enumerate([(1, 520, 14.8, 3.2, 2.6), (-1, 900, 15.0, 3.0, 2.4), (1, 1390, 15.2, 3.2, 2.6), (-1, 1340, 14.6, 3.0, 2.2), (1, 660, 15.4, 2.6, 2.2)]):
        z = Z(px); m = ell_mask(s, z, rs, rz, 30+i)
        w = Web(30+i, s-rs*1.15, s+rs*1.15, z-rz*1.2, z+rz*1.2, m, 0.56, base=0.05, rise=0.2, strands=[([(s, z), (s-rs*0.6, z+rz*0.5), (s-rs*1.1, z+rz*0.9)], 0.14, 0.03, 0.1), ([(s, z), (s+rs*0.5, z-rz*0.5), (s+rs*1.0, z-rz*0.95)], 0.14, 0.03, 0.1)])
        add('roof%d' % i, *w.build(sd, 9))
    for i, (sd, px, s, rs, rz) in enumerate([(-1, 470, 16.2, 2.2, 3.0), (1, 840, 16.2, 2.2, 3.4), (1, 470, 14.4, 3.4, 2.2), (-1, 760, 14.2, 3.4, 2.4), (1, 1490, 14.6, 3.4, 2.4), (-1, 1660, 14.4, 3.4, 2.6), (1, 240, 14.6, 3.2, 2.6)]):
        z = Z(px); m = ell_mask(s, z, rs, rz, 50+i, 0.34)
        w = Web(50+i, s-rs*1.15, s+rs*1.15, z-rz*1.2, z+rz*1.2, m, 0.62, base=0.06, rise=0.22, strands=[([(s, z), (s-rs*0.5, z+rz*0.5), (s-rs*1.1, z+rz*0.8)], 0.17, 0.03, 0.15), ([(s, z), (s+rs*0.4, z-rz*0.6), (s+rs*1.0, z-rz*0.95)], 0.17, 0.03, 0.15), ([(s, z), (s-rs*0.6, z-rz*0.4), (s-rs*1.1, z-rz*0.9)], 0.15, 0.03, 0.15)])
        add('roofb%d' % i, *w.build(sd, 12))
    # 9b. foot webs in the barrel bays: floor edge, corner and lower wall
    for i, (sd, px, rz) in enumerate([(-1, 728, 1.7), (-1, 955, 2.1), (-1, 1365, 2.1), (1, 400, 1.9), (1, 615, 1.5), (1, 1345, 2.6), (-1, 200, 2.2)]):
        z = Z(px); c = float(s_wall(sd, np.array([z], F))[0])
        m = mor(ell_mask(c - 0.2, z, 2.3, rz, 60+i, 0.3), ell_mask(c + 2.4, z + rz*0.4, 1.8, rz*0.55, 70+i, 0.3))
        w = Web(60+i, c-3.2, c+4.6, z-rz*1.25, z+rz*1.25, m, 0.58, base=0.05, rise=0.24, strands=[([(c-0.4, z), (c-1.6, z+rz*0.4), (c-3.0, z+rz*0.9)], 0.17, 0.03, 0.2), ([(c-0.4, z), (c-1.5, z-rz*0.5), (c-2.9, z-rz*0.8)], 0.17, 0.03, 0.2), ([(c-0.4, z), (c+1.6, z+rz*0.3), (c+4.4, z+rz*0.7)], 0.18, 0.03, 0.25)], eggs=0.3)
        add('foot%d' % i, *w.build(sd, 12))
    # 9c. resin climbing over the bulkhead arches
    for i, (sd, px, s0, s1) in enumerate([(-1, 345, 5.5, 18.5), (1, 447, 7.5, 18.0), (1, 668, 6.5, 18.5), (-1, 905, 8.0, 18.0), (1, 1003, 6.5, 18.0), (-1, 1284, 7.5, 18.5), (1, 1416, 8.0, 17.5), (-1, 1552, 7.0, 18.0), (1, 1768, 7.0, 18.0), (-1, 152, 8.0, 18.0)]):
        z = Z(px); c = (s0+s1)/2; n = Waves(80+i, 0.5)
        def rm(s, zz, z=z, s0=s0, s1=s1, n=n): return np.clip((1 - np.abs(zz - z - 0.3*n(s, 0*s, 0*s))/(0.75 + 0.45*n(s+9, 0*s, 0*s)))*1.6, 0, 1) * np.clip((s-s0)/1.5, 0, 1) * np.clip((s1-s)/2.0, 0, 1) * np.clip(1.1 + 0.9*n(s*1.6, 0*s+4, 0*s), 0, 1)
        w = Web(80+i, s0, s1, z-1.6, z+1.6, rm, 0.5, base=0.3, rise=0.22, strands=[([(s0+0.3, z+0.2), (s0+3, z-0.25), (c, z+0.2), (s1-3, z-0.2), (s1-0.5, z+0.1)], 0.2, 0.05, 0.2)], eggs=0.3)
        add('rib%d' % i, *w.build(sd, 8))
    # 9d. slanted side walls of the two alcoves
    for i, (ax, apx, bx, bpx) in enumerate([(-9.77, 345, -13.5, 385), (-13.5, 640, -9.77, 682), (9.77, 1003, 13.5, 965), (13.5, 708, 9.77, 668)]):
        a = np.array([ax, 0, Z(apx)], F); b = np.array([bx, 0, Z(bpx)], F)
        u = (b-a)/np.linalg.norm(b-a); n = np.array([u[2], 0, -u[0]], F)                          # u x up = -n
        mid = np.array([np.sign(ax)*9.5, 0, Z(520) if ax < 0 else Z(837)], F)
        if (mid - a) @ n < 0: a, b = b, a; u = -u; n = -n
        L = float(np.linalg.norm(b-a)); far = 0.0 if abs(a[0]) > abs(b[0]) else L                # deep corner of the bay
        def pm(_sd, s, y, d, a=a, u=u, n=n): return (a[None] + s[:,None]*u[None] + np.stack([0*y, y, 0*y], 1) + d[:,None]*n[None]).astype(F)
        m = mor(ell_mask(far, 0.3, 3.2, 2.6, 90+i, 0.3), ell_mask(far, 3.4, 2.6, 1.8, 95+i, 0.3)); q = lambda t: far + (L-2*far)*t
        w = Web(90+i, 0.0, L, FLOOR, 4.5, m, 0.6, base=0.1, rise=0.24, strands=[([(q(0), 0.2), (q(.35), 1.2), (q(.7), 2.9), (q(.95), 4.3)], 0.19, 0.04, 0.25), ([(q(0), 0.2), (q(.4), 0.0), (q(.9), -0.6)], 0.17, 0.04, 0.2), ([(q(0), 0.4), (q(.15), 2.2), (q(.2), 4.4)], 0.17, 0.05, 0.2)], eggs=0.32)
        w.map = pm; add('slant%d' % i, *w.build(1, 10))
    # 10. canopy over the Host, and the curtain of resin it hangs from (open below so the walkway stays clear)
    hz = Z(1160); cs = 18.2 + HW - RX
    m = mor(ell_mask(cs, hz, 5.6, 5.2, 41, 0.18, 0.5)); st = []
    for k in range(7):
        a = k * 0.9 + 0.3; st.append(([(cs + np.cos(a)*0.8, hz + np.sin(a)*0.8), (cs + np.cos(a+.2)*2.8, hz + np.sin(a+.2)*2.6), (cs + np.cos(a)*5.4, hz + np.sin(a)*5.0)], 0.22, 0.05, 0.25))
    w = Web(40, cs-6.2, cs+6.2, hz-5.8, hz+5.8, m, 0.74, base=0.12, rise=0.42, strands=st, eggs=0.3, dmax=1.3); add('canopy', *w.build(1, 26))
    def curtain(side, s, y, d):
        R = 4.9 - 1.1*np.clip((y - 1.0)/5.0, 0, 1)**1.5 - d; a = s / 4.6
        return np.stack([-np.sin(a)*R, y, hz - np.cos(a)*R], 1).astype(F)
    def cm(s, y):
        arch = 3.3 + 0.9*np.cos(np.clip(s/4.6, -1.5, 1.5)*1.6)*0.3; n = Waves(44, 0.4)(s, y, 0*s)
        up = np.clip((y - arch + 0.35*n)/1.2, 0, 1); leg = np.clip(1.15 - np.abs(np.abs(s) - 5.3)/1.0 + 0.2*n, 0, 1)*np.clip((y + 0.2)*2, 0, 1); return np.maximum(up, leg)*np.clip((6.8 - np.abs(s))/0.8, 0, 1)
    st = [([(sg*5.3, 0.0), (sg*5.0, 2.0), (sg*4.2, 4.2), (sg*2.6, 6.0)], 0.3, 0.2, 0.2) for sg in (-1, 1)] + [([(sg*5.6, 0.05), (sg*6.1, 2.4), (sg*6.0, 4.4), (sg*5.4, 6.0)], 0.18, 0.12, 0.1) for sg in (-1, 1)] + [([(-4.6, 3.4), (-2.2, 4.1), (0, 4.3), (2.2, 4.1), (4.6, 3.4)], 0.16, 0.16, 0.1)]
    w = Web(41, -7.0, 7.0, -0.1, 6.15, cm, 0.78, base=0.12, rise=0.3, strands=st, eggs=0.34, dmax=1.1); w.map = curtain; add('curtain', *w.build(1, 26))
    save_glb(OUT + '/hive_webs.glb', W)
    # brood clusters and egg nests
    B = {}
    def addb(name, r): B[name + '_resin'], B[name + '_vein'], B[name + '_egg'] = r; print(name, round(time.time()-t0, 1), 's')
    addb('brood_l', cluster(1, (X(722), Z(518)), 1.55, 11, 1.0, 11, 3.0, egg_r=0.62))
    addb('brood_r', cluster(2, (X(1208), Z(837)), 1.55, 12, 1.0, 12, 3.0, egg_r=0.6))
    addb('brood_rl', cluster(3, (X(792), Z(1531)), 1.15, 9, 1.0, 10, 2.4, egg_r=0.5))
    addb('nest_a', cluster(4, (X(783), Z(325)), 0.85, 6, 0.75, 8, 1.7, egg_r=0.46, arm_r=0.15))
    addb('nest_b', cluster(5, (X(690), Z(618)), 0.8, 5, 0.75, 6, 1.2, egg_r=0.48, arm_r=0.14))
    addb('nest_c', cluster(6, (X(1168), Z(1072)), 0.8, 5, 0.75, 8, 1.6, egg_r=0.46, arm_r=0.14))
    addb('nest_d', cluster(7, (X(1152), Z(1590)), 0.85, 5, 0.8, 8, 1.7, egg_r=0.5, arm_r=0.15))
    addb('nest_e', cluster(8, (X(1084), Z(318)), 0.55, 1, 0.9, 9, 1.7, egg_r=0.5, arm_r=0.14))
    addb('nest_f', cluster(9, (X(1090), Z(940)), 0.5, 1, 0.9, 8, 1.5, egg_r=0.52, arm_r=0.13))
    hoses = []; gl = []
    def hose(px, y=0.1, r=0.1, rings=0.12, end=None):
        P = [(X(b), FLOOR + y + 0.04*np.sin(i*2.1), Z(a)) for i, (a, b) in enumerate(px)]
        if end is not None: P[-1] = (P[-1][0], end, P[-1][2])
        a, b = conduit(P, r, rings); hoses.append(a); gl.append(b)
    hose([(312, 868), (300, 840), (306, 815), (318, 800)], 0.12, 0.13); hose([(490, 768), (482, 800), (445, 820), (420, 845), (400, 866)], 0.1, 0.11)
    hose([(655, 770), (640, 800), (622, 840), (612, 880)], 0.14, 0.14); hose([(1040, 770), (1060, 800), (1085, 795), (1105, 765)], 0.1, 0.1)
    hose([(1135, 758), (1160, 780), (1200, 785), (1225, 752)], 0.1, 0.12); hose([(1440, 855), (1470, 860), (1500, 835)], 0.1, 0.1)
    hose([(1640, 775), (1635, 810), (1612, 850), (1585, 892)], 0.14, 0.14); hose([(735, 1125), (750, 1150), (752, 1185)], 0.12, 0.13)
    hose([(930, 1118), (915, 1150), (905, 1185)], 0.12, 0.13); hose([(985, 1130), (1010, 1122), (1035, 1140), (1048, 1165)], 0.1, 0.1)
    hose([(1240, 1148), (1290, 1135), (1335, 1105), (1345, 1060), (1380, 1035)], 0.1, 0.11); hose([(1552, 1042), (1580, 1065), (1585, 1095), (1612, 1112)], 0.1, 0.12)
    B['hose_resin'] = join(hoses); B['hose_vein'] = join(gl)
    save_glb(OUT + '/hive_broods.glb', B)
    print('total', time.time()-t0)
