"""山路、駁坎、護欄、茶園、山的光影：照真實高度畫上去的那些東西（美術像素座標）。"""
import math
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import binary_dilation, binary_erosion, gaussian_filter, zoom, distance_transform_edt as edt
import layout as L
import paint as P

T = 16
PH, PW = L.H * T, L.W * T


def px(points):
    return [((x + 0.5) * T, (y + 0.5) * T) for x, y in points]


def resample(points, step=1.0):
    """沿著折線每 step 像素取一點，回傳 (x, y, 法線 nx, ny, 走了多遠)"""
    p = np.asarray(points, float)
    seg = np.hypot(*(p[1:] - p[:-1]).T)
    s = np.concatenate([[0], np.cumsum(seg)])
    n = int(s[-1] / step) + 1
    t = np.linspace(0, s[-1], n)
    x, y = np.interp(t, s, p[:, 0]), np.interp(t, s, p[:, 1])
    k = 9
    dx, dy = np.gradient(gaussian_filter(x, k, mode='nearest')), np.gradient(gaussian_filter(y, k, mode='nearest'))
    m = np.maximum(np.hypot(dx, dy), 1e-6)
    return x, y, -dy / m, dx / m, t


def center_distance(lines):
    im = Image.new('L', (PW, PH), 0)
    d = ImageDraw.Draw(im)
    for pts in lines:
        d.line([(round(x), round(y)) for x, y in px(pts)], fill=255, width=1)
    return edt(np.asarray(im) == 0).astype(np.float32)


# ---------------------------------------------------------------- 路面
ASPH = np.asarray((84, 82, 88), np.float32)          # 北宜公路
LANE = np.asarray((139, 137, 139), np.float32)       # 產業道路
PAVE = np.asarray((176, 168, 152), np.float32)       # 停車彎、觀景臺


def road_masks():
    lanes = P.lines_mask(PH, PW, [(px(pts), wd * T) for pts, wd in L.LANES], soft=1.6, wobble=0.05, seed=152)
    hw = P.lines_mask(PH, PW, [(px(L.HIGHWAY), 3.3 * T)], soft=1.4, wobble=0.0, seed=154)
    import ground as G
    pave = G.ellipses(L.PULLOFFS, 155)
    return hw, lanes & ~hw, pave & ~hw & ~lanes


def _surface(rgb, mask, base, seed, light=1.12, dark=0.90):
    n = P.hash2(PH, PW, seed)
    tone = P.noise(PH, PW, 26, seed + 1, 2)
    tex = np.empty((PH, PW, 3), np.float32)
    tex[:] = base
    tex[n < 0.08] = base * dark
    tex[n > 0.945] = base * light
    tex[(tone > 0.66) & (n < 0.5)] = base * 1.05
    tex[(tone < 0.32) & (n > 0.5)] = base * 0.95
    rgb[mask] = tex[mask]


def paint_roads(rgb):
    hw, lanes, pave = road_masks()
    allr = hw | lanes | pave
    _surface(rgb, pave, PAVE, 310)
    _surface(rgb, lanes, LANE, 320)
    _surface(rgb, hw, ASPH, 330)
    # 路肩：外面一圈深色，像水溝
    rim = binary_dilation(allr, iterations=1) & ~allr
    rgb[rim] = (62, 66, 64)
    rim2 = binary_dilation(allr, iterations=2) & ~allr & ~rim & (P.hash2(PH, PW, 331) < 0.55)
    rgb[rim2] = rgb[rim2] * 0.72
    # 產業道路：斷斷續續的白邊線、中間兩道輪胎走過的痕跡
    dl = center_distance([p for p, _ in L.LANES])
    din = edt(lanes | hw | pave)
    h = P.noise(PH, PW, 14, 332, 2)
    edge = lanes & (din > 2.2) & (din <= 3.4) & (h > 0.34)
    rgb[edge] = (206, 206, 200)
    track = lanes & (np.abs(dl - 7.5) < 2.0) & (P.bayer(PH, PW) < 0.42)
    rgb[track] = rgb[track] * 0.94
    # 北宜公路：白邊線＋雙黃線
    dh = center_distance([L.HIGHWAY])
    e = hw & (np.abs(dh - (3.3 * T / 2 - 4.5)) < 0.75)
    rgb[e] = (206, 206, 200)
    y = hw & (dh >= 1.0) & (dh < 2.4)
    rgb[y] = (222, 178, 62)
    return hw, lanes, pave


# ---------------------------------------------------------------- 駁坎與護欄
STONES = np.asarray([(86, 84, 84), (118, 115, 110), (146, 142, 134), (170, 166, 156)], np.float32)


