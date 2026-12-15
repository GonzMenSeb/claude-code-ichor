#!/usr/bin/env python3
"""Draw terminal text (ANSI 24-bit colour) into a PNG, the way a terminal would.

Used by tools/previews.py to turn the status line's real output into the README pictures.
Needs Pillow and the DejaVu Sans Mono font (fonts-dejavu on Debian, dejavu-sans-mono-fonts on Fedora).

The three Nerd Font glyphs the status line prints (folder U+F07B, branch U+E0A0, tree U+F1BB) are
drawn as small vector icons, so the pictures don't need a Nerd Font, and so are the few
symbols DejaVu lacks (U+23BF, U+23F5, U+23F8). Heavy and light box rules
(U+2501, U+2500) are drawn as solid bars so they join from cell to cell as they do in Ghostty.

  ansi2png.py IN.ansi OUT.png [--cols N]
"""
import re
import sys

from PIL import Image, ImageDraw, ImageFont

VOID = (11, 10, 12)
BONE = (217, 207, 207)
FONT_DIRS = ["/usr/share/fonts/truetype/dejavu/", "/usr/share/fonts/dejavu-sans-mono-fonts/",
             "/usr/share/fonts/TTF/", "/usr/share/fonts/dejavu/"]


def _font(name, size):
    for d in FONT_DIRS:
        try:
            return ImageFont.truetype(d + name, size)
        except OSError:
            continue
    raise SystemExit(f"ansi2png: {name} not found; install DejaVu Sans Mono")


def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


class Cell:
    __slots__ = ("ch", "fg", "bg", "bold", "dim")

    def __init__(self, ch, fg, bg, bold, dim):
        self.ch, self.fg, self.bg, self.bold, self.dim = ch, fg, bg, bold, dim


SGR = re.compile(r"\x1b\[([0-9;]*)m")
OTHER_ESC = re.compile(r"\x1b\][^\x07]*\x07|\x1b\][^\x1b]*\x1b\\")   # OSC 8 links and friends


def parse(text, fg0=BONE):
    """ANSI text -> list of rows, each a list of Cell."""
    text = OTHER_ESC.sub("", text)
    rows = []
    fg, bg, bold, dim = fg0, None, False, False
    for line in text.split("\n"):
        row, pos = [], 0
        for m in SGR.finditer(line):
            for ch in line[pos:m.start()]:
                row.append(Cell(ch, fg, bg, bold, dim))
            pos = m.end()
            codes = [int(c) if c else 0 for c in m.group(1).split(";")] or [0]
            i = 0
            while i < len(codes):
                c = codes[i]
                if c == 0:
                    fg, bg, bold, dim = fg0, None, False, False
                elif c == 1:
                    bold = True
                elif c == 2:
                    dim = True
                elif c == 22:
                    bold = dim = False
                elif c == 39:
                    fg = fg0
                elif c == 49:
                    bg = None
                elif c in (38, 48) and i + 4 < len(codes) and codes[i + 1] == 2:
                    col = tuple(codes[i + 2:i + 5])
                    if c == 38:
                        fg = col
                    else:
                        bg = col
                    i += 4
                i += 1
        for ch in line[pos:]:
            row.append(Cell(ch, fg, bg, bold, dim))
        rows.append(row)
    while rows and not rows[-1]:
        rows.pop()
    return rows


