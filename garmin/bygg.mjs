// Bygger klokkeappen med Garmins program, som må være hentet med SDK Manager. Alt som lages, havner i garmin/ut/, og den mappen er ikke med i prosjektet.
//   node garmin/bygg.mjs fr965              appen til én klokke:   ut/okart-fr965.prg
//   node garmin/bygg.mjs fr965 --prove      prøveutgaven, til simulatoren og prov/tjener.mjs
//   node garmin/bygg.mjs fr965 --test       enhetsprøvene, med hele fasiten
//   node garmin/bygg.mjs --butikk           alle klokkene i én fil: ut/okart.iq
// Legg til --kjor for å starte den i simulatoren, som må være åpen. Alt appen skriver, kommer her.
// Miljøvariabelen OKART_NOKKEL er stien til signeringsnøkkelen. Den skal aldri inn i prosjektet. Java finnes gjennom JAVA_HOME eller PATH, og CIQ_SDK er mappen til Garmins program når det ikke ligger der SDK Manager legger det.
import { spawnSync } from 'node:child_process'; import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const HER = import.meta.dirname, UT = path.join(HER, 'ut'), arg = process.argv.slice(2), har = n => arg.includes(`--${n}`), enhet = arg.find(a => !a.startsWith('--')), nei = t => { console.error(t); process.exit(1); };
const nøkkel = process.env.OKART_NOKKEL || nei('Sett OKART_NOKKEL til stien til signeringsnøkkelen.'); if (!enhet && !har('butikk')) nei('Skriv hvilken klokke, for eksempel fr965.');
const garmin = process.platform === 'win32' ? path.join(process.env.APPDATA, 'Garmin/ConnectIQ') : process.platform === 'darwin' ? path.join(os.homedir(), 'Library/Application Support/Garmin/ConnectIQ') : path.join(os.homedir(), '.Garmin/ConnectIQ');
const sdk = process.env.CIQ_SDK || fs.readFileSync(path.join(garmin, 'current-sdk.cfg'), 'utf8').trim(), java = process.env.JAVA_HOME ? path.join(process.env.JAVA_HOME, 'bin/java') : 'java', kjør = (...a) => spawnSync(java, a, { stdio: 'inherit' }).status ?? nei('Fant ikke Java.');
fs.mkdirSync(UT, { recursive: true }); const slag = har('test') ? 'test' : har('prove') ? 'prove' : '', fil = path.join(UT, har('butikk') ? 'okart.iq' : `okart-${enhet}${slag && `-${slag}`}.prg`);
if (slag === 'prove') (await import('./prov/tjener.mjs')).skrivRuter(path.join(UT, 'ruter')); if (slag === 'test') (await import('./prov/lag-fasit.mjs')).lag(path.join(UT, 'fasit'));
const status = kjør('-Xms256m', '-Dfile.encoding=UTF-8', '-jar', path.join(sdk, 'bin/monkeybrains.jar'), '-o', fil, '-f', path.join(HER, slag ? `${slag}.jungle` : 'monkey.jungle'), '-y', nøkkel, '-w', '-l', '1', ...(har('butikk') ? ['-e', '-r'] : ['-d', enhet, ...(slag ? [] : ['-r'])]), ...(slag === 'test' ? ['-t'] : [])); if (status) process.exit(status); console.log(`Bygd: ${path.relative(process.cwd(), fil)}, ${Math.round(fs.statSync(fil).size / 1024)} kB`);
if (har('kjor')) kjør('-classpath', path.join(sdk, 'bin/monkeybrains.jar'), 'com.garmin.monkeybrains.monkeydodeux.MonkeyDoDeux', '-f', fil, '-d', enhet, '-s', path.join(sdk, 'bin', process.platform === 'win32' ? 'shell.exe' : 'shell'), ...(slag === 'test' ? ['-t'] : []));
