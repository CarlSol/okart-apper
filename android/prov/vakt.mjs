// Prøver vakten til en trener med prøveutgaven i emulator: alarmen med telefonen låst, i dyp hvile, på lydløs, uten nett, etter at appen er drept, etter at telefonen er slått av og på, og med to trenere. Måler tiden fra tjeneren har alarmen til den er hørt.
// node android/prov/vakt.mjs <okart-prove.apk> <mappe til resultatet>
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';
import { BILLETT, Vakttjener } from './vakt-tjener.mjs';
import { ro } from './ro.mjs';

const [prove, ut] = process.argv.slice(2);
if (!prove || !ut) throw new Error('Bruk: vakt.mjs <okart-prove.apk> <mappe>');
const ID = `${/^okart\.id=(.+)$/m.exec(fs.readFileSync(new URL('../gradle.properties', import.meta.url), 'utf8'))[1].trim()}.prove`, KLASSE = 'no.stromberg.okart.app', VAAR = 'https://omap.stromberg.no', PORT = 8768, MAPPE = `/data/data/${ID}/files`, SIDE = `${VAAR}/bro/prove/trygg.html`, STI = '/trygg/trener?t=3';
fs.mkdirSync(ut, { recursive: true });
const tjener = new Vakttjener();
await tjener.lytt(PORT);

// ---------- telefonen ----------
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 90_000 }), sh = k => adb('shell', k).toString().trim(), prov = k => { try { return sh(k); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = t => console.log(`${new Date().toISOString().slice(11, 19)} ${t}`), bilde = navn => fs.writeFileSync(path.join(ut, `${navn}.png`), adb('exec-out', 'screencap', '-p'));
const skjerm = () => { prov('rm -f /sdcard/skjerm.xml; uiautomator dump /sdcard/skjerm.xml'); return [...prov('cat /sdcard/skjerm.xml').matchAll(/<node [^>]*?text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/g)].map(([, tekst, a, b, c, d]) => ({ tekst, x: (+a + +c) >> 1, y: (+b + +d) >> 1 })); };
async function til(hva, f, sekunder = 30) { for (let i = 0; i < sekunder * 5; i++) { const s = await f(); if (s) return s; await vent(200); } throw new Error(`Ventet ${sekunder} s på: ${hva}`); }
const KODE = '4827'; let laast = false;
/** Slukker og låser med kode, som en ekte telefon. */
const skjermAv = async () => { if (!laast) { prov('settings put secure lock_screen_lock_after_timeout 0'); prov('settings put secure lockscreen.power_button_instantly_locks 1'); si(`skjermlås: ${prov(`locksettings set-pin ${KODE}`)}`); laast = true; } sh('input keyevent 223'); await vent(2500); }, vekk = async () => { sh('input keyevent 224'); await vent(1200); }, erLaast = () => /deviceLocked=1/.test(prov('dumpsys trust')), laasOpp = async () => { if (laast) { prov(`locksettings clear --old ${KODE}`); laast = false; } await vekk(); prov('wm dismiss-keyguard'); await vent(1500); };
const nett = async paa => { sh(`cmd connectivity airplane-mode ${paa ? 'disable' : 'enable'}`); si(paa ? 'nettet er på' : 'flymodus'); };
const pid = navn => prov(`pidof ${navn}`).split(' ')[0], vakt = () => pid(`${ID}:vakt`), fremst = () => /VaktTjeneste[^]*?isForeground=true/.test(prov(`dumpsys activity services ${ID}`));
const varslene = () => [...prov('dumpsys notification --noredact').matchAll(new RegExp(`NotificationRecord\\([^)]*pkg=${ID.replaceAll('.', '\\.')} [^]*?android\\.title=\\w+ \\(([^\\n]*)\\)[^]*?android\\.text=\\w+ \\(([^\\n]*)\\)`, 'g'))].map(m => `${m[1]} · ${m[2]}`);
const logg = () => prov('logcat -d -v time -s okart:I').split('\n').filter(l => l.includes('/okart')), lyder = (hva, fra = 0) => logg().slice(fra).filter(l => l.includes(`vaktlyd ${hva} spilt`));
const NIVAA = () => Number(sh('getprop ro.build.version.sdk'));
async function rot() { for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } } await vent(3000); adb('wait-for-device'); }

