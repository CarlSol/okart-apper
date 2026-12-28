// Skal «Trygg trening» prøves i emulator for denne endringen? Leser navnene på filene som er endret siden forrige grønne kjøring, én på hver linje.
// node android/prov/velg.mjs < filer
// Listen er det som IKKE angår den. En ny fil er derfor alltid med til noen har sagt noe annet.
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const ANDRE = [
  /\.md$/, /^felles\/bro\/bro\.json$/, /^felles\/bro\/prove\/(index|samle|ruter|side)\./, /^felles\/bro\/prove\/(prove|kall)\./, /^felles\/spor\/(?!lop\.json)/,
  /^android\/prov\/(inn|lop|oppdatering)\.mjs$/, /^android\/signer-prove\.mjs$/, /^\.gitignore$/, /^android\/(app|regler\/src\/test)\//, /^android\/okart\/src\/test\/(?!.*Trygg)/, /^android\/okart\/src\/ekte\//,
  /^android\/okart\/src\/main\/kotlin\/no\/stromberg\/okart\/app\/(Innlogging|Logg\w*|Turer|Varselvalg)\.kt$/,
  /^(apple|garmin|klokke|skript|watch)\//,
];
export const trengs = filer => filer.filter(f => f && !ANDRE.some(r => r.test(f)));

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const filer = fs.readFileSync(0, 'utf8').split('\n').map(f => f.trim()).filter(Boolean), t = filer.includes('ALT') ? ['ALT'] : trengs(filer);
  console.error(t.length ? `Trygg trening prøves. Endret: ${t.slice(0, 12).join(', ')}` : `Trygg trening prøves ikke. ${filer.length} endrede filer, og ingen av dem angår den.`);
  console.log(`trygg=${t.length > 0}`);
}
