// Hvor mye en klokke får regne i ett drag før den stopper appen. Tallet for hver klokke er Garmins eget (watchdogCount) og står i klokker.json.
import assert from 'node:assert/strict'; import fs from 'node:fs';
export const KLOKKER = JSON.parse(fs.readFileSync(new URL('./klokker.json', import.meta.url)));
/**
 * Så mange av Garmins små utregninger svarer ett steg i monkeyc.mjs til. Målt i simulatoren på Forerunner 255S med den største løypa (Prove.maal):
 * Visning.strekk gikk 66 ganger før stans (435 steg, altså 4,2), og Pakke.sjekk 2 ganger (9172 steg, altså mellom 4,4 og 6,5). Vi bruker det høyeste.
 */
export const PER_STEG = 6.5;
/** Prøven stopper når én av klokkene i lista ville brukt mer enn denne delen av grensen sin. */
export function taaler(steg, hva, del = .7) { for (const [klokke, { regner }] of Object.entries(KLOKKER)) assert.ok(steg * PER_STEG < regner * del, `${hva}: ${steg} steg er omtrent ${Math.round(steg * PER_STEG)} utregninger, og ${klokke} stopper appen ved ${regner}`); }
