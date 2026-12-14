"""Bakes the Pirate Map textures (res://assets/pirate/tex). All tile seamlessly. Needs numpy + scipy.
   python scripts/tools/pirate_textures.py
   Each material gets <name>_a.png (albedo), <name>_n.png (OpenGL normal) and <name>_r.png (R = AO, G = roughness, B = metal)."""
import os, struct, sys, zlib
import numpy as np
from scipy import ndimage as ndi

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "pirate", "tex")
N = 1024
Y, X = np.mgrid[0:N, 0:N] / N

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

def cavity(h, s=6):
    """Small-scale occlusion from a height map, 0..1 (1 = open)."""
    return np.clip(1.0 + (h - ndi.gaussian_filter(h, s, mode="wrap")) * 3.0, 0.35, 1.0)

def mix(a, b, t):
    if np.ndim(t) == 2: t = t[..., None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t

def save(name, col, h, rough, strength, metal=0.0, ao=None, scale=1.0):
    ao = cavity(h) if ao is None else ao
    png(name + "_a", np.clip(col * (0.55 + 0.45 * ao[..., None]), 0, 1))
    png(name + "_n", normal(h, strength))
    png(name + "_r", np.dstack([ao, np.clip(rough, 0.04, 1), np.broadcast_to(metal, (N, N))]))

# ------------------------------------------------------------------ wood

def grain(seed, stretch=1.0):
    """Wood grain along X: long streaks, pores and wandering cathedral figure. Returns (tone, height)."""
    streak = spec(seed, 3 * stretch, 70, 1.2)
    fine = spec(seed + 1, 8 * stretch, 260, 1.0)
    wob = spec(seed + 2, 1.5, 3, 3) - 0.5
    rings = 0.5 + 0.5 * np.sin((Y * 22 + wob * 9 + (streak - 0.5) * 1.2) * 2 * np.pi)
    pores = (spec(seed + 3, 14 * stretch, 300, 0.7) > 0.74).astype(float)
    tone = streak * 0.5 + fine * 0.22 + rings * 0.28 - pores * 0.16
    return tone, streak * 0.35 + fine * 0.4 + rings * 0.18 - pores * 0.4

def planks(seed, rows, base, dark, light, gap_col, joints, weather, nail_col, gap=0.018):
    r = np.random.default_rng(seed)
    tone, gh = grain(seed)
    row = np.floor(Y * rows).astype(int); fy = Y * rows - row
    shift = r.random(rows)
    tone = np.stack([np.roll(tone[i], int(shift[int(i * rows / N)] * N)) for i in range(N)])
    gh = np.stack([np.roll(gh[i], int(shift[int(i * rows / N)] * N)) for i in range(N)])
    val = np.zeros((N, N)); hue = np.zeros((N, N)); lift = np.zeros((N, N))
    edge = np.minimum(fy, 1 - fy) / rows
    nails = np.zeros((N, N))
    for k in range(rows):
        cuts = np.sort((np.arange(joints) + r.random(joints) * 0.55 + (k % 2) * 0.5) / joints % 1.0)
        m = row == k
        seg = np.zeros((N, N), int)
        for c in cuts: seg += (X > c)
        seg %= joints
        vv = r.uniform(-1, 1, joints); hh = r.uniform(-1, 1, joints); ll = r.uniform(-1, 1, joints)
        val[m] = vv[seg[m]]; hue[m] = hh[seg[m]]; lift[m] = ll[seg[m]]
        for c in cuts:
            d = np.abs((X - c + 0.5) % 1.0 - 0.5)
            edge = np.where(m, np.minimum(edge, d), edge)
            for sx in (-0.014, 0.014):
                for sy in (0.25, 0.75):
                    nx = (X - c - sx + 0.5) % 1.0 - 0.5
                    ny = Y - (k + sy) / rows
                    nails = np.maximum(nails, 1 - ss(0.0028, 0.0042, np.hypot(nx, ny)))
    edge = edge + (spec(seed + 8, 40, 60, 1) - 0.5) * 0.004
    g = 1 - ss(gap * 0.25, gap * 0.5, edge)
    worn = ss(gap * 0.5, gap * 1.6, edge)
    col = mix(dark, light, np.clip(tone * 1.15 - 0.05 + val * 0.10, 0, 1))
    col = mix(col, base, 0.45)
    col = col * (1 + val[..., None] * 0.13) * (1 + hue[..., None] * np.array([0.05, 0.0, -0.05]))
    w = ss(0.45, 0.75, fbm(seed + 20, 3, 5)) * weather
    grey = np.array([0.46, 0.43, 0.38]) * (0.62 + 0.75 * tone[..., None])
    col = mix(col, grey, w)
    salt = ss(0.66, 0.85, spec(seed + 30, 10, 2.5, 2)) * weather * 0.35
    col = mix(col, [0.62, 0.6, 0.54], salt)
    col = col * (0.72 + 0.28 * worn[..., None])
    col = mix(col, gap_col, g)
    stain = ss(0.004, 0.02, ndi.gaussian_filter(nails, (3, 22), mode="wrap")) * (1 - g)
    col = mix(col, np.array([0.16, 0.08, 0.04]), stain * 0.45)
    col = mix(col, nail_col, nails)
    h = gh * 0.16 + worn * 0.35 + lift * 0.05 - g * 0.5 + nails * 0.12
    rough = 0.72 + 0.16 * tone + 0.1 * w - 0.12 * nails + 0.1 * g
    return col, h, rough, nails

def make_wood():
    col, h, ro, nails = planks(11, 8, [0.30, 0.185, 0.105], [0.13, 0.07, 0.038], [0.44, 0.285, 0.165], [0.018, 0.014, 0.012], 1, 0.5, [0.10, 0.085, 0.075], 0.010)
    save("hull", col, h, ro, 9.0, nails * 0.7)
    col, h, ro, nails = planks(23, 8, [0.50, 0.37, 0.235], [0.30, 0.20, 0.115], [0.66, 0.51, 0.345], [0.035, 0.027, 0.022], 1, 0.7, [0.16, 0.12, 0.09], 0.008)
    save("deck", col, h, ro, 7.0, nails * 0.6)
    # One continuous timber (posts, crates, barrels, bridge slats, masts).
    tone, gh = grain(41)
    crack = ss(0.80, 0.93, spec(47, 2.0, 46, 1.6)) * ss(0.45, 0.7, fbm(50, 3, 3))
    w = ss(0.42, 0.75, fbm(52, 3, 5))
    col = mix([0.19, 0.115, 0.062], [0.56, 0.385, 0.235], np.clip(tone * 1.2 - 0.08, 0, 1))
    col = mix(col, np.array([0.50, 0.465, 0.41]) * (0.6 + 0.8 * tone[..., None]), w * 0.55)
    col = mix(col, [0.045, 0.03, 0.022], crack * 0.85)
    save("timber", col, gh * 0.2 - crack * 0.5, 0.74 + 0.2 * tone, 8.0)

# ------------------------------------------------------------------ ground

def make_ground():
    # Dry sand: wind ripples, grains, shell flecks.
    wob = spec(61, 2, 2, 3) - 0.5
    rip = np.sin((Y * 14 + X * 3 + wob * 5) * 2 * np.pi)
    rip = (1 - np.abs(rip)) ** 1.5 * ss(0.35, 0.65, spec(62, 2, 2, 3))
    g1 = np.random.default_rng(63).random((N, N)); g2 = ndi.gaussian_filter(np.random.default_rng(64).random((N, N)), 0.9, mode="wrap")
    g2 = (g2 - g2.mean()) / g2.std()
    lump = fbm(65, 5, 5)
    col = mix([0.70, 0.565, 0.385], [0.90, 0.79, 0.60], np.clip(lump * 0.8 + rip * 0.15 + (g1 - 0.5) * 0.35 + 0.05, 0, 1))
    f1, _, idd = worley(66, 60)
    sz = 0.10 + 0.14 * spec(67, 40, 40, 1)
    shell = (1 - ss(sz * 0.6, sz, f1)) * (idd > 0.965)
    peb = (1 - ss(sz * 0.6, sz, f1)) * (idd < 0.03)
    col = mix(col, [0.95, 0.90, 0.82], shell * 0.55); col = mix(col, [0.42, 0.35, 0.28], peb * 0.6)
    save("sand", col, lump * 0.7 + rip * 0.16 + g2 * 0.025 + (shell + peb) * 0.2, 0.93 - shell * 0.3, 9.0)
    # Jungle floor: moss, short turf and leaf litter over soil.
    soil = fbm(71, 6, 6); moss = fbm(75, 4, 6)
    blades = warp(spec(78, 130, 48, 1.1), wob * 0.25, wob * 0.2) * 0.62 + warp(spec(79, 55, 130, 1.1), wob * -0.2, wob * 0.3) * 0.55
    col = mix([0.15, 0.105, 0.065], [0.34, 0.25, 0.15], soil)
    gr = mix([0.075, 0.135, 0.035], [0.33, 0.43, 0.12], np.clip(blades * 1.25 - 0.18 + (moss - 0.5) * 0.35, 0, 1))
    cover = ss(0.30, 0.48, moss + (blades - 0.5) * 0.35)
    col = mix(col, gr, cover)
    h = soil * 0.4 + cover * (0.25 + blades * 0.45)
    r = np.random.default_rng(80)
    for _ in range(420):  # fallen leaves
        cx, cy, a, L = r.random(), r.random(), r.random() * np.pi, r.uniform(0.012, 0.030)
        x0 = int(cx * N) - 40; y0 = int(cy * N) - 40
        ii = np.arange(y0, y0 + 80) % N; jj = np.arange(x0, x0 + 80) % N
        yy, xx = np.mgrid[-40:40, -40:40] / N
        u = (xx * np.cos(a) + yy * np.sin(a)) / L; v = (-xx * np.sin(a) + yy * np.cos(a)) / (L * 0.36)
        m = (np.abs(u) < 1) & (np.abs(v) < 1 - u * u)
        rib = (np.abs(v) < 0.10)
        c = np.array([[0.46, 0.33, 0.13], [0.33, 0.20, 0.09], [0.52, 0.45, 0.16], [0.20, 0.27, 0.08]][r.integers(4)]) * r.uniform(0.7, 1.15)
        sub = np.ix_(ii, jj)
        col[sub] = np.where(m[..., None], np.where(rib[..., None], c * 1.35, c * (0.85 + 0.3 * np.abs(v[..., None]))), col[sub])
        h[sub] = np.where(m, 0.95 - 0.12 * np.abs(v), h[sub])
    save("turf", col, h, 0.92 - 0.1 * cover, 8.0)
    # Tropical volcanic rock: fractured strata, pits, lichen.
    bw = (fbm(81, 3, 5) - 0.5)
    f1, f2, idd = worley(84, 7); f1b, f2b, idb = worley(85, 19)
    dx = bw * 0.10; dy = (fbm(86, 3, 5) - 0.5) * 0.10
    ed = warp(f2 - f1, dx, dy); edb = warp(f2b - f1b, dx, dy)
    facet = warp(idd, dx, dy); fb = warp(idb, dx, dy)
    strata = warp(0.5 + 0.5 * np.sin(Y * 2 * np.pi * 9), dx * 0.6, dy * 1.2)
    rg = fbm(88, 8, 6)
    ck = 1 - ss(0.01, 0.07, ed); ckb = (1 - ss(0.01, 0.09, edb)) * ss(0.4, 0.6, fbm(89, 3, 3))
    h = facet * 0.45 + fb * 0.18 + strata * 0.16 + rg * 0.55 - ck * 0.55 - ckb * 0.25
    t = np.clip(0.18 + rg * 0.55 + facet * 0.18 + strata * 0.1 - ck * 0.4 - ckb * 0.2, 0, 1)
    col = mix([0.15, 0.135, 0.125], [0.58, 0.53, 0.47], t)
    col = mix(col, [0.50, 0.38, 0.26], ss(0.55, 0.8, fbm(90, 4, 4)) * 0.4)
    lic = ss(0.62, 0.72, fbm(91, 9, 5))
    col = mix(col, [0.60, 0.61, 0.46], lic * 0.45)
    save("rock", col, h, 0.80 + 0.14 * rg, 9.0)
    # Cut ruin stone: pale limestone, tool marks, stains.
    rg = fbm(101, 6, 6); pit = ss(0.70, 0.80, fbm(102, 26, 3))
    tool = spec(103, 60, 9, 1.2)
    damp = ss(0.5, 0.8, spec(104, 4, 1.6, 2.5))
    col = mix([0.40, 0.365, 0.30], [0.75, 0.69, 0.575], np.clip(rg * 0.9 + tool * 0.25 - pit * 0.5, 0, 1))
    col = mix(col, [0.20, 0.22, 0.15], damp * 0.5)
    col = mix(col, [0.28, 0.34, 0.14], ss(0.64, 0.78, fbm(105, 5, 5)) * 0.65)
    save("stone", col, rg * 0.6 + tool * 0.16 - pit * 0.4, 0.86 + 0.1 * rg, 8.0)

# ------------------------------------------------------------------ fibre, metal, canvas

def make_misc():
    # Laid rope, U along the rope: 3 strands twisted, fibres.
    ph = (X * 6 + Y * 3) % 1.0
    st = np.sqrt(np.clip(1 - (ph * 2 - 1) ** 2, 0, 1))
    fib = warp(spec(111, 120, 10, 0.9), Y * 0.35, X * 0.0)
    col = mix([0.24, 0.17, 0.09], [0.70, 0.56, 0.36], np.clip(st * 0.75 + fib * 0.45 - 0.2, 0, 1))
    save("rope", col, st * 1.5 + fib * 0.25, np.full((N, N), 0.92), 7.0)
    # Palm bark, U around / V up: overlapping leaf-scar rings with fibres.
    wob = spec(121, 3, 2, 2.5) - 0.5
    v = (Y * 12 + wob * 1.1); s = v - np.floor(v)
    ring = ss(0, 0.10, s) * (1 - 0.55 * s)
    fib = spec(122, 130, 12, 1.0)
    col = mix([0.17, 0.125, 0.085], [0.56, 0.47, 0.36], np.clip(ring * 0.7 + fib * 0.5 - 0.22, 0, 1))
    col = mix(col, [0.60, 0.58, 0.50], ss(0.6, 0.8, fbm(123, 5, 4)) * 0.4)
    save("bark", col, ring * 1.1 + fib * 0.4, 0.9 + 0.05 * fib, 8.0)
    # Sail canvas: sewn cloths (vertical panels), weave, stains (sail.gdshader sews on the odd patch, so they do not repeat).
    weave = 0.5 + 0.25 * np.sin(X * N * np.pi / 2.0) + 0.25 * np.sin(Y * N * np.pi / 2.0)
    panels = 6; fx = X * panels - np.floor(X * panels); sd = np.minimum(fx, 1 - fx) / panels
    seam = 1 - ss(0.002, 0.004, np.abs(sd - 0.010)); lap = 1 - ss(0.008, 0.011, sd)
    stitch = (1 - ss(0.0012, 0.0024, np.abs(sd - 0.0065))) * ((Y * 90) % 1.0 < 0.55)
    fold = fbm(131, 2, 4); stain = ss(0.55, 0.85, spec(132, 5, 1.5, 2.2)); mild = ss(0.6, 0.8, fbm(133, 7, 5))
    col = mix([0.60, 0.53, 0.415], [0.88, 0.825, 0.70], np.clip(fold * 0.9 + 0.05 + (weave - 0.5) * 0.2, 0, 1))
    col = mix(col, [0.46, 0.34, 0.21], stain * 0.45); col = mix(col, [0.33, 0.32, 0.25], mild * 0.3)
    col = mix(col, col * 0.80, lap * 0.6); col = mix(col, [0.33, 0.25, 0.16], stitch * 0.7)
    h = fold * 0.8 + weave * 0.03 + lap * 0.06 + seam * 0.05
    save("canvas", col, h, np.full((N, N), 0.93), 6.0)
    # Wrought iron with sea rust (metal mask in B) and worn brass.
    rg = fbm(141, 7, 6); ham = fbm(142, 22, 3)
    ru = ss(0.50, 0.80, fbm(143, 9, 6) + (rg - 0.5) * 0.5) * 0.8
    col = mix(mix([0.115, 0.12, 0.13], [0.30, 0.31, 0.325], ham), mix([0.17, 0.085, 0.045], [0.40, 0.22, 0.11], rg), ru)
    save("iron", col, ham * 0.35 + ru * rg * 0.5, 0.42 + 0.48 * ru + 0.1 * ham, 6.0, 0.85 * (1 - ru) + 0.1)
    ta = ss(0.45, 0.90, fbm(151, 10, 6)); sc = ss(0.80, 0.92, spec(152, 4, 180, 0.9)); hm = fbm(153, 16, 3)
    col = mix(mix([0.62, 0.40, 0.145], [0.90, 0.665, 0.30], hm), [0.185, 0.145, 0.075], ta * 0.6)
    col = mix(col, [0.235, 0.42, 0.335], ss(0.72, 0.84, fbm(154, 12, 5)) * 0.45); col = mix(col, [1.0, 0.82, 0.48], sc * 0.35)
    save("brass", col, hm * 0.4 - ta * 0.1 - sc * 0.1, 0.24 + 0.45 * ta, 4.0, 0.95 - 0.4 * ta)

# ------------------------------------------------------------------ water

def make_water():
    """water_n = two wave bands packed as normals; foam.png R = lace foam, G = caustics, B = soft noise."""
    ky = np.fft.fftfreq(N, 1 / N)[:, None]; kx = np.fft.fftfreq(N, 1 / N)[None, :]; k = np.hypot(kx, ky) + 1e-6
    def waves(seed, lo, hi, ang, spread):
        f = np.fft.fft2(np.random.default_rng(seed).standard_normal((N, N)))
        d = np.abs((kx * np.cos(ang) + ky * np.sin(ang)) / k) ** spread
        g = k ** -1.9 * np.exp(-(lo / k) ** 4) * np.exp(-(k / hi) ** 2) * (0.15 + d)
        o = np.real(np.fft.ifft2(f * g)); return o / o.std()
    a = waves(161, 3, 60, 0.5, 3)
    # Pinch the crests so the surface reads as water, not cloud.
    a = a - 0.25 * np.abs(a); a = a / a.std()
    png("water_n", normal(a, 9.0))
    b = waves(162, 6, 130, 1.9, 1); png("water_d_n", normal(b, 9.0))
    def lace(seed, cells, amt):
        f1, f2, _ = worley(seed, cells)
        w1 = (spec(seed + 5, 4, 4, 2.5) - 0.5) * amt; w2 = (spec(seed + 6, 4, 4, 2.5) - 0.5) * amt
        return warp(f2 - f1, w1, w2)
    e1 = lace(171, 9, 0.16); e2 = lace(172, 23, 0.10)
    foam = (1 - ss(0.0, 0.30, e1)) * 0.75 + (1 - ss(0.0, 0.34, e2)) * 0.45
    foam = np.clip(foam * (0.5 + fbm(173, 7, 5)), 0, 1)
    cau = np.exp(-lace(174, 8, 0.26) * 9.0); cau = cau / cau.max()
    png("foam", np.dstack([foam, cau, fbm(175, 4, 6)]))

# ------------------------------------------------------------------ jolly roger

def make_emblem():
    """Skull with a cyber eye over crossed cutlasses: a painted stencil (white, shape in alpha) for sails, flags and banners."""
    n = 1024
    y, x = np.mgrid[0:n, 0:n].astype(float)
    x = (x + 0.5) / n * 2 - 1
    y = 1 - (y + 0.5) / n * 2
    ell = lambda cx, cy, rx, ry: (np.hypot((x - cx) / rx, (y - cy) / ry) - 1) * min(rx, ry)
    def seg(ax, ay, bx, by, r0, r1=None):
        r1 = r0 if r1 is None else r1
        dx, dy = bx - ax, by - ay
        t = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
        return np.hypot(x - ax - t * dx, y - ay - t * dy) - (r0 + (r1 - r0) * t)
    def smin(a, b, k):
        h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
        return b * (1 - h) + a * h - k * h * (1 - h)
    skull = smin(ell(0, 0.28, 0.40, 0.36), ell(0, 0.0, 0.27, 0.22), 0.12)
    for sg in (-1, 1):
        skull = smin(skull, ell(sg * 0.27, 0.03, 0.11, 0.09), 0.06)
    nose = np.maximum(np.abs(x) * 1.9 + (y + 0.04) - 0.085, -(y + 0.09))
    holes = np.minimum(np.minimum(ell(-0.155, 0.15, 0.115, 0.105), ell(0.155, 0.15, 0.115, 0.105)), nose)
    crack = np.minimum(seg(-0.13, 0.66, -0.07, 0.52, 0.010, 0.007), np.minimum(seg(-0.07, 0.52, -0.15, 0.43, 0.007, 0.003), seg(-0.07, 0.52, 0.0, 0.42, 0.006, 0.003)))
    iris = np.abs(ell(0.155, 0.15, 0.055, 0.055)) - 0.016
    teeth = np.full_like(x, 1.0)
    for i in range(6):
        cx = -0.175 + i * 0.07
        teeth = np.minimum(teeth, np.maximum(np.abs(x - cx) - 0.027, np.abs(y + 0.215 - 0.6 * cx * cx) - 0.045))
    jaw = np.maximum(ell(0, -0.27, 0.25, 0.20), y + 0.285 - 0.6 * x * x)
    head = np.minimum(np.minimum(np.maximum(skull, -np.minimum(holes, crack)), np.minimum(iris, teeth)), jaw)
    outline = np.minimum(np.minimum(skull, jaw), np.maximum(np.abs(x) - 0.22, np.abs(y + 0.22) - 0.10)) - 0.035
    swords = np.full_like(x, 1.0)
    for sg in (-1, 1):
        pts = [(-0.58 + 1.42 * t, -0.74 + 1.02 * t + 0.20 * np.sin(np.pi * t) * -1) for t in np.linspace(0, 1, 13)]
        for i in range(12):
            w0, w1 = [0.052 * (1 - (k / 12) ** 5) + 0.003 for k in (i, i + 1)]
            swords = np.minimum(swords, seg(sg * pts[i][0], pts[i][1], sg * pts[i + 1][0], pts[i + 1][1], w0, w1))
        swords = np.minimum(swords, seg(sg * -0.69, -0.65, sg * -0.50, -0.86, 0.026))             # guard
        swords = np.minimum(swords, seg(sg * -0.62, -0.77, sg * -0.80, -0.86, 0.030))             # grip
        swords = np.minimum(swords, ell(sg * -0.83, -0.875, 0.047, 0.047))                        # pommel
        bow = np.abs(np.hypot(x - sg * -0.70, y + 0.86) - 0.13) - 0.013                           # knuckle bow
        swords = np.minimum(swords, np.maximum(bow, y + 0.86))
    d = np.minimum(head, np.maximum(swords, -outline))
    a = np.clip(0.5 - d * n / 3.0, 0, 1)
    a = a.reshape(n // 2, 2, n // 2, 2).mean((1, 3))
    png("emblem", np.dstack([np.ones_like(a)] * 3 + [a]))

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    which = sys.argv[1:] or ["wood", "ground", "misc", "water", "emblem"]
    for w in which: globals()["make_" + w]()
