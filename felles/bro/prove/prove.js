// Gjør alle kallene i ../bro.json mot appen siden er åpnet i, og viser om svarene har riktig form. Åpnes bare i prøveutgaven av appene (se ../bro.md).
// ?auto starter med en gang. Når alt er ferdig, er document.title «bestått» eller «feilet», og window.resultat har alle linjene.
const fasit = await (await fetch('../bro.json')).json();
const liste = document.getElementById('liste'), dom = document.getElementById('dom'), knapper = document.querySelectorAll('button');
const VENT = 5000, SPORSMAL = 120000; // ms. Så lenge kan løperen bruke på å svare telefonen
const UT = ['innstillinger.apne', 'lenke.ut', 'inn.start']; // disse går ut av appen, og har sin egen knapp

// ---------- meldingene ----------
const venter = new Map(), hendt = [];
let nummer = Date.now() % 1e9;
const kanal = window.okartApp ?? window.webkit?.messageHandlers?.okartApp;

function taImot(tekst) {
  const melding = JSON.parse(tekst);
  if ('id' in melding) {
    venter.get(melding.id)?.(melding);
    venter.delete(melding.id);
  } else hendt.push(melding);
}
if (window.okartApp) window.okartApp.onmessage = hendelse => taImot(hendelse.data);
else window.okartHendelse = taImot;

/** Sender et kall, og gir hele svaret. Kommer det ikke, er svaret { stille: true }. */
function spor(hva, data) {
  return new Promise(ferdig => {
    const id = ++nummer;
    venter.set(id, ferdig);
    setTimeout(() => ferdig({ stille: true }), hva.endsWith('.be') ? SPORSMAL : VENT);
    kanal.postMessage(JSON.stringify({ v: 1, id, hva, data }));
  });
}
const vent = ms => new Promise(ferdig => setTimeout(ferdig, ms));

// ---------- formen på svarene ----------
const KAN_VAERE_TOMME = ['slutt', 'hendt', 'gps', 'feil', 'm', 'hvem'], KAN_MANGLE = ['side', ...KAN_VAERE_TOMME];

function slag(verdi) {
  if (verdi === null) return 'null';
  return Array.isArray(verdi) ? 'liste' : typeof verdi;
}

/** Det som er annerledes i svaret enn i eksemplet. Bare formen teller, ikke tallene. */
function sammenlign(eksempel, svar, sted) {
  if (sted.endsWith('.side')) return [];
  if (svar === null && KAN_VAERE_TOMME.includes(sted.split('.').pop())) return [];
  if (eksempel !== null && slag(eksempel) !== slag(svar)) return [`${sted} skal være ${slag(eksempel)}, men er ${slag(svar)}`];
  if (slag(eksempel) === 'liste') return svar.flatMap((verdi, nr) => (eksempel.length && slag(eksempel[0]) !== 'number' ? sammenlign(eksempel[0], verdi, `${sted}[${nr}]`) : []));
  if (slag(eksempel) !== 'object') return [];
  if (sted.endsWith('.tatt')) return Object.values(svar).flatMap(verdi => sammenlign({ tid: 0, hvordan: '' }, verdi, `${sted}.post`));
  const feil = [];
  for (const [navn, verdi] of Object.entries(eksempel)) {
    if (navn in svar) feil.push(...sammenlign(verdi, svar[navn], `${sted}.${navn}`));
    else if (!KAN_MANGLE.includes(navn)) feil.push(`${sted}.${navn} mangler`);
  }
  return feil;
}

/** Er ordet et av dem som er lov? */
const ord = (gruppe, verdi) => (fasit.ord[gruppe].includes(verdi) ? [] : [`«${verdi}» er ikke et av ordene for ${gruppe}`]);

// ---------- lista ----------
const linjer = [];
function skriv(navn, feil, mer = '') {
  const linje = document.createElement('li'), under = document.createElement('small');
  linje.className = feil.length ? 'galt' : 'ok';
  linje.append(navn, under);
  under.textContent = feil.length ? feil.join('. ') : mer;
  liste.append(linje);
  linjer.push({ navn, ok: !feil.length, feil });
}

