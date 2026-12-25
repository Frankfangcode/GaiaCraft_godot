import math, random
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
random.seed(7)
OUT='/mnt/user-data/outputs/yongan/assets'
FONT='/mnt/user-data/uploads/top-down-game/assets/fonts/NotoSansTC-Regular.otf'
import os
os.makedirs(OUT+'/ai',exist_ok=True); os.makedirs(OUT+'/items',exist_ok=True)

def lerp(a,b,t): return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(len(a)))
def hexc(h,a=255): h=h.lstrip('#'); return (int(h[0:2],16),int(h[2:4],16),int(h[4:6],16),a)

def radial(size, center, radius, inner, outer):
    w,h=size; im=Image.new('RGBA',size)
    px=im.load(); cx,cy=center
    for y in range(h):
        for x in range(w):
            d=min(1.0, math.hypot(x-cx,y-cy)/radius)
            px[x,y]=lerp(inner,outer,d)
    return im

def masked(fill, mask):
    out=Image.new('RGBA',fill.size,(0,0,0,0)); out.paste(fill,(0,0),mask); return out

def shadow(size, box, blur, alpha=90):
    s=Image.new('RGBA',size,(0,0,0,0)); d=ImageDraw.Draw(s); d.ellipse(box,fill=(20,35,30,alpha)); return s.filter(ImageFilter.GaussianBlur(blur))

def finish(im, out_size, path):
    im=im.resize((out_size,out_size) if isinstance(out_size,int) else out_size, Image.LANCZOS)
    im.save(path); print('saved',path,im.size)

# ---------- lantern ----------
def lantern(on):
    S=256; im=Image.new('RGBA',(S,S),(0,0,0,0))
    if on:
        glow=radial((S,S),(128,138),120,(255,214,120,170),(255,190,90,0)); im.alpha_composite(glow)
    body_mask=Image.new('L',(S,S),0); ImageDraw.Draw(body_mask).ellipse((48,52,208,222),fill=255)
    if on:
        fill=radial((S,S),(118,120),110,hexc('#ffd27a'),hexc('#c8452f'))
    else:
        fill=radial((S,S),(118,120),110,hexc('#8a9894'),hexc('#4c5957'))
    im.alpha_composite(masked(fill,body_mask))
    d=ImageDraw.Draw(im)
    rib=hexc('#8e2b1d') if on else hexc('#36403f')
    for k in [-0.62,-0.3,0,0.3,0.62]:
        # curved rib: ellipse arc
        w=abs(k)*80
        if k==0: d.line((128,54,128,220),fill=rib,width=5)
        else:
            box=(128-w,52,128+w,222)
            d.arc(box, 270 if k>0 else 90, 90 if k>0 else 270, fill=rib, width=5)
    d.ellipse((48,52,208,222),outline=hexc('#5a1c12') if on else hexc('#2a3231'),width=7)
    cap=hexc('#3d2a1c'); capl=hexc('#6b4a30')
    d.rounded_rectangle((86,34,170,62),radius=8,fill=cap); d.rectangle((92,38,164,46),fill=capl)
    d.rounded_rectangle((90,212,166,236),radius=8,fill=cap); d.rectangle((96,216,160,222),fill=capl)
    d.line((128,8,128,34),fill=cap,width=6); d.ellipse((118,2,138,18),outline=cap,width=5)
    # tassel
    tas=hexc('#e2b64f') if on else hexc('#7a7f78')
    d.line((128,236,128,250),fill=tas,width=6)
    for i in range(-3,4): d.line((128,244,128+i*3,256),fill=tas,width=3)
    if on:
        hl=Image.new('RGBA',(S,S),(0,0,0,0)); ImageDraw.Draw(hl).ellipse((80,80,128,150),fill=(255,250,220,110)); im.alpha_composite(hl.filter(ImageFilter.GaussianBlur(10)))
    return im
finish(lantern(True),64,OUT+'/ai/lantern_on.png')
finish(lantern(False),64,OUT+'/ai/lantern_off.png')

