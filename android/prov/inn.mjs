// Logger inn med «Google» i telefonens nettleser, mot en liksom-tjener: vanlig vei, avbrutt, feil kode, et svar ingen har bedt om, og appen drept mens nettleseren er åpen.
// node android/prov/inn.mjs <okart-prove.apk> <mappe til resultatet>
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { createHash, randomBytes } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';
import { ro } from './ro.mjs';

const [prove, ut] = process.argv.slice(2);
if (!prove || !ut) throw new Error('Bruk: inn.mjs <okart-prove.apk> <mappe>');
const FAST = /^okart\.id=(.+)$/m.exec(fs.readFileSync(new URL('../gradle.properties', import.meta.url), 'utf8'))[1].trim(), ID = `${FAST}.prove`, KLASSE = 'no.stromberg.okart.app.Skall', VAAR = 'https://omap.stromberg.no', MAPPE = `/data/data/${ID}/files`, PORT = 9470;
fs.mkdirSync(ut, { recursive: true });

// ---------- liksom-tjeneren ----------
const tjener = { spurt: [], bytt: [], koder: new Map(), nekt: false, sist: null, valgt: 0, feil: [], okt: null };
const b64 = b => Buffer.from(b).toString('base64url');
http.createServer(async (q, s) => {
  const u = new URL(q.url, 'http://x');
  let tekst = '';
  for await (const bit of q) tekst += bit;
  if (u.pathname === '/inn/google') {
    const a = Object.fromEntries(u.searchParams);
    if (a.id !== ID || !/^[\w-]{43}$/.test(a.app ?? '')) tjener.feil.push(`adressen er feil: ${[...u.searchParams.keys()]}`);
    tjener.spurt.push(a);
    s.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    // Chrome med engelsk språk spør om siden skal oversettes, og legger spørsmålet øverst på siden. Derfor står lenkene lenger ned
    s.end('<!doctype html><html lang="nb" translate="no"><meta name="google" content="notranslate"><meta name="viewport" content="width=device-width"><title>Liksom-Google</title><style>body{padding-top:220px}a{display:block;font:bold 28px sans-serif;padding:40px 20px;margin:20px;background:#eee}</style><a href="/valgt">Fortsett som Prøve</a><a href="/avbrutt">Avbryt innloggingen</a>');
  } else if (u.pathname === '/valgt' || u.pathname === '/avbrutt') {
    tjener.valgt++;
    const a = tjener.spurt.at(-1), kode = b64(randomBytes(32));
    if (u.pathname === '/valgt') tjener.koder.set(kode, a);
    tjener.sist = `${ID}:/inn?${u.pathname === '/valgt' ? `kode=${kode}` : 'feil=avbrutt'}`;
    s.writeHead(302, { Location: tjener.sist });
    s.end();
  } else if (u.pathname === '/inn/app' && q.method === 'POST') {
    const { id, kode, hemmelighet } = JSON.parse(tekst), a = tjener.koder.get(kode);
    tjener.koder.delete(kode); // brukt fra første forsøk
    tjener.bytt.push({ riktig: !!a && createHash('sha256').update(hemmelighet).digest('base64url') === a.app && id === ID, origin: q.headers.origin, type: q.headers['content-type'], hemmelighet, kode });
    if (tjener.nekt || !tjener.bytt.at(-1).riktig) { s.writeHead(401, { 'Content-Type': 'application/json' }); s.end('{"feil":"Nei"}'); return; }
    tjener.okt = `prove${b64(randomBytes(12))}`;
    s.writeHead(200, { 'Content-Type': 'application/json', 'Set-Cookie': `okart=${tjener.okt}; Path=/; Max-Age=3600; HttpOnly; Secure; SameSite=Lax` });
    s.end(JSON.stringify({ til: a.til }));
  } else { s.writeHead(404); s.end(); }
}).listen(PORT, '0.0.0.0');

