import json, sys
from PIL import Image, ImageDraw
from pathlib import Path
P=str(Path(__file__).resolve().parents[3]); S=str(Path(__file__).resolve().parents[3] / 'map-source')
name, d, sx, sy = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
grid=json.load(open(f'{P}/data/maps/{name}.json')); rows=grid['rows']
lay=json.load(open(f'{P}/data/maps/layered/' + ('World.json' if d=='world' else f'{name}.json')))
OX,OY=lay.get('base_offset',[0,0]); GW,GH=len(rows[0]),len(rows)
foot=[]
for p in lay['props']:
    if p['deco'] or p.get('nocollide'): continue
    fh=max(8, round(p['h']*p['foot'])); hw=p['w']*p.get('fw',1.0)/2; foot.append((p['x']-hw, p['y']-fh, p['x']+hw, p['y']))
def free(cx,cy):
    px,py=cx*32,cy*32; x0,y0,x1,y1=px-12,py-12,px+12,py+12
    for gy in range(int(y0-OY)//16, int(y1-1-OY)//16+1):
        for gx in range(int(x0-OX)//16, int(x1-1-OX)//16+1):
            if gy<0 or gx<0 or gy>=GH or gx>=GW or rows[gy][gx] in '#%': return False
    for fx0,fy0,fx1,fy1 in foot:
        if x0<fx1 and x1>fx0 and y0<fy1 and y1>fy0: return False
    return True
start=(sx//32, sy//32); seen={start}; q=[start]
while q:
    c=q.pop()
    for dd in [(1,0),(-1,0),(0,1),(0,-1)]:
        n=(c[0]+dd[0],c[1]+dd[1])
        if OX//32<=n[0]<(OX+GW*16)//32 and OY//32<=n[1]<(OY+GH*16)//32 and n not in seen and free(*n): seen.add(n); q.append(n)
print(name, 'reachable', len(seen))
src=f'{P}/assets/maps/layered-v2/world/base.png' if d=='world' else f'{S}/grid_{d}_mask.png'
im=Image.open(src).convert('RGBA'); dr=ImageDraw.Draw(im)
for cy in range(OY//32,(OY+GH*16)//32):
    for cx in range(OX//32,(OX+GW*16)//32):
        if free(cx,cy): dr.rectangle([cx*32-12-OX,cy*32-12-OY,cx*32+12-OX,cy*32+12-OY], outline=(0,255,255,255) if (cx,cy) in seen else (255,255,0,255), width=2)
im.save(f'{S}/reach_{d}.png')
