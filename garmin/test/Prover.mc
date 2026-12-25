import Toybox.Application;
import Toybox.Application.Storage;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Test;

// Enhetsprøvene. Kjøres i Garmins simulator med: node garmin/bygg.mjs fr965 --test --kjor
module Prover {
    function hent(id as ResourceId) as Dictionary {
        return Application.loadResource(id) as Dictionary;
    }

    //! Ett løp fra fasiten. Gir "" når hendelsene er de samme til samme tid
    function spill(l as Dictionary) as String {
        var d = l["d"] as Dictionary;
        if (Pakke.sjekk(d) != PAKKE_OK) {
            return "pakken";
        }
        var p = new Postlop(new Pakke(d));
        p.begynn(0);
        var t = l["t"] as Array;
        var trykk = l["k"] as Array<Array<Number>>;
        var svar = [] as Array;
        var neste = 0;
        for (var i = 0; i < t.size(); i += 4) {
            var ms = t[i] as Number;
            var x = t[i + 1].toFloat() / 10.0;
            var y = t[i + 2].toFloat() / 10.0;
            var feil = t[i + 3].toFloat();
            while (neste < trykk.size() && trykk[neste][0] <= ms) {
                var q = trykk[neste];
                neste++;
                if (q[1] == 1) {
                    p.hoppOver(q[2], q[0]);
                } else {
                    var h = p.knapp(q[2], q[0], [x, y, feil] as Array<Float>);
                    svar.add([q[0], h[0], h[1]]);
                }
            }
            var h = p.maaling(x, y, feil, ms);
            for (var k = 0; k < h.size(); k++) {
                svar.add([ms, h[k][0], h[k][1]]);
            }
        }
        return svar.toString().equals((l["s"] as Array).toString()) ? "" : svar.toString() + " skulle vært " + (l["s"] as Array).toString();
    }

    function del(logg as Test.Logger, fra as Number, til as Number) as Boolean {
        var ok = true;
        for (var i = fra; i < til && i < Fasit.LOP.size(); i++) {
            var s = spill(hent(Fasit.LOP[i]));
            if (s.length() > 0) {
                logg.error("løp " + i + ": " + s);
                ok = false;
            }
        }
        return ok;
    }

    function loype() as Dictionary {
        return hent(Rez.JsonData.loype);
    }

    function rundtOmtrent(a as Numeric, b as Numeric, grense as Float) as Boolean {
        return (a - b).toFloat().abs() <= grense;
    }
}

(:test)
function fasit000(logg as Test.Logger) as Boolean {
    return Prover.del(logg, 0, 25);
}

(:test)
function fasit025(logg as Test.Logger) as Boolean {
    return Prover.del(logg, 25, 50);
}

(:test)
function fasit050(logg as Test.Logger) as Boolean {
    return Prover.del(logg, 50, 75);
}

(:test)
function fasit075(logg as Test.Logger) as Boolean {
    return Prover.del(logg, 75, 100);
}

(:test)
function fasit100(logg as Test.Logger) as Boolean {
    logg.debug("fasiten har " + Fasit.LOP.size() + " løp");
    return Fasit.LOP.size() >= 130 && Prover.del(logg, 100, 500);
}

//! Utsnittene og rutene er de samme som siden regnet ut da den laget pakken
(:test)
function utsnittene(logg as Test.Logger) as Boolean {
    var d = Prover.loype();
    var alle = Application.loadResource(Rez.JsonData.utsnitt) as Array<Array>;
    var ok = true;
    for (var i = 0; i < alle.size(); i++) {
        var q = alle[i];
        var b = q[0] as Number;
        var v = q[1] == 0 ? Visning.strekk(d, q[2] as Number, b) : (q[1] == 1 ? Visning.posten(d, q[2] as Number, b) : Visning.hele(d, b));
        var likt = Prover.rundtOmtrent(v.x, q[3] as Numeric, 0.1) && Prover.rundtOmtrent(v.y, q[4] as Numeric, 0.1) && Prover.rundtOmtrent(v.vinkel, q[5] as Numeric, 0.0001) && Prover.rundtOmtrent(v.skala, q[6] as Numeric, 0.0001) && v.bilde == q[7];
        if (!likt || !Visning.synlige(d, v).toString().equals((q[8] as Array).toString())) {
            logg.error("nummer " + i + ": " + Visning.synlige(d, v) + " skulle vært " + q[8]);
            ok = false;
        }
    }
    return ok;
}

