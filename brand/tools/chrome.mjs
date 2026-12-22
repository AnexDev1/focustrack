// A headless Chrome tab, driven over its debugging port. No packages needed.
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const PATH = process.env.CHROME ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe';

export async function launch() {
  const dir = mkdtempSync(join(tmpdir(), 'ft-chrome-'));
  const proc = spawn(PATH, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${dir}`, '--allow-file-access-from-files', '--hide-scrollbars', '--autoplay-policy=no-user-gesture-required', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const browser = await new Promise((ok, no) => {
    let log = '';
    proc.stderr.on('data', (d) => { log += d; const m = log.match(/ws:\/\/[^\s]+/); if (m) ok(m[0]); });
    proc.on('exit', () => no(new Error('Chrome ended: ' + log)));
  });
  const host = new URL(browser).host;
  return {
    async tab() {
      const info = await (await fetch(`http://${host}/json/new?about:blank`, { method: 'PUT' })).json();
      const ws = new WebSocket(info.webSocketDebuggerUrl);
      await new Promise((ok) => (ws.onopen = ok));
      let id = 0; const waiting = new Map(), listeners = [];
      ws.onmessage = ({ data }) => {
        const m = JSON.parse(data);
        if (m.id) { const [ok, no] = waiting.get(m.id); waiting.delete(m.id); m.error ? no(new Error(m.error.message)) : ok(m.result); }
        else for (const l of listeners) l(m);
      };
      const send = (method, params = {}) => new Promise((ok, no) => { waiting.set(++id, [ok, no]); ws.send(JSON.stringify({ id, method, params })); });
      await send('Page.enable'); await send('Runtime.enable');
      listeners.push((m) => { if (m.method === 'Runtime.exceptionThrown') console.error('PAGE ERROR', m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text); });
      return {
        send,
        size: (width, height, scale = 1) => send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: scale, mobile: false }),
        async open(url) {
          const loaded = new Promise((ok) => listeners.push((m) => m.method === 'Page.loadEventFired' && ok()));
          await send('Page.navigate', { url }); await loaded;
          await this.run('document.fonts.ready.then(()=>Promise.all([...document.images].filter(i=>i.loading!=="lazy").map(i=>i.decode().catch(()=>{}))))');
        },
        async run(expression) {
          const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
          if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text);
          return r.result.value;
        },
        async shot(format = 'png', quality) {
          return Buffer.from((await send('Page.captureScreenshot', { format, quality, optimizeForSpeed: format !== 'png' })).data, 'base64');
        },
      };
    },
    async close() { proc.kill(); await new Promise((r) => setTimeout(r, 800)); try { rmSync(dir, { recursive: true, force: true }); } catch {} },
  };
}
