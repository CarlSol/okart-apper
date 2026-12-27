// Går den korteste turen i «Mål nøyaktighet» i emulator: trykker seg gjennom alle stegene, og ser at loggen og resultatet er riktige. Stedene er til havs.
// node android/prov/gnss.mjs <okart-prove.apk> <mappe til resultatet>
import fs from 'node:fs';
import path from 'node:path';
import { execFile, execFileSync } from 'node:child_process';
import { setTimeout as vent } from 'node:timers/promises';

const [prove, ut] = process.argv.slice(2);
if (!prove || !ut) throw new Error('Bruk: gnss.mjs <okart-prove.apk> <mappe>');
const ID = `${/^okart\.id=(.+)$/m.exec(fs.readFileSync(new URL('../gradle.properties', import.meta.url), 'utf8'))[1].trim()}.prove`, KODE = 'no.stromberg.okart.app';
fs.mkdirSync(ut, { recursive: true });
const adb = (...a) => execFileSync('adb', ['-s', 'emulator-5554', ...a], { maxBuffer: 2 ** 28, timeout: 90_000 });
const sh = kommando => adb('shell', kommando).toString().trim();
const prov = kommando => { try { return sh(kommando); } catch (e) { return `${e.stdout ?? ''}`.trim(); } };
const si = tekst => console.log(`${new Date().toISOString().slice(11, 19)} ${tekst}`);
const bilde = navn => fs.writeFileSync(path.join(ut, `${navn}.png`), adb('exec-out', 'screencap', '-p'));
const feil = [];
const krev = (navn, ok, mer = '') => { si(`${ok ? 'ja ' : 'NEI'} ${navn} ${mer}`); if (!ok) feil.push(navn); };

function skjerm() {
  prov('rm -f /sdcard/skjerm.xml; uiautomator dump /sdcard/skjerm.xml');
  return [...prov('cat /sdcard/skjerm.xml').matchAll(/<node [^>]*?text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/g)].map(([, tekst, a, b, c, d]) => ({ tekst, x: (+a + +c) >> 1, y: (+b + +d) >> 1 }));
}
const naa = () => skjerm().find(q => /^Steg \d+ av \d+$/.test(q.tekst))?.tekst ?? '';
/** Trykker på det første av ordene som finnes. Ligger det lenger ned, rulles det dit. */
async function trykk(...ord) {
  for (let i = 0; i < 12; i++) {
    const treff = skjerm().find(q => ord.some(o => q.tekst.toLowerCase() === o.toLowerCase()));
    if (treff) { sh(`input tap ${treff.x} ${treff.y}`); await vent(1200); return treff.tekst; }
    sh(`input swipe 540 1500 540 ${i % 6 < 4 ? 700 : 2200} 300`);
    await vent(700);
  }
  bilde('fant-ikke');
  throw new Error(`Fant ikke «${ord[0]}». På skjermen: ${skjerm().map(q => q.tekst).join(' | ').slice(0, 400)}`);
}

