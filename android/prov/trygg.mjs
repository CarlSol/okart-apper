// Prøver Trygg trening med prøveutgaven i emulator, mot en liksom-tjener på denne maskinen: telefonen låst, dekningen borte, appen drept, telefonen slått av og på, klokka stilt, et løp samtidig, hjelp, og nei midt i.
// node android/prov/trygg.mjs <okart-prove.apk> <mappe til resultatet>
import fs from 'node:fs';
import path from 'node:path';
import { execFile, execFileSync } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';
import { KODE, Tjener } from './trygg-tjener.mjs';
import { ro } from './ro.mjs';

const [prove, ut] = process.argv.slice(2);
if (!prove || !ut) throw new Error('Bruk: trygg.mjs <okart-prove.apk> <mappe>');
const ID = `${/^okart\.id=(.+)$/m.exec(fs.readFileSync(new URL('../gradle.properties', import.meta.url), 'utf8'))[1].trim()}.prove`, KLASSE = 'no.stromberg.okart.app', VAAR = 'https://omap.stromberg.no';
const PORT = 8766, MAPPE = `/data/data/${ID}/files`, LOP = JSON.parse(fs.readFileSync(new URL('../../felles/spor/lop.json', import.meta.url), 'utf8')).lop[0].punkter;
fs.mkdirSync(ut, { recursive: true });
const tjener = new Tjener();
await tjener.lytt(PORT);

// ---------- telefonen ----------
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 90_000 });
const sh = k => adb('shell', k).toString().trim(), prov = k => { try { return sh(k); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = t => console.log(`${new Date().toISOString().slice(11, 19)} ${t}`), bilde = navn => fs.writeFileSync(path.join(ut, `${navn}.png`), adb('exec-out', 'screencap', '-p'));
function skjerm() {
  prov('uiautomator dump /sdcard/skjerm.xml');
  return [...prov('cat /sdcard/skjerm.xml').matchAll(/<node [^>]*?text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/g)].map(([, tekst, a, b, c, d]) => ({ tekst, x: (+a + +c) >> 1, y: (+b + +d) >> 1 }));
}
const staar = ord => skjerm().find(q => q.tekst.startsWith(ord));
async function til(hva, f, sekunder = 30) { for (let i = 0; i < sekunder * 2; i++) { const s = await f(); if (s) return s; await vent(500); } throw new Error(`Ventet ${sekunder} s på: ${hva}`); }
const skjermAv = async () => { sh('input keyevent 223'); await vent(1500); }, skjermPaa = async () => { sh('input keyevent 224'); await vent(1000); prov('wm dismiss-keyguard'); await vent(1500); const henger = skjerm(), vent_ = henger.some(q => /^System UI isn/.test(q.tekst)) && henger.find(q => q.tekst === 'Wait'); if (vent_) { si('System UI i emulatoren hang'); sh(`input tap ${vent_.x} ${vent_.y}`); await vent(2000); } };
const nett = async paa => { sh(`cmd connectivity airplane-mode ${paa ? 'disable' : 'enable'}`); si(paa ? 'nettet er på' : 'flymodus'); await vent(3000); };
const pid = navn => prov(`pidof ${navn}`).split(' ')[0], trygg = () => pid(`${ID}:trygg`);
const filer = () => prov(`ls ${MAPPE}/trygg ${MAPPE}/trygg/ko`).split('\n').map(l => l.trim()).filter(l => l && !l.endsWith(':') && l !== 'ko' && !l.startsWith('ls'));
const koen = () => prov(`ls ${MAPPE}/trygg/ko`).split('\n').filter(l => /^\d+$/.test(l.trim())).length;
const varselet = () => [...prov(`dumpsys notification --noredact`).matchAll(new RegExp(`NotificationRecord\\([^)]*pkg=${ID.replaceAll('.', '\\.')} [^]*?android\\.title=\\w+ \\(([^\\n]*)\\)[^]*?android\\.text=\\w+ \\(([^\\n]*)\\)`, 'g'))].map(m => `${m[1]} · ${m[2]}`);
/** Det Trygg trening har brukt siden den startet. En emulator har ikke et ekte batteri, så strømmen må måles på en telefon. */
const bruk = () => { const p = trygg(), io = prov(`cat /proc/${p}/io`), t = prov(`cat /proc/${p}/stat`).split(') ')[1]?.split(' ') ?? []; return { skriv: Number(/syscw: (\d+)/.exec(io)?.[1]), byte: Number(/^write_bytes: (\d+)/m.exec(io)?.[1]), cpu: Number(t[11]) + Number(t[12]) }; };
const fremst = () => /TryggTjeneste[^]*?isForeground=true/.test(prov(`dumpsys activity services ${ID}`));
const logg = () => prov('logcat -d -v time -s okart:I').split('\n').filter(l => l.includes('/okart'));
const apne = (hva = 'Skall') => sh(`am start -W -n ${ID}/${KLASSE}.${hva}`);
const NIVAA = () => Number(sh('getprop ro.build.version.sdk'));
async function rot() { for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } } await vent(3000); adb('wait-for-device'); }

