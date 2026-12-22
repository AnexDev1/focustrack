"""to_webp.py <from folder> <to folder> [quality 0-100] [name part...]: PNG to WebP, drawn by Chrome."""
import base64, http.server, subprocess, sys, tempfile, threading, json
from pathlib import Path
src, dst = Path(sys.argv[1]), Path(sys.argv[2]); q = int(sys.argv[3]) / 100 if len(sys.argv) > 3 else .9
names = [p.name for p in sorted(src.glob("*.png")) if not sys.argv[4:] or any(a in p.name for a in sys.argv[4:])]
dst.mkdir(parents=True, exist_ok=True); done = threading.Event()
PAGE = """<script>(async()=>{for(const n of %s){const i=new Image();i.src='/f/'+n;await i.decode();const c=document.createElement('canvas');
c.width=i.width;c.height=i.height;c.getContext('2d').drawImage(i,0,0);const b=await new Promise(r=>c.toBlob(r,'image/webp',%s));
await fetch('/s/'+n,{method:'POST',body:b});}await fetch('/done',{method:'POST',body:''});})()</script>""" % (json.dumps(names), q)
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def reply(self, body=b"", kind="text/html"):
        self.send_response(200); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        n = self.path[3:]
        self.reply((src / n).read_bytes(), "image/png") if self.path.startswith("/f/") and n in names else self.reply(PAGE.encode())
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"])); n = self.path[3:]
        if self.path.startswith("/s/") and n in names: (dst / n).with_suffix(".webp").write_bytes(body)
        self.reply()
        if self.path == "/done": done.set()
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
    p = subprocess.Popen([r"C:\Program Files\Google\Chrome\Application\chrome.exe", "--headless=new", f"--user-data-dir={tmp}", f"http://127.0.0.1:{srv.server_port}/"], stderr=subprocess.DEVNULL)
    ok = done.wait(90); p.terminate(); p.wait()
print(len(names), "files" if ok else "TIMED OUT", sum(f.stat().st_size for f in dst.glob("*.webp")) // 1024, "KB")