for (let i = 0; ; i++) { try { adb('root'); break; } catch (e) { if (i > 8) throw e; await vent(5000); } }
await vent(3000);
adb('wait-for-device');
sh('settings put system screen_off_timeout 1800000');
prov('cmd location set-location-enabled true');
adb('install', '-r', '-g', prove);
adb('logcat', '-c');
sh(`am start -W -n ${ID}/${KODE}.Maalskjerm`);
await vent(3000);
const mappe = `/data/data/${ID}`;
const gps = setInterval(() => execFile('adb', ['-s', 'emulator-5554', 'emu', 'geo', 'fix', '-30.0', (10 + Math.random() / 1e5).toFixed(7), '10', '12', '1'], { timeout: 5000 }, () => {}), 1000);
try {
  sh(`am start -W -n ${ID}/${KODE}.Maalskjerm`);
  await vent(2000);
  bilde('1-forside');
  for (let i = 0; i < 3 && !skjerm().some(q => q.tekst === 'Greit'); i++) await trykk('Start turen'); // like etter oppstart kan systemet ta det første trykket
  krev('uten punkter sier appen hva som mangler', skjerm().some(q => /Velg A og B på kartet for Gran først/.test(q.tekst)));
  await trykk('Greit');
  await trykk('Velg A og B på kartet (Gran)');
  await vent(6000);
  await trykk('Hit jeg er');
  if (skjerm().some(q => q.tekst === 'Greit')) await trykk('Greit');
  await vent(8000);
  bilde('1b-kart');
  await trykk('Her er A');
  await trykk('Her er B');
  krev('B oppå A blir ikke godtatt', skjerm().some(q => /for nær A/.test(q.tekst)));
  await trykk('Greit');
  sh('input swipe 540 1000 640 1000 800');
  await vent(1000);
  await trykk('Her er B');
  bilde('1c-valgt');
  krev('avstanden vises', skjerm().some(q => /ligger \d+ meter fra hverandre/.test(q.tekst)));
  await trykk('Lagre A og B');
  for (let i = 0; i < 40 && !skjerm().some(q => /A og B er lagret/.test(q.tekst)); i++) await vent(1000);
  await trykk('Greit');
  krev('forsiden viser at punktene er valgt', skjerm().some(q => /Gran: A og B er valgt/.test(q.tekst)));
  krev('ingen tall må skrives', /Gran A; [\d.-]+; [\d.-]+/.test(prov(`cat ${mappe}/shared_prefs/maal.xml`)));
  await trykk('Start turen');
  for (let i = 0; !naa() && i < 10; i++) await vent(1000);
  await vent(6000);
  bilde('2-steg');
  const av = Number(naa().split(' ').at(-1));
  krev('turen har stegene for ett sted', av >= 15, `${av} steg`);
  let kamera = false, steiner = false;
  for (let i = 0; i < 70; i++) {
    const s = naa();
    if (!s) break;
    if (!kamera && skjerm().some(q => q.tekst === 'Bruk kameraet på veien')) {
      kamera = true;
      await trykk('Bruk kameraet på veien');
      bilde('3-kamera');
      await trykk('Ja');
      await vent(3000);
      bilde('4-uten-arcore');
      krev('uten ARCore sier appen fra, og turen går videre', skjerm().some(q => /Turen går fint uten/.test(q.tekst)));
      await trykk('Greit');
    }
    if (!steiner && skjerm().some(q => /pek ut steinene/i.test(q.tekst))) {
      steiner = true;
      await trykk('Pek ut steiner');
      await vent(2000);
      krev('uten ARCore tilbys kartet', skjerm().some(q => /legge steinen på kartet selv/.test(q.tekst)));
      await trykk('Åpne kartet');
      await vent(1500);
      await trykk('Ny stein her');
      const { w, h } = adb('exec-out', 'screencap', '-p').subarray(16, 24).reduce((o, b, i) => (o[i < 4 ? 'w' : 'h'] = o[i < 4 ? 'w' : 'h'] * 256 + b, o), { w: 0, h: 0 }), tett = +sh('wm density').match(/(\d+)\s*$/)[1] / 160;
      bilde('7-stein');
      // Håndtaket er 62 dp ned og til høyre for midten av kartet. Kartet ligger mellom teksten og avkryssingen
      const alle = skjerm(), kryss = alle.find(q => /^Flytt alle/.test(q.tekst)), om = alle.find(q => /håndtaket/.test(q.tekst)), my = Math.round(((om.y + 22 * tett) + (kryss.y - 28 * tett)) / 2), x = Math.round(w / 2 + 62 * tett), y = Math.round(my + 62 * tett);
      si(`skjermen er ${w} x ${h}. Drar håndtaket fra ${x}, ${y}`);
      sh(`input swipe ${x} ${y} ${x + 200} ${y - 200} 800`);
      await vent(1000);
      bilde('8-flyttet');
      await trykk('Ny stein her'); // den er lagt for hånd, og skal ikke rettes
      await vent(500);
      bilde('9-to');
      await trykk('Ferdig');
      await vent(1500);
      continue;
    }
    if (/^Steg 4 /.test(s)) await vent(12_000); // et stopp som er langt nok til et snitt
    await trykk('Jeg er der. Neste', 'Hopp over dette steget');
  }
  krev('kameraet ble tilbudt', kamera);
  await vent(2000);
  bilde('5-ferdig');
  // Avstandene i egne felter: A og B til stein 1, og høyre
  for (const [hint, tall] of [['Meter mellom A og B', '17'], ['Meter fra A', '8,5'], ['Meter fra B', '9']]) { await trykk(hint); sh(`input text '${tall}'`); await vent(600); }
  await trykk('Høyre');
  bilde('5b-avstander');
  krev('avstandene er tatt vare på', /Gran 1;8,5;9;h/.test(prov(`cat ${mappe}/shared_prefs/maal.xml`)));
  await trykk('Regn ut resultatet');
  await vent(4000);
  const tekster = new Set();
  for (let i = 0; i < 20 && !tekster.has('Googles vilkår'); i++) { for (const q of skjerm()) tekster.add(q.tekst); if (i === 2) bilde('6-resultat'); sh('input swipe 540 1700 540 900 300'); await vent(700); }
  const alt = [...tekster].join('\n');
  krev('båndmålene er i filen til turen', /^Okart,0,baand,Gran 1,8\.5,9,h$/m.test(prov(`tail -n 12 ${mappe}/files/maal/*.txt`)));
  krev('resultatet kom på skjermen', /Om målingen/.test(alt) && /flyttet [\d,]+ m til rammen/.test(alt));
  krev('Googles navn og lenker står på siden', /Google Play-tjenester for AR/.test(alt) && /Googles personvernregler/.test(alt));
  const fil = sh(`ls ${mappe}/files/maal/`).split('\n')[0], logg = adb('shell', `cat '${mappe}/files/maal/${fil}'`).toString(), tell = r => (logg.match(r) || []).length;
  fs.writeFileSync(path.join(ut, 'logg.txt'), logg);
  krev('GPS, filter og satellitter er logget', tell(/^Fix,GPS,/gm) > 20 && tell(/^Okart,\d+,filter,/gm) > 20 && tell(/^Okart,\d+,sat,/gm) > 5, `${tell(/^Fix,GPS,/gm)} GPS, ${tell(/^Fix,FLP,/gm)} fused, ${tell(/^Raw,/gm)} rå, ${tell(/^Okart,\d+,gga,/gm)} gga`);
  krev('«her» er skrevet ved de kjente punktene', tell(/^Okart,\d+,her,Gran A$/gm) >= 4 && tell(/^Okart,\d+,her,Gran B$/gm) >= 2);
  krev('steinen ble satt og dratt, og den neste ligger der den ble lagt', tell(/^Okart,\d+,satt,/gm) === 2 && tell(/^Okart,\d+,plass,\d+,[-\d.E]+,[-\d.E]+,alle$/gm) >= 1 && tell(/,rettet$/gm) === 0 && tell(/^Okart,\d+,kart,/gm) === 1);
  krev('alle stegene er i loggen', tell(/^Okart,\d+,oppgave,/gm) === av);
  const raa = logg.split('\n').find(l => l.startsWith('Raw,')), hode = logg.split('\n').find(l => l.startsWith('# Raw,'));
  if (raa) krev('råmålingene har like mange felt som overskriften', raa.split(',').length === hode.split(',').length, `${raa.split(',').length}`);
  else si('emulatoren gir ingen råmålinger. Det må prøves på en telefon');
  krev('tjenesten er borte etterpå', !/MaalTjeneste/.test(prov(`dumpsys activity services ${ID}`)));
  // Loggen: skal ligge der selv om appen stoppes midt i, og ikke forveksles med turen
  await trykk('Stå stille og logg');
  await trykk('Et sted jeg ikke vet nøyaktig');
  await vent(4000);
  bilde('10-logg');
  sh('input keyevent 223');
  await vent(12_000);
  sh(`am force-stop ${ID}`);
  sh('input keyevent 224');
  await vent(1000);
  prov('wm dismiss-keyguard');
  const loggfil = sh(`ls ${mappe}/files/maal/`).split('\n').find(q => / logg\.txt/.test(q)) ?? '', innhold = loggfil && adb('shell', `cat '${mappe}/files/maal/${loggfil.trim()}'`).toString();
  krev('loggen gikk med skjermen av, og er der etter at appen ble stoppet', (innhold.match(/^Fix,GPS,/gm) ?? []).length >= 8, `${(innhold.match(/^Fix,GPS,/gm) ?? []).length} GPS, ${(innhold.match(/^Raw,/gm) ?? []).length} rå`);

  // En ny logg skriver aldri over eller fjerner det gamle
  sh(`am start -W -n ${ID}/${KODE}.Maalskjerm`);
  await vent(2500);
  krev('turen og loggen vises begge to', sh(`ls ${mappe}/files/maal/`).split('\n').length === 2);
  await trykk('Lagre og del loggen');
  await vent(3000);
  bilde('10b-del');
  sh('input keyevent 4');
  await vent(1500);

  // Kartet i Norge, og en brettbar telefon lukket og åpen (omtrentlige mål)
  sh(`am start -W -n ${ID}/${KODE}.Maalskjerm`);
  await vent(2500);
  await trykk('Velg A og B på nytt (Gran)');
  await trykk('Søk');
  sh("input text 'Galdhopiggen'");
  await vent(800);
  await trykk('Søk');
  await vent(6000);
  const treff = skjerm().find(q => /^Galdhøpiggen/.test(q.tekst));
  krev('søket fant stedet', !!treff);
  if (treff) sh(`input tap ${treff.x} ${treff.y}`);
  await vent(10_000);
  bilde('11-kart-norge');
  for (const [navn, maal, tett] of [['lukket', '1080x2520', 440], ['apen', '1968x2184', 374]]) {
    sh(`wm size ${maal}`);
    sh(`wm density ${tett}`);
    await vent(8000);
    bilde(`12-kart-${navn}`);
    krev(`kartet er med når telefonen er ${navn}`, skjerm().some(q => q.tekst === 'Her er A'));
  }
  sh(`am force-stop ${ID}`);
  sh(`am start -W -n ${ID}/${KODE}.Maalskjerm`);
  await vent(4000);
  bilde('13-forside-apen');
  krev('forsiden virker når telefonen er åpen', skjerm().some(q => q.tekst === 'Mål nøyaktighet'));
  sh('wm size reset');
  sh('wm density reset');
} finally {
  clearInterval(gps);
  fs.writeFileSync(path.join(ut, 'logcat.txt'), adb('logcat', '-d').toString().split('\n').filter(l => /AndroidRuntime|okart|Watchdog|ANR in|GnssHal|gnss.*(fail|died)/i.test(l)).slice(-2000).join('\n'));
}
krev('ingen krasj', !/FATAL EXCEPTION/.test(fs.readFileSync(path.join(ut, 'logcat.txt'), 'utf8')));
if (feil.length) { console.log(`Feil: ${feil.join(', ')}`); process.exit(1); }
process.exit(0);
