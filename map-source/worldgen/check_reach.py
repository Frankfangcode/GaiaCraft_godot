"""Every story anchor and every interactive prop must be reachable on foot from the spawn point."""
import numpy as np, json, sys
from collections import deque
import compose as C
from compose import WD
import layout as L
walk = WD.walk
sx, sy = WD.anchors['spawn']
seen = np.zeros_like(walk); q = deque([(sx, sy)]); seen[sy, sx] = True
while q:
    x, y = q.popleft()
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        nx, ny = x + dx, y + dy
        if 0 <= nx < L.W and 0 <= ny < L.H and walk[ny, nx] and not seen[ny, nx]:
            seen[ny, nx] = True; q.append((nx, ny))
print('walkable', int(walk.sum()), 'reachable', int(seen.sum()))
bad = 0
for k, v in WD.anchors.items():
    if len(v) != 2 or k in ('sunken_focus', 'turtle_focus'):
        continue
    x, y = int(round(v[0])), int(round(v[1]))
    near = [(x + dx, y + dy) for dx in range(-1, 2) for dy in range(-1, 2) if 0 <= y + dy < L.H and 0 <= x + dx < L.W and seen[y + dy, x + dx]]
    ok = bool(near)
    bad += not ok
    if not ok or '-v' in sys.argv:
        print('anchor', k, (x, y - L.OY), 'OK' if ok else 'UNREACHABLE', 'self-walk' if walk[y, x] else 'blocked')
for p in WD.props:
    if not (p.info or p.script):
        continue
    fw, fh = p.foot
    tx0 = int(np.floor((p.ax - 8) / 16 - fw / 2 + 0.5)); ty1 = p.ay // 16 - 1
    cells = [(x, y) for x in range(tx0 - 1, tx0 + fw + 1) for y in range(ty1 - fh, ty1 + 2)]
    ok = any(0 <= y < L.H and 0 <= x < L.W and seen[y, x] for x, y in cells)
    inside = [(x, y) for x in range(tx0, tx0 + fw) for y in range(ty1 - fh + 1, ty1 + 1) if 0 <= y < L.H and 0 <= x < L.W and walk[y, x]]
    bad += not ok
    if not ok or '-v' in sys.argv:
        print('prop', p.tag, (tx0, ty1 - L.OY), 'foot', p.foot, 'OK' if ok else 'UNREACHABLE', 'walkable-inside=%d' % len(inside))
for k, (x, y) in C.PLACE_AT.items():          # 地名要能站上去
    if not seen[y, x]:
        bad += 1
        print('place', k, (x, y), 'NOT WALKABLE')
print('FAIL %d' % bad if bad else 'ALL REACHABLE')
from PIL import Image
c = np.zeros((L.H, L.W, 3), np.uint8); c[walk] = (90, 160, 90); c[seen] = (220, 220, 120); c[~walk] = (40, 40, 40)
for k, v in WD.anchors.items():
    if len(v) == 2: c[int(v[1]), int(round(v[0]))] = (255, 0, 0)
Image.fromarray(c).resize((L.W * 4, L.H * 4), Image.NEAREST).save('reach.png')
