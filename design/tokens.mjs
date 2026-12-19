// index.html の @tokens と @icons の中身を書き出す。
//   node tokens.mjs ../web/index.html
// 入れるもの:
//   1. Open Props のうち、ページが実際に使っている変数だけ(寸法・文字・角丸・動き・影)
//   2. palette.mjs が計算した色(palette.css)
//   3. 日付の7セグメント書体 DSEG7(OFL)を data: で
//   4. Lucide のアイコン(ISC)のうち、ページが ico("名前") で呼んでいるものだけ
import { readFileSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';

const file = process.argv[2];
const nm = new URL('./node_modules/', import.meta.url).pathname;
execFileSync(process.execPath, [new URL('./palette.mjs', import.meta.url).pathname], { cwd: new URL('.', import.meta.url).pathname, stdio: ['ignore', 'ignore', 'pipe'] });
let html = readFileSync(file, 'utf8');

// 1. Open Props: 最初の :where(html){…} が素の値
const op = readFileSync(nm + 'open-props/open-props.min.css', 'utf8');
const base = op.slice(op.indexOf('{') + 1, op.indexOf('}'));
const defs = new Map();
for (const m of base.matchAll(/(--[a-z0-9-]+):([^;]+)/g)) defs.set(m[1], m[2]);
const palette = readFileSync(new URL('./palette.css', import.meta.url), 'utf8');
const own = new Set([...palette.matchAll(/(--[a-z0-9-]+):/g)].map((m) => m[1]));
const body = html.replace(/\/\*@tokens\*\/[\s\S]*?\/\*@end\*\//, '');
const want = new Set(), missing = new Set();
const visit = (name) => {
  if (want.has(name) || own.has(name)) return;
  if (!defs.has(name)) { missing.add(name); return; }
  want.add(name);
  for (const m of defs.get(name).matchAll(/var\((--[a-z0-9-]+)/g)) visit(m[1]);
};
for (const m of body.matchAll(/var\((--[a-z0-9-]+)[),]/g)) visit(m[1]);
const local = new Set([...body.matchAll(/(--[a-z0-9-]+)\s*:/g)].map((m) => m[1]));
const unknown = [...missing].filter((n) => !local.has(n));
if (unknown.length) { console.error('どこにも定義のない変数:', unknown); process.exit(1); }
const opVer = JSON.parse(readFileSync(nm + 'open-props/package.json', 'utf8')).version;
const opCss = [...defs.keys()].filter((k) => want.has(k)).map((k) => `  ${k}:${defs.get(k)};`).join('\n');

// 3. DSEG7
const font = readFileSync(nm + 'dseg/fonts/DSEG7-Classic/DSEG7Classic-Bold.woff2').toString('base64');

const tokens = `/*@tokens*/
/* Open Props ${opVer}(MIT)から、使っている変数だけ */
:root{
${opCss}
}
@media (prefers-color-scheme:dark){:root:not([data-theme=light]){--shadow-color:220 40% 2%;--shadow-strength:25%}}
:root[data-theme=dark],.dark{--shadow-color:220 40% 2%;--shadow-strength:25%}
/* 色: design/palette.mjs(Leonardo で逆算、chroma.js で検算) */
:root{
${palette.trimEnd()}
}
/* 日付の書体: DSEG7 Classic Bold(OFL 1.1、keshikan) */
@font-face{font-family:"DSEG7";font-weight:700;font-display:block;src:url(data:font/woff2;base64,${font}) format("woff2")}
/*@end*/`;
html = html.replace(/\/\*@tokens\*\/[\s\S]*?\/\*@end\*\//, () => tokens);

// 4. Lucide
const names = new Set([...html.matchAll(/ico\("([a-z0-9-]+)"\)/g)].map((m) => m[1]));
for (const m of html.matchAll(/ico\(on\?"([a-z0-9-]+)":"([a-z0-9-]+)"\)/g)) { names.add(m[1]); names.add(m[2]); }
const icons = {};
for (const n of [...names].sort()) {
  const svg = readFileSync(`${nm}lucide-static/icons/${n}.svg`, 'utf8');
  icons[n] = svg.replace(/<!--[\s\S]*?-->/g, '').replace(/^[\s\S]*?<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '').replace(/\s*\n\s*/g, '').trim();
}
const luVer = JSON.parse(readFileSync(nm + 'lucide-static/package.json', 'utf8')).version;
html = html.replace(/\/\*@icons\*\/[\s\S]*?\/\*@end\*\//, () => `/*@icons*/const ICONS=${JSON.stringify(icons)};/* Lucide ${luVer}(ISC) *//*@end*/`);
writeFileSync(file, html);
console.log(`Open Props ${want.size} 個、色 ${own.size} 個、アイコン ${names.size} 個(${[...names].join(' ')})`);
