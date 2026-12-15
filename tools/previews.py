#!/usr/bin/env python3
"""Build the README pictures in previews/ from the status line's real output.

  test/run.sh            # first: writes test/out/<state>.ansi
  python3 tools/previews.py

Every status line in the pictures is the script's exact output for a test fixture. The rest of the
Claude Code screen in session.png and modes.png is a mock drawn with the theme's colours: wording and
spacing follow Claude Code 2.1.3xx, but Claude Code draws that part itself and it changes between versions.
"""
import json
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ansi2png import VOID, Painter, hexrgb, parse  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "test", "out")
PREV = os.path.join(ROOT, "previews")
T = json.load(open(os.path.join(ROOT, "themes", "ichor.json")))["overrides"]
P = dict(bone="#d9cfcf", ivory="#f2ebe9", fog="#8f8589", mute="#5c5459", seam="#2e292f", lichen="#7f9a6a")


def esc(hexcol, s, bold=False, bg=None):
    r, g, b = hexrgb(hexcol)
    pre = f"\x1b[38;2;{r};{g};{b}m" + ("\x1b[1m" if bold else "")
    if bg:
        r2, g2, b2 = hexrgb(bg)
        pre += f"\x1b[48;2;{r2};{g2};{b2}m"
    return pre + s + "\x1b[0m"


def sl(name):
    return open(os.path.join(OUT, name + ".ansi"), encoding="utf-8").read().rstrip("\n")


def pad_bg(s, width, bg):
    """A row with a background colour across the whole width (user message, diff lines)."""
    plain = len(parse(s)[0]) if s else 0
    return s.replace("\x1b[0m", "\x1b[0m" + esc_bg(bg)) + esc_bg(bg) + " " * max(0, width - plain) + "\x1b[0m"


def esc_bg(bg):
    r, g, b = hexrgb(bg)
    return f"\x1b[48;2;{r};{g};{b}m"


MODES = [
    ("manual", "⏸", "manual mode on", T["inactive"]),
    ("acceptEdits", "⏵⏵", "accept edits on", T["autoAccept"]),
    ("plan", "⏸", "plan mode on", T["planMode"]),
    ("auto", "⏵⏵", "auto mode on", T["warning"]),
    ("dontAsk", "⏵⏵", "don't ask on", T["error"]),
    ("bypassPermissions", "⏵⏵", "bypass permissions on", T["error"]),
]


def dimmed(hexcol, amount=0.45):
    a, v = hexrgb(hexcol), hexrgb("#0b0a0c")
    return "#%02x%02x%02x" % tuple(int(x * (1 - amount) + y * amount) for x, y in zip(a, v))


def mode_line(glyph, title, col, hint=True):
    s = esc(col, glyph + " " + title)
    if hint:
        s += " " + esc(dimmed(col), "(shift+tab to cycle)")
    return s


def shimmer_verb(word, at):
    """The spinner verb with the claudeShimmer reflection over three letters, as one frame."""
    out = ""
    for i, ch in enumerate(word):
        d = abs(i - at)
        col = T["claudeShimmer"] if d == 0 else ("#d77f84" if d == 1 else T["claude"])
        out += esc(col, ch)
    return out


def session_rows(width):
    f, b, m = P["fog"], P["bone"], P["mute"]
    W = width
    rows = []
    ub = T["userMessageBackground"]
    rows.append(pad_bg(esc(f, "> ") + esc(b, "the health checker evicts a proxy after one timeout. make it need 3 failures in a row,"), W, ub))
    rows.append(pad_bg(esc(b, "  run the tests, then roll it out to staging"), W, ub))
    rows.append("")
    rows.append(esc(b, "● ") + esc(b, "The eviction lives in proxy_pool/health.py. I'll count misses per proxy and evict on the third."))
    rows.append("")
    rows.append(esc(T["success"], "● ") + esc(b, "Update", True) + esc(b, "(proxy_pool/health.py)"))
    rows.append("  " + esc(m, "⎿") + "  " + esc(f, "Updated ") + esc(b, "proxy_pool/health.py", True) + esc(f, " with ") + esc(b, "7", True)
                + esc(f, " additions and ") + esc(b, "3", True) + esc(f, " removals"))

    def diff(n, kind, code, word=None):
        bg = T["diffAdded"] if kind == "+" else T["diffRemoved"] if kind == "-" else None
        wbg = T["diffAddedWord"] if kind == "+" else T["diffRemovedWord"]
        sign_col = T["success"] if kind == "+" else T["error"] if kind == "-" else m
        body = code
        if word and bg:
            i = code.index(word)
            body = esc(b, code[:i], bg=bg) + esc(b, word, bg=wbg) + esc(b, code[i + len(word):], bg=bg)
        else:
            body = esc(b, code, bg=bg)
        head = "     " + esc(m, f"{n:>3}", bg=bg) + esc(sign_col, f" {kind} ", bg=bg)
        line = head + body
        return pad_bg(line, W, bg) if bg else line

    rows += [
        diff(38, " ", "    async def check(self, proxy: Proxy) -> None:"),
        diff(39, "-", "        ok = await self._probe(proxy)"),
        diff(40, "-", "        if not ok:", "not "),
        diff(41, "-", "            self.pool.evict(proxy)"),
        diff(39, "+", "        ok = await self._probe(proxy, timeout=self.timeout)", ", timeout=self.timeout"),
        diff(40, "+", "        if ok:"),
        diff(41, "+", "            self.failures[proxy.id] = 0"),
        diff(42, "+", "            return"),
        diff(43, "+", "        self.failures[proxy.id] += 1"),
        diff(44, "+", "        if self.failures[proxy.id] >= self.max_failures:"),
        diff(45, "+", "            self.pool.evict(proxy)"),
    ]
    rows.append("")
    rows.append(esc(T["success"], "● ") + esc(b, "Bash", True) + esc(b, "(uv run pytest tests/test_health.py -q)"))
    rows.append("  " + esc(m, "⎿") + "  " + esc(f, "8 passed in 0.62s"))
    rows.append("")
    rows.append(esc(T["claude"], "✻ ") + shimmer_verb("Clotting…", 3) + " " + esc(f, "(1m 12s · ↓ 3.1k tokens · esc to interrupt)"))
    rows.append("  " + esc(m, "⎿") + "  " + esc(f, "Ichor tip: The ctx percentage turns red at 90%. Run /compact before then."))
    rows.append("")
    rows.append(esc(T["promptBorder"], "─" * W))
    rows.append(esc(f, "> ") + esc(b, "then bump the chart to 4 replicas") + esc(b, " ", bg=T["text"]))
    rows.append(esc(T["promptBorder"], "─" * W))
    rows += sl("mid").split("\n")
    rows.append(mode_line(*MODES[-1][1:]))
    return rows


