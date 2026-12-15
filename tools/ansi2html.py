#!/usr/bin/env python3
"""Turn the status line's real ANSI output into HTML for the Ichor chart.

  ansi2html.py test/out/mid.ansi            print one fragment
  ansi2html.py --inject page.html           replace every <!--sl:NAME-->...<!--/sl:NAME--> block
                                            with the converted test/out/NAME.ansi

Handles SGR 0, 1, 2, 22, 38;2;r;g;b, 39, 48;2;r;g;b, 49 and drops OSC 8 links. Each character
becomes text in a monospace cell; glyphs the web font lacks (Nerd Font icons, box drawing, dots,
dashed arrows) become <i class="cc-g cc-g-NAME"> cells that the page draws in currentColor, so the
grid and the colours stay exactly what the script printed. A run of filled bar cells (heavy rules)
is marked class="cc-fill", which the page uses to draw the bar heartbeat.
"""
import html, os, re, sys

GLYPH = {
    '': 'dir', '': 'branch', '': 'tree',
    '⇡': 'up', '⇣': 'dn', '━': 'on', '─': 'off',
    '●': 'dot', '○': 'ring', '⏵': 'play', '⏸': 'pause',
    '⏺': 'rec', '⎿': 'elb', '❯': 'chev', '✻': 'star',
}
SGR = re.compile(r'\x1b\[([0-9;]*)m')
OSC = re.compile(r'\x1b\]8;[^\x07\x1b]*(?:\x07|\x1b\\)')


def line_html(line):
    line = OSC.sub('', line)
    out, fg, bg, bold, dim = [], None, None, False, False
    pos = 0

    def emit(text):
        if not text:
            return
        st = []
        if fg: st.append('color:#%02x%02x%02x' % fg)
        if bg: st.append('background:#%02x%02x%02x' % bg)
        if bold: st.append('font-weight:600')
        if dim: st.append('opacity:.55')
        body = ''.join(f'<i class="cc-g cc-g-{GLYPH[ch]}"></i>' if ch in GLYPH else html.escape(ch) for ch in text)
        # a run of filled bar cells gets a class, so the page can draw the heartbeat band over it
        cls = ' class="cc-fill"' if set(text) == {'━'} else ''
        out.append(f'<span{cls} style="{";".join(st)}">{body}</span>' if st else body)

    for m in SGR.finditer(line):
        emit(line[pos:m.start()]); pos = m.end()
        p = [int(x) if x else 0 for x in m.group(1).split(';')] or [0]
        i = 0
        while i < len(p):
            c = p[i]
            if c == 0: fg = bg = None; bold = dim = False
            elif c == 1: bold = True
            elif c == 2: dim = True
            elif c == 22: bold = dim = False
            elif c == 39: fg = None
            elif c == 49: bg = None
            elif c in (38, 48) and i + 4 < len(p) and p[i + 1] == 2:
                rgb = tuple(p[i + 2:i + 5]); i += 4
                if c == 38: fg = rgb
                else: bg = rgb
            i += 1
    emit(line[pos:])
    return '<div class="cc-r">' + ''.join(out) + '</div>'


def convert(text):
    lines = text.rstrip('\n').split('\n')
    return ''.join(line_html(l) for l in lines)


def inject(part, outdir):
    src = open(part, encoding='utf-8').read()

    def rep(m):
        name = m.group(1)
        f = os.path.join(outdir, name + '.ansi')
        return f'<!--sl:{name}-->' + convert(open(f, encoding='utf-8').read()) + f'<!--/sl:{name}-->'

    new, n = re.subn(r'<!--sl:([\w-]+)-->.*?<!--/sl:\1-->', rep, src, flags=re.S)
    open(part, 'w', encoding='utf-8').write(new)
    print(f'injected {n} status line blocks into {part}')


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    if len(sys.argv) > 2 and sys.argv[1] == '--inject':
        inject(sys.argv[2], os.path.join(here, '..', 'test', 'out'))
    else:
        for f in sys.argv[1:]:
            print(convert(open(f, encoding='utf-8').read()))
