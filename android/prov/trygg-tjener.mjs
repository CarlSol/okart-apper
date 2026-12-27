// En liksom-tjener til prøvene av Trygg trening. Den svarer på /t/ny og /t/send slik felles/trygg/les-meg.md sier, og treneren er prøven som bruker den. Alt er bare i minnet.
import http from 'node:http';
export const KODE = '135790', BILLETT = 'b7-0000prove0000prove0000pro0-00000000000000000000000000000abc';

export class Tjener {
  constructor() { this.paa = true; this.taus = false; this.nullstill(); }
  nullstill() { Object.assign(this, { koblet: false, inne: false, slutt: null, folger: 1, hjelp: null, ferdige: new Set(), meldinger: [], steder: new Map(), numre: new Set(), rett: null, feil: [] }); }
  lytt(port) { return new Promise(ok => { this.http = http.createServer((q, s) => this.kall(q, s)).listen(port, '0.0.0.0', ok); }); }

  async kall(q, s) {
    let tekst = '';
    for await (const bit of q) tekst += bit;
    const gi = (status, svar) => { s.writeHead(status, { 'Content-Type': 'application/json' }); s.end(JSON.stringify(svar)); };
    if (this.taus) return; // tar imot, men svarer aldri
    if (!this.paa) return gi(503, { feil: 'Ikke åpen.' });
    let inn;
    try { inn = JSON.parse(tekst); } catch { return gi(400, { feil: 'Ikke JSON.' }); }
    if (q.method !== 'POST') return gi(404, { feil: 'Finnes ikke.' });
    if (q.url === '/t/ny') return inn.kode === KODE ? gi(200, { billett: BILLETT, svar: this.svar(0, 0) }) : gi(404, { feil: 'Koden er gal.' });
    if (q.url !== '/t/send') { this.feil.push(`ukjent adresse ${q.url}`); return gi(404, { feil: 'Finnes ikke.' }); }
    if (q.headers.authorization !== `Bearer ${BILLETT}`) return gi(401, { feil: 'Skriv koden på nytt.' });
    const galt = this.sjekk(inn);
    if (galt) { this.feil.push(galt); return gi(400, { feil: galt }); }
    const naa = Date.now();
    this.rett = Math.min(this.rett ?? Infinity, naa - inn.naa);
    this.meldinger.push({ ...inn, kom: naa });
    if (this.koblet && !this.inne && !this.slutt) {
      if (!this.numre.has(inn.n)) for (const [tid, ...sted] of inn.p) this.steder.set(tid + this.rett, sted);
      this.numre.add(inn.n);
      if (inn.h && !this.ferdige.has(inn.h)) this.hjelp ??= { id: inn.h, sett: null, navn: null };
    }
    gi(200, this.svar(inn.n));
  }
  /** Det som er galt med meldingen, eller null. */
  sjekk(m) {
    const felt = Object.keys(m).sort().join();
    if (felt !== 'b,g,h,ko,n,naa,p') return `feltene er ${felt}`;
    if (!Number.isSafeInteger(m.n) || m.n < 1 || !(m.naa > 1e12) || !Array.isArray(m.p) || m.p.length > 120) return 'n, naa eller p';
    if (!['god', 'grov', 'borte', 'av'].includes(m.g) || m.b !== null && !(m.b >= 0 && m.b <= 100)) return `g ${m.g}, b ${m.b}`;
    if (m.p.some(q => q.length !== 4 || !(q[0] <= m.naa + 1000) || Math.abs(q[1]) > 90 || Math.abs(q[2]) > 180 || !Number.isInteger(q[3]))) return 'et sted';
    if (m.p.some((q, i) => i && q[0] - m.p[i - 1][0] < 5000)) return 'mindre enn fem sekunder mellom to steder';
    return !this.koblet && m.p.length ? 'steder før telefonen er koblet' : null;
  }
  svar(n) {
    const naa = Date.now();
    if (this.slutt) return { hva: 'slutt', grunn: this.slutt, fikk: n, naa };
    const hva = !this.koblet ? 'vent' : this.inne ? 'hvil' : 'send', hjelp = hva === 'send' ? this.hjelp : null, [om, stille] = { vent: [3, 3], hvil: [20, 20], send: hjelp ? [10, 10] : [20, 45] }[hva];
    return { hva, fikk: n, naa, om, stille, navn: 'Gul 3', barn: this.koblet ? 'Ulv' : null, folger: this.folger, ser: hva === 'send' ? ['Far'] : [], hjelp, telefon: this.koblet ? '+47 000 00' : null, kart: false };
  }

  // ---------- treneren ----------
  jegGaar() { Object.assign(this.hjelp, { sett: Date.now(), navn: 'Berit' }); }
  ferdigMedHjelpen() { this.ferdige.add(this.hjelp.id); this.hjelp = null; }
  /** ms mellom stedene, det lengste først. */
  hull() { const t = [...this.steder.keys()].sort((a, b) => a - b); return t.slice(1).map((v, i) => v - t[i]).sort((a, b) => b - a); }
}
