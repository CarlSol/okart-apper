// Synes varselet på låst skjerm mens løpet og turen går? Prøvd med telefonens egne innstillinger, og med dem som skjuler varsler på låst skjerm.
// Først den gamle appen, så den nye lagt over, som når en telefon får en oppdatering. Til slutt med varslene slått av.
// node android/prov/last.mjs <gammel okart-prove.apk> <ny okart-prove.apk> <mappe til resultatet>      De to må være signert med samme nøkkel.
import fs from 'node:fs';
import { execFile, execFileSync } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';

const [gammel, ny, ut] = process.argv.slice(2), ID = 'no.stromberg.okart.prove', KODE = 'no.stromberg.okart.app', VAAR = 'https://omap.stromberg.no';
const ORD = JSON.parse(fs.readFileSync(new URL('../../felles/tekster/nb.json', import.meta.url), 'utf8')), LOP = JSON.parse(fs.readFileSync(new URL('../../felles/spor/lop.json', import.meta.url), 'utf8')).lop;
let navn = 'gammel'; fs.mkdirSync(ut, { recursive: true });
setTimeout(() => { console.log('Stoppet etter 25 minutter'); process.exit(1); }, 25 * 60_000).unref();
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 90_000 }), prov = k => { try { return adb('shell', k).toString().trim(); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = t => console.log(`${new Date().toISOString().slice(11, 19)} ${t}`), bilde = n => fs.writeFileSync(`${ut}/${navn}-${n}.png`, adb('exec-out', 'screencap', '-p'));
const skjerm = () => { prov('rm -f /sdcard/s.xml; uiautomator dump /sdcard/s.xml'); return [...prov('cat /sdcard/s.xml').matchAll(/<node [^>]*?text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/g)].map(([, tekst, a, b, c, d]) => ({ tekst, x: (+a + +c) >> 1, y: (+b + +d) >> 1 })); };
async function trykk(ord) { for (let i = 0; i < 8; i++) { const q = skjerm().find(v => ord.includes(v.tekst)); if (q) { prov(`input tap ${q.x} ${q.y}`); await vent(2000); return true; } await vent(1000); } return false; }
async function til(hva, f, sek = 40) { for (let i = 0; i < sek * 2; i++) { const v = await f(); if (v) return v; await vent(500); } throw new Error(`Ventet på: ${hva}`); }
async function js(kode) {
  const nr = prov(`pidof ${ID}`).split(' ')[0]; if (!nr) throw new Error('appen kjører ikke'); adb('forward', 'tcp:9333', `localabstract:webview_devtools_remote_${nr}`);
  const side = (await (await fetch('http://127.0.0.1:9333/json', { signal: AbortSignal.timeout(8000) })).json()).find(s => s.type === 'page'), ws = new WebSocket(side.webSocketDebuggerUrl); await new Promise((ja, nei) => { ws.onopen = ja; ws.onerror = nei; setTimeout(() => nei(new Error('får ikke kontakt med siden')), 8000); });
  try { return await new Promise((ja, nei) => { ws.onmessage = ({ data }) => ja(JSON.parse(data).result?.result?.value); setTimeout(() => nei(new Error('siden svarer ikke')), 15_000); ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: kode, awaitPromise: true, returnByValue: true } })); }); } finally { ws.close(); }
}
const jsEller = k => js(k).catch(() => null);
let nr = 0, staar = true;
setInterval(() => { const p = LOP[0].punkter, [, lon, lat] = p[Math.min(nr, p.length - 1)]; if (!staar) nr++; execFile('adb', ['-s', 'emulator-5554', 'emu', 'geo', 'fix', String(lon), String(lat), '10', '12'], { timeout: 5000 }, () => {}); }, 1000).unref();

