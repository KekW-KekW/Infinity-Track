"""Hand-inked textures for the Hivemind car (numpy only, all tile except the barrel wrap and the wing)."""
import sys, numpy as np, zlib, struct
OUT = sys.argv[1]
rng = np.random.default_rng(7)
def png(name, a):
    a = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8); h, w = a.shape[:2]; c = 1 if a.ndim == 2 else a.shape[2]
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, -1)], 1).tobytes(); ct = {1: 0, 3: 2, 4: 6}[c]
    ch = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    open(OUT + '/' + name, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, ct, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw, 7)) + ch(b'IEND', b''))
    print(name, a.shape)
def nse(n, beta, ax=1.0, ay=1.0, seed=0, lo=0):
    r = np.random.default_rng(seed); f = np.fft.fft2(r.normal(size=(n, n))); y, x = np.meshgrid(np.fft.fftfreq(n)*n, np.fft.fftfreq(n)*n, indexing='ij')
    k = np.hypot(x*ax, y*ay); k[0, 0] = 1; g = k ** -beta; g[k < lo] = 0; g[0, 0] = 0; o = np.fft.ifft2(f*g).real; return o / o.std()
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t*t*(3 - 2*t)
def voro(n, k, seed):
    r = np.random.default_rng(seed); P = r.random((k, 2))*n; y, x = np.mgrid[0:n, 0:n].astype(np.float32); a = np.full((n, n), 1e9, np.float32); b = a.copy()
    for p in P:
        dx = np.abs(x - p[0]); dx = np.minimum(dx, n - dx); dy = np.abs(y - p[1]); dy = np.minimum(dy, n - dy); d = np.hypot(dx, dy); m = d < a; b = np.where(m, a, np.minimum(b, d)); a = np.where(m, d, a)
    return a, b
def strokes(n, count, seed, ln=(18, 60), w=(0.7, 1.9), ang=None):
    """Tapered pen strokes in loose parallel bunches."""
    r = np.random.default_rng(seed); c = np.zeros((n, n), np.float32)
    for _ in range(count):
        x, y = r.random(2)*n; a = (r.uniform(0, np.pi) if ang is None else ang + r.normal(0, 0.25)); L = r.uniform(*ln); gap = r.uniform(4, 8)
        for k in range(r.integers(3, 9)):
            px = x - np.sin(a)*gap*k + r.normal(0, 1.5); py = y + np.cos(a)*gap*k + r.normal(0, 1.5); l = L*r.uniform(0.5, 1); ww = r.uniform(*w); m = int(l/2 + 4)
            X, Y = np.meshgrid(np.arange(-m, m+1), np.arange(-m, m+1)); u = X*np.cos(a) + Y*np.sin(a); v = -X*np.sin(a) + Y*np.cos(a) + 0.0015*u*u*r.choice([-1, 1]); t = np.clip(1 - np.abs(u)/(l/2), 0, 1)
            s = np.clip(ww*np.sqrt(t) - np.abs(v) + 0.5, 0, 1)*(t > 0); ix = (int(px) + X) % n; iy = (int(py) + Y) % n; c[iy, ix] = np.maximum(c[iy, ix], s)
    return c
def normal(h, s):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1))*s; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0))*s; l = np.sqrt(gx*gx + gy*gy + 1); return np.stack([-gx/l*.5 + .5, gy/l*.5 + .5, 1/l*.5 + .5], -1)

