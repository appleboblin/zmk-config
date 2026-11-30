"""Pixel-accurate reference renders for zmk-term-screen (SPEC §3-§7).

280x240, MesloLGS Nerd Font Mono, 4-bit glyph alpha (lv_font_conv --bpp 4),
colors quantized to RGB565. Corners outside a 20 px radius are drawn black.
"""
import sys
from PIL import Image, ImageDraw, ImageFont

FONT_DIR = sys.argv[1]
OUT = sys.argv[2]
REG = f"{FONT_DIR}/MesloLGSNerdFontMono-Regular.ttf"
BOLD = f"{FONT_DIR}/MesloLGSNerdFontMono-Bold.ttf"
F12, F14, F40 = (ImageFont.truetype(REG, s) for s in (12, 14, 40))
F12B = ImageFont.truetype(BOLD, 12)

C = dict(base="#24273a", crust="#181926", text="#cad3f5", sub1="#b8c0e0",
         sub0="#a5adcb", ov0="#6e738d", surf1="#494d64", pink="#f5bde6",
         rose="#f4dbd6", blue="#8aadf4", green="#a6da95", yellow="#eed49f",
         red="#ed8796", peach="#f5a97f")
W, H = 280, 240
CORNER = 20
LOCK = ""
warnings = []


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def to565(img):
    px = img.load()
    for y in range(img.height):
        for x in range(img.width):
            r, g, b = px[x, y]
            R, G, B = round(r * 31 / 255), round(g * 63 / 255), round(b * 31 / 255)
            px[x, y] = (round(R * 255 / 31), round(G * 255 / 63), round(B * 255 / 31))
    return img