// ---------- siden ----------
async function js(kode) {
  adb('forward', 'tcp:9333', `localabstract:webview_devtools_remote_${pid(ID)}`);
  const side = (await (await fetch('http://127.0.0.1:9333/json')).json()).find(s => s.type === 'page'), ws = new WebSocket(side.webSocketDebuggerUrl);
  await new Promise((ja, nei) => { ws.onopen = ja; ws.onerror = () => nei(new Error('Får ikke kontakt med siden')); });
  try {
    const { result, error } = await new Promise((ja, nei) => { ws.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id === 1) ja(m); }; ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: kode, awaitPromise: true, returnByValue: true } })); setTimeout(() => nei(new Error('Siden svarte ikke')), 20_000); });
    if (error || result.exceptionDetails) throw new Error(error?.message ?? result.exceptionDetails.exception?.description);
    return result.result.value;
  } finally { ws.close(); }
}
const jsEller = async k => { try { return await js(k); } catch { return null; } };
let nummer = 9000;
/** Et kall på broen, slik siden til treneren gjør det. Gir svaret, eller ordet for nei. */
const bro = (hva, data = {}) => js(`new Promise(ok => { const f = okartApp.onmessage; okartApp.onmessage = h => { const m = JSON.parse(h.data); if (m.id === ${++nummer}) { okartApp.onmessage = f; ok(m.ok ? m.data : m.feil); } else f?.(h); }; okartApp.postMessage(${JSON.stringify(JSON.stringify({ v: 1, id: nummer, hva, data }))}); })`);
async function side() { await til('siden er åpen', async () => { if (!await jsEller(`location.href === ${JSON.stringify(SIDE)} && document.documentElement.dataset.klar`)) { sh(`am start -W -a android.intent.action.VIEW -d '${SIDE}' -n ${ID}/${KLASSE}.Skall`); await vent(3000); } return jsEller(`location.href === ${JSON.stringify(SIDE)} && document.documentElement.dataset.klar`); }, 60); }

