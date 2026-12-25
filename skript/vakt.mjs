// Vakten: hindrer at noe privat havner i dette åpne prosjektet. Ingen løse deler, bare Node og git.
//
//   node skript/vakt.mjs                 filene slik de blir i neste commit, og adressen commiten får
//   node skript/vakt.mjs --alt           det samme, og alle gamle utgaver av alle filer og alle commits
//   node skript/vakt.mjs --melding fil   teksten til en commit
//
// Listene står i vakt.json:
//   rot, mapper   filene som kan ligge øverst, og hvilke filtyper hver mappe kan ha
//   storst        største fil i byte
//   epost         adresser som kan stå her, i tillegg til GitHubs anonyme
//   godkjent      { fil, sha256, hva, slipp }. Filer som ikke er tekst, må stå her: en sjekksum betyr at noen har sett på innholdet.
//                 slipp er regler en tekstfil får bryte, for eksempel ["sted"] for prøveskogen. En ny utgave av filen trenger en ny linje, og den gamle blir stående
//
// Finner vakten noe, viser den bare starten på det. Loggen fra GitHub kan alle lese.
import { createHash } from 'node:crypto'; import { spawnSync } from 'node:child_process'; import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url';

export const LISTER = JSON.parse(fs.readFileSync(new URL('./vakt.json', import.meta.url), 'utf8'));
const ANONYM = /@users\.noreply\.github\.com$/i;
const KART = /\.(okart|omap|xmap|ocd|kmz|kml|gpx|fit|tcx|pdf|tiff?|laz|las|shp|gpkg|mbtiles)(\.|$)/i;
const NOKKEL = /(\.(p12|p8|pfx|pem|key|jks|keystore|der|cer|mobileprovision|env)(\.|$)|(^|\/)(\.env|\.dev\.vars|id_rsa|id_ed25519|local\.properties|google-services\.json))/i;
const TEGN = /[\p{L}\p{N}]/u;

/** Tallene for Norge: bredde og lengde i grader, og nord og øst i meter (UTM 32, 33 og 35). */
const iNorge = (a, b) => a >= 57.5 && a <= 71.5 && b >= 4 && b <= 31.6;
const iNorgeUtm = (n, o) => n >= 6.4e6 && n <= 7.95e6 && o >= -1e5 && o <= 1.2e6;

/** Hvor mange biter hvert tegn bærer. Ord ligger på 3 til 4, tilfeldige nøkler over 4,3. */
function tilfeldig(s) { const n = {}; for (const c of s) n[c] = (n[c] || 0) + 1; return -Object.values(n).reduce((sum, k) => sum + k / s.length * Math.log2(k / s.length), 0); }

