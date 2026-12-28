// Det en nettvisning på Android mangler, og en vanlig nettleser har: nedlasting, utskrift, deling, kopiering og tent skjerm. Appen legger dette inn før siden, og bare på vår egen adresse.
// Siden trenger ikke vite om det. Den bruker <a download>, print(), navigator.share og de andre som i en nettleser. okartTelefon er veien til appen, og er ikke en del av avtalen i bro.md.
(() => {
  const telefon = window.okartTelefon;
  if (!telefon || window.top !== window) return;
  const venter = new Map();
  let nummer = 0;
  telefon.onmessage = hendelse => { const svar = JSON.parse(hendelse.data); venter.get(svar.id)?.(svar); venter.delete(svar.id); };
  const be = (hva, data = {}) => new Promise((ja, nei) => {
    const id = ++nummer;
    venter.set(id, svar => (svar.ok ? ja() : nei(new DOMException('Appen fikk det ikke til', 'NotAllowedError'))));
    telefon.postMessage(JSON.stringify({ id, hva, ...data }));
  });

  // ---------- nedlasting ----------
  // Appen kan ikke lese en blob: selv, og siden får ikke hente den med fetch. Derfor huskes innholdet når adressen lages
  const DEL = 768 * 1024, innhold = new Map(); // delbart på tre, så delene kan settes etter hverandre
  const lag = URL.createObjectURL, bort = URL.revokeObjectURL;
  URL.createObjectURL = ting => { const adresse = lag.call(URL, ting); if (ting instanceof Blob) innhold.set(adresse, ting); return adresse; };
  URL.revokeObjectURL = adresse => { innhold.delete(adresse); bort.call(URL, adresse); };
  const base64 = blob => new Promise((ja, nei) => { const les = new FileReader(); les.onload = () => ja(les.result.slice(les.result.indexOf(',') + 1)); les.onerror = () => nei(les.error); les.readAsDataURL(blob); });
  let ko = Promise.resolve();
  async function lagre(blob, navn) {
    await be('fil.ny', { navn, byte: blob.size });
    for (let fra = 0; fra < blob.size; fra += DEL) await be('fil.del', { data: await base64(blob.slice(fra, fra + DEL)) });
    await be('fil.ferdig');
  }
  /** Tar nedlastingen når lenken er en. Gir false når den er en vanlig lenke. */
  function tar(lenke) {
    if (!lenke?.hasAttribute('download') || !lenke.href) return false;
    const adresse = lenke.href, navn = lenke.download || decodeURIComponent(new URL(adresse).pathname.split('/').at(-1)) || 'fil', blob = innhold.get(adresse);
    if (!blob && new URL(adresse).origin !== location.origin) return false;
    const hent = blob ? Promise.resolve(blob) : fetch(adresse).then(svar => { if (!svar.ok) throw new Error(svar.status); return svar.blob(); });
    ko = ko.then(() => hent).then(b => lagre(b, navn)).catch(() => be('fil.feil').catch(() => {})); // én om gangen
    return true;
  }
  addEventListener('click', hendelse => { if (tar(hendelse.target.closest?.('a[download]'))) hendelse.preventDefault(); }, true);
  const klikk = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () { if (this.isConnected || !tar(this)) klikk.call(this); }; // siden klikker også på lenker som ikke står på siden

  // ---------- utskrift ----------
  // Nettvisningen sier selv «afterprint» hver gang telefonen tegner arkene, og det gjør den på nytt når løperen bytter papir. Tar siden bort arkene da, blir resten blank. Derfor får den bare våre
  for (const hva of ['beforeprint', 'afterprint']) addEventListener(hva, hendelse => { if (hendelse.isTrusted) hendelse.stopImmediatePropagation(); }, true);
  window.print = () => {
    dispatchEvent(new Event('beforeprint'));
    const ark = document.querySelector('.ark'), side = ark && getComputedStyle(ark).page, slutt = () => dispatchEvent(new Event('afterprint')); // siden sier selv hvor stort arket er, i @page
    be('skriv', { tittel: document.title, side: side || 'auto' }).then(slutt, slutt);
  };

  // ---------- deling og kopiering ----------
  const sett = (hva, verdi) => Object.defineProperty(navigator, hva, { configurable: true, value: verdi });
  sett('share', ({ title = '', text = '', url = '' } = {}) => be('del', { tittel: title, tekst: [text, url && new URL(url, location.href).href].filter(Boolean).join('\n') }));
  sett('canShare', data => !data?.files);
  if (navigator.clipboard) Object.defineProperty(navigator.clipboard, 'writeText', { configurable: true, value: tekst => be('kopier', { tekst: String(tekst) }) });

  // ---------- tent skjerm ----------
  const tente = new Set();
  sett('wakeLock', {
    async request() {
      if (document.hidden) throw new DOMException('Siden synes ikke', 'NotAllowedError');
      const lås = new EventTarget();
      Object.assign(lås, { type: 'screen', released: false, async release() { if (lås.released) return; lås.released = true; tente.delete(lås); if (!tente.size) await be('tent', { paa: false }).catch(() => {}); lås.dispatchEvent(new Event('release')); } });
      tente.add(lås);
      try { await be('tent', { paa: true }); } catch (feil) { tente.delete(lås); throw feil; }
      return lås;
    },
  });
  document.addEventListener('visibilitychange', () => { if (document.hidden) for (const lås of [...tente]) lås.release(); });
})();
