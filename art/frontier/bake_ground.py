"""Bake the frontier ground at two world units per pixel. Run from any directory with Pillow."""
from pathlib import Path
import random
from PIL import Image, ImageDraw, ImageFilter, ImageOps, ImageChops

OUT = Path(__file__).parent
rng = random.Random(2718)
W, H = 1024, 768

def noise_field(cell):
    small = Image.new("L", (W // cell + 1, H // cell + 1))
    small.putdata([rng.randrange(256) for _ in range(small.width * small.height)])
    return small.resize((W, H), Image.Resampling.BICUBIC)

# Mottled grass, moss, clay and gravel all share the same fine value noise.
noise = Image.blend(noise_field(43), noise_field(10), .32)
grain = noise_field(1)
tone = Image.blend(noise, grain, .18)
def surface(shadow, light):
    return ImageOps.colorize(tone, shadow, light)
ground = surface("#385c52", "#92a75e")
draw = ImageDraw.Draw(ground)
for _ in range(21000):
    x, y = rng.randrange(W), rng.randrange(H)
    r,g,b = ground.getpixel((x,y))
    gain = rng.choice((-12,-7,7,12))
    ink = tuple(min(255,max(0,c+gain)) for c in (r,g,b))
    draw.line((x,y,x+rng.randrange(1,4),y),fill=ink)
    if rng.random()<.24:
        draw.line((x+1,y-1,x+2,y-3),fill=ink)

def mask():
    return Image.new("L",(W,H))
def feather_edge(m, edge_noise):
    return ImageChops.add(m.filter(ImageFilter.GaussianBlur(3)), edge_noise, offset=-125).point(lambda p: 255 if p>127 else 0)

# Travel lanes meet at the circular hearth yard; the southern branch meets the bridge.
yard=mask()
yd=ImageDraw.Draw(yard)
yd.ellipse((363,333,490,422),fill=255)
paths=[
    ([(23,124),(108,145),(204,224),(273,278),(336,324),(395,376)],15),
    ([(416,377),(457,360),(551,379),(660,380),(756,366),(974,380)],19),
    ([(433,382),(424,303),(436,201),(425,101),(432,38)],13),
    ([(391,394),(353,438),(317,502),(284,564)],12),
    ([(550,379),(625,451),(674,506),(729,567),(729,665),(818,710),(966,724)],17)]
for points,width in paths:
    yd.line(points,fill=255,width=width,joint="curve")
    for x,y in points:
        yd.ellipse((x-width//2,y-width//2,x+width//2,y+width//2),fill=255)

road=surface("#987955","#cdb17a")
rd=ImageDraw.Draw(road)
for _ in range(28000):
    x,y=rng.randrange(W),rng.randrange(H)
    rd.line((x,y,x+rng.randrange(1,4),y),fill=rng.choice(["#b79969","#b59a70","#ccb17d","#a68962"]))
ground.paste(road,mask=feather_edge(yard,noise_field(3)))

# Old pavers around the forge, with earth showing between the stones.
draw=ImageDraw.Draw(ground)
for row in range(-7,8):
    for col in range(-10,11):
        x=430+col*6+(row%2)*3
        y=380+row*4
        if ((x-430)/57)**2+((y-380)/28)**2>rng.uniform(.82,1.08) or rng.random()<.21: continue
        base=rng.choice(["#aca17d","#b8a784","#918976","#a99b7d"])
        draw.rectangle((x,y,x+4,y+2),fill=base)
        draw.line((x+1,y,x+3,y),fill="#c5b898")

# Ancient masonry embedded in the eastern heath.
for cx,cy in [(670,175),(870,230),(734,476),(903,468)]:
    for _ in range(68):
        x=cx+int(rng.gauss(0,16));y=cy+int(rng.gauss(0,10))
        w=rng.randint(3,8)
        draw.rectangle((x,y,x+w,y+3),fill="#656f65")
        draw.line((x+1,y,x+w-1,y),fill="#aca995")

# Shoreline matches the river collision region. The ford is a timber bridge.
draw.rounded_rectangle((30,573,977,642),radius=8,fill="#b09e67")
draw.rounded_rectangle((32,576,975,639),radius=5,fill="#53888a")
draw.rounded_rectangle((35,579,972,636),radius=4,fill="#377c8a")
draw.rounded_rectangle((42,585,966,630),radius=4,fill="#316e82")
for _ in range(1700):
    x,y=rng.randint(37,968),rng.randint(579,636)
    draw.line((x,y,x+rng.randrange(2,9),y),fill=rng.choice(["#4b8b94","#43838c","#65a0a0","#377b8c"]))
for y in (575,640):
    for x in range(35,971,5):
        v=rng.randrange(-2,3)
        draw.line((x,y+v,x+4,y+v),fill="#c6bc86")
for y in range(571,646,4):
    draw.rectangle((704,y,751,y+3),fill="#694d3d")
    draw.line((705,y,750,y),fill=rng.choice(["#c19966","#d1a575","#ba9061"]))
    draw.line((710,y+2,rng.randrange(729,748),y+2),fill="#96714f")
for x in (704,751):
    draw.line((x,568,x,645),fill="#6f533e",width=2)
    for y in range(571,647,18):
        draw.rectangle((x-1,y-2,x+1,y+2),fill="#594639")
        draw.line((x-1,y-2,x+1,y-2),fill="#d4b788")

# Keep the outer boundary readable without covering the walkable map.
for inset, color in [(0,"#283e40"),(5,"#334b45"),(10,"#46614d")]:
    draw.rectangle((inset,inset,W-1-inset,H-1-inset),outline=color,width=5)
ground.save(OUT / "frontier_ground.png",optimize=True)
