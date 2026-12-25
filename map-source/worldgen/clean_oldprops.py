"""舊手繪地標去背殘留的清理（可重跑）：把夾在素材裡的背景草地、圍牆碎片遮掉，切齊的樹叢修圓。
用法：python3 clean_oldprops.py <oldprops 資料夾>
"""
import sys, os
import numpy as np
from PIL import Image, ImageDraw


def poly(size, pts):
    m = Image.new('L', size, 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    return np.asarray(m) > 0


def edge_darken(a, before):
    """遮掉之後新露出的邊補一圈暗色，和原本的描邊接起來"""
    op = a[..., 3] > 120
    out = ~op
    nb = np.zeros_like(op)
    nb[1:] |= out[:-1]; nb[:-1] |= out[1:]; nb[:, 1:] |= out[:, :-1]; nb[:, :-1] |= out[:, 1:]
    lost = before & ~op
    near = np.zeros_like(op)
    near[1:] |= lost[:-1]; near[:-1] |= lost[1:]; near[:, 1:] |= lost[:, :-1]; near[:, :-1] |= lost[:, 1:]
    e = op & nb & near
    a[e, :3] = (a[e, :3] * 0.42).astype(np.uint8)


def house_d(a):
    s = (a.shape[1], a.shape[0])
    kill = poly(s, [(0, 0), (124, 0), (124, 2), (60, 2), (36, 27), (0, 60)])
    kill |= poly(s, [(114, 0), (160, 0), (160, 46), (139, 41), (138, 28), (115, 5)])
    a[kill, 3] = 0


def signpost(a):
    r, g, b = [a[..., i].astype(int) for i in range(3)]
    a[(g > r + 4), 3] = 0


def farmstead(a):
    h, w = a.shape[:2]
    s = (w, h)
    r, g, b = [a[..., i].astype(int) for i in range(3)]
    kill = poly(s, [(280, h), (290, 396), (330, 362), (w, 290), (w, h)])
    kill |= poly(s, [(20, h), (20, 398), (55, 398), (55, h)])
    kill |= poly(s, [(0, 222), (16, 222), (16, 300), (0, 300)]) & ~((g > r))
    kill |= poly(s, [(50, 0), (100, 0), (100, 12), (92, 24), (50, 24)])
    kill |= poly(s, [(20, 74), (45, 22), (90, 22), (88, 50), (60, 74)]) & (r > g - 2)
    yy, xx = np.mgrid[0:h, 0:w]
    bush = (xx > 349) & (yy < 246)
    kill |= bush & (((xx - 371) / 32.0) ** 2 + ((yy - 194) / 50.0) ** 2 > 1.0)
    kill |= (xx < 5 + 4 * np.sin(yy / 7.0)) & (yy > 100)
    a[kill, 3] = 0


JOBS = {'town_house_d.png': house_d, 'town_signpost.png': signpost, 'tea_farmstead.png': farmstead}
if __name__ == '__main__':
    d = sys.argv[1]
    for name, fn in JOBS.items():
        p = os.path.join(d, name)
        a = np.asarray(Image.open(p).convert('RGBA')).copy()
        before = a[..., 3] > 120
        fn(a)
        edge_darken(a, before)
        a[a[..., 3] == 0] = 0
        Image.fromarray(a, 'RGBA').save(p)
        print(name, int(before.sum() - (a[..., 3] > 120).sum()), 'px removed')
