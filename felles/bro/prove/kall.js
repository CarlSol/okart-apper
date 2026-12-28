// Meldingene til appen og tilbake, for prøveløypa og avspillingen av den. Avtalen står i ../bro.md.
const kanal = window.okartApp ?? window.webkit?.messageHandlers?.okartApp;
const venter = new Map();
let nummer = Date.now() % 1e9;

/** Det appen sier av seg selv: lyttere['lop.hendelse'] = data => … */
export const lyttere = {};
function taImot(tekst) {
  const melding = JSON.parse(tekst);
  if ('id' in melding) { venter.get(melding.id)?.(melding); venter.delete(melding.id); } else lyttere[melding.hva]?.(melding.data);
}
if (window.okartApp) window.okartApp.onmessage = hendelse => taImot(hendelse.data);
else window.okartHendelse = taImot;

/** Ber appen om noe. Gir svaret, eller feiler med ordet appen sa. */
export function be(hva, data = {}) {
  return new Promise((ja, nei) => {
    const id = ++nummer, frist = hva.endsWith('.be') ? 600_000 : 6000;
    venter.set(id, svar => (svar.ok ? ja(svar.data) : nei(new Error(svar.feil))));
    setTimeout(() => nei(new Error('stille')), frist);
    kanal.postMessage(JSON.stringify({ v: 1, id, hva, data }));
  });
}

/** Sidene skal åpne uten nett, også den neste løperen går til. */
export function lagre() {
  for (const scope of ['/vis?prove', '/ruter?prove']) navigator.serviceWorker?.register('/bro/prove/sw.js', { scope }).catch(() => {});
}