class Painter:
    def __init__(self, size=26, line=1.45):
        self.f = _font("DejaVuSansMono.ttf", size)
        self.fb = _font("DejaVuSansMono-Bold.ttf", size)
        self.cw = self.f.getlength("M")
        self.lh = round(size * line)
        self.size = size

    def width(self, cols):
        return round(cols * self.cw)

    def draw_rows(self, img, rows, x0, y0, bg=VOID):
        d = ImageDraw.Draw(img)
        for r, row in enumerate(rows):
            y = y0 + r * self.lh
            for c, cell in enumerate(row):
                x = x0 + c * self.cw
                if cell.bg is not None:
                    d.rectangle([x, y, x + self.cw + 1, y + self.lh], fill=cell.bg)
                fg = cell.fg
                if cell.dim:
                    fg = tuple(int(a * 0.6 + b * 0.4) for a, b in zip(fg, bg))
                self.glyph(d, cell.ch, x, y, fg, cell.bold)

    def glyph(self, d, ch, x, y, fg, bold):
        cw, lh, s = self.cw, self.lh, self.size
        mid = y + lh / 2
        if ch == " ":
            return
        if ch == "━":                                   # ━ heavy rule
            t = max(4, round(s * 0.23))
            d.rectangle([x, mid - t / 2, x + cw + 0.5, mid + t / 2], fill=fg)
        elif ch == "─":                                 # ─ light rule
            t = max(2, round(s * 0.08))
            d.rectangle([x, mid - t / 2, x + cw + 0.5, mid + t / 2], fill=fg)
        elif ch == "":                                 # folder
            w, h = cw * 0.86, s * 0.6
            l, t = x + (cw - w) / 2, mid - h / 2
            d.rounded_rectangle([l, t + h * 0.18, l + w, t + h], radius=s * 0.06, fill=fg)
            d.rounded_rectangle([l, t, l + w * 0.45, t + h * 0.4], radius=s * 0.05, fill=fg)
        elif ch == "":                                 # branch
            lw = max(2, round(s * 0.09))
            r = s * 0.1
            cx1, cx2 = x + cw * 0.32, x + cw * 0.72
            top, bot = mid - s * 0.34, mid + s * 0.34
            d.line([cx1, top, cx1, bot], fill=fg, width=lw)
            d.line([cx2, top + r * 2, cx2, mid - s * 0.02, cx1, mid + s * 0.2], fill=fg, width=lw)
            for cx, cy in ((cx1, top + r * 0.6), (cx2, top + r * 0.9), (cx1, bot - r * 0.4)):
                d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=fg)
        elif ch == "":                                 # tree
            cx = x + cw / 2
            d.polygon([(cx, mid - s * 0.4), (cx - cw * 0.42, mid + s * 0.12), (cx + cw * 0.42, mid + s * 0.12)], fill=fg)
            d.polygon([(cx, mid - s * 0.2), (cx - cw * 0.48, mid + s * 0.28), (cx + cw * 0.48, mid + s * 0.28)], fill=fg)
            d.rectangle([cx - s * 0.05, mid + s * 0.2, cx + s * 0.05, mid + s * 0.42], fill=fg)
        elif ch == "\u23bf":                                 # ⎿ tool result connector
            lw = max(2, round(s * 0.07))
            l = x + cw * 0.3
            d.line([l, y + lh * 0.1, l, mid + s * 0.12, x + cw, mid + s * 0.12], fill=fg, width=lw)
        elif ch == "\u23f5":                                 # ⏵ play (permission modes)
            h = s * 0.5
            d.polygon([(x + cw * 0.18, mid - h / 2), (x + cw * 0.18, mid + h / 2), (x + cw * 0.86, mid)], fill=fg)
        elif ch == "\u23f8":                                 # ⏸ pause
            h, bw = s * 0.5, cw * 0.2
            for l in (x + cw * 0.22, x + cw * 0.58):
                d.rectangle([l, mid - h / 2, l + bw, mid + h / 2], fill=fg)
        else:
            f = self.fb if bold else self.f
            d.text((x, mid), ch, font=f, fill=fg, anchor="lm")


def render(text, out, cols=None, pad=28, size=26):
    p = Painter(size)
    rows = parse(text)
    cols = cols or max((len(r) for r in rows), default=1)
    img = Image.new("RGB", (p.width(cols) + pad * 2, len(rows) * p.lh + pad * 2), VOID)
    p.draw_rows(img, rows, pad, pad)
    img.save(out)


if __name__ == "__main__":
    a = sys.argv[1:]
    if len(a) < 2:
        sys.exit(__doc__)
    cols = int(a[a.index("--cols") + 1]) if "--cols" in a else None
    render(open(a[0], encoding="utf-8").read(), a[1], cols)
