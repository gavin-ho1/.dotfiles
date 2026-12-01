// node build-topographic.mjs <wallpaper directory>
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { resolve } from 'node:path';
const [out] = process.argv.slice(2);
if (!out) throw new Error('Usage: node build-topographic.mjs <wallpaper directory>');
const root = resolve(out);
const shader = readFileSync(new URL('./topographic/terrain.frag', import.meta.url), 'utf8');
const runtime = readFileSync(new URL('./topographic/runtime.js', import.meta.url), 'utf8');
const variants = [
  ['topographic-slate', 'vec3(0.36, 0.48, 0.68)', 'vec3(0.012, 0.014, 0.022)', 'vec3(0.03, 0.036, 0.055)', 'vec2(0.0)', '15.0'],
];
for (const [name, LINE_COLOR, GROUND_LOW, GROUND_HIGH, OFFSET, DENSITY] of variants) {
  let frag = shader;
  for (const [key, value] of Object.entries({ LINE_COLOR, GROUND_LOW, GROUND_HIGH, OFFSET, DENSITY })) frag = frag.replaceAll(key, value);
  const dir = `${root}/live/${name}`;
  mkdirSync(dir, { recursive: true });
  writeFileSync(`${dir}/index.html`, `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${name}</title><style>html,body{margin:0;height:100%;overflow:hidden;background:#05060a}canvas{display:block;width:100%;height:100%}</style></head><body><canvas aria-label="Slowly morphing topographic contours"></canvas><script>const FRAG=${JSON.stringify(frag)};\n${runtime}</script></body></html>`);
  console.log(`Built ${dir}/index.html`);
}
