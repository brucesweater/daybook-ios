#!/usr/bin/env python3
# Master artwork for the Daybook icon: a month of dots with one day checked off.
import os
here = os.path.dirname(os.path.abspath(__file__))

SP = 190
X0 = 512 - 1.5 * SP
Y0 = 512 - 1.5 * SP
HOLE = (2, 2)
DISC_R = 112
CHECK_W = 32

def check(cx, cy, r, sw, color):
    s = r / 100
    pts = [(cx - 42 * s, cy + 2 * s), (cx - 11 * s, cy + 33 * s), (cx + 44 * s, cy - 30 * s)]
    d = "M{:.1f} {:.1f} L{:.1f} {:.1f} L{:.1f} {:.1f}".format(*[v for p in pts for v in p])
    return f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round"/>'

def tile(top, bottom, dot, disc, tick):
    body = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
        f'<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/>'
        f'<stop offset="1" stop-color="{bottom}"/></linearGradient></defs>'
        '<rect width="1024" height="1024" fill="url(#g)"/>'
    )
    for r in range(4):
        for c in range(4):
            if (r, c) != HOLE:
                body += f'<circle cx="{X0 + c * SP}" cy="{Y0 + r * SP}" r="38" fill="{dot}"/>'
    cx, cy = X0 + HOLE[1] * SP, Y0 + HOLE[0] * SP
    body += f'<circle cx="{cx}" cy="{cy}" r="{DISC_R}" fill="{disc}"/>' + check(cx, cy, DISC_R, CHECK_W, tick)
    return body + '</svg>'

def write(name, text):
    with open(os.path.join(here, name), 'w') as f:
        f.write(text)

write('icon-light.svg', tile('#FFFFFF', '#F2F2F7', '#D1D1D6', '#FF3B30', '#FFFFFF'))
write('icon-dark.svg', tile('#2C2C2E', '#0A0A0B', '#48484A', '#FF453A', '#FFFFFF'))
write('icon-tinted.svg', tile('#1C1C1E', '#000000', '#5A5A5E', '#FFFFFF', '#000000'))
# Tab-sized mark: dots vanish below 32 px, so the favicon is the checked day alone.
write('favicon.svg',
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">'
      '<style>circle{fill:#E0281D}@media (prefers-color-scheme:dark){circle{fill:#FF453A}}</style>'
      '<circle cx="32" cy="32" r="30"/>'
      '<path d="M18 33 L28 43 L46 22" fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>'
      '</svg>')
