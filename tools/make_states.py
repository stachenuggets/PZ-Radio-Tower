"""Create cabinet finish variants and four aligned beacon frames from the Blender atlas."""
import math
import random
from PIL import Image,ImageDraw

TIPS = {22:29,19:30,20:31,21:32}
CENTRES = {22:(64,18),19:(64,82),20:(128,50),21:(0,50)}

def cabinet(img,offline=False,rust=False,broken=False):
    im=img.copy()
    px=im.load()
    rng=random.Random(42)
    stains=[(rng.randint(23,106),rng.randint(107,221),rng.uniform(2,9),rng.uniform(4,18)) for _ in range(38)]
    for y in range(75,234):
        for x in range(13,115):
            r,g,b,a=px[x,y]
            if a<90:continue
            led=20<x<52 and 126<y<168 and (g>r*1.13 or (g>195 and b>140))
            if led and offline:
                px[x,y]=(12+(r//23),23+(g//22),22+(b//23),a)
            elif rust and (not led) and not (r>155 and g<105) and 40<g<210 and 92<y<230:
                d=min(((x-u)/w)**2+((y-v)/h)**2 for u,v,w,h in stains)
                strength=max(0,min(1,(1.01-d+rng.uniform(-.42,.30))*(1.2 if broken else .88)))
                v=rng.randint(-21,18)
                px[x,y]=tuple(round(p+(q+v-p)*strength) for p,q in zip((r,g,b),(125,62,28)))+(a,)
    if broken:
        draw=ImageDraw.Draw(im)
        draw.line([(27,137),(33,146),(31,149),(40,159)],fill='#919184',width=1)
        draw.line([(33,146),(41,146),(45,144)],fill='#b2ac9b',width=1)
        draw.line([(29,153),(41,148)],fill='#cf6b32',width=2)
        draw.line([(29,142),(41,159)],fill='#cf6b32',width=2)
    return im

def extend_atlas(atlas, ents):
    from make_styles import PAGE_SIZE, add_styles
    out=Image.new('RGBA',PAGE_SIZE)
    out.paste(atlas,(0,0))
    def cell(i):
        x,y=i%8*128,i//8*256
        return atlas.crop((x,y,x+128,y+256))
    extra={25:cabinet(cell(0),offline=True),26:cabinet(cell(0),True,True,True),
           27:cabinet(cell(0),rust=True),28:cabinet(cell(23),rust=True)}
    for i,j in TIPS.items():
        off=cell(i)
        on=off.copy()
        cx,cy=CENTRES[i]
        for y in range(cy-16,cy+18):
            for x in range(max(0,cx-18),min(128,cx+18)):
                r,g,b,a=off.getpixel((x,y))
                if not a:continue
                d=math.hypot(x-cx+.5,y-cy+.5)
                if d<11 and r>140 and r>g*1.2:
                    off.putpixel((x,y),(max(66,int(.51*r)),int(.23*g),int(.25*b),a))
                    on.putpixel((x,y),(255,max(48,round(237-d*19)),max(24,round(185-d*17)),a))
                elif d<15:
                    on.putpixel((x,y),(min(255,r+62),int(g*.79),int(b*.74),a))
        out.paste(off,(i%8*128,i//8*256))
        extra[j]=on
    # The glow is stored once, in the rear cell, to avoid seams at the centre.
    glow=Image.new("RGBA",(128,256))
    for y in range(50,114):
        for x in range(32,96):
            d=math.hypot(x-63.5,y-81.5)
            glow.putpixel((x,y),(255,38,7,round(171*math.exp(-d*d/254))))
    extra[30]=Image.alpha_composite(glow,extra[30])
    for j in sorted(extra):
        x,y=(j%8)*128,(j//8)*256
        out.paste(extra[j],(x,y))
        ents.append(("radiomast_01_"+str(j),x,y,128,256,0,0,128,256))
    return add_styles(out,ents)