# ---------- camera item ----------
def camera():
    S=512; im=Image.new('RGBA',(S,S),(0,0,0,0))
    im.alpha_composite(shadow((S,S),(70,400,442,470),18))
    d=ImageDraw.Draw(im)
    ol=hexc('#1f3b37')
    # top plate brass
    plate=radial((S,S),(200,130),260,hexc('#f1d58b'),hexc('#a87d2e'))
    m=Image.new('L',(S,S),0); ImageDraw.Draw(m).rounded_rectangle((96,118,416,200),radius=26,fill=255)
    im.alpha_composite(masked(plate,m)); d.rounded_rectangle((96,118,416,200),radius=26,outline=ol,width=10)
    # viewfinder hump
    m=Image.new('L',(S,S),0); ImageDraw.Draw(m).rounded_rectangle((190,76,322,140),radius=20,fill=255)
    im.alpha_composite(masked(plate,m)); d.rounded_rectangle((190,76,322,140),radius=20,outline=ol,width=10)
    d.rounded_rectangle((222,94,290,122),radius=8,fill=hexc('#2b4f63'),outline=ol,width=6)
    # shutter + dial
    d.rounded_rectangle((340,92,382,122),radius=10,fill=hexc('#c33b2a'),outline=ol,width=8)
    d.ellipse((120,90,170,128),fill=hexc('#d9b765'),outline=ol,width=8)
    # body leather teal
    body=radial((S,S),(220,250),300,hexc('#4f978b'),hexc('#245a53'))
    m=Image.new('L',(S,S),0); ImageDraw.Draw(m).rounded_rectangle((70,180,442,400),radius=34,fill=255)
    im.alpha_composite(masked(body,m))
    # leather texture dots
    tex=Image.new('RGBA',(S,S),(0,0,0,0)); td=ImageDraw.Draw(tex)
    for _ in range(900):
        x=random.randint(80,432); y=random.randint(205,390); td.point((x,y),fill=(15,45,40,70))
    im.alpha_composite(masked(tex,m))
    # brass band
    d.rectangle((70,196,442,214),fill=hexc('#c9a24a'))
    d.rounded_rectangle((70,180,442,400),radius=34,outline=ol,width=10)
    # strap lugs
    for x in (60,452):
        d.rounded_rectangle((x-12,210,x+12,250),radius=8,fill=hexc('#c9a24a'),outline=ol,width=7)
    # lens
    cx,cy=256,292
    ring=radial((S,S),(cx-30,cy-30),140,hexc('#fbe3a0'),hexc('#8c6624'))
    m=Image.new('L',(S,S),0); ImageDraw.Draw(m).ellipse((cx-112,cy-112,cx+112,cy+112),fill=255)
    im.alpha_composite(masked(ring,m)); d.ellipse((cx-112,cy-112,cx+112,cy+112),outline=ol,width=10)
    d.ellipse((cx-84,cy-84,cx+84,cy+84),fill=hexc('#1c2f35'),outline=ol,width=8)
    glass=radial((S,S),(cx-25,cy-30),90,hexc('#4f86a3'),hexc('#13212a'))
    m=Image.new('L',(S,S),0); ImageDraw.Draw(m).ellipse((cx-66,cy-66,cx+66,cy+66),fill=255)
    im.alpha_composite(masked(glass,m))
    hl=Image.new('RGBA',(S,S),(0,0,0,0)); hd=ImageDraw.Draw(hl)
    hd.ellipse((cx-46,cy-52,cx-6,cy-16),fill=(255,255,255,170)); hd.ellipse((cx+18,cy+22,cx+34,cy+38),fill=(255,255,255,110))
    im.alpha_composite(hl.filter(ImageFilter.GaussianBlur(3)))
    # tiny turtle emblem on body (leaf)
    d.ellipse((92,224,124,252),fill=hexc('#f3e3b3'),outline=ol,width=5)
    d.ellipse((101,231,115,245),fill=hexc('#2f6b64'))
    return im
finish(camera(),128,OUT+'/items/patrol_camera.png')

# ---------- question book ----------
def qbook():
    S=512; im=Image.new('RGBA',(S,S),(0,0,0,0))
    im.alpha_composite(shadow((S,S),(90,410,440,470),18))
    d=ImageDraw.Draw(im); ol=hexc('#1f3b37')
    # pages
    d.rounded_rectangle((128,78,420,430),radius=18,fill=hexc('#f6ecd2'),outline=ol,width=9)
    for y in range(110,420,16): d.line((396,y,412,y),fill=hexc('#d8c69d'),width=3)
    cover=radial((S,S),(200,180),330,hexc('#4f978b'),hexc('#1f4f49'))
    m=Image.new('L',(S,S),0); ImageDraw.Draw(m).rounded_rectangle((96,60,396,420),radius=22,fill=255)
    im.alpha_composite(masked(cover,m))
    d.rounded_rectangle((96,60,396,420),radius=22,outline=ol,width=10)
    d.rectangle((96,60,132,420),fill=hexc('#1a403b')); d.line((132,64,132,416),fill=ol,width=6)
    d.rounded_rectangle((160,96,368,384),radius=14,outline=hexc('#d6ad60'),width=8)
    f=ImageFont.truetype(FONT,200)
    d.text((264,236),'?',font=f,fill=hexc('#f1d58b'),anchor='mm',stroke_width=6,stroke_fill=hexc('#8c6624'))
    # ribbon
    d.polygon([(318,410),(350,410),(350,486),(334,470),(318,486)],fill=hexc('#c33b2a'),outline=ol)
    return im
finish(qbook(),128,OUT+'/items/question_book.png')

