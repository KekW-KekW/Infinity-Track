"""Bakes the Go-Kart car textures (res://assets/kart/tex). All tile seamlessly. Needs numpy + scipy.
   python scripts/tools/kart_textures.py
   road = fine race asphalt (alpha = roughness), grass = mown circuit grass, gravel = run-off trap, each with a normal map."""
import os, struct, zlib
import numpy as np
from scipy import ndimage as ndi

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "kart", "tex")
os.makedirs(OUT, exist_ok=True)
N = 1024

def png(name, a):
    a = np.clip(a * 255.0 + 0.5, 0, 255).astype(np.uint8)
    if a.ndim == 2:
        a = a[..., None]
    h, w, c = a.shape
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, -1)], axis=1).tobytes()
    def ch(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    ct = {1: 0, 2: 4, 3: 2, 4: 6}[c]
    with open(os.path.join(OUT, name + ".png"), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, ct, 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 7)) + ch(b"IEND", b""))
    print(name, a.shape)

def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def spec(seed, fx, fy, beta=1.0, n=N):
    """Tileable band-limited noise, 0..1. fx / fy = centre frequencies (cycles per tile)."""
    r = np.random.default_rng(seed)
    f = np.fft.fft2(r.standard_normal((n, n)))
    ky = np.fft.fftfreq(n, 1 / n)[:, None]; kx = np.fft.fftfreq(n, 1 / n)[None, :]
    d = np.sqrt((kx / fx) ** 2 + (ky / fy) ** 2)
    g = np.where(d > 0, 1.0 / (1.0 + d ** (2 * beta + 1)), 0)
    g[0, 0] = 0
    o = np.real(np.fft.ifft2(f * g))
    o = (o - o.mean()) / o.std()
    return np.clip(0.5 + o * 0.18, 0, 1)

def fbm(seed, f, octv=5, n=N, ax=1.0):
    o = 0; amp = 1; t = 0
    for i in range(octv):
        o = o + amp * (spec(seed + i * 13, f * ax * 2 ** i, f * 2 ** i, 3, n) - 0.5); t += amp; amp *= 0.55
    o = o / o.std()
    return np.clip(0.5 + o * 0.18, 0, 1)

def warp(img, dx, dy):
    """Tileable lookup offset, in tile units."""
    n = img.shape[0]
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    return ndi.map_coordinates(img, [yy + dy * n, xx + dx * n], order=1, mode="grid-wrap")

def worley(seed, cells, n=N):
    """F1, F2, id for jittered tileable cells."""
    r = np.random.default_rng(seed)
    pts = r.random((cells, cells, 2)); ids = r.random((cells, cells))
    yy, xx = np.mgrid[0:n, 0:n] / n * cells
    ci = np.floor(yy).astype(int); cj = np.floor(xx).astype(int)
    f1 = np.full((n, n), 9.0); f2 = np.full((n, n), 9.0); idd = np.zeros((n, n))
    for di in range(-2, 3):
        for dj in range(-2, 3):
            i = ci + di; j = cj + dj
            p = pts[i % cells, j % cells]
            d = np.hypot(i + p[..., 0] - yy, j + p[..., 1] - xx)
            nearer = d < f1
            f2 = np.where(nearer, f1, np.minimum(f2, d))
            idd = np.where(nearer, ids[i % cells, j % cells], idd)
            f1 = np.where(nearer, d, f1)
    return f1, f2, idd

def normal(h, strength):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    z = np.ones_like(h); l = np.sqrt(gx ** 2 + gy ** 2 + 1)
    return np.dstack([-gx / l, gy / l, z / l]) * 0.5 + 0.5

