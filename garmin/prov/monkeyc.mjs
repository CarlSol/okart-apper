// Kjører filer i Monkey C på en PC uten Garmins program, så reglene kan prøves mot fasiten ved hver endring. Tåler bare den delen av språket filene i source/ bruker, og bare filer uten skjerm.
//
// Den er strengere enn klokka: alt den ikke kjenner, eller ikke er sikker på, stopper med en feil. Også det en klokke ville stoppet på midt i skogen:
//   regning med null, deling på null, en plass utenfor en liste, et navn som ikke finnes, feil antall verdier til en funksjon, feil type og sammenligning av to tekster med ==
// Tallene er som på klokka: hele tall har 32 biter, og 5 / 2 er 2. Float har 32 biter, og det brukes Math.fround etter hver utregning. Med { float: 64 } regner Float like nøyaktig som JavaScript.
//
// Dette er ikke en kompilering. Den sier ikke fra om alt Garmins program ville sagt fra om, for eksempel navn som ikke finnes på en eldre klokke.
import fs from 'node:fs';

// ---------- fra tekst til tre ----------
const ORD = /\s+|\/\/[^\n]*|\/\*[^]*?\*\/|("(?:[^"\\\n]|\\.)*")|(\d+\.\d+[df]?|\d+[lfd]?)(?![\w.])|([A-Za-z_]\w*)|(=>|[-+*/%]=|\+\+|--|[<>=!]=|&&|\|\||[-+*/%<>=!?:;,.(){}[\]])/y;
function ord(tekst, fil) {
  const ut = []; ORD.lastIndex = 0; for (let i = 0; i < tekst.length; i = ORD.lastIndex) { const m = ORD.exec(tekst), linje = tekst.slice(0, i).split('\n').length; if (!m) throw new SyntaxError(`${fil}:${linje}: skjønner ikke «${tekst.slice(i, i + 20)}»`); const [, s, tall, navn, tegn] = m; if (s ?? tall ?? navn ?? tegn) ut.push({ slag: s ? 'tekst' : tall ? 'tall' : navn ? 'navn' : 'tegn', s: s ?? tall ?? navn ?? tegn, linje }); } return [...ut, { slag: 'slutt', s: 'slutten', linje: 0 }];
}
const LEDD = [['||'], ['&&'], ['==', '!='], ['<', '>', '<=', '>=', 'instanceof'], ['+', '-'], ['*', '/', '%']], EGNE = new Set('if else for while return break continue var new as instanceof has null true false function class module enum const import private static public hidden extends self me switch do try'.split(' '));
/** Leser en fil: { imports, deler: [{ d: 'enum' | 'const' | 'module' | 'class' | 'function' | 'var', … }] }. */
export function les(tekst, fil = '') {
  const T = ord(tekst, fil); let i = 0; const er = (...s) => s.includes(T[i].s) && T[i].slag !== 'tekst', ta = s => er(s) ? T[i++] : null, stopp = hva => { throw new SyntaxError(`${fil}:${T[i].linje}: ventet ${hva}, men fant «${T[i].s}»`); }, må = s => ta(s) || stopp(`«${s}»`), navn = () => T[i].slag === 'navn' && !EGNE.has(T[i].s) ? T[i++].s : stopp('et navn');
  const mange = (slutt, f) => { const a = []; while (!er(slutt)) { a.push(f()); if (!ta(',')) break; } må(slutt); return a; };
  function type() { let n = navn(); while (ta('.')) n = navn(); let av = null; if (ta('<')) { av = [type()]; while (ta(',')) av.push(type()); må('>'); } return { n, av, tom: !!ta('?') }; }
  const verdi = () => { const b = ledd(0); if (!ta('?')) return b; const ja = verdi(); må(':'); return { u: 'valg', b, ja, nei: verdi() }; };
  function ledd(n) { if (n === LEDD.length) return foran(); let a = ledd(n + 1); while (er(...LEDD[n])) { const { s: op, linje } = T[i++]; a = op === 'instanceof' ? { u: 'er', a, t: type() } : { u: 'regn', op, a, b: ledd(n + 1), linje }; } return a; }
  function foran() { if (er('!', '-')) return { u: T[i++].s === '!' ? 'ikke' : 'minus', a: foran() }; let a = først(); for (;;) { const { linje } = T[i]; if (ta('.')) a = { u: 'felt', a, n: navn(), linje }; else if (ta('(')) a = { u: 'kall', a, v: mange(')', verdi), linje }; else if (ta('[')) { a = { u: 'plass', a, i: verdi(), linje }; må(']'); } else if (ta('as')) a = { u: 'som', a, t: type() }; else return a; } }
  function først() {
    const { slag, s, linje } = T[i]; if (slag === 'tall') { i++; return { u: 'tall', s }; } if (slag === 'tekst') { i++; return { u: 'tekst', s: JSON.parse(s) }; } if (ta('(')) { const a = verdi(); må(')'); return a; } if (er('null', 'true', 'false')) { i++; return { u: 'fast', s }; }
    if (ta('[')) return { u: 'liste', v: mange(']', verdi) }; if (ta('{')) return { u: 'ordbok', v: mange('}', () => { const k = verdi(); må('=>'); return [k, verdi()]; }) };
    if (ta('new')) { if (ta('[')) { const n = verdi(); må(']'); return { u: 'nyliste', n }; } const n = navn(); må('('); return { u: 'ny', n, v: mange(')', verdi), linje }; } return { u: 'navn', n: navn(), linje };
  }
  const blokk = () => { må('{'); const a = []; while (!ta('}')) a.push(setning()); return a; };
  /** var eller en utregning, uten semikolon. */
  function enkel() {
    const { linje } = T[i]; if (ta('var')) { const n = navn(), t = ta('as') ? type() : null; return { s: 'var', n, t, v: ta('=') ? verdi() : null, linje }; } if (er('++', '--')) stopp('++ etter navnet'); const a = verdi();
    if (er('=', '+=', '-=', '*=', '/=', '%=')) { const op = T[i++].s; return { s: 'sett', a, op: op[1] ? op[0] : null, v: verdi(), linje }; } if (er('++', '--')) return { s: 'sett', a, op: T[i++].s[0], v: { u: 'tall', s: '1' }, linje }; if (a.u !== 'kall') stopp('noe som gjør noe'); return { s: 'gjør', a, linje };
  }
  function setning() {
    const { linje } = T[i]; if (er('{')) return { s: 'blokk', k: blokk() }; if (ta('if')) { må('('); const b = verdi(); må(')'); const ja = blokk(); return { s: 'if', b, ja, nei: ta('else') ? er('if') ? [setning()] : blokk() : null, linje }; } if (ta('while')) { må('('); const b = verdi(); må(')'); return { s: 'while', b, k: blokk(), linje }; }
    if (ta('for')) { må('('); const a = enkel(); må(';'); const b = verdi(); må(';'); const c = enkel(); må(')'); return { s: 'for', a, b, c, k: blokk(), linje }; } let q; if (ta('return')) q = { s: 'return', v: er(';') ? null : verdi(), linje }; else if (er('break', 'continue')) q = { s: T[i++].s, linje }; else q = enkel(); må(';'); return q;
  }
  function del() {
    let skjult = false, fast = false; while (er('private', 'hidden', 'public', 'static')) { const o = T[i++].s; if (o === 'static') fast = true; else skjult = o !== 'public'; } const { linje } = T[i], o = T[i++].s;
    if (o === 'enum') { må('{'); return { d: 'enum', v: mange('}', () => { const n = navn(); må('='); const minus = ta('-'); return [n, (minus ? -1 : 1) * T[i++].s]; }) }; } if (o === 'var' || o === 'const') { const n = navn(), t = ta('as') ? type() : null, v = ta('=') ? verdi() : null; må(';'); return { d: o, n, t, v, skjult, linje }; }
    if (o === 'function') { const n = navn(); må('('); const inn = mange(')', () => ({ n: navn(), t: ta('as') ? type() : null })), t = ta('as') ? type() : null; return { d: 'function', n, inn, t, k: blokk(), skjult, fast, linje }; } if (o === 'module' || o === 'class') { const n = navn(), deler = []; må('{'); while (!ta('}')) deler.push(del()); return { d: o, n, deler, linje }; } i--; return stopp('en del av programmet');
  }
  const imports = [], deler = []; while (ta('import')) { let n = navn(); while (ta('.')) n += `.${navn()}`; må(';'); imports.push(n); } while (T[i].slag !== 'slutt') deler.push(del()); return { fil, imports, deler };
}

