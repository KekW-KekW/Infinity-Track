"""Small SDF sculpting kit (numpy only): smooth-blended shapes on a grid -> surface nets mesh with baked occlusion -> GLB."""
import numpy as np, json, struct

F = np.float32

def v3(*a): return np.array(a, dtype=F)

def smin(a, b, k):
    if k <= 0: return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * k * 0.25

def smax(a, b, k): return -smin(-a, -b, k)

class Waves:
    """Cheap band-limited noise: sum of sines in random directions, roughly -1..1."""
    def __init__(s, seed, freq, n=10):
        r = np.random.default_rng(seed)
        d = r.normal(size=(n, 3)); d /= np.linalg.norm(d, axis=1)[:, None]
        s.k = (d * freq * r.uniform(0.6, 1.5, (n, 1)) * 2 * np.pi).astype(F)
        s.p = r.uniform(0, 2 * np.pi, n).astype(F); s.n = n
    def __call__(s, x, y, z):
        o = 0
        for k, p in zip(s.k, s.p): o = o + np.sin(x * k[0] + y * k[1] + z * k[2] + p)
        return o * F(1.6 / s.n ** 0.5 / 1.6)

class Grid:
    def __init__(s, lo, hi, h, fill=1.0):
        s.lo = np.array(lo, F); s.h = F(h)
        s.n = np.ceil((np.array(hi) - s.lo) / h).astype(int) + 1
        s.D = np.full(s.n, fill, F)
        s.ax = [s.lo[i] + np.arange(s.n[i], dtype=F) * s.h for i in range(3)]
    def _sl(s, a, b):
        i0 = np.clip(np.floor((np.array(a) - s.lo) / s.h).astype(int), 0, s.n)
        i1 = np.clip(np.ceil((np.array(b) - s.lo) / s.h).astype(int) + 1, 0, s.n)
        return None if np.any(i1 <= i0) else tuple(slice(i0[i], i1[i]) for i in range(3))
    def _pts(s, sl):
        return s.ax[0][sl[0]][:, None, None], s.ax[1][sl[1]][None, :, None], s.ax[2][sl[2]][None, None, :]
    def op(s, fn, a, b, k, mode='add'):
        pad = k + 3 * s.h
        sl = s._sl(np.array(a) - pad, np.array(b) + pad)
        if sl is None: return
        d = np.broadcast_to(fn(*s._pts(sl)), s.D[sl].shape)
        s.D[sl] = smin(s.D[sl], d, k) if mode == 'add' else smax(s.D[sl], -d, k)
    # ---- shapes
    def ell(s, c, r, k=0.1, mode='add', rot=None):
        c = np.array(c, F); r = np.array(r, F) * np.ones(3, F); R = r.max()
        def fn(x, y, z):
            x, y, z = x - c[0], y - c[1], z - c[2]
            if rot is not None:
                m = rot
                x, y, z = m[0,0]*x+m[1,0]*y+m[2,0]*z, m[0,1]*x+m[1,1]*y+m[2,1]*z, m[0,2]*x+m[1,2]*y+m[2,2]*z
            k0 = np.sqrt((x/r[0])**2 + (y/r[1])**2 + (z/r[2])**2)
            k1 = np.sqrt((x/r[0]**2)**2 + (y/r[1]**2)**2 + (z/r[2]**2)**2)
            return k0 * (k0 - 1) / np.maximum(k1, 1e-6)
        s.op(fn, c - R, c + R, k, mode)
    def cone(s, a, b, ra, rb, k=0.05, mode='add', sq=None):
        """Capsule whose radius goes from ra to rb. sq=(axis vector, factor) flattens along an axis."""
        a = np.array(a, F); b = np.array(b, F); ab = b - a; L2 = max(float(ab @ ab), 1e-9); R = max(ra, rb)
        def fn(x, y, z):
            px, py, pz = x - a[0], y - a[1], z - a[2]
            t = np.clip((px*ab[0] + py*ab[1] + pz*ab[2]) / L2, 0, 1)
            qx, qy, qz = px - t*ab[0], py - t*ab[1], pz - t*ab[2]
            if sq is not None:
                ax, f = sq; w = qx*ax[0] + qy*ax[1] + qz*ax[2]
                d = np.sqrt(qx*qx + qy*qy + qz*qz + w*w*(f*f - 1))
            else: d = np.sqrt(qx*qx + qy*qy + qz*qz)
            return d - (ra + (rb - ra) * t)
        s.op(fn, np.minimum(a, b) - R, np.maximum(a, b) + R, k, mode)
    def path(s, pts, r0, r1, k=0.05, power=1.0, mode='add'):
        pts = np.asarray(pts, F); n = len(pts) - 1
        rr = [r0 + (r1 - r0) * (i / n) ** power for i in range(n + 1)]
        for i in range(n): s.cone(pts[i], pts[i+1], rr[i], rr[i+1], k, mode)
    def add_noise(s, w, amp):
        x, y, z = s._pts((slice(None),)*3)
        s.D += w(x, y, z) * F(amp)
    def sample(s, P):
        q = (np.asarray(P, F) - s.lo) / s.h
        q = np.clip(q, 0, s.n - 1.001); i = np.floor(q).astype(int); f = q - i
        o = 0
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = (f[:,0] if dx else 1-f[:,0]) * (f[:,1] if dy else 1-f[:,1]) * (f[:,2] if dz else 1-f[:,2])
                    o = o + w * s.D[np.minimum(i[:,0]+dx, s.n[0]-1), np.minimum(i[:,1]+dy, s.n[1]-1), np.minimum(i[:,2]+dz, s.n[2]-1)]
        return o
    def mesh(s, seal=True):
        D = s.D
        if seal:
            for a in range(3):
                for e in (0, -1):
                    ix = [slice(None)]*3; ix[a] = e
                    D[tuple(ix)] = np.maximum(D[tuple(ix)], s.h * 0.5)
        return nets(D, s.lo, s.h, s)

