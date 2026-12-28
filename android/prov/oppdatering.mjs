// En ny prøveutgave legges over den forrige: løpet, sporet og innloggingen skal være der etterpå. En utgave med en annen nøkkel skal nektes.
// node android/prov/oppdatering.mjs <forrige.apk> <ny.apk> <mappe til resultatet>
// Begge signeres med den samme engangsnøkkelen, som lages her. Den faste prøvenøkkelen finnes bare på PC-en til eieren, og skal aldri hit. At den virker, kontrolleres der (android/signer-prove.mjs).
import fs from 'node:fs';
import path from 'node:path';
import { randomBytes } from 'node:crypto';
import { execFileSync, spawnSync } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';
import { ro } from './ro.mjs';

const [forrige, ny, ut] = process.argv.slice(2);
if (!forrige || !ny || !ut) throw new Error('Bruk: oppdatering.mjs <forrige.apk> <ny.apk> <mappe>');
const ID = 'no.stromberg.okart.prove', KODE = 'no.stromberg.okart.app', VAAR = 'https://omap.stromberg.no', FILER = `/data/data/${ID}/files`, VERKTOY = path.join(process.env.ANDROID_HOME, 'build-tools', '36.0.0');
fs.mkdirSync(ut, { recursive: true });
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 90_000 }), sh = k => adb('shell', k).toString().trim(), prov = k => { try { return sh(k); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = t => console.log(`${new Date().toISOString().slice(11, 19)} ${t}`), krav = [], skal = (navn, ok, maalt = '') => { krav.push([navn, !!ok, String(maalt)]); si(`${ok ? 'ja ' : 'NEI'} ${navn}${maalt === '' ? '' : `: ${maalt}`}`); };
async function til(hva, f, sekunder = 60) { for (let i = 0; i < sekunder * 2; i++) { const s = await f(); if (s) return s; await vent(500); } throw new Error(`Ventet ${sekunder} s på: ${hva}`); }
async function js(kode) {
  adb('forward', 'tcp:9333', `localabstract:webview_devtools_remote_${prov(`pidof ${ID}`).split(' ')[0]}`);
  const side = (await (await fetch('http://127.0.0.1:9333/json')).json()).find(s => s.type === 'page'), ws = new WebSocket(side.webSocketDebuggerUrl);
  await new Promise((ja, nei) => { ws.onopen = ja; ws.onerror = () => nei(new Error('Får ikke kontakt med siden')); });
  try {
    const { result, error } = await new Promise((ja, nei) => { ws.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id === 1) ja(m); }; ws.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: kode, awaitPromise: true, returnByValue: true } })); setTimeout(() => nei(new Error('Siden svarte ikke')), 20_000); });
    if (error || result.exceptionDetails) throw new Error(error?.message ?? result.exceptionDetails.exception?.description);
    return result.result.value;
  } finally { ws.close(); }
}
const jsEller = async k => { try { return await js(k); } catch { return null; } };
const LOPET = `${VAAR}/vis?prove=1&hav=1`, apne = () => sh(`am start -W -a android.intent.action.VIEW -d '${LOPET}' -n ${ID}/${KODE}.Skall`), klar = () => til('siden er åpen', () => jsEller('document.documentElement.dataset.klar'));

// ---------- nøklene, bare til denne prøven ----------
const engang = randomBytes(18).toString('hex');
const signer = (inn, navn, nokkel) => {
  const fil = path.join(ut, `${nokkel}.ks`), miljo = { ...process.env, ENGANG: engang }, ferdig = path.join(ut, navn);
  if (!fs.existsSync(fil)) execFileSync('keytool', ['-genkeypair', '-keystore', fil, '-alias', 'prove', '-keyalg', 'RSA', '-keysize', '2048', '-validity', '2', '-dname', `CN=${nokkel}`, '-storepass:env', 'ENGANG'], { env: miljo, stdio: 'ignore' });
  execFileSync(path.join(VERKTOY, 'apksigner'), ['sign', '--ks', fil, '--ks-pass', 'env:ENGANG', '--out', ferdig, inn], { env: miljo });
  return ferdig;
};
const nummer = () => Number(/versionCode=(\d+)/.exec(prov(`dumpsys package ${ID}`))?.[1]);
/** Alt om løpene, med innholdet, så en fil som er byttet eller tømt, oppdages. */
const lopene = () => prov(`cd ${FILER}/lop && md5sum *`).split('\n').sort().join('\n');

