// Prøver kallene i felles/trygg/bro.json. Bare i prøveutgaven av appene. window.stand er det siste svaret, og window.nei det siste neiet.
const kanal = window.okartApp ?? window.webkit?.messageHandlers?.okartApp, venter = new Map(), id = navn => document.getElementById(navn);
let nummer = Date.now() % 1e9;
window.vink = 0;

function taImot(tekst) {
  const m = JSON.parse(tekst);
  if ('id' in m) { venter.get(m.id)?.(m); venter.delete(m.id); } else if (m.hva === 'trygg.endret') { window.vink++; spor(); }
}
if (window.okartApp) window.okartApp.onmessage = h => taImot(h.data); else window.okartHendelse = taImot;

const be = (hva, data = {}) => new Promise(ferdig => { const nr = ++nummer; venter.set(nr, ferdig); kanal.postMessage(JSON.stringify({ v: 1, id: nr, hva, data })); });
async function kall(hva, data) {
  const m = await be(hva, data);
  window.nei = m.ok ? null : m.feil;
  id('nei').textContent = m.ok ? '' : `Nei: ${m.feil}`;
  if (m.ok) vis(m.data);
}
async function spor() { const m = await be('trygg.tilstand'); if (m.ok) vis(m.data); }
function vis(t) {
  window.stand = t;
  id('stand').replaceChildren(...Object.entries(t).filter(([navn]) => navn !== 'billett').map(([navn, v]) => Object.assign(document.createElement('li'), { textContent: `${navn}: ${JSON.stringify(v)}` })));
}
id('lov').onclick = async () => { await be('posisjon.be'); await be('varsler.be'); };
id('bli').onclick = () => kall('trygg.bli', { kode: id('kode').value });
id('hjelp').onclick = () => kall('trygg.hjelp');
id('lukk').onclick = () => kall('trygg.lukk');
window.kan = (await be('app.hei')).data.kan;
await spor();
setInterval(spor, 1000);
document.documentElement.dataset.klar = '1';