def nets(D, lo, h, g):
    n = np.array(D.shape); ins = D < 0
    cs = np.zeros(n - 1, np.int8)
    for dx in (0,1):
        for dy in (0,1):
            for dz in (0,1):
                cs += ins[dx:n[0]-1+dx, dy:n[1]-1+dy, dz:n[2]-1+dz]
    act = (cs > 0) & (cs < 8)
    idx = np.full(n - 1, -1, np.int64); C = np.argwhere(act); idx[act] = np.arange(len(C))
    acc = np.zeros((len(C), 3), F); cnt = np.zeros(len(C), F)
    cor = np.array([[i>>2&1, i>>1&1, i&1] for i in range(8)])
    val = np.stack([D[C[:,0]+c[0], C[:,1]+c[1], C[:,2]+c[2]] for c in cor], 1)
    for i in range(8):
        for b in (4, 2, 1):
            if i & b: continue
            j = i | b; va, vb = val[:, i], val[:, j]; m = (va < 0) != (vb < 0)
            t = np.where(m, va / np.where(m, va - vb, 1), 0)
            p = cor[i] + t[:, None] * (cor[j] - cor[i])
            acc[m] += p[m]; cnt[m] += 1
    V = lo + (C + acc / cnt[:, None]) * h
    quads = []
    for a in range(3):
        o = [x for x in range(3) if x != a]; u, v = (a+1) % 3, (a+2) % 3
        s0 = [slice(None)]*3; s1 = [slice(None)]*3; s0[a] = slice(0, -1); s1[a] = slice(1, None)
        A, B = ins[tuple(s0)], ins[tuple(s1)]
        E = np.argwhere(A != B)
        E = E[(E[:, u] > 0) & (E[:, v] > 0) & (E[:, u] < n[u]-1) & (E[:, v] < n[v]-1)]
        if not len(E): continue
        fl = A[E[:,0], E[:,1], E[:,2]]
        def cell(du, dv):
            c = E.copy(); c[:, u] -= du; c[:, v] -= dv
            return idx[c[:,0], c[:,1], c[:,2]]
        q = np.stack([cell(0,0), cell(1,0), cell(1,1), cell(0,1)], 1)
        q[~fl] = q[~fl][:, ::-1]
        quads.append(q)
    Q = np.concatenate(quads); Q = Q[(Q >= 0).all(1)]
    e = h * 0.75
    N = np.stack([g.sample(V + np.eye(3, dtype=F)[i]*e) - g.sample(V - np.eye(3, dtype=F)[i]*e) for i in range(3)], 1)
    N /= np.maximum(np.linalg.norm(N, axis=1), 1e-9)[:, None]
    T = np.concatenate([Q[:, [0,1,2]], Q[:, [0,2,3]]])
    # outward = counter-clockwise for glTF
    fn = np.cross(V[T[:,1]] - V[T[:,0]], V[T[:,2]] - V[T[:,0]])
    flip = (fn * N[T[:,0]]).sum(1) < 0
    T[flip] = T[flip][:, ::-1]
    return Mesh(V.astype(F), N.astype(F), T)

