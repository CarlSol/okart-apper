// Lager lydene i appene som WAV, av tallene under «lyder» i felles/bro/bro.json. De skal høres ut som lydene på nettsiden.
// node felles/lyd/lag-lyd.mjs            lager filene på nytt
// node felles/lyd/lag-lyd.mjs --sjekk    sier fra når en fil ikke er lik det skriptet lager
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const TAKT = 44100; // målinger i sekundet
const STYRKE = 0.6; // av det høyeste filen kan gi
const INN = 0.01, UT = 0.02; // sekunder lyden bruker på å komme og gå, så den ikke klikker
const STILLE = 0.06; // mellom tonene
const FILER = { start: 'start', post: 'post', 'mål': 'maal', feil: 'feil' }; // Android godtar bare små bokstaver fra a til z i navnet

/**
 * En firkantbølge uten de delene som ligger over det filen kan gjengi. Uten det får tonen lave bilyder.
 * Slik lager nettlesere den også. 1,179 er toppen den får av at de høyeste delene mangler.
 */
function firkant(hertz, sekunder) {
  let sum = 0;
  for (let n = 1; n * hertz < TAKT / 2; n += 2) sum += Math.sin(2 * Math.PI * n * hertz * sekunder) / n;
  return sum * 4 / Math.PI / 1.179;
}

/** Alle tonene etter hverandre som tall fra -1 til 1. */
export function lyd(toner) {
  const ut = [];
  toner.forEach(([hertz, lengde, stille = STILLE], nr) => {
    const antall = Math.round(lengde * TAKT);
    for (let i = 0; i < antall; i++) {
      const naa = i / TAKT;
      const hoyde = Math.min(1, naa / INN, (lengde - naa) / UT);
      ut.push(STYRKE * hoyde * firkant(hertz, naa));
    }
    if (nr < toner.length - 1) for (let i = 0; i < Math.round(stille * TAKT); i++) ut.push(0);
  });
  return ut;
}

/** Tallene som en WAV-fil med én kanal og 16 biter. */
export function wav(tall) {
  const hode = Buffer.alloc(44), data = Buffer.alloc(tall.length * 2);
  tall.forEach((t, i) => data.writeInt16LE(Math.round(Math.max(-1, Math.min(1, t)) * 32767), i * 2));
  hode.write('RIFF', 0); hode.writeUInt32LE(36 + data.length, 4); hode.write('WAVEfmt ', 8); hode.writeUInt32LE(16, 16);
  hode.writeUInt16LE(1, 20); hode.writeUInt16LE(1, 22); hode.writeUInt32LE(TAKT, 24); hode.writeUInt32LE(TAKT * 2, 28); hode.writeUInt16LE(2, 32); hode.writeUInt16LE(16, 34);
  hode.write('data', 36); hode.writeUInt32LE(data.length, 40);
  return Buffer.concat([hode, data]);
}

/** Navnet på filen og innholdet for hver lyd. */
export function alle() {
  const { lyder } = JSON.parse(fs.readFileSync(new URL('../bro/bro.json', import.meta.url), 'utf8'));
  return Object.entries(lyder).map(([navn, { toner }]) => {
    if (!FILER[navn]) throw new Error(`Lyden «${navn}» har ikke fått et filnavn.`);
    return [new URL(`./${FILER[navn]}.wav`, import.meta.url), wav(lyd(toner))];
  });
}

/** Er filen den samme? Ulike datamaskiner kan runde av ulikt, så hver måling kan bomme med én. */
export function lik(a, b) {
  if (a.length !== b.length || !a.subarray(0, 44).equals(b.subarray(0, 44))) return false;
  for (let i = 44; i < a.length; i += 2) if (Math.abs(a.readInt16LE(i) - b.readInt16LE(i)) > 1) return false;
  return true;
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  for (const [fil, innhold] of alle()) {
    const navn = fil.pathname.split('/').pop();
    if (process.argv.includes('--sjekk')) {
      if (!fs.existsSync(fil) || !lik(fs.readFileSync(fil), innhold)) { console.error(`${navn} er ikke slik skriptet lager den.`); process.exitCode = 1; }
    } else fs.writeFileSync(fil, innhold);
    console.log(`${navn}: ${((innhold.length - 44) / TAKT / 2).toFixed(2)} s, ${Math.round(innhold.length / 1000)} kB`);
  }
}
