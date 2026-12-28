// Løper hele løp med prøveutgaven av O-kart i emulator, utenfra: skjermen av, uten nett, og med appen stoppet midt i. Ser også at et fremmed sted ikke når broen, og tar skjermbilder.
// node android/prov/lop.mjs <okart-prove.apk> <okart.apk> <mappe til resultatet>
// Sidene våre er etterlignet. Med EKTE_SIDE=1 brukes de som ligger på nettet, og det skal alltid gjøres før en utgave legges ut.
import fs from 'node:fs';
import path from 'node:path';
import { execFile, execFileSync } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';
import { ro } from './ro.mjs';

const [prove, ekte, ut] = process.argv.slice(2);
if (!prove || !ekte || !ut) throw new Error('Bruk: lop.mjs <okart-prove.apk> <okart.apk> <mappe>');
const FAST = /^okart\.id=(.+)$/m.exec(fs.readFileSync(new URL('../gradle.properties', import.meta.url), 'utf8'))[1].trim();
const ID = `${FAST}.prove`, KODE = 'no.stromberg.okart.app', VAAR = 'https://omap.stromberg.no', HAV = `${VAAR}/vis?prove=1&hav=1`;
const LOP = JSON.parse(fs.readFileSync(new URL('../../felles/spor/lop.json', import.meta.url), 'utf8')).lop;
fs.mkdirSync(ut, { recursive: true });

// ---------- telefonen ----------
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 90_000 });
const sh = kommando => adb('shell', kommando).toString().trim();
const prov = kommando => { try { return sh(kommando); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = tekst => console.log(`${new Date().toISOString().slice(11, 19)} ${tekst}`);
const bilde = navn => fs.writeFileSync(path.join(ut, `${navn}.png`), adb('exec-out', 'screencap', '-p'));
const NIVAA = () => Number(sh('getprop ro.build.version.sdk'));

/** Tekstene på skjermen, også i systemets egne vinduer. */
function skjerm() {
  prov('rm -f /sdcard/skjerm.xml; uiautomator dump /sdcard/skjerm.xml'); // står noe og teller på skjermen, får den det ikke til, og da skal vi ikke lese den forrige
  return [...prov('cat /sdcard/skjerm.xml').matchAll(/<node [^>]*?text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/g)].map(([, tekst, a, b, c, d]) => ({ tekst, x: (+a + +c) >> 1, y: (+b + +d) >> 1 }));
}
async function trykk(ord, ganger = 8) {
  for (let i = 0; i < ganger; i++) {
    const treff = skjerm().find(q => ord.includes(q.tekst));
    if (treff) { sh(`input tap ${treff.x} ${treff.y}`); si(`trykket «${treff.tekst}»`); await vent(2000); if (!skjerm().some(q => ord.includes(q.tekst))) return true; continue; } // et vindu som er på vei inn, tar ikke alltid imot
    await vent(1000);
  }
  return false;
}
const skjermAv = async () => { sh('input keyevent 223'); await vent(1500); si(`skjermen: ${prov('dumpsys power').match(/mWakefulness=\w+/)?.[0]}`); };
const skjermPaa = async () => { sh('input keyevent 224'); await vent(1000); prov('wm dismiss-keyguard'); await vent(1500); };
const nett = async paa => { sh(`cmd connectivity airplane-mode ${paa ? 'disable' : 'enable'}`); await vent(paa ? 15_000 : 4000); si(paa ? 'nettet er på' : 'flymodus'); };
const pid = navn => prov(`pidof ${navn}`).split(' ')[0];

/** Venter til f() gir noe sant. */
async function til(hva, f, sekunder = 30) {
  for (let i = 0; i < sekunder * 2; i++) { const svar = await f(); if (svar) return svar; await vent(500); }
  throw new Error(`Ventet ${sekunder} s på: ${hva}`);
}

// ---------- siden inni appen ----------
/** Kjører kode i siden, gjennom prøveutgavens kabel. Kobler til på nytt hver gang, for siden og prosessen byttes ut underveis. */
async function cdp(jobb) {
  const nr = pid(ID);
  if (!nr) throw new Error('Appen kjører ikke');
  adb('forward', 'tcp:9333', `localabstract:webview_devtools_remote_${nr}`);
  const sider = await (await fetch('http://127.0.0.1:9333/json')).json(), side = sider.find(s => s.type === 'page' && JSON.parse(s.description || '{}').visible) ?? sider.find(s => s.type === 'page'); // den øverste, når siden har åpnet en ny fane
  if (!side) throw new Error('Fant ingen side');
  const ws = new WebSocket(side.webSocketDebuggerUrl), venter = new Map(), hendt = [];
  let nummer = 0;
  await new Promise((ja, nei) => { ws.onopen = ja; ws.onerror = () => nei(new Error('Får ikke kontakt med siden')); });
  ws.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id) venter.get(m.id)?.(m); else hendt.push(m); };
  const be = (method, params = {}) => new Promise((ja, nei) => { const id = ++nummer; venter.set(id, m => (m.error ? nei(new Error(m.error.message)) : ja(m.result))); ws.send(JSON.stringify({ id, method, params })); setTimeout(() => nei(new Error(`${method} svarte ikke`)), 20_000); });
  try { return await jobb(be, hendt); } finally { ws.close(); }
}
const js = (kode, felt = {}) => cdp(async be => { const { result, exceptionDetails } = await be('Runtime.evaluate', { expression: kode, awaitPromise: true, returnByValue: true, ...felt }); if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text); return result.value; });
const jsEller = async (kode, ellers = null) => { try { return await js(kode); } catch { return ellers; } };
const gaaTil = async (adresse, klar, sekunder = 30) => { await js(`setTimeout(() => { location.href = ${JSON.stringify(adresse)}; }, 50); 1`); await vent(1000); return til(`${adresse} er åpen`, () => jsEller(klar), sekunder); };

// ---------- løperen ----------
/** Følger punktene i et spor, ett i sekundet. Uten et spor står løperen stille ved starten. */
const loper = { punkter: LOP[0].punkter, nr: 0, staar: true, fart: 1, stopp: Infinity };
let feilet = 0;
setInterval(() => {
  const { punkter } = loper, [, lon, lat] = punkter[Math.min(loper.nr, punkter.length - 1)];
  if (!loper.staar && loper.nr < loper.stopp) loper.nr += loper.fart;
  execFile('adb', ['-s', 'emulator-5554', 'emu', 'geo', 'fix', String(lon), String(lat), '10', '12'], { timeout: 5000 }, e => { if (e) feilet++; });
}, 1000).unref();
const klar = nr => Object.assign(loper, { punkter: LOP[nr].punkter, nr: 0, staar: true, stopp: Infinity });
const sekund = () => loper.nr;

/** Det siste løpet, rett fra filene til appen. Slik ser vi det uten å vekke noe. */
function tilstand() {
  const fil = prov(`ls -t /data/data/${ID}/files/lop/*.tilstand | head -1`);
  try { return JSON.parse(prov(`cat ${fil}`)); } catch { return null; }
}
const tatt = () => Object.keys(tilstand()?.tilstand.tatt ?? {}).length;
const logg = () => prov('logcat -d -v time -s okart:I').split('\n').filter(l => / okart/.test(l) || /\/okart/.test(l));
const alarm = () => Number(/volume is (\d+)/.exec(prov('cmd media_session volume --stream 4 --get'))?.[1]);
let ALARM = 0; // det høyeste
/** Varslene som ble spilt, som [navn, ganger]. Det samme varselet innen seks sekunder er det forrige en gang til. */
function varslene(linjer) {
  const ut = [], tid = l => { const [, t, m, s] = /(\d+):(\d+):([\d.]+)/.exec(l); return t * 3600 + m * 60 + +s; };
  for (const l of linjer) {
    const navn = /signal (\S+) spilt=true/.exec(l)?.[1];
    if (!navn) continue;
    const sist = ut.at(-1);
    if (sist?.[0] === navn && tid(l) - sist[2] < 6) sist[1]++; else ut.push([navn, 1, 0]);
    ut.at(-1)[2] = tid(l);
  }
  return ut;
}
const antall = (linjer, navn) => varslene(linjer).filter(v => v[0] === navn).length;
const fremst = () => (prov('dumpsys activity activities').match(/(?:topResumedActivity|mResumedActivity)[^\n]*/)?.[0] ?? '').includes(ID);
const NED = '/sdcard/Download', nedlastet = () => prov(`ls ${NED}`).split('\n').filter(f => /^Prøveløype .*\.gpx/.test(f));

