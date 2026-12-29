// Hvor mye en klokke får regne i ett drag før den stopper appen. Tallet for hver klokke er Garmins eget (watchdogCount) og står i klokker.json.
import assert from 'node:assert/strict'; import fs from 'node:fs';
export const KLOKKER = JSON.parse(fs.readFileSync(new URL('./klokker.json', import.meta.url)));
/**
 * Så mange av Garmins små utregninger svarer ett steg i monkeyc.mjs til. Det er ikke likt for all kode. Målt i simulatoren på Forerunner 255S, der grensen er 120 000:
 * Visning.strekk gikk 66 ganger før stans (435 steg, altså 4,2), og Pakke.sjekk med den største løypa 2 ganger (9172 steg, altså mellom 4,4 og 6,5). PER_STEG er det høyeste.
 * Fotspor.folg og boks gikk bra med 36 896 steg og stoppet med 48 279, altså høyst 3,3. Sti gikk bra med 32 129 steg, altså høyst 3,8.
 */
export const PER_STEG = 6.5, PER_STEG_STI = 3.8;
/** Prøven stopper når én av klokkene i lista ville brukt mer enn denne delen av grensen sin. */
export function taaler(steg, hva, per = PER_STEG, del = .7) { for (const [klokke, { regner }] of Object.entries(KLOKKER)) assert.ok(steg * per < regner * del, `${hva}: ${steg} steg er omtrent ${Math.round(steg * per)} utregninger, og ${klokke} stopper appen ved ${regner}`); }
