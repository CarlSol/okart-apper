// Synes varselet på låst skjerm mens løpet og turen går? Prøvd med telefonens egne innstillinger, og med dem som skjuler varsler på låst skjerm.
// node android/prov/last.mjs <okart-prove.apk> <mappe til resultatet> [navn på utgaven]      Uten «må synes» i miljøet (MAA=1) skrives bare det som ble målt.
import fs from 'node:fs';
import { execFile, execFileSync } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';

const [app, ut, navn = 'ny'] = process.argv.slice(2), ID = 'no.stromberg.okart.prove', KODE = 'no.stromberg.okart.app', VAAR = 'https://omap.stromberg.no';
const ORD = JSON.parse(fs.readFileSync(new URL('../../felles/tekster/nb.json', import.meta.url), 'utf8')), LOP = JSON.parse(fs.readFileSync(new URL('../../felles/spor/lop.json', import.meta.url), 'utf8')).lop;
fs.mkdirSync(ut, { recursive: true });
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 90_000 }), prov = k => { try { return adb('shell', k).toString().trim(); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = t => console.log(`${new Date().toISOString().slice(11, 19)} ${t}`), bilde = n => fs.writeFileSync(`${ut}/${navn}-${n}.png`, adb('exec-out', 'screencap', '-p'));
const skjerm = () => { prov('rm -f /sdcard/s.xml; uiautomator dump /sdcard/s.xml'); return [...prov('cat /sdcard/s.xml').matchAll(/<node [^>]*?text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/g)].map(([, tekst, a, b, c, d]) => ({ tekst, x: (+a + +c) >> 1, y: (+b + +d) >> 1 })); };
async function trykk(ord) { for (let i = 0; i < 8; i++) { const q = skjerm().find(v => ord.includes(v.tekst)); if (q) { prov(`input tap ${q.x} ${q.y}`); await vent(2000); return true; } await vent(1000); } return false; }
async function til(hva, f, sek = 40) { for (let i = 0; i < sek * 2; i++) { const v = await f(); if (v) return v; await vent(500); } throw new Error(`Ventet på: ${hva}`); }
async function js(kode) {
  const nr = prov(`pidof ${ID}`).split(' ')[0]; adb('forward', 'tcp:9333', `localabstract:webview_devtools_remote_${nr}`);
  const side = (await (await fetch('http://127.0.0.1:9333/json')).json()).find(s => s.type === 'page'), ws = new WebSocket(side.webSocketDebuggerUrl); await new Promise((ja, nei) => { ws.onopen = ja; ws.onerror = nei; });
  try { return await new Promise((ja, nei) => { ws.onmessage = ({ data }) => ja(JSON.parse(data).result?.result?.value); setTimeout(() => nei(new Error('siden svarer ikke')), 15_000); ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: kode, awaitPromise: true, returnByValue: true } })); }); } finally { ws.close(); }
}
const jsEller = k => js(k).catch(() => null);
let nr = 0, staar = true;
setInterval(() => { const p = LOP[0].punkter, [, lon, lat] = p[Math.min(nr, p.length - 1)]; if (!staar) nr++; execFile('adb', ['-s', 'emulator-5554', 'emu', 'geo', 'fix', String(lon), String(lat), '10', '12'], { timeout: 5000 }, () => {}); }, 1000).unref();