/** Så mange ganger appen har åpnet noe i nettleseren. Android skriver det i loggen. */
const iNettleseren = () => prov('logcat -d -v time -s ActivityTaskManager:I').split('\n').filter(l => /START u0 .*act=android\.intent\.action\.VIEW.*dat=https:/.test(l)).length;

/** Legger en lenke over hele siden, og trykker på den med en finger. Nettvisningen åpner ikke en ny fane for et klikk ingen har gjort. */
async function trykkLenke(til_, mal) {
  await js(`document.documentElement.dataset.gammel = 1; { const a = document.createElement('a'); a.href = ${JSON.stringify(til_)}; a.target = '${mal}'; a.style.cssText = 'position:fixed;inset:0;z-index:99999'; a.onclick = () => setTimeout(() => a.remove()); document.body.append(a); } 1`);
  await vent(500);
  sh('input tap 540 1200');
}

/** Trykker på «Åpne rute fra fil», og velger filen i telefonens egen filvelger. Uten navn går vi tilbake uten å velge. */
async function velgFil(navn, bildet) {
  await js(`document.querySelector('#fil').scrollIntoView({ block: 'center' }); document.querySelector('#fil').click()`, { userGesture: true });
  await til('filvelgeren er åpen', () => !fremst(), 15);
  await vent(3000);
  const finn = () => { const alt = skjerm(), q = alt.find(v => v.tekst === navn); if (!q && alt.length) sh('input swipe 540 1700 540 900 400'); return q; }; // den kan ligge lenger ned
  const treff = navn && await til(`${navn} står i filvelgeren`, finn, 20);
  if (bildet) bilde(bildet);
  if (treff) sh(`input tap ${treff.x} ${treff.y}`); else for (let i = 0; i < 5 && !fremst(); i++) { sh('input keyevent 4'); await vent(1500); } // det første kan gå ut av mappen
  await til('appen er tilbake', fremst, 20);
}

/** Starter løpet i siden, og ser at appen følger det. */
async function start() {
  await til('Start kan trykkes', () => jsEller(`!document.querySelector('#start').hidden && !document.querySelector('#start').disabled`), 60);
  adb('logcat', '-c');
  await js(`document.querySelector('#start').click()`);
  await til('løpet går', () => jsEller(`document.title === 'går'`));
  loper.staar = false;
}

// ---------- resultatene ----------
const krav = [];
const skal = (navn, ok, maalt = '') => { krav.push([navn, !!ok, String(maalt)]); si(`${ok ? 'ja ' : 'NEI'} ${navn}${maalt === '' ? '' : `: ${maalt}`}`); };
/** Hver del begynner med telefonen og appen i samme stand, så en del som ryker, ikke tar med seg resten. */
async function frisk() {
  for (const k of ['cmd statusbar collapse', 'cmd notification set_dnd off', 'cmd uimode night no', 'settings put system font_scale 1.0', 'dumpsys deviceidle unforce', 'cmd media_session volume --stream 3 --set 12']) prov(k);
  if (prov('settings get global airplane_mode_on') === '1') await nett(true);
  await skjermPaa();
  Object.assign(loper, { fart: 1 }); klar(0);
  prov(`am force-stop ${ID}`);
  prov(`cd /data/data/${ID}/files && rm -rf tur prove-innlogget prove-hodetelefoner varselvalg`);
  await vent(1000);
  sh(`am start -W -n ${ID}/${KODE}.Proveloype`);
  await til('prøveløypa er åpen', () => jsEller('document.documentElement.dataset.klar'), 60);
  if (await jsEller(`document.title === 'går'`)) { await js(`document.querySelector('#slutt').click()`); await til('det forrige løpet er slutt', () => jsEller(`document.title === 'slutt'`)); }
}
async function del(navn, f, { ny = true, igjen = true } = {}) {
  si(`---------- ${navn}`);
  try { if (ny) await frisk(); await f(); } catch (e) {
    fs.writeFileSync(path.join(ut, `feil-${navn.replace(/\W+/g, '-')}.txt`), `${prov(`dumpsys activity exit-info ${ID}`)}\n${prov('logcat -d -v time | tail -3000')}`); // hvorfor, mens telefonen husker det
    // I en ny emulator oppdaterer Google Play-tjenester seg selv, og Android stopper da alle apper med en nettvisning som bruker dem. Skjermen, ikke løpet, er borte
    if (igjen && !pid(ID) && /DEPENDENCY DIED[^]{0,400}com\.google\.android\.gms/.test(prov(`dumpsys activity exit-info ${ID} | head -40`))) {
      si('Google Play-tjenester startet på nytt og tok med seg skjermen. Prøver en gang til.');
      return del(navn, f, { igjen: false });
    }
    skal(navn, false, e.message.split('\n')[0]); try { bilde(`feil-${navn.replace(/\W+/g, '-')}`); } catch { /* emulatoren svarer ikke */ } console.log(e.stack); }
}

for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } }
await vent(3000);
adb('wait-for-device');
const versjon = `Android ${sh('getprop ro.build.version.release')}, nivå ${NIVAA()}`;
si(versjon);
prov('settings put global stay_on_while_plugged_in 0');
prov('settings put system screen_off_timeout 600000');
prov('cmd location set-location-enabled true');
prov('dumpsys battery unplug');
prov('cmd media_session volume --stream 3 --set 12');
ALARM = Number(/\.\.(\d+)\]/.exec(prov('cmd media_session volume --stream 4 --get'))?.[1]);
if (NIVAA() >= 37) prov('cmd audio set-enable-hardening throw'); // stum lyd fra bakgrunnen blir en feil vi ser
await ro(prov, si, NIVAA());
adb('install', '-r', prove);
si(`nettvisning: ${prov('dumpsys webviewupdate').match(/Current WebView package.*/)?.[0]}`);

// En ny emulator har ikke nett de første sekundene
for (let i = 0; i < 60 && !/1 received|1 packets received/.test(prov('ping -c 1 -W 2 omap.stromberg.no')) && !/Active default network: \d/.test(prov('dumpsys connectivity')); i++) await vent(2000);
await vent(3000);
const utgave = Number(prov('dumpsys webviewupdate').match(/Current WebView package.*?, (\d+)\./)?.[1]);
if (utgave < 108) {
  await del('For gammel nettvisning', async () => {
    sh(`am start -W -n ${ID}/${KODE}.Skall`);
    await vent(6000);
    bilde('01-gammel-nettvisning');
    skal('appen sier at telefonen trenger en oppdatering', skjerm().some(q => q.tekst === 'Telefonen trenger en oppdatering'), `nettvisning ${utgave}`);
  }, { ny: false });
  slutt();
}

