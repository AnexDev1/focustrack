// node brand/graphics/render.mjs [name part...]   Draws graphics.html into PNG files.
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { launch } from '../tools/chrome.mjs';
const here = dirname(fileURLToPath(import.meta.url));
const page = pathToFileURL(join(here, 'graphics.html')).href;
const only = process.argv.slice(2);
// Only the tab in front is drawn, so each worker has its own Chrome.
const chromes = await Promise.all([0, 1, 2].map(launch));
const tabs = await Promise.all(chromes.map((c) => c.tab()));
const first = tabs[0]; await first.open(page);
const all = (await first.run('Object.entries(DESIGNS).map(([n,d])=>[n,d.w,d.h,d.x||1])')).filter(([n]) => !only.length || only.some((o) => n.includes(o)));
await Promise.all([0, 1, 2].map(async (k) => {
  const tab = tabs[k];
  for (let i = k; i < all.length; i += 3) {
    const [name, w, h, x] = all[i];
    await tab.size(w, h, x); await tab.open(`${page}?${name}`);
    const out = join(here, 'out', name + '.png'); mkdirSync(dirname(out), { recursive: true });
    writeFileSync(out, await tab.shot());
  }
}));
await Promise.all(chromes.map((c) => c.close())); console.log(all.length, 'drawn');