def _z_at(x, y):
    gx = np.clip(np.asarray(x) / T - 0.5, 0, L.W - 1.001)
    gy = np.clip(np.asarray(y) / T - 0.5, 0, L.H - 1.001)
    x0, y0 = gx.astype(int), gy.astype(int)
    fx, fy = gx - x0, gy - y0
    z = L.Z
    return (z[y0, x0] * (1 - fx) + z[y0, x0 + 1] * fx) * (1 - fy) + (z[y0 + 1, x0] * (1 - fx) + z[y0 + 1, x0 + 1] * fx) * fy


def walls_and_rails(rgb, busy_px):
    """上坡那一側砌石頭駁坎，下坡那一側裝護欄。busy_px：岔路、空地這些不能擋住的地方。
    回傳 (駁坎佔的像素, 護欄佔的像素)"""
    wall = np.zeros((PH, PW), bool)
    rail = np.zeros((PH, PW), bool)
    r = np.random.default_rng(61)
    strips, rails = [], []
    for pts, wd in L.LANES + [(L.HIGHWAY, 3.3)]:
        x, y, nx, ny, s = resample(px(pts), 1.0)
        half = wd * T / 2
        for side in (1, -1):
            ex, ey = x + nx * side * (half + 1.5), y + ny * side * (half + 1.5)
            ox, oy = x + nx * side * (half + 46), y + ny * side * (half + 46)
            rise = gaussian_filter(_z_at(ox, oy) - _z_at(x, y), 18, mode='nearest')
            up = gaussian_filter(ny * side, 6, mode='nearest')                 # 負的＝這一側在路的北邊
            cx = np.clip(x + nx * side * (half + 9), 0, PW - 1).astype(int)
            cy = np.clip(y + ny * side * (half + 9), 0, PH - 1).astype(int)
            free = ~busy_px[cy, cx]
            free = gaussian_filter(free.astype(float), 5, mode='nearest') > 0.93
            free &= (ex > 4) & (ex < PW - 4) & (ey > 26) & (ey < PH - 4)
            hgt = np.clip(5 + rise * 1.0, 0, 21) * np.clip((-up - 0.12) / 0.35, 0, 1)
            hgt = gaussian_filter(np.where(free, hgt, 0), 5, mode='nearest')
            for i in np.nonzero(free & (hgt >= 7) & (up < -0.12))[0]:
                strips.append((ey[i], ex[i], int(round(hgt[i])), s[i]))
            ok = free & (rise < -3.0)
            for i in np.nonzero(ok)[0]:
                rails.append((ey[i] + ny[i] * side * 2.5, ex[i] + nx[i] * side * 2.5, s[i]))
    # 石頭：一排 5 px 高、每塊 8–10 px 寬，上下錯開
    seen = {}
    for (yy, xx, h, s) in sorted(strips):
        X, Y = int(xx), int(yy)
        for k in range(h):
            row = Y - k
            if row < 0:
                break
            course = k // 5
            off = (s + course * 4.5) % 9.0
            v = 2
            if k % 5 == 0 or off < 1.0:
                v = 0                                              # 縫
            elif k % 5 == 4 and off < 7.5:
                v = 3                                              # 每塊的上緣亮一點
            elif off > 7.6:
                v = 1
            c = STONES[v] * (0.92 + 0.13 * (((int((s + course * 4.5) // 9) * 7 + course * 5) % 5) / 4.0))
            if v == 2 and r.random() < 0.05:
                c = np.asarray((92, 122, 88), np.float32)          # 青苔
            for xo in (0, 1):
                if X + xo < PW:
                    rgb[row, X + xo] = c
                    wall[row, X + xo] = True
        for xo in (0, 1):
            if X + xo < PW and Y - h >= 1:
                rgb[Y - h, X + xo] = (196, 192, 180)
                rgb[Y - h - 1, X + xo] = (58, 116, 74)
                wall[Y - h - 1:Y - h + 1, X + xo] = True
            if Y + 1 < PH and X + xo < PW:
                rgb[Y + 1, X + xo] = rgb[Y + 1, X + xo] * 0.7
    for (yy, xx, s) in sorted(rails):
        X, Y = int(xx), int(yy)
        if not (2 <= X < PW - 2 and 8 <= Y < PH - 2):
            continue
        if s % 15.0 < 2.0:
            rgb[Y - 6:Y + 1, X] = (112, 116, 122)
            rail[Y - 6:Y + 1, X] = True
        rgb[Y - 6, X] = (232, 236, 236)
        rgb[Y - 5, X] = (198, 204, 206)
        rgb[Y - 4, X] = (134, 140, 148)
        rail[Y - 6:Y - 3, X] = True
        rgb[Y + 1, X] = rgb[Y + 1, X] * 0.75
    return wall, rail


# ---------------------------------------------------------------- 八卦茶園：一圈一圈順著山形繞的茶樹
TEAC = dict(line=(22, 66, 54), dark=(32, 94, 58), mid=(48, 124, 64), light=(84, 158, 70), tip=(146, 200, 88))


def _puffs(n=10, seed=3):
    out = []
    r = np.random.default_rng(seed)
    for _ in range(n):
        rx, ry = r.uniform(6.2, 7.8), r.uniform(6.4, 7.8)
        w, h = 18, 18
        yy, xx = np.mgrid[0:h, 0:w]
        cx, cy = 8.5, 9.0
        e = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2
        body = e <= 1
        hi = ((xx - (cx - rx * .28)) / (rx * .62)) ** 2 + ((yy - (cy - ry * .40)) / (ry * .44)) ** 2 <= 1
        lo = body & ((((xx - (cx - 1.5)) / rx) ** 2 + ((yy - (cy - 2.4)) / ry) ** 2) > 1)
        nz = r.random((h, w))
        col = np.zeros((h, w, 3), np.float32)
        col[body] = TEAC['mid']
        col[body & (nz < .10)] = TEAC['dark']
        col[body & (nz > .90)] = TEAC['light']
        col[lo] = TEAC['dark']
        col[hi & body] = TEAC['light']
        col[hi & body & (nz > .84)] = TEAC['tip']
        ed = body & ~binary_erosion(body)
        col[ed & (yy > cy + 2)] = TEAC['line']
        col[ed & (yy <= cy + 2) & (nz < .5)] = TEAC['dark']
        out.append((body, col))
    return out


TEA_SOIL = [(112, 88, 64), (134, 104, 74), (152, 120, 84), (168, 138, 98)]


def paint_tea(rgb, tea_tiles, pitch=17.0):
    """tea_tiles：茶園的格子。回傳茶樹佔的像素。"""
    import contourpy
    import ground as G
    m = P.smooth_mask(tea_tiles, sigma=5.0, wobble=0.10, seed=90)
    soil = P.ragged(m, 91, 0.5)
    G.paint_region(rgb, soil, TEA_SOIL, 92, speck=0.07, tone_scale=30)
    d = gaussian_filter(edt(m).astype(np.float32), 6.0)
    d = d + (P.noise(PH, PW, 70, 93, 1) - 0.5) * 8.0
    d[~m] = 0
    ys, xs = np.nonzero(m)
    if len(ys) == 0:
        return np.zeros((PH, PW), bool)
    x0, x1, y0, y1 = xs.min() - 2, xs.max() + 3, ys.min() - 2, ys.max() + 3
    sub = d[y0:y1, x0:x1]
    cg = contourpy.contour_generator(z=sub)
    r = np.random.default_rng(94)
    puffs = _puffs()
    pts = []
    lv = 8.0
    while lv < sub.max() + 1:
        for line in cg.lines(lv):
            if len(line) < 14:
                continue
            seg = np.hypot(*(line[1:] - line[:-1]).T)
            s = np.concatenate([[0], np.cumsum(seg)])
            if s[-1] < 22:
                continue
            gap = r.uniform(110, 170)                         # 每一段留個缺口，人才走得進去採
            t, nextgap = 0.0, r.uniform(40, 150)
            while t < s[-1]:
                if t > nextgap:
                    t += 12
                    nextgap = t + gap
                    continue
                pts.append((np.interp(t, s, line[:, 1]) + y0 + r.uniform(-.8, .8), np.interp(t, s, line[:, 0]) + x0))
                t += r.uniform(6.2, 8.4)
        lv += pitch
    out = np.zeros((PH, PW), bool)
    pts.sort()
    for (cy, cx) in pts:                                      # 先畫影子
        X, Y = int(cx), int(cy)
        ya, yb, xa, xb = max(0, Y + 3), min(PH, Y + 10), max(0, X - 6), min(PW, X + 9)
        rgb[ya:yb, xa:xb] = rgb[ya:yb, xa:xb] * 0.93
    for (cy, cx) in pts:
        body, col = puffs[int(r.integers(0, len(puffs)))]
        X, Y = int(cx) - 9, int(cy) - 11
        if X < 0 or Y < 0 or X + 18 > PW or Y + 18 > PH:
            continue
        rgb[Y:Y + 18, X:X + 18][body] = col[body]
        out[Y:Y + 18, X:X + 18] |= body
    return out


def paint_terraces(rgb, tiles, center, pitch=30.0):
    """茶梯田：一層一層沿著山腰彎的石頭駁坎，每一層上面一排茶樹。center＝山頂（格）。"""
    import contourpy
    import ground as G
    m = P.smooth_mask(tiles, sigma=4.0, wobble=0.08, seed=190)
    G.paint_region(rgb, P.ragged(m, 191, 0.5), TEA_SOIL, 192, speck=0.07, tone_scale=30)
    yy, xx = np.mgrid[0:PH, 0:PW].astype(np.float32)
    cx, cy = (center[0] + .5) * T, (center[1] + .5) * T
    f = np.hypot((xx - cx) * 0.62, yy - cy) + (P.noise(PH, PW, 80, 193, 1) - 0.5) * 14.0
    ys, xs = np.nonzero(m)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    cg = contourpy.contour_generator(z=f[y0:y1, x0:x1])
    r = np.random.default_rng(195)
    puffs = _puffs(seed=13)
    items = []
    hi = float(f[m].max())
    lv = float(f[m].min()) + 9.0
    while lv < hi:
        for kind, off in (('tea', 0.0), ('wall', pitch * 0.62)):
            for line in cg.lines(lv + off):
                seg = np.hypot(*(line[1:] - line[:-1]).T)
                s = np.concatenate([[0], np.cumsum(seg)])
                step = 7.4 if kind == 'tea' else 1.0
                for q in np.arange(0, s[-1], step):
                    px_, py_ = np.interp(q, s, line[:, 0]) + x0, np.interp(q, s, line[:, 1]) + y0
                    X, Y = int(px_), int(py_)
                    if 10 <= X < PW - 10 and 12 <= Y < PH - 10 and m[Y, X] and (kind == 'wall' or (m[Y, max(0, X - 7)] and m[Y, min(PW - 1, X + 7)])):
                        items.append((Y, X, kind, q))
        lv += pitch
    out = np.zeros((PH, PW), bool)
    items.sort(key=lambda a: (a[0] + (0 if a[2] == 'wall' else 4), a[1]))
    for (Y, X, kind, q) in items:
        if kind == 'wall':
            for k in range(8):
                course = k // 4
                e = (q + course * 4) % 8.0
                v = 0 if (k % 4 == 0 or e < 1.0) else (3 if k % 4 == 3 else 2)
                c = STONES[v] * (0.92 + 0.12 * ((int((q + course * 4) // 8) * 5 + course * 3) % 4) / 3.0) * np.asarray((1.04, 1.0, 0.92), np.float32)
                rgb[Y - k, X:X + 2] = c
            rgb[Y - 8, X:X + 2] = (96, 152, 80)
            rgb[Y + 1, X:X + 2] = rgb[Y + 1, X:X + 2] * 0.72
        else:
            body, col = puffs[int(r.integers(0, len(puffs)))]
            a, b = X - 9, Y - 11 + int(r.integers(-1, 2))
            rgb[b + 14:b + 20, a + 4:a + 17] *= 0.93
            rgb[b:b + 18, a:a + 18][body] = col[body]
            out[b:b + 18, a:a + 18] |= body
    return out


def stone_steps(rgb, tx, ty0, ty1, width=2.2):
    """直的石階（tx 中心，ty0–ty1 格）"""
    a, b = int((tx + .5 - width / 2) * T), int((tx + .5 + width / 2) * T)
    y0, y1 = int(ty0 * T), int(ty1 * T)
    rgb[y0 - 2:y1 + 2, a - 3:b + 3] = (96, 86, 78)
    for y in range(y0, y1, 6):
        rgb[y:y + 6, a:b] = (176, 168, 152)
        rgb[y, a:b] = (214, 206, 190)
        rgb[min(y1, y + 5), a:b] = (122, 112, 102)


# ---------------------------------------------------------------- 山的光影
def shade_field():
    s = zoom(L.SHADE.astype(np.float32), T, order=1, mode='nearest', grid_mode=True)[:PH, :PW]
    return s


def shade_rgb(s):
    """亮度係數 → 三個色頻：暗面偏藍綠，亮面偏暖"""
    s = np.asarray(s, np.float32)
    d = np.clip(1 - s, 0, 1)[..., None]
    b = np.clip(s - 1, 0, 1)[..., None]
    return 1 - d * np.asarray((1.08, 0.94, 0.74), np.float32) + b * np.asarray((1.10, 1.0, 0.35), np.float32)


def apply_shade(rgb, keep):
    s = shade_field()
    lv = 30.0
    q = (np.floor(s * lv + P.bayer(PH, PW)) / lv).astype(np.float32)          # 分階＋網點，保持像素畫的感覺
    f = shade_rgb(q)
    m = ~keep
    rgb[m] = np.clip(rgb[m] * f[m], 0, 255)
