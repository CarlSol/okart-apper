import Toybox.Attention;
import Toybox.Lang;

// Risting og pip. De samme mønstrene som på telefonen. Klokka har bare én styrke, så antall og lengde skiller dem.
module Varsel {
    enum {
        START = 0,
        POST = 1,
        MAAL = 2,
        FEIL = 3,
        FEIL_VEI = 4, // på veien tilbake
        RETT_VEI = 5,
        FRAMME = 6
    }

    const RIST = [[300], [250, 100, 250], [200, 80, 200, 80, 200, 80, 800], [600], [450, 150, 450, 150, 450, 150, 450], [150], [250, 120, 250, 120, 250]] as Array<Array<Number>>; // ms, annethvert på og av
    const PIP = [[1400, 500], [1900, 160, 2500, 300], [1500, 150, 1900, 150, 2300, 150, 3000, 700], [420, 450], [420, 300, 300, 300, 420, 300, 300, 300], [2500, 150], [1900, 160, 2500, 160, 3000, 400]] as Array<Array<Number>>; // hertz og ms

    //! Tenner også skjermen. Risting og pip kommer selv om den er dimmet eller av
    function gi(hva as Number) as Void {
        Prove.si("varsel " + hva);
        if (Attention has :vibrate) {
            var r = RIST[hva];
            var v = [] as Array<Attention.VibeProfile>;
            for (var i = 0; i < r.size(); i++) {
                v.add(new Attention.VibeProfile(i % 2 == 0 ? 100 : 0, r[i]));
            }
            Attention.vibrate(v);
        }
        if (Attention has :ToneProfile) {
            var p = PIP[hva];
            var t = [] as Array<Attention.ToneProfile>;
            for (var i = 0; i < p.size(); i += 2) {
                t.add(new Attention.ToneProfile(p[i], p[i + 1]));
            }
            Attention.playTone({:toneProfile => t});
        }
        try {
            Attention.backlight(true);
        } catch (e) {
            // klokka verner skjermen mot å stå på for lenge. Ristingen og pipet har alt kommet
        }
    }
}
