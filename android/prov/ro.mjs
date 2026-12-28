// Venter til Google Play-tjenester er i ro i en ny emulator. De oppdaterer seg selv de første minuttene, og på Android 14 og eldre stopper Android da alle apper med en nettvisning. En ekte telefon gjør det samme en sjelden gang, og det er ikke det vi prøver.
import { setTimeout as vent } from 'node:timers/promises';

export async function ro(prov, si, nivaa) {
  const krav = nivaa <= 34 ? 90 : 20, begynt = Date.now();
  let hvem = null, fra = Date.now(), ganger = 0;
  while (Date.now() - fra < krav * 1000 && Date.now() - begynt < 360_000) {
    const nr = prov('pidof com.google.android.gms.persistent');
    if (nr !== hvem || !nr) { if (hvem) ganger++; hvem = nr; fra = Date.now(); }
    await vent(3000);
  }
  si(`Google Play-tjenester: ${Date.now() - fra >= krav * 1000 ? 'i ro' : 'IKKE i ro'} etter ${Math.round((Date.now() - begynt) / 1000)} s, startet på nytt ${ganger} ganger`);
}
