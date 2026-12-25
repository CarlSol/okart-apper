// Slår opp alle navn fra Garmin som filene i source/ bruker, i lagrede sider fra Garmin. Sidene ligger ikke i dette prosjektet, for de er Garmins.
// node garmin/prov/navn.mjs <mappe med lagrede sider (.html)>
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url'; import { last } from './monkeyc.mjs';
const mappe = process.argv[2]; if (!mappe) throw new Error('Skriv hvor de lagrede sidene ligger.');
const kilde = fileURLToPath(new URL('../source/', import.meta.url)), { garmin } = last(fs.readdirSync(kilde).filter(f => f.endsWith('.mc')).map(f => path.join(kilde, f)));
const sider = fs.readdirSync(mappe).filter(f => f.endsWith('.html')).map(f => [f, fs.readFileSync(path.join(mappe, f), 'utf8').replace(/<(script|style)\b[^]*?<\/\1>/g, '').replace(/<\/(td|th|li|p|div|h\d|dt|dd)>/g, ' ').replace(/<[^>]+>/g, '')]); let mangler = 0;
for (const n of garmin) { const leter = new RegExp(n.startsWith('.') ? `[\\w)\\]]\\${n.slice(0, -1).replace('(', '\\(')}` : `\\b${n.replace('Lang.Void', 'as Void').replace('Position.QUALITY', '(Position\\.)?QUALITY').replace('.', '\\.')}\\b`), funnet = sider.filter(([, t]) => leter.test(t)).map(q => q[0]); if (!funnet.length) mangler++; console.log(`${funnet.length ? 'funnet ' : 'MANGLER'} ${n.padEnd(26)} ${funnet.slice(0, 3).join(', ')}${funnet.length > 3 ? ` og ${funnet.length - 3} til` : ''}`); }
console.log(`${garmin.length} navn, ${mangler} mangler`);