class Mesh:
    def __init__(s, V, N, T, C=None, U=None):
        s.V = np.asarray(V, F); s.N = np.asarray(N, F); s.T = np.asarray(T, np.int64)
        s.C = np.ones((len(s.V), 4), F) if C is None else np.asarray(C, F)
        s.U = np.zeros((len(s.V), 2), F) if U is None else np.asarray(U, F)
    def ao(s, g, r=(0.06, 0.2)):
        o = 1
        for q in r: o = o * np.clip(g.sample(s.V + s.N * q) / q, 0, 1) ** 0.7
        s.C[:, 0] = np.clip(o, 0, 1); return s
    def __add__(a, b):
        return Mesh(np.r_[a.V, b.V], np.r_[a.N, b.N], np.r_[a.T, b.T + len(a.V)], np.r_[a.C, b.C], np.r_[a.U, b.U])
    def move(s, t): s.V = s.V + np.array(t, F); return s
    def renormal(s):
        n = np.zeros_like(s.V); f = np.cross(s.V[s.T[:,1]]-s.V[s.T[:,0]], s.V[s.T[:,2]]-s.V[s.T[:,0]])
        for i in range(3): np.add.at(n, s.T[:, i], f)
        s.N = n / np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]; return s

def join(ms):
    o = None
    for m in ms: o = m if o is None else o + m
    return o

