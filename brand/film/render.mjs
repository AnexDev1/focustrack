// node brand/film/render.mjs <wide|tall> <frames folder> [capture|encode]   Makes the film's MP4 files in brand/film/out.
import { createServer } from 'node:http';
import { mkdirSync, readFileSync, writeFileSync, existsSync, statSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { launch } from '../tools/chrome.mjs';
const here = dirname(fileURLToPath(import.meta.url)), [shape, dir, step] = process.argv.slice(2);
const tall = shape === 'tall', w = tall ? 1080 : 1920, h = tall ? 1920 : 1080, fps = 60, page = new URL('film.html', import.meta.url).href + (tall ? '?v' : '');
const file = (i) => join(dir, `${i}.jpg`); mkdirSync(dir, { recursive: true }); mkdirSync(join(here, 'out'), { recursive: true });
const info = await launch(), tab = await info.tab(); await tab.open(page);
const { length, cues } = await tab.run('({length:LENGTH,cues:CUES})'), count = Math.round(length * fps);
if (step !== 'encode') {
  const start = Date.now();
  await Promise.all([0, 1, 2, 3].map(async (k) => {
    const c = await launch(), t = await c.tab(); await t.size(w, h); await t.open(page);
    for (let i = k; i < count; i += 4) { await t.run(`seek(${i / fps})`); writeFileSync(file(i), await t.shot('jpeg', 93)); }
    await c.close();
  }));
  console.log(count, 'frames in', Math.round((Date.now() - start) / 1000), 's');
}
if (step !== 'capture') {
  let save; const sent = { html: 'text/html', js: 'text/javascript', mp4: 'video/mp4' };
  const srv = createServer((q, r) => {
    const p = q.url.slice(1);
    if (q.method === 'POST') { const parts = []; q.on('data', (d) => parts.push(d)).on('end', () => { writeFileSync(save, Buffer.concat(parts)); r.end(); }); return; }
    const f = p.startsWith('frame/') ? file(+p.slice(6)) : p.startsWith('out/') ? save : join(here, p === 'sound.js' ? p : 'encode.html');
    const size = statSync(f).size, m = q.headers.range?.match(/bytes=(\d+)-(\d*)/), a = m ? +m[1] : 0, b = m?.[2] ? +m[2] : size - 1;
    r.writeHead(m ? 206 : 200, { 'Content-Type': sent[f.split('.').pop()] ?? 'image/jpeg', 'Accept-Ranges': 'bytes', 'Content-Length': b - a + 1, ...(m && { 'Content-Range': `bytes ${a}-${b}/${size}` }) }); r.end(readFileSync(f).subarray(a, b + 1));
  }).listen(0, '127.0.0.1'); await new Promise((ok) => srv.on('listening', ok));
  const url = `http://127.0.0.1:${srv.address().port}/`;
  const jobs = tall ? [['focustrack-film-vertical-1080x1920.mp4', 1, 11e6]] : [['focustrack-film-1920x1080.mp4', 1, 12e6], ['focustrack-film-web-1280x720.mp4', 2 / 3, 3.2e6]];
  for (const [name, scale, bitrate] of jobs) {
    save = join(here, 'out', name); await tab.open(url);
    console.log(name, JSON.stringify(await tab.run(`encode(${JSON.stringify({ count, fps, w, h, cues, length, bitrate, scale })})`)));
    console.log('  read back', JSON.stringify(await tab.run(`check('/out/x.mp4',[1,8,14,24,33,37,41])`)));
  }
  srv.close(); srv.closeAllConnections();
}
await info.close();