//! GPS blir til riktig plass, og «dårlig» GPS brukes aldri
(:test)
function plassen(logg as Test.Logger) as Boolean {
    var g = Prover.loype()["g"] as Array;
    var xy = Plass.sted(g, [(g[1] as Number) / 10000000.0d, (g[0] as Number) / 10000000.0d] as Array<Double>);
    return Prover.rundtOmtrent(xy[0], g[2] / 10.0, 0.01) && Prover.rundtOmtrent(xy[1], g[7] / 10.0, 0.01) && Plass.feil(Position.QUALITY_GOOD) == 8.0 && Plass.feil(Position.QUALITY_POOR) == 30.0 && Plass.feil(Position.QUALITY_LAST_KNOWN) == 30.0;
}

//! Fem løyper på klokka. Den sjette tar plassen til den eldste, og den samme sendt på nytt blir ikke til to
(:test)
function lageret(logg as Test.Logger) as Boolean {
    var for0 = Storage.getValue("loyper");
    Storage.deleteValue("loyper");
    var ok = true;
    for (var i = 0; i < 7; i++) {
        var d = Prover.loype();
        d["id"] = "prove" + (i == 6 ? 5 : i);
        d["navn"] = "nummer " + i;
        ok = ok && Lager.legg(d, "billett" + i);
        var h = Lager.hentet(d["id"] as String, d);
        h[1][13] = 1;
        ok = ok && Lager.sett("h:" + d["id"], h as Storage.ValueType, d["id"] as String) && Lager.hentet(d["id"] as String, d)[1][13] == 1;
    }
    var l = Lager.loyper();
    ok = ok && l.size() == 5 && l[0][1].equals("nummer 6") && l[0][3].equals("billett6") && l[4][0].equals("prove1") && Lager.loype("prove0") == null && Lager.loype("prove1") != null;
    logg.debug(l.toString());
    for (var i = 0; i < 7; i++) {
        Lager.slett("prove" + i);
    }
    ok = ok && Lager.loyper().size() == 0 && Lager.loype("prove5") == null && Storage.getValue("h:prove5") == null;
    Storage.setValue("loyper", for0);
    return ok;
}

//! Løpet fortsetter etter at appen har stoppet
(:test)
function omstart(logg as Test.Logger) as Boolean {
    var p = new Pakke(Prover.loype());
    var a = new Postlop(p);
    a.begynn(0);
    a.knapp(1, 60000, null);
    a.hoppOver(2, 90000);
    a.hjelp.add(95000);
    Storage.setValue("prove", a.tilstand() as Storage.ValueType);
    var b = new Postlop(p);
    b.fortsett(Storage.getValue("prove") as Array);
    Storage.deleteValue("prove");
    return b.iGang() && b.neste() == 3 && b.maate[1] == TATT_KNAPP && b.maate[2] == TATT_HOPPET && b.hjelp.size() == 1 && b.resultat().toString().equals(a.resultat().toString());
}

//! Løperen får vite hva hun skal gjøre når noe går galt
(:test)
function feilmeldinger(logg as Test.Logger) as Boolean {
    var telefon = Klokke.hvorfor(-104, null, "x");
    var nett = Klokke.hvorfor(-300, null, "x");
    return telefon.find("Garmin Connect") != null && nett.find("nett") != null && !telefon.equals(nett) && Klokke.hvorfor(404, {"feil" => "Fra tjeneren"}, "x").equals("Fra tjeneren") && Klokke.hvorfor(404, null, "Gammelt tall").equals("Gammelt tall") && Klokke.hvorfor(400, null, "x").find("Oppdater") != null && Klokke.hvorfor(429, null, "x").find("ti minutter") != null;
}