// ---------- resultatene ----------
const krav = [], tider = {};
const skal = (navn, ok, maalt = '') => { krav.push([navn, !!ok, String(maalt)]); si(`${ok ? 'ja ' : 'NEI'} ${navn}${maalt === '' ? '' : `: ${maalt}`}`); };
/** Hver del begynner med telefonen, tjeneren og vakten i samme stand. */
async function frisk() {
  for (const k of ['cmd statusbar collapse', 'cmd notification set_dnd off', 'dumpsys deviceidle unforce', 'cmd media_session volume --stream 4 --set 1', 'cmd media_session volume --stream 3 --set 3']) prov(k);
  if (prov('settings get global airplane_mode_on') === '1') await nett(true);
  tjener.ferdig(); Object.assign(tjener, { slutt: null, andre: 1 });
  await laasOpp();
  await side();
  if ((await bro('vakt.tilstand')).hva === 'av' || !vakt() || !(await bro('vakt.tilstand')).prov) await paa();
  await til('vakten har kontakt', async () => (await bro('vakt.tilstand')).hva === 'vakt', 40);
  adb('logcat', '-c');
}
/** Slår på vakten, og bekrefter prøvealarmen med knappen i varselet. */
async function paa() {
  await bro('vakt.start', { billett: BILLETT, id: 3, navn: false, adresse: STI });
  await til('tjeneren har hørt fra vakten', () => tjener.kall.length, 20);
  await bro('vakt.prov');
  await vent(1500);
  prov('cmd statusbar expand-notifications');
  await trykk('Jeg hørte den');
  prov('cmd statusbar collapse');
  await til('prøvealarmen er bekreftet', () => tjener.kall.at(-1).hort, 15);
}
async function trykk(ord, forsok = 6) {
  for (let i = 0; i < forsok; i++) { const q = skjerm().find(v => v.tekst.toLowerCase() === ord.toLowerCase()); if (q) { sh(`input tap ${q.x} ${q.y}`); return; } await vent(1000); }
  throw new Error(`Fant ikke «${ord}» på skjermen: ${skjerm().map(q => q.tekst).filter(Boolean).slice(0, 20).join(' | ')}`);
}
async function del(navn, f, ny = true) {
  si(`---------- ${navn}`);
  try { if (ny) await frisk(); await f(); } catch (e) { skal(navn, false, e.message.split('\n')[0]); console.log(e.stack); try { const fil = `feil-${navn.replace(/\W+/g, '-')}`; bilde(fil); fs.writeFileSync(path.join(ut, `${fil}.txt`), `${varslene().join('\n')}\n${logg().join('\n')}\n${prov(`dumpsys activity exit-info ${ID}`)}\n${prov('logcat -d -v time | tail -2000')}`); } catch { /* emulatoren svarer ikke */ } }
}
/** ms fra tjeneren har alarmen til telefonen har sagt at lyden er hørt. */
const maal = async (sekunder = 40) => { const a = tjener.alarm(); await til('alarmen er hørt', () => a.fatt, sekunder); return [a, a.fatt - a.tid]; };
const s = ms => (ms / 1000).toFixed(1);

await rot();
si(`Android ${sh('getprop ro.build.version.release')}, nivå ${NIVAA()}`);
for (const k of ['settings put global stay_on_while_plugged_in 0', 'settings put system screen_off_timeout 600000', 'dumpsys battery unplug']) prov(k);
await ro(prov, si, NIVAA());
adb('install', '-r', '-g', prove);
if (NIVAA() >= 37) prov('cmd audio set-enable-hardening throw'); // stum lyd fra bakgrunnen blir en feil vi ser
sh(`am start -W -n ${ID}/${KLASSE}.Skall`);
await vent(4000);
sh(`am force-stop ${ID}`);
sh(`mkdir -p ${MAPPE} && echo http://10.0.2.2:${PORT} > ${MAPPE}/prove-tjener && touch ${MAPPE}/prove-side && chown $(stat -c %u:%g /data/data/${ID}) ${MAPPE} ${MAPPE}/prove-* && restorecon -R ${MAPPE}`);
const MAKS = Number(/\.\.(\d+)\]/.exec(prov('cmd media_session volume --stream 4 --get'))?.[1]), alarm = () => Number(/volume is (\d+)/.exec(prov('cmd media_session volume --stream 4 --get'))?.[1]);

await del('Vakten slås på, og prøvealarmen må høres', async () => {
  await side();
  skal('siden får vite at appen kan vakten', await js('window.kan.vakt') === 1);
  skal('en adresse som ikke er vår, avvises', await bro('vakt.start', { billett: BILLETT, id: 3, navn: false, adresse: 'https://example.com/' }) === 'ugyldig' && !fremst());
  await bro('vakt.start', { billett: BILLETT, id: 3, navn: false, adresse: STI });
  await til('tjeneren har hørt fra vakten', () => tjener.kall.length, 20);
  skal('før prøvealarmen er hørt, vet tjeneren at vakten ikke er på', tjener.kall.at(-1).hort === false && fremst());
  prov('cmd media_session volume --stream 4 --set 1');
  await bro('vakt.prov');
  await vent(1500);
  const under = alarm();
  prov('cmd statusbar expand-notifications'); await vent(1500); bilde('01-provealarmen');
  await trykk('Jeg hørte den');
  prov('cmd statusbar collapse');
  await til('prøvealarmen er bekreftet', () => tjener.kall.at(-1).hort, 15);
  await vent(4000);
  skal('prøvealarmen går på høyeste volum, og volumet settes tilbake', under === MAKS && alarm() === 1, `${under} av ${MAKS}, så ${alarm()}`);
  skal('varselet sier hvor mange som er ute', varslene().some(v => v.startsWith('Vakt på. 4 ute.')), varslene().join(' | '));
}, false);

