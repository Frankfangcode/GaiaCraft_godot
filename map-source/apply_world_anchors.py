"""Move the TownMapScene story nodes onto the generated world map anchors (idempotent)."""
import re, json
p = 'scenes/main/TownMapScene.tscn'
s = open(p, encoding='utf-8').read()
A = json.load(open('map-source/world_anchors.json'))


def setpos(node, xy, extra=None):
    global s
    m = re.search(r'\[node name="%s"[^\]]*\]\n' % node, s)
    assert m, node
    i = m.end()
    j = s.find('\n[', i)
    body = s[i:j]
    if 'position = ' in body:
        body = re.sub(r'position = Vector2\([^)]*\)', 'position = Vector2(%d, %d)' % tuple(xy), body, count=1)
    else:
        body = 'position = Vector2(%d, %d)\n' % tuple(xy) + body
    for k, v in (extra or {}).items():
        if k + ' = ' in body:
            body = re.sub(k + r' = [^\n]*', k + ' = ' + v, body, count=1)
        else:
            body = body.rstrip('\n') + '\n' + k + ' = ' + v + '\n'
    s = s[:i] + body + s[j:]


for node, key in [('Player', 'spawn'), ('Grandpa', 'grandpa'), ('Coco', 'coco'), ('StudentID', 'student_id'),
                  ('Info_TeaTerrace', 'tea_info'), ('Info_School', 'school_sign'), ('WaterGauge', 'gauge'),
                  ('FoodCart', 'food_cart'), ('TrapCage_1', 'trap1'), ('TrapCage_2', 'trap2'), ('PatrolMember', 'patrol'),
                  ('TeaGrandma', 'tea_grandma'), ('Captain', 'captain'), ('Chairperson', 'chairperson')]:
    setpos(node, A[key])
for i in range(1, 6):
    setpos('Turtle_%d' % i, A['turtle%d' % i])
for i in range(1, 5):
    setpos('Azalea_%d' % i, A['azalea%d' % i])
setpos('WaterTint', A['sunken_rect'][:2], {'scale': 'Vector2(2, 2)'})
open(p, 'w', encoding='utf-8').write(s)
# 從水底回到岸上：棧橋平台
w = 'scenes/main/WatermapScene.tscn'
t = open(w, encoding='utf-8').read()
t2 = re.sub(r'spawn_location = Vector2\([^)]*\)', 'spawn_location = Vector2(%d, %d)' % tuple(A['surface_return']), t)
if t2 != t:
    open(w, 'w', encoding='utf-8').write(t2)
print('ok')