// ---------- verdiene på klokka ----------
class Float { constructor(v) { this.v = v; } } class Double { constructor(v) { this.v = v; } } class Liste { constructor(a, av = null) { this.a = a; this.av = av; } } class Ting { constructor(klasse) { this.klasse = klasse; this.f = {}; } }
const feil = s => { throw new Error(s); }, HELT = v => typeof v === 'number', TALL = v => HELT(v) || v instanceof Float || v instanceof Double;
/** Tallene i Toybox.Position. Verdiene står på Garmins side. */
const GARMIN = { Position: { QUALITY_NOT_AVAILABLE: 0, QUALITY_LAST_KNOWN: 1, QUALITY_POOR: 2, QUALITY_USABLE: 3, QUALITY_GOOD: 4 }, Math: {} };
const TYPER = { Number: HELT, Float: v => v instanceof Float, Double: v => v instanceof Double, Long: () => false, /* løypa har ingen så store tall */ Numeric: TALL, String: v => typeof v === 'string', Boolean: v => typeof v === 'boolean', Array: v => v instanceof Liste, Dictionary: v => v instanceof Map, Object: v => v !== null, Quality: HELT };
const hva = v => v === null ? 'null' : HELT(v) ? 'Number' : typeof v === 'string' ? 'String' : typeof v === 'boolean' ? 'Boolean' : v instanceof Map ? 'Dictionary' : v instanceof Liste ? 'Array' : v instanceof Ting ? v.klasse : v?.constructor?.name ?? 'ingenting';

