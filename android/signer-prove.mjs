// Signerer prøveappen med den faste prøvenøkkelen, så en ny utgave legges over den gamle og løpene blir liggende. Går bare på PC-en til eieren, for nøkkelen finnes bare der. Aldri på GitHub.
//   node android/signer-prove.mjs lag                         lager nøkkelen, én gang
//   node android/signer-prove.mjs signer <inn.apk> <ut.apk>   signerer, og kontrollerer
//   node android/signer-prove.mjs passord                     legger passordet på utklippstavlen, til kopien i passordhvelvet
// Bare for prøveappen. Butikkappen har sin egen nøkkel (signer.mjs), og dette skriptet nekter å signere den.
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

/** Den eneste appen som kan signeres med nøkkelen. */
export const APP = 'no.stromberg.okart.prove';
/** SHA-256 av sertifikatet. Ikke hemmelig: det står i hver app som er signert med nøkkelen. */
export const AVTRYKK = '9a71f5388c3838541ed316ac9779d112173bc7f18a2ab234511fbf8e5dd5661d';
const MAPPE = path.join(os.homedir(), '.okart-prove'), NOKKEL = path.join(MAPPE, 'prove.p12'), LAAST = path.join(MAPPE, 'passord.key'), ALIAS = 'prove';
const nei = t => { console.error(t); process.exit(1); };
const kjor = (hva, a, miljo = {}) => { const r = spawnSync(hva, a, { encoding: 'utf8', env: { ...process.env, ...miljo } }); if (r.error) nei(`Fant ikke ${path.basename(hva)}.`); return r; };
/** Java og Android-verktøyene, uten å gå gjennom et skall, så ingenting havner på en kommandolinje. */
const java = navn => path.join(process.env.JAVA_HOME || 'C:/Prosjekter/jdk-17/jdk-17.0.21.1+2', 'bin', navn), verktoy = path.join(process.env.ANDROID_HOME || 'C:/Prosjekter/android-sdk', 'build-tools', '36.0.0');
const apksigner = (a, miljo) => kjor(java('java'), ['-jar', path.join(verktoy, 'lib', 'apksigner.jar'), ...a], miljo);
const pwsh = (kode, miljo) => kjor('pwsh', ['-NoProfile', '-NonInteractive', '-Command', kode], miljo);
/** Windows låser opp passordet, og bare for brukeren som låste det, på denne PC-en. */
const passord = () => { const r = pwsh(`ConvertFrom-SecureString -AsPlainText (Get-Content -Raw -LiteralPath $env:FIL | ConvertTo-SecureString)`, { FIL: LAAST }), p = r.stdout.trim(); if (r.status || p.length < 32) nei('Passordet kan ikke låses opp. Det går bare for eieren, på denne PC-en.'); return p; };
/** Id-en til appen, eller null når filen ikke kan leses. */
export const appId = apk => /^package: name='([^']+)'/m.exec(kjor(path.join(verktoy, 'aapt2'), ['dump', 'badging', apk]).stdout)?.[1] ?? null;
const avtrykkene = apk => { const r = apksigner(['verify', '--print-certs', '--min-sdk-version', '26', apk]); return r.status ? [] : [...r.stdout.matchAll(/certificate SHA-256 digest: ([0-9a-f]{64})/g)].map(m => m[1]); };

function lag() {
  if (process.platform !== 'win32') nei('Nøkkelen lages bare på PC-en til eieren.');
  if (fs.existsSync(NOKKEL) || AVTRYKK) nei('Nøkkelen finnes alt. En ny ville tvunget alle testerne til å slette appen.');
  // Mappen låses før det ligger noe i den. Passordet lages og låses i Windows, og skrives aldri ut
  const r = pwsh(`$ErrorActionPreference = 'Stop'
    New-Item -ItemType Directory -Path $env:MAPPE | Out-Null
    icacls $env:MAPPE /inheritance:r /grant:r "$([Security.Principal.WindowsIdentity]::GetCurrent().User.Value | ForEach-Object { '*' + $_ }):(OI)(CI)F" | Out-Null
    if ($LASTEXITCODE) { throw 'icacls' }
    $tegn = [char[]]((48..57) + (65..90) + (97..122))
    $p = -join (1..32 | ForEach-Object { $tegn[[Security.Cryptography.RandomNumberGenerator]::GetInt32($tegn.Length)] })
    ConvertTo-SecureString $p -AsPlainText -Force | ConvertFrom-SecureString | Set-Content -NoNewline -LiteralPath $env:FIL`, { MAPPE, FIL: LAAST });
  if (r.status) nei('Mappen eller passordet kunne ikke lages.');
  const k = kjor(java('keytool'), ['-genkeypair', '-keystore', NOKKEL, '-storetype', 'PKCS12', '-alias', ALIAS, '-keyalg', 'RSA', '-keysize', '4096', '-validity', '10000', '-dname', 'CN=O-kart prove', '-storepass:env', 'OKART_PROVE'], { OKART_PROVE: passord() });
  if (k.status) nei('Nøkkelen kunne ikke lages.');
  const s = kjor(java('keytool'), ['-list', '-v', '-keystore', NOKKEL, '-alias', ALIAS, '-storepass:env', 'OKART_PROVE'], { OKART_PROVE: passord(), JAVA_TOOL_OPTIONS: '-Duser.language=en' });
  console.log(`Laget. Avtrykket: ${/SHA256: ([0-9A-F:]+)/.exec(s.stdout)?.[1].replaceAll(':', '').toLowerCase()}`);
}

function signer(inn, ut) {
  if (!inn || !ut) nei('Bruk: node android/signer-prove.mjs signer <inn.apk> <ut.apk>');
  if (!AVTRYKK) nei('Nøkkelen er ikke laget.');
  if (!fs.existsSync(inn)) nei(`Fant ikke ${inn}.`);
  if (path.resolve(inn) === path.resolve(ut)) nei('Den ferdige filen må ha et annet navn.');
  const id = appId(inn);
  if (id !== APP) nei(`Nektet: dette er ${id ?? 'ikke en app'}. Prøvenøkkelen er bare for ${APP}.`);
  const r = apksigner(['sign', '--ks', NOKKEL, '--ks-key-alias', ALIAS, '--ks-pass', 'env:OKART_PROVE', '--v4-signing-enabled', 'false', '--out', ut, inn], { OKART_PROVE: passord() });
  if (r.status) { fs.rmSync(ut, { force: true }); nei('Signeringen gikk ikke.'); }
  const a = avtrykkene(ut);
  if (a.length !== 1 || a[0] !== AVTRYKK) { fs.rmSync(ut, { force: true }); nei('Filen er ikke signert med den faste prøvenøkkelen.'); }
  console.log(`Signert og kontrollert: ${ut}\nApp: ${id}\nAvtrykk: ${a[0]}`);
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [hva, inn, ut] = process.argv.slice(2);
  if (hva === 'lag') lag(); else if (hva === 'signer') signer(inn, ut);
  else if (hva === 'passord') { const r = pwsh('Get-Content -Raw -LiteralPath $env:FIL | ConvertTo-SecureString | ConvertFrom-SecureString -AsPlainText | Set-Clipboard', { FIL: LAAST }); console.log(r.status ? 'Passordet kan ikke låses opp.' : 'Passordet ligger på utklippstavlen. Lim det inn i passordhvelvet, og kopier så noe annet.'); }
  else nei('Bruk: lag, signer <inn.apk> <ut.apk> eller passord');
}