N = 1024
# ---- ink: R fibres, G cell wrinkles (1 = line), B blotches, A pen hatching
fib = nse(N, 1.1, 1.0, 5.5, 1, 4); a1, b1 = voro(N, 190, 3); a2, b2 = voro(N, 900, 4); blot = nse(N, 1.9, 1, 1, 5)
cr = np.maximum(1 - ss(1.0, 5.5, (b1 - a1) + 1.2*nse(N, 1.4, seed=8)), 0.6*(1 - ss(0.5, 3.0, b2 - a2)))*(0.35+0.65*ss(-1.1, 0.4, nse(N, 1.7, seed=9))); hat = strokes(N, 520, 11)
png('ink.png', np.stack([0.5 + fib*0.17, cr, 0.5 + blot*0.2, hat], -1))
hgt = 0.35*ss(0, 16, b1 - a1) + 0.2*ss(0, 8, b2 - a2) + fib*0.06 + nse(N, 1.2, seed=12)*0.03
png('ink_n.png', normal(hgt, 5.0))
# ---- deck grating: square holes, 8 x 8 per tile (alpha = steel)
M = 512; q = M/8; y, x = np.mgrid[0:M, 0:M] + 0.5; fx, fy = np.abs((x % q)/q - 0.5), np.abs((y % q)/q - 0.5); box = np.maximum(fx, fy); rd = np.where((fx > 0.25) & (fy > 0.25), 0.25 + np.hypot(fx - 0.25, fy - 0.25), box)
hole = 1 - ss(0.345, 0.37, rd); g1 = nse(M, 1.5, seed=20); g2 = nse(M, 1.0, seed=21, lo=6); rust = ss(0.35, 1.0, g1 + 0.35*g2)
st = np.stack([0.34 + 0.03*g2, 0.335 + 0.03*g2, 0.34 + 0.03*g2], -1); ru = np.stack([0.42 + 0.06*g2, 0.2 + 0.04*g2, 0.1 + 0.02*g2], -1)
c = st*(1 - rust[..., None]) + ru*rust[..., None]; edge = ss(0.375, 0.42, rd)*(1 - ss(0.455, 0.5, np.maximum(fx, fy))*0.25); c = c*(0.3 + 0.75*edge)[..., None]; c *= (1 - 0.55*strokes(M, 90, 22, (10, 26), (0.5, 1.1)))[..., None]
png('grate.png', np.concatenate([c, (1 - hole)[..., None]], -1)); png('grate_n.png', normal(ss(0.35, 0.44, rd)*0.8, 5.0))
# ---- tread plate
u = ((x + y)/q*1.0) % 2; v = ((x - y)/q*1.0) % 2; par = (np.floor((x + y)/q) + np.floor((x - y)/q)) % 2; lu = np.where(par == 0, (u % 1) - 0.5, (v % 1) - 0.5); lv = np.where(par == 0, (v % 1) - 0.5, (u % 1) - 0.5); lz = 1 - ss(0.75, 1.0, np.hypot(lu/0.42, lv/0.13)); g3 = nse(M, 1.6, seed=30); g4 = nse(M, 1.0, seed=31, lo=8)
ru = ss(0.5, 1.15, g3 + 0.3*g4); base = np.stack([0.36 + 0.025*g4, 0.36 + 0.025*g4, 0.355 + 0.025*g4], -1); rc = np.stack([0.4 + 0.05*g4, 0.2 + 0.03*g4, 0.11 + 0.02*g4], -1); c = base*(1 - ru[..., None]*(1 - 0.5*lz[..., None])) + rc*(ru*(1 - 0.5*lz))[..., None]
rim = ss(0.6, 0.9, np.hypot(lu/0.42, lv/0.13))*(1 - ss(1.0, 1.35, np.hypot(lu/0.42, lv/0.13))); c = c*(0.8 + 0.35*lz - 0.4*rim)[..., None]*(1 - 0.5*strokes(M, 70, 32, (14, 36), (0.5, 1.2)))[..., None]
png('tread.png', c); png('tread_n.png', normal(lz*0.5 + g4*0.02, 4.0))
# ---- barrel wrap, u once round, v top to bottom
H, WW = 704, 1728; y, x = np.mgrid[0:H, 0:WW] + 0.5; U = x/WW; V = y/H; px = U*2*np.pi*0.56; py = V*1.42      # metres
def tn(b, s, **k): z = nse(1728, b, seed=s, **k); return z[:H, :WW]
n1, n2, n3 = tn(1.8, 40), tn(1.1, 41, lo=6), tn(1.5, 42, ax=1.0, ay=0.12)
yel = np.array([0.93, 0.68, 0.06]); c = yel*(0.88 + 0.07*n2 + 0.08*n1)[..., None]; c = np.broadcast_to(c, (H, WW, 3)).copy()
def put(col, m): global c; c = c*(1 - m[..., None]) + np.array(col)*m[..., None]
blk = (0.055, 0.05, 0.05)
diag = (px*1.0 + py*1.0) % 0.2515; band = ((py > 0.115) & (py < 0.275)); put(blk, band*ss(0.0, 0.006, np.minimum(diag, 0.1257 - diag))*1.0)
for yy in (0.11, 0.28): put(blk, 1 - ss(0.004, 0.008, np.abs(py - yy)))
# label: triangle with the biohazard sign, centred at u = 0 (and once more on the far side)
for cu in (0.0, 0.5, 1.0):
    qx = px - cu*2*np.pi*0.56; qy = -(py - 0.72)
    def tri(r, rr): 
        k = np.sqrt(3); X = np.abs(qx) - r; Y = qy + r/k; m = X + k*Y > 0; X2 = np.where(m, (X - k*Y)/2, X); Y2 = np.where(m, (-k*X - Y)/2, Y); X2 = X2 - np.clip(X2, -2*r, 0); return -np.hypot(X2, Y2)*np.sign(Y2) - rr
    t = tri(0.19, 0.028); put(blk, 1 - ss(0.0, 0.004, t)); put(yel*0.97, 1 - ss(0.0, 0.004, t + 0.02)); cy = -0.026; K = 1.28
    m = np.zeros_like(px)
    for a in (90, 210, 330):
        a = np.radians(a); ox, oy = np.cos(a), np.sin(a); d1 = np.hypot(qx - ox*0.042*K, qy - cy - oy*0.042*K); d2 = np.hypot(qx - ox*0.058*K, qy - cy - oy*0.058*K); m = np.maximum(m, (1 - ss(0.047*K, 0.05*K, d1))*ss(0.036*K, 0.039*K, d2))
    rr = np.hypot(qx, qy - cy); m *= ss(0.011*K, 0.014*K, rr); ring = (1 - ss(0.0, 0.003, np.abs(rr - 0.043*K) - 0.0055*K)); gap = np.zeros_like(px)
    for a in (90, 210, 330): a = np.radians(a); gap = np.maximum(gap, 1 - ss(0.036*K, 0.04*K, np.hypot(qx - np.cos(a)*0.058*K, qy - cy - np.sin(a)*0.058*K)))
    put(blk, np.maximum(m, ring*gap))
