// node brand/film/stills.mjs <out folder> <v or -> <seconds...>   Single frames, for checking.
import { writeFileSync, mkdirSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { launch } from '../tools/chrome.mjs';
const [out, mode, ...times] = process.argv.slice(2); mkdirSync(out, { recursive: true });
const v = mode === 'v', c = await launch(), t = await c.tab();
await t.size(v ? 1080 : 1920, v ? 1920 : 1080, .5);
await t.open(new URL('film.html', import.meta.url).href + (v ? '?v' : ''));
for (const s of times) { await t.run(`seek(${s})`); writeFileSync(`${out}/${mode === 'v' ? 'v' : 'h'}${s}.png`, await t.shot()); }
await c.close();