// ---------- telefonen ----------
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 90_000 }), sh = k => adb('shell', k).toString().trim(), prov = k => { try { return sh(k); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = t => console.log(`${new Date().toISOString().slice(11, 19)} ${t}`), bilde = navn => fs.writeFileSync(path.join(ut, `${navn}.png`), adb('exec-out', 'screencap', '-p'));
const pid = () => prov(`pidof ${ID}`).split(' ')[0], oppe = () => prov('dumpsys activity activities').match(/(?:topResumedActivity|mResumedActivity)[^\n]*/)?.[0] ?? '', fremst = () => /\.app\.Skall|\.Proveloype/.test(oppe());
const skjerm = () => { prov('rm -f /sdcard/skjerm.xml; uiautomator dump /sdcard/skjerm.xml'); return [...prov('cat /sdcard/skjerm.xml').matchAll(/<node [^>]*?text="([^"]*)"[^>]*?content-desc="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/g)].map(([, t, d, a, b, c, e]) => ({ tekst: t || d, x: (+a + +c) >> 1, y: (+b + +e) >> 1 })); };
async function til(hva, f, sekunder = 30) { for (let i = 0; i < sekunder * 2; i++) { const s = await f(); if (s) return s; await vent(500); } throw new Error(`Ventet ${sekunder} s på: ${hva}`); }
/** Trykker på en lenke i nettleseren, til tjeneren har fått den. I en ny emulator tar ikke nettleseren alltid imot det første trykket. */
async function trykk(ord) {
  const foer = tjener.valgt;
  for (let i = 0; i < 6 && tjener.valgt === foer; i++) {
    const q = await til(`«${ord}» står på skjermen`, () => skjerm().find(v => v.tekst === ord), 60);
    if (tjener.valgt !== foer) break;
    sh(`input tap ${q.x} ${q.y}`);
    si(`trykket «${ord}»`);
    for (let k = 0; k < 10 && tjener.valgt === foer; k++) await vent(500);
  }
  if (tjener.valgt === foer) throw new Error(`Nettleseren tok ikke imot trykket på «${ord}»`);
}
async function cdp(method, params = {}) {
  adb('forward', 'tcp:9333', `localabstract:webview_devtools_remote_${pid()}`);
  const side = (await (await fetch('http://127.0.0.1:9333/json', { signal: AbortSignal.timeout(10_000) })).json()).find(s => s.type === 'page'), ws = new WebSocket(side.webSocketDebuggerUrl);
  await new Promise((ja, nei) => { ws.onopen = ja; ws.onerror = () => nei(new Error('Får ikke kontakt med siden')); });
  try { return await new Promise((ja, nei) => { ws.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id === 1) m.error ? nei(new Error(m.error.message)) : ja(m.result); }; ws.send(JSON.stringify({ id: 1, method, params })); setTimeout(() => nei(new Error('Siden svarte ikke')), 20_000); }); } finally { ws.close(); }
}
const js = async k => { const r = await cdp('Runtime.evaluate', { expression: k, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text); return r.result.value; }, jsEller = async (k, ellers = null) => { try { return await js(k); } catch { return ellers; } };
const sted = () => jsEller('location.pathname + location.search', ''), kapsel = async () => (await cdp('Network.getCookies', { urls: [VAAR] })).cookies.find(c => c.name === 'okart'), venter = () => /\binn\b/.test(prov(`ls /data/data/${ID}/no_backup`));
const PROVE = `${VAAR}/bro/prove/`;
/** Android stopper av og til skjermen i en ny emulator, når Google Play-tjenester oppdaterer seg selv. Derfor åpnes siden så mange ganger som må til. */
async function siden() { if (!fremst()) { sh(`am start -W -n ${ID}/${KLASSE}`); await vent(1500); } /* en nettleser som ble stående, legges bort */ await til('prøvesiden er åpen', async () => { if (await jsEller(`location.href === ${JSON.stringify(PROVE)} && document.readyState === 'complete'`)) return true; sh(`am start -W -a android.intent.action.VIEW -d '${PROVE}' -n ${ID}/${KLASSE}`); await vent(3000); return false; }, 60); }
const be = (hva, data) => js(`new Promise(ok => { const id = ${Date.now() % 1e9}; okartApp.onmessage = h => { const m = JSON.parse(h.data); if (m.id === id) ok(m); }; okartApp.postMessage(JSON.stringify({ v: 1, id, hva: ${JSON.stringify(hva)}, data: ${JSON.stringify(data)} })); })`);
/** Begynner innloggingen, som et trykk på knappen på /inn gjør. */
async function begynn(sti) {
  await siden();
  const antall = tjener.spurt.length, svar = await be('inn.start', { hvem: 'google', til: sti });
  if (svar.ok !== true) throw new Error(`Appen sa ${svar.feil}`);
  await til('nettleseren spør tjeneren', () => tjener.spurt.length > antall, 60);
  await til('nettleseren er øverst', () => !fremst(), 15);
}
const utenfra = adresse => sh(`am start -W -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d '${adresse}' ${ID}`);

// ---------- resultatene ----------
const krav = [], skal = (navn, ok, maalt = '') => { krav.push([navn, !!ok, String(maalt)]); si(`${ok ? 'ja ' : 'NEI'} ${navn}${maalt === '' ? '' : `: ${maalt}`}`); };
async function del(navn, f) { si(`---------- ${navn}`); try { await f(); } catch (e) { skal(navn, false, e.message.split('\n')[0]); console.log(e.stack); const fil = `feil-${navn.replace(/\W+/g, '-')}`; try { bilde(fil); fs.writeFileSync(path.join(ut, `${fil}.txt`), `${oppe()}\n${skjerm().map(q => q.tekst).join('\n')}\n${prov(`dumpsys activity exit-info ${ID} | head -40`)}\n${prov('logcat -d -v time | tail -800')}`); } catch { /* emulatoren svarer ikke */ } } }

for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } }
await vent(3000);
adb('wait-for-device');
const versjon = `Android ${sh('getprop ro.build.version.release')}, nivå ${sh('getprop ro.build.version.sdk')}`;
si(versjon);
prov('settings put system screen_off_timeout 600000');
prov(`echo 'chrome --disable-fre --no-first-run --no-default-browser-check --disable-features=Translate' > /data/local/tmp/chrome-command-line; am set-debug-app --persistent com.android.chrome`); // Chrome skal ikke spørre om vilkårene sine i prøven
await ro(prov, si, Number(sh('getprop ro.build.version.sdk')));
adb('install', '-r', '-g', prove);
for (let i = 0; i < 60 && !/1 received|1 packets received/.test(prov('ping -c 1 -W 2 omap.stromberg.no')) && !/Active default network: \d/.test(prov('dumpsys connectivity')); i++) await vent(2000);
sh(`am start -W -n ${ID}/${KLASSE}`);
await vent(4000);
sh(`am force-stop ${ID}`);
sh(`mkdir -p ${MAPPE} && echo http://10.0.2.2:${PORT} > ${MAPPE}/prove-tjener && chown $(stat -c %u:%g /data/data/${ID}) ${MAPPE} ${MAPPE}/prove-tjener && restorecon -R ${MAPPE}`);
await siden();
adb('logcat', '-c');