await del('Låst skjerm og dyp hvile', async () => {
  await skjermAv();
  si(prov('dumpsys deviceidle force-idle deep'));
  const fra = tjener.kall.length, foer = Date.now();
  await vent(65_000);
  const k = tjener.kall.slice(fra).map(q => q.kom), hull = k.slice(1).map((v, i) => v - k[i]);
  skal('den spør hvert tiende sekund i dyp hvile', k.length >= 5 && Math.max(...hull) <= 13_000, `${k.length} ganger på ${s(Date.now() - foer)} s, lengst ${s(Math.max(...hull))} s mellom to`);
  const maalt = [];
  for (const pause of [0, 3000, 6000, 9000]) { // på ulike tidspunkter mellom to spørsmål
    await vent(pause);
    const [a, ms] = await maal();
    maalt.push(ms);
    tjener.svar(a.id, 'Anne', false, 'kommer'); await vent(6000); tjener.ferdig(); await vent(11_000);
  }
  tider['låst og i dyp hvile'] = maalt;
  skal('alarmen høres innen 15 sekunder', maalt.every(v => v <= 15_000), maalt.map(s).join(', '));
  skal('i alarmkanalen på høyeste volum, selv om den sto på det laveste', lyder('alarm').length >= 4 && lyder('alarm').every(l => /spilt=true/.test(l) && Number(/volum=(\d+)/.exec(l)[1]) === MAKS) && alarm() === 1, lyder('alarm').map(l => l.split('alarm ')[1]).join(' | '));
});

await del('Ett trykk på låst skjerm svarer barnet', async () => {
  await skjermAv();
  const [a] = await maal();
  await vent(18_000);
  const ganger = logg().filter(l => /vaktlyd alarm hørt/.test(l)).length;
  skal('alarmen gjentas til noen svarer', ganger >= 2, `${ganger} ganger på 18 s`);
  await vekk();
  bilde('02-last-skjerm');
  skal('navnet på barnet er skjult', varslene().some(v => v.startsWith('Et barn trenger hjelp')) && !varslene().some(v => v.includes('Rev')), varslene().join(' | '));
  await trykk('Vi kommer');
  await til('tjeneren har svaret', () => a.sett, 12);
  skal('ett trykk gir barnet svar, også med låst telefon', a.sett.svar === 'kommer' && a.sett.meg && erLaast(), prov('dumpsys trust').match(/deviceLocked=\d/)?.[0]);
  await skjermAv();
  await vent(3000);
  const etter = logg().filter(l => /vaktlyd alarm hørt/.test(l)).length;
  await vent(20_000);
  skal('og så er det stille', logg().filter(l => /vaktlyd alarm hørt/.test(l)).length === etter);
});

await del('To trenere', async () => {
  await skjermAv();
  const [a] = await maal(), hort = () => logg().filter(l => /vaktlyd alarm hørt/.test(l)).length;
  tjener.svar(a.id, 'Anne', false, 'sett'); // hun stopper bare lyden hos seg selv
  await vent(7000);
  const foer = hort();
  await vent(20_000);
  skal('stopper den andre bare lyden, ringer det videre her', hort() - foer >= 2, `${hort() - foer} ganger på 20 s`);
  tjener.svar(a.id, 'Anne', false, 'kommer');
  await vent(8000);
  const etter = hort();
  await vent(20_000);
  skal('svarer den andre barnet, blir det stille her', hort() === etter);
  tjener.ferdig(); tjener.andre = 0;
  await til('varselet sier at treneren er alene', () => varslene().some(v => v.includes('Bare du har vakten.')), 25);
  skal('er treneren alene om vakten, står det', true);
});

