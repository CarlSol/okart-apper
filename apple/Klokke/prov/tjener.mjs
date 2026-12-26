// En O-kart-tjener på Mac-en hos GitHub, så klokkeappen i simulatoren kan hente prøveskogen og løpe der. Ingenting herfra er på nettet.
//   node apple/Klokke/prov/tjener.mjs <simulator> [port]
// Klokka spør som til den ekte (POST /k/ny, /k/v/<lapp>, /k/b/<billett>/alt). Prøvene styrer resten:
//   /send                       løypa «sendes» fra telefonen
//   /styr?hva=ny-503            hva som går galt: ny-503, v-404, alt-500 eller ingenting
//   /gaa?til=1165,1690;1120,1620&fart=3   GPS-en i simulatoren går dit, i meter fra hjørnet av kartet. Begynner der den var
//   /sprett?til=1165,1690       GPS-en flytter seg dit på et øyeblikk, og står der
//   /borte, /hjem, /app         GPS-en blir borte, en annen app kommer fram, og klokkeappen kommer fram igjen
import { execFile } from 'node:child_process'; import fs from 'node:fs'; import http from 'node:http';

const [SIM, PORT = 9141] = process.argv.slice(2), APP = 'no.stromberg.okart.watchkitapp';
const fil = fs.readFileSync(new URL('../../../felles/pakke/prove-apple.okk', import.meta.url)), n = fil.readUInt32BE(4), loype = JSON.parse(fil.subarray(8, 8 + n));
// En kort løype i den samme skogen, så prøven er ferdig på noen minutter. Postene er oppdiktet, og er ikke der det står i beskrivelsen
loype.navn = 'Kort løype'; loype.km = 0.3; loype.p = [[0, 0, 12400, 17000, 'Start', ''], [1, 31, 11650, 16900, 'Skrent', ''], [1, 32, 11200, 16200, 'Kolle', ''], [1, 33, 11950, 15850, 'Stisving', ''], [2, 0, 12400, 16500, '', '']];
const tekst = Buffer.from(JSON.stringify(loype)), hode = Buffer.from('OKK1\0\0\0\0'); hode.writeUInt32BE(tekst.length, 4); const alt = Buffer.concat([hode, tekst, fil.subarray(8 + n)]);

const plass = (o, a) => [2, 7].map(k => { const g = loype.g; return g[k] + g[k + 1] * o + g[k + 2] * a + g[k + 3] * o * a + g[k + 4] * o * o; });
/** Fra meter i utsnittet til «bredde,lengde». Det motsatte av det klokka gjør. */
function grader(x, y) { let o = 0, a = 0; for (let i = 0; i < 8; i++) { const [X, Y] = plass(o, a), [ox, oy] = plass(o + .01, a), [ax, ay] = plass(o, a + .01), A = (ox - X) * 100, B = (ax - X) * 100, C = (oy - Y) * 100, D = (ay - Y) * 100, q = A * D - B * C, u = x * 10 - X, v = y * 10 - Y; o += (u * D - v * B) / q; a += (v * A - u * C) / q; } return `${((loype.g[1] + a * 1e4) / 1e7).toFixed(7)},${((loype.g[0] + o * 1e4) / 1e7).toFixed(7)}`; }
const simctl = (...a) => new Promise(ok => execFile('xcrun', ['simctl', ...a], (e, ut, feil) => { console.log('simctl', a.filter(q => !/^\d+\.\d+,/.test(q)).join(' '), e ? feil : 'ok'); ok(!e); }));

let hva = '', sendt = false, her = [1240, 1700], begynte = 0, vei = [], fart = 3;
/** Der løperen er nå, hvis hun er på vei. */
function naa() { let m = (Date.now() - begynte) / 1000 * fart; for (let i = 1; i < vei.length; i++) { const [a, b] = [vei[i - 1], vei[i]], d = Math.hypot(b[0] - a[0], b[1] - a[1]); if (m < d) return a.map((v, k) => v + (b[k] - v) * m / d); m -= d; } return vei.at(-1) ?? her; }
http.createServer(async (q, r) => {
  const u = new URL(q.url, 'http://x'), svar = (b, status = 200, type = 'application/json') => { const d = Buffer.isBuffer(b) ? b : Buffer.from(JSON.stringify(b)); r.writeHead(status, { 'Content-Type': type, 'Content-Length': d.length }); r.end(d); }, [, k, del, , b] = u.pathname.split('/'), punkter = (u.searchParams.get('til') || '').split(';').map(p => p.split(',').map(Number));
  let inn = ''; for await (const d of q) inn += d; console.log(q.method, u.pathname, inn);
  if (k === 'send') { sendt = true; return svar({ ok: 1 }); }
  if (k === 'styr') { hva = u.searchParams.get('hva') || ''; return svar({ hva }); }
  if (k === 'gaa') { her = naa(); fart = +(u.searchParams.get('fart') || 3); vei = [her, ...punkter]; begynte = Date.now(); const meter = vei.slice(1).reduce((s, p, i) => s + Math.hypot(p[0] - vei[i][0], p[1] - vei[i][1]), 0); await simctl('location', SIM, 'start', `--speed=${fart}`, '--interval=1', ...vei.map(p => grader(...p))); return svar({ sek: Math.ceil(meter / fart) }); }
  if (k === 'sprett') { her = punkter[0]; vei = []; await simctl('location', SIM, 'set', grader(...her)); return svar({ ok: 1 }); }
  if (k === 'borte') { her = naa(); vei = []; await simctl('location', SIM, 'clear'); return svar({ ok: 1 }); }
  if (k === 'hjem') return svar({ ok: await simctl('launch', SIM, 'com.apple.NanoSettings') });
  if (k === 'app') return svar({ ok: await simctl('launch', SIM, APP) });
  if (del === 'ny') { if (hva === 'ny-503') return svar({ feil: 'Mange henter løyper akkurat nå. Vent litt, og prøv igjen.' }, 503); if (JSON.parse(inn).slag !== 'apple') return svar({ feil: 'Appen på klokka er for gammel. Oppdater den.' }, 400); sendt = false; return svar({ kode: '4719', lapp: 'lapp1', sek: 600 }); }
  if (del === 'v') { if (hva === 'v-404') return svar({ feil: 'Tallet på klokka gjelder ikke lenger. Hent et nytt.' }, 404); return svar(sendt ? { ...loype, bill: 'b1' } : { venter: 1 }); }
  if (del === 'b' && b === 'alt') return hva === 'alt-500' ? svar({ feil: 'Noe gikk galt hos oss. Prøv igjen om litt.' }, 500) : svar(alt, 200, 'application/octet-stream');
  svar({ feil: 'Adressen finnes ikke.' }, 404);
}).listen(+PORT, '127.0.0.1', () => console.log('Prøvetjeneren er i gang'));
