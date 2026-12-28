// Klipper opptaket sammen til én film: node klipp.mjs <klipp.json> <mappen med opptaket> <mappe>
// klipp.json: { opptak: kjøringen det kommer fra, biter: [{ fil, fra, til, fart, tekst: [norsk, engelsk] }] }. Tidene er sekunder i filen. fart over 1 er spolt, og det skrives i filmen.
// En bit uten fil er et kort med bare tekst: { sek, tekst }.
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';

const [liste, inn, ut] = process.argv.slice(2), { biter } = JSON.parse(fs.readFileSync(liste, 'utf8')), B = 1080, H = 1920, UNDER = 360, FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans';
fs.mkdirSync(ut, { recursive: true });
const ff = (...a) => execFileSync('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', ...a], { stdio: ['ignore', 'inherit', 'inherit'] });
/** Deler teksten i linjer som får plass. */
const linjer = (t, n) => { const L = ['']; for (const o of t.split(' ')) if (`${L.at(-1)} ${o}`.trim().length > n) L.push(o); else L[L.length - 1] = `${L.at(-1)} ${o}`.trim(); return L; };
let nr = 0;
const LANG = { 44: 33, 38: 44, 36: 41, 31: 54, 28: 60 }; // så mange tegn får plass på en linje
const skriv = (tekst, stor, y, farge, fet = '') => linjer(tekst, LANG[stor]).map((l, i) => { const f = `${ut}/t${nr++}.txt`; fs.writeFileSync(f, l); return `drawtext=fontfile=${FONT}${fet}.ttf:textfile=${f}:expansion=none:fontsize=${stor}:fontcolor=${farge}:x=40:y=${y + i * Math.round(stor * 1.3)}`; });
const deler = biter.map((b, i) => {
  const fil = `${ut}/del${i}.mp4`, [no, en] = b.tekst, fart = b.fart ?? 1, merke = fart > 1 ? `SPOLT ${fart} x  /  SPED UP ${fart} x` : b.merke;
  const tekst = b.fil ? [...skriv(no, 36, H + 22, 'white', '-Bold'), ...skriv(en, 31, H + 34 + 47 * linjer(no, LANG[36]).length, '0xd8d8d0'), ...(merke ? skriv(merke, 28, H + UNDER - 48, '0xffd24a', '-Bold') : [])] : [...skriv(no, 44, 700, 'white', '-Bold'), ...skriv(en, 38, 760 + 57 * linjer(no, LANG[44]).length, '0xd8d8d0')];
  const v = b.fil ? [`fps=30`, `trim=${b.fra}:${b.til}`, `setpts=(PTS-STARTPTS)/${fart}`, 'fps=30', `scale=${B}:${H}`, `pad=${B}:${H + UNDER}:0:0:0x1b1b17`, ...tekst] : tekst;
  ff(...(b.fil ? ['-i', `${inn}/${b.fil}`] : ['-f', 'lavfi', '-i', `color=0x1b1b17:s=${B}x${H + UNDER}:r=30:d=${b.sek}`]), '-vf', [...v, 'format=yuv420p'].join(','), '-an', '-c:v', 'libx264', '-crf', '19', '-preset', 'medium', '-r', '30', fil);
  return fil;
});
fs.writeFileSync(`${ut}/deler.txt`, deler.map(d => `file '${d.split('/').pop()}'`).join('\n'));
ff('-f', 'concat', '-safe', '0', '-i', `${ut}/deler.txt`, '-c', 'copy', '-movflags', '+faststart', `${ut}/film.mp4`);
console.log(execFileSync('ffprobe', ['-v', 'error', '-show_entries', 'format=duration,size:stream=width,height,codec_name', '-of', 'default=nw=1', `${ut}/film.mp4`]).toString());
for (const f of fs.readdirSync(ut)) if (/^(t\d+\.txt|del\d+\.mp4|deler\.txt)$/.test(f)) fs.rmSync(`${ut}/${f}`);
