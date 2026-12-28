import Toybox.Application.Storage;
import Toybox.Attention;
import Toybox.Lang;
import Toybox.System;

// Risting og pip. Mønstrene står i klartekst i felles/lyd/varsler.md, så alle appene kan ha de samme.
//
// Forerunner har bare én styrke på ristingen, så det er lengden og rytmen som skiller varslene. Et mønster kan ha åtte deler: fire støt med stille mellom.
// Motoren trenger tid på å komme opp i fart. Derfor er støtene for riktig post lange, og pausene så korte at den ikke rekker å stoppe. Feil post har lange pauser.
// Garmin sier ikke hva som kjennes sterkest eller høres best, så løperen kan prøve og velge selv.
module Varsel {
    enum {
        START = 0,
        POST = 1,
        MAAL = 2,
        FEIL = 3,
        FEIL_VEI = 4, // på veien tilbake
        RETT_VEI = 5,
        FRAMME = 6,
        GPS = 7
    }

    const TONER = [2000, 2500, 3000, 3500, 4000, 4500] as Array<Number>; // hertz
    const VANLIG = 1; // plassen i TONER når løperen ikke har valgt. Den de fleste likte best på en ekte klokke

    // Mønstrene for riktig post som løperen kan velge mellom. ms på og av, og de gjentas uten opphold. 0 av er ett langt støt: Garmin sier ikke hvor lang én del kan være
    const POSTRIST = [
        [800, 100, 800, 100, 800, 100, 800, 100],
        [1800, 0, 1800, 0],
        [1650, 150, 1650, 150],
        [350, 100, 350, 100, 350, 100, 350, 100]
    ] as Array<Array<Number>>;
    const POSTNAVN = ["lange støt", "uten stopp", "veldig lange støt", "raske støt"] as Array<String>;

    // ms, annethvert på og av
    const RIST = [
        [1000],
        [], // POSTRIST
        [600, 150, 600, 150, 600, 150, 2000],
        [500, 200, 500, 200, 500],
        [700, 200, 700, 200, 700, 200, 700],
        [400],
        [600, 200, 600, 200, 600],
        [300, 150, 300, 800, 300, 150, 300]
    ] as Array<Array<Number>>;
    // prosent av tonen løperen har valgt, og ms. Oppover er bra, og nedover er feil
    const PIP = [
        [100, 1000],
        [75, 150, 100, 350, 75, 150, 100, 350, 75, 150, 100, 350],
        [70, 200, 80, 200, 90, 200, 100, 900, 70, 200, 80, 200, 90, 200, 100, 900],
        [100, 700, 75, 900, 100, 700, 75, 900],
        [100, 400, 75, 400, 100, 400, 75, 400, 100, 400, 75, 400],
        [100, 300],
        [70, 250, 85, 250, 100, 700],
        [85, 150, 100, 150, 85, 150, 100, 150]
    ] as Array<Array<Number>>;
    const RIST_ROLIG = [[300], [250, 100, 250], [200, 80, 200, 80, 200, 80, 800], [600], [450, 150, 450, 150, 450], [150], [250, 120, 250, 120, 250], [200, 100, 200]] as Array<Array<Number>>;
    const PIP_ROLIG = [[100, 300], [75, 100, 100, 150], [75, 100, 90, 100, 100, 400], [75, 400], [75, 200, 75, 200], [100, 100], [75, 100, 100, 300], [85, 100, 85, 100]] as Array<Array<Number>>;

    const FEIL_HVER = 3600; // ms fra feil post begynner til den begynner igjen: tre støt, og så nesten to sekunder stille
    const LENGE = 9500; // ingen ny runde begynner etter så mange ms. Da er det slutt etter rundt ti sekunder

    var _rolig as Boolean? = null;
    var _tone as Number = VANLIG;
    var _rist as Number = 0; // plassen i POSTRIST

    function les() as Void {
        if (_rolig == null) {
            _rolig = true.equals(Storage.getValue("rolig"));
            var t = Storage.getValue("tone");
            _tone = t instanceof Number && t >= 0 && t < TONER.size() ? t : VANLIG;
            t = Storage.getValue("rist");
            _rist = t instanceof Number && t >= 0 && t < POSTRIST.size() ? t : 0;
        }
    }

