// Gjør fasiten og utsnittene om til filer enhetsprøvene kan bygges med. Kalles av bygg.mjs --test.
import fs from 'node:fs'; import { les } from './tjener.mjs';
const json = f => JSON.parse(fs.readFileSync(new URL(f, import.meta.url), 'utf8')), HVA = { post: 1, 'mål': 2, annen: 3, hull: 4 };
export function lag(mappe) {
  const F = json('../../felles/fasit/fasit.json'), regler = json('../../felles/fasit/regler.json'), G = [-300000000, 450000000, 5000, 788, 0, 0.01, 0, 5000, 0, -1111, 0, 0.002], { loype } = les(); fs.rmSync(mappe, { recursive: true, force: true }); fs.mkdirSync(mappe, { recursive: true });
  const alle = [...F.lop, ...F.medtrykk].map(({ loype: l, r = regler, punkter, svar, trykk = [] }) => ({ d: { v: 1, id: 'prove', u: 1, navn: 'Prøve', rekke: l.rekke, g: G, p: l.p, r }, t: punkter.flat(), s: svar.map(([ms, h, i]) => [ms, HVA[h], i]), k: trykk.map(([ms, h, i]) => [ms, h === 'hopp' ? 1 : 0, i]) }));
  alle.forEach((l, i) => fs.writeFileSync(`${mappe}/l${i}.json`, JSON.stringify(l))); fs.writeFileSync(`${mappe}/loype.json`, JSON.stringify(loype)); fs.copyFileSync(new URL('./utsnitt.json', import.meta.url), `${mappe}/utsnitt.json`);
  fs.writeFileSync(`${mappe}/fasit.xml`, `<resources>\n${[...alle.map((_, i) => `l${i}`), 'loype', 'utsnitt'].map(n => `<jsonData id="${n}" filename="${n}.json"/>`).join('\n')}\n</resources>\n`);
  fs.writeFileSync(`${mappe}/Fasit.mc`, `import Toybox.Lang;\n\nmodule Fasit {\n    const LOP = [${alle.map((_, i) => `Rez.JsonData.l${i}`).join(', ')}] as Array<ResourceId>;\n}\n`);
}
