// Prøver kallene i «logg», slik «Samle inn» på nettsiden bruker dem: siden husker ingenting selv, og henter sporet fra appen når den våkner.
//   /vis?prove=samle
import { be, lagre, lyttere } from '/bro/prove/kall.js';
const $ = id => document.getElementById(id), rot = document.documentElement.dataset;
let tur = null, steder = [], side = null, henter = null;

const klokke = ms => new Date(ms).toLocaleTimeString('nb-NO');
function vis() {
  const gaar = !!tur?.gaar;
  $('start').hidden = gaar;
  $('merk').hidden = $('stopp').hidden = !gaar;
  $('slett').hidden = !tur || gaar;
  const hull = steder.slice(1).map((q, i) => q[0] - steder[i][0]).sort((a, b) => b - a);
  Object.assign(rot, { gaar, antall: steder.length, hull: JSON.stringify(hull.slice(0, 3)), merker: side?.merker.length ?? 0 });
  $('svar').textContent = tur ? `${steder.length} steder${steder.length ? `, fra ${klokke(steder[0][0])} til ${klokke(steder.at(-1)[0])}` : ''}. ${side.merker.length} merker.` : '';
  $('om').textContent = !tur ? '' : gaar ? tur.gps.slag === 'borte' ? 'Posisjonen er borte.' : 'Du kan slå av skjermen.' : 'Turen er slutt.';
  document.title = gaar ? 'går' : tur ? 'slutt' : 'klar';
}
/** Spør appen, og henter det som er nytt. Ett svar om gangen, ellers kan et sted bli med to ganger. */
const hent = () => henter ??= (async () => {
  if (document.hidden) return;
  const naa = await be('logg.tilstand');
  if (naa?.side?.prove !== 'samle') { tur = side = null; steder = []; vis(); return; }
  if (naa.id !== tur?.id) steder = [];
  tur = naa;
  side = naa.side;
  for (let del; (del = await be('logg.punkter', { id: tur.id, fra: steder.length })).length;) steder.push(...del);
  vis();
})().catch(feil => { $('om').textContent = `Appen sa «${feil.message}».`; }).finally(() => { henter = null; });

$('start').onclick = async () => {
  if (await be('posisjon.be') !== 'ja') { $('om').textContent = 'Appen får ikke vite hvor du er.'; return; }
  await be('varsler.be');
  await be('logg.start', { id: crypto.randomUUID(), hvem: 'prove', sti: '/vis?prove=samle', side: { prove: 'samle', merker: [] } }).catch(feil => { $('om').textContent = `Appen sa «${feil.message}».`; });
  await hent();
};
$('merk').onclick = async () => { side.merker.push({ tid: Date.now() }); await be('logg.merk', { id: tur.id, side }); await hent(); };
$('stopp').onclick = () => be('logg.stopp', { id: tur.id }).then(hent);
$('slett').onclick = () => be('logg.slett', { id: tur.id }).then(hent);
lyttere['logg.endret'] = lyttere['logg.gps'] = hent;
setInterval(hent, 2000);
document.addEventListener('visibilitychange', hent);
lagre();
const { kan } = await be('app.hei');
await hent();
rot.klar = kan.logg;