const VALG = ['lock_screen_show_notifications', 'lock_screen_show_silent_notifications', 'lock_screen_notification_minimalism', 'lock_screen_show_only_unseen_notifications', 'lock_screen_allow_private_notifications'], maalt = [];
const las = async () => { prov('settings put global stay_on_while_plugged_in 0; input keyevent 223'); await vent(4000); prov('settings put global stay_on_while_plugged_in 7; input keyevent 224'); await vent(3000); }; // tent til neste gang, ellers slukker den mens vi leser
async function se(hva, tittel, hvilket) {
  await las(); bilde(`${hvilket === 'løp' ? 'lop' : 'tur'}-${maalt.length + 1}`); let alt = [];
  const teller = `${ID}:${hvilket === 'løp' ? 'lop' : 'logg'}`; prov(`kill -STOP $(pidof ${teller})`); await vent(700); // tiden i varselet endres hvert sekund, og verktøyet leser bare en skjerm som står stille. Varselet er Android sitt, og blir stående
  for (let i = 0; i < 4 && !alt.some(t => t.includes(tittel)); i++) { if (i) await vent(1000); const n = skjerm().map(q => q.tekst).filter(Boolean); if (n.length) alt = n; }
  prov(`kill -CONT $(pidof ${teller})`);
  const last = /mShowingLockscreen=true|isKeyguardShowing=true|showing=true/i.test(prov('dumpsys window policy; dumpsys window | grep -i keyguard')), synes = alt.some(t => t.includes(tittel)); maalt.push([`${navn}, ${hvilket}`, hva, last, synes, alt.length]); si(`${navn} ${hvilket}: ${hva}: låst ${last}, varselet synes ${synes}, ${alt.length} tekster lest`); return synes;
}
/** Kanalene brukeren ser. Android lar en slettet kanal stå i sin egen liste, merket som slettet. */
const kanaler = () => [...new Set(prov(`dumpsys notification | grep -A12 "AppSettings: ${ID} "`).split('\n').filter(l => /mId='(lop|tur|post)/.test(l) && !/mDeleted=true/.test(l)).map(l => `${/mId='([^']+)'/.exec(l)[1]} ${/mImportance=(\d)/.exec(l)[1]}`))];
/** Telefonens egne innstillinger to ganger på rad, for varsler som er sett, kan også skjules. For den nye også hver innstilling som skjuler. */
async function alle(tittel, hvilket) {
  await se('standard', tittel, hvilket); await se('standard, andre gang', tittel, hvilket);
  if (navn === 'ny') for (const [k, v] of [['lock_screen_show_silent_notifications', 0], ['lock_screen_notification_minimalism', 1], ['lock_screen_show_only_unseen_notifications', 1], ['lock_screen_allow_private_notifications', 0]]) { const før = prov(`settings get secure ${k}`); prov(`settings put secure ${k} ${v}`); await vent(1500); await se(`${k}=${v}`, tittel, hvilket); prov(før === 'null' ? `settings delete secure ${k}` : `settings put secure ${k} ${før}`); }
}
/** Et løp og en tur med appen som ligger der nå. */
async function begge() {
  prov('input keyevent 224; wm dismiss-keyguard'); await vent(1500); prov(`rm -rf /data/data/${ID}/files/lop /data/data/${ID}/files/tur`);
  prov(`am start -W -n ${ID}/${KODE}.Proveloype`); await til('prøveløypa er åpen', () => jsEller('document.documentElement.dataset.klar'), 90);
  await js(`document.querySelector('#lov').click()`).catch(() => {}); await vent(2500); if (navn === 'gammel') { await trykk(['While using the app', 'Only while using the app']); await vent(1500); if (NIVAA >= 33) await trykk(['Allow', 'ALLOW']); }
  await til('Start kan trykkes', () => jsEller(`!document.querySelector('#start').hidden && !document.querySelector('#start').disabled`), 60); await js(`document.querySelector('#start').click()`); await til('løpet går', () => jsEller(`document.title === 'går'`)); await vent(3000);
  await alle(ORD.varsel_tittel, 'løp'); si(`kanaler: ${kanaler().join(', ')}`);
  prov(`am force-stop ${ID}`); prov('input keyevent 224; wm dismiss-keyguard'); await vent(2000); prov(`rm -rf /data/data/${ID}/files/lop`); prov(`am start -W -n ${ID}/${KODE}.Skall`); await vent(6000);
  await js(`setTimeout(() => { location.href = '${VAAR}/vis?prove=samle'; }, 50); 1`); await til('synfaringen er åpen', () => jsEller('document.documentElement.dataset.klar'), 60); await vent(3000); staar = false; await js(`document.querySelector('#start').click()`); await til('turen går', () => jsEller(`document.title === 'går'`)); await vent(3000);
  await alle(ORD.tur_tittel, 'samle inn'); const k = kanaler(); si(`kanaler: ${k.join(', ')}`); staar = true; prov(`am force-stop ${ID}`); return k;
}
const krav = [], skal = (hva, ok, m = '') => { krav.push([hva, ok, m]); si(`${ok ? 'ja ' : 'NEI'} ${hva}: ${m}`); };
for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } }
await vent(3000); adb('wait-for-device'); const versjon = `Android ${prov('getprop ro.build.version.release')} (${prov('getprop ro.build.version.sdk')})`; si(versjon);
prov('locksettings set-disabled false'); prov('settings put global stay_on_while_plugged_in 0'); prov('cmd location set-location-enabled true'); const NIVAA = Number(prov('getprop ro.build.version.sdk')); prov(`pm uninstall ${ID}`); adb('install', '-r', gammel);
for (let i = 0; i < 60 && !/1 received/.test(prov('ping -c 1 -W 2 omap.stromberg.no')); i++) await vent(2000);
si(`fra før: ${VALG.map(v => `${v}=${prov(`settings get secure ${v}`)}`).join(', ')}`);
try {
  const før = await begge(); skal('den gamle appen har de stille kanalene', før.includes('lop 2') && før.includes('tur 2'), før.join(', '));
  const skjult = maalt.filter(m => m[0].startsWith('gammel')); skal('det gamle varselet synes ikke, og låseskjermen ble lest', skjult.length === 4 && skjult.every(m => m[2] && !m[3] && m[4] > 0), skjult.map(m => m[4]).join(', '));
  navn = 'ny'; adb('install', '-r', ny); const etter = await begge();
  skal('etter oppdateringen er de gamle kanalene borte, og de nye synlige', etter.includes('lop_synlig 3') && etter.includes('tur_synlig 3') && !etter.some(k => /^(lop|tur) /.test(k)), etter.join(', '));
  const synlig = maalt.filter(m => m[0].startsWith('ny')); skal('det nye varselet synes på låst skjerm, også med innstillingene som skjuler', synlig.length === 12 && synlig.every(m => m[2] && m[3]), `${synlig.filter(m => m[3]).length} av ${synlig.length}`);
  const lyd = prov(`dumpsys notification | grep -A40 "AppSettings: ${ID}" | grep "_synlig"`).split('\n').filter(Boolean); skal('de nye kanalene har hverken lyd eller risting', lyd.length >= 2 && lyd.every(l => /mSound=null/.test(l) && /mVibrationEnabled=false/.test(l)), lyd.length);
  if (NIVAA >= 33) { // løperen har sagt nei til varsler
    prov(`pm revoke ${ID} android.permission.POST_NOTIFICATIONS`); prov('input keyevent 224; wm dismiss-keyguard'); prov(`am start -W -n ${ID}/${KODE}.Proveloype`); await til('prøveløypa er åpen', () => jsEller('document.documentElement.dataset.klar'), 60);
    const svar = await js(`new Promise(ok => { const gammel = okartApp.onmessage; okartApp.onmessage = e => { const d = JSON.parse(e.data); if (d.id === 990001) { okartApp.onmessage = gammel; ok(d.data.varsler); } else gammel?.(e); }; okartApp.postMessage(JSON.stringify({ v: 1, id: 990001, hva: 'lop.klar', data: {} })); })`);
    skal('siden får vite at varsler er av', ['nei', 'aldri', 'ikke-spurt'].includes(svar), svar);
  }
} catch (e) { skal('alt gikk', false, e.message); try { bilde('feil'); } catch { /* emulatoren svarer ikke */ } }
const tekst = [`## ${versjon}`, '', '| Hva | Innstilling | Låst | Varselet synes | Tekster lest |', '|---|---|---|---|---|', ...maalt.map(m => `| ${m[0]} | ${m[1]} | ${m[2] ? 'ja' : 'nei'} | ${m[3] ? 'ja' : '**nei**'} | ${m[4]} |`), '', ...krav.map(k => `- ${k[1] ? 'ja' : '**NEI**'} ${k[0]}${k[2] === '' ? '' : `: ${k[2]}`}`), ''].join('\n');
fs.writeFileSync(`${ut}/resultat.md`, `${tekst}\n`); if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tekst}\n`);
process.exit(krav.every(k => k[1]) ? 0 : 1);
