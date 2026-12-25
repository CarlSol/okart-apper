// Prøver vakten: én av hver ting den skal stoppe, og det den skal slippe gjennom.   node --test skript/vakt.test.mjs
// Alt her er oppdiktet, og limt sammen av biter så vakten ikke stopper denne filen.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import { spawnSync } from 'node:child_process'; import { createHash } from 'node:crypto';
import { LISTER, sjekkFil, sjekkTekst } from './vakt.mjs';
const ROT = path.resolve(import.meta.dirname, '..'), b = s => Buffer.from(s), lim = (...a) => a.join(''), slag = feil => [...new Set(feil.map(f => /\[(\w+)\]$/.exec(f)[1]))];
const EPOST = lim('ola.nordmann', '@', 'eksempel.no'), PEM = lim('-----BEGIN ', 'PRIVATE KEY-----\nMIIE'), KODE = lim('k7m2p9x4', 'w3h8n5t6', 'v2b7q9r4zs'), STED = lim('[60.1', '2345, 10.9', '8765]');

const STOPPES = [
  ['falsk nøkkel i en fil', 'felles/a.json', PEM, 'nokkel'], ['nøkkel til GitHub', 'skript/a.mjs', lim('const t = "gh', 'p_', 'aB3dE6gH9jK2mN5pQ8sT1vW4yZ7bC0eF3hJ6"'), 'nokkel'], ['passord i byggefilen', 'android/app/build.gradle.kts', lim('storePass', 'word = "hemmelig123"'), 'nokkel'], ['lang tilfeldig tekst', 'felles/a.json', lim('"MIIEvQIBADANBgkq', 'hkiG9w0BAQEFAASC7Xz4Kp2RtY8uWq"'), 'nokkel'], ['nøkkelfil', 'android/okart.jks', 'x', 'nokkel'], ['nøkkel til Apple', 'apple/AuthKey.p8', 'x', 'nokkel'],
  ['e-postadresse', 'README.md', `Spør ${EPOST}.`, 'epost'], ['e-postadresse med norske bokstaver', 'README.md', lim('Spør kåre', '@', 'bjørkeløp.no'), 'epost'],
  ['telefonnummer', 'README.md', lim('Ring 912 ', '34 567'), 'telefon'], ['telefonnummer uten mellomrom', 'README.md', lim('Ring 912', '34567.'), 'telefon'], ['telefonnummer med landkode', 'README.md', lim('Ring +4', '7 22 33 ', '44 55'), 'telefon'],
  ['lenke med kode', 'README.md', lim('https://eksempel.no/in', 'n#', KODE), 'kode'], ['koden alene', 'felles/a.json', `{"kode":"${KODE}"}`, 'kode'],
  ['kartfil', 'felles/pakke/klubb.okart', 'x', 'kart'], ['kartfil med nytt navn', 'felles/klubb.omap.json', '{}', 'kart'], ['kart fra et tegneprogram', 'android/kart.xml', lim('<map xmlns="http://openorien', 'teering.org/apps/mapper/xml/v2">'), 'kart'], ['GPS-spor', 'felles/spor/tur.gpx', 'x', 'kart'], ['GPS-spor med nytt navn', 'android/tur.xml', lim('<?xml version="1.0"?><gp', 'x version="1.1">'), 'kart'],
  ['pakke ingen har sett på', 'felles/pakke/klubb.okk', Buffer.from([79, 75, 75, 49, 0, 0, 1, 0]), 'ukjent'], ['bilde ingen har sett på', 'android/a.png', Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 0]), 'ukjent'],
  ['sted i grader', 'felles/fasit/fasit.json', STED, 'sted'], ['lengde før bredde', 'felles/spor/a.json', lim('{"lon": 10.98', '765, "lat": 60.12', '345}'), 'sted'], ['sted i meter', 'felles/fasit/fasit.json', lim('[6612', '345.5, 598', '765]'), 'sted'], ['sted med minutter', 'README.md', lim('60', '°12′ nord'), 'sted'],
  ['ukjent mappe', 'web/a.mjs', '1', 'mappe'], ['ukjent fil øverst', 'notat.md', 'hei', 'mappe'], ['ukjent filtype', 'android/a.jar', 'hei', 'filtype'], ['for stor fil', 'felles/a.json', 'hei '.repeat(80_000), 'storrelse'], ['e-post i navnet på filen', `felles/${EPOST}.json`, '{}', 'epost'],
];
for (const [navn, fil, tekst, venter] of STOPPES) test(`stopper ${navn}`, () => { const feil = sjekkFil(fil, Buffer.isBuffer(tekst) ? tekst : b(tekst)); assert.ok(slag(feil).includes(venter), `${venter} mangler i: ${feil.join(' | ') || 'ingenting'}`); });
test('viser aldri hele funnet', () => { for (const s of [EPOST, KODE, PEM]) assert.ok(!sjekkTekst(`x ${s} y`).join().includes(s.slice(0, 12))); });