// ---------- siden ----------
async function js(kode) {
  adb('forward', 'tcp:9333', `localabstract:webview_devtools_remote_${pid(ID)}`);
  const sider = (await (await fetch('http://127.0.0.1:9333/json')).json()).filter(s => s.type === 'page'), side = sider[0], ws = new WebSocket(side.webSocketDebuggerUrl);
  await new Promise((ja, nei) => { ws.onopen = ja; ws.onerror = () => nei(new Error('Får ikke kontakt med siden')); });
  try {
    const { result, error } = await new Promise((ja, nei) => { ws.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id === 1) ja(m); }; ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: kode, awaitPromise: true, returnByValue: true } })); setTimeout(() => nei(new Error('Siden svarte ikke')), 20_000); });
    if (error || result.exceptionDetails) throw new Error(`${error?.message ?? result.exceptionDetails.exception?.description ?? result.exceptionDetails.text} (kjørt i ${side.url}, åpne sider: ${sider.map(s => s.url).join(' ')})`);
    return result.result.value;
  } finally { ws.close(); }
}
const jsEller = async (k, ellers = null) => { try { return await js(k); } catch { return ellers; } };
/** Åpner siden slik en lenke gjør. Da legger også hjelpeskjermen til appen seg bort, som den kan ha vist fordi siden til barnet ikke er lagt ut ennå. */
async function side(adresse) {
  const der = () => jsEller(`location.href === ${JSON.stringify(adresse)} && document.documentElement.dataset.klar`);
  await til(`${adresse} er åpen`, async () => { if (!await der()) { sh(`am start -W -a android.intent.action.VIEW -d '${adresse}' -n ${ID}/${KLASSE}.Skall`); await vent(3000); } return der(); }, 60);
}
const PROVE = `${VAAR}/bro/prove/trygg.html`;
/** Det siden vet. I en ny emulator oppdaterer Google Play-tjenester seg selv, og Android stopper da alle apper med en nettvisning (se lop.mjs). Da åpnes siden igjen. Trygg trening går i en annen prosess, og merker det ikke. */
async function stand() { if (!pid(ID)) { si('Android stoppet skjermen. Åpner den igjen.'); await side(PROVE); } return jsEller('window.stand', {}); }
async function bli(kode) { await js(`window.nei = undefined; document.getElementById('kode').value = '${kode}'; document.getElementById('bli').click()`); return til('svar på koden', async () => { const n = await jsEller('window.nei === undefined ? 0 : [window.nei]'); return n || null; }); }

// ---------- barnet ----------
/** Går langs løypa i prøven, fram og tilbake, ett punkt i sekundet. */
const barn = { nr: 0, gaar: true, spor: LOP };
setInterval(() => {
  const n = barn.spor.length, i = barn.nr % (2 * n - 2), [, lon, lat] = barn.spor[i < n ? i : 2 * n - 2 - i];
  if (barn.gaar) barn.nr++;
  execFile('adb', ['-s', 'emulator-5554', 'emu', 'geo', 'fix', String(lon), String(lat), '10', '12'], { timeout: 5000 }, () => {});
}, 1000).unref();

// ---------- resultatene ----------
const krav = [];
const skal = (navn, ok, maalt = '') => { krav.push([navn, !!ok, String(maalt)]); si(`${ok ? 'ja ' : 'NEI'} ${navn}${maalt === '' ? '' : `: ${maalt}`}`); };
/** Hver del begynner med telefonen, tjeneren og appen i samme stand, så en del som ryker, ikke tar med seg resten. */
async function frisk() {
  for (const k of ['cmd statusbar collapse', 'dumpsys deviceidle unforce', `rm -f ${MAPPE}/prove-post ${MAPPE}/prove-travel`]) prov(k);
  if (prov('settings get global airplane_mode_on') === '1') await nett(true);
  await skjermPaa();
  if (tjener.hjelp) tjener.ferdigMedHjelpen();
  Object.assign(tjener, { paa: true, taus: false, inne: false, slutt: null, folger: 1 });
  barn.gaar = true;
  prov(`am force-stop ${ID}`);
  prov(`rm -rf ${MAPPE}/lop`);
  await vent(1000);
  apne();
  await side(PROVE);
  if (!['send', 'vent'].includes((await til('siden vet hvordan det står', () => jsEller('window.stand?.hva && window.stand'), 20)).hva)) { // den forrige delen rakk ikke å bli med
    si('telefonen er ikke med. Blir med på nytt.');
    tjener.numre.clear();
    const nei = (await bli(KODE))[0];
    if (nei) throw new Error(`ble ikke med: ${nei}`);
  }
  tjener.koblet = true;
  tjener.steder.clear();
  await til('telefonen sender', () => tjener.steder.size && fremst(), 90);
}
async function del(navn, f, ny = true) {
  si(`---------- ${navn}`);
  try { if (ny) await frisk(); await f(); } catch (e) { skal(navn, false, e.message.split('\n')[0]); console.log(e.stack); try { const fil = `feil-${navn.replace(/\W+/g, '-')}`; bilde(fil); fs.writeFileSync(path.join(ut, `${fil}.txt`), `${skjerm().map(q => q.tekst).join('\n')}\n${varselet().join('\n')}\n${logg().join('\n')}\n${prov(`dumpsys activity exit-info ${ID}`)}\n${prov('logcat -d -v time | tail -1500')}`); } catch { /* emulatoren svarer ikke */ } }
}
const sekHull = () => Math.round(tjener.hull()[0] / 100) / 10;