# ---------- letter ----------
def letter():
    S=512; im=Image.new('RGBA',(S,S),(0,0,0,0))
    im.alpha_composite(shadow((S,S),(70,390,450,460),18))
    d=ImageDraw.Draw(im); ol=hexc('#5b4630')
    env=radial((S,S),(220,200),330,hexc('#fbf2da'),hexc('#d9c497'))
    m=Image.new('L',(S,S),0); ImageDraw.Draw(m).rounded_rectangle((60,128,452,400),radius=16,fill=255)
    im.alpha_composite(masked(env,m))
    d.line((64,132,256,282),fill=hexc('#c8b083'),width=7); d.line((448,132,256,282),fill=hexc('#c8b083'),width=7)
    d.line((64,396,214,262),fill=hexc('#dcc89e'),width=5); d.line((448,396,298,262),fill=hexc('#dcc89e'),width=5)
    d.rounded_rectangle((60,128,452,400),radius=16,outline=ol,width=9)
    # tea sprig
    d.line((96,370,150,330),fill=hexc('#4e7d3c'),width=7)
    d.ellipse((126,316,166,340),fill=hexc('#6aa04f'),outline=hexc('#355e2a'),width=4)
    d.ellipse((92,336,130,360),fill=hexc('#6aa04f'),outline=hexc('#355e2a'),width=4)
    # wax seal with turtle shell
    seal=radial((S,S),(240,262),80,hexc('#e2614c'),hexc('#8e2418'))
    m=Image.new('L',(S,S),0); md=ImageDraw.Draw(m)
    pts=[]
    for i in range(24):
        a=i/24*2*math.pi; r=66+ (6 if i%2 else 0)
        pts.append((256+r*math.cos(a),276+r*math.sin(a)))
    md.polygon(pts,fill=255)
    im.alpha_composite(masked(seal,m))
    d.ellipse((206,226,306,326),outline=hexc('#7a1d14'),width=6)
    # turtle: shell hexes
    hexes=[(256,276),(232,262),(280,262),(232,290),(280,290)]
    for (x,y) in hexes:
        hp=[(x+18*math.cos(a),y+18*math.sin(a)) for a in [i*math.pi/3 for i in range(6)]]
        d.polygon(hp,outline=hexc('#ffd0bf'),fill=None,width=4)
    d.ellipse((246,214,266,236),fill=hexc('#ffb9a4'))
    return im
finish(letter(),128,OUT+'/items/grandpa_letter.png')

# ---------- grandpa portrait badge ----------
sheet=Image.open('/mnt/user-data/uploads/top-down-game/assets/characters/Grandpa_sheet.png').convert('RGBA')
head=sheet.crop((24,0,136,112)).resize((448,448),Image.NEAREST)
S=512; im=Image.new('RGBA',(S,S),(0,0,0,0))
bg=radial((S,S),(256,220),300,hexc('#fff6dc'),hexc('#e6d3a3'))
m=Image.new('L',(S,S),0); ImageDraw.Draw(m).ellipse((16,16,496,496),fill=255)
im.alpha_composite(masked(bg,m))
layer=Image.new('RGBA',(S,S),(0,0,0,0)); layer.alpha_composite(head,(32,56))
inner=Image.new('L',(S,S),0); ImageDraw.Draw(inner).ellipse((30,30,482,482),fill=255)
im.alpha_composite(masked(layer,inner))
d=ImageDraw.Draw(im); d.ellipse((16,16,496,496),outline=hexc('#d6ad60'),width=22); d.ellipse((6,6,506,506),outline=hexc('#244d46'),width=10)
finish(im,128,OUT+'/ai/grandpa_portrait.png')

# ---------- stamp ----------
S=320; st=Image.new('RGBA',(S,S),(0,0,0,0)); d=ImageDraw.Draw(st); red=hexc('#b8352a')
d.ellipse((14,14,306,306),outline=red,width=14); d.ellipse((40,40,280,280),outline=red,width=5)
f=ImageFont.truetype(FONT,64); f2=ImageFont.truetype(FONT,30)
d.text((160,128),'只帶走',font=f,fill=red,anchor='mm'); d.text((160,200),'照片',font=f,fill=red,anchor='mm')
d.text((160,256),'巡守相機',font=f2,fill=red,anchor='mm')
noise=Image.new('L',(S,S),255); npx=noise.load()
for y in range(S):
    for x in range(S):
        if random.random()<0.16: npx[x,y]=random.randint(40,170)
a=ImageChops.multiply(st.getchannel('A'),noise.filter(ImageFilter.GaussianBlur(0.6))); st.putalpha(a)
st=st.rotate(-12,resample=Image.BICUBIC)
finish(st,160,OUT+'/ai/stamp_keep.png')

# ---------- letter paper ----------
W,H=600,780
p=Image.new('RGBA',(W,H),hexc('#f6ecd2')); px=p.load()
for y in range(H):
    for x in range(W):
        n=random.randint(-7,7)
        edge=min(x,y,W-1-x,H-1-y); v=max(0,1-edge/90)
        r,g,b,_=px[x,y]; k=int(26*v*v)
        px[x,y]=(max(0,r+n-k),max(0,g+n-k-2),max(0,b+n-k-8),255)
d=ImageDraw.Draw(p)
for y in range(150,H-60,38): d.line((54,y,W-54,y),fill=hexc('#e2d0a6'),width=2)
d.line((W//2,0,W//2,H),fill=(220,205,170,60),width=3)
m=Image.new('L',(W,H),0); ImageDraw.Draw(m).rounded_rectangle((0,0,W-1,H-1),radius=18,fill=255); p.putalpha(m)
p.save(OUT+'/ai/letter_paper.png'); print('paper ok')
