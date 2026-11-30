"""Bake the hand-held pixel art and the unarmed Meadowkeep player variant."""
from pathlib import Path
from PIL import Image, ImageDraw

OUT = Path(__file__).parent
INK = "#302934"
WOOD = "#916043"
LIGHT_WOOD = "#daaa69"
STONE = "#879c9a"
LIGHT_STONE = "#d5ded1"
IRON = "#677e88"
SILVER = "#c8dce1"
BRASS = "#e2ae62"


def shaft(draw, bottom, top, width=4):
    draw.line([bottom, top], fill=INK, width=width + 2)
    draw.line([bottom, top], fill=WOOD, width=width)
    draw.line([(bottom[0]-1, bottom[1]-1), (top[0]-1, top[1]-1)], fill=LIGHT_WOOD)


def tool(draw, name):
    if name == "club":
        draw.polygon([(3,26),(6,29),(16,19),(21,17),(27,10),(27,6),(24,3),
                      (20,3),(16,6),(12,14),(11,18)], fill=WOOD, outline=INK)
        draw.polygon([(13,15),(17,7),(21,4),(24,5),(21,7),(17,11)], fill=LIGHT_WOOD)
        draw.line([(6,26),(13,19),(17,17)], fill="#b77d50", width=2)
        draw.line([(17,15),(22,10),(24,7)], fill="#654537")
    elif name == "axe":
        shaft(draw, (4,27), (23,7))
        draw.polygon([(15,8),(19,4),(22,5),(23,7),(28,9),(30,8),(30,14),
                      (27,19),(22,21),(19,18),(19,14),(16,12)], fill=STONE, outline=INK)
        draw.polygon([(20,8),(25,11),(28,11),(26,15),(22,17),(21,14)], fill="#627d80")
        draw.line([(29,10),(28,15),(24,19),(22,19)], fill=LIGHT_STONE, width=2)
        draw.line([(16,11),(21,15)], fill="#c5935f", width=2)
    elif name == "pick":
        shaft(draw, (4,27), (21,10))
        draw.polygon([(9,8),(13,5),(18,4),(23,6),(27,10),(29,15),(29,21),
                      (26,17),(24,13),(21,11),(18,10),(13,9)], fill=IRON, outline=INK)
        draw.line([(11,7),(17,5),(22,7),(26,10)], fill=LIGHT_STONE)
        draw.line([(26,12),(28,17)], fill="#a8bdb7")
        draw.line([(17,10),(20,13)], fill=BRASS, width=2)
    elif name == "hoe":
        shaft(draw, (3,28), (22,7))
        draw.polygon([(19,6),(22,4),(29,10),(29,14),(24,21),(20,19),
                      (23,12),(21,10)], fill=IRON, outline=INK)
        draw.line([(22,6),(27,10),(25,15)], fill="#a6b6ac", width=2)
        draw.line([(21,19),(24,20),(27,16)], fill=LIGHT_STONE)
    elif name in ("rod", "cast_rod"):
        shaft(draw, (4,27), (10,19), 3)
        draw.line([(9,20),(14,11),(20,5),(26,3),(29,4)], fill=INK, width=3)
        draw.line([(9,19),(14,11),(20,6),(26,4),(29,4)], fill="#d2ab72")
        if name == "rod":
            draw.line([(29,5),(27,11),(26,17),(26,21)], fill="#c1dbd2")
            draw.rectangle((25,18,27,22), fill=INK)
            draw.rectangle((25,19,27,20), fill="#ed755c")
            draw.point((26,21), fill="#f5e7c1")
        draw.rectangle((7,21,10,24), fill=INK)
        draw.rectangle((8,22,9,23), fill="#c29667")
    elif name == "sword":
        shaft(draw, (4,27), (11,20), 3)
        draw.polygon([(10,19),(13,15),(23,5),(30,1),(27,9),(16,20),
                      (13,22)], fill="#8fa9b7", outline=INK)
        draw.line([(13,18),(25,6),(28,4)], fill="#edf5eb", width=2)
        draw.line([(14,20),(26,8)], fill=IRON)
        draw.line([(8,16),(16,24)], fill=INK, width=4)
        draw.line([(8,16),(16,24)], fill=BRASS, width=2)
        draw.rectangle((2,26,5,29), fill="#a47b4e", outline=INK)
    elif name == "potion":
        draw.polygon([(12,5),(19,5),(19,11),(24,16),(25,20),(23,25),(19,27),
                      (12,27),(7,24),(6,19),(8,15),(12,11)], fill="#8da5ab", outline=INK)
        draw.polygon([(9,17),(13,18),(19,16),(22,17),(22,22),(19,25),
                      (12,25),(9,22)], fill="#c6504f")
        draw.rectangle((11,5,20,7), fill="#a47449", outline=INK)
        draw.line([(9,18),(10,16),(12,15)], fill="#e9f2dd", width=2)
    elif name == "fish":
        draw.polygon([(4,14),(10,16),(15,11),(22,10),(27,12),(29,15),(26,19),
                      (20,22),(14,22),(10,19),(5,23)], fill="#c98248", outline=INK)
        draw.line([(14,14),(19,12),(24,12)], fill="#efb567", width=2)
        for x in (15,20):
            draw.line([(x,16),(x+2,19)], fill="#8d4e39", width=2)
        draw.point((26,14), fill=INK)
    elif name == "bread":
        draw.polygon([(4,19),(7,13),(16,9),(23,8),(27,10),(29,15),(25,20),
                      (16,24),(9,25),(5,23)], fill="#b97a45", outline=INK)
        draw.polygon([(6,18),(10,13),(20,10),(25,11),(26,14),(22,17),
                      (12,21),(7,21)], fill="#e5b364")
        for x, y in ((11,15),(16,13),(21,11)):
            draw.line([(x,y),(x+2,y+3)], fill="#996543", width=2)


def make_equipment():
    items = ("club","axe","pick","hoe","rod","sword","potion","fish","bread","cast_rod")
    sheet = Image.new("RGBA", (32 * len(items), 32))
    for index, name in enumerate(items):
        tile = Image.new("RGBA", (32, 32))
        tool(ImageDraw.Draw(tile), name)
        sheet.paste(tile, (32 * index, 0))
    sheet.save(OUT / "equipment.png")


def make_unarmed_player():
    # The front/right frames carry a sword on the right; back/left carry it
    # on the left. Restore the arm from its unarmed counterpart on each row.
    source = Image.open(OUT.parent / "vendor/meadowkeep/sprites/sheets/warrior_16.png").convert("RGBA")
    result = source.copy()
    for row in range(5):
        for col in range(4):
            x0, y0 = 16 * col, 16 * row
            for y in range(16):
                for x in (range(11,16) if row in (0,1,3) else range(5)):
                    result.putpixel((x0+x,y0+y), source.getpixel((x0+15-x,y0+y)))
    result.paste(result.crop((0, 0, 64, 16)), (0, 80))
    result.save(OUT / "warrior_unarmed.png")


if __name__ == "__main__":
    make_equipment()
    make_unarmed_player()