const VALG = ['lock_screen_show_notifications', 'lock_screen_show_silent_notifications', 'lock_screen_notification_minimalism', 'lock_screen_show_only_unseen_notifications', 'lock_screen_allow_private_notifications'], maalt = [];
const las = async () => { prov('input keyevent 223'); await vent(4000); prov('input keyevent 224'); await vent(3000); };
async function se(hva, tittel, hvilket) { await las(); const alt = skjerm().map(q => q.tekst).filter(Boolean), last = /mShowingLockscreen=true|isKeyguardShowing=true|showing=true/i.test(prov('dumpsys window policy; dumpsys window | grep -i keyguard')), synes = alt.some(t => t.includes(tittel)); maalt.push([hvilket, hva, last, synes]); si(`${navn} ${hvilket}: ${hva}: låst ${last}, varselet synes ${synes}`); bilde(`${hvilket}-${hva.replace(/\W+/g, '-')}`); return synes; }
/** Alle måtene å skjule varsler på låst skjerm, én om gangen. */
async function alle(tittel, hvilket) {
  si(prov(`dumpsys notification --noredact | grep -E "NotificationRecord.*${ID}|mImportance=|NotificationChannel\\{mId='(lop|tur)" | head -12`));
  await se('standard', tittel, hvilket); await se('standard, andre gang', tittel, hvilket);
  for (const [k, v] of [['lock_screen_show_silent_notifications', 0], ['lock_screen_show_silent_notifications', 1], ['lock_screen_notification_minimalism', 1], ['lock_screen_notification_minimalism', 0], ['lock_screen_show_only_unseen_notifications', 1], ['lock_screen_show_only_unseen_notifications', 0]]) { const før = prov(`settings get secure ${k}`); prov(`settings put secure ${k} ${v}`); await vent(1500); await se(`${k}=${v}`, tittel, hvilket); prov(før === 'null' ? `settings delete secure ${k}` : `settings put secure ${k} ${før}`); }
}
for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } }
await vent(3000); adb('wait-for-device'); const versjon = `Android ${prov('getprop ro.build.version.release')} (${prov('getprop ro.build.version.sdk')})`; si(versjon);
prov('locksettings set-disabled false'); prov('settings put global stay_on_while_plugged_in 0'); prov('cmd location set-location-enabled true'); prov(`pm uninstall ${ID}`); adb('install', '-r', app);
for (let i = 0; i < 60 && !/1 received/.test(prov('ping -c 1 -W 2 omap.stromberg.no')); i++) await vent(2000);
si(`fra før: ${VALG.map(v => `${v}=${prov(`settings get secure ${v}`)}`).join(', ')}`);
try {
  prov(`am start -W -n ${ID}/${KODE}.Proveloype`); await til('prøveløypa er åpen', () => jsEller('document.documentElement.dataset.klar'), 90);
  await js(`document.querySelector('#lov').click()`); await vent(2500); await trykk(['While using the app', 'Only while using the app']); await vent(1500); await trykk(['Allow', 'ALLOW']);
  await til('Start kan trykkes', () => jsEller(`!document.querySelector('#start').hidden && !document.querySelector('#start').disabled`), 60); await js(`document.querySelector('#start').click()`); await til('løpet går', () => jsEller(`document.title === 'går'`)); await vent(3000);
  await alle(ORD.varsel_tittel, 'løp');
  prov(`am force-stop ${ID}`); prov('input keyevent 224; wm dismiss-keyguard'); await vent(2000); prov(`rm -rf /data/data/${ID}/files/lop`); prov(`am start -W -n ${ID}/${KODE}.Skall`); await vent(6000);
  await js(`setTimeout(() => { location.href = '${VAAR}/vis?prove=samle'; }, 50); 1`); await til('synfaringen er åpen', () => jsEller('document.documentElement.dataset.klar'), 60); await vent(3000); staar = false; await js(`document.querySelector('#start').click()`); await til('turen går', () => jsEller(`document.title === 'går'`)); await vent(3000);
  await alle(ORD.tur_tittel, 'samle inn');
} catch (e) { si(`FEIL ${e.message}`); try { bilde('feil'); } catch { /* emulatoren svarer ikke */ } maalt.push(['feil', e.message, false, false]); }
const tekst = [`## ${versjon}: ${navn}`, '', '| Hva | Innstilling | Låst | Varselet synes |', '|---|---|---|---|', ...maalt.map(m => `| ${m[0]} | ${m[1]} | ${m[2] ? 'ja' : 'nei'} | ${m[3] ? 'ja' : '**nei**'} |`), ''].join('\n');
fs.appendFileSync(`${ut}/resultat.md`, `${tekst}\n`); if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tekst}\n`);
const std = maalt.filter(m => m[1].startsWith('standard')); process.exit(process.env.MAA && (std.length < 4 || std.some(m => !m[2] || !m[3])) ? 1 : 0);