await del('Første gang', async () => {
  sh(`am start -W -n ${ID}/${KODE}.Proveloype`);
  await til('prøveløypa er åpen', () => jsEller('document.documentElement.dataset.klar'), 60);
  bilde('01-proveloype');
  skal('siden får vite hva appen kan', await js('document.documentElement.dataset.klar') === '11');
  await js(`document.querySelector('#lov').click()`);
  await vent(2500);
  bilde('02-spor-om-posisjon');
  await trykk(['While using the app', 'WHILE USING THE APP', 'Only while using the app']);
  await vent(1500);
  bilde('03-spor-om-varsler');
  if (NIVAA() >= 33) await trykk(['Allow', 'ALLOW']);
  await til('siden fikk ja', () => jsEller(`!document.querySelector('#start').hidden`));
  skal('løperen ga lov, og siden fikk vite det', true);
  await til('posisjonen er klar', () => jsEller(`!document.querySelector('#start').disabled`), 60);
  bilde('04-klar-til-start');
}, { ny: false });
if (!process.env.EKTE_SIDE) prov(`touch /data/data/${ID}/files/prove-side; chmod 644 /data/data/${ID}/files/prove-side`);
si(`sidene våre: ${process.env.EKTE_SIDE ? 'de ekte' : 'etterlignet'}`);

await del('Broen', async () => {
  await gaaTil(`${VAAR}/bro/prove/?auto`, `['bestått', 'feilet'].includes(document.title)`, 90);
  const resultat = await js('window.resultat'), galt = resultat.filter(r => !r.ok);
  fs.writeFileSync(path.join(ut, 'broen.json'), JSON.stringify(resultat, null, 1));
  skal('alle kallene i broen svarer riktig', !galt.length && resultat.length >= 30, `${resultat.length} prøver, ${galt.map(g => `${g.navn}: ${g.feil}`).join('. ') || 'ingen feil'}`);
  bilde('05-broen');
  const fil = prov('ls /sdcard/Download');
  skal('filen fra siden ble lagret i Nedlastinger', /Prøve.*\.gpx/.test(fil), fil.replaceAll('\n', ', '));
});

await del('Det nettvisningen ikke har selv', async () => {
  await gaaTil(`${VAAR}/bro/prove/`, `document.readyState === 'complete'`);
  // Nedlasting av en fil på 5 MB, slik siden gjør det med en PDF
  await js(`(() => { const b = new Uint8Array(5e6).map((_, i) => i * 7919 >> 5), a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([b], { type: 'application/pdf' })); a.download = 'Kart 1:10000.pdf'; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 10_000); return crypto.subtle.digest('SHA-256', b).then(d => { window.sum = [...new Uint8Array(d)].map(v => v.toString(16).padStart(2, '0')).join(''); }); })()`);
  await til('PDF-en er lagret', () => prov(`ls '${NED}/Kart 1-10000.pdf'`) === `${NED}/Kart 1-10000.pdf`, 30);
  await vent(1000);
  const sum = await js('window.sum');
  skal('en fil siden lager, lastes ned hel', prov(`sha256sum '${NED}/Kart 1-10000.pdf'`).startsWith(sum));
  // En lenke som står på siden, og som løperen trykker på
  await js(`{ const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob(['PK'])); a.download = 'klubb.omap'; a.style.cssText = 'position:fixed;inset:0;z-index:99999'; a.onclick = () => a.remove(); document.body.append(a); } 1`);
  await vent(500);
  sh('input tap 540 1200');
  await til('kartfilen er lagret', () => prov(`cat ${NED}/klubb.omap`) === 'PK', 20);
  skal('en nedlasting løperen trykker på, blir lagret', true);
  // Tent skjerm
  const tent = () => /KEEP_SCREEN_ON/.test(prov(`dumpsys window windows | grep -A25 "${ID}/"`));
  const foerTent = tent();
  await js(`navigator.wakeLock.request('screen').then(l => { window.lås = l; })`);
  await vent(800);
  const under = tent();
  await js(`window.lås.release()`);
  await vent(800);
  skal('siden kan holde skjermen på, og slippe den', !foerTent && under && !tent(), `${foerTent}, ${under}, ${tent()}`);
  // Deling og kopiering
  skal('siden kan kopiere en lenke', await js(`navigator.clipboard.writeText('https://eksempel.no/x').then(() => true, e => String(e))`, { userGesture: true }) === true);
  await js(`navigator.share({ title: 'Løype', text: 'Løypa til torsdag', url: '/vis?k=1' }); 1`, { userGesture: true });
  await til('delingen er åpen', () => !fremst(), 15);
  await vent(2500);
  bilde('05b-del');
  sh('input keyevent 4');
  await til('appen er tilbake', fremst, 15);
  // Utskrift
  await js(`(() => { const s = document.createElement('style'); s.textContent = '@page a4l{size:297mm 210mm;margin:0} .ark{page:a4l;width:297mm;height:210mm;box-sizing:border-box;border:2mm solid #9c1f7c;background:#fffefb;font-size:20mm} @media print{main{display:none}}'; const a = document.createElement('div'); a.className = 'ark'; a.textContent = 'Kart 1:10 000'; document.head.append(s); document.body.append(a); window.etter = 0; addEventListener('afterprint', () => { window.etter++; a.remove(); }); print(); return 1; })()`, { userGesture: true });
  await til('utskriften er åpen', () => !fremst(), 20);
  await vent(8000);
  bilde('05c-utskrift');
  const igjen = await jsEller('window.etter', 'ikke svar');
  sh('input keyevent 4');
  await til('appen er tilbake', fremst, 15);
  await til('siden vet at utskriften er over', () => jsEller('window.etter > 0'), 15).catch(() => {});
  await vent(1000);
  const slutt_ = await js('window.etter');
  skal('siden kan skrive ut, og får vite det én gang, når det er over', igjen === 0 && slutt_ === 1, `${igjen} mens den var oppe, ${slutt_} etterpå`);
});

await del('Fremmede steder', async () => {
  // En ramme fra vår egen adresse har kanskje broen, men får aldri svar
  const ramme = await js(`(async () => {
    const f = document.createElement('iframe'); f.src = '/bro/prove/index.html'; document.body.append(f); await new Promise(ok => { f.onload = ok; });
    const bro = f.contentWindow.okartApp; if (!bro) return 'finnes ikke';
    let svar = 'ingen svar'; bro.onmessage = h => { svar = h.data; };
    bro.postMessage(JSON.stringify({ v: 1, id: 1, hva: 'app.hei', data: {} })); await new Promise(ok => setTimeout(ok, 3000)); f.remove(); return svar;
  })()`);
  skal('en ramme inni siden får ikke svar på broen', ['finnes ikke', 'ingen svar'].includes(ramme), ramme);
  // Et ekte fremmed sted i en ramme
  const fremmed = await cdp(async (be, hendt) => {
    await be('Page.enable');
    await be('Runtime.enable');
    await be('Runtime.evaluate', { expression: `(async () => { const f = document.createElement('iframe'); f.id = 'fremmed'; f.src = 'https://example.com/'; document.body.append(f); await new Promise(ok => { f.onload = ok; setTimeout(ok, 15000); }); })()`, awaitPromise: true });
    await vent(1500);
    const sted = hendt.filter(h => h.method === 'Runtime.executionContextCreated').map(h => h.params.context).find(c => c.origin === 'https://example.com');
    if (!sted) return 'fant ikke rammen';
    return (await be('Runtime.evaluate', { expression: `location.origin + ' ' + typeof window.okartApp`, contextId: sted.id, returnByValue: true })).result.value;
  });
  skal('et fremmed sted ser ikke broen', fremmed === 'https://example.com undefined', fremmed);
  // En lenke til et fremmed sted åpnes i nettleseren, og ikke i appen
  await js(`document.getElementById('fremmed').remove(); { const a = document.createElement('a'); a.href = 'https://example.com/'; a.textContent = 'x'; document.body.append(a); a.click(); } 1`);
  await vent(6000);
  const oppe = prov('dumpsys activity activities').match(/(?:topResumedActivity|mResumedActivity)[^\n]*/)?.[0] ?? '';
  const her = await jsEller('location.href', 'fikk ikke svar');
  skal('en lenke til et fremmed sted åpnes i nettleseren', oppe && !oppe.includes(ID) && her.startsWith(VAAR), oppe.match(/u0 (\S+)/)?.[1]);
  sh(`am start -W -n ${ID}/${KODE}.Skall`);
  await vent(1500);
  // Selv når noen tvinger nettvisningen dit, blir den ikke stående der
  await cdp(be => be('Page.navigate', { url: 'https://example.com/' }).catch(() => {}));
  await vent(8000);
  const etter = await jsEller('location.href', '');
  skal('et fremmed sted blir aldri stående i appen', etter.startsWith(VAAR), etter);
});