await del('Lyden stoppes med knappen på siden, uten at barnet har fått svar', async () => {
  await skjermAv();
  const [a] = await maal();
  await til('alarmen spilles', () => alarm() === MAKS, 20);
  await vekk(); // med skjermen helt av bruker ikke Android knappen til noe
  sh('input keyevent 25');
  await til('tjeneren vet at lyden er stoppet', () => a.sett, 12);
  skal('barnet står fortsatt uten svar', a.sett.svar === null);
  await vent(75_000);
  skal('treneren blir minnet på det etter ett minutt', lyder('minn').length >= 1 && varslene().some(v => /har ikke fått svar|Ingen har svart/.test(v)), varslene().join(' | '));
});

await del('Lydløs', async () => {
  prov('cmd notification set_dnd alarms');
  await skjermAv();
  const [a, ms] = await maal();
  tider['«Ikke forstyrr» med bare alarmer'] = [ms];
  skal('«Ikke forstyrr» med alarmer: den høres', a.fatt);
  tjener.svar(a.id, 'Anne', false, 'kommer'); await vent(6000); tjener.ferdig();
  prov('cmd notification set_dnd none');
  await til('tjeneren vet at telefonen er lydløs', () => tjener.kall.at(-1).hores === 'lydlos', 15);
  skal('helt stille: tjeneren og treneren får vite det', varslene().some(v => v.startsWith('Du hører ikke alarmene')), varslene().join(' | '));
  const b = tjener.alarm();
  await vent(25_000);
  skal('og en alarm som ikke høres, blir ikke meldt som hørt', b.fatt === null);
  prov('cmd notification set_dnd off');
  await til('den høres så snart telefonen slipper den gjennom', () => b.fatt, 45);
});

await del('Uten nett', async () => {
  await skjermAv();
  prov('dumpsys deviceidle force-idle deep');
  await nett(false);
  const av = Date.now();
  await til('varselet sier det', () => varslene().some(v => v.startsWith('Du får ikke alarmer nå')), 60);
  const teksten = Date.now() - av;
  await til('lyden sier det', () => lyder('borte').length, 80);
  const lyden = Date.now() - av;
  tider['uten nett, til lyden'] = [lyden];
  skal('treneren får vite at telefonen ikke får alarmer, med lyd', teksten <= 45_000 && lyden <= 80_000, `teksten etter ${s(teksten)} s, lyden etter ${s(lyden)} s`);
  await vekk(); bilde('03-uten-nett'); await skjermAv();
  const a = tjener.alarm(), paa_ = Date.now();
  await nett(true);
  await til('alarmen kom da nettet kom', () => a.fatt, 60);
  tider['fra nettet er tilbake'] = [a.fatt - paa_];
  skal('alarmen som kom imens, høres når nettet er tilbake', a.fatt - paa_ <= 40_000, `${s(a.fatt - paa_)} s etter at flymodus ble slått av`);
  // Svaret uten nett
  await nett(false);
  await vekk();
  await vent(2000);
  await trykk('Vi kommer');
  await skjermAv();
  await til('treneren får vite at svaret ikke er sendt', () => lyder('ikke_sendt').length, 50);
  skal('et svar uten nett er ikke sendt, og det høres', a.sett === null);
  await nett(true);
  await til('svaret kommer fram', () => a.sett, 60);
  skal('svaret sendes når nettet er tilbake', a.sett.svar === 'kommer');
});