await del('Vanlig vei', async () => {
  skal('siden får vite at appen kan innlogging i nettleseren', (await be('app.hei', {})).data.kan.inn === 1);
  skal('siden kan ikke be om et annet sted', (await be('inn.start', { hvem: 'google', til: '//eksempel.no' })).feil === 'ugyldig' && !tjener.spurt.length);
  await begynn('/vis?prove=1');
  await vent(2500);
  bilde('01-nettleseren');
  skal('nettleseren ligger som en fane oppå appen', /CustomTab/i.test(oppe()), oppe().match(/u0 (\S+)/)?.[1]);
  skal('hemmeligheten venter i appen', venter());
  await trykk('Fortsett som Prøve');
  await til('siden løperen skulle til, er åpen', async () => fremst() && await sted() === '/vis?prove=1', 40);
  await vent(1500);
  bilde('02-inne');
  const k = await kapsel(), b = tjener.bytt.at(-1);
  skal('løperen er tilbake i appen, på riktig side, og logget inn', k?.value === tjener.okt && k.httpOnly && k.secure, k ? `httpOnly ${k.httpOnly}, secure ${k.secure}` : 'ingen økt');
  skal('koden ble byttet én gang, med riktig hemmelighet og Origin', tjener.bytt.length === 1 && b.riktig && b.origin === VAAR && b.type === 'application/json', `${tjener.bytt.length} forsøk, origin ${b.origin}`);
  skal('hemmeligheten er glemt', !venter());
  skal('siden kan ikke lese økten', !(await js('document.cookie')).includes(tjener.okt));
});

