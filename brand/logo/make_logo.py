"""Writes the FocusTrack logo files next to this script. Run after changing the shape."""
from math import cos, pi, sin
from pathlib import Path

HERE = Path(__file__).parent
CX, CY = 506, 518          # the slice reaches past the ring, so the ring sits a little low and left
RING, WIDTH, GAP = 272, 116, 21
SLICE, SHIFT, SOFT = 262, 40, 60

def pt(r, a, cx=CX, cy=CY):
    a = (a - 90) * pi / 180
    return f"{cx + r * cos(a):.1f} {cy + r * sin(a):.1f}"

ring = f"M{pt(RING, 90 + GAP)}A{RING} {RING} 0 1 1 {pt(RING, 360 - GAP)}"
x, y = CX + SHIFT, CY - SHIFT
piece = f"M{x} {y}V{y - SLICE}A{SLICE} {SLICE} 0 0 1 {x + SLICE} {y}Z"

DEFS = """<defs>
<linearGradient id="bg" x1=".15" y1="0" x2=".85" y2="1"><stop offset="0" stop-color="#6E8BFF"/><stop offset=".5" stop-color="#3F5BE4"/><stop offset="1" stop-color="#2434A6"/></linearGradient>
<radialGradient id="glow" cx=".28" cy="0" r=".85"><stop offset="0" stop-color="#fff" stop-opacity=".34"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>
<linearGradient id="ring" x1=".2" y1="0" x2=".8" y2="1"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#C9D6FF"/></linearGradient>
<linearGradient id="deep" x1=".2" y1="0" x2=".8" y2="1"><stop offset="0" stop-color="#5B79F7"/><stop offset="1" stop-color="#2D40C4"/></linearGradient>
<linearGradient id="slice" x1=".1" y1="0" x2=".9" y2="1"><stop offset="0" stop-color="#FFB48E"/><stop offset="1" stop-color="#FF6433"/></linearGradient>
<filter id="lift" x="-30%" y="-30%" width="160%" height="170%"><feDropShadow dx="0" dy="16" stdDeviation="20" flood-color="#0E1762" flood-opacity=".4"/></filter>
</defs>"""

def mark(ring_fill, slice_fill, lift=True, scale=1.0):
    t = f' transform="translate(512 512) scale({scale}) translate(-512 -512)"' if scale != 1 else ""
    f = ' filter="url(#lift)"' if lift else ""
    return (f'<g{t}><g{f}><path d="{ring}" fill="none" stroke="{ring_fill}" stroke-width="{WIDTH}" stroke-linecap="round"/>'
            f'<path d="{piece}" fill="{slice_fill}" stroke="{slice_fill}" stroke-width="{SOFT}" stroke-linejoin="round"/></g></g>')

def save(name, body):
    (HERE / name).write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">{DEFS}{body}</svg>\n', encoding="utf-8")

def plate(rx, inset=0):
    s = 1024 - 2 * inset
    r = f'x="{inset}" y="{inset}" width="{s}" height="{s}" rx="{rx}"'
    return f'<rect {r} fill="url(#bg)"/><rect {r} fill="url(#glow)"/>'

if __name__ == "__main__":
    save("icon.svg", plate(236) + mark("url(#ring)", "url(#slice)"))                    # app icon
    save("icon-small.svg", plate(220) + mark("url(#ring)", "url(#slice)", False, 1.2))  # 48 px and smaller
    save("icon-full.svg", plate(0) + mark("url(#ring)", "url(#slice)", scale=.86))      # stores, maskable
    save("mark-light.svg", mark("url(#deep)", "url(#slice)", False, 1.3))               # on light backgrounds
    save("mark-dark.svg", mark("url(#ring)", "url(#slice)", False, 1.3))                # on dark backgrounds
    save("mark-mono.svg", mark("#fff", "#fff", False, 1.3))
    save("android-back.svg", plate(0))
    save("android-front.svg", mark("url(#ring)", "url(#slice)", scale=.72))
    print("ring:", ring, "\nslice:", piece)
