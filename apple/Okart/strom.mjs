// Leser loggen fra strom.sh og viser hva appen gjorde i hver del, regnet per minutt.
//   node strom.mjs <appen.txt> <deler.txt>                    hele tabellen
//   node strom.mjs <appen.txt> <deler.txt> innsats «delen»    hvor hardt GPS-en jobbet i den delen
//   node strom.mjs <appen.txt> <deler.txt> vink «delen»       så mange beskjeder gikk til siden
import fs from 'node:fs';

const [appen, deler, hva, navn] = process.argv.slice(2), les = fil => fs.readFileSync(fil, 'utf8').trim().split('\n').map(l => l.split(' '));
// tid puls innsats synes prosessortid steder ukjent skrevet vink varsler
const puls = les(appen).filter(l => l[1] === 'puls').map(([tid, , innsats, , ...tall]) => ({ tid: +tid, innsats, tall: tall.map(Number) }));
const del = les(deler).map(([tid, , ...ord]) => ({ fra: +tid, navn: ord.join(' ') }));
const rader = del.slice(0, -1).map(({ fra, navn: n }, i) => {
  const p = puls.filter(q => q.tid >= fra && q.tid < del[i + 1].fra), min = (p.at(-1).tid - p[0].tid) / 60_000, [ms, steder, , skrevet, vink, varsler] = p.at(-1).tall.map((v, k) => (v - p[0].tall[k]) / min);
  return { navn: n, sek: Math.round(min * 60), slag: [...new Set(p.map(q => q.innsats))].sort(), innsats: Object.entries(Object.groupBy(p, q => q.innsats)).map(([k, v]) => `${k} ${Math.round(v.length / p.length * 100)} %`).join(', '), ms, steder, skrevet, vink, varsler };
});
const valgt = rader.find(r => r.navn === navn);
if (hva === 'innsats') console.log(valgt.slag.join(' '));
else if (hva === 'vink') console.log(Math.round(valgt.vink));
else {
  console.log('| Per minutt | Målte i | GPS-en | Målinger | Prosessor | Skrevet til fil | Til siden | Varsler |\n|---|---|---|---|---|---|---|---|');
  for (const r of rader) console.log(`| ${r.navn} | ${r.sek} s | ${r.innsats} | ${r.steder.toFixed(0)} | ${(r.ms / 600).toFixed(2)} % | ${r.skrevet.toFixed(0)} | ${r.vink.toFixed(0)} | ${r.varsler.toFixed(1)} |`);
}