def catmull(P, n):
    P = np.asarray(P, F); Q = np.r_[[2*P[0]-P[1]], P, [2*P[-1]-P[-2]]]; out = []
    for i in range(len(P)-1):
        a, b, c, d = Q[i:i+4]
        for t in np.arange(n) / n:
            out.append(0.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    out.append(P[-1]); return np.array(out, F)

def tube(pts, rad, sides=8, col=(1,1,1,1), u=None, sway=None):
    """Tube along pts with a radius per point. sway = weight per point (alpha)."""
    P = np.asarray(pts, F); n = len(P); rad = np.broadcast_to(np.asarray(rad, F), (n,))
    T = np.gradient(P, axis=0); T /= np.maximum(np.linalg.norm(T, axis=1), 1e-9)[:, None]
    up = np.array([0,1,0], F) if abs(T[0][1]) < 0.9 else np.array([1,0,0], F)
    Ns = []
    for i in range(n):
        b = np.cross(T[i], up); b /= max(np.linalg.norm(b), 1e-9); up = np.cross(b, T[i]); Ns.append((up.copy(), b))
    a = np.arange(sides+1) / sides * 2*np.pi
    dr = np.gradient(rad) / np.maximum(np.linalg.norm(np.gradient(P, axis=0), axis=1), 1e-9)
    V = []; N = []; C = []; U = []; run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    for i in range(n):
        d = np.outer(np.cos(a), Ns[i][0]) + np.outer(np.sin(a), Ns[i][1])
        V.append(P[i] + d * rad[i]); m = d - T[i] * dr[i]; N.append(m / np.linalg.norm(m, axis=1)[:, None])
        c = np.tile(np.array(col if np.ndim(col) == 1 else col[i], F), (sides+1, 1))
        if sway is not None: c[:, 3] = sway[i]
        C.append(c); U.append(np.stack([a/(2*np.pi) if u is None else np.full_like(a, u), np.full_like(a, run[i])], 1))
    w = sides + 1; i, j = np.meshgrid(np.arange(n-1), np.arange(sides), indexing='ij'); k = (i*w+j).ravel()
    T_ = np.r_[np.c_[k, k+1, k+w], np.c_[k+1, k+w+1, k+w]]
    m = Mesh(np.concatenate(V), np.concatenate(N), T_, np.concatenate(C), np.concatenate(U))
    f = np.cross(m.V[m.T[:,1]]-m.V[m.T[:,0]], m.V[m.T[:,2]]-m.V[m.T[:,0]])
    if (f * m.N[m.T[:,0]]).sum() < 0: m.T = m.T[:, ::-1]
    return m

def ball(c, r, seg=14, rings=9, col=(1,1,1,1), rot=None, phase=0.0):
    r = np.array(r, F) * np.ones(3, F); th = np.linspace(0, np.pi, rings+1); ph = np.linspace(0, 2*np.pi, seg+1)
    t, p = np.meshgrid(th, ph, indexing='ij'); d = np.stack([np.sin(t)*np.cos(p), np.cos(t), np.sin(t)*np.sin(p)], -1).reshape(-1, 3).astype(F)
    V = d * r; N = d / r; N /= np.linalg.norm(N, axis=1)[:, None]
    if rot is not None: V = V @ rot.T; N = N @ rot.T
    w = seg + 1; i, j = np.meshgrid(np.arange(rings), np.arange(seg), indexing='ij'); k = (i*w+j).ravel()
    T_ = np.r_[np.c_[k, k+1, k+w], np.c_[k+1, k+w+1, k+w]]
    m = Mesh(V + np.array(c, F), N, T_, np.tile(np.array(col, F), (len(V), 1)), np.c_[np.full(len(V), phase), (1 - d[:,1]) * 0.5])
    f = np.cross(m.V[m.T[:,1]]-m.V[m.T[:,0]], m.V[m.T[:,2]]-m.V[m.T[:,0]])
    if (f * m.N[m.T[:,0]]).sum() < 0: m.T = m.T[:, ::-1]
    return m

def rot_to(d, spin=0.0):
    """Rotation matrix whose Y column points along d."""
    d = np.array(d, F); d /= np.linalg.norm(d); a = np.array([1,0,0], F) if abs(d[0]) < 0.9 else np.array([0,0,1], F)
    x = np.cross(a, d); x /= np.linalg.norm(x); z = np.cross(x, d)
    c, s = np.cos(spin), np.sin(spin)
    return np.stack([x*c + z*s, d, np.cross(x*c + z*s, d)], 1).astype(F)

def save_glb(path, parts):
    """parts: {node name: Mesh}"""
    buf = bytearray(); views = []; acc = []; meshes = []; nodes = []; mats = []
    def put(a, target, ct, typ, mm=False, norm=False):
        while len(buf) % 4: buf.append(0)
        views.append({"buffer":0,"byteOffset":len(buf),"byteLength":a.nbytes,"target":target}); buf.extend(a.tobytes())
        d = {"bufferView":len(views)-1,"componentType":ct,"count":len(a) if a.ndim > 1 else a.size,"type":typ}
        if mm: d["min"] = [float(x) for x in a.min(0)]; d["max"] = [float(x) for x in a.max(0)]
        if norm: d["normalized"] = True
        acc.append(d); return len(acc)-1
    tot = 0
    for name, m in parts.items():
        if m is None or not len(m.T): continue
        at = {"POSITION":put(m.V.astype(F),34962,5126,"VEC3",True),"NORMAL":put(m.N.astype(F),34962,5126,"VEC3"),
              "TEXCOORD_0":put(m.U.astype(F),34962,5126,"VEC2"),
              "COLOR_0":put((np.clip(m.C,0,1)*255+0.5).astype(np.uint8),34962,5121,"VEC4",False,True)}
        ix = put(m.T.astype(np.uint32).ravel(),34963,5125,"SCALAR")
        mats.append({"name":name}); meshes.append({"name":name,"primitives":[{"attributes":at,"indices":ix,"material":len(mats)-1}]})
        nodes.append({"name":name,"mesh":len(meshes)-1}); tot += len(m.T)
    while len(buf) % 4: buf.append(0)
    js = {"asset":{"version":"2.0","generator":"hive sculpt"},"scene":0,"scenes":[{"nodes":list(range(len(nodes)))}],"nodes":nodes,"meshes":meshes,"materials":mats,"accessors":acc,"bufferViews":views,"buffers":[{"byteLength":len(buf)}]}
    j = json.dumps(js).encode(); j += b' ' * (-len(j) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 12+8+len(j)+8+len(buf))); f.write(struct.pack('<II', len(j), 0x4E4F534A)); f.write(j)
        f.write(struct.pack('<II', len(buf), 0x004E4942)); f.write(bytes(buf))
    print(path.split('/')[-1], {k: len(m.T) for k, m in parts.items() if m is not None}, 'tris', tot)