def frame(img_rows, cols, painter, pad=28, top_bar=True, title="claude — Ghostty"):
    """Rows inside a plain dark window with a title strip."""
    tb = 46 if top_bar else 0
    w = painter.width(cols) + pad * 2
    h = len(img_rows) * painter.lh + pad * 2 + tb
    img = Image.new("RGB", (w, h), VOID)
    d = ImageDraw.Draw(img)
    if top_bar:
        d.rectangle([0, 0, w, tb], fill=hexrgb("#121014"))
        d.line([0, tb, w, tb], fill=hexrgb("#2e292f"))
        d.text((w / 2, tb / 2), title, font=painter.f, fill=hexrgb(P["fog"]), anchor="mm")
        for i in range(3):
            cx = w - 30 - i * 30
            d.ellipse([cx - 8, tb / 2 - 8, cx + 8, tb / 2 + 8], outline=hexrgb("#5c5459"), width=2)
    painter.draw_rows(img, img_rows, pad, pad + tb)
    return img


def main():
    os.makedirs(PREV, exist_ok=True)
    p = Painter(26)
    COLS = 124

    # 1. a session in bypass permissions mode
    rows = parse("\n".join(session_rows(COLS)))
    frame(rows, COLS, p).save(os.path.join(PREV, "session.png"))

    # 2. the status line alone, mid session
    rows = parse(sl("mid"))
    frame(rows, 120, p, top_bar=False).save(os.path.join(PREV, "statusline.png"))

    # 3. the heartbeat: twelve real frames, one per second, context at 96%
    frames = []
    for i in range(12):
        frames.append(frame(parse(sl(f"beat-{i}")), 120, p, top_bar=False).convert("P", palette=Image.ADAPTIVE, colors=128))
    frames[0].save(os.path.join(PREV, "heartbeat.gif"), save_all=True, append_images=frames[1:], duration=1000, loop=0, optimize=True)

    # 4. states
    states = [
        ("fresh session", "fresh"), ("mid session", "mid"), ("context at 93%", "ctx-near"),
        ("5-hour limit close", "limit-close"), ("cache cooling", "cache-cooling"), ("cache cold", "cache-cold"),
        ("worktree session", "worktree"), ("open pull request", "pr"), ("API key: no limits", "no-limits"),
        ("92 columns", "narrow"),
    ]
    lab = 22
    blocks = []
    for label, name in states:
        body = sl(name).split("\n")
        blocks.append(esc(P["fog"], label.ljust(lab)) + body[0])
        for extra in body[1:]:
            blocks.append(" " * lab + extra)
        blocks.append("")
    frame(parse("\n".join(blocks[:-1])), lab + 120, p, top_bar=False).save(os.path.join(PREV, "states.png"))

    # 5. permission modes (drawn by Claude Code from the theme)
    rows = []
    for key, glyph, title, col in MODES:
        rows.append(esc(P["mute"], key.ljust(20)) + mode_line(glyph, title, col))
    frame(parse("\n".join(rows)), 70, p, top_bar=False).save(os.path.join(PREV, "modes.png"))

    # 6. palette
    sw = [("claude", T["claude"]), ("claudeShimmer", T["claudeShimmer"]), ("error", T["error"]),
          ("permission", T["permission"]), ("warning", T["warning"]), ("success", T["success"]),
          ("autoAccept", T["autoAccept"]), ("planMode", T["planMode"]), ("suggestion", T["suggestion"]),
          ("bashBorder", T["bashBorder"]), ("rate_limit_fill", T["rate_limit_fill"]), ("promptBorder", T["promptBorder"]),
          ("diffAdded", T["diffAdded"]), ("diffRemoved", T["diffRemoved"]), ("userMessageBg", T["userMessageBackground"]),
          ("text", T["text"])]
    rows = []
    for i in range(0, len(sw), 4):
        line = ""
        for name, col in sw[i:i + 4]:
            line += esc(col, "████") + " " + esc(P["bone"], name.ljust(16)) + esc(P["fog"], col.ljust(9))
        rows.append(line)
        rows.append("")
    frame(parse("\n".join(rows[:-1])), 4 * 30, p, top_bar=False).save(os.path.join(PREV, "palette.png"))
    print("wrote", ", ".join(sorted(os.listdir(PREV))))


if __name__ == "__main__":
    main()