await rot();
si(`Android ${sh('getprop ro.build.version.release')}, nivå ${NIVAA()}`);
for (const k of ['settings put global stay_on_while_plugged_in 0', 'settings put system screen_off_timeout 600000', 'cmd location set-location-enabled true', 'dumpsys battery unplug', 'cmd media_session volume --stream 3 --set 12']) prov(k);
await ro(prov, si, NIVAA());
adb('install', '-r', '-g', prove); // -g: løperen har sagt ja. Spørsmålene prøves i lop.mjs
for (let i = 0; i < 60 && !/1 received|1 packets received/.test(prov('ping -c 1 -W 2 omap.stromberg.no')) && !/Active default network: \d/.test(prov('dumpsys connectivity')); i++) await vent(2000);
apne();
await vent(4000);
sh(`am force-stop ${ID}`);
sh(`mkdir -p ${MAPPE} && echo http://10.0.2.2:${PORT} > ${MAPPE}/prove-tjener && chown $(stat -c %u:%g /data/data/${ID}) ${MAPPE} ${MAPPE}/prove-tjener && restorecon -R ${MAPPE}`);
apne('Proveloype');
await til('appen er åpen', () => jsEller('document.documentElement.dataset.klar'), 90);

await del('Delen er av', async () => {
  await side(PROVE);
  skal('siden får vite at appen kan Trygg trening', await js('window.kan.trygg') === 1);
  skal('siden kan spille lyd uten at noen har trykket først', await js(`(async () => { const c = new AudioContext(); await new Promise(ok => setTimeout(ok, 500)); const s = c.state; c.close(); return s; })()`) === 'running');
  tjener.paa = false;
  skal('er delen av på tjeneren, starter ingenting', (await bli(KODE))[0] === 'stengt' && !filer().length && !fremst(), JSON.stringify(filer()));
  tjener.paa = true;
  if (NIVAA() >= 33) {
    sh(`pm revoke ${ID} android.permission.POST_NOTIFICATIONS`); // Android stopper appen når lov tas bort
    await vent(2000);
    apne();
    await side(PROVE);
    skal('uten lov til varsler blir telefonen ikke med', (await bli(KODE))[0] === 'varsler-nei' && !fremst());
    sh(`pm grant ${ID} android.permission.POST_NOTIFICATIONS`);
  }
  skal('en gal kode gir nei', (await bli('000000'))[0] === 'kode' && !fremst());
}, false);

await del('Fra kode til sending', async () => {
  tjener.paa = true; // den forrige kan ha stoppet midt i
  prov(`pm grant ${ID} android.permission.POST_NOTIFICATIONS`);
  await side(PROVE);
  skal('koden virker', (await bli(KODE))[0] === null);
  await til('telefonen venter', async () => (await stand()).hva === 'vent' && fremst());
  await vent(7000);
  skal('ingen steder før treneren har koblet telefonen', tjener.meldinger.length >= 2 && !tjener.feil.length && !tjener.steder.size, `${tjener.meldinger.length} meldinger`);
  tjener.koblet = true;
  await til('det første stedet', () => tjener.steder.size, 40);
  await til('siden vet det', async () => (await stand()).nytt);
  // Siden kan være åpnet på nytt siden sist, og teller da fra null
  for (let i = 0; i < 120 && !(await stand(), await jsEller('window.vink', 0)); i++) { if (i % 50 === 0) tjener.folger = tjener.folger ? 0 : 1; await vent(500); }
  skal('siden får et vink når noe er endret', await jsEller('window.vink', 0) > 0);
  tjener.folger = 1;
  const sendt = tjener.meldinger.length;
  await til('telefonen har fått vite at treneren er tilbake', () => tjener.meldinger.length >= sendt + 2, 60); // varselet på skjermen kan være fra før vinket, og svaret på den første meldingen kan være på vei
  await til('varselet er tilbake', () => varselet().some(v => v.startsWith('Treneren ser hvor du er')), 40);
  prov('cmd statusbar expand-notifications'); await vent(2000); bilde('01-varselet'); prov('cmd statusbar collapse');
  skal('varselet sier at treneren ser barnet, uten navn', varselet().some(v => /Treneren ser hvor du er · Foresatte også/.test(v)) && !varselet().some(v => /Far|Ulv/.test(v)), varselet().join(' | '));
}, false);

