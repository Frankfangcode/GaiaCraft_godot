"""Scale generated base + props to world resolution and emit Godot layered map scenes."""
import json, shutil
from pathlib import Path
from PIL import Image

S = Path(__file__).resolve().parents[3] / 'map-source'
P = Path(__file__).resolve().parents[3]
WORLD_W = 1652  # keeps the existing 104x58 16px collision grids, NPC positions and camera limits valid

MAPS = {
    'TownMapScene': {'base': 'town-base-v2.png', 'props': 'props_town', 'dir': 'town', 'scene': 'TownMapLayered'},
    'WatermapScene': {'base': 'water-base-v1.jpeg', 'props': 'props_water', 'dir': 'water', 'scene': 'WatermapLayered'},
    'TeaHillScene': {'base': 'tea-base-v1.jpeg', 'props': 'props_tea', 'dir': 'tea', 'scene': 'TeaHillLayered'},
    'LakeshoreScene': {'base': 'lake-base-v1.jpeg', 'props': 'props_lake', 'dir': 'lake', 'scene': 'LakeshoreLayered'},
    'SouthShoreScene': {'base': 'south2-base-v1.jpeg', 'props': 'props_south', 'dir': 'south', 'scene': 'SouthShoreLayered'},
}

def fmt(v):
    return ('%.3f' % v).rstrip('0').rstrip('.')

import sys
only = sys.argv[1:]
for scene_name, cfg in MAPS.items():
    if only and scene_name not in only:
        continue
    if not (S / 'gen' / cfg['base']).exists() or not (S / cfg['props'] / 'manifest.json').exists():
        print('skip', scene_name, '(missing base or props)'); continue
    base = Image.open(S / 'gen' / cfg['base']).convert('RGB')
    s = WORLD_W / base.width
    out_dir = P / 'assets/maps/layered-v2' / cfg['dir']
    props_dir = out_dir / 'props'
    if out_dir.exists():
        shutil.rmtree(out_dir)
    props_dir.mkdir(parents=True)
    base_small = base.resize((WORLD_W, round(base.height * s)), Image.Resampling.LANCZOS)
    base_small.save(out_dir / 'base.png', optimize=True)

    manifest = json.load(open(S / cfg['props'] / 'manifest.json'))
    extra = S / cfg['props'] / 'manifest_extra.json'
    if extra.exists():
        manifest += json.load(open(extra))
    ext, subs, nodes = [], [], []
    ext.append('[ext_resource type="Texture2D" path="res://assets/maps/layered-v2/%s/base.png" id="base"]' % cfg['dir'])
    ext.append('[ext_resource type="Script" path="res://scripts/MapProp.gd" id="prop_script"]')
    placed = []
    for m in manifest:
        im = Image.open(S / cfg['props'] / m['image']).convert('RGBA')
        w, h = max(1, round(im.width * s)), max(1, round(im.height * s))
        im = im.resize((w, h), Image.Resampling.LANCZOS)
        im.save(props_dir / m['image'], optimize=True)
        fx, fy = round(m['x'] * s + w / 2, 1), round(m['y'] * s + h, 1)
        deco = m.get('deco', False); nocollide = m.get('nocollide', False); fw = m.get('fw', 1.0)
        ext.append('[ext_resource type="Texture2D" path="res://assets/maps/layered-v2/%s/props/%s" id="p_%s"]' % (cfg['dir'], m['image'], m['id']))
        placed.append({'id': m['id'], 'image': m['image'], 'x': fx, 'y': fy, 'w': w, 'h': h, 'foot': m['foot'], 'fw': fw, 'deco': deco, 'nocollide': nocollide})
        if deco or nocollide:
            nodes.append('\n'.join([
                '[node name="%s" type="Sprite2D" parent="Props"]' % m['id'],
                'position = Vector2(%s, %s)' % (fmt(fx), fmt(fy)),
                'z_index = 3' if deco else 'z_index = 0',
                'texture_filter = 1',
                'texture = ExtResource("p_%s")' % m['id'],
                'centered = false',
                'offset = Vector2(%s, %s)' % (fmt(-w / 2), fmt(-h)),
            ]))
            continue
        fh = max(8, round(h * m['foot']))
        subs.append('[sub_resource type="RectangleShape2D" id="fp_%s"]\nsize = Vector2(%d, %d)' % (m['id'], round(w * fw), fh))
        nodes.append('\n'.join([
            '[node name="%s" type="StaticBody2D" parent="Props"]' % m['id'],
            'position = Vector2(%s, %s)' % (fmt(fx), fmt(fy)),
            'collision_layer = 1',
            'collision_mask = 0',
            'script = ExtResource("prop_script")',
            '',
            '[node name="Artwork" type="Sprite2D" parent="Props/%s"]' % m['id'],
            'texture_filter = 1',
            'texture = ExtResource("p_%s")' % m['id'],
            'centered = false',
            'offset = Vector2(%s, %s)' % (fmt(-w / 2), fmt(-h)),
            '',
            '[node name="Footprint" type="CollisionShape2D" parent="Props/%s"]' % m['id'],
            'position = Vector2(0, %s)' % fmt(-fh / 2),
            'shape = SubResource("fp_%s")' % m['id'],
        ]))
    tscn = '[gd_scene format=3]\n\n' + '\n'.join(ext) + '\n\n' + '\n\n'.join(subs) + '\n\n'
    tscn += '[node name="%s" type="Node2D"]\ny_sort_enabled = true\n\n' % cfg['scene']
    tscn += '[node name="Base" type="Sprite2D" parent="."]\nz_index = -10\ntexture_filter = 1\ntexture = ExtResource("base")\ncentered = false\n\n'
    tscn += '[node name="Props" type="Node2D" parent="."]\ny_sort_enabled = true\n\n'
    tscn += '\n\n'.join(nodes) + '\n'
    (P / 'scenes/maps' / (cfg['scene'] + '.tscn')).write_text(tscn)
    (P / 'data/maps/layered').mkdir(parents=True, exist_ok=True)
    json.dump({'scene': scene_name, 'base': 'res://assets/maps/layered-v2/%s/base.png' % cfg['dir'],
               'world_size': [WORLD_W, base_small.height], 'source_scale': s, 'props': placed},
              open(P / 'data/maps/layered' / (scene_name + '.json'), 'w'), ensure_ascii=False, indent=1)
    print(scene_name, base_small.size, len(placed), 'props')
if not only or 'WatermapScene' in only:
    import subprocess
    subprocess.run([sys.executable, str(Path(__file__).parent / 'tighten_footprints.py'), 'water'], check=False)