try {
  for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } }
  await vent(3000); adb('wait-for-device');
  await ro(prov, si, Number(sh('getprop ro.build.version.sdk')));
  const a = signer(forrige, 'forrige.apk', 'samme'), b = signer(ny, 'ny.apk', 'samme'), c = signer(ny, 'annen.apk', 'annen');
  adb('install', '-g', a);
  const foer = nummer();
  apne(); await klar();
  adb('emu', 'geo', 'fix', '-27.479', '65.117');
  await til('Start kan trykkes', () => jsEller(`!document.querySelector('#start').hidden && !document.querySelector('#start').disabled`), 90);
  await js(`document.querySelector('#start').click()`);
  await til('løpet går', () => jsEller(`document.title === 'går'`));
  await vent(12_000);
  await js(`document.querySelector('#slutt').click()`);
  await til('løpet er slutt', () => jsEller(`document.title === 'slutt'`));
  await js(`document.cookie = 'prove_oppdatering=her; Max-Age=86400; Path=/; Secure'; localStorage.setItem('prove-oppdatering', 'her'); 1`);
  // Den som oppdaterer, har installasjonen fremst. Appen er da lagt bort, og det er da den skriver innloggingen til disken
  sh('input keyevent 3');
  await vent(3000);
  sh(`am force-stop ${ID}`); // det gjør telefonen selv når den legger inn en ny utgave
  const gamle = lopene();
  skal('det ligger et løp på telefonen før oppdateringen', gamle.split('\n').length >= 2, `${gamle.split('\n').length} filer, utgave ${foer}`);

  const nektet = spawnSync('adb', ['-s', 'emulator-5554', 'install', '-r', c], { encoding: 'utf8' });
  skal('en utgave med en annen nøkkel nektes', /INSTALL_FAILED_UPDATE_INCOMPATIBLE/.test(nektet.stdout + nektet.stderr) && nummer() === foer);
  skal('og løpene er urørt', lopene() === gamle);

  const svar = adb('install', '-r', '-g', b).toString();
  const naa = nummer();
  skal('den nye utgaven legges over den gamle', /Success/.test(svar) && naa > foer, `${foer} til ${naa}`);
  skal('løpene er helt like etterpå', lopene() === gamle);
  apne(); await klar();
  skal('appen viser løpet fra før oppdateringen', await til('resultatet er der', () => jsEller(`document.title === 'slutt'`), 20).catch(() => false));
  skal('innloggingen er der', await js(`document.cookie.includes('prove_oppdatering=her')`));
  skal('det siden husker, er der', await js(`localStorage.getItem('prove-oppdatering') === 'her'`));
} catch (e) { skal('oppdateringen', false, e.message.split('\n')[0]); console.log(e.stack); }
for (const f of fs.readdirSync(ut)) if (/\.(ks|apk|idsig)$/.test(f)) fs.rmSync(path.join(ut, f));
const tekst = `### En ny utgave over den gamle\n\n| | Krav | Målt |\n|---|---|---|\n${krav.map(([k, b, m]) => `| ${b ? 'ja' : '**NEI**'} | ${k} | ${m} |`).join('\n')}\n`;
console.log(tekst);
fs.writeFileSync(path.join(ut, 'resultat.md'), tekst);
if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `${tekst}\n`);
process.exit(krav.every(k => k[1]) ? 0 : 1);