await del('Telefonen er låst, i dyp hvile', async () => {
  await skjermAv();
  si(prov('dumpsys deviceidle force-idle deep'));
  tjener.steder.clear();
  const fra = tjener.meldinger.length, foer = bruk();
  await vent(90_000);
  const etter = bruk();
  si(`Trygg trening på 90 s, låst: ${etter.skriv - foer.skriv} skrivinger, ${etter.byte - foer.byte} byte til disken, ${etter.cpu - foer.cpu} hundredels sekunder prosessor`);
  const n = tjener.meldinger.length - fra;
  skal('telefonen sender mens den er låst', n >= 4 && n <= 7 && sekHull() <= 10, `${n} meldinger på 90 s, ${tjener.steder.size} steder, lengst ${sekHull()} s mellom to`);
  barn.gaar = false;
  await vent(75_000);
  const stille = tjener.meldinger.length;
  await vent(100_000);
  skal('står barnet stille, sender den sjeldnere, og har fortsatt GPS', tjener.meldinger.length - stille <= 3 && tjener.meldinger.at(-1).g === 'god' && logg().some(l => l.includes('leting SPAR')), `${tjener.meldinger.length - stille} på 100 s`);
  barn.gaar = true;
  prov('dumpsys deviceidle unforce');
});

await del('Dekningen er borte, og appen drepes', async () => {
  // Barnet sto stille, og da måler telefonen bare hvert 20. sekund. Det er ikke noe hull, så vi teller fra den måler hvert sekund igjen
  await vent(25_000);
  await til('telefonen måler hvert sekund igjen', () => logg().findLast(l => l.includes('trygg leting'))?.includes('FULL'), 60);
  await vent(5000);
  const telles = Date.now();
  tjener.steder.clear();
  await vent(21_000);
  await nett(false);
  await vent(65_000);
  skal('varselet sier at treneren ikke ser barnet', varselet().some(v => v.startsWith('Ikke kontakt')), varselet().join(' | '));
  const for_ = koen(), gammel = trygg();
  const drept = Date.now();
  sh(`kill -9 ${gammel}`);
  si(`drepte prosessen med ${for_} i køen`);
  let svar = '';
  for (let i = 0; i < 60 && !svar; i++) { await vent(1000); svar = logg().findLast(l => l.includes('trygg etter stopp'))?.split('etter stopp: ')[1] ?? ''; }
  skal('køen er på telefonen når appen er drept', for_ >= 3 && koen() >= for_, `${for_} før, ${koen()} etter`);
  if (svar !== 'sender igjen') {
    await skjermPaa(); prov('cmd statusbar expand-notifications'); await vent(2000); bilde('02-telefonen-stoppet'); prov('cmd statusbar collapse');
    if (svar) skal('barnet får vite at appen ble stoppet', varselet().some(v => v.startsWith('Telefonen stoppet O-kart')), varselet().join(' | '));
    apne();
    await til('den går videre når appen åpnes', fremst, 40);
  }
  skal('den sender igjen etter at den ble drept', fremst(), svar === 'sender igjen' ? 'helt av seg selv' : `barnet måtte åpne appen (${svar || 'Android startet den ikke'})`);
  await skjermAv();
  await vent(25_000);
  const fra = tjener.meldinger.length, nyest = Math.max(...prov(`ls ${MAPPE}/trygg/ko`).split('\n').map(Number).filter(Boolean));
  await nett(true);
  await til('køen er tom', () => tjener.meldinger.length > fra && !koen(), 90);
  const nye = tjener.meldinger.slice(fra).map(m => m.n), eldre = nye.slice(1).filter(n => n <= nyest);
  skal('den nyeste kommer først, så resten fra den eldste', nye[0] >= nyest && eldre.every((n, i) => !i || n > eldre[i - 1]), nye.join(' '));
  // Et sted lagres med en gang det er tatt, og det tas ett hvert femte sekund. Så må GPS-en finne stedet på nytt. Alle andre hull er en feil
  const tid = [...tjener.steder.keys()].filter(t => t >= telles).sort((a, b) => a - b), hull = tid.slice(1).map((v, i) => [tid[i] - drept, v - drept]).filter(([a, b]) => b - a > 12_000);
  skal('høyst det siste stedet ble borte da appen ble drept', hull.every(([a, b]) => a >= -7_000 && b < 45_000), `hull i sekunder fra den ble drept: ${hull.map(q => q.map(v => Math.round(v / 1000)).join(' til ')).join(', ') || 'ingen'}`);
});