await del('Appen drept', async () => {
  await skjermAv();
  const gammel = vakt(), fra = Date.now(), n = tjener.kall.length;
  const a = tjener.alarm();
  sh(`kill -9 ${gammel}`);
  prov(`kill -9 ${pid(ID)}`);
  await til('vakten spør igjen', () => tjener.kall.length > n + 1 || a.fatt, 90);
  await til('alarmen er hørt', () => a.fatt, 60);
  tider['appen drept'] = [a.fatt - fra];
  skal('Android starter vakten igjen, og alarmen høres før tjeneren regner den som borte', vakt() !== gammel && fremst() && a.fatt - fra <= 40_000, `${s(a.fatt - fra)} s`);
  skal('prøvealarmen er fortsatt bekreftet', tjener.kall.at(-1).hort === true);
});

await del('Telefonen slås av og på', async () => {
  const fra = Date.now();
  adb('reboot');
  await vent(20_000);
  const n = tjener.kall.length; // det siste kallet før den slo seg av, teller ikke
  adb('wait-for-device');
  await til('telefonen er på igjen', () => { try { return sh('getprop sys.boot_completed') === '1'; } catch { return false; } }, 240);
  const oppe = Date.now();
  await til('vakten spør igjen av seg selv', () => tjener.kall.length > n, 120);
  tider['telefonen slått på, til vakten spør'] = [tjener.kall[n].kom - oppe];
  await rot();
  const [, ms] = await maal(60);
  skal('vakten går igjen av seg selv når telefonen er slått på', fremst(), `${s(tjener.kall[n].kom - oppe)} s etter at Android var klar, ${s(tjener.kall[n].kom - fra)} s etter at den ble slått av. Alarmen hørtes etter ${s(ms)} s`);
  prov('settings put system screen_off_timeout 600000');
});

await del('Treningen er slutt', async () => {
  await skjermAv();
  tjener.slutt = 'ferdig';
  await til('alt er slettet', () => !prov(`ls ${MAPPE}/vakt 2>/dev/null`), 25);
  await vent(10_000);
  skal('treneren får vite at vakten er av, og billetten er slettet', lyder('slutt').length === 1 && !fremst() && varslene().some(v => v.startsWith('Vakten er av')), varslene().join(' | '));
  const n = tjener.kall.length;
  await vent(20_000);
  skal('ingenting sendes etterpå', tjener.kall.length === n);
});

// ---------- til slutt ----------
skal('tjeneren fikk aldri et kall den ikke kunne lese', !tjener.feil.length, [...new Set(tjener.feil)].join(', '));
const alt = adb('logcat', '-d', '-v', 'time').toString().split('\n');
fs.writeFileSync(path.join(ut, 'logcat.txt'), alt.filter(l => /okart|AndroidRuntime|AudioHardening|ActivityManager.*(kill|freez|Foreground)/i.test(l)).slice(-5000).join('\n'));
skal('appen krasjet aldri', !alt.some(l => /AndroidRuntime.*Process: no\.stromberg|ANR in no\.stromberg/.test(l)) && !/reason=\d+ \((CRASH|ANR|APP CRASH)/.test(prov(`dumpsys activity exit-info ${ID}`)));
skal('navn, billetter og alarmer står aldri i loggen', !alt.some(l => /\/okart/.test(l) && /Rev|v3-|hjelp-7/.test(l)));
const tekst = `### Vakten, Android ${sh('getprop ro.build.version.release')}\n\n| | Krav | Målt |\n|---|---|---|\n${krav.map(([k, b, m]) => `| ${b ? 'ja' : '**NEI**'} | ${k} | ${m.replaceAll('|', '·')} |`).join('\n')}\n\n| Tid til alarmen er hørt | Sekunder |\n|---|---|\n${Object.entries(tider).map(([k, v]) => `| ${k} | ${v.map(s).join(', ')} |`).join('\n')}\n`;
console.log(tekst);
fs.writeFileSync(path.join(ut, 'resultat.md'), tekst);
if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tekst}\n`);
process.exit(krav.every(k => k[1]) ? 0 : 1);