const SLIPPES = [
  ['låst tillegg', '.github/workflows/a.yml', '- uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1'], ['sjekksum', '.github/workflows/a.yml', 'SUM: 551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb'], ['hemmelighet hentet fra GitHub', '.github/workflows/a.yml', 'password: ${{ secrets.PLAY }}'], ['anonym adresse', 'README.md', '123+navn@users.noreply.github.com'],
  ['fasit i desimeter', 'felles/fasit/fasit.json', '{"p":[[0,0,3000,4000]],"punkter":[[988,3009,4036,3.6],[148991,3039,4019,3.8]],"r":{"ring":20,"inner":0.75}}'], ['sted i havet', 'felles/spor/a.json', '[[0.12345, -30.54321], [0.12355, -30.54311]]'], ['sted i et annet land', 'felles/spor/a.json', '[37.42199, -122.08405]'], ['henvisning i Kotlin', 'android/a.kt', lim('this', '@MaalActivity.finish()')], ['dato og klokkeslett', 'README.md', '25.12.2026 kl. 18.32, 60 minutter og 12 signaler'], ['store tall', 'android/a.kt', 'val a = 1_000_000_000L; val b = 48_000; val c = 0xFF00897B'], ['versjoner', 'android/a.kts', 'id("com.android.application") version "9.5.3"'],
];
for (const [navn, fil, tekst] of SLIPPES) test(`slipper ${navn}`, () => assert.deepEqual(sjekkFil(fil, b(tekst)), []));
test('en godkjent fil slippes gjennom, men bare med akkurat det innholdet', () => {
  const okk = Buffer.from([79, 75, 75, 49, 0, 0, 1, 0]), lister = { ...LISTER, godkjent: [{ fil: 'felles/pakke/prove.okk', sha256: createHash('sha256').update(okk).digest('hex'), hva: 'Prøveskogen' }, { fil: 'felles/spor/prove.json', sha256: createHash('sha256').update(STED).digest('hex'), hva: 'Prøveskogen', slipp: ['sted'] }] };
  assert.deepEqual(sjekkFil('felles/pakke/prove.okk', okk, lister), []); assert.deepEqual(sjekkFil('felles/spor/prove.json', b(STED), lister), []);
  assert.deepEqual(slag(sjekkFil('felles/pakke/prove.okk', Buffer.concat([okk, okk]), lister)), ['ukjent']); assert.deepEqual(slag(sjekkFil('felles/spor/annet.json', b(STED), lister)), ['sted']);
});

test('krokene stopper en commit, og historikken avslører det som er slettet', t => {
  const mappe = fs.mkdtempSync(path.join(os.tmpdir(), 'vakt-')); t.after(() => fs.rmSync(mappe, { recursive: true, force: true, maxRetries: 5 }));
  const kjor = (...a) => { const r = spawnSync(a[0], a.slice(1), { cwd: mappe, encoding: 'utf8' }); return { ok: r.status === 0, ut: r.stdout + r.stderr }; }, g = (...a) => kjor('git', '-c', 'core.safecrlf=false', ...a), skriv = (f, s) => { fs.mkdirSync(path.dirname(path.join(mappe, f)), { recursive: true }); fs.writeFileSync(path.join(mappe, f), s); }, vakt = (...a) => kjor(process.execPath, 'skript/vakt.mjs', ...a);
  g('init', '-q', '-b', 'main'); g('config', 'user.name', 'prove'); g('config', 'user.email', '1+prove@users.noreply.github.com'); g('config', 'core.hooksPath', '.githooks'); g('config', 'commit.gpgsign', 'false'); for (const d of ['skript', '.githooks']) fs.cpSync(path.join(ROT, d), path.join(mappe, d), { recursive: true });
  for (const f of ['pre-commit', 'commit-msg', 'pre-push']) fs.chmodSync(path.join(mappe, '.githooks', f), 0o755);
  g('add', '-A'); let r = g('commit', '-m', 'Vakten'); assert.ok(r.ok, r.ut);
  skriv('README.md', EPOST); g('add', '-A'); r = g('commit', '-m', 'Lesemeg'); assert.ok(!r.ok && r.ut.includes('[epost]'), r.ut);
  skriv('README.md', 'Hei'); r = g('commit', '-m', 'Lesemeg'); assert.ok(!r.ok, 'vakten skal se på det som commites, ikke på filen på disken'); g('add', '-A'); r = g('commit', '-m', lim('Hilsen ', EPOST)); assert.ok(!r.ok && r.ut.includes('teksten til commiten'), r.ut);
  r = g('-c', lim('user.email=', EPOST), 'commit', '-m', 'Lesemeg'); assert.ok(!r.ok && r.ut.includes('[commit]'), r.ut); r = g('commit', '-m', 'Lesemeg'); assert.ok(r.ok, r.ut); r = vakt('--alt'); assert.ok(r.ok, r.ut);
  skriv('felles/a.json', STED); g('add', '-A'); g('commit', '--no-verify', '-m', 'Spor'); g('rm', '-q', 'felles/a.json'); g('commit', '-m', 'Bort med sporet'); assert.ok(vakt().ok); r = vakt('--alt'); assert.ok(!r.ok && r.ut.includes('gammel utgave') && r.ut.includes('[sted]'), r.ut);
  r = g('-c', lim('user.email=', EPOST), 'commit', '--no-verify', '--allow-empty', '-m', 'Tom'); r = vakt('--alt'); assert.ok(!r.ok && r.ut.includes('ikke en anonym adresse'), r.ut);
});