await del('Et svar ingen har bedt om', async () => {
  const foer = tjener.bytt.length, okt = (await kapsel())?.value, nr = pid();
  utenfra(tjener.sist); // det samme svaret en gang til
  await vent(4000);
  utenfra(`${ID}:/inn?kode=${b64(randomBytes(32))}`);
  await vent(4000);
  utenfra(`${ID}:/inn?feil=stengt`);
  await vent(4000);
  const hel = pid() === nr; // tar Google Play-tjenester med seg appen midt i, starter den på forsiden
  await til('siden er åpen', sted);
  skal('et gammelt svar, og et svar utenfra, gjør ingenting', tjener.bytt.length === foer && await sted() === (hel ? '/vis?prove=1' : '/') && (await kapsel())?.value === okt, `${tjener.bytt.length - foer} nye forsøk, ${await sted()}${hel ? '' : ', appen startet på nytt imens'}`);
});

await del('Avbrutt', async () => {
  const foer = tjener.bytt.length;
  await begynn('/vis?k=12');
  await trykk('Avbryt innloggingen');
  await til('innloggingen er åpen i appen', async () => fremst() && (await sted()).startsWith('/inn?feil=avbrutt'), 40);
  bilde('03-avbrutt');
  skal('den som avbryter, er tilbake på innloggingen, og ingenting er byttet', decodeURIComponent(await sted()) === '/inn?feil=avbrutt&til=/vis?k=12' && tjener.bytt.length === foer && !venter(), await sted());
  await begynn('/vis?k=12');
  sh('input keyevent 4');
  await til('appen er tilbake', fremst, 15);
  skal('den som bare lukker nettleseren, er tilbake i appen', await sted() === '/bro/prove/', await sted());
});

await del('Feil kode', async () => {
  const okt = (await kapsel())?.value;
  tjener.nekt = true;
  await begynn('/vis?prove=1');
  await trykk('Fortsett som Prøve');
  await til('innloggingen sier at det gikk galt', async () => fremst() && (await sted()).startsWith('/inn?feil=feil'), 40);
  tjener.nekt = false;
  await vent(2000);
  bilde('04-feil-kode');
  skal('sier tjeneren nei til koden, får løperen vite det, og økten er som før', (await kapsel())?.value === okt && !venter() && tjener.bytt.at(-1).riktig, await sted());
});

await del('Appen drept mens nettleseren er åpen', async () => {
  const foer = tjener.bytt.length;
  await begynn('/vis?prove=1');
  const gammel = pid();
  sh(`kill -9 ${gammel}`);
  await vent(3000);
  const borte = pid() !== gammel;
  if (fremst()) throw new Error('Nettleseren forsvant da appen ble drept');
  await trykk('Fortsett som Prøve');
  await til('siden løperen skulle til, er åpen', async () => fremst() && await sted() === '/vis?prove=1', 60);
  await vent(1500);
  bilde('05-etter-at-appen-ble-drept');
  skal('appen starter igjen og logger inn', borte && tjener.bytt.length === foer + 1 && tjener.bytt.at(-1).riktig && (await kapsel())?.value === tjener.okt && !venter(), await sted());
});

// ---------- til slutt ----------
const alt = adb('logcat', '-d', '-v', 'time').toString().split('\n'), hemmelig = [...tjener.bytt.flatMap(b => [b.hemmelighet, b.kode]), tjener.okt].filter(Boolean), funnet = alt.filter(l => !/ [A-Z]\/adbd /.test(l) && hemmelig.some(h => l.includes(h))); // adbd skriver ned kommandoene prøven selv sender, og de gjør ingen på en ekte telefon
skal('koden, hemmeligheten og økten står aldri i loggen', hemmelig.length > 4 && !funnet.length, funnet.map(l => l.slice(19, 60)).join(' | '));
skal('tjeneren fikk aldri en adresse den ikke kunne lese', !tjener.feil.length, tjener.feil.join('. '));
skal('appen krasjet aldri', !alt.some(l => /AndroidRuntime.*Process: no\.stromberg|ANR in no\.stromberg/.test(l)));
fs.writeFileSync(path.join(ut, 'logcat.txt'), alt.filter(l => /okart|AndroidRuntime|chromium|cr_/i.test(l) && !hemmelig.some(h => l.includes(h))).slice(-3000).join('\n'));
const tekst = `### Innlogging, ${versjon}\n\n| | Krav | Målt |\n|---|---|---|\n${krav.map(([k, b, m]) => `| ${b ? 'ja' : '**NEI**'} | ${k} | ${m.replaceAll('|', '·')} |`).join('\n')}\n`;
console.log(tekst);
fs.writeFileSync(path.join(ut, 'resultat.md'), tekst);
if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tekst}\n`);
process.exit(krav.every(k => k[1]) ? 0 : 1);
