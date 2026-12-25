// Prøver måleappen i emulator, utenfra, slik en løper bruker den: trykker på «Start måling», slår av skjermen, og ser på svaret etterpå. Appen vet ikke at den blir prøvd, så ingenting er lettere for den enn på en telefon.
// node android/prov/maal.mjs <apk> <mappe til rapporten> <minutter> <hvile: ja eller nei>
// Med hvile «ja» tvinges telefonen i dyp hvile (Doze) etter ett minutt, og holdes der.
import fs from 'node:fs'; import path from 'node:path'; import { execFile, execFileSync } from 'node:child_process'; import { setTimeout as vent } from 'node:timers/promises';
const [apk, ut, min, hvile] = process.argv.slice(2), MIN = Number(min); if (!apk || !ut || !(MIN >= 5 && MIN <= 240) || !['ja', 'nei'].includes(hvile)) throw new Error('Bruk: maal.mjs <apk> <mappe> <minutter, 5 til 240> <ja eller nei>');
const ID = `${/^okart\.id=(.+)$/m.exec(fs.readFileSync(new URL('../gradle.properties', import.meta.url), 'utf8'))[1].trim()}.maaling`, SKJERM = `${ID}/no.stromberg.okart.maal.MaalActivity`, FILER = `/data/data/${ID}/files`, HVERT = Math.round(MIN * 60 / 12), HULL = 12;
fs.mkdirSync(ut, { recursive: true });
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 60_000 }), sh = (...a) => adb('shell', ...a).toString().trim(), prov = (...a) => { try { return sh(...a); } catch (e) { console.log(`  (${a.join(' ')}: ${String(e.stderr || e.message).trim().slice(0, 160)})`); return ''; } };
const si = s => console.log(`${new Date().toISOString().slice(11, 19)} ${s}`), bilde = navn => fs.writeFileSync(path.join(ut, `${navn}.png`), adb('exec-out', 'screencap', '-p')), dump = (navn, ...a) => fs.writeFileSync(path.join(ut, `${navn}.txt`), prov(...a));

/** Knappene og tekstene på skjermen, med midten av hver. */
function skjerm() { prov('uiautomator', 'dump', '/sdcard/skjerm.xml'); return [...prov('cat', '/sdcard/skjerm.xml').matchAll(/<node [^>]*?text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/g)].map(([, tekst, a, b, c, d]) => ({ tekst: tekst.replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n)), x: (+a + +c) >> 1, y: (+b + +d) >> 1 })); }
async function trykk(tekst, velg = l => l[0]) { for (let i = 0; i < 8; i++) { const treff = skjerm().filter(q => q.tekst === tekst); if (treff.length) { const { x, y } = velg(treff); sh('input', 'tap', String(x), String(y)); si(`trykket «${tekst}»`); await vent(1500); return; } await vent(1500); } bilde('fant-ikke'); throw new Error(`Fant ikke «${tekst}» på skjermen. Se fant-ikke.png.`); }
const rull = ned => sh('input', 'swipe', '540', ned ? '1500' : '700', '540', ned ? '500' : '1700', '400');
/** Hvor langt appen er kommet: «gaar», «ferdig» og så videre. */
const fase = () => prov('cat', `${FILER}/tilstand.txt`).split(' ')[0];

// ---------- gjør klar ----------
for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } } await vent(3000); // en ny emulator kan si nei de første sekundene
 adb('wait-for-device'); const versjon = `${sh('getprop', 'ro.build.version.release')} (${sh('getprop', 'ro.build.id')}), nivå ${sh('getprop', 'ro.build.version.sdk')}`; si(`Android ${versjon}, ${MIN} minutter, dyp hvile: ${hvile}`);
prov('settings', 'put', 'global', 'stay_on_while_plugged_in', '0'); prov('settings', 'put', 'system', 'screen_off_timeout', '600000'); prov('cmd', 'location', 'set-location-enabled', 'true'); sh('dumpsys', 'battery', 'unplug'); prov('cmd', 'media_session', 'volume', '--stream', '3', '--set', '12');
if (+sh('getprop', 'ro.build.version.sdk') >= 37) prov('cmd', 'audio', 'set-enable-hardening', 'throw'); // stum lyd fra bakgrunnen blir en feil vi ser
adb('install', '-r', '-g', apk); adb('logcat', '-c');

