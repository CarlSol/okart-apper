// Tar opp skjermen fra butikkappen i emulator, med demokartet og oppdiktede navn: et løp og en tur med «Samle inn». Appen styres med trykk på skjermen, som av en finger.
// node android/opptak/opptak.mjs <appen> <mappe>     LOPER og KART i miljøet er kodene til demoklubben, og VEI er stedene løperen går mellom: start, tre poster og mål, som [lengde, bredde]. NAVN er navnet på kartet. Uten dem stopper den ved innloggingen.
import fs from 'node:fs';
import { execFile, execFileSync, spawn } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';

const [app, ut] = process.argv.slice(2), ID = 'no.stromberg.okart', S = ['-s', 'emulator-5554'], { LOPER, KART, VEI, NAVN } = process.env;
fs.mkdirSync(ut, { recursive: true });
const adb = (...a) => execFileSync('adb', [...S, ...a], { maxBuffer: 2 ** 28, timeout: 90_000, stdio: ['ignore', 'pipe', 'ignore'] });
const prov = k => { try { return adb('shell', k).toString().trim(); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = t => console.log(`${new Date().toISOString().slice(11, 19)} ${t}`);
let nr = 0, kodenVises = false; // fra koden skrives til innloggingen er ferdig, tas det ingen bilder og skrives ingen tekst fra skjermen, heller ikke når noe går galt
const bilde = navn => kodenVises || fs.writeFileSync(`${ut}/${String(++nr).padStart(2, '0')}-${navn}.png`, adb('exec-out', 'screencap', '-p'));

// ---------- skjermen ----------
const tegn = t => t.replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(n)).replaceAll('&quot;', '"').replaceAll('&apos;', "'").replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&amp;', '&');
/** Alt som står på skjermen, også i systemets egne vinduer. */
function skjerm() {
  prov('rm -f /sdcard/s.xml; uiautomator dump /sdcard/s.xml');
  return [...prov('cat /sdcard/s.xml').matchAll(/<node ([^>]*)>/g)].map(([, n]) => {
    const f = k => tegn(new RegExp(` ${k}="([^"]*)"`).exec(` ${n}`)?.[1] ?? ''), [a, b, c, d] = (f('bounds').match(/\d+/g) ?? [0, 0, 0, 0]).map(Number);
    return { tekst: f('text') || f('content-desc'), slag: f('class').split('.').pop(), x: (a + c) >> 1, y: (b + d) >> 1, hoy: d - b };
  }).filter(q => q.hoy > 0);
}
const skriv = navn => kodenVises || fs.writeFileSync(`${ut}/${navn}.txt`, skjerm().filter(q => q.tekst || q.slag === 'EditText').map(q => `${q.slag} ${q.x},${q.y} ${q.slag === 'EditText' ? '(felt)' : q.tekst}`).join('\n'));
const finn = ord => { const alt = skjerm(), k = [ord].flat(); for (const o of k) { const q = alt.filter(v => v.tekst === o); if (q.length) return q.at(-1); } for (const o of k) { const q = alt.filter(v => v.tekst.startsWith(o) && v.tekst.length < o.length + 160); if (q.length) return q.at(-1); } return null; };
async function til(ord, sekunder = 30) { for (const slutt = Date.now() + sekunder * 1000; Date.now() < slutt;) { const q = finn(ord); if (q) return q; await vent(400); } skriv('fant-ikke'); throw new Error(`Fant ikke «${[ord].flat().join('» eller «')}»`); }
async function trykk(ord, sekunder = 30, etter = 1500) { const q = await til(ord, sekunder); prov(`input tap ${q.x} ${q.y}`); si(`trykket «${[ord].flat()[0]}»`); await vent(etter); return q; }
/** Ruller nedover til det synes, og trykker. */
async function rullTil(ord, etter = 1500) { for (let i = 0; i < 14; i++) { const q = finn(ord); if (q && q.y < 1780) { prov(`input tap ${q.x} ${q.y}`); si(`rullet til og trykket «${[ord].flat()[0]}»`); await vent(etter); return true; } prov('input swipe 540 1400 540 600 300'); await vent(900); } return false; }
/** Én del av opptaket. Går den galt, tar vi bilde av det, og de andre delene går videre. */
let galt = 0;
async function del(navn, f, etter = 0) { if (galt > etter) { si(`${navn} hoppes over`); return; } si(`---------- ${navn}`); try { await f(); } catch (e) { galt++; si(`FEIL i ${navn}: ${e.message.split('\n')[0]}`); try { bilde(`feil-${navn}`); skriv(`feil-${navn}`); } catch { /* telefonen svarer ikke */ } } }
const kanskje = async (ord, sekunder = 4) => { try { await trykk(ord, sekunder); return true; } catch { return false; } };
/** Skriver koden rett inn i skallet på telefonen, så den aldri står i en kommando, en feil eller loggen. */
const hemmelig = kode => new Promise((ja, nei) => { const p = spawn('adb', [...S, 'shell'], { stdio: ['pipe', 'ignore', 'ignore'] }); p.on('close', k => (k ? nei(new Error('Koden ble ikke skrevet')) : ja())); p.stdin.end(`input text '${kode.trim()}'\nexit 0\n`); });

// ---------- løperen ----------
let LOYPE; try { LOYPE = JSON.parse(VEI); if (LOYPE.length !== 5) throw 0; } catch { console.log('VEI mangler eller er feil'); process.exit(1); }
const M = [111_320 * Math.cos(LOYPE[0][1] * Math.PI / 180), 111_320], avst = (a, b) => Math.hypot((a[0] - b[0]) * M[0], (a[1] - b[1]) * M[1]);
const gps = { vei: LOYPE, m: 0, fart: 0, hvil: 0 };
const knekk = i => gps.vei.slice(1, i + 1).reduce((s, p, k) => s + avst(gps.vei[k], p), 0); // meter fra starten til punkt i
function sted() { let r = gps.m; for (let i = 1; i < gps.vei.length; i++) { const d = avst(gps.vei[i - 1], gps.vei[i]); if (r <= d) return [0, 1].map(k => gps.vei[i - 1][k] + (gps.vei[i][k] - gps.vei[i - 1][k]) * r / d); r -= d; } return gps.vei.at(-1); }
setInterval(() => { // stopper noen sekunder ved hver post, som en løper gjør
  if (gps.hvil > 0) gps.hvil--; else if (gps.fart) { const før = gps.m; gps.m += gps.fart; for (let i = 1; i < gps.vei.length; i++) { const k = knekk(i); if (før < k && gps.m >= k) { gps.m = k; gps.hvil = 6; } } }
  const [lon, lat] = sted(); execFile('adb', [...S, 'emu', 'geo', 'fix', lon.toFixed(7), lat.toFixed(7), '60', '12'], { timeout: 5000 }, () => {}); }, 1000).unref();

// ---------- opptaket ----------
const hendt = [];
let film = null;
const merk = t => { si(`[${t}]`); if (film) hendt.push([film.navn, +((Date.now() - film.fra) / 1000).toFixed(2), t]); fs.writeFileSync(`${ut}/hendt.json`, JSON.stringify(hendt)); };
async function opptak(navn, f) { // høyst tre minutter i hver film
  if (kodenVises) throw new Error('Innloggingen er ikke ferdig, så ingenting tas opp');
  const p = spawn('adb', [...S, 'shell', `screenrecord --size 1080x1920 --bit-rate 8000000 --time-limit 180 /sdcard/${navn}.mp4`], { stdio: 'ignore' }), slutt = new Promise(ok => p.on('close', ok));
  await vent(1200); film = { navn, fra: Date.now() };
  try { await f(); await vent(1500); } finally { film = null; prov('pkill -2 screenrecord'); await Promise.race([slutt, vent(20_000)]); for (let i = 0; i < 20 && prov('pidof screenrecord'); i++) await vent(1000); await vent(1500); adb('pull', `/sdcard/${navn}.mp4`, `${ut}/${navn}.mp4`); }
}
const las = async () => { prov('settings put global stay_on_while_plugged_in 0; input keyevent 223'); await vent(2500); }, vekk = async () => { prov('settings put global stay_on_while_plugged_in 7; input keyevent 224'); await vent(1500); }, opne = async () => { prov('input keyevent 224; wm dismiss-keyguard'); await vent(2000); };

/** Låseskjermen, slik den er når telefonen vekkes uten å låses opp. */
async function visVarsel(navn) { await vekk(); await vent(3500); bilde(navn); skriv(navn); }
const vaken = async sek => { for (let i = 0; i < sek; i += 3) { prov('input keyevent 224'); await vent(3000); } };
const loperTil = async m => { for (let i = 0; i < 400 && gps.m < m; i++) await vent(1000); };

async function innlogging(kode, navn) {
  prov(`pm clear ${ID}`); prov(`monkey -p ${ID} -c android.intent.category.LAUNCHER 1`);
  await til('Logg inn', 60); await vent(3000);
  if (navn === 'loper') { bilde('forsiden'); skriv('forsiden'); }
  await trykk('Logg inn'); await til('Send meg en kode', 40); skriv('innlogging');
  if (!kode) return false;
  await kanskje('Har du fått en lenke i stedet?'); prov('input swipe 540 1500 540 700 400'); await vent(1000);
  const felt = skjerm().filter(q => q.slag === 'EditText').at(-1); prov(`input tap ${felt.x} ${felt.y}`); await vent(1000);
  kodenVises = true; await hemmelig(kode); await vent(500); prov('input keyevent 111'); await vent(1000);
  await trykk('Logg inn med lenken'); await til(['Før du begynner', 'Du er logget inn som'], 40); await vent(1500); kodenVises = false; return true;
}

try {
  for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw new Error('adb root'); await vent(5000); } }
  await vent(3000); adb('wait-for-device');
  for (const k of ['wm size 1080x1920', 'wm density 400', 'settings put system screen_off_timeout 600000', 'cmd location set-location-enabled true', 'locksettings set-disabled false', 'settings put system show_touches 1', 'settings put secure lock_screen_show_notifications 1', 'settings put secure lock_screen_allow_private_notifications 1', 'settings put global heads_up_notifications_enabled 1']) prov(k);
  adb('install', '-r', app); si(prov(`dumpsys package ${ID} | grep versionName`)); fs.writeFileSync(`${ut}/pekere.txt`, prov('dumpsys input | grep -E "^ +[0-9-]+: |Sources:"'));
  for (let i = 0; i < 60 && !/1 received/.test(prov('ping -c 1 -W 2 omap.stromberg.no')); i++) await vent(2000);
  // Emulatorens egne varsler om tastatur og feilsøking er ikke en del av appen
  for (const [, k] of prov('cmd notification list').matchAll(/^(\S*\|(?:android|com\.android\.\S+)\|\S+)$/gm)) prov(`cmd notification snooze --for 36000000 '${k}'`);
  await vent(60_000); // en ny emulator er opptatt med seg selv det første minuttet

  if (!await innlogging(LOPER, 'loper')) { si('Ingen kode. Stoppet ved innloggingen.'); process.exit(0); }
  if (finn('Før du begynner')) await rullTil('Jeg har lest det'); await til('Prøveløypa', 40); // vilkårene kommer bare første gang await kanskje('Lukk'); skriv('start-loper');
  gps.m = 0; gps.fart = 0;
  await del('1-lop-start', () => opptak('1-lop-start', async () => {
    merk('startsiden'); await trykk('Prøveløypa', 20, 3000); await kanskje('Jeg har lest det', 10); await til('Løp'); await vent(2000); bilde('loypa'); skriv('loypa');
    merk('løypa'); await trykk('Løp'); await trykk('Uten postskjermer', 20, 2500); skriv('for-start'); merk('teksten om posisjon'); bilde('tekst-om-posisjon'); await vent(5000);
    await kanskje('Tillat posisjon', 6); await vent(1500); merk('spørsmålet fra Android'); bilde('spor-om-posisjon'); await vent(2000); await trykk(['While using the app'], 15, 2000);
    await kanskje('Tillat varsler', 8); bilde('spor-om-varsler'); await kanskje(['Allow'], 6); skriv('etter-lov'); await vent(3000); prov('input swipe 540 600 540 1500 300'); await vent(1000); bilde('klar-til-start');
    merk('start'); await trykk('Start', 60, 3000); bilde('lopet-gaar'); skriv('lopet-gaar'); gps.fart = 4; await vent(5000);
    merk('låser'); await las(); await vent(1500); merk('låst skjerm'); await visVarsel('varsel-lop'); await vaken(4);
  }));
  await del('2-post-tas', () => opptak('2-post-tas', async () => { // varselet på låst skjerm skifter når posten er tatt
    merk('før post 1'); await visVarsel('varsel-for-post'); await loperTil(knekk(1) - 1); merk('ved post 1'); await vaken(12); bilde('varsel-post-tatt'); skriv('varsel-post-tatt'); await vaken(3);
  }));
  await las(); await loperTil(knekk(4) - 45); await vekk();
  await del('3-maal', () => opptak('3-maal', async () => {
    merk('før mål'); await visVarsel('varsel-for-maal'); await loperTil(knekk(4) - 1); merk('i mål'); await vaken(18); bilde('varsel-i-maal'); skriv('varsel-i-maal');
    await opne(); merk('låst opp'); await vent(5000); bilde('resultatet'); skriv('resultatet'); await vent(3000); prov('input swipe 540 1500 540 900 500'); await vent(3000); bilde('resultatet-2');
  }));
  gps.fart = 0; fs.writeFileSync(`${ut}/tider.txt`, prov(`cd /data/data/${ID}/files/lop && for f in *.spor; do echo $f; cut -d' ' -f1 $f; done; cat *.tilstand`));
  prov(`am force-stop ${ID}`); prov(`am start -a android.intent.action.VIEW -d https://omap.stromberg.no/`);

  if (!KART) process.exit(0);
  gps.vei = [LOYPE[2], LOYPE[3]]; gps.m = 0; gps.hvil = 0; await innlogging(KART, 'kart');
  if (finn('Før du begynner')) {
  for (let i = 0; i < 25 && !finn('Fortsett'); i++) { prov('input swipe 540 1500 540 500 250'); await vent(700); }
  prov('input swipe 540 1500 540 500 250'); await vent(1500);
  for (const q of skjerm().filter(v => v.slag === 'CheckBox')) { prov(`input tap ${q.x} ${q.y}`); await vent(500); }
  skriv('vilkar-kart'); await trykk('Fortsett');
  }
  await til(NAVN, 40); await kanskje('Lukk', 3);
  const før = galt;
  await del('4-samle-start', () => opptak('4-samle-start', async () => {
    merk('startsiden'); await trykk(NAVN, 20, 4000); await kanskje('Jeg har lest det', 10); skriv('kartet'); merk('kartet'); await trykk('Samle inn', 20, 2500); merk('teksten om posisjon'); bilde('samle-tekst'); skriv('samle-tekst'); await vent(6000);
    await trykk('Start', 10, 2500); merk('spørsmålet fra Android'); await vent(1500); await kanskje(['While using the app'], 10); await kanskje(['Allow'], 5); await vent(4000); skriv('samle-i-gang'); bilde('samle-i-gang');
    merk('logg sti'); await trykk('Logg sti'); skriv('velg-sti'); bilde('velg-sti'); await vent(1000); await trykk('Sti', 20, 4000);
    const gaar = async () => { for (let i = 0; i < 8; i++) { if (finn('Stien er slutt')) return true; await vent(1000); } return false; };
    for (let i = 0; i < 3 && !await gaar(); i++) { merk('prøver «Logg sti» igjen'); await kanskje('Logg sti', 10); await kanskje('Sti', 10); await vent(3000); }
    await til('Stien er slutt'); merk('stien logges'); bilde('sti-gaar'); gps.fart = 1.8; await vent(6000);
    merk('låser'); await las(); await vent(1500); merk('låst skjerm'); await visVarsel('varsel-samle'); await vaken(4);
  }), før);
  await las(); await vent(75_000); await vekk();
  prov('cmd statusbar collapse');
  await del('5-samle-slutt', () => opptak('5-samle-slutt', async () => {
    merk('låst skjerm'); await visVarsel('varsel-samle-2'); await vaken(3); await opne(); merk('låst opp'); await vent(4000); bilde('stien-er-husket'); skriv('stien-er-husket'); gps.fart = 0;
    await trykk(['Stien er slutt', 'Ferdig']); await vent(2500); skriv('sti-ferdig'); bilde('sti-ferdig'); merk('send'); await trykk('Samler inn', 15, 2500); bilde('samler-meny'); skriv('samler-meny'); await trykk('Send'); await vent(2000); skriv('send'); await kanskje('Send nå', 5); await vent(3500); bilde('sendt'); skriv('sendt');
  }), før);
  si(galt ? `${galt} deler gikk galt` : 'Ferdig'); if (galt) process.exitCode = 1;
} catch (e) { si(`FEIL ${e.message.split('\n')[0]}`); try { bilde('feil'); skriv('feil'); } catch { /* telefonen svarer ikke */ } process.exitCode = 1; }
process.exit();