await del('Et løp samtidig', async () => {
  await skjermPaa();
  barn.gaar = false; barn.nr = 0;
  apne();
  await side(`${VAAR}/vis?prove=1&hav=1`);
  await til('Start kan trykkes', () => jsEller(`!document.querySelector('#start').hidden && !document.querySelector('#start').disabled`), 60);
  adb('logcat', '-c');
  tjener.steder.clear();
  await js(`document.querySelector('#start').click()`);
  await til('løpet går', () => jsEller(`document.title === 'går'`));
  barn.gaar = true;
  await skjermAv();
  await til('løpet er slutt', () => /"slutt":\d/.test(prov(`cat $(ls -t ${MAPPE}/lop/*.tilstand | head -1)`)), 240);
  await vent(12_000); // fanfaren varer i nesten ti sekunder
  const s = logg().filter(l => l.includes('signal '));
  skal('postene varsles med lyd og risting mens Trygg trening går', s.filter(l => /signal post spilt=true ristet=true/.test(l)).length >= 3 && s.some(l => /signal mål spilt=true ristet=true/.test(l)), s.map(l => l.split('signal ')[1]).join(' | '));
  skal('Trygg trening går uten hull mens løpet går, og etterpå', sekHull() <= 10 && fremst(), `${tjener.steder.size} steder, lengst ${sekHull()} s`);
});

