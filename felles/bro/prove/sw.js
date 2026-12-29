// Lagrer prøvesidene, så de åpner uten nett. Nettsiden gjør det samme med sine egne sider. Uten dette vet vi ikke om det virker inni appen.
const LAGER = 'okart-prove', SIDER = { '/vis': '/vis?prove', '/ruter': '/ruter?prove' }, SAMLE = '/vis?prove=samle', FILER = [...Object.values(SIDER), SAMLE, '/bro/bro.json', ...['lop.css', 'lop.js', 'ruter.js', 'samle.js', 'kall.js'].map(fil => `/bro/prove/${fil}`)];
const navn = adresse => adresse.pathname + adresse.search === SAMLE ? SAMLE : SIDER[adresse.pathname] ?? adresse.pathname;

self.addEventListener('install', hendelse => hendelse.waitUntil(caches.open(LAGER).then(lager => lager.addAll(FILER)).then(() => self.skipWaiting())));
self.addEventListener('activate', hendelse => hendelse.waitUntil(self.clients.claim()));
self.addEventListener('fetch', hendelse => {
  const adresse = new URL(hendelse.request.url);
  if (adresse.origin !== self.location.origin || !FILER.includes(navn(adresse))) return;
  hendelse.respondWith((async () => {
    const lager = await caches.open(LAGER);
    try {
      const svar = await fetch(hendelse.request);
      if (svar.ok) await lager.put(navn(adresse), svar.clone());
      return svar;
    } catch { return await lager.match(navn(adresse)) ?? Response.error(); }
  })());
});
