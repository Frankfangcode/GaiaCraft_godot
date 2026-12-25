"""湖底的碧山村（失落的村莊）：老街、石階、老屋、石碑、露出水面的電線桿。

Everything below the waterline goes to an underwater layer that is tinted jade, given a slight
refraction wobble and faded with depth, then composited only where there is water.
Parts above the water (pole tops, ripples) are drawn straight onto the ground image.
"""
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import binary_dilation, distance_transform_edt as edt
import tiles as TL
from tiles import img, single, T
import layout as L

OY = L.OY
JADE = np.array([62, 160, 138], float)       # shallow 翡翠 water
JADE_DEEP = np.array([34, 104, 100], float)
ASPH = (83, 79, 82)
STONE = (174, 166, 150)


def _g(tx, ty):
    """design tile -> grid art px (centre x, bottom y)."""
    return int(tx * T + T / 2), int((ty + OY + 1) * T)


def stele_image():
    """失落的村莊 stone marker at world resolution (1:1), engraved vertically."""
    base = img(TL.CUSTOM + 'StoneStele.png').resize((44, 54), Image.NEAREST).resize((88, 108), Image.NEAREST)
    d = ImageDraw.Draw(base)
    font = None
    for path in ['/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc', '/System/Library/Fonts/STHeiti Medium.ttc']:
        try:
            font = ImageFont.truetype(path, 14, index=3 if path.endswith('NotoSerifCJK-Bold.ttc') else 0)
            break
        except Exception:
            continue
    text = '失落的村莊'
    x, y = 44, 11
    for ch in text:
        if font is None:
            break
        w = d.textlength(ch, font=font)
        d.text((x - w / 2 + 1, y + 1), ch, font=font, fill=(232, 226, 212, 255))   # light edge (engraved)
        d.text((x - w / 2, y), ch, font=font, fill=(30, 26, 26, 255))
        y += 15
    return base


