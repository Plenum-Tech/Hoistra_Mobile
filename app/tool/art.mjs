// Copies the demo's drawings into the app. Usage: node tool/art.mjs <path of the demo's art.js>
import { readFileSync, writeFileSync } from 'node:fs';
const src = readFileSync(process.argv[2], 'utf8');
const DRAW = new Function(src + '\nreturn DRAW;')();
const clean = s => s.replace(/\s*\n\s*/g, '').replace(/ class="(\w+)(?: \w+)*"/g, (_, c) => ` {${c}}`).replace(/ style="[^"]*"/g, '').replace(/ aria-hidden="true"/g, '');
let out = `// Made from the demo's drawings. Do not edit by hand.\n/// Plain elevations of machines and buildings, 160 by 110. {b}, {s}, {t} and the others stand for a style.\nconst drawings = <String, (String, String)>{\n`;
for (const [k, f] of Object.entries(DRAW)) {
  const hot = clean(f(true)), cold = clean(f(false));
  if (/'''/.test(hot)) throw new Error(k);
  out += `  '${k}': (r'''${hot}''', r'''${cold}'''),\n`;
}
writeFileSync(new URL('../lib/ui/drawings.dart', import.meta.url), out + '};\n');
console.log(Object.keys(DRAW).join(' '));