put(blk, ((py > 1.08) & (py < 1.1))*0.0)
# chipped paint, rust runs, dirt, pen work
chip = ss(1.5, 1.62, n1*0.8 + n2*0.28 + 0.5*ss(0.10, 0.0, np.abs(py - 0.47)) + 0.5*ss(0.1, 0.0, np.abs(py - 0.96)) + 0.9*ss(1.25, 1.42, py) + 0.5*ss(0.07, 0.0, py)); rim = ss(1.36, 1.5, n1*0.8 + n2*0.28 + 0.5*ss(0.10, 0.0, np.abs(py - 0.47)) + 0.5*ss(0.1, 0.0, np.abs(py - 0.96)) + 0.9*ss(1.25, 1.42, py) + 0.5*ss(0.07, 0.0, py))
put((0.1, 0.045, 0.02), rim*0.85); cc = np.stack([0.36 + 0.07*n2, 0.16 + 0.04*n2, 0.08 + 0.02*n2], -1); c = c*(1 - chip[..., None]) + cc*chip[..., None]
run = ss(0.9, 1.7, n3)*ss(0.05, 0.5, py); put((0.42, 0.2, 0.05), run*0.55); c *= (1 - 0.5*ss(0.5, 1.6, tn(1.7, 44))*ss(0.4, 1.4, py))[..., None]
h = strokes(1728, 330, 45, (16, 52), (0.7, 1.7), np.pi/2)[:H, :WW]; c *= (1 - 0.72*h)[..., None]
for yy in (0.0, 0.47, 0.96, 1.39): c *= (1 - 0.6*(1 - ss(0.004, 0.016, np.abs(py - yy - 0.04))) )[..., None]
png('barrel.png', c)
# ---- wasp wing: u root to tip, v front to back
H, WW = 256, 512; y, x = np.mgrid[0:H, 0:WW] + 0.5; U = x/WW; V = y/H
top = 0.5 - 0.46*np.sin(np.pi*np.clip(U*0.96 + 0.04, 0, 1)**1.25)**0.55*(0.35 + 0.65*U**0.4); bot = 0.5 + 0.46*np.sin(np.pi*np.clip(U*0.96 + 0.04, 0, 1)**0.95)**0.7*(0.3 + 0.7*U**0.5); ins = np.minimum(V - top, bot - V)
rngv = np.random.default_rng(3); P = np.array([(a, b) for a in np.linspace(0.05, 1, 9) for b in np.linspace(0.05, 0.95, 5)]) + rngv.normal(0, 0.03, (45, 2)); d = np.sort(np.stack([np.hypot((U - p[0])*2.0, (V - p[1])*1.0) for p in P], -1), -1); vein = 1 - ss(0.008, 0.02, d[..., 1] - d[..., 0])
for k in (0.25, 0.5, 0.72): vein = np.maximum(vein, 1 - ss(0.006, 0.016, np.abs(V - (top + (bot - top)*k*(0.6 + 0.4*U)))))
edge = 1 - ss(0.012, 0.034, ins); t = np.clip(U*0.8 + (V - 0.5)*0.5 + 0.1, 0, 1)[..., None]; c = np.array([0.35, 0.95, 1.0])*(1 - t) + np.array([0.95, 0.4, 0.95])*t; ln = np.maximum(vein*0.9, edge); c = c*(0.6 + 0.06*nse(512, 1.5, seed=60)[:H, :WW, None]) + ln[..., None]*0.3
al = np.where(ins > 0, 0.34 + 0.6*ln, 0)*ss(0.0, 0.006, ins); png('wing.png', np.concatenate([np.clip(c, 0, 1), al[..., None]], -1))
# ---- hull plate pen work (multiplied over the painted steel): R cracks and dents, G hatching
a1, b1 = voro(N, 60, 70); wv = nse(N, 1.6, seed=71); ln = (1 - ss(0.6, 2.6, np.abs(b1 - a1 + 14*wv)))*ss(0.2, 0.9, nse(N, 1.8, seed=72)); dent = strokes(N, 150, 73, (20, 90), (0.8, 2.2))
png('hull_ink.png', np.stack([np.clip(ln, 0, 1), strokes(N, 340, 74, (14, 46), (0.6, 1.5), 1.1), dent], -1))