def draw(can, water, wpx=None):
    """Draw the sunken village onto the ground canvas. Returns (bbox art px, focus tile, extra blocked tiles)."""
    W, H = can.size
    uw = Image.new('RGBA', (W, H))
    D = ImageDraw.Draw(uw)

    # --- the old street, running from the stone steps on the beach down into the lake
    pts = [(188, 121), (187.6, 126), (184.5, 131.5), (178, 134), (171, 130.5), (168.5, 122), (161, 117.5), (159.5, 112), (161.5, 106)]
    px = [(int(x * T + 8), int((y + OY) * T + 8)) for x, y in pts]
    D.line(px, fill=(70, 66, 68, 255), width=40, joint='curve')     # kerb
    D.line(px, fill=ASPH + (255,), width=34, joint='curve')
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = int(max(abs(x1 - x0), abs(y1 - y0)) * 2.5)
        for i in range(0, n, 2):
            t0, t1 = i / n, min(1, (i + 0.9) / n)
            a_ = (int((x0 + (x1 - x0) * t0) * T + 8), int((y0 + OY + (y1 - y0) * t0) * T + 8))
            b_ = (int((x0 + (x1 - x0) * t1) * T + 8), int((y0 + OY + (y1 - y0) * t1) * T + 8))
            D.line([a_, b_], fill=(206, 170, 70, 255), width=2)

    # --- 石階: stone steps going from the sand into the water
    sx0, sx1 = 187 * T + 2, 190 * T - 2
    sy0, sy1 = (119 + OY) * T, (126 + OY) * T
    steps = Image.new('RGBA', (W, H))
    SD = ImageDraw.Draw(steps)
    SD.rectangle([sx0 - 3, sy0, sx1 + 2, sy1], fill=(96, 84, 76, 255))
    for yy in range(sy0 + 2, sy1, 6):
        SD.rectangle([sx0, yy, sx1 - 1, yy + 5], fill=STONE + (255,))
        SD.line([sx0, yy, sx1 - 1, yy], fill=(216, 208, 192, 255))
        SD.line([sx0, yy + 5, sx1 - 1, yy + 5], fill=(124, 114, 104, 255))
    uw.alpha_composite(steps)

    # --- houses, the old school, the stone marker, dead trees
    def put(name, tx, ty, flip=False, im=None):
        im = im or img(single(name))
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        cx, by = _g(tx, ty)
        uw.alpha_composite(im, (cx - im.size[0] // 2, by - im.size[1]))
        return (cx - im.size[0] // 2, by - im.size[1], cx + im.size[0] // 2, by)

    boxes = [
        put('24_Additional_Houses_Japanese_House', 153, 112),          # 老學校
        put('Farmer_House_1', 166.5, 117),
        put('24_Additional_Houses_Post_Apocalyptic_House_1', 162, 126, flip=True),
        put('Farmer_House_2', 178, 131),
        put(None, 171, 128, im=img(TL.CUSTOM + 'StoneStele.png').resize((44, 54), Image.NEAREST)),
        put('Tree_Trunk_Oak_Big', 152, 117),
        put('Camping_Tree_Dead_2', 169, 133),
        put('Well_Stone', 157.5, 116),
    ]

    # --- electric poles: drawn whole underwater, then the part above the surface on top
    poles = [(185.6, 124), (184.8, 131), (172.4, 129.5), (166.4, 120), (162.6, 110)]
    pole = img(single('City_Props_Electric_Pole_1'))
    tops = []
    for (tx, ty) in poles:
        cx, by = _g(tx, ty)
        uw.alpha_composite(pole, (cx - 8, by - 64))
        tops.append((cx, by - 60))

    # --- post-process the underwater layer: jade tint, depth fade, refraction wobble
    a = np.asarray(uw).astype(float)
    wmask = wpx if wpx is not None else np.kron(water, np.ones((T, T), bool))
    land_d = edt(np.kron(water, np.ones((4, 4), bool)))      # distance from shore, quarter-tile units
    land_d = np.kron(land_d, np.ones((4, 4)))[:H, :W] / 4.0  # -> tiles
    k = np.clip(0.40 + land_d * 0.03, 0.40, 0.70)[..., None]
    deep = np.clip((land_d - 2) / 10.0, 0, 1)[..., None]
    jade = JADE * (1 - deep) + JADE_DEEP * deep
    a[..., :3] = a[..., :3] * (1 - k) + jade * k
    a[..., 3] = a[..., 3] * 0.92 * wmask
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    wob = Image.new('RGBA', (W, H))
    arr = np.asarray(out)
    res = np.zeros_like(arr)
    for y in range(H):
        s = int(round(math.sin(y * 0.33) * 1.0))
        res[y] = np.roll(arr[y], s, axis=0)
    wob = Image.fromarray(res)
    can.alpha_composite(wob)

    # steps above the waterline drawn normally
    st = np.asarray(steps).copy()
    st[..., 3] = st[..., 3] * (~wmask)
    can.alpha_composite(Image.fromarray(st))

    # --- above the surface: pole tops, wires, ripples
    CD = ImageDraw.Draw(can)
    top_part = pole.crop((0, 0, 16, 30))
    for (cx, ty) in tops:
        can.alpha_composite(top_part, (cx - 8, ty - 4))
    for (x0, y0), (x1, y1) in zip(tops, tops[1:]):
        pts = []
        for i in range(21):
            t = i / 20
            x = x0 + (x1 - x0) * t
            y = y0 + (y1 - y0) * t + math.sin(math.pi * t) * 10
            pts.append((x, y + 2))
        CD.line(pts, fill=(52, 54, 58, 255), width=1)
    for (cx, ty) in tops:
        wy = ty + 26
        CD.arc([cx - 9, wy - 2, cx + 9, wy + 3], 0, 360, fill=(196, 236, 220, 200))
        CD.arc([cx - 14, wy - 3, cx + 14, wy + 5], 200, 340, fill=(150, 214, 196, 140))
        CD.line([cx - 5, wy, cx + 5, wy], fill=(222, 246, 236, 220))
    # a few fish shadows
    for (fx, fy) in [(158, 104), (171, 114), (155, 119), (178, 119)]:
        x, y = int(fx * T), int((fy + OY) * T)
        CD.ellipse([x, y, x + 6, y + 2], fill=(28, 84, 80, 150))
        CD.polygon([(x + 6, y + 1), (x + 9, y - 1), (x + 9, y + 3)], fill=(28, 84, 80, 150))

    x0 = min(b[0] for b in boxes) - 24
    y0 = min(b[1] for b in boxes) - 24
    x1 = max(b[2] for b in boxes) + 24
    y1 = max(b[3] for b in boxes) + 24
    return (x0, max(y0, 0), x1, min(y1, H)), (171, 118)


def jade_recolor(can, water):
    """Shift every blue-teal pixel in the water to 翡翠 green (the reservoir's namesake colour)."""
    a = np.asarray(can).astype(float)
    m = np.kron(binary_dilation(water, iterations=1), np.ones((T, T), bool))
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    blue = m & (b > r + 20) & (b > g - 12)
    rgb = a[..., :3][blue] / 255.0
    mx, mn = rgb.max(1), rgb.min(1)
    v = mx
    s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    # hue
    rr, gg, bb = rgb[:, 0], rgb[:, 1], rgb[:, 2]
    d = np.maximum(mx - mn, 1e-6)
    h = np.where(mx == rr, ((gg - bb) / d) % 6, np.where(mx == gg, (bb - rr) / d + 2, (rr - gg) / d + 4)) / 6.0
    h = (h - 30 / 360.0) % 1.0            # rotate towards green
    s = s * 0.9
    v = v * 0.97
    i = np.floor(h * 6).astype(int) % 6
    f = h * 6 - np.floor(h * 6)
    p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    out = np.zeros_like(rgb)
    for k_, (A, B, C) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        sel = i == k_
        out[sel, 0], out[sel, 1], out[sel, 2] = A[sel], B[sel], C[sel]
    a[..., :3][blue] = out * 255.0
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
