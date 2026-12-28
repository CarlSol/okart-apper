import test from 'node:test';
import assert from 'node:assert/strict';
import { trengs } from './velg.mjs';
const K = 'android/okart/src/main/kotlin/no/stromberg/okart/app/';
test('det Trygg trening bruker, prøves alltid, og det gjør også en fil ingen har tatt stilling til', () => {
  for (const f of [`${K}Trygg.kt`, `${K}TryggLager.kt`, `${K}Skall.kt`, `${K}Bro.kt`, `${K}Signal.kt`, `${K}Bytt.kt`, `${K}Klokke.kt`, `${K}Vakt.kt`, `${K}HeltNy.kt`, 'android/okart/src/main/AndroidManifest.xml', 'android/okart/build.gradle.kts', 'android/prov/trygg.mjs', 'android/prov/ro.mjs', 'android/prov/emulator.sh', 'felles/trygg/tjener.json', 'felles/lyd/hjelp.json', 'felles/tekster/nb.json', 'felles/bro/prove/trygg.js', 'felles/bro/prove/lop.js', 'felles/spor/lop.json', '.github/workflows/okart.yml', 'android/okart/src/test/kotlin/no/stromberg/okart/app/TryggTest.kt']) assert.deepEqual(trengs([f]), [f], f);
});
test('det den ikke bruker, starter den ikke', () => {
  assert.deepEqual(trengs(['android/okart/les-meg.md', `${K}Innlogging.kt`, `${K}LoggTjeneste.kt`, `${K}Turer.kt`, 'android/prov/inn.mjs', 'android/prov/lop.mjs', 'felles/bro/bro.json', 'skript/vakt.json', '']), []);
  assert.deepEqual(trengs([`${K}Innlogging.kt`, `${K}Skall.kt`]), [`${K}Skall.kt`]);
});
