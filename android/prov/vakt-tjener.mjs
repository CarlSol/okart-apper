// En liksom-tjener til vakten hos en trener. Den svarer på /t/vakt slik avtalen sier, og prøven er barna og de andre trenerne. Alt er oppdiktet og bare i minnet.
import http from 'node:http';
export const BILLETT = 'v3-0000prove0000prove0000pro0-00000000000000000000000000000abc';

export class Vakttjener {
  constructor() { Object.assign(this, { alarmer: [], kall: [], feil: [], slutt: null, andre: 1, nektLede: false }); }
  lytt(port) { return new Promise(ok => { http.createServer((q, s) => this.ta(q, s)).listen(port, '0.0.0.0', ok); }); }
  async ta(q, s) {
    let tekst = '';
    for await (const bit of q) tekst += bit;
    const gi = (status, svar) => { s.writeHead(status, { 'Content-Type': 'application/json' }); s.end(JSON.stringify(svar)); }, naa = Date.now();
    if (q.method !== 'POST' || q.url !== '/t/vakt') return gi(404, { feil: 'Finnes ikke.' });
    if (q.headers.authorization !== `Bearer ${BILLETT}`) return gi(401, { feil: 'Billetten virker ikke.' });
    let d; try { d = JSON.parse(tekst); } catch { this.feil.push('ikke JSON'); return gi(400, { feil: 'Kan ikke leses.' }); }
    const galt = this.sjekk(d);
    if (galt) { this.feil.push(galt); return gi(400, { feil: galt }); }
    this.kall.push({ ...d, kom: naa });
    if (this.slutt) return gi(200, { hva: 'slutt', grunn: this.slutt });
    for (const id of d.fatt ?? []) { const a = this.alarmer.find(v => v.id === id); if (a) a.fatt ??= naa; }
    let nei = null;
    if (d.gjor) {
      const a = this.alarmer.find(v => v.id === d.gjor.id), leder = ['stemmen', 'stien'].includes(d.gjor.svar);
      if (!a || leder && !a.leder) nei = { ...d.gjor, feil: 'Gikk ikke.' }; else this.svar(a.id, 'Berit', true, d.gjor.svar);
    }
    gi(200, { hva: 'vakt', naa, om: this.alarmer.some(a => !a.sett?.svar) ? 5 : 10, trening: 'Løype 2', ute: 4, inne: 1, telefoner: 3, andre: this.andre, alarmer: this.alarmer, nei });
  }
  sjekk(d) {
    const ukjent = Object.keys(d).filter(k => !['hores', 'hort', 'fatt', 'gjor'].includes(k));
    if (ukjent.length) return `ukjente felt ${ukjent}`;
    if (!['ja', 'lydlos', 'varsler-nei'].includes(d.hores) || typeof d.hort !== 'boolean') return 'hores eller hort';
    if (d.fatt && !(Array.isArray(d.fatt) && d.fatt.every(v => typeof v === 'string'))) return 'fatt';
    return d.gjor && !['kommer', 'stemmen', 'stien', 'sett'].includes(d.gjor.svar) ? 'gjor' : null;
  }

  // ---------- barna og de andre trenerne ----------
  alarm(slag = 'hjelp', nr = 7, leder = false) { const a = { id: `${slag}-${nr}-${Date.now()}`, slag, nr, navn: 'Rev', tid: Date.now(), fatt: null, sett: null, leder, lest: null }; this.alarmer.push(a); return a; }
  svar(id, navn, meg, svar) { const a = this.alarmer.find(v => v.id === id); if (a) a.sett = { tid: Date.now(), navn, meg, svar: svar === 'sett' && ['hjelp', 'vei'].includes(a.slag) ? null : svar }; }
  ferdig() { this.alarmer = []; }
}