/** Reglene for tekst: [navn, forklaring, funksjon som gir alle treff som { i, s }]. */
const REGLER = [
  ['nokkel', 'ser ut som en nøkkel eller et passord', t => [
    ...finn(t, /-----BEGIN [A-Z ]*PRIVATE KEY/g), ...finn(t, /\b(AKIA|ASIA)[0-9A-Z]{16}\b/g), ...finn(t, /\bgh[pousr]_[A-Za-z0-9]{30,}/g), ...finn(t, /\bgithub_pat_\w{30,}/g), ...finn(t, /\bAIza[\w-]{35}/g), ...finn(t, /\bxox[abprs]-[\w-]{10,}/g), ...finn(t, /\bsk-[\w-]{20,}/g),
    ...finn(t, /\beyJ[\w-]{10,}\.eyJ[\w-]{10,}/g), ...finn(t, /\b(?:passord|password|passwd|secret|hemmelighet|api[_-]?key|access[_-]?token|(?:store|key)Password)["']?\s*[:=]\s*["']?(?![$<{(])[^\s"'`,;)]{8,}/gi),
    ...finn(t, /(?<![A-Za-z0-9+/])[A-Za-z0-9+/]{40,}={0,2}/g).filter(({ s }) => /\d/.test(s) && /[a-z]/.test(s) && /[A-Z]/.test(s) && s.split('/').length < 5 && tilfeldig(s) > 4.3),
  ]],
  ['epost', 'er en e-postadresse', (t, fil) => finn(t, /[\p{L}\p{N}._%+-]+@[\p{L}\p{N}-]+(?:\.[\p{L}\p{N}-]+)*\.\p{L}{2,}/giu).filter(({ s }) => !adresseOk(s) && !(/\.kts?$/.test(fil) && /^(this|super|return|break|continue)@/.test(s)))], // i Kotlin er det siste en henvisning, ikke en adresse
  ['telefon', 'ser ut som et telefonnummer', t => [
    ...finn(t, /(?<![\p{L}\p{N}.,+/-])(?:(?:\+|00)47[ .]?)?(?:\d{2}[ .]\d{2}[ .]\d{2}[ .]\d{2}|[2-9]\d{2}[ .]\d{2}[ .]\d{3}|[49]\d{7})(?![\p{L}\p{N}]|[.,]\d)/gu), ...finn(t, /(?<![\p{L}\p{N}])\+\d(?:[ .-]?\d){8,13}(?!\p{N})/gu),
  ]],
  ['kode', 'ser ut som en innloggingskode', t => [
    ...finn(t, /\/inn#[\p{L}\p{N}_-]{6,}/gu), ...finn(t, /(?<![A-Za-z0-9_+/=-])[a-z0-9]{22,32}(?![A-Za-z0-9_+/=-])/g).filter(({ s }) => (s.match(/\d/g) || []).length > 1 && /[g-z]/.test(s)), // bare a–f og tall er en sjekksum
  ]],
  ['sted', 'er et sted i Norge', t => {
    const tall = finn(t, /(?<![\p{L}\p{N}.])-?\d+(?:\.\d+)?(?![\p{L}\p{N}])/gu).map(q => ({ ...q, v: +q.s, desimaler: (q.s.split('.')[1] || '').length })), ut = finn(t, /\b(?:5[7-9]|6\d|7[01])°\s?\d{1,2}[.,\d]*\s?['′]/g);
    for (let k = 1; k < tall.length; k++) {
      const a = tall[k - 1], b = tall[k]; if (b.i - a.i - a.s.length > 40) continue;
      if (a.desimaler > 2 && b.desimaler > 2 && (iNorge(a.v, b.v) || iNorge(b.v, a.v)) || iNorgeUtm(a.v, b.v) && Math.abs(b.v) >= 1e4 || iNorgeUtm(b.v, a.v) && Math.abs(a.v) >= 1e4) ut.push({ i: a.i, s: a.s });
    } return ut;
  }],
  ['kart', 'er et kart eller en løype fra et tegneprogram', t => finn(t, /<map\b[^>]*openorienteering|<[C]ourseData\b|<[k]ml\b|<[g]px\b/gi)], // klammene gjør at vakten ikke stopper seg selv
];
const finn = (t, r) => [...t.matchAll(r)].map(m => ({ i: m.index, s: m[0] }));
export const adresseOk = a => ANONYM.test(a) || LISTER.epost.includes(a.toLowerCase());
const skjult = s => `«${s.slice(0, Math.min(4, s.length >> 1))}…»`;

/** Alt som er galt med teksten, én linje om hver ting. slipp: navn på regler som ikke gjelder. */
export function sjekkTekst(tekst, fil = '', slipp = []) {
  return REGLER.filter(([navn]) => !slipp.includes(navn)).flatMap(([navn, hva, f]) => f(tekst, fil).map(({ i, s }) => `linje ${tekst.slice(0, i).split('\n').length}: ${skjult(s)} ${hva} [${navn}]`)).filter((q, i, alle) => alle.indexOf(q) === i);
}
/** Alt som er galt med en fil. */
export function sjekkFil(fil, innhold, lister = LISTER) {
  const ut = [], [mappe] = fil.split('/'), iRot = !fil.includes('/'), type = path.posix.extname(fil).toLowerCase(), sha = createHash('sha256').update(innhold).digest('hex'), godkjent = lister.godkjent.find(q => q.fil === fil && q.sha256 === sha), slipp = godkjent?.slipp || [];
  if (KART.test(fil)) ut.push('kartfiler og GPS-spor skal ikke ligge her [kart]'); if (NOKKEL.test(fil)) ut.push('filer med nøkler skal ikke ligge her [nokkel]');
  if (iRot ? !lister.rot.includes(fil) : !Object.hasOwn(lister.mapper, mappe)) ut.push('ligger utenfor mappene i vakt.json [mappe]'); else if (!iRot && !lister.mapper[mappe].includes(type)) ut.push(`filtypen «${type}» står ikke på listen for ${mappe}/ [filtype]`);
  if (innhold.length > lister.storst && !slipp.includes('storrelse')) ut.push(`er ${Math.round(innhold.length / 1000)} kB. Grensen er ${lister.storst / 1000} kB [storrelse]`);
  let tekst = null; try { tekst = new TextDecoder('utf-8', { fatal: true }).decode(innhold); if (/[\0-\x08\x0e-\x1f]/.test(tekst)) tekst = null; } catch { /* ikke tekst */ }
  if (tekst === null) { if (!godkjent) ut.push(`er ikke tekst. Se på innholdet, og legg den inn i vakt.json hvis den kan være åpen: { "fil": "${fil}", "sha256": "${sha}", "hva": "…" } [ukjent]`); } else ut.push(...sjekkTekst(tekst, fil, slipp));
  return [...ut, ...sjekkTekst(fil).map(q => `navnet på filen: ${q.replace(/^linje 1: /, '')}`)];
}

// ---------- git ----------
export function git(mappe, args, input) { const r = spawnSync('git', ['-c', 'core.quotepath=off', ...args], { cwd: mappe, input, maxBuffer: 2 ** 30 }); if (r.status) throw new Error(`git ${args[0]}: ${r.stderr}`); return r.stdout; }
/** Innholdet i mange filer på én gang, som Map fra sjekksum til Buffer. */
export function hent(mappe, shaer) {
  const alle = [...new Set(shaer)], ut = new Map(); if (!alle.length) return ut; const b = git(mappe, ['cat-file', '--batch'], alle.join('\n') + '\n');
  for (let i = 0; i < b.length;) { const slutt = b.indexOf(10, i), [sha, , lengde] = b.toString('latin1', i, slutt).split(' '); ut.set(sha, b.subarray(slutt + 1, slutt + 1 + +lengde)); i = slutt + 2 + +lengde; } return ut;
}
const RAR = { 120000: 'er en snarvei til et annet sted [filtype]', 160000: 'er et annet git-prosjekt [filtype]' };
/** Filene i neste commit, eller i alle commits. */
function filer(mappe, alt) {
  const ut = git(mappe, ['ls-files', '-s', '-z']).toString().split('\0').filter(Boolean).map(l => { const [, modus, sha, fil] = /^(\d+) (\w+) \d\t([^]*)$/.exec(l); return { modus, sha, fil, naar: '' }; }); if (!alt) return ut;
  const sett = new Set(ut.map(q => `${q.sha} ${q.fil}`)); let commit = ''; const deler = git(mappe, ['log', '--all', '-m', '--root', '--raw', '--no-abbrev', '--no-renames', '-z', '--format=%x01%h']).toString().split('\0');
  for (let i = 0; i < deler.length; i++) {
    const d = deler[i].replace(/^\n/, ''), c = d.match(/\x01(\w+)/); if (c) commit = c[1]; const m = /:\d+ (\d+) \w+ (\w+) ([A-Z])$/.exec(d); if (!m) continue; const fil = deler[++i], [, modus, sha, slag] = m; if (slag === 'D' || sett.has(`${sha} ${fil}`)) continue;
    sett.add(`${sha} ${fil}`); ut.push({ modus, sha, fil, naar: ` (gammel utgave, i ${commit})` });
  } return ut;
}
/** Ser over prosjektet i mappen. Gir en liste med alt som er galt. */
export function sjekkProsjekt(mappe, { alt = false, lister = LISTER } = {}) {
  const ut = [], liste = filer(mappe, alt), innhold = hent(mappe, liste.filter(q => q.modus !== '160000').map(q => q.sha));
  for (const { modus, sha, fil, naar } of liste) for (const feil of RAR[modus] ? [RAR[modus]] : sjekkFil(fil, innhold.get(sha), lister)) ut.push(`${fil}${naar}: ${feil}`);
  if (!alt) { for (const [hvem, navn] of [['AUTHOR', 'forfatteren'], ['COMMITTER', 'den som lagrer']]) { const r = spawnSync('git', ['var', `GIT_${hvem}_IDENT`], { cwd: mappe }), a = /<([^>]*)>/.exec(r.stdout.toString())?.[1] || ''; if (!adresseOk(a)) ut.push(`adressen til ${navn} er ikke GitHubs anonyme. Sett den med: git config user.email <tall>+<navn>@users.noreply.github.com [commit]`); } return ut; }
  if (git(mappe, ['rev-parse', '--is-shallow-repository']).toString().trim() === 'true') return [...ut, 'historikken er ikke hentet, så den kan ikke ses over [commit]'];
  for (const c of git(mappe, ['log', '--all', '-z', '--format=%h%x01%ae%x01%ce%x01%B']).toString().split('\0').filter(Boolean)) { const [h, a, l, melding] = c.split('\x01'); for (const e of new Set([a, l])) if (!adresseOk(e)) ut.push(`commit ${h}: ${skjult(e)} er ikke en anonym adresse [commit]`); ut.push(...sjekkTekst(melding).map(q => `commit ${h}, teksten: ${q}`)); }
  for (const t of git(mappe, ['for-each-ref', 'refs/tags', '--format=%(refname:short)%01%(taggeremail:trim)']).toString().split('\n').filter(Boolean)) { const [navn, a] = t.split('\x01'); if (a && !adresseOk(a)) ut.push(`merket ${navn}: ${skjult(a)} er ikke en anonym adresse [commit]`); }
  return ut;
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [hva, fil] = process.argv.slice(2); let feil, om = 'Alt i neste commit er sett over.';
  if (hva === '--melding') { feil = sjekkTekst(fs.readFileSync(fil, 'utf8').split('\n').filter(l => !l.startsWith('#')).join('\n')).map(q => `teksten til commiten: ${q}`); om = ''; } else if (!hva || hva === '--alt') { feil = sjekkProsjekt(process.cwd(), { alt: hva === '--alt' }); if (hva) om = 'Alle filer, gamle utgaver og commits er sett over.'; } else { console.error(`Kjenner ikke «${hva}».`); process.exit(2); }
  if (feil.length) { console.error(`Vakten stoppet ${feil.length === 1 ? 'én ting' : `${feil.length} ting`}:\n${feil.map(f => `  ${f}`).join('\n')}\n\nTa det bort. Er det feil av vakten, kan filen godkjennes i skript/vakt.json.`); process.exit(1); } if (om) console.log(`Vakten er fornøyd. ${om}`);
}