def mix(a, b, t):
    if np.ndim(t) == 2: t = t[..., None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


def strokes(seed, count, length, width, angle, spread, taper=True):
    """Tileable field of short painted strokes: height 0..1 and a random tone per stroke (later strokes lie on top)."""
    r = np.random.default_rng(seed)
    h = np.zeros((N, N)); tone = np.full((N, N), 0.5)
    for k in range(count):
        cx, cy = r.random(2) * N
        a = angle + r.normal() * spread
        l = length * r.uniform(0.6, 1.3); w = width * r.uniform(0.7, 1.3)
        m = int(l * 0.6 + w + 2)
        yy, xx = np.mgrid[-m:m + 1, -m:m + 1]
        u = (xx * np.cos(a) + yy * np.sin(a)) / l + 0.5
        v = (-xx * np.sin(a) + yy * np.cos(a)) / w + 0.35 * (u - 0.5) ** 2 * r.uniform(-4, 4)
        ww = (1.0 - u * 0.85) if taper else 1.0
        on = (u > 0) & (u < 1) & (np.abs(v) < 0.5 * ww)
        iy = (int(cy) + yy[on]) % N; ix = (int(cx) + xx[on]) % N
        h[iy, ix] = 0.35 + 0.65 * u[on] - 0.35 * np.abs(v[on]) + r.uniform(-0.1, 0.1)
        tone[iy, ix] = r.random()
    return h, tone

def road():
    f1, f2, idd = worley(5, 150)
    stone = np.clip(1.0 - f1 * 1.25, 0, 1)
    tint = ss(0.72, 1.0, idd)
    mac = fbm(11, 3, 5); fine = spec(3, 260, 260, 2)
    h = stone * 0.55 + fine * 0.35 + mac * 0.1
    base = mix(np.array([0.15, 0.15, 0.165]), np.array([0.235, 0.23, 0.235]), mac)
    col = base * (0.72 + 0.5 * stone[..., None]) * (0.85 + 0.3 * fine[..., None])
    col = mix(col, np.array([0.46, 0.44, 0.42]), tint * stone * 0.5)
    # A few hairline cracks, tar-sealed by the track crew.
    w1, w2, _ = worley(21, 4)
    wx = (fbm(31, 6, 4) - 0.5) * 0.16; wy = (fbm(32, 6, 4) - 0.5) * 0.16
    edge = warp(w2 - w1, wx, wy)
    keep = ss(0.5, 0.62, fbm(40, 2, 3))
    seal = (1 - ss(0.012, 0.03, edge)) * keep
    hair = (1 - ss(0.0, 0.007, edge)) * (1 - keep) * ss(0.45, 0.55, fbm(44, 3, 3))
    col = mix(col, np.array([0.05, 0.05, 0.058]), np.clip(seal + hair * 0.8, 0, 1))
    h = h * (1 - seal) + 0.5 * seal - hair * 0.4
    rough = np.clip(0.86 - 0.12 * stone + 0.1 * (mac - 0.5) - 0.35 * seal, 0, 1)
    png("road_a", np.dstack([col, rough])); png("road_n", normal(h, 2.2))

def grass():
    h, tone = strokes(7, 26000, 46, 7.5, -np.pi / 2, 0.55)
    mac = fbm(8, 4, 4)
    dark = np.array([0.10, 0.20, 0.05]); mid = np.array([0.22, 0.38, 0.09]); lite = np.array([0.44, 0.56, 0.17])
    col = mix(mix(dark, mid, ss(0.2, 0.75, h)), lite, ss(0.62, 1.15, h * 0.75 + tone * 0.45))
    col = mix(col, np.array([0.46, 0.42, 0.18]), ss(0.93, 1.0, tone) * 0.7)
    col = col * (0.82 + 0.36 * mac[..., None])
    png("grass_a", np.dstack([col, np.clip(0.95 - 0.2 * h, 0, 1)])); png("grass_n", normal(h, 2.0))

def gravel():
    f1, f2, idd = worley(17, 46)
    e = ss(0.03, 0.22, f2 - f1)
    h = e * (0.4 + 0.6 * np.clip(1 - f1, 0, 1)) * (0.6 + 0.4 * idd)
    col = mix(np.array([0.52, 0.46, 0.37]), np.array([0.78, 0.72, 0.62]), idd)
    col = mix(col, np.array([0.42, 0.40, 0.40]), ss(0.8, 0.9, (idd * 7.3) % 1.0))
    col = col * (0.35 + 0.65 * e[..., None]) * (0.75 + 0.35 * fbm(19, 60, 3)[..., None])
    png("gravel_a", np.dstack([col, np.full((N, N), 0.93)])); png("gravel_n", normal(h, 5.0))

road(); grass(); gravel()
