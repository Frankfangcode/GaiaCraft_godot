"""Assemble existing pixel art and editable map data; no generated artwork."""
from pathlib import Path
import json
from PIL import Image
ROOT = Path(__file__).resolve().parents[2]
BASE = ROOT / 'assets/characters/Cute_Fantasy_Free'
OUT = ROOT / 'assets/tilesets/yongan'
OUT.mkdir(parents=True, exist_ok=True)
atlas = Image.new('RGBA', (32*16,32))
tiles = [('Tiles/Grass_Middle.png',(0,0,16,16)),('Tiles/Path_Middle.png',(0,0,16,16)),('Tiles/Water_Middle.png',(0,0,16,16)),('Tiles/FarmLand_Tile.png',(16,16,32,32)),('Outdoor decoration/Bridge_Wood.png',(0,0,16,16))]
for y in range(3):
 for x in range(3): tiles.append(('Tiles/Path_Tile.png',(x*16,y*16,x*16+16,y*16+16)))
for i,(p,box) in enumerate(tiles): atlas.paste(Image.open(BASE/p).convert('RGBA').crop(box).resize((32,32),Image.Resampling.NEAREST),(i*32,0))
atlas.save(OUT/'terrain.png')
props={
 'tree':('Outdoor decoration/Oak_Tree.png',None,(128,160),[24,24],[0,0]),
 'house':('Outdoor decoration/House_1_Wood_Base_Blue.png',None,(192,256),[128,64],[0,-32]),
 'shrub':('Outdoor decoration/Oak_Tree_Small.png',(64,0,96,48),(64,96),[24,24],[0,0]),
 'rock':('Outdoor decoration/Outdoor_Decor_Free.png',(0,64,16,80),(32,32),[24,24],[0,0]),
 'chest':('Outdoor decoration/Chest.png',None,(32,32),[24,24],[0,0]),
}
for key,(p,box,size,collision,offset) in props.items():
 im=Image.open(BASE/p).convert('RGBA')
 if box: im=im.crop(box)
 im=im.resize(size,Image.Resampling.NEAREST)
 im.save(OUT/(key+'.png'))
manifest={'source':'res://assets/characters/Cute_Fantasy_Free','visual_asset_source':'existing_assets','map_mode':'tile_mode','cell_size':32,'props':{k:{'texture':f'res://assets/tilesets/yongan/{k}.png','collision_size':v[3],'collision_offset':v[4]} for k,v in props.items()}}
(ROOT/'data/maps/pixel/art.json').write_text(json.dumps(manifest,indent=2))
for name in ['TownMapScene','WatermapScene']:
 water=name=='WatermapScene'; w,h=52,30
 grid=[[0 for x in range(w)] for y in range(h)]
 for y in range(h):
  for x in range(w):
   if x==0 or y==0 or x==w-1 or y==h-1 or (not water and ((x<7 and y>13) or y>25)): grid[y][x]=2
 def rect(x,y,ww,hh,t):
  for yy in range(y,y+hh):
   for xx in range(x,x+ww):grid[yy][xx]=t
 if not water:
  rect(8,10,37,3,1);rect(10,5,4,21,1);rect(19,5,4,8,1);rect(33,5,4,8,1)
  rect(7,20,15,3,1);rect(3,17,11,3,4);rect(10,25,4,4,4)
  rect(25,15,17,8,3)
  placements=[('house',21,8),('house',34,8),('house',43,8)]
  placements += [('shrub',x,y) for y in [16,18,20,22] for x in range(26,42,2)]
  placements += [('tree',x,y) for x,y in [(3,5),(6,9),(3,13),(16,5),(27,5),(39,5),(48,6),(47,12),(18,17),(23,17),(46,18),(48,23),(18,25),(23,25),(6,23)]]
 else:
  rect(8,11,25,4,1);rect(16,3,4,24,1);rect(24,3,3,12,1);rect(9,18,25,3,1)
  placements=[('house',10,11),('house',28,10),('house',11,18),('house',39,15),('house',39,24)]
  placements += [('tree',x,y) for x,y in [(4,7),(5,18),(6,25),(22,25),(32,25),(46,25),(45,8),(35,5)]]
  placements += [('rock',x,y) for x,y in [(7,15),(23,16),(33,8),(35,19),(43,20),(21,7),(29,23),(47,16)]]
 objects=[{'id':f'{kind}_{i:03d}','kind':kind,'cell':[x,y]} for i,(kind,x,y) in enumerate(placements)]
 data={'schema':'yongan.pixel-map.v1','size':[w,h],'cell_size':32,'origin':[-16,-16],'underwater':water,'terrain':grid,'objects':objects,'blocked_terrain':[2],'note':'Terrain: 0 grass, 1 path, 2 blocked water, 3 tea soil, 4 dock. Props are independent native scene nodes.'}
 (ROOT/f'data/maps/pixel/{name}.json').write_text(json.dumps(data,ensure_ascii=False,indent=2))
print('Assembled pixel atlas, five independent prop assets and two editable layouts.')
