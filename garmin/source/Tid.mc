import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Tiden og adressen i den ekte appen. Prøveutgaven har sine egne i prove/Prove.mc.

(:ekte)
const TJENER = "https://omap.stromberg.no";

(:ekte)
module Tid {
    //! Millisekunder siden klokka ble slått på. Stilles aldri av GPS-en
    function ms() as Number {
        return System.getTimer();
    }

    //! Sekunder siden 1970. Går videre når appen er stoppet
    function epoke() as Number {
        return Time.now().value();
    }

    //! Så mange ms er det mellom hver gang appen ser etter om noe skal skje
    function steg() as Number {
        return 1000;
    }
}

(:ekte)
module Prove {
    function tikk(app as Klokke) as Void {
    }

    function si(tekst as String) as Void {
    }

    function tegnet(app as Klokke) as Void {
    }

    //! Garmins bildetjener når ikke en tjener på egen PC. Prøveutgaven har derfor rutene med seg
    function hentRute(k as Number, i as Number) as Boolean {
        return false;
    }

    //! En oppdiktet puls, for simulatoren har ingen. Bare i prøveutgaven
    function puls() as Number? {
        return null;
    }

    //! Skal alt tungt gjøres to ganger, for å se om klokka tåler det? Bare i prøveutgaven
    function dobbelt() as Boolean {
        return false;
    }

    //! Kommer posisjonen fra et oppdiktet spor? Bare i prøveutgaven
    function lopSelv() as Boolean {
        return false;
    }
}