class Screen:
    def __init__(self):
        self.img = Image.new("RGB", (W, H), rgb(C["base"]))
        self.d = ImageDraw.Draw(self.img)

    def text(self, x, y_mid, runs, font, anchor_x="l"):
        """runs: list of (string, color). y_mid = vertical center of caps."""
        s = "".join(r[0] for r in runs)
        width = font.getlength(s)
        if anchor_x == "m":
            x = x - width / 2
        elif anchor_x == "r":
            x = x - width
        cap_top = font.getbbox("H")[1]
        cap_bot = font.getbbox("H")[3]
        y = round(y_mid - (cap_top + cap_bot) / 2)
        cx = x
        for s_part, col in runs:
            # render each run as a 4-bit alpha mask, then composite
            for ch in s_part:
                mask = Image.new("L", (int(font.getlength(ch)) + 4, font.size * 2), 0)
                ImageDraw.Draw(mask).text((0, 0), ch, font=font, fill=255)
                mask = mask.point(lambda a: (a // 17) * 17)
                layer = Image.new("RGB", mask.size, rgb(col))
                self.img.paste(layer, (round(cx), y), mask)
                cx += font.getlength(ch)
        return x, cx

    def panel(self, x, y, w, h, border, title, title_col):
        self.d.rounded_rectangle([x, y, x + w - 1, y + h - 1], radius=3,
                                 outline=rgb(border), width=1)
        tw = F12.getlength(title)
        self.d.rectangle([x + 8, y - 6, x + 8 + tw + 8, y + 6], fill=rgb(C["base"]))
        self.text(x + 12, y, [(title, title_col)], F12)

    def fits(self, name, x0, x1, limit):
        if x1 > limit + 0.01:
            warnings.append(f"{name}: ends at x={x1:.1f}, limit {limit}")

    def finish(self):
        mask = Image.new("L", (W, H), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, W - 1, H - 1], radius=CORNER, fill=255)
        out = Image.new("RGB", (W, H), (0, 0, 0))
        out.paste(self.img, (0, 0), mask)
        return to565(out)


def battery(s, x, pct, connected, label):
    y = 112
    if not connected:
        s.panel(x, y, 131, 52, C["red"], label, C["red"])
        s.text(x + 8, y + 21, [("[" + "-" * 10 + "]", C["surf1"])], F14)
        s.text(x + 8, y + 38, [("--%", C["red"])], F14)
        return
    s.panel(x, y, 131, 52, C["surf1"], label, C["sub1"])
    lvl = C["green"] if pct >= 50 else C["yellow"] if pct >= 20 else C["red"]
    cells = max(1, pct // 10) if pct > 0 else 0
    s.text(x + 8, y + 21, [("[", lvl), ("#" * cells, lvl), ("-" * (10 - cells), C["surf1"]), ("]", lvl)], F14)
    s.text(x + 8, y + 38, [(f"{pct}%", C["red"] if pct < 20 else C["text"])], F14)


def render(name, *, layer="GRAPHITE", layer_state="normal", cmd="status", caps_word=False,
           arrow="green", left=(82, True), right=(43, True), mods=("SFT",),
           caps_lock=False, badge="usb", badge_ok=True, bar=None):
    s = Screen()
    # W1 prompt
    if caps_word:
        runs = [("CORNE ~ ", C["peach"]), ("❯", C[arrow]), (" " + cmd.upper(), C["peach"]), ("█", C["rose"])]
    else:
        runs = [("corne ", C["pink"]), ("~", C["blue"]),
                (" ", C["text"]), ("❯", C[arrow]), (" " + cmd, C["text"]), ("█", C["rose"])]
    x0, x1 = s.text(20, 13, runs, F14)
    s.fits(f"{name} prompt", x0, x1, 274)
    # W2 layer
    col = {"normal": C["pink"], "latched": C["peach"], "offline": C["red"]}[layer_state]
    s.panel(6, 32, 268, 70, col, "layer", col)
    if layer_state == "latched":
        gap = 8
        tw = F40.getlength(layer) + gap + F40.getlength(LOCK)
        lx = 140 - tw / 2
        _, ex = s.text(lx, 67, [(layer, col)], F40)
        s.text(ex + gap, 67, [(LOCK, col)], F40)
        s.fits(f"{name} layer", lx, lx + tw, 268)
    else:
        x0, x1 = s.text(140, 67, [(layer, col)], F40, anchor_x="m")
        s.fits(f"{name} layer", x0, x1, 266)
    # W3/W4
    battery(s, 6, left[0], left[1], "left")
    battery(s, 143, right[0], right[1], "right")
    # W5 mods
    s.panel(6, 174, 268, 30, C["surf1"], "mods", C["sub1"])
    mrun = []
    for i, m in enumerate(("SFT", "CTL", "ALT", "GUI")):
        if i:
            mrun.append((" ", C["ov0"]))
        mrun.append((m, C["pink"]) if m in mods else (m.lower(), C["ov0"]))
    s.text(14, 190, mrun, F14)
    if caps_lock:
        s.text(266, 190, [("CAPS", C["peach"])], F14, anchor_x="r")
    # W6 bar
    s.d.rectangle([0, 216, 279, 239], fill=rgb(C["crust"]))
    s.d.rectangle([0, 216, 55, 239], fill=rgb(C["pink"] if badge_ok else C["red"]))
    s.text(32, 228, [(badge, C["base"])], F12B, anchor_x="m")
    x0, x1 = s.text(64, 228, bar, F12)
    s.fits(f"{name} bar", x0, x1, 260)
    s.finish().save(f"{OUT}/{name}.png")


G, P, OV, T, PE = C["green"], C["pink"], C["ov0"], C["text"], C["peach"]
render("1-normal", bar=[("gph*", P), (" nr nav fn", OV)])
render("2-numpad-latched", layer="NUMPAD", layer_state="latched", mods=(),
       bar=[("gph nr nav fn ", OV), ("pad", PE), (" " + LOCK, PE)])
render("3-caps-word-caps-lock", caps_word=True, mods=(), caps_lock=True,
       bar=[("gph*", P), (" nr nav fn", OV)])
render("4-qwerty-nav-bri-ble", layer="NAV", cmd="brightness 60%", left=(12, True), right=(91, True),
       mods=("CTL",), badge="ble2", bar=[("qwt nr ", OV), ("nav*", P), (" fn", OV)])
render("5-right-disconnected", arrow="red", right=(0, False), mods=(),
       bar=[("gph*", P), (" nr nav fn", OV)])
render("6-offline", layer="OFFLINE", layer_state="offline", arrow="red", left=(0, False),
       right=(0, False), mods=(), bar=[("gph nr nav fn", OV)])
render("7-longest-layer", layer="FUNCTION", bar=[("gph nr nav ", OV), ("fn*", P)])
render("8-usb-inactive", badge_ok=False, bar=[("gph*", P), (" nr nav fn", OV)])

print("WARNINGS:" if warnings else "No overflow.")
for w in warnings:
    print(" ", w)