// GPS: en tur midt i Atlanterhavet, 2,5 meter i sekundet rett nordover
let lat = 10, feil = 0, sendt = 0; const gaa = setInterval(() => { lat += 2.5 / 111_320; sendt++; execFile('adb', ['-s', 'emulator-5554', 'emu', 'geo', 'fix', '-30.0', lat.toFixed(7), '10', '12', '5'], { timeout: 5000 }, e => { if (e) feil++; }); }, 1000);
let ok = false; try {
  // ---------- målingen ----------
  sh('am', 'start', '-W', '-n', SKJERM, '--ei', 'minutter', String(MIN), '--ei', 'hvert', String(HVERT)); await vent(3000); bilde('1-start'); await trykk('Start måling');
  for (let i = 0; i < 4 && !fase(); i++) { await vent(4000); if (!fase() && skjerm().some(q => q.tekst === 'Start måling')) await trykk('Start måling'); } // like etter oppstart kan et systemvindu ligge oppå og ta det første trykket
  for (let i = 0; fase() !== 'gaar'; i++) { if (i > 60) { bilde('leter'); throw new Error(`Målingen kom ikke i gang. Fase: «${fase()}». Se leter.png.`); } await vent(2000); }
  await vent(2000); bilde('2-underveis'); sh('input', 'keyevent', '223'); await vent(3000); si(`skjermen: ${prov('dumpsys', 'power').match(/mWakefulness=\w+/)?.[0]}`);
  const start = Date.now(); let tvunget = hvile === 'nei', midt = false; while (fase() === 'gaar') {
    const gaatt = (Date.now() - start) / 60_000; if (gaatt > MIN + 5) throw new Error('Målingen ble aldri ferdig.');
    if (!tvunget && gaatt > 1) { tvunget = true; si(`dyp hvile: ${prov('dumpsys', 'deviceidle', 'force-idle', 'deep')}`); }
    if (!midt && gaatt > MIN / 2) { midt = true; si('halvveis'); dump('halvveis-prosesser', 'dumpsys', 'activity', 'processes', ID); dump('halvveis-posisjon', 'dumpsys', 'location'); dump('halvveis-hvile', 'dumpsys', 'deviceidle'); }
    await vent(10_000);
  }
  si(`fase: «${fase()}»`); await vent(5000);
  // ---------- svaret ----------
  prov('dumpsys', 'deviceidle', 'unforce'); sh('input', 'keyevent', '224'); await vent(1500); prov('wm', 'dismiss-keyguard'); await vent(3000); bilde('3-ferdig');
  if (skjerm().some(q => q.tekst === 'Alle')) { await trykk('Alle'); rull(true); await vent(1500); await trykk('Alle', l => l.at(-1)); } await vent(2000); bilde('4-svar'); rull(true); await vent(1000); bilde('5-svar'); rull(true); await vent(1000); bilde('6-svar');
  adb('pull', `/storage/emulated/0/Android/data/${ID}/files/.`, ut);
  // Mørk skjerm og stor skrift
  prov('cmd', 'uimode', 'night', 'yes'); prov('settings', 'put', 'system', 'font_scale', '1.5'); sh('am', 'force-stop', ID); sh('am', 'start', '-W', '-n', SKJERM); await vent(3000); bilde('7-stor-og-mork');

  const t = JSON.parse(fs.readFileSync(path.join(ut, 'tall.json'), 'utf8')), lydfeil = prov('dumpsys', 'audio').split('\n').filter(l => /AudioHardening/.test(l) && l.includes(ID));
  const krav = [['svaret er ja', t.svar === 'JA', `${t.svar}: ${t.hvorfor}`], ['målingen gikk helt ut', t.varte >= MIN * 60, `${t.varte} s`], ['skjermen var av', t.skjermAv > MIN * 60 * .8, `${t.skjermAv} s`], [`appen sto aldri stille over ${HULL} s`, t.lengsteApp <= HULL, `lengst ${t.lengsteApp} s`], [`ingen hull i GPS-en over ${HULL} s`, t.lengsteGps <= HULL, `lengst ${t.lengsteGps} s, ${t.punkter} punkter`], ['alle signalene ble spilt', t.spilt === t.signaler && t.signaler === 12, `${t.spilt} av ${t.signaler}, mest forsinket ${t.senest} s`], ['Android stoppet ingen lyd', !lydfeil.length, lydfeil[0]?.trim() || 'ingen'], ...(hvile === 'ja' ? [['telefonen var i dyp hvile', t.dypHvile > MIN * 60 * .7, `${t.dypHvile} s`]] : [])];
  ok = krav.every(k => k[1]); const side = `Nettsiden i bakgrunnen: ${Math.max(t.sideA, t.sideB)} av ${t.sideSendt} punkter (JavaScript ${t.sideA}, fast kanal ${t.sideB}, fram til prosessen ${t.sideFramme}). ${t.sideStoppet === null ? 'Den stoppet aldri.' : `Den stoppet ${t.sideStoppet} s etter at skjermen ble slått av.`}${t.sideFrosset ? ' Den sa selv fra om at den ble frosset.' : ''} Ristet ${t.ristet} av ${t.signaler}.`;
  const tekst = `### Android ${versjon}, ${MIN} minutter, dyp hvile: ${hvile}\n\n| | Krav | Målt |\n|---|---|---|\n${krav.map(([k, b, m]) => `| ${b ? 'ja' : '**NEI**'} | ${k} | ${m} |`).join('\n')}\n\n${side}\n`; console.log(tekst); fs.writeFileSync(path.join(ut, 'resultat.md'), tekst); if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tekst}\n`);
} finally {
  clearInterval(gaa); si(`GPS-punkter sendt til emulatoren: ${sendt}, feil: ${feil}`); dump('rist', 'dumpsys', 'vibrator_manager'); dump('lyd', 'dumpsys', 'audio'); for (const f of ['tilstand', 'tjeneste', 'side']) if (!fs.existsSync(path.join(ut, `${f}.txt`))) dump(f, 'cat', `${FILER}/${f}.txt`);
  try { fs.writeFileSync(path.join(ut, 'logcat.txt'), adb('logcat', '-d', '-v', 'time').toString().split('\n').filter(l => /okart|AndroidRuntime|AudioHardening|chromium|ActivityManager.*(kill|freez)/i.test(l)).slice(-4000).join('\n')); } catch (e) { console.log(`logcat: ${e.message}`); }
}
process.exit(ok ? 0 : 1);