await del('Hjelp på kartet mens løperen passerer en post', async () => {
  // I prøvesporet er postene 23, 55 og 85 sekunder etter start
  const ved = async nr => { while (barn.nr < nr) await vent(200); };
  await skjermPaa();
  barn.gaar = false; barn.nr = 0;
  apne();
  await side(`${VAAR}/vis?prove=1&hav=1`);
  const svar = await js(`Promise.all([-1, 15001, 1.5, '5', null, 0].map(ms => stille(ms).then(v => String(v), e => e.message))).then(l => l.join(' '))`);
  skal('trygg.stille svarer når ingen løper, og sier nei til det som er galt', svar === 'ugyldig ugyldig ugyldig ugyldig ugyldig null', svar);
  if (await js(`document.title === 'slutt'`)) await js(`document.querySelector('#igjen').click()`);
  await til('Start kan trykkes', () => jsEller(`!document.querySelector('#start').hidden && !document.querySelector('#start').disabled`), 60);
  await vent(3000);
  adb('logcat', '-c');
  await js(`document.querySelector('#start').click()`);
  await til('løpet går', () => jsEller(`document.title === 'går'`));
  // Knappen finnes mens løperen står ved start. Det kan ta lang tid, for klokka på siden går hele tiden
  await js(`document.querySelector('#hold').scrollIntoView({ block: 'center' })`);
  const k = await til('knappen på siden', () => skjerm().find(q => /^hold som hjelp$/i.test(q.tekst)));
  barn.gaar = true;
  await til('post 1 er tatt', () => /"1":\{/.test(prov(`cat $(ls -t ${MAPPE}/lop/*.tilstand | head -1)`)), 60);
  await js(`stille(2000)`);
  await vent(1000);
  const signaler = () => logg().filter(l => l.includes('signal ')).map(l => l.split('signal ')[1]);
  skal('et varsel som spilles, stopper når noen trenger hjelp', signaler().some(l => /^post spilt=true.*slutt=hjelp/.test(l)), signaler().join(' | '));
  await ved(49);
  const holdtFra = barn.nr;
  await new Promise(ja => { execFile('adb', ['-s', 'emulator-5554', 'shell', `input swipe ${k.x} ${k.y} ${k.x + 4} ${k.y + 4} 9500`], ja); }); // løperen går videre imens
  const holdtTil = barn.nr;
  await til('løpet er slutt', () => /"slutt":\d/.test(prov(`cat $(ls -t ${MAPPE}/lop/*.tilstand | head -1)`)), 180);
  await vent(12_000);
  const s = signaler(), tatt = Object.values(JSON.parse(prov(`cat $(ls -t ${MAPPE}/lop/*.tilstand | head -1)`)).tilstand.tatt);
  skal('en post som passeres mens knappen på kartet holdes, tas uten varsel', tatt.length === 4 && tatt.every(q => q.hvordan === 'gps') && s.filter(l => l === 'post dempet=hjelp').length === 1, `holdt fra ${holdtFra} til ${holdtTil} s · ${tatt.length} av 4 · ${s.join(' | ')}`);
  skal('varselet som ble holdt tilbake, spilles ikke etterpå, og det neste kommer som vanlig', [2, 3].includes(s.filter(l => /^post spilt=true/.test(l)).length) && s.some(l => /^mål spilt=true/.test(l)));
});

await del('Klokka stilles', async () => {
  prov('settings put global auto_time 0'); prov('cmd time_detector set_auto_detection_enabled false');
  await vent(21_000);
  tjener.steder.clear();
  const for_ = Date.now();
  sh(`date @${Math.round(Date.now() / 1000) + 7200}`);
  si(`klokka på telefonen: ${sh('date')}`);
  await vent(70_000);
  const t = [...tjener.steder.keys()];
  skal('stedene har riktig tid når noen stiller klokka to timer fram', t.length >= 8 && t.every(v => v > for_ - 30_000 && v < Date.now() + 2000) && sekHull() <= 10, `${t.length} steder, lengst ${sekHull()} s`);
  sh(`date @${Math.round(Date.now() / 1000)}`);
});

const holdInne = async ms => { const k = staar('Jeg trenger hjelp'); sh(`input swipe ${k.x} ${k.y} ${k.x} ${k.y} ${ms}`); await vent(1000); };
await del('Hjelp uten dekning', async () => {
  await nett(false);
  await skjermPaa();
  sh(`am force-stop ${ID}`);
  await vent(2000);
  apne();
  await til('hjelpeknappen er der uten nett', () => staar('Jeg trenger hjelp'), 40);
  await vent(10_000);
  bilde('03-uten-nett');
  skal('en app som ble tvunget til å stoppe, sier ikke at telefonen er slått av og på, og går videre', fremst() && !varselet().some(v => v.startsWith('Telefonen ble')), varselet().join(' | '));
  const lyder = () => logg().filter(l => /hjelpelyd (pip|slutt|sendt|ikke) spilt=true/.test(l)).map(l => /hjelpelyd (\w+)/.exec(l)[1]), knappen = () => logg().findLast(l => l.includes('hjelpeknapp '))?.split('hjelpeknapp ')[1] ?? '';
  const lyden = () => Number(/volume is (\d+)/.exec(prov('cmd media_session volume --stream 4 --get'))?.[1]);
  await holdInne(900);
  const sagt = staar('Ikke sendt')?.tekst ?? '';
  bilde('03b-sluppet');
  // Uiautomator skriver linjeskift som &#10;
  const travel = `${MAPPE}/prove-travel`, /* en treg telefon: skjermen står stille fra 8,5 til 12,5 sekunder etter at fingeren traff */ hjelpen = () => Number(/"h":(\d+)/.exec(prov(`cat ${MAPPE}/trygg/okt`))?.[1]);
  const tregt = async s => { const k = staar('Jeg trenger hjelp'); const t = sh(`input motionevent DOWN ${k.x} ${k.y}; cat /proc/uptime; sleep ${s}; cat /proc/uptime; input motionevent UP ${k.x} ${k.y}; cat /proc/uptime`).split('\n').map(l => +l.split(' ')[0]); await vent(6000); return t; };
  skal('et kort trykk er ikke hjelp, og skjermen sier hvor lenge knappen må holdes', hjelpen() === 0 && /Hold inne i 10 sekunder\./.test(sagt), `${sagt} ${knappen()}`);
  await til('knappen er som før', () => staar('Jeg trenger hjelp'), 15);
  // Nesten lenge nok, med en finger som flytter seg litt, og en post som blir tatt samtidig
  prov('cmd media_session volume --stream 4 --set 1');
  adb('logcat', '-c');
  prov(`touch ${MAPPE}/prove-post; chmod 644 ${MAPPE}/prove-post`);
  const k = staar('Jeg trenger hjelp'), halvt = new Promise(ja => { execFile('adb', ['-s', 'emulator-5554', 'shell', `input swipe ${k.x} ${k.y} ${k.x + 90} ${k.y + 60} 8000`], ja); });
  await vent(2500);
  const under = lyden();
  bilde('03c-holder');
  await halvt; await vent(1500);
  prov(`rm ${MAPPE}/prove-post`);
  const pip = lyder();
  skal('knappen piper mens den holdes, også når fingeren flytter seg litt', pip.filter(l => l === 'pip').length === 7 && pip.filter(l => l === 'slutt').length >= 1 && !pip.includes('ikke'), `${pip.join(' ')} · ${knappen()}`);
  skal('pipene høres på et vanlig volum, og volumet settes tilbake', under >= 4 && under < 7 && lyden() === 1, `${under}, så ${lyden()}`);
  skal('hjelpen går foran varselet om en post', logg().some(l => /signal post dempet=hjelp/.test(l)) && !logg().some(l => /signal post spilt/.test(l)), logg().filter(l => /post/.test(l)).map(l => l.split('): ')[1]).join(' | '));
  skal('sluppet etter åtte sekunder er ikke hjelp', hjelpen() === 0 && /^sluppet holdt=[78]\d{3}$/.test(knappen()), knappen());
  await til('knappen er som før', () => staar('Jeg trenger hjelp'), 15);
  // Varsellisten legger seg over mens knappen holdes
  const k2 = staar('Jeg trenger hjelp'), avbrutt = new Promise(ja => { execFile('adb', ['-s', 'emulator-5554', 'shell', `input swipe ${k2.x} ${k2.y} ${k2.x} ${k2.y} 6000`], ja); });
  await vent(3000);
  prov('cmd statusbar expand-notifications'); await avbrutt; prov('cmd statusbar collapse'); await vent(1000);
  skal('noe legger seg over: «Telefonen avbrøt», og ingen hjelp', hjelpen() === 0 && /^avbrutt/.test(knappen()) && !!staar('Telefonen avbrøt'), knappen());
  await til('knappen er som før', () => staar('Jeg trenger hjelp'), 15);
  // Tastatur, som er det samme som skjermleser gjør: et spørsmål først, og «Nei» er valgt
  const valgt = ord => { skjerm(); return new RegExp(`text="${ord}[^>]*? focused="true"`, 'i').test(prov('cat /sdcard/skjerm.xml')); };
  for (let i = 0; i < 8 && !valgt('Jeg trenger hjelp'); i++) { sh('input keyevent 61'); await vent(400); } // «Ring treneren» kan komme først
  sh('input keyevent 66'); await vent(1500);
  bilde('03d-sporsmaalet');
  const spurt = valgt('Nei') && !!staar('Trenger du hjelp?') && !!staar('Ja, jeg trenger hjelp');
  sh('input keyevent 66'); await vent(1500);
  const borte = !staar('Trenger du hjelp?');
  if (!borte) { sh('input keyevent 4'); await vent(1000); }
  skal('uten å holde kommer spørsmålet, og «Nei» er valgt fra før', spurt && borte && hjelpen() === 0, `${spurt ? '' : skjerm().map(q => q.tekst).filter(Boolean).join(' | ')} h ${hjelpen()}`);
  prov(`echo '8500 4000' > ${travel}; chmod 644 ${travel}`);
  await tregt(8.7);
  const holdt = Number(/holdt=(\d+)/.exec(knappen())?.[1]);
  skal('et for kort trykk på en treg telefon er heller ikke hjelp', hjelpen() === 0 && holdt > 8500 && holdt < 10_000, knappen());
  await til('knappen er som før', () => staar('Jeg trenger hjelp'), 15);
  adb('logcat', '-c');
  await tregt(10.2);
  skal('et langt nok trykk på en treg telefon går ikke tapt', hjelpen() > 0 && /^rop/.test(knappen()), knappen());
  prov(`rm ${travel}`);
  await til('«Ikke sendt»', () => staar('Telefonen prøver igjen'), 15);
  await vent(2500);
  skal('«ikke sendt» har sin egen lyd, én gang', lyder().filter(l => l === 'ikke').length === 1, lyder().join(' '));
  bilde('04-ikke-sendt');
  skal('uten dekning står det «Ikke sendt», hva barnet skal gjøre, og «Ring treneren»', !!staar('Bli der du er. Ring treneren.') && !!staar('Telefonen prøver igjen hele tiden.') && !!staar('Ring treneren') && !staar('Sendt') && varselet().some(v => v.startsWith('Ikke sendt')), skjerm().map(q => q.tekst).filter(Boolean).join(' | '));
  const ring = staar('Ring treneren'); sh(`input tap ${ring.x} ${ring.y}`); await vent(4000); bilde('05-ring');
  const oppe = prov('dumpsys activity activities').match(/(?:topResumedActivity|mResumedActivity)[^\n]*/)?.[0] ?? '';
  skal('«Ring treneren» åpner telefonappen, og ringer ikke selv', /dial/i.test(oppe) && !/mCallState=[12]/.test(prov('dumpsys telephony.registry')), oppe.match(/u0 (\S+)/)?.[1]);
  apne();
  tjener.taus = true;
  await nett(true);
  await vent(25_000);
  skal('når tjeneren er taus, står det fortsatt «Ikke sendt»', !!staar('Ikke sendt') && !staar('Sendt'));
  tjener.taus = false;
  await til('«Sendt»', () => staar('Sendt'), 40);
  bilde('06-sendt');
  skal('«Sendt» kommer først når tjeneren har ropet', !!tjener.hjelp);
  tjener.jegGaar();
  await til('«Treneren kommer»', () => staar('Treneren kommer'), 30);
  bilde('07-treneren-kommer');
  skal('barnet ser at treneren kommer', true);
  tjener.ferdigMedHjelpen();
  await til('knappen er tilbake', () => staar('Jeg trenger hjelp'), 30);
  await vent(12_000);
  skal('ropet kommer ikke tilbake av seg selv', !tjener.hjelp);
  skal('«sendt» har sin egen lyd, én gang', lyder().filter(l => l === 'sendt').length === 1, lyder().filter(l => l.length > 3).join(' '));
  await holdInne(10_600);
  await til('et vanlig langt trykk er hjelp', () => tjener.hjelp, 20);
  { const m = tjener.meldinger.find(q => q.h === tjener.hjelp.id), ms = m.kom - (m.h + tjener.rett); skal('et vanlig langt trykk er hjelp, og tjeneren har det med en gang', ms < 5000, `${(ms / 1000).toFixed(1)} s fra knappen var holdt lenge nok`); }
  tjener.ferdigMedHjelpen();
  await til('knappen er tilbake', () => staar('Jeg trenger hjelp'), 30);
});

await del('Telefonen slås av og på', async () => {
  await vent(5000);
  const fra = tjener.meldinger.length;
  adb('reboot');
  await vent(20_000);
  adb('wait-for-device');
  await til('telefonen er på igjen', () => { try { return sh('getprop sys.boot_completed') === '1'; } catch { return false; } }, 240);
  await rot();
  prov('settings put system screen_off_timeout 600000');
  let v = [];
  await til('varselet etter omstart', () => { v = varselet(); return fremst() || v.some(q => q.startsWith('Telefonen ble slått av og på')); }, 120);
  await skjermPaa(); prov('cmd statusbar expand-notifications'); await vent(2000); bilde('08-etter-omstart'); prov('cmd statusbar collapse');
  await til('treneren får vite at telefonen ikke måler', () => tjener.meldinger.slice(fra).some(m => m.g === 'av'), 40).then(() => skal('barnet og treneren får vite at telefonen er slått på igjen', true, v.join(' | ')), e => skal('barnet og treneren får vite at telefonen er slått på igjen', fremst(), e.message));
  tjener.steder.clear();
  const n = Math.max(...tjener.meldinger.map(m => m.n));
  apne();
  await til('telefonen sender igjen når appen åpnes', () => tjener.steder.size >= 3, 90);
  skal('telefonen sender igjen når appen åpnes, med nye numre og riktig tid', fremst() && tjener.meldinger.at(-1).n > n && [...tjener.steder.keys()].every(t => t < Date.now() + 2000 && t > Date.now() - 180_000), `nr ${tjener.meldinger.at(-1).n}`);
  bilde('09-sender-igjen');
});

await del('Inne, og nei midt i', async () => {
  // Skjermen barnet har: appens egen, som den viser når siden ikke er der
  sh(`am force-stop ${ID}`);
  await vent(1000);
  apne();
  await til('hjelpeknappen er på skjermen', () => staar('Jeg trenger hjelp'), 40);
  tjener.inne = true;
  await til('telefonen vet at barnet er inne', () => varselet().some(v => v.startsWith('Du er inne')), 60);
  await vent(2000);
  const fra = tjener.meldinger.length;
  await vent(45_000);
  skal('barnet er inne: ingen steder sendes, og GPS-en er av', tjener.meldinger.slice(fra).every(m => !m.p.length) && /leting AV/.test(logg().findLast(l => l.includes('trygg leting'))), varselet().join(' | '));
  tjener.inne = false;
  tjener.steder.clear();
  await til('treneren trykket feil, og telefonen sender igjen', () => tjener.steder.size, 60);
  await skjermAv();
  await vent(10_000);
  const sa = Date.now();
  tjener.slutt = 'nei';
  await til('alt er slettet', () => filer().join() === 'slutt', 70);
  skal('et nei fra foresatte stopper telefonen innen ett minutt, og alt er slettet', Date.now() - sa < 60_000 && !fremst(), `${Math.round((Date.now() - sa) / 1000)} s, igjen: ${filer().join()}`);
  const etter = tjener.meldinger.length;
  await vent(60_000);
  skal('ingenting sendes etterpå', tjener.meldinger.length === etter);
  skal('barnet får et varsel om at det er slutt', varselet().some(v => v.startsWith('Telefonen sender ikke hvor du er')), varselet().join(' | '));
  await skjermPaa(); await vent(3000); bilde('10-nei');
  skal('skjermen sier det samme, og nummeret til treneren er borte', !!staar('Telefonen sender ikke hvor du er') && !staar('Jeg trenger hjelp') && !staar('Ring treneren'), skjerm().map(q => q.tekst).filter(Boolean).slice(-4).join(' | '));
});

// ---------- til slutt ----------
skal('tjeneren fikk aldri en melding den ikke kunne lese', !tjener.feil.length, [...new Set(tjener.feil)].join(', '));
const alt = adb('logcat', '-d', '-v', 'time').toString().split('\n');
fs.writeFileSync(path.join(ut, 'logcat.txt'), alt.filter(l => /okart|AndroidRuntime|ActivityManager.*(kill|freez|Foreground)/i.test(l)).slice(-5000).join('\n'));
skal('appen svarte alltid', !prov(`grep -l 'Cmd line: ${ID}' /data/anr/*`), prov('ls /data/anr'));
skal('appen krasjet aldri', !alt.some(l => /AndroidRuntime.*Process: no\.stromberg|ANR in no\.stromberg/.test(l)) && !/reason=\d+ \((CRASH|ANR|APP CRASH)/.test(prov(`dumpsys activity exit-info ${ID}`)));
skal('steder, navn, koder og billetter står aldri i loggen', !alt.some(l => /\/okart/.test(l) && /-27\.4|65\.11|Ulv|b7-|135790/.test(l)));
const tekst = `### Trygg trening, Android ${sh('getprop ro.build.version.release')}\n\n| | Krav | Målt |\n|---|---|---|\n${krav.map(([k, b, m]) => `| ${b ? 'ja' : '**NEI**'} | ${k} | ${m.replaceAll('|', '·')} |`).join('\n')}\n`;
console.log(tekst);
fs.writeFileSync(path.join(ut, 'resultat.md'), tekst);
if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tekst}\n`);
process.exit(krav.every(k => k[1]) ? 0 : 1);
