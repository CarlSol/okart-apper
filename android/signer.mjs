// Signerer filen til Google Play på egen PC, så nøkkelen aldri forlater den. Trenger bare Java (jarsigner).
//   node android/signer.mjs okart-usignert.aab okart.aab
// Miljøvariablene: OKART_PLAY_NOKKEL er hele stien til nøkkelfilen, OKART_PLAY_ALIAS er navnet på nøkkelen i den, og OKART_PLAY_PASSORD er passordet. Ingen av dem skal inn i prosjektet.
import { spawnSync } from 'node:child_process'; import fs from 'node:fs'; import path from 'node:path';
const nei = t => { console.error(t); process.exit(1); }, [inn, ut] = process.argv.slice(2), { env } = process;
if (!inn || !ut) nei('Bruk: node android/signer.mjs <usignert.aab> <ferdig.aab>');
const mangler = ['OKART_PLAY_NOKKEL', 'OKART_PLAY_ALIAS', 'OKART_PLAY_PASSORD'].filter(n => !env[n]);
if (mangler.length) nei(`Nøkkelen til Google Play mangler. Sett ${mangler.join(' og ')}.`);
if (!fs.existsSync(env.OKART_PLAY_NOKKEL)) nei('Fant ikke nøkkelfilen. OKART_PLAY_NOKKEL skal være hele stien til den.');
if (!fs.existsSync(inn)) nei(`Fant ikke ${inn}.`);
if (path.resolve(inn) === path.resolve(ut)) nei('Den ferdige filen må ha et annet navn.');
const jar = env.JAVA_HOME ? path.join(env.JAVA_HOME, 'bin', 'jarsigner') : 'jarsigner', kjør = (...a) => spawnSync(jar, a, { encoding: 'utf8' });
const s = kjør('-keystore', env.OKART_PLAY_NOKKEL, '-storepass:env', 'OKART_PLAY_PASSORD', '-keypass:env', 'OKART_PLAY_PASSORD', '-sigalg', 'SHA256withRSA', '-digestalg', 'SHA-256', '-signedjar', ut, inn, env.OKART_PLAY_ALIAS);
if (s.error) nei('Fant ikke jarsigner. Den følger med Java (JDK). Sett JAVA_HOME.');
if (s.status) { fs.rmSync(ut, { force: true }); nei(`Signeringen gikk ikke: ${(s.stdout + s.stderr).trim().split('\n').pop()}`); }
if (!/jar verified/.test(kjør('-verify', ut).stdout)) { fs.rmSync(ut, { force: true }); nei('Signaturen kunne ikke bekreftes.'); }
// Den faste nøkkelen til prøveappen skal aldri brukes her. Avtrykket er ikke hemmelig, og står også i signer-prove.mjs
const PROVE = '9a71f5388c3838541ed316ac9779d112173bc7f18a2ab234511fbf8e5dd5661d', bevis = spawnSync(env.JAVA_HOME ? path.join(env.JAVA_HOME, 'bin', 'keytool') : 'keytool', ['-printcert', '-jarfile', ut], { encoding: 'utf8' }).stdout?.replaceAll(':', '').toLowerCase() ?? '';
if (!/sha256 ?[0-9a-f]{64}/.test(bevis) || bevis.includes(PROVE)) { fs.rmSync(ut, { force: true }); nei(bevis.includes(PROVE) ? 'Nektet: dette er nøkkelen til prøveappen. Butikkappen har sin egen.' : 'Avtrykket kunne ikke leses.'); }
console.log(`Signert: ${ut}, ${Math.round(fs.statSync(ut).size / 1024)} kB. Last den opp i Play Console.`);
