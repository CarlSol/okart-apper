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

module Prover {
    //! Et løp som er i gang, på en løype der løypeleggeren har satt disse feltene
    function iGang(felt as Dictionary) as Klokke {
        var d = loype();
        d["id"] = "provelop";
        var navn = felt.keys() as Array<String>;
        for (var i = 0; i < navn.size(); i++) {
            d[navn[i]] = felt[navn[i]];
        }
        Lager.legg(d, "billett");
        var l = new Postlop(new Pakke(d));
        l.begynn(0);
        var alt = [] as Array<Storage.ValueType>;
        alt.add("provelop");
        alt.add(Tid.epoke() - 60);
        alt.add(60000);
        alt.add(l.tilstand() as Storage.ValueType);
        alt.add(false);
        Storage.setValue("lop", alt as Storage.ValueType);
        Okt.av = true;
        var k = new Klokke(454, true);
        k.knapp(K_START); // «Løpet går videre»
        return k;
    }

    function rydd(k as Klokke) as Void {
        k.okt.kast();
        k.stans();
        k.kart.tom(); // klokka har bare tre tidtakere
        Lager.slett("provelop");
        Storage.deleteValue("lop");
        Lager.slettSpor();
    }

    function linjene(k as Klokke) as String {
        var ut = "";
        var l = k.valg as Array<Valg>;
        for (var i = 0; i < l.size(); i++) {
            ut += l[i].tekst + "|";
        }
        return ut;
    }
}

//! Løypeleggeren kan slå av hjelp, og løperen får vite det før start. Nødhjelpen er alltid der
(:test)
function sperrene(logg as Test.Logger) as Boolean {
    var felt = [{}, {"se" => 0}, {"her" => 0}, {"se" => 0, "her" => 0}, {"se" => 1, "her" => 1}] as Array<Dictionary>;
    var ok = true;
    for (var i = 0; i < felt.size(); i++) {
        var k = Prover.iGang(felt[i]);
        var se = i == 0 || i == 2 || i == 4;
        var her = i == 0 || i == 1 || i == 4;
        k.knapp(K_LANG);
        ok = ok && k.skjerm == (se ? S_SE : S_LOP);
        if (se) {
            k.knapp(K_TILBAKE);
        }
        k.knapp(K_START);
        var t = Prover.linjene(k);
        logg.debug(t + " " + k.sperret());
        ok = ok && (t.find("Se på kartet") != null) == se && (t.find("Her er jeg") != null) == her && t.find("Vis veien tilbake") != null && t.find("Avslutt") != null && (k.sperret().length() == 0) == (se && her);
        Prover.rydd(k);
    }
    return ok;
}

//! I «Se på kartet» finnes det ingen vei til å avslutte, og løpet går som før
(:test)
function seogflytt(logg as Test.Logger) as Boolean {
    var k = Prover.iGang({});
    k.knapp(K_LANG);
    var foer = k.utsnitt() as Utsnitt;
    k.knapp(K_OPP);
    var stor = k.utsnitt() as Utsnitt;
    var ok = k.skjerm == S_SE && stor.skala > foer.skala * 1.4 && stor.vinkel == foer.vinkel;
    k.knapp(K_START);
    k.knapp(K_NED); // ned: det som ligger lenger ned på skjermen
    var p = (k.utsnitt() as Utsnitt).punkt(stor.x, stor.y);
    ok = ok && Prover.rundtOmtrent(p[0], 227, 0.1) && p[1] < 100.0;
    k.dra(0, 200, 200);
    k.dra(1, 230, 180);
    k.dra(2, 240, 170);
    var q = (k.utsnitt() as Utsnitt).punkt(stor.x, stor.y);
    ok = ok && Prover.rundtOmtrent(q[0] - p[0], 40, 0.1) && Prover.rundtOmtrent(q[1] - p[1], -30, 0.1);
    for (var i = 0; i < 20; i++) {
        k.knapp(i % 3 == 0 ? K_START : (i % 3 == 1 ? K_OPP : K_NED));
        ok = ok && k.skjerm == S_SE && k.iGang();
    }
    k.knapp(K_TILBAKE);
    ok = ok && k.skjerm == S_LOP && k.iGang();
    Prover.rydd(k);
    return ok;
}

//! Sporet ligger på klokka når appen er lukket, og er borte etter et døgn
(:test)
function sporet(logg as Test.Logger) as Boolean {
    var p = new Pakke(Prover.loype());
    var f = new Fotspor(p);
    for (var i = 0; i < 700; i++) {
        f.gaatt(100.0 + (i / 50 % 2 == 0 ? i % 50 : 49 - i % 50) * 11.0, 100.0 + (i / 50) * 11.0, i * 4000);
        if (i == 300) {
            f.tatt(1);
            Lager.leggSpor(p.id, f);
        }
    }
    Lager.leggSpor(p.id, f);
    var g = Lager.hentSpor(p) as Fotspor;
    var ok = g.antall == f.antall && g.antall > 650 && g.px(400) == f.px(400) && g.py(690) == f.py(690) && Prover.rundtOmtrent(g.lengde, f.lengde, 0.1) && g.steder().size() == f.steder().size();
    var t = Storage.getValue("spor") as Array;
    t[1] = Tid.epoke() - 3600;
    Storage.setValue("spor", t as Storage.ValueType);
    Lager.ryddSpor();
    ok = ok && Lager.sporId() != null;
    t[1] = Tid.epoke() - 90000;
    Storage.setValue("spor", t as Storage.ValueType);
    Lager.ryddSpor();
    return ok && Lager.sporId() == null && Storage.getValue("spor:0") == null && Storage.getValue("spor:2") == null;
}

