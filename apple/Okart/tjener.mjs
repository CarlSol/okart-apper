// Gir prøvesidene fra den ekte adressen, på en Mac hos GitHub som er satt opp til å finne omap.stromberg.no på seg selv (se prov.sh). Slik vet vi om siden virker uten nett: vi stopper denne.
//   sudo node apple/Okart/tjener.mjs <sertifikat> <nøkkel>
import fs from 'node:fs';
import https from 'node:https';

const [sertifikat, nokkel] = process.argv.slice(2), ROT = new URL('../../felles/', import.meta.url);
const TYPER = { html: 'text/html; charset=utf-8', js: 'text/javascript; charset=utf-8', css: 'text/css; charset=utf-8', json: 'application/json' };
https.createServer({ cert: fs.readFileSync(sertifikat), key: fs.readFileSync(nokkel) }, (be, svar) => {
  const { pathname, search } = new URL(be.url, 'https://omap.stromberg.no'), fil = pathname + search === '/vis?prove=samle' ? 'bro/prove/samle.html' : pathname === '/vis' ? 'bro/prove/lop.html' : pathname === '/ruter' ? 'bro/prove/ruter.html' : /^\/bro\/[\w./-]+$/.test(pathname) && !pathname.includes('..') ? pathname.slice(1) : null;
  console.log(`${be.method} ${be.url}`);
  try {
    const innhold = fs.readFileSync(new URL(fil, ROT));
    svar.writeHead(200, { 'Content-Type': TYPER[fil.split('.').pop()], 'Cache-Control': 'no-cache', 'Service-Worker-Allowed': '/' }).end(innhold);
  } catch { svar.writeHead(404, { 'Content-Type': 'text/plain' }).end('Finnes ikke'); }
}).listen(443, '127.0.0.1', () => console.log('Klar'));
