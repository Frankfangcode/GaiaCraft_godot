"""Tea rows painted as bumpy lines of bushes (替代原本像樹籬的方塊)。"""
import numpy as np
import paint as P

T = 16
TEA = dict(
    line=(22, 66, 54), dark=(30, 90, 58), mid=(44, 118, 64), light=(76, 150, 70), tip=(134, 190, 84), soil_shadow=(112, 86, 62))


def paint_rows(rgb, runs, seed=5):
    """runs: [(tx0, tx1, ty)] tile spans (inclusive) of one tea row each. Paints in place.
    Returns a bool mask of painted bush pixels."""
    PH, PW = rgb.shape[:2]
    r = np.random.default_rng(seed)
    out = np.zeros((PH, PW), bool)
    cols = {k: np.asarray(v, np.float32) for k, v in TEA.items()}
    for (tx0, tx1, ty) in runs:
        X0, X1 = tx0 * T + 2, (tx1 + 1) * T - 2
        base = (ty + 1) * T               # bottom of the bushes
        top = ty * T - 6                  # they stand taller than the tile (seen from the south)
        y0, y1 = max(0, top - 2), min(PH, base + 3)
        h, w = y1 - y0, X1 - X0
        if w < 6 or h < 6:
            continue
        yy, xx = np.mgrid[0:h, 0:w]
        body = np.zeros((h, w), bool)
        hi = np.zeros((h, w), bool)
        lo = np.zeros((h, w), bool)
        cx = 5.0
        while cx < w - 3:
            rx = float(r.integers(6, 9))
            ry = float(r.integers(9, 12))
            cy = (base - y0) - ry + float(r.integers(-1, 2))
            e = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2
            puff = e <= 1.0
            body |= puff
            # lit from the upper left; a soft dark belly at the lower right of every puff
            hi |= (((xx - (cx - rx * 0.28)) / (rx * 0.62)) ** 2 + ((yy - (cy - ry * 0.42)) / (ry * 0.42)) ** 2) <= 1.0
            lo |= puff & ((((xx - (cx - 1.5)) / rx) ** 2 + ((yy - (cy - 2.5)) / ry) ** 2) > 1.0)
            cx += float(r.integers(6, 10))
        body &= yy <= (base - y0)
        if not body.any():
            continue
        sub = rgb[y0:y1, X0:X1]
        n = P.hash2(h, w, int(r.integers(0, 1 << 30)))
        shade = np.full((h, w), 1, int)            # 0 dark, 1 mid, 2 light, 3 tip
        shade[lo] = 0
        shade[(yy >= (base - y0) - 4)] = 0
        shade[hi & body] = 2
        shade[(shade == 1) & (n < 0.10)] = 0       # leaf texture
        shade[(shade == 1) & (n > 0.90)] = 2
        shade[(shade == 2) & (n > 0.86)] = 3       # 一心二葉的嫩芽
        shade[(shade == 0) & (n > 0.93)] = 1
        pal = np.stack([cols['dark'], cols['mid'], cols['light'], cols['tip']])
        tex = pal[shade]
        # outline: underside and silhouette edge
        from scipy.ndimage import binary_erosion
        edge = body & ~binary_erosion(body)
        under = edge & (yy >= (base - y0) - 6)
        tex[under] = cols['line']
        tex[edge & ~under & (n < 0.55)] = cols['dark']
        sub[body] = tex[body]
        # contact shadow on the soil just below the row
        sh = np.zeros((h, w), bool)
        sh[1:] = body[:-1]
        sh[2:] |= body[:-2] & (P.bayer(h, w)[2:] < 0.5)
        sh &= ~body
        sub[sh] = sub[sh] * 0.45 + cols['soil_shadow'] * 0.55
        out[y0:y1, X0:X1] |= body
    return out