//! «Vis veien tilbake» fra start til slutt, med knappene, og uten nett
(:test)
function tilbake(logg as Test.Logger) as Boolean {
    Storage.deleteValue("veikart");
    var k = Prover.iGang({"se" => 0, "her" => 0});
    var f = k.fot as Fotspor;
    var x = (k.pakke as Pakke).x[0];
    var y = (k.pakke as Pakke).y[0];
    for (var i = 0; i < 60; i++) {
        f.gaatt(x + i * 3.0, y + 200.0, i * 1000);
    }
    k.knapp(K_START);
    var n = 0;
    while (!(k.valg as Array<Valg>)[k.nr].tekst.equals("Vis veien tilbake") && n < 9) {
        k.knapp(K_NED);
        n++;
    }
    k.knapp(K_START);
    logg.debug(Prover.linjene(k));
    var ok = k.skjerm == S_HVOR && Prover.linjene(k).equals("Til start|");
    k.knapp(K_START);
    ok = ok && k.skjerm == S_BEKREFT && !k.viserVei();
    k.knapp(K_START);
    ok = ok && k.skjerm == S_VEI && k.viserVei() && (k.lop as Postlop).vei.size() == 1;
    ok = ok && !k.veiKart && k.utsnitt() == null;
    k.knapp(K_START); // kartet, med løperen og sporet
    ok = ok && k.veiKart && true.equals(Storage.getValue("veikart")) && k.utsnitt() != null;
    var foer = (k.utsnitt() as Utsnitt).skala;
    k.knapp(K_OPP);
    ok = ok && (k.utsnitt() as Utsnitt).skala > foer;
    k.knapp(K_NED);
    k.knapp(K_TILBAKE); // valgene. Ingenting slutter uten å spørre
    ok = ok && k.skjerm == S_VEIVALG && k.viserVei();
    logg.debug(Prover.linjene(k));
    k.knapp(K_TILBAKE);
    ok = ok && k.skjerm == S_VEI;
    for (var i = 58; i >= 0 && f.maal >= 0; i--) {
        f.folg(x + i * 3.0, y + 200.0, 8.0, 100000 + i * -1000 + 58000);
    }
    ok = ok && !k.viserVei();
    k.videre();
    ok = ok && k.skjerm == S_LOP && k.iGang();
    f.finn(MOT_START); // bare retningen og luftlinja
    ok = ok && k.viserVei() && f.maal < 0 && f.luftlinje() > 150.0;
    k.videre();
    ok = ok && k.skjerm == S_VEI;
    f.slutt();
    Storage.deleteValue("veikart");
    Prover.rydd(k);
    return ok;
}

//! Klokka tar høyst åtte deler i en risting. Alle varslene er forskjellige, og riktig post er ferdig på tre sekunder, nesten uten pauser
(:test)
function varslene(logg as Test.Logger) as Boolean {
    var tone = Storage.getValue("tone");
    var rist = Storage.getValue("rist");
    Storage.deleteValue("tone");
    Storage.deleteValue("rist");
    Varsel._rolig = null;
    var ok = Varsel.TONER[Varsel.tone()] == 2500 && Varsel.postrist() == 0 && !Varsel.rolig();
    for (var valg = 0; valg < Varsel.POSTRIST.size(); valg++) {
        Varsel.settPostrist(valg);
        for (var i = 0; i < Varsel.RIST.size(); i++) {
            ok = ok && Varsel.monster(i).size() <= 8 && Varsel.monster(i).size() > 0;
            for (var j = 0; j < i; j++) {
                ok = ok && !Varsel.monster(i).toString().equals(Varsel.monster(j).toString());
            }
        }
        var m = Varsel.monster(Varsel.POST);
        var paa = 0;
        for (var i = 0; i < m.size(); i += 2) {
            paa += m[i];
        }
        ok = ok && paa * 100 / Varsel.lengde(m) >= 75 && Varsel.lengde(m) * Varsel.POSTBITER[valg] <= 3000 && Varsel.lengde(Varsel.PIP[Varsel.POST]) > 0;
    }
    Varsel.settTone(3); // den som har valgt selv, beholder valget
    Varsel._rolig = null;
    ok = ok && Varsel.tone() == 3 && Varsel.postrist() == Varsel.POSTRIST.size() - 1;
    Varsel.settRolig(true);
    ok = ok && Varsel.rolig() && Varsel.monster(Varsel.POST).size() == 3;
    Varsel.settRolig(false);
    Storage.setValue("tone", tone);
    Storage.setValue("rist", rist);
    Varsel._rolig = null;
    return ok;
}