    function rolig() as Boolean {
        les();
        return _rolig as Boolean;
    }

    function settRolig(paa as Boolean) as Void {
        _rolig = paa;
        Storage.setValue("rolig", paa);
    }

    function tone() as Number {
        les();
        return _tone;
    }

    function settTone(nr as Number) as Void {
        les();
        _tone = nr;
        Storage.setValue("tone", nr);
    }

    function postrist() as Number {
        les();
        return _rist;
    }

    function settPostrist(nr as Number) as Void {
        les();
        _rist = nr;
        Storage.setValue("rist", nr);
    }

    //! Ristingen for et varsel, slik løperen har valgt den
    function monster(hva as Number) as Array<Number> {
        if (rolig()) {
            return RIST_ROLIG[hva];
        }
        return hva == POST ? POSTRIST[postrist()] : RIST[hva];
    }

    function lengde(m as Array<Number>) as Number {
        var ms = 0;
        for (var i = 0; i < m.size(); i++) {
            ms += m[i];
        }
        return ms;
    }

    //! ms til varselet skal begynne igjen, eller 0 når det bare kommer én gang. Riktig post går videre med en gang den er ferdig
    function hver(hva as Number) as Number {
        if (rolig()) {
            return 0;
        }
        return hva == POST ? lengde(monster(POST)) : (hva == FEIL ? FEIL_HVER : 0);
    }

    //! Slutter å riste. Garmin sier ikke om et nytt mønster tar over for det som går. Må det vente, slutter ristingen når runden er ferdig
    function stans() as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(0, 50)] as Array<Attention.VibeProfile>);
        }
    }

    //! Tenner også skjermen. Risting og pip kommer selv om den er dimmet eller av. Klokka spiller dem mens appen går videre, så GPS-en venter aldri
    function gi(hva as Number) as Void {
        Prove.si("varsel " + hva);
        var r = rolig();
        rist(monster(hva));
        pip((r ? PIP_ROLIG : PIP)[hva], TONER[tone()]);
        try {
            Attention.backlight(true);
        } catch (e) {
            // klokka verner skjermen mot å stå på for lenge. Ristingen og pipet har alt kommet
        }
    }

    function rist(m as Array<Number>) as Void {
        if (Attention has :vibrate) {
            var v = [] as Array<Attention.VibeProfile>;
            for (var i = 0; i < m.size(); i++) {
                if (m[i] > 0) {
                    v.add(new Attention.VibeProfile(i % 2 == 0 ? 100 : 0, m[i]));
                }
            }
            Attention.vibrate(v);
        }
    }

    function pip(m as Array<Number>, hertz as Number) as Void {
        if (Attention has :ToneProfile) {
            var t = [] as Array<Attention.ToneProfile>;
            for (var i = 0; i < m.size(); i += 2) {
                t.add(new Attention.ToneProfile(hertz * m[i] / 100, m[i + 1]));
            }
            Attention.playTone({:toneProfile => t});
        }
    }

    //! Bare tonen, så løperen kan høre hvilken som er sterkest. Et drygt sekund, med et lite hakk i
    function prov(nr as Number) as Void {
        pip([100, 600, 100, 600] as Array<Number>, TONER[nr]);
    }

    //! Det klokka har slått av, og som ingen app kan slå på igjen. "" når alt er i orden
    function stille() as String {
        var s = System.getDeviceSettings();
        if (s has :doNotDisturb && s.doNotDisturb) {
            return "«Ikke forstyrr» er på. Slå det av, ellers kan klokka være stille.";
        }
        if (!s.vibrateOn && !s.tonesOn) {
            return "Lyd og vibrasjon er av på klokka. Slå dem på.";
        }
        if (!s.vibrateOn) {
            return "Vibrasjon er av på klokka. Slå den på.";
        }
        return s.tonesOn ? "" : "Lyden er av på klokka. Slå den på.";
    }
}