/**
 * Gjør filene klare til å kjøres: { ny(klasse, …), kall(ting eller modul, funksjon, …), F(tall), D(tall), inn(json), ut(verdi), steg(), garmin }.
 * filer er stier, eller [navn, tekst]. steg() er hvor mange små utregninger som er gjort siden sist. garmin er alle navnene filene bruker som ikke er våre egne.
 */
export function last(filer, { float = 32 } = {}) {
  const trær = filer.map(f => Array.isArray(f) ? les(f[1], f[0]) : les(fs.readFileSync(f, 'utf8'), f.split(/[\\/]/).at(-1))), rund = float === 32 ? Math.fround : v => v, ute = {}, garmin = new Set(); let steg = 0;
  const F = v => Number.isFinite(v) ? new Float(rund(v)) : feil(`Float ble ${v}`), D = v => Number.isFinite(v) ? new Double(v) : feil(`Double ble ${v}`);
  const er = (v, t) => t === null || v === null && (t.tom || t.n === 'Null') || (TYPER[t.n] ? TYPER[t.n](v) : ute[t.n]?.d === 'class' ? v instanceof Ting && v.klasse === t.n : feil(`Typen ${t.n} finnes ikke`)) && (t.n !== 'Array' || !t.av || v.av && v.av.n === t.av[0].n || v.a.every(q => er(q, t.av[0]))), sjekk = (v, t, hvor) => er(v, t) ? v : feil(`${hvor}: ventet ${t.n}, men fikk ${hva(v)}`);
  function regn(op, a, b) {
    steg++; if (typeof a === 'string' && typeof b === 'string' && op === '+') return a + b; if (!TALL(a) || !TALL(b)) feil(`${hva(a)} ${op} ${hva(b)} går ikke`); if (HELT(a) && HELT(b)) { if ((op === '/' || op === '%') && !b) feil('Deling på null'); return op === '+' ? a + b | 0 : op === '-' ? a - b | 0 : op === '*' ? Math.imul(a, b) : op === '/' ? a / b | 0 : a % b; }
    const dobbel = a instanceof Double || b instanceof Double, v = q => HELT(q) ? dobbel ? q : rund(q) : q.v, x = v(a), y = v(b); if (op === '%') feil('% er bare for hele tall'); if (op === '/' && !y) feil('Deling på null'); return (dobbel ? D : F)(op === '+' ? x + y : op === '-' ? x - y : op === '*' ? x * y : x / y);
  }
  const mål = (a, b) => { steg++; if (!TALL(a) || !TALL(b)) feil(`${hva(a)} og ${hva(b)} kan ikke sammenlignes`); const f = !(a instanceof Double || b instanceof Double) && !(HELT(a) && HELT(b)), v = q => HELT(q) ? f ? rund(q) : q : q.v; return v(a) - v(b); }, lik = (a, b) => { if (TALL(a) && TALL(b)) return mål(a, b) === 0; steg++; if (typeof a === 'string' && typeof b === 'string') feil('== sammenligner ikke teksten på en klokke'); return a === b; };
  const ja = v => typeof v === 'boolean' ? v : feil(`Ventet ja eller nei, men fikk ${hva(v)}`), plass = (a, i) => { steg++; if (a instanceof Map) return a.get(i) ?? null; if (!(a instanceof Liste)) feil(`${hva(a)} er ikke en liste`); return HELT(i) && i >= 0 && i < a.a.length ? i : feil(`Plass ${HELT(i) ? i : hva(i)} finnes ikke i en liste på ${a.a.length}`); }, hent = (a, i) => { const k = plass(a, i); return a instanceof Map ? k : a.a[k]; };
  const FAST = {
    Number: { abs: v => Math.abs(v), toFloat: v => F(v), toNumber: v => v, toString: String, format: (v, f) => f === '%02d' ? String(v).padStart(2, '0') : feil(`Kjenner ikke ${f}`) }, Float: { abs: v => F(Math.abs(v.v)), toFloat: v => v, toNumber: v => Math.trunc(v.v) | 0 }, Double: { toFloat: v => F(v.v), toNumber: v => Math.trunc(v.v) | 0 },
    Array: { size: v => v.a.length, add: (v, q) => { if (v.av) sjekk(q, v.av, 'add'); v.a.push(q); return v; } }, Dictionary: {}, String: {}, Math: { sqrt: (_, v) => v instanceof Float ? v.v < 0 ? feil('Roten av et tall under null') : F(Math.sqrt(v.v)) : feil('sqrt er bare prøvd med Float'), ...Object.fromEntries(['sin', 'cos', 'floor', 'atan2'].map(n => [n, (_, ...v) => v.every(q => q instanceof Float) ? F(Math[n](...v.map(q => q.v))) : feil(`${n} er bare prøvd med Float`)])) } };
  const K = {
    F, D, regn, mål, lik, ja, hent, sjekk, liste: a => new Liste(a), ordbok: a => new Map(a), nyliste: n => HELT(n) && n >= 0 ? new Liste(Array(n).fill(null)) : feil('Lengden på en liste må være et helt tall'), minus: a => HELT(a) ? -a | 0 : a instanceof Float ? F(-a.v) : a instanceof Double ? D(-a.v) : feil(`-${hva(a)} går ikke`), er: (v, t) => v !== null && er(v, t),
    som: (v, t) => { if (v instanceof Liste && t.av && v.a.every(q => q === null)) v.av = t.av[0]; return sjekk(v, t, 'as'); }, // en ny liste husker hva den skal ha, og er tom til den er fylt
    legg: (a, i, v) => { if (!(a instanceof Liste)) feil(`${hva(a)} er ikke en liste`); const k = plass(a, i); if (a.av) sjekk(v, a.av, 'I listen'); a.a[k] = v; }, felt: (a, n) => { steg++; if (!(a instanceof Ting)) feil(`${hva(a)} har ikke ${n}`); return n in a.f ? a.f[n] : feil(`${a.klasse}.${n} finnes ikke, eller har ikke fått en verdi`); },
    sett: (a, n, v) => { steg++; const f = a instanceof Ting && ute[a.klasse].felt[n] || feil(`${hva(a)}.${n} finnes ikke`); a.f[n] = sjekk(v, f.t, `${a.klasse}.${n}`); }, kall, fast, ny,
    kjenn: (t, v) => { if (v === undefined) feil(`${t}: ikke alle veier gir et svar`); return v; },
  };
  function kjør(f, selv, v, hvor) { steg += 2; if (!f) feil(`${hvor} finnes ikke`); if (v.length !== f.inn.length) feil(`${hvor} tar ${f.inn.length} verdier, men fikk ${v.length}`); f.inn.forEach((p, i) => sjekk(v[i], p.t, `${hvor}, ${p.n}`)); const r = f.js(selv, ...v); return !f.t || f.t.n === 'Void' ? r === undefined ? null : feil(`${hvor} skal ikke svare`) : sjekk(K.kjenn(hvor, r), f.t, `Svaret fra ${hvor}`); }
  function kall(a, n, ...v) { if (a instanceof Ting) return kjør(ute[a.klasse].funk[n], a, v, `${a.klasse}.${n}`); steg++; const f = FAST[hva(a)]?.[n] || feil(`${hva(a)}.${n}() er ikke prøvd her`); return f(a, ...v); }
  function fast(m, n, ...v) { if (ute[m]) return kjør(ute[m].funk[n], null, v, `${m}.${n}`); steg++; return (FAST[m]?.[n] || feil(`${m}.${n}() er ikke prøvd her`))(null, ...v); }
  function ny(n, ...v) { const k = ute[n], a = new Ting(n); steg++; for (const [f, { js }] of Object.entries(k.felt)) if (js) K.sett(a, f, js()); kjør(k.funk.initialize, a, v, `${n}.initialize`); for (const [f, { t }] of Object.entries(k.felt)) if (!(f in a.f)) { if (t?.tom) a.f[f] = null; else feil(`${n}.${f} fikk ingen verdi`); } return a; }

  // ---------- fra tre til JavaScript ----------
  const typer = [], T = t => t ? `T[${typer.push(t) - 1}]` : 'null'; for (const { deler, fil } of trær) for (const q of deler) { const legg = (n, v) => { if (ute[n]) feil(`${fil}: ${n} finnes fra før`); ute[n] = v; }; if (q.d === 'enum') for (const [n, v] of q.v) legg(n, { d: 'tall', v }); else if (q.d === 'const') legg(q.n, { d: 'const', q }); else legg(q.n, { ...q, fil, felt: Object.fromEntries(q.deler.filter(f => f.d === 'var').map(f => [f.n, f])), funk: Object.fromEntries(q.deler.filter(f => f.d === 'function').map(f => [f.n, f])) }); }
  const typenavn = t => { if (!t) return; if (!ute[t.n]) garmin.add(t.n === 'Quality' ? 'Position.Quality' : `Lang.${t.n}`); t.av?.forEach(typenavn); };
  function funksjon(q, eier, imports) {
    const hvor = `${eier.fil}, ${eier.n}.${q.n}`, rom = [new Map(q.inn.map(p => [p.n, 0]))], brukt = new Set(), galt = (s, l) => { throw new SyntaxError(`${eier.fil}:${l ?? q.linje}: ${s}`); }, finnes = n => rom.some(r => r.has(n)), selv = eier.d === 'class' && !q.fast; q.inn.forEach(p => { typenavn(p.t); if (eier.felt[p.n]) galt(`${p.n} er også et felt i ${eier.n}`); }); typenavn(q.t); if (q.inn.some(p => !p.t) || !q.t && q.n !== 'initialize') galt(`${q.n} mangler typer`);
    const skjult = (n, l) => { if (Object.values(ute).some(k => k.felt?.[n]?.skjult || k.funk?.[n]?.skjult) && !(eier.felt[n] || eier.funk[n]) && !Object.values(ute).some(k => k.felt?.[n] && !k.felt[n].skjult || k.funk?.[n] && !k.funk[n].skjult)) galt(`${n} er privat`, l); }, egen = e => e.u === 'navn' && !finnes(e.n) ? e.n : null;
    const lese = e => { switch (e.u) {
      case 'tall': return e.s.includes('.') && !e.s.endsWith('d') ? `K.F(${parseFloat(e.s)})` : e.s.endsWith('d') ? `K.D(${parseFloat(e.s)})` : /\D/.test(e.s) || +e.s > 2147483647 ? galt(`Tallet ${e.s} er for stort`) : e.s; case 'tekst': return JSON.stringify(e.s); case 'fast': return e.s;
      case 'navn': if (finnes(e.n)) { brukt.add(e.n); return `$${e.n}`; } if (selv && eier.felt[e.n]) return `K.felt(selv, "${e.n}")`; if (ute[e.n]?.d === 'tall') return `(${ute[e.n].v})`; if (ute[e.n]?.d === 'const') return lese(ute[e.n].q.v); return galt(`${e.n} finnes ikke`, e.linje);
      case 'felt': { const m = egen(e.a); if (m && GARMIN[m]) { if (!imports.includes(`Toybox.${m}`)) galt(`Toybox.${m} er ikke hentet`, e.linje); garmin.add(`${m}.${e.n}`); return e.n in GARMIN[m] ? String(GARMIN[m][e.n]) : galt(`${m}.${e.n} er ikke kjent her`, e.linje); } skjult(e.n, e.linje); return `K.felt(${lese(e.a)}, "${e.n}")`; }
      case 'plass': return `K.hent(${lese(e.a)}, ${lese(e.i)})`; case 'som': typenavn(e.t); return `K.som(${lese(e.a)}, ${T(e.t)})`; case 'er': typenavn(e.t); return `K.er(${lese(e.a)}, ${T(e.t)})`; case 'liste': return `K.liste([${e.v.map(lese)}])`; case 'ordbok': return `K.ordbok([${e.v.map(p => `[${p.map(lese)}]`)}])`; case 'nyliste': return `K.nyliste(${lese(e.n)})`;
      case 'ny': if (ute[e.n]?.d !== 'class') galt(`Klassen ${e.n} finnes ikke`, e.linje); return `K.ny(${[JSON.stringify(e.n), ...e.v.map(lese)]})`; case 'ikke': return `!K.ja(${lese(e.a)})`; case 'minus': return `K.minus(${lese(e.a)})`; case 'valg': return `(K.ja(${lese(e.b)}) ? ${lese(e.ja)} : ${lese(e.nei)})`;
      case 'regn': { const a = lese(e.a), b = lese(e.b), { op } = e; return op === '&&' || op === '||' ? `(K.ja(${a}) ${op} K.ja(${b}))` : op === '==' ? `K.lik(${a}, ${b})` : op === '!=' ? `!K.lik(${a}, ${b})` : /[<>]/.test(op) ? `(K.mål(${a}, ${b}) ${op} 0)` : `K.regn("${op}", ${a}, ${b})`; }
      case 'kall': { const v = e.v.map(lese); if (e.a.u === 'navn') { const f = eier.funk[e.a.n]; if (!f) galt(`${e.a.n}() finnes ikke`, e.linje); if (!f.fast && eier.d === 'class') { if (!selv) galt(`${e.a.n}() trenger en ting`, e.linje); return `K.kall(${['selv', `"${e.a.n}"`, ...v]})`; } return `K.fast(${[`"${eier.n}"`, `"${e.a.n}"`, ...v]})`; } if (e.a.u !== 'felt') galt('Kan ikke kalle dette', e.linje); const m = egen(e.a.a), n = e.a.n;
        if (m && (GARMIN[m] || ute[m]?.funk)) { if (!ute[m]) { if (!imports.includes(`Toybox.${m}`)) galt(`Toybox.${m} er ikke hentet`, e.linje); garmin.add(`${m}.${n}`); } else { if (!ute[m].funk[n]) galt(`${m}.${n}() finnes ikke`, e.linje); if (m !== eier.n) skjult(n, e.linje); } return `K.fast(${[`"${m}"`, `"${n}"`, ...v]})`; } if (!Object.values(ute).some(k => k.funk?.[n])) garmin.add(`.${n}()`); else skjult(n, e.linje); return `K.kall(${[lese(e.a.a), `"${n}"`, ...v]})`; }
    } };
    const sett = (a, v) => a.u === 'navn' ? finnes(a.n) ? `$${a.n} = ${v}` : selv && eier.felt[a.n] ? `K.sett(selv, "${a.n}", ${v})` : galt(`${a.n} finnes ikke`, a.linje) : a.u === 'felt' ? (skjult(a.n, a.linje), `K.sett(${lese(a.a)}, "${a.n}", ${v})`) : a.u === 'plass' ? `K.legg(${lese(a.a)}, ${lese(a.i)}, ${v})` : galt('Kan ikke gi dette en verdi');
    const iRom = f => { rom.unshift(new Map()); const r = f(); for (const [n, l] of rom.shift()) if (!brukt.has(n)) galt(`${n} blir aldri brukt`, l); return r; }, blokk = k => iRom(() => `{ ${k.map(skriv).join(' ')} }`);
    function skriv(s) { switch (s.s) {
      case 'var': { const v = s.v ? lese(s.v) : 'null'; typenavn(s.t); if (finnes(s.n) || eier.felt[s.n]) galt(`${s.n} finnes fra før`, s.linje); rom[0].set(s.n, s.linje); brukt.delete(s.n); return `let $${s.n} = ${s.t ? `K.som(${v}, ${T(s.t)})` : v};`; } case 'sett': return `${sett(s.a, s.op ? `K.regn("${s.op}", ${lese(s.a)}, ${lese(s.v)})` : lese(s.v))};`; case 'gjør': return `${lese(s.a)};`;
      case 'if': return `if (K.ja(${lese(s.b)})) ${blokk(s.ja)}${s.nei ? ` else ${blokk(s.nei)}` : ''}`; case 'while': return `while (K.ja(${lese(s.b)})) ${blokk(s.k)}`; case 'for': return iRom(() => `for (${skriv(s.a)} K.ja(${lese(s.b)}); ${skriv(s.c).slice(0, -1)}) ${blokk(s.k)}`); case 'return': return `return${s.v ? ` ${lese(s.v)}` : ''};`; case 'blokk': return blokk(s.k); default: return `${s.s};`;
    } }
    const slutter = k => { const s = k.at(-1); return !!s && (s.s === 'return' || s.s === 'if' && !!s.nei && slutter(s.ja) && slutter(s.nei) || s.s === 'blokk' && slutter(s.k)); }; if (q.t && q.t.n !== 'Void' && !slutter(q.k)) galt(`${q.n} må ende med return`); const js = blokk(q.k); for (const p of q.inn) if (!brukt.has(p.n)) galt(`${p.n} blir aldri brukt i ${q.n}`);
    q.js = new Function('K', 'T', `return (selv${q.inn.map(p => `, $${p.n}`).join('')}) => ${js}; //# sourceURL=${hvor}`)(K, typer); return lese;
  }
  for (const { imports, deler, fil } of trær) { for (const n of imports) garmin.add(n); for (const q of deler) if (q.deler) { const eier = ute[q.n]; for (const f of Object.values(eier.funk)) { const lese = funksjon(f, { ...eier, fil }, imports); for (const v of Object.values(eier.felt)) if (v.v && !v.js) v.js = new Function('K', 'T', `return ${lese(v.v)};`).bind(null, K, typer); } for (const f of Object.values(eier.felt)) { typenavn(f.t); if (!f.t) throw new SyntaxError(`${fil}:${f.linje}: ${f.n} mangler type`); } } }

  /** JSON slik klokka leser det: hele tall blir Number, og resten Float. */
  const inn = v => HELT(v) ? Number.isInteger(v) && Math.abs(v) < 2 ** 31 ? v : F(v) : Array.isArray(v) ? new Liste(v.map(inn)) : v && typeof v === 'object' ? new Map(Object.entries(v).map(([k, q]) => [k, inn(q)])) : v, utAv = v => v instanceof Float || v instanceof Double ? v.v : v instanceof Liste ? v.a.map(utAv) : v instanceof Map ? Object.fromEntries([...v].map(([k, q]) => [k, utAv(q)])) : v;
  const ut = f => (a, n, ...v) => utAv(f(a, n, ...v)); return { ny, kall: (a, n, ...v) => typeof a === 'string' ? ut(fast)(a, n, ...v) : ut(kall)(a, n, ...v), hent: (a, n) => utAv(K.felt(a, n)), F, D, inn, ut: utAv, liste: (av, a) => new Liste(a, { n: av, av: null, tom: false }), steg: () => { const s = steg; steg = 0; return s; }, tall: Object.fromEntries(Object.entries(ute).filter(([, v]) => v.d === 'tall').map(([n, v]) => [n, v.v])), garmin: [...garmin].sort() };
}