await del('Sidene våre', async () => {
  await gaaTil(`${VAAR}/inn`, `!!document.querySelector('#f') && document.readyState === 'complete'`, 60);
  await vent(3000);
  bilde('06-innlogging');
  const google = await jsEller(`!!document.querySelector('#google')?.offsetParent`);
  si(`knappen for Google synes: ${google}`);
  await js(`location.href = '/inn/google?til=%2F'; 1`);
  await vent(2500);
  bilde('07-google');
  skal('innlogging med Google åpnes ikke i appen, og løperen får vite hvorfor', skjerm().some(q => q.tekst === 'Bruk e-posten din') && (await js('location.pathname')) === '/inn');
  await trykk(['Greit', 'GREIT']);
  // Løpene og innloggingen ligger i appen. En løper som havner i nettleseren, finner ingen av dem
  const havnet = [], foer = iNettleseren();
  const lest = () => jsEller(`!document.documentElement.dataset.gammel && document.readyState === 'complete' && location.pathname + location.search`);
  // Hver adresse i fasiten som skal vises i appen, og lenken fra et resultat til Ruter
  const fasit = [...new Set([...fs.readFileSync(new URL('../../felles/bro/funksjoner.md', import.meta.url), 'utf8').matchAll(/^\| [^|]+ \| `(\/[^`]*)` \| ja \|/gm)].map(m => m[1]))].filter(v => v !== '/trygg/barn'); // den har sin egen prøve
  skal('fasiten har alle sidene', fasit.length >= 16, fasit.join(' '));
  for (const fra of ['/ruter?k=1&l=2#lop=3', ...fasit]) { // uten innlogging sender tjeneren de første til /inn, og det skal også skje i appen
    await trykkLenke(fra, '');
    const ble = await til(`${fra} er åpen i appen`, lest, 40);
    havnet.push([fra, ble, fremst() && ['/inn', fra.split(/[?#]/)[0]].includes(ble.split('?')[0])]);
    if (fra.startsWith('/ruter')) bilde('07a-ruter-i-appen');
    if (fra === '/endringer') bilde('07b-siste-endringer');
  }
  skal('alle sidene våre åpnes i appen, også tegning, løyper, utskrift og «Samle inn»', havnet.every(q => q[2]) && iNettleseren() === foer, havnet.map(q => q.slice(0, 2).join(' ga ')).join(', '));
  // En ny fane, som «Gi tilbakemelding» og «Logg inn i en ny fane»
  await js(`window.merke = 'siden under'; 1`);
  await trykkLenke('/melding', '_blank');
  const fane = await til('den nye fanen er åpen', () => jsEller(`!window.merke && location.protocol === 'https:' && document.readyState === 'complete' && location.pathname`), 40);
  bilde('07c-ny-fane');
  sh('input keyevent 4');
  await til('siden under er tilbake', () => jsEller(`window.merke === 'siden under'`), 15);
  skal('en ny fane legges oppå, og tilbakeknappen gir siden under slik den var', fane === (process.env.EKTE_SIDE ? '/inn' : '/melding') && fremst() && iNettleseren() === foer, fane);
  await trykkLenke('https://example.com/', '_blank');
  skal('en lenke ut av O-kart åpnes i nettleseren', await til('nettleseren er startet', () => iNettleseren() > foer, 20));
  sh(`am start -W -n ${ID}/${KODE}.Skall`);
  await til('siden under er tilbake', () => fremst() && jsEller(`window.merke === 'siden under'`), 20);
  await gaaTil(`${VAAR}/inn`, `!!document.querySelector('#f') && document.readyState === 'complete'`, 60);
  prov('cmd uimode night yes');
  prov('settings put system font_scale 1.5');
  await vent(3000);
  bilde('08-innlogging-stor-og-mork');
  await nett(false);
  await js(`location.href = '/personvern'; 1`);
  await til('beskjeden om nettet', () => skjerm().some(q => q.tekst === 'Du er uten nett'), 20);
  bilde('09-uten-nett-stor-og-mork');
  skal('uten nett sier appen det selv', true);
  prov('cmd uimode night no');
  prov('settings put system font_scale 1.0');
  await vent(2500);
  bilde('10-uten-nett');
  await nett(true);
  await trykk(['Prøv igjen']);
  await til('siden kommer når nettet er tilbake', () => jsEller(`location.pathname === '/personvern' && document.readyState === 'complete'`), 40);
  await vent(1500);
  skal('siden kommer når nettet er tilbake', !skjerm().some(q => q.tekst === 'Du er uten nett'));
  bilde('11-nettet-er-tilbake');
});

await del('Løp 1, skjermen av og dyp hvile', async () => {
  klar(1);
  await gaaTil(HAV, 'document.documentElement.dataset.klar');
  await start();
  await vent(2000);
  bilde('12-lopet-gaar');
  prov('cmd statusbar expand-notifications');
  await vent(2000);
  bilde('13-varselet');
  prov('cmd statusbar collapse');
  // Verste fall: telefonen låst, medievolumet nesten av, alarmen på laveste, og «Ikke forstyrr»
  prov('cmd media_session volume --stream 3 --set 1');
  prov('cmd media_session volume --stream 4 --set 1');
  prov('cmd notification set_dnd priority');
  await skjermAv();
  await vent(5000);
  si(`alarmvolum ${alarm()} av ${ALARM}, ikke forstyrr: ${prov('settings get global zen_mode')}`);
  si(`dyp hvile: ${prov('dumpsys deviceidle force-idle deep')}`);
  let hoyest = 0;
  await til('løpet er slutt', () => { hoyest = Math.max(hoyest, alarm()); return tilstand()?.tilstand.slutt; }, 240);
  await vent(12_000); // fanfaren varer i nesten ti sekunder
  const etterpaa = alarm();
  prov('cmd notification set_dnd off');
  prov('cmd media_session volume --stream 3 --set 12');
  const l = logg(), t = tilstand().tilstand, tider = prov(`cat $(ls -t /data/data/${ID}/files/lop/*.spor | head -1)`).split('\n').map(q => Number(q.split(' ')[0])), lengst = Math.max(...tider.slice(1).map((q, i) => q - tider[i])) / 1000;
  fs.writeFileSync(path.join(ut, 'lop1.txt'), `${JSON.stringify(t, null, 1)}\n${l.join('\n')}`);
  skal('alle postene og målet ble tatt av GPS-en med skjermen av', Object.values(t.tatt).length === 4 && Object.values(t.tatt).every(q => q.hvordan === 'gps'), JSON.stringify(Object.values(t.tatt).map(q => Math.round((q.tid - t.start) / 1000))));
  skal('lydene ble spilt: start, feil post, tre poster og mål', antall(l, 'start') === 1 && antall(l, 'feil') === 1 && antall(l, 'post') === 3 && antall(l, 'mål') === 1, l.filter(q => q.includes('signal')).map(q => q.split('signal ')[1]).join(' | '));
  const post = l.filter(q => /signal (post|feil) /.test(q)), sek = q => Number(/sek=([\d.]+)/.exec(q)?.[1]);
  skal('låst, med lavt volum og «Ikke forstyrr», går varslene i alarmkanalen på høyeste volum', post.length >= 4 && post.every(q => /volum=100 kanal=alarm/.test(q)) && hoyest === ALARM, `høyest ${hoyest} av ${ALARM}`);
  skal('volumet settes tilbake etterpå', etterpaa === 1, `${etterpaa}`);
  skal('varselet ved en post varer i omtrent tre sekunder, og kommer høyst én gang til', post.every(q => /slutt=(videre|tid|nytt)/.test(q) && sek(q) <= 4) && varslene(post).every(v => v[1] <= 2), `${varslene(post).map(v => v[1]).join(', ')} ganger: ${post.map(q => q.split('kanal=alarm ')[1]).join(' | ')}`);
  skal('GPS-en hadde ingen hull', !t.hull.length && lengst < 6, `${tider.length} målinger, lengst ${lengst} s mellom to`);
  skal('tjenesten slutter når løpet er slutt', !/isForeground=true/.test(prov(`dumpsys activity services ${ID}`)));
  prov('dumpsys deviceidle unforce');
  await skjermPaa();
  prov('cmd statusbar expand-notifications');
  await vent(2000);
  bilde('14-i-maal-varsel');
  prov('cmd statusbar collapse');
  await vent(1000);
  await til('siden viser resultatet', () => jsEller(`document.title === 'slutt'`));
  bilde('15-resultatet');
  skal('siden viser resultatet når skjermen slås på', true, await js(`document.querySelector('#svar').textContent`));
});

await del('Løp 2, uten nett, og appen stoppes to ganger', async () => {
  klar(0);
  await gaaTil(HAV, 'document.documentElement.dataset.klar');
  await til('siden er lagret på telefonen', () => jsEller(`(async () => (await navigator.serviceWorker.getRegistration('/vis?prove=1'))?.active?.state === 'activated' && (await navigator.serviceWorker.getRegistration('/ruter?prove=1'))?.active?.state === 'activated')()`));
  await nett(false);
  await js('setTimeout(() => location.reload(), 50); 1');
  await vent(2500);
  await til('siden åpner uten nett', () => jsEller('document.documentElement.dataset.klar'));
  skal('siden åpner uten nett', true);
  if (await js(`document.title === 'slutt'`)) await js(`document.querySelector('#igjen').click()`);
  await start();
  await skjermAv();

  // Android dreper prosessen til løpet
  await til('post 1', () => tatt() >= 1, 90);
  loper.staar = true;
  const gammel = pid(`${ID}:lop`);
  sh(`kill -9 ${gammel}`);
  si(`stoppet prosessen til løpet ved ${sekund()} s`);
  const foer = tilstand();
  let svar = '';
  for (let i = 0; i < 60 && !svar; i++) { await vent(1000); svar = logg().find(l => l.includes('etter stopp'))?.split('etter stopp: ')[1] ?? ''; }
  si(`etter stopp: ${svar || 'ingenting på 60 s'}`);
  skal('løpet er lagret når prosessen dør', foer?.tilstand.slutt === null && Object.keys(foer.tilstand.tatt).length === 1);
  if (svar !== 'følger løpet igjen') {
    await skjermPaa();
    prov('cmd statusbar expand-notifications');
    await vent(2000);
    bilde('16-telefonen-stoppet');
    if (svar) skal('telefonen sier fra når den har stoppet appen', skjerm().some(q => q.tekst === 'Telefonen stoppet O-kart'));
    if (!await trykk(['Telefonen stoppet O-kart'], 2)) { prov('cmd statusbar collapse'); sh(`am start -W -n ${ID}/${KODE}.Skall`); }
    await til('løpet går igjen', () => jsEller(`document.title === 'går'`), 40);
    bilde('17-gaar-igjen');
    await skjermAv();
  }
  skal('løpet går videre etter at prosessen døde', !!pid(`${ID}:lop`), svar === 'følger løpet igjen' ? 'helt av seg selv, med skjermen av' : `løperen måtte åpne appen (${svar || 'Android startet den ikke igjen'})`);
  loper.staar = false;

  // Hele appen stoppes, som fra listen over aktive apper
  await til('post 2', () => tatt() >= 2, 90);
  loper.staar = true;
  sh(`am force-stop ${ID}`);
  await vent(8000);
  skal('ingenting går når hele appen er stoppet', !pid(ID) && !pid(`${ID}:lop`));
  await skjermPaa();
  sh(`am start -W -n ${ID}/${KODE}.Skall`);
  await til('løpet går igjen', () => jsEller(`document.title === 'går'`), 60);
  bilde('18-etter-stopp-uten-nett');
  skal('appen åpner rett i løpet og følger det igjen, uten nett', (await js('location.pathname + location.search')).startsWith('/vis?prove'));
  await skjermAv();
  loper.staar = false;
  await til('løpet er slutt', () => tilstand()?.tilstand.slutt, 150);
  await vent(3000);
  const t = tilstand().tilstand;
  fs.writeFileSync(path.join(ut, 'lop2.txt'), `${JSON.stringify(t, null, 1)}\n${logg().join('\n')}`);
  skal('alle postene og målet ble tatt, og hullene står i resultatet', Object.values(t.tatt).length === 4 && Object.values(t.tatt).every(q => q.hvordan === 'gps') && t.hull.length >= 2, `${t.hull.length} hull: ${t.hull.map(([a, b]) => `${Math.round((b - a) / 1000)} s`).join(', ')}`);
  await skjermPaa();
  await til('siden viser resultatet', () => jsEller(`document.title === 'slutt'`));
  await js(`document.querySelector('#spill').scrollIntoView({ block: 'center' })`);
  bilde('19-resultatet-uten-nett');

});

await del('Spill av og åpne fra fil, i flymodus', async () => {
  const linjer = () => prov(`cat $(ls -t /data/data/${ID}/files/lop/*.spor | head -1)`).split('\n').filter(Boolean).length;
  await gaaTil(HAV, 'document.documentElement.dataset.klar');
  await til('resultatet fra et løp er der (det lages i «Løp 2»)', () => jsEller(`document.title === 'slutt'`), 10);
  await til('siden er lagret på telefonen', () => jsEller(`(async () => (await navigator.serviceWorker.getRegistration('/vis?prove=1'))?.active?.state === 'activated' && (await navigator.serviceWorker.getRegistration('/ruter?prove=1'))?.active?.state === 'activated')()`));
  await nett(false);
  await js(`document.querySelector('#spill').click()`);
  await til('løpet spilles av', () => jsEller(`document.title === 'spiller'`));
  await vent(4000);
  bilde('19a-spilles-av-uten-nett');
  const spilt = await js(`[location.pathname, document.documentElement.dataset.punkter, document.querySelector('#tid').textContent]`);
  skal('«Spill av» viser løpet i appen med en gang, uten nett', fremst() && spilt[0] === '/ruter' && +spilt[1] === linjer() && !spilt[2].startsWith('0:00'), `${spilt.join(', ')}, ${linjer()} punkter på telefonen`);
  await til('avspillingen er ferdig', () => jsEller(`document.title === 'ferdig'`), 60);
  bilde('19d-avspillingen-er-ferdig');

  // Sporet lagres to ganger, og åpnes igjen
  for (let i = 1; i <= 2; i++) { await js(`document.querySelector('#lagre').click()`); await til('filen er lagret', () => nedlastet().length >= i, 15); await vent(1000); }
  const filer = nedlastet();
  skal('sporet lagres som .gpx, også når det ligger en der fra før', filer.length === 2 && filer.every(f => f.endsWith('.gpx')), filer.join(', '));
  await velgFil(null);
  skal('den som går tilbake uten å velge, kan prøve igjen', true);
  await velgFil(filer.find(f => !f.includes('(')) ?? filer[0], '19e-filvelgeren');
  await til('sporet fra filen spilles av', () => jsEller(`document.title === 'spiller' && document.querySelector('#om').textContent.startsWith('Fra filen')`));
  await vent(4000);
  bilde('19f-fra-filen');
  const igjen = await js(`[document.documentElement.dataset.punkter, document.querySelector('#om').textContent]`);
  skal('sporet som ble lagret, kan åpnes igjen fra fil', +igjen[0] === linjer(), igjen.join(', '));
  const andre = [];
  for (const slag of ['fit', 'tcx', 'zip']) {
    const navn = `spor-${slag}.${slag}`, her = path.join(ut, navn);
    fs.writeFileSync(her, `ikke et ekte spor, ${slag}`);
    adb('push', her, `${NED}/${navn}`);
    fs.unlinkSync(her);
    await velgFil(navn);
    andre.push(await til(`siden fikk ${navn}`, () => jsEller(`document.querySelector('#om').textContent.includes(${JSON.stringify(navn)}) && document.querySelector('#om').textContent`), 15));
  }
  skal('.fit, .tcx og .zip kan også velges, og siden får dem', andre.length === 3, andre.join(' '));
});
await nett(true);

await del('Innlogget løper: fra løpet til Ruter', async () => {
  // Emulatoren har ingen konto. Prøveutgaven svarer derfor på adressene til et kart som om løperen var inne. Resten er som på en ekte telefon: lenken, broen, løpet og sporet
  const merke = `/data/data/${ID}/files/prove-innlogget`, side = '/vis?k=12&l=8b1d6f0e';
  prov(`touch ${merke}; chmod 644 ${merke}`);
  klar(0);
  adb('logcat', '-c');
  await gaaTil(`${VAAR}${side}`, 'document.documentElement.dataset.klar', 60);
  await start();
  await skjermAv();
  await til('post 1', () => tatt() >= 1, 90);
  await skjermPaa();
  await til('løpet går på siden', () => jsEller(`document.title === 'går'`));
  await js(`document.querySelector('#slutt').click()`);
  await til('siden viser resultatet', () => jsEller(`document.title === 'slutt'`));
  bilde('19g-resultatet-innlogget');
  const id = prov(`ls -t /data/data/${ID}/files/lop/*.tilstand | head -1`).split('/').at(-1).replace('.tilstand', '');
  await trykk(['Spill av']);
  await til('løpet spilles av', () => jsEller(`['spiller', 'ferdig'].includes(document.title)`));
  bilde('19h-ruter-innlogget');
  const [adresse, punkter] = await js(`[location.pathname + location.search + location.hash, +document.documentElement.dataset.punkter]`), lagret = prov(`cat /data/data/${ID}/files/lop/${id}.spor`).split('\n').filter(Boolean).length;
  skal('en innlogget løper som trykker «Spill av», kommer til Ruter i appen, med sitt eget løp', fremst() && adresse === `/ruter?k=12&l=8b1d6f0e#lop=${id}` && punkter === lagret && lagret > 10, `${adresse}, ${punkter} av ${lagret} punkter`);
  skal('ingenting ble åpnet i nettleseren', iNettleseren() === 0, iNettleseren());
  prov(`rm ${merke}`);
});

await del('Synfaring: låst, uten nett, og med siden og appen drept', async () => {
  const samle = `${VAAR}/vis?prove=samle`, data = navn => js(`document.documentElement.dataset.${navn}`), TUR = `/data/data/${ID}/files/tur`;
  klar(0);
  loper.staar = false;
  await gaaTil(samle, 'document.documentElement.dataset.klar', 60);
  await vent(4000); // siden legges i lageret
  adb('logcat', '-c');
  await nett(false);
  await js(`document.querySelector('#start').click()`);
  await til('sporet går', () => jsEller(`document.title === 'går' && +document.documentElement.dataset.antall > 2`));
  await js(`document.querySelector('#merk').click()`);
  const begynt = Date.now();
  bilde('28-sporet-gaar');
  await skjermAv();
  prov('dumpsys deviceidle force-idle deep');
  await vent(40_000);
  const forste = Number(prov(`cat ${TUR}/*.steder | wc -l`));
  skal('sporet tas opp med skjermen av, i dyp hvile og uten nett', forste >= 35, `${forste} steder på 40 s`);
  sh(`kill -9 ${pid(ID)}`); // skjermen og nettsiden
  await vent(25_000);
  const uten = Number(prov(`cat ${TUR}/*.steder | wc -l`)); // appen skriver hvert femte sekund, så opptil fem steder er ikke i filen ennå. Hullene måles når siden har hentet hele sporet
  skal('sporet går videre når nettsiden og skjermen er drept', !pid(ID) && uten - forste >= 17, `${uten - forste} nye steder på 25 s`);
  sh(`kill -9 ${pid(`${ID}:logg`)}`);
  let etter = '';
  for (let i = 0; i < 60 && !etter; i++) { await vent(1000); etter = logg().find(l => l.includes('logg etter stopp'))?.split('etter stopp: ')[1] ?? ''; }
  await vent(10_000);
  prov('dumpsys deviceidle unforce');
  await skjermPaa();
  prov('cmd statusbar expand-notifications');
  await vent(2000);
  bilde('29-varselet-med-stopp');
  prov('cmd statusbar collapse');
  sh(`am start -W -n ${ID}/${KODE}.Skall`);
  await til('appen åpner rett i turen, uten nett', () => jsEller(`location.search === '?prove=samle' && document.title === 'går'`), 40);
  await vent(3000);
  const antall_ = Number(await data('antall')), sek = (Date.now() - begynt) / 1000, hull = JSON.parse(await data('hull')).map(v => v / 1000);
  skal('siden får hele sporet når den våkner, uten andre hull enn da appen ble drept', hull[1] <= 3 && hull[0] < 40 && antall_ >= sek - hull[0] - 15, `${antall_} steder på ${Math.round(sek)} s, de lengste hullene ${hull.join(', ')} s, ${etter || 'Android startet den ikke igjen'}`);
  skal('det siden husket, er der', await data('merker') === '1');
  bilde('30-siden-har-sporet');
  prov('cmd statusbar expand-notifications');
  await vent(2000);
  if (!skjerm().some(q => /^stopp$/i.test(q.tekst))) { const v = skjerm().find(q => q.tekst === 'O-kart husker hvor du går'); if (v) sh(`input tap ${Number(/(\d+)x/.exec(sh('wm size'))[1]) - 116} ${v.y + 28}`); await vent(1500); bilde('31-varselet-foldet-ut'); } // varselet er foldet sammen
  skal('knappen «Stopp» står i varselet', await trykk(['Stopp', 'STOPP']));
  prov('cmd statusbar collapse');
  await til('turen er slutt', () => jsEller(`document.title === 'slutt'`), 15);
  await vent(1500);
  skal('«Stopp» i varselet avslutter turen, og siden vet det', !/isForeground=true/.test(prov(`dumpsys activity services ${ID}`)) && Number(await data('antall')) >= antall_);
  await js(`document.querySelector('#slett').click()`);
  await til('sporet er slettet', () => !prov(`ls ${TUR}`), 10);
  skal('sporet slettes for godt når siden er ferdig med det', true);
  // Et glemt spor: 31 dager gammelt, og ingen åpner appen
  const gammel = crypto.randomUUID(), da = Date.now() - 31 * 86_400_000, eier = prov(`stat -c %u:%g /data/data/${ID}`);
  prov(`echo '${JSON.stringify({ id: gammel, hvem: null, sti: '/vis?k=1', start: da, slutt: da, sist: da, side: {} })}' > ${TUR}/${gammel}.tur; echo '1 0.0 0.0 5.0' > ${TUR}/${gammel}.steder; chown ${eier} ${TUR}/${gammel}.*; restorecon -R ${TUR}`);
  const lagt = prov(`ls ${TUR}`).split('\n').length;
  si(prov(`cmd jobscheduler run -f ${ID} 1`));
  await til('det gamle sporet er borte', () => !prov(`ls ${TUR}`), 20).catch(() => {});
  skal('et spor ingen har slettet, blir borte etter 30 dager uten at appen åpnes', lagt === 2 && !prov(`ls ${TUR}`), `${lagt} filer før, ${prov(`ls ${TUR}`) || 'ingen'} etter`);
  skal('ingenting ble åpnet i nettleseren', iNettleseren() === 0);
  await nett(true);
});
await nett(true);

await del('Løp 3, nettsiden krasjer og appen sveipes bort', async () => {
  klar(0);
  await gaaTil(HAV, 'document.documentElement.dataset.klar');
  if (await js(`document.title === 'slutt'`)) await js(`document.querySelector('#igjen').click()`);
  await start();
  loper.fart = 2; // hen løper fort, omtrent fire meter i sekundet
  const appen = pid(ID), siden = prov('ps -A -o PID,NAME').split('\n').filter(l => /sandboxed_process/.test(l)).map(l => l.trim().split(/\s+/)[0]);
  si(`stopper nettsiden: ${siden.join(' ')}`);
  for (const p of siden) prov(`kill -9 ${p}`);
  await vent(3000);
  await til('siden kommer tilbake', () => jsEller(`document.title === 'går'`), 40);
  skal('nettsiden krasjer, og verken appen eller løpet merker det', pid(ID) === appen && tilstand().tilstand.hull.length === 0);
  // Sveiper den bort fra listen over apper, slik løperen gjør
  sh('input keyevent 187');
  await vent(3000);
  bilde('19b-listen-over-apper');
  sh('input touchscreen swipe 700 1300 700 150 500');
  await vent(2500);
  const oppgave = () => prov('dumpsys activity activities').split('\n').map(l => (l.includes(ID) ? /\* Task\{\w+ #(\d+)/.exec(l)?.[1] : null)).find(Boolean);
  if (oppgave()) si(`sveipet traff ikke. Tar den bort på den andre måten: ${prov(`am stack remove ${oppgave()}`) || 'gjort'}`); // det samme som listen gjør når kortet er sveipet bort
  sh('input keyevent 3'); // Android rydder ikke ferdig før listen er lukket
  for (let i = 0; i < 15 && oppgave(); i++) await vent(1000);
  bilde('19c-sveipet-bort');
  const borte = !oppgave();
  if (!borte) fs.writeFileSync(path.join(ut, 'oppgaver.txt'), prov('dumpsys activity activities'));
  sh('input keyevent 3');
  await skjermAv();
  await til('løpet er slutt', () => tilstand()?.tilstand.slutt, 180);
  loper.fart = 1;
  await vent(12_000);
  const s = logg().filter(q => /signal post /.test(q)).map(q => q.split('signal post ')[1]);
  skal('den som løper forbi i fire meter i sekundet, hører ikke varselet langt fra posten', s.length >= 3 && s.every(q => Number(/sek=([\d.]+)/.exec(q)?.[1]) <= 4), s.join(' | '));
  const t = tilstand().tilstand;
  skal('løpet går videre når appen sveipes bort', borte && Object.values(t.tatt).length === 4, `${borte ? 'sveipet bort' : 'fikk ikke sveipet den bort'}, ${Object.values(t.tatt).length} av 4, ${t.hull.length} hull`);
  await skjermPaa();
});

await del('Mørk og stor skrift', async () => {
  klar(0);
  prov('cmd uimode night yes');
  prov('settings put system font_scale 1.5');
  prov(`logcat -d -v time > /sdcard/logg-lop3.txt`);
  sh(`am start -W -n ${ID}/${KODE}.Proveloype`);
  await til('prøveløypa er åpen', () => jsEller('document.documentElement.dataset.klar'), 60);
  if (await js(`document.title === 'slutt'`)) { bilde('20-resultat-stor-og-mork'); await js(`document.querySelector('#igjen').click()`); }
  await vent(1500);
  bilde('21-proveloype-stor-og-mork');
  await start();
  await vent(3000);
  bilde('22-lopet-stor-og-mork');
  prov('cmd statusbar expand-notifications');
  await vent(2000);
  bilde('23-varsel-stor-og-mork');
  prov('cmd statusbar collapse');
  await js(`document.querySelector('#slutt').click()`);
  await til('løpet er slutt', () => jsEller(`document.title === 'slutt'`));
  sh('input keyevent 4');
  await vent(1500);
  prov('cmd uimode night no');
  prov('settings put system font_scale 1.0');
});

await del('Innstillingene for varslene', async () => {
  const sist = () => logg().filter(q => q.includes('signal ')).at(-1) ?? '', nye = () => logg().filter(q => q.includes('signal ')).length;
  const knapp = ord => skjerm().find(q => q.tekst === ord), tap = q => sh(`input tap ${q.x} ${q.y}`), valg = () => sh(`am start -W -n ${ID}/${KODE}.Varselvalg`);
  await vent(12_000); // varselet fra forrige løp er slutt
  prov('cmd media_session volume --stream 3 --set 5');
  prov('cmd media_session volume --stream 4 --set 2');
  valg();
  await vent(2000);
  bilde('25-varselvalg');
  const feil = knapp('Feil post'), post = knapp('Mål') /* det lengste, så prøvene rekker det de skal */, vanlig = knapp('Post'), tittel = knapp('Varsler ved postene');
  adb('logcat', '-c');
  tap(vanlig);
  await til('varselet for post er ferdig', nye, 15);
  skal('varselet for riktig post varer i omtrent tre sekunder', /signal post spilt=true ristet=true volum=100 kanal=alarm slutt=tid sek=(2|3)\./.test(sist()), sist().split('signal ')[1]);
  adb('logcat', '-c');
  tap(feil);
  await vent(700);
  const under = alarm();
  await til('varselet er ferdig', nye, 15);
  skal('«Prøv varslene» spiller hele varselet på høyeste volum, og setter det tilbake', under === ALARM && alarm() === 2 && /signal feil spilt=true ristet=true volum=100 kanal=alarm slutt=tid/.test(sist()), sist().split('signal ')[1]);
  tap(post); await vent(2500); tap(tittel); await vent(1000);
  skal('et trykk på skjermen stopper varselet med en gang', /slutt=trykk/.test(sist()) && alarm() === 2, sist().split('signal ')[1]);
  tap(post); await vent(2500); sh('input keyevent 25'); await vent(1000);
  skal('knappen for volum på siden stopper det også', /slutt=lydknapp/.test(sist()) && alarm() === 2, `${sist().split('signal ')[1]}, alarm ${alarm()}`);
  prov(`touch /data/data/${ID}/files/prove-hodetelefoner; chmod 644 /data/data/${ID}/files/prove-hodetelefoner`);
  tap(post); await vent(2500);
  const iOret = alarm();
  tap(tittel); await vent(1000);
  skal('med hodetelefoner skrus ikke volumet opp', iOret === 2 && /spilt=true.*kanal=hode/.test(sist()), sist().split('signal ')[1]);
  tap(post); await vent(3000); prov(`rm /data/data/${ID}/files/prove-hodetelefoner`); await vent(3000);
  const uten = alarm();
  tap(tittel); await vent(1000);
  skal('tas hodetelefonene ut midt i, går resten i høyttaleren', uten === ALARM && /kanal=alarm/.test(sist()) && alarm() === 2, sist().split('signal ')[1]);
  // Trinnene. Android selv sier hvor høyt appen spiller, i desibel
  const flinger = () => { const t = prov('dumpsys media.audio_flinger'), nr = pid(`${ID}:lop`); return { t, db: t.split('\n').filter(l => new RegExp(`\\byes\\s+${nr}\\b`).test(l)).map(l => /\b44100\s+\S+\s+\S+\s+\S+\s+(\S+)\s+(\S+)/.exec(l)).filter(Boolean).map(m => Math.max(...m.slice(1).map(Number).filter(n => n <= 0).map(n => -n)) * -1)[0] }; };
  const maalt = [];
  for (const [ord, navn] of [['Lav', 'lav'], ['Middels', 'middels'], ['Høy', 'hoy'], ['Høyest', 'hoyest']]) {
    const k = knapp(ord), foer = nye();
    tap(k); await vent(500);
    const f = flinger(), hevet = alarm();
    await til(`${ord} er spilt`, () => nye() > foer, 10);
    maalt.push({ navn, db: f.db, ok: hevet === ALARM && alarm() === 2 && new RegExp(`signal post spilt=true ristet=false .*slutt=tid sek=[23]\\..* lyd=${navn} `).test(sist()) });
    if (navn === 'lav') { fs.writeFileSync(path.join(ut, 'lydstyrke.txt'), f.t); bilde('26-lav'); }
  }
  skal('hvert trinn spilles kort med en gang det velges', maalt.every(q => q.ok), maalt.map(q => `${q.navn} ${q.ok}`).join(', '));
  skal('hvert trinn er et ulikt nivå, målt i Android', maalt.every((q, i) => Number.isFinite(q.db) && (!i || q.db > maalt[i - 1].db + 5)), maalt.map(q => `${q.navn} ${q.db} dB`).join(', '));
  for (const [ord, navn, ristet] of [['Rolig', 'rolig', true], ['Av', 'av', false], ['Kraftig', 'kraftig', true]]) {
    const foer = nye();
    tap(knapp(ord));
    await til(`${ord} er prøvd`, () => nye() > foer, 10);
    skal(`ristingen «${ord}» kjennes med en gang`, new RegExp(`ristet=${ristet} .*kanal=ingen.* risting=${navn}$`).test(sist().trim()), sist().split('signal ')[1]);
  }
  tap(knapp('Av')); await vent(2500); tap(knapp('Lav')); await vent(2500);
  skal('lav lyd uten risting: siden sier at det er lett å gå forbi en post', skjerm().some(q => q.tekst.startsWith('Lav lyd og ingen risting')));
  bilde('27-lav-uten-risting');
  tap(knapp('Kraftig')); await vent(2500);
  skal('og beskjeden er borte igjen', !skjerm().some(q => q.tekst.startsWith('Lav lyd og ingen risting')));
  tap(knapp('Høyest')); await vent(2500);
  prov('cmd notification set_dnd none');
  tap(post); await vent(2500); tap(tittel); await vent(1000);
  si(`helt stille «Ikke forstyrr»: ${sist().split('signal ')[1]}`);
  prov('cmd notification set_dnd off');
  tap(post); await vent(2500);
  const for_ = alarm();
  sh(`kill -9 ${pid(`${ID}:lop`)}`);
  await vent(1500);
  valg();
  await vent(3000);
  skal('stoppes appen midt i et varsel, settes volumet tilbake når den starter igjen', for_ === ALARM && alarm() === 2, `${for_}, så ${alarm()}`);
  sh(`am start -W -n ${ID}/${KODE}.Skall`);
  await vent(2000);
  sh(`am start -W -a android.intent.action.APPLICATION_PREFERENCES -p ${ID}`);
  await vent(2000);
  skal('Android sine innstillinger for appen finner siden', !!knapp('Prøv varslene'));
});

await del('Valget gjelder i løpet, med låst skjerm', async () => {
  prov('cmd media_session volume --stream 4 --set 2');
  sh(`am start -W -n ${ID}/${KODE}.Varselvalg`);
  await vent(2000);
  for (const ord of ['Middels', 'Rolig']) { const k = skjerm().find(q => q.tekst === ord); sh(`input tap ${k.x} ${k.y}`); await vent(3000); }
  sh('input keyevent 4');
  sh(`am start -W -n ${ID}/${KODE}.Skall`);
  klar(0);
  await gaaTil(HAV, 'document.documentElement.dataset.klar');
  if (await js(`document.title === 'slutt'`)) await js(`document.querySelector('#igjen').click()`);
  const sier = await js(`new Promise(ok => { const f = okartApp.onmessage; okartApp.onmessage = h => { const m = JSON.parse(h.data); if (m.id === 77) ok(m.data.volum); else f(h); }; okartApp.postMessage(JSON.stringify({ v: 1, id: 77, hva: 'lop.klar', data: {} })); })`);
  skal('siden får volumet til trinnet som er valgt', sier === 50, sier);
  loper.stopp = 23; // blir stående ved post 1. Appen tar posten to til tre meter før, og løperen må være godt innenfor de åtte meterne som teller som å stå der
  await start();
  await skjermAv();
  let hoyest = 0;
  await til('post 1', () => { hoyest = Math.max(hoyest, alarm()); return tatt() >= 1; }, 90);
  await til('varselet er ferdig', () => logg().some(q => /signal post /.test(q)), 20);
  await vent(12_000);
  const alle = logg().filter(q => /signal post /.test(q)), l = alle[0];
  skal('den som står ved posten, får varselet én gang til, og ikke mer', alle.length === 2 && /slutt=tid/.test(alle[1]), alle.map(q => q.split('signal ')[1]).join(' | '));
  skal('med låst skjerm går varselet på det valgte trinnet, og rister rolig', /spilt=true ristet=true volum=100 kanal=alarm .*lyd=middels risting=rolig/.test(l) && alarm() === 2, l.split('signal ')[1]);
  await skjermPaa();
  await js(`document.querySelector('#slutt').click()`);
  await vent(12_000);
  prov(`rm /data/data/${ID}/files/varselvalg`);
});

await del('Den ekte appen', async () => {
  adb('install', '-r', ekte);
  sh(`am start -W -n ${FAST}/${KODE}.Skall`);
  await vent(12_000);
  bilde('24-den-ekte-appen');
  skal('den ekte appen starter', !!pid(FAST) && skjerm().length > 0);
});

// ---------- til slutt ----------
slutt();
function slutt() {
  fs.writeFileSync(path.join(ut, 'stoppet.txt'), prov(`dumpsys activity exit-info ${ID}`)); // hver gang Android har stoppet en av prosessene våre, og hvorfor
  const alt = adb('logcat', '-d', '-v', 'time').toString().split('\n');
  const vaare = alt.filter(l => /okart/i.test(l));
  fs.writeFileSync(path.join(ut, 'logcat.txt'), alt.filter(l => /okart|AndroidRuntime|AudioHardening|chromium|ActivityManager.*(kill|freez|Foreground)/i.test(l)).slice(-5000).join('\n'));
  skal('appen krasjet aldri', !alt.some(l => /AndroidRuntime.*Process: no\.stromberg|ANR in no\.stromberg/.test(l)) && !/reason=\d+ \((CRASH|ANR|APP CRASH)/.test(prov(`dumpsys activity exit-info ${ID}`))); // prøveverktøyet til Android krasjer av og til selv. Det er ikke oss;
  skal('stedet står aldri i loggen', !vaare.some(l => /\/okart/.test(l) && /-27\.4|65\.11/.test(l)));
  si(`punkter emulatoren ikke tok: ${feilet}`);
  const ok = krav.every(k => k[1]);
  const tekst = `### ${versjon}\n\n| | Krav | Målt |\n|---|---|---|\n${krav.map(([k, b, m]) => `| ${b ? 'ja' : '**NEI**'} | ${k} | ${m.replaceAll('|', '·')} |`).join('\n')}\n`;
  console.log(tekst);
  fs.writeFileSync(path.join(ut, 'resultat.md'), tekst);
  if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tekst}\n`);
  process.exit(ok ? 0 : 1);
}
