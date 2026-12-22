"""Renders the logo into every icon the apps use. Needs Chrome, which draws the SVGs."""
import base64, json, re, struct, subprocess, sys, tempfile
from pathlib import Path

import importlib.util
HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
spec = importlib.util.spec_from_file_location("make_logo", HERE / "make_logo.py")
logo = importlib.util.module_from_spec(spec); spec.loader.exec_module(logo)
CHROME = sys.argv[1] if len(sys.argv) > 1 else r"C:\Program Files\Google\Chrome\Application\chrome.exe"

jobs = []  # svg, size, path (None: part of the .ico)
def add(svg, size, path): jobs.append((svg, size, str(path)))

ICO = [16, 20, 24, 32, 40, 48, 64, 128, 256]
for s in ICO: add("icon-small" if s <= 48 else "icon", s, f"ico:{s}")
add("icon", 256, "assets/logo.png")
res = "android/app/src/main/res"
for name, k in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    add("icon", int(48 * k), f"{res}/mipmap-{name}/ic_launcher.png")
    add("android-front", int(108 * k), f"{res}/mipmap-{name}/ic_launcher_front.png")
    add("android-back", int(108 * k), f"{res}/mipmap-{name}/ic_launcher_back.png")
for s in (192, 512):
    add("icon", s, f"web/icons/Icon-{s}.png")
    add("icon-full", s, f"web/icons/Icon-maskable-{s}.png")
add("icon-small", 32, "web/favicon.png")
for s in (16, 32, 64, 128, 256, 512, 1024):
    add("icon", s, f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{s}.png")
for f in (ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset").glob("*.png"):
    size, scale = re.search(r"-([\d.]+)x[\d.]+@(\d)x", f.name).groups()
    add("icon-full", round(float(size) * int(scale)), f.relative_to(ROOT).as_posix())
add("icon-full", 512, "brand/logo/png/store-512.png")
add("icon", 1024, "brand/logo/png/icon-1024.png")
add("mark-light", 1024, "brand/logo/png/mark-light-1024.png")
add("mark-dark", 1024, "brand/logo/png/mark-dark-1024.png")

svgs = {n: base64.b64encode((HERE / f"{n}.svg").read_bytes()).decode() for n in {j[0] for j in jobs}}
page = """<body><pre id=o></pre><script>(async()=>{const S=%s,J=%s,out=[];
for(const [n,s] of J){const i=new Image();i.src='data:image/svg+xml;base64,'+S[n];await i.decode();
const c=document.createElement('canvas');c.width=c.height=s;c.getContext('2d').drawImage(i,0,0,s,s);out.push(c.toDataURL().split(',')[1]);}
document.getElementById('o').textContent='['+out.join('|')+']';})()</script>""" % (json.dumps(svgs), json.dumps([j[:2] for j in jobs]))
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
    f = Path(tmp) / "icons.html"; f.write_text(page)
    dom = subprocess.run([CHROME, "--headless=new", f"--user-data-dir={tmp}/p", "--virtual-time-budget=20000", "--dump-dom", f.as_uri()],
                         capture_output=True, text=True, timeout=100).stdout
pngs = [base64.b64decode(p) for p in re.search(r"<pre id=\"o\">\[(.*?)\]", dom, re.S).group(1).split("|")]
assert len(pngs) == len(jobs)
parts = []
for (_, size, path), png in zip(jobs, pngs):
    if path.startswith("ico:"): parts.append((size, png)); continue
    p = ROOT / path; p.parent.mkdir(parents=True, exist_ok=True); p.write_bytes(png)
head, body, at = struct.pack("<HHH", 0, 1, len(parts)), b"", 6 + 16 * len(parts)
for size, png in parts:
    head += struct.pack("<BBBBHHII", size % 256, size % 256, 0, 0, 1, 32, len(png), at + len(body)); body += png
(ROOT / "windows/runner/resources/app_icon.ico").write_bytes(head + body)

vector = f'''<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="%ddp" android:height="%ddp"
    android:viewportWidth="1024" android:viewportHeight="1024">
    <group android:pivotX="512" android:pivotY="512" android:scaleX="%s" android:scaleY="%s">
        <path android:strokeColor="#FFFFFFFF" android:strokeWidth="{logo.WIDTH}" android:strokeLineCap="round"
            android:pathData="{logo.ring}" />
        <path android:fillColor="#FFFFFFFF" android:strokeColor="#FFFFFFFF" android:strokeWidth="{logo.SOFT}"
            android:strokeLineJoin="round" android:pathData="{logo.piece}" />
    </group>
</vector>
'''
note = "<!-- The logo in one colour. Written by brand/logo/make_icons.py -->\n"
(ROOT / res / "drawable/ic_stat_focustrack.xml").write_text(note + vector % (24, 24, 1.4, 1.4), encoding="utf-8")
(ROOT / res / "drawable/ic_launcher_mono.xml").write_text(note + vector % (108, 108, .72, .72), encoding="utf-8")
(ROOT / res / "mipmap-anydpi-v26").mkdir(exist_ok=True)
(ROOT / res / "mipmap-anydpi-v26/ic_launcher.xml").write_text('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_back" />
    <foreground android:drawable="@mipmap/ic_launcher_front" />
    <monochrome android:drawable="@drawable/ic_launcher_mono" />
</adaptive-icon>
''', encoding="utf-8")
print(len(jobs), "images written")
