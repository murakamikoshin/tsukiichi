// 色を「感覚」ではなく計算で決める。Leonardo(Adobe)で、目標のコントラスト比から色を逆算し、chroma.js で検算する。
//   node palette.mjs        → palette.json / palette.css / Palette.swift を書き出す
// 役割:
//   地と文字(neutral)   … ライトは白、ダークは黒。文字・線・面は、地に対する比で決める
//   表紙の色(cover ×6)  … 布張りのアルバムの表紙。白文字が 7:1 で読める濃さにそろえる(テーマで変えない)
//   日付(stamp/today)   … オレンジは「日付」にだけ使う。写真の上の焼き込みと、「今日」の印
import { Theme, Color, BackgroundColor } from '@adobe/leonardo-contrast-colors';
import chroma from 'chroma-js';
import { writeFileSync } from 'node:fs';

const KEYS = {
  neutral: '#6f7378',          // 色味のないグレー(クリーム系にしない)
  orange: '#ff6a00',           // フィルムカメラの日付の色
  red: '#d92d20',
  covers: { green: '#2f6b4f', navy: '#2b4a8b', wine: '#9b2c3f', ochre: '#b5831e', slate: '#4f7285', sumi: '#4a4a4f' },
};
const COVER_NAMES = { green: '深緑', navy: '紺', wine: 'えんじ', ochre: '黄土', slate: '灰青', sumi: '墨' };

function theme(lightness) {
  const neutral = new BackgroundColor({ name: 'n', colorKeys: [KEYS.neutral], colorSpace: 'OKLCH',
    ratios: lightness > 50
      ? { surface: 1.08, line: 1.28, border: 3.1, mute: 5.4, ink: 16 }
      : { surface: 1.24, line: 1.55, border: 3.1, mute: 6.2, ink: 16 } });
  const orange = new Color({ name: 'o', colorKeys: [KEYS.orange], colorSpace: 'OKLCH', ratios: lightness > 50 ? { today: 3.2, todayText: 4.6 } : { today: 7.5, todayText: 7.5 } });
  const red = new Color({ name: 'r', colorKeys: [KEYS.red], colorSpace: 'OKLCH', ratios: { bad: 4.6 } });
  const covers = Object.entries(KEYS.covers).map(([k, v]) =>
    new Color({ name: k, colorKeys: [v], colorSpace: 'OKLCH', ratios: lightness > 50 ? { [`${k}Wash`]: 1.14, [`${k}Text`]: 4.6 } : { [`${k}Wash`]: 1.3, [`${k}Text`]: 6.5 } }));
  const t = new Theme({ colors: [neutral, orange, red, ...covers], backgroundColor: neutral, lightness, output: 'HEX' });
  const flat = {};
  for (const c of t.contrastColors) {
    if (c.background) { flat.bg = c.background; continue; }
    for (const v of c.values) flat[v.name] = v.value;
  }
  return flat;
}

// 表紙: 白に対して 7:1。テーマに関係なく同じ色
function covers() {
  const white = new BackgroundColor({ name: 'w', colorKeys: ['#ffffff'], ratios: [1] });
  const cs = Object.entries(KEYS.covers).map(([k, v]) => new Color({ name: k, colorKeys: [v], colorSpace: 'OKLCH', ratios: { [k]: 7.3 } }));
  const t = new Theme({ colors: [white, ...cs], backgroundColor: white, lightness: 100, output: 'HEX' });
  const flat = {};
  for (const c of t.contrastColors) if (!c.background) for (const v of c.values) flat[v.name] = v.value;
  delete flat.w100; for (const k of Object.keys(flat)) if (!(k in KEYS.covers)) delete flat[k];
  return flat;
}

const light = theme(100), dark = theme(0), cover = covers();
const stamp = '#ff8a1f';   // 写真の上の日付。写真の明るさに関係なく同じ色で焼き込む

// 検算(chroma.js)。足りなければここで止める
const need = [];
const chk = (name, fg, bg, min) => { const r = chroma.contrast(fg, bg); need.push({ name, fg, bg, ratio: +r.toFixed(2), min, ok: r >= min }); };
for (const [mode, t] of [['light', light], ['dark', dark]]) {
  chk(`${mode} 文字/地`, t.ink, t.bg, 7); chk(`${mode} 控えの文字/地`, t.mute, t.bg, 4.5); chk(`${mode} 控えの文字/面`, t.mute, t.surface, 4.5);
  chk(`${mode} 入力欄の枠/地`, t.border, t.bg, 3); chk(`${mode} 今日の文字/地`, t.todayText, t.bg, 4.5); chk(`${mode} 削除の文字/地`, t.bad, t.bg, 4.5);
  chk(`${mode} 地/文字のボタン`, t.bg, t.ink, 7);
  for (const k of Object.keys(KEYS.covers)) chk(`${mode} ${k} の文字/地`, t[`${k}Text`], t.bg, 4.5);
}
for (const [k, v] of Object.entries(cover)) { chk(`表紙 ${k} 白文字`, '#ffffff', v, 7); chk(`表紙 ${k} 上の白ボタンの文字`, v, '#ffffff', 7); }
const bad = need.filter((n) => !n.ok);
console.table(need.map(({ name, ratio, min, ok }) => ({ name, ratio, min, ok })));
if (bad.length) { console.error('コントラストが足りない:', bad); process.exit(1); }

const roles = ['bg', 'surface', 'line', 'border', 'mute', 'ink', 'today', 'todayText', 'bad', ...Object.keys(KEYS.covers).flatMap((k) => [`${k}Wash`, `${k}Text`])];
const kebab = (s) => s.replace(/[A-Z]/g, (m) => '-' + m.toLowerCase());
const css = [
  ...roles.map((r) => `  --${kebab(r)}:light-dark(${light[r]},${dark[r]});`),
  ...Object.entries(cover).map(([k, v]) => `  --cover-${k}:${v};`),
  `  --stamp:${stamp};`,
].join('\n');
writeFileSync('palette.css', css + '\n');
writeFileSync('palette.json', JSON.stringify({ light, dark, cover, coverNames: COVER_NAMES, stamp, checks: need }, null, 1));
const hx = (h) => '0x' + h.slice(1).toUpperCase();
const swiftRoles = ['bg', 'surface', 'line', 'border', 'mute', 'ink', 'today', 'todayText', 'bad'];
writeFileSync('Palette.swift', `// design/palette.mjs が書き出す。手で直さない(色を変えるときは KEYS を直して node palette.mjs、できたものを App/Tsukiichi/ に置く)
import SwiftUI
import UIKit

enum Palette {
${swiftRoles.map((r) => `    static let ${r} = Theme.dyn(${hx(light[r])}, ${hx(dark[r])})`).join('\n')}
    /// 写真の上の日付。オレンジは日付にだけ使う
    static let stamp = Color(UIColor(hex: ${hx(stamp)}))

    /// 表紙の色。白文字が 7:1 以上で読める濃さにそろえてある
    struct Cover: Identifiable {
        let id: String
        let name: String
        let color: Color
        /// 写真のない枠の地の色
        let wash: Color
    }
    static let covers: [Cover] = [
${Object.entries(cover).map(([k, v]) => `        Cover(id: "${k}", name: "${COVER_NAMES[k]}", color: Color(UIColor(hex: ${hx(v)})), wash: Theme.dyn(${hx(light[k + 'Wash'])}, ${hx(dark[k + 'Wash'])})),`).join('\n')}
    ]
    static func cover(_ id: String) -> Cover { covers.first(where: { $0.id == id }) ?? covers[0] }
}
`);
console.log(css);