/** Gjør ett kall med data fra eksemplet, og ser over svaret. mer(data) kan gi flere feil. */
async function prov(hva, data, mer = () => []) {
  const eksempel = fasit.kall.find(kall => kall.hva === hva), svar = await spor(hva, data ?? eksempel.send.data);
  if (svar.stille) { skriv(hva, ['Appen svarte ikke']); return null; }
  if (svar.ok !== true) { skriv(hva, [`Appen sa «${svar.feil}»`]); return null; }
  const verdi = svar.data ?? null, form = sammenlign(eksempel.svar.data, verdi, 'data');
  skriv(hva, form.length ? form : mer(verdi), JSON.stringify(verdi).slice(0, 160));
  return verdi;
}
/** Et kall som skal få nei. */
async function provNei(navn, hva, data, venterFeil) {
  const svar = await spor(hva, data);
  skriv(navn, svar.ok === false && svar.feil === venterFeil ? [] : [`Skulle fått «${venterFeil}», men fikk ${svar.stille ? 'ikke svar' : JSON.stringify(svar).slice(0, 80)}`]);
}

// ---------- prøven ----------
async function kjor() {
  if (!kanal) { skriv('Siden er ikke åpnet i appen', ['Fant ikke okartApp']); return; }
  const start = fasit.kall.find(kall => kall.hva === 'lop.start').send.data, id = crypto.randomUUID(), hvem = 'prove';
  const mitt = lop => (lop?.id === id ? [] : ['Dette er ikke løpet siden startet']);

  const app = await prov('app.hei', {}, svar => (svar.bro >= 1 ? [] : ['bro mangler']));
  if (!app) return;
  const mangler = [...new Set(fasit.kall.map(kall => kall.hva.split('.')[0]))].filter(navn => navn !== 'app' && !app.kan[navn]);
  if (mangler.length) skriv('kan', [`Appen sier at den ikke kan ${mangler.join(', ')}`]);
  await provNei('Et kall som ikke finnes', 'finnes.ikke', {}, 'ukjent');

  await prov('posisjon.be', {}, svar => ord('posisjon', svar));
  await prov('varsler.be', {}, svar => ord('varsler', svar));
  await prov('lop.klar', {}, svar => [...ord('posisjon', svar.posisjon), ...ord('varsler', svar.varsler), ...(svar.volum >= 0 && svar.volum <= 100 ? [] : ['volum er ikke mellom 0 og 100'])]);
  for (const hva of fasit.ord.lyd) { await prov('lyd.prov', { hva }); await vent(1500); }

  await provNei('Et løp som ikke finnes', 'lop.spor', { id: crypto.randomUUID(), fra: 0 }, 'finnes-ikke');
  await provNei('En id som ikke er en UUID', 'lop.start', { ...start, id: '../x' }, 'ugyldig');
  await provNei('En side utenfor O-kart', 'lop.start', { ...start, id: crypto.randomUUID(), sti: '//eksempel.no/' }, 'ugyldig');
  const lop = await prov('lop.start', { ...start, id, hvem }, svar => [...mitt(svar), ...(svar.gaar ? [] : ['Løpet går ikke'])]);
  if (!lop) return;
  await prov('lop.start', { ...start, id, hvem }, svar => (svar.tilstand.start === lop.tilstand.start ? [] : ['Det samme løpet startet på nytt']));

  hendt.length = 0;
  await prov('posisjon.start', {});
  const ventet = Date.now(), nye = () => hendt.filter(melding => melding.hva === 'posisjon.ny');
  while (!nye().length && Date.now() - ventet < 20000) await vent(250); // GPS-en kan bruke noen sekunder på å våkne
  await vent(3000);
  const steder = nye();
  const eksempelSted = fasit.fra.find(melding => melding.hva === 'posisjon.ny').data;
  skriv('posisjon.ny', steder.length ? sammenlign(eksempelSted, steder[0].data, 'data') : ['Kom ikke på tjue sekunder. Har telefonen et sted?'], `${steder.length} på ${Math.round((Date.now() - ventet) / 1000)} sekunder`);
  await prov('posisjon.stopp', {});

  await prov('lop.tilstand', { id }, svar => [...mitt(svar), ...(svar.gps ? ord('gps', svar.gps.slag) : [])]);
  hendt.length = 0;
  await prov('lop.knapp', { id, i: 1 }, svar => (svar.tilstand.tatt[1]?.hvordan === 'knapp' ? [] : ['Post 1 er ikke tatt']));
  await vent(300);
  const hendelse = hendt.find(melding => melding.hva === 'lop.hendelse');
  skriv('lop.hendelse', hendelse ? [...ord('hendelse', hendelse.data.hva), ...(hendelse.data.i === 1 ? [] : ['i er ikke 1'])] : ['Kom ikke']);
  await prov('lop.hopp', { id, i: 2 }, svar => (svar.tilstand.tatt[2]?.hvordan === 'hoppet' ? [] : ['Post 2 er ikke hoppet over']));
  await prov('lop.hjelp', { id }, svar => (svar.tilstand.hjelp.length === 1 ? [] : ['hjelp er ikke skrevet ned']));
  await prov('lop.videre', { id }, svar => (svar.gaar ? [] : ['Løpet går ikke']));
  await prov('lop.avslutt', { id }, svar => (svar.tilstand.slutt && !svar.gaar ? [] : ['Løpet er ikke slutt']));
  await prov('lop.spor', { id, fra: 0 });
  await prov('lop.tilstand', {}, svar => [...mitt(svar), ...(JSON.stringify(svar.side) === JSON.stringify(start.side) ? [] : ['side er ikke lik den siden sendte'])]);
  await prov('lop.alle', { hvem }, svar => (svar.length === 1 ? mitt(svar[0]) : [`${svar.length} løp. Slett dataene til appen, og prøv igjen`]));
  await prov('lop.slett', { id });
  await provNei('Løpet er slettet', 'lop.spor', { id, fra: 0 }, 'finnes-ikke');

  // Sporet når noen synfarer
  const turId = crypto.randomUUID(), min = tur => (tur?.id === turId ? [] : ['Dette er ikke turen siden startet']), tur = fasit.kall.find(kall => kall.hva === 'logg.start').send.data;
  await provNei('En tur med en side utenfor O-kart', 'logg.start', { ...tur, id: turId, sti: '//eksempel.no/' }, 'ugyldig');
  if (!await prov('logg.start', { ...tur, id: turId, hvem }, svar => [...min(svar), ...(svar.gaar ? [] : ['Turen går ikke'])])) return;
  for (let i = 0; i < 40 && !((await spor('logg.punkter', { id: turId, fra: 0 })).data?.length > 2); i++) await vent(500); // GPS-en kan bruke noen sekunder på å våkne
  await prov('logg.tilstand', { id: turId }, svar => [...min(svar), ...ord('gps', svar.gps.slag)]);
  await prov('logg.punkter', { id: turId, fra: 0 }, svar => (svar.length > 1 && svar[0].length === 4 ? [] : [`${svar.length} steder på tjue sekunder`]));
  await prov('logg.merk', { id: turId, side: { lest: 3 } });
  await prov('logg.tilstand', {}, svar => [...min(svar), ...(svar.side.lest === 3 ? [] : ['side er ikke lik den siden sendte'])]);
  hendt.length = 0;
  await prov('logg.stopp', { id: turId }, svar => (svar.slutt && !svar.gaar ? [] : ['Turen er ikke slutt']));
  await vent(300);
  skriv('logg.endret', hendt.some(melding => melding.hva === 'logg.endret' && melding.data.id === turId && !melding.data.gaar) ? [] : ['Kom ikke']);
  await prov('logg.slett', { id: turId });
  await provNei('Turen er slettet', 'logg.punkter', { id: turId, fra: 0 }, 'finnes-ikke');
  await prov('fil.lagre', { navn: 'Prøve.gpx', type: 'application/gpx+xml', data: 'Prøve' });
}

document.getElementById('start').onclick = async () => {
  knapper.forEach(knapp => { knapp.disabled = true; });
  liste.replaceChildren();
  linjer.length = 0;
  dom.textContent = 'Prøver …';
  try { await kjor(); } catch (feil) { skriv('Prøven stoppet', [String(feil)]); }
  const galt = linjer.filter(linje => !linje.ok).length;
  dom.textContent = galt ? `${galt} av ${linjer.length} er feil` : `Alt er riktig: ${linjer.length} prøver`;
  window.resultat = linjer;
  document.title = galt ? 'feilet' : 'bestått';
  knapper.forEach(knapp => { knapp.disabled = false; });
};
document.getElementById('ut').onclick = async () => { for (const hva of UT) await prov(hva); };
if (new URLSearchParams(location.search).has('auto')) document.getElementById('start').click();
