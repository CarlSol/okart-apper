import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.UserProfile;
import Toybox.WatchUi;

const HVIT = 0xFFFFFF;
const SVART = 0x000000;
const SVAK = 0xAAAAAA;
const LYS = 0xFF55FF;
const GRONN = 0x55FF55;
const GUL = 0xFFAA00;
const ROD = 0xFF5555;
const BLAA = 0x0055FF;
const LILLA = 0xAA00AA;
const GRAA = 0x555555;
const SONER = [0xAAAAAA, 0x55AAFF, 0x55FF55, 0xFFAA00, 0xFF5555] as Array<Number>; // pulssone 1 til 5, i farger alle skjermene har
const STRIPE = 0xFF0000; // veien tilbake. Det finnes ikke noe rødt på kartet

// Tegner det Klokke sier skjermen skal vise.
class Skjerm extends WatchUi.View {
    private var _app as Klokke;
    private var _b as Number; // bredden, og høyden. Alle klokkene er runde
    private var _dc as Graphics.Dc? = null;
    private var _biter as Array<Float>? = null; // strekene i oversikten: [x0, y0, x1, y1, …]
    private var _biterI as Utsnitt? = null; // utsnittet de gjelder
    private var _biterUten as Number = 0; // strekket løperen er på, er ikke med

    function initialize(app as Klokke) {
        View.initialize();
        _app = app;
        _b = app.bredde;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        _dc = dc;
        dc.setAntiAlias(true);
        dc.setColor(HVIT, SVART);
        dc.clear();
        var a = _app;
        var s = a.skjerm;
        var d = a.d;
        if (a.valg != null) {
            liste(s == S_MENY ? "O-kart" : (s == S_VALG ? "Løpet går" : (s == S_HVILKEN ? "Hvilken post?" : (s == S_HVOR || s == S_FINN ? "Hvor vil du?" : (s == S_VEIER ? "Hvilken vei?" : (s == S_VEIVALG ? "Veien" : (s == S_INNST ? "Innstillinger" : (s == S_PROV ? "Prøv lydene" : (s == S_PROVRIST ? "Prøv ristingen" : (s == S_KJENN ? "Kjenn varslene" : (s == S_SIDER ? "Sider under løpet" : "Ferdig")))))))))), a.valg as Array<Valg>, a.nr);
        } else if (s == S_VENTER) {
            tekst("", "", "Henter et tall …", "");
        } else if (s == S_STOPP) {
            tekst("", "", a.tekst, a.kanProveIgjen() ? "Start: Nytt tall" : "Start: Tilbake");
        } else if (s == S_TALL) {
            var igjen = a.tallUt - Tid.ms();
            tallet(a.tall, a.borte ? "Får ikke kontakt. Prøver igjen." : "Gjelder i " + Regning.klokke(igjen));
        } else if (s == S_FAATT) {
            var q = d as Dictionary;
            var km = q["km"];
            tekst("", q["navn"] as String, (q["kart"] as String) + ". " + Klokke.poster(a.antallPoster()) + (km == null ? "" : ", " + komma(km as Numeric) + "~km") + ".", a.antallRuter > 0 ? "Start: Hent kartet" : "Start: Bruk løypa");
        } else if (s == S_HENTER) {
            if (a.kartStopp.length() > 0) {
                tekst("", "", a.kartStopp, a.kartBorte ? "Start: Nytt tall" : "Start: Prøv igjen");
            } else {
                framdrift(a.antallHentet, a.antallRuter);
                tekst(kreditering(d as Dictionary), "Henter kartet", a.antallHentet + " av " + a.antallRuter, a.kanStarte() ? "Start: Gå videre" : "");
            }
        } else if (s == S_SEDEG) {
            seDegFor(d as Dictionary);
        } else if (s == S_KLAR) {
            klar(d as Dictionary);
        } else if (s == S_TATT) {
            var p = a.pakke as Pakke;
            var n = (a.lop as Postlop).neste();
            flate(GRONN, "Post", (p.rekke ? a.post : p.kode[a.post]).toString(), Regning.klokke(a.strekktid), n == INGEN_POST ? a.tatte() + " av " + a.antallPoster() : (p.slag[n] == SLAG_MAAL ? "Løp til mål" : "Neste: " + Skrift.rent(a.postnavn(n))));
        } else if (s == S_FEILPOST) {
            var p = a.pakke as Pakke;
            flate(GUL, "Feil post", p.slag[a.post] == SLAG_MAAL ? "Mål" : p.kode[a.post].toString(), "Du skal til " + Skrift.rent(a.postnavn((a.lop as Postlop).neste())), "");
        } else if (s == S_VIDERE) {
            tekst("", "Løpet går videre", "Appen hadde stoppet. Postene du har tatt, er her fortsatt.", "Start: Til kartet");
        } else if (s == S_BEKREFT) {
            tekst("", a.sporsmaal, a.tekst, "Start: Ja");
            ett("Back: Nei", _b * 0.935, _b * 0.055, SVAK, false);
        } else if (s == S_RESULTAT) {
            resultat();
        } else if (s == S_LAGRET) {
            tekst("", "Lagret", "Turen ligger i Garmin Connect, med én runde per post.", "Start: Ferdig");
        } else if (s == S_HER && a.her == null) {
            tekst("", "", "Klokka vet ikke hvor du er nå. Gå ut i det fri, og vent litt.", "Start: Tilbake");
        } else if (s == S_SPILLER) {
            flate(HVIT, a.spillRist ? "Risting" : "Lyd", (a.spiller + 1).toString(), a.spillRist ? Varsel.POSTNAVN[a.spiller] : Varsel.TONER[a.spiller] + " hertz", a.spillRist ? "Hvilken er sterkest?" : "Hvilken er høyest?");
        } else if (s == S_FRAMME) {
            var f = a.fot as Fotspor;
            flate(GRONN, "Framme", f.mot == MOT_START ? "Start" : (f.mot == MOT_LOYPA ? "Løypa" : (a.pakke as Pakke).slag[f.mot] == SLAG_MAAL ? "Mål" : (a.pakke as Pakke).rekke ? f.mot.toString() : (a.pakke as Pakke).kode[f.mot].toString()), f.mot == MOT_LOYPA ? "Du er på streken" : "Se på kartet", f.mot == MOT_LOYPA && f.loypa.size() > 0 ? a.vedStrekk(f.loypa[0]) : "");
        } else if (s == S_LETER) {
            tekst("", "Finner veien …", "Den korteste på stiene.", "");
        } else if (s == S_VEI && !a.veiKart) {
            pila();
        } else if (s == S_LOP && a.visning == V_TALL) {
            tallene();
        } else if (s == S_LOP && a.visning > V_TALL) {
            tidene(a.visning);
        } else {
            kartet();
            if (Prove.dobbelt()) { // prøven: også dobbelt så mye arbeid skal gå bra
                _biter = null;
                kartet();
            }
        }
        _dc = null;
        Prove.tegnet(a);
        if (s == S_LETER) {
            a.letVidere();
        }
    }

    private function dc() as Graphics.Dc {
        return _dc as Graphics.Dc;
    }

    private function kreditering(d as Dictionary) as String {
        var om = d["om"] as Array;
        var t = om.size() > 0 ? om[0] as String : "";
        return t.length() > 0 && t.substring(t.length() - 1, t.length()).equals(".") ? t.substring(0, t.length() - 1) as String : t;
    }

    private function komma(v as Numeric) as String {
        var n = (v * 10.0 + 0.5).toNumber();
        return n / 10 + "," + n % 10;
    }

    // ---------- tekst ----------
    private function skriv(t as String, x as Numeric, y as Numeric, f as Graphics.FontType, farge as Number, just as Number) as Void {
        dc().setColor(farge, Graphics.COLOR_TRANSPARENT);
        dc().drawText(x, y, f, t, just | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    //! Én linje på midten, så stor som det er plass til i den høyden, men aldri større enn s
    private function ett(t as String, y as Numeric, s as Float, farge as Number, tykk as Boolean) as Void {
        var f = Skrift.storeTall(dc(), t, s, Skrift.smalest(_b, y - s * 0.4, y + s * 0.4));
        if (f != null) {
            skriv(t, _b / 2, y, f, farge, Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }
        f = Skrift.font(s, tykk);
        for (var i = 0; i < 4; i++) {
            var w = dc().getTextWidthInPixels(t, f);
            var plass = Skrift.smalest(_b, y - s * 0.4, y + s * 0.4);
            if (w <= plass || s < 10.0) {
                break;
            }
            s *= Visning.minst(0.95, plass / w);
            f = Skrift.font(s, tykk);
        }
        var bred = Skrift.smalest(_b, y - s * 0.4, y + s * 0.4) + _b * 0.04;
        while (Skrift._faste && t.length() > 4 && dc().getTextWidthInPixels(t, f) > bred) { // skriften kan ikke bli mindre
            t = t.substring(0, t.length() - 2) + "…";
        }
        skriv(t, _b / 2, y, f, farge, Graphics.TEXT_JUSTIFY_CENTER);
    }

    //! Buen ved Start-knappen: her er det noe å trykke på
    private function bue() as Void {
        var w = Math.ceil(_b * 0.016).toNumber();
        dc().setColor(HVIT, Graphics.COLOR_TRANSPARENT);
        dc().setPenWidth(w);
        dc().drawArc(_b / 2, _b / 2, _b / 2 - w, Graphics.ARC_COUNTER_CLOCKWISE, 22, 38);
        dc().setPenWidth(1);
    }

    private function start(t as String, y as Float) as Void {
        if (t.length() > 0) {
            bue();
            ett(t, _b * y, _b * 0.068, LYS, true);
        }
    }

    //! Inntil tre tekster under hverandre, midt på skjermen. Skriften krymper til alt får plass
    private function tekst(topp as String, stor as String, mer as String, knapp as String) as Void {
        var b = _b;
        var tekster = [topp, stor, mer];
        var opp = b * 0.1;
        var ned = b * (knapp.length() > 0 ? 0.77 : 0.9);
        for (var k = 1.0; k > 0.45; k *= 0.93) {
            var str = [b * 0.07 * k, b * (stor.length() > 12 ? 0.105 : 0.13) * k, b * 0.078 * k];
            var rader = [];
            var sum = 0.0;
            for (var i = 0; i < 3; i++) {
                var l = Skrift.linjer(dc(), tekster[i] as String, Skrift.font(str[i], i == 1), b * 0.8);
                rader.add(l);
                sum += l.size() * str[i] * 1.2 + (l.size() > 0 && i < 2 ? b * 0.022 : 0);
            }
            var ok = sum <= ned - opp;
            for (var runde = ok || k < 0.5 ? 0 : 2; runde < 2; runde++) { // først ser vi om alt får plass, så skriver vi
                var y = opp + (ned - opp - sum) / 2;
                for (var i = 0; i < 3; i++) {
                    var l = rader[i] as Array<String>;
                    var f = Skrift.font(str[i], i == 1);
                    for (var j = 0; j < l.size(); j++) {
                        if (runde == 1) {
                            skriv(l[j], b / 2, y + str[i] * 0.6, f, i == 0 ? SVAK : HVIT, Graphics.TEXT_JUSTIFY_CENTER);
                        } else if (dc().getTextWidthInPixels(l[j], f) > Skrift.smalest(b, y + str[i] * 0.15, y + str[i] * 1.05)) {
                            ok = false;
                        }
                        y += str[i] * 1.2;
                    }
                    y += l.size() > 0 ? b * 0.022 : 0;
                }
                if (!ok && k >= 0.5) {
                    break;
                }
            }
            if (ok) {
                break;
            }
        }
        start(knapp, 0.86);
    }

    //! De fire sifrene løperen skriver på telefonen
    private function tallet(t as String, under as String) as Void {
        var b = _b;
        ett("Skriv tallet på", b * 0.2, b * 0.075, HVIT, false);
        ett("løypesiden på telefonen", b * 0.29, b * 0.075, HVIT, false);
        ett(t, b * 0.52, b * 0.34, HVIT, true);
        ett(under, b * 0.76, b * 0.075, _app.borte ? GUL : HVIT, false);
    }

    private function framdrift(del as Number, av as Number) as Void {
        var w = (_b * 0.025).toNumber();
        var r = _b / 2 - w;
        dc().setPenWidth(w);
        dc().setColor(GRAA, Graphics.COLOR_TRANSPARENT);
        dc().drawCircle(_b / 2, _b / 2, r);
        var g = av > 0 ? 360 * del / av : 0;
        if (g > 0) {
            dc().setColor(GRONN, Graphics.COLOR_TRANSPARENT);
            if (g >= 360) {
                dc().drawCircle(_b / 2, _b / 2, r);
            } else {
                dc().drawArc(_b / 2, _b / 2, r, Graphics.ARC_CLOCKWISE, 270, (270 - g + 360) % 360);
            }
        }
        dc().setPenWidth(1);
    }

    //! Den valgte linjen, den over og de to under
    private function liste(tittel as String, l as Array<Valg>, nr as Number) as Void {
        var b = _b;
        var hoy = b * 0.17;
        ett(tittel, b * 0.12, b * 0.07, SVAK, false);
        for (var i = nr - 1; i <= nr + 2; i++) {
            if (i < 0 || i >= l.size()) {
                continue;
            }
            var her = i == nr;
            var y = b * 0.42 + (i - nr) * hoy * (i > nr ? 1.12 : 1.05);
            if (y > b * 0.92) {
                continue;
            }
            if (her) {
                dc().setColor(LILLA, Graphics.COLOR_TRANSPARENT);
                dc().fillRoundedRectangle(b * 0.05, y - hoy * 0.55, b * 0.9, hoy * 1.1, hoy * 0.3);
            }
            if (l[i].under.length() > 0) {
                ett(Skrift.rent(l[i].tekst), y - hoy * 0.18, b * (her ? 0.085 : 0.07), HVIT, true);
                ett(l[i].under, y + hoy * 0.28, b * 0.052, her ? HVIT : SVAK, false);
            } else {
                ett(l[i].tekst, y, b * (her ? 0.09 : 0.075), her ? HVIT : SVAK, her);
            }
        }
        piler(nr, l.size() - 1);
        bue();
    }

    //! Er det mer over eller under? Pilene står ved knappene opp og ned
    private function piler(naa as Number, maks as Number) as Void {
        var b = _b;
        dc().setColor(HVIT, Graphics.COLOR_TRANSPARENT);
        if (naa > 0) {
            dc().fillPolygon([[b * 0.02, b * 0.47], [b * 0.07, b * 0.47], [b * 0.045, b * 0.43]]);
        }
        if (naa < maks) {
            dc().fillPolygon([[b * 0.02, b * 0.53], [b * 0.07, b * 0.53], [b * 0.045, b * 0.57]]);
        }
    }

    //! Det som må leses før start: farene, hvem som har laget kartet, og hvor kartdataene kommer fra
    private function seDegFor(d as Dictionary) as Void {
        var b = _b;
        var f = Skrift.font(b * 0.066, false);
        var alle = [] as Array<String>;
        var a = [d["pass"]];
        var knekk = Knekk.hvilke(d);
        if (knekk.length() > 0) {
            a.add(knekk);
        }
        if (_app.sperret().length() > 0) {
            a.add(_app.sperret());
        }
        a.addAll(d["om"] as Array);
        for (var i = 0; i < a.size(); i++) {
            if (i > 0) {
                alle.add("");
            }
            alle.addAll(Skrift.linjer(dc(), a[i] as String, f, b * 0.75));
        }
        var lh = b * 0.066 * 1.28;
        var side = (b * 0.6 / lh).toNumber();
        var steg = side - 1;
        var maks = alle.size() <= side ? 0 : (alle.size() - side + steg - 1) / steg;
        _app.rullMaks = maks;
        var fra = _app.rull * steg;
        if (fra > alle.size() - side) {
            fra = alle.size() - side;
        }
        if (fra < 0) {
            fra = 0;
        }
        dc().setColor(GUL, Graphics.COLOR_TRANSPARENT);
        dc().fillRectangle(0, 0, b, b * 0.155);
        ett("Se deg for", b * 0.09, b * 0.085, SVART, true);
        for (var i = 0; i < side && fra + i < alle.size(); i++) {
            skriv(alle[fra + i], b / 2, b * 0.19 + (i + 0.5) * lh, f, HVIT, Graphics.TEXT_JUSTIFY_CENTER);
        }
        piler(_app.rull, maks);
        start(Skrift._faste ? "Start: Har lest" : "Start: Jeg har lest det", 0.87);
    }

    private function klar(d as Dictionary) as Void {
        var a = _app;
        var b = _b;
        var p = a.pakke as Pakke;
        var s = a.fersk();
        var god = s != null && s[2] <= 12.0;
        var status = s == null ? "Finner GPS …" : (god ? "GPS: god" : "GPS: brukbar");
        ett(d["navn"] as String, b * 0.13, b * 0.075, SVAK, false);
        ett(status, b * 0.27, b * 0.12, s == null ? ROD : (god ? GRONN : GUL), true);
        var hva = s == null ? "Stå stille ute, uten tak over deg." : (Regning.avstand(s[0], s[1], p.x[0], p.y[0]) > 40.0 + 1.6 * s[2] ? "Gå til start." : "Du er ved start.");
        var stille = Varsel.stille(); // ingen app kan slå på det som er slått av i klokka
        avsnitt(stille.length() > 0 ? stille : hva, b * 0.455, b * (stille.length() > 0 ? 0.068 : 0.074), stille.length() > 0 ? GUL : HVIT);
        ett(a.mangler() > 0 ? (a.kartStopp.length() > 0 ? "Kartet mangler noe" : "Kartet: " + a.antallHentet + " av " + a.antallRuter) : (d["synfart"] == 1 ? "" : "Ikke synfart"), b * 0.63, b * 0.066, GUL, true);
        if (Skrift._faste) { // den minste skriften er for bred til én linje, og krediteringen skal aldri kuttes
            avsnitt(kreditering(d), b * 0.735, b * 0.06, SVAK);
        } else {
            ett(kreditering(d), b * 0.735, b * 0.052, SVAK, false);
        }
        start(s == null ? "" : "Start: Løp", 0.86);
    }

    //! Tekst på én eller to linjer rundt høyden y
    private function avsnitt(t as String, y as Float, s as Float, farge as Number) as Void {
        var f = Skrift.font(s, false);
        var l = Skrift.linjer(dc(), t, f, _b * 0.86);
        for (var i = 0; i < l.size(); i++) {
            skriv(l[i], _b / 2, y + (i - (l.size() - 1) / 2.0) * s * 1.2, f, farge, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    // ---------- under løpet ----------
    //! Hele skjermen i én farge. Den skal kunne leses i fart, med ett blikk
    private function flate(farge as Number, topp as String, stor as String, t as String, under as String) as Void {
        var b = _b;
        var to = under.length() > 0;
        dc().setColor(farge, farge);
        dc().clear();
        ett(topp, b * 0.17, b * 0.11, SVART, true);
        ett(stor, b * (to ? 0.4 : 0.45), b * 0.36, SVART, true);
        ett(t, b * (to ? 0.67 : 0.72), b * (to ? 0.15 : 0.095), SVART, true);
        ett(under, b * 0.84, b * 0.08, SVART, true);
    }

    //! Nederst på kartet: den løperen skal til
    private function neste() as String {
        var p = _app.pakke as Pakke;
        var n = (_app.lop as Postlop).neste();
        if (n == INGEN_POST) {
            return _app.tatte() + " av " + _app.antallPoster();
        }
        return p.slag[n] == SLAG_MAAL ? "Til mål" : (p.rekke ? n + " · kode " + p.kode[n] : p.kode[n].toString());
    }

    private function tallene() as Void {
        var a = _app;
        var b = _b;
        var l = a.lop as Postlop;
        var n = l.neste();
        var sist = 0;
        for (var i = 0; i < l.tid.size(); i++) {
            if (l.tatt(i) && l.tid[i] > sist) {
                sist = l.tid[i];
            }
        }
        ett(a.tatte() + " av " + Skrift.rent(Klokke.poster(a.antallPoster())), b * 0.1, b * 0.06, SVAK, false);
        ett(Regning.klokke(a.naa()), b * 0.26, b * 0.23, HVIT, true);
        ett(neste(), b * 0.46, b * 0.115, LYS, true);
        if (n != INGEN_POST) {
            avsnitt(a.beskrivelse(n), b * 0.62, b * 0.07, HVIT);
        }
        if (a.gpsBorte) {
            ett("Dårlig GPS", b * 0.81, b * 0.075, GUL, true);
        } else {
            ett((a.fri() ? "Siden sist: " : "Strekket: ") + Regning.klokke(a.naa() - sist), b * 0.81, b * 0.075, HVIT, false);
        }
    }

    //! «7:40», eller en strek når vi ikke vet, eller når løperen nesten står stille
    private function per(ms as Number) as String {
        return ms < 0 || ms > 1800000 ? "–" : Regning.klokke(ms);
    }

    private function heltall(v as Numeric?) as String {
        return v == null ? "–" : v.format("%.0f");
    }

    //! Det korte ordet på klokker der den minste skriften er bred
    private function ord(langt as String, kort as String) as String {
        return Skrift._faste ? kort : langt;
    }

    //! «2.14» blir «2,14»
    private function medKomma(t as String) as String {
        var i = t.find(".");
        return i == null ? t : t.substring(0, i) + "," + t.substring(i + 1, t.length());
    }

    //! Et lite ord og et stort tall under, med midten i x. Tallet krymper til det får plass
    private function rute(navn as String, tall as String, x as Float, y as Float, s as Float, bred as Float, farge as Number) as Void {
        var f = Skrift.font(_b * 0.05, false);
        skriv(navn, _b * x, _b * y, f, SVAK, Graphics.TEXT_JUSTIFY_CENTER);
        var h = _b * s;
        var stor = Skrift.storeTall(dc(), tall, h, _b * bred);
        for (var i = 0; stor == null && i < 8; i++) {
            var g = Skrift.font(h, true);
            if (i == 7 || dc().getTextWidthInPixels(tall, g) <= _b * bred) {
                stor = g;
            }
            h *= 0.9;
        }
        skriv(tall, _b * x, _b * (y + 0.03 + s * 0.48), stor as Graphics.FontType, farge, Graphics.TEXT_JUSTIFY_CENTER);
    }

    //! Pulssonene som en bue øverst. Sonen løperen er i, er bredere og har en spiss, så den kan leses uten farger
    private function pulsbue(sone as Array<Numeric>) as Void {
        var m = _b / 2.0;
        for (var i = 0; i < 5; i++) {
            var w = _b * (i == sone[0] ? 0.04 : 0.018);
            dc().setPenWidth(w);
            dc().setColor(SONER[i], Graphics.COLOR_TRANSPARENT);
            var fra = 155 - i * 26;
            dc().drawArc(m, m, m - w / 2.0 - 1, Graphics.ARC_CLOCKWISE, fra - 1, fra - 25);
        }
        dc().setPenWidth(1);
        var a = Math.toRadians(-155.0 + (sone[0] + sone[1]) * 26.0);
        var r = _b * 0.448;
        var w = _b * 0.027;
        var p = [] as Array<Graphics.Point2D>;
        for (var i = 0; i < 3; i++) {
            var v = a + (i == 0 ? 0.0 : (i == 1 ? 2.3 : -2.3));
            p.add([m + r * Math.cos(a) + w * Math.cos(v), m + r * Math.sin(a) + w * Math.sin(v)] as Graphics.Point2D);
        }
        dc().setColor(HVIT, Graphics.COLOR_TRANSPARENT);
        dc().fillPolygon(p);
    }

    //! Fem tall på én gang, som når klokka tar en vanlig løpetur: ett stort øverst, og to og to under
    private function tidene(side as Number) as Void {
        var a = _app;
        var b = _b;
        var l = a.lop as Postlop;
        var p = a.pakke as Pakke;
        var naa = a.naa();
        var f = a.fot;
        var meter = f == null ? 0.0 : f.lopt;
        var info = Activity.getActivityInfo();
        var n = l.neste();
        dc().setColor(GRAA, Graphics.COLOR_TRANSPARENT);
        dc().setPenWidth(b > 300 ? 2 : 1);
        dc().drawLine(b * 0.08, b * 0.4, b * 0.92, b * 0.4);
        dc().drawLine(b * 0.08, b * 0.655, b * 0.92, b * 0.655);
        dc().drawLine(b * 0.5, b * 0.4, b * 0.5, b * 0.885);
        dc().setPenWidth(1);
        var topp = "TID";
        var stort = Regning.klokke(naa);
        if (side == V_LOPET) {
            var slag = info == null || Prove.puls() != null ? Prove.puls() : info.currentHeartRate;
            var sone = slag == null ? null : Tider.sone(slag, UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_RUNNING));
            if (sone != null) {
                pulsbue(sone);
            }
            rute("KM", medKomma((meter / 1000.0).format("%.2f")), 0.285, 0.445, 0.17, 0.38, HVIT);
            rute("MIN/KM", per(a.snittNaa()), 0.715, 0.445, 0.17, 0.38, HVIT);
            rute(sone == null ? "PULS" : ord("PULS, SONE ", "SONE ") + (sone[0].toNumber() + 1), heltall(slag), 0.33, 0.7, 0.14, 0.28, sone == null ? HVIT : SONER[sone[0].toNumber()]);
            var navn = "POST";
            var tall = n + "/" + a.antallPoster();
            if (n == INGEN_POST) {
                navn = "POSTER";
                tall = a.tatte() + "/" + a.antallPoster();
            } else {
                var maal = p.slag[n] == SLAG_MAAL;
                navn = maal ? "MÅL" : "POST " + n;
                if (maal) {
                    tall = "–";
                }
                if (p.seMeg) { // løypelageren har lov til å slå av alt som røper hvor løperen er
                    var s = a.fersk();
                    var m = s == null ? -1.0 : Regning.avstand(s[0], s[1], p.x[n], p.y[n]);
                    navn += m < 1000.0 ? ", M" : ", KM";
                    tall = m < 0.0 ? "–" : (m < 1000.0 ? ((m + 5.0) / 10.0).toNumber() * 10 + "" : (m / 1000.0).format("%.1f"));
                } else if (!maal) {
                    navn = "POST";
                }
            }
            rute(navn, medKomma(tall), 0.67, 0.7, 0.14, 0.28, LYS);
        } else if (side == V_STREKKET) {
            var s = a.strekkene;
            topp = n == INGEN_POST ? "SIDEN SIST" : ord("STREKKET TIL ", "TIL ") + (p.slag[n] == SLAG_MAAL ? "MÅL" : "POST " + n);
            stort = Regning.klokke(Tider.strekktid(l, naa));
            rute("FORRIGE", s.size() == 0 ? "–" : Regning.klokke(s[s.size() - 1][1] as Number), 0.285, 0.445, 0.17, 0.38, HVIT);
            var anslag = Tider.antatt(p, l, naa); // tidligst når to poster er tatt
            rute(ord("ANSLÅTT MÅLTID", "CA. I MÅL"), anslag < 0 ? "–" : Tider.minutter(anslag) + " min", 0.715, 0.445, 0.17, 0.36, HVIT);
            rute("MIN/KM", per(Tider.snitt(Tider.strekktid(l, naa), meter - a.strekkMeter)), 0.33, 0.7, 0.14, 0.28, HVIT);
            rute(ord("STREKK IGJEN", "IGJEN"), (Tider.igjen(p, l) + (p.slag[p.slag.size() - 1] == SLAG_MAAL ? 1 : 0)).toString(), 0.67, 0.7, 0.14, 0.28, LYS);
        } else {
            var kl = System.getClockTime();
            topp = "KLOKKA";
            stort = kl.hour + ":" + kl.min.format("%02d");
            rute("BATTERI, %", heltall(System.getSystemStats().battery), 0.285, 0.445, 0.17, 0.38, HVIT);
            rute("STIGNING, M", heltall(info == null ? null : info.totalAscent), 0.715, 0.445, 0.17, 0.38, HVIT);
            rute(ord("HØYDE, M", "HØYDE"), heltall(info == null ? null : info.altitude), 0.33, 0.7, 0.14, 0.28, HVIT);
            rute(ord("SNITTPULS", "SNITT"), heltall(info == null ? null : info.averageHeartRate), 0.67, 0.7, 0.14, 0.28, HVIT);
        }
        ett(topp, b * 0.13, b * 0.055, SVAK, false);
        ett(stort, b * 0.265, b * 0.25, HVIT, true);
        if (a.gpsBorte) {
            dc().setColor(GUL, GUL);
            dc().fillRectangle(0, b * 0.925, b, b * 0.075);
            ett("Dårlig GPS", b * 0.957, b * 0.05, SVART, true);
        }
    }

    private function resultat() as Void {
        var a = _app;
        var b = _b;
        var l = a.lop as Postlop;
        var p = a.pakke as Pakke;
        var r = a.rader;
        var side = 4;
        a.rullMaks = (r.size() + side - 1) / side;
        if (a.rull == 0) {
            var maal = r.size() > 0 && p.slag[r[r.size() - 1][0]] == SLAG_MAAL;
            ett(maal ? "I mål!" : "Avsluttet", b * 0.19, b * 0.11, GRONN, true);
            var knapp = 0;
            for (var i = 0; i < l.maate.size(); i++) {
                knapp += l.maate[i] == TATT_KNAPP ? 1 : 0;
            }
            var merknad = a.hjelpen();
            if (knapp > 0) {
                merknad = knapp + " med knappen" + (merknad.length() > 0 ? ". " + merknad : "");
            }
            var opp = merknad.length() > 0 ? b * 0.04 : 0.0; // den kan ta tre linjer, og skal ikke nå ned i knappen
            ett(Regning.klokke(l.slutt as Number), b * 0.42 - opp * 0.5, b * 0.26, HVIT, true);
            ett(a.tatte() + " av " + Skrift.rent(Klokke.poster(a.antallPoster())), b * 0.62 - opp, b * 0.1, HVIT, true);
            avsnitt(merknad, b * 0.725, b * 0.052, SVAK);
        } else {
            ett("Tid per strekk", b * 0.11, b * 0.065, SVAK, false);
            for (var i = 0; i < side && (a.rull - 1) * side + i < r.size(); i++) {
                var rad = r[(a.rull - 1) * side + i];
                var y = b * (0.24 + i * 0.155);
                var uten = rad[1] < 0;
                skriv(p.slag[rad[0]] == SLAG_MAAL ? "Mål" : (p.rekke ? rad[0] : p.kode[rad[0]]).toString(), b * 0.36, y, Skrift.font(b * 0.095, true), LYS, Graphics.TEXT_JUSTIFY_RIGHT);
                skriv(uten ? (l.maate[rad[0]] == TATT_HOPPET ? "hoppet over" : "mangler") : Regning.klokke(rad[1]), b * 0.44, y, Skrift.font(b * (uten ? 0.07 : 0.095), false), uten ? SVAK : HVIT, Graphics.TEXT_JUSTIFY_LEFT);
                ett(a.merke(rad[0]), y + b * 0.074, b * 0.048, GUL, false);
            }
        }
        piler(a.rull, a.rullMaks);
        start("Start: Videre", 0.86);
    }

    // ---------- kartet ----------
    private function kartet() as Void {
        var a = _app;
        var b = _b;
        var v = a.utsnitt();
        if (v == null) {
            return;
        }
        if (!a.drar) {
            a.kart.klargjor();
        }
        v = a.kart.tegn(dc(), v);
        var p = a.pakke as Pakke;
        var l = a.lop;
        var n = p.slag.size();
        var fri = a.fri();
        var veien = a.skjerm == S_VEI || a.skjerm == S_SE && a.viserVei();
        var naa = l == null || veien ? INGEN_POST : l.neste();
        var hele = a.alt();
        var r = Skrift.ring(b, v.skala);
        var strek = b / 145.0 > 2.0 ? b / 145.0 : 2.0;
        var lilla = a.kart.farge(13);
        var q = [] as Array<Array<Float>>;
        for (var i = 0; i < n; i++) {
            q.add(v.punkt(p.x[i] * 10.0, p.y[i] * 10.0));
        }
        if (!fri) {
            var biter = _biter;
            if (hele && (biter == null || !v.likt(_biterI) || _biterUten != naa)) { // regnes ut én gang for hvert utsnitt. Numrene er ikke plassert da, så klokka gjør aldri begge deler i det samme bildet
                biter = [] as Array<Float>;
                for (var i = 1; i < n; i++) {
                    if (i != naa) {
                        streken(v, p.knekk[i], q[i - 1], q[i], r, biter);
                    }
                }
                _biter = biter;
                _biterI = v;
                _biterUten = naa;
            }
            if (hele && biter != null) {
                tegnBiter(biter, strek, strek, lilla);
            }
            if (naa > 0) { // strekket løperen er på, er tykkere i oversikten
                biter = [] as Array<Float>;
                streken(v, p.knekk[naa], q[naa - 1], q[naa], r, biter);
                tegnBiter(biter, hele ? strek * 1.9 : strek, strek, lilla);
            }
        }
        if (veien) {
            stripe(v, strek);
        }
        for (var i = 0; i < n; i++) {
            if (a.erMed(i) && Regning.avstand(q[i][0], q[i][1], b / 2.0, b / 2.0) < b / 2.0 + r) {
                var f = tatt(l, i) ? GRAA : lilla;
                merke(p.slag[i], q[i], r, strek * 1.9, HVIT, !fri && i + 1 < n ? q[i + 1] : null);
                merke(p.slag[i], q[i], r, strek, f, !fri && i + 1 < n ? q[i + 1] : null);
            }
        }
        dc().setPenWidth(1);
        var tall = v.likt(a.utsnitt()) ? a.kart.tall : [] as Array<Array<Number>?>; // numrene hører til det nye utsnittet, og på veien tilbake kan det gamle stå litt til
        var skrift = Skrift.font(Skrift.nummer(b, a.smaatt(v)), true);
        var d = dc();
        var kant = b > 300 ? 2 : 1;
        var midt = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var faa = n <= 20; // med mange poster er tallene små, og fire hjørner er nok til en hvit kant
        for (var i = 0; i < tall.size(); i++) {
            var t = tall[i];
            if (t != null) {
                var ord = a.merket(i);
                d.setColor(HVIT, Graphics.COLOR_TRANSPARENT);
                d.drawText(t[0] - kant, t[1] - kant, skrift, ord, midt);
                d.drawText(t[0] + kant, t[1] - kant, skrift, ord, midt);
                d.drawText(t[0] - kant, t[1] + kant, skrift, ord, midt);
                d.drawText(t[0] + kant, t[1] + kant, skrift, ord, midt);
                if (faa) {
                    d.drawText(t[0] - kant, t[1], skrift, ord, midt);
                    d.drawText(t[0] + kant, t[1], skrift, ord, midt);
                    d.drawText(t[0], t[1] - kant, skrift, ord, midt);
                    d.drawText(t[0], t[1] + kant, skrift, ord, midt);
                }
                d.setColor(tatt(l, i) ? GRAA : lilla, Graphics.COLOR_TRANSPARENT);
                d.drawText(t[0], t[1], skrift, ord, midt);
            }
        }
        if (a.skjerm == S_VEI) { // før løperen, så de aldri dekker henne
            vedKnappene(0, false);
        }
        if (a.skjerm == S_HER || veien || a.skjerm == S_SE && a.seLoper) {
            meg(v, strek);
        }
        // tiden øverst og neste post nederst. Feltene går akkurat til ringene, for strekket fyller tre firedeler av høyden
        var felt = b * 0.125;
        dc().setColor(a.gpsBorte ? GUL : SVART, Graphics.COLOR_TRANSPARENT);
        dc().fillRectangle(0, 0, b, felt);
        dc().setColor(SVART, Graphics.COLOR_TRANSPARENT);
        dc().fillRectangle(0, b - felt, b, felt + 1);
        if (a.skjerm == S_VEI) {
            var f = a.fot as Fotspor;
            var vei = a.rute();
            if (f.feilVei && !a.gpsBorte) {
                dc().setColor(ROD, Graphics.COLOR_TRANSPARENT);
                dc().fillRectangle(0, 0, b, felt);
            }
            ett(a.gpsBorte ? "Venter på GPS" : (f.feilVei ? "Feil vei. Snu!" : (vei != null ? (a.utenfor ? "Utenfor stien" : Klokke.langt(vei.igjen) + " på stien") : (f.rett ? "Velg vei selv" : Klokke.langt(f.igjen()) + " i sporet"))), felt * 0.56, b * 0.088, a.gpsBorte || f.feilVei ? SVART : HVIT, true);
            ett(f.gjetter ? "Se deg for. Ukjent vei" : (Skrift._faste ? "Rett: " : "Luftlinje ") + Klokke.langt(f.luftlinje()), b - felt * 0.56, b * 0.08, f.gjetter ? GUL : HVIT, true);
        } else {
            ett(a.gpsBorte ? "Dårlig GPS" : Regning.klokke(a.naa()), felt * 0.56, b * 0.088, a.gpsBorte ? SVART : HVIT, true);
            var knekt = a.skjerm != S_SE && a.skjerm != S_HER && a.knekker();
            ett(a.skjerm == S_SE ? (a.seKant ? "Ikke mer kart" : (["Zoom", "Opp og ned", "Sidelengs"] as Array<String>)[a.seMaate]) : (a.skjerm == S_HER ? (a.herUte ? "Utenfor kartet" : "Her er du") : (knekt ? "Streken knekker" : neste())), knekt ? b * 0.91 : b - felt * 0.56, knekt ? b * 0.07 : b * 0.085, a.seKant && a.skjerm == S_SE ? GUL : HVIT, true);
        }
        if (a.skjerm == S_VEI) {
            bue();
        } else if (a.skjerm == S_SE || a.skjerm == S_HER && p.seKart) {
            vedKnappene(a.skjerm == S_SE ? a.seMaate : 0, a.skjerm == S_SE);
        }
        if (v.vinkel != 0.0) {
            nord(v, r, felt, naa > 0 ? q[naa] : null, naa > 0 ? q[naa - 1] : null, tall);
        }
    }

    //! I postplukk er postene som er tatt, grå
    private function tatt(l as Postlop?, i as Number) as Boolean {
        return _app.fri() && l != null && l.maate[i] != TATT_IKKE;
    }

    //! Små tegn ved knappene, så løperen ser hva de gjør: pluss og minus, eller piler. «Ut» står ved Back
    private function vedKnappene(maate as Number, ut as Boolean) as Void {
        var b = _b;
        for (var i = 0; i < 2; i++) {
            var x = b * (i == 0 ? 0.085 : 0.135);
            var y = b * (i == 0 ? 0.5 : 0.71);
            var s = b * 0.028;
            skilt(x, y);
            if (maate == 0) {
                dc().setPenWidth(b * 0.014);
                dc().drawLine(x - s, y, x + s, y);
                if (i == 0) {
                    dc().drawLine(x, y - s, x, y + s);
                }
                dc().setPenWidth(1);
            } else {
                var k = i == 0 ? -s : s; // Opp er opp eller til venstre, og Ned er ned eller til høyre
                dc().fillPolygon(maate == 1 ? [[x - s, y - k * 0.6], [x + s, y - k * 0.6], [x, y + k]] : [[x - k * 0.6, y - s], [x - k * 0.6, y + s], [x + k, y]]);
            }
        }
        if (ut) {
            skilt(b * 0.865, b * 0.71);
            skriv("Ut", b * 0.865, b * 0.71, Skrift.font(b * 0.055, true), HVIT, Graphics.TEXT_JUSTIFY_CENTER);
            bue();
        }
    }

    private function skilt(x as Float, y as Float) as Void {
        dc().setColor(HVIT, Graphics.COLOR_TRANSPARENT);
        dc().fillCircle(x, y, _b * 0.059);
        dc().setColor(SVART, Graphics.COLOR_TRANSPARENT);
        dc().fillCircle(x, y, _b * 0.052);
        dc().setColor(HVIT, Graphics.COLOR_TRANSPARENT);
    }

    // ---------- veien tilbake ----------
    //! Resten av veien som en rød stripe, og prikker der klokka ikke så løperen gå. Pila ved løperen viser hvilken vei
    private function stripe(v as Utsnitt, strek as Float) as Void {
        var f = _app.fot as Fotspor;
        var slutt = f.rett ? 0 : f.maal; // på vei rett mot et sted er hele sporet med, så løperen ser hvor hun har vært
        var hopp = 1 + (f.antall - slutt) / 150;
        var c = v.punkt(f.x * 10.0, f.y * 10.0);
        var rad = [c] as Array<Array<Float>>;
        var prikker = [f.gjetter] as Array<Boolean>; // er strekningen fram til neste punkt ukjent?
        for (var k = f.antall - 1; k >= slutt && k >= 0 && rad.size() < 160; k -= hopp) {
            rad.add(v.punkt(f.px(k) * 10.0, f.py(k) * 10.0));
            prikker.add(f.hull(k) && k > slutt);
        }
        for (var runde = 0; runde < 2; runde++) {
            var w = b(runde == 0 ? strek * 3.4 : strek * 2.0);
            dc().setColor(runde == 0 ? HVIT : (f.rett ? BLAA : STRIPE), Graphics.COLOR_TRANSPARENT);
            dc().setPenWidth(w);
            for (var i = 1; i < rad.size(); i++) {
                var p = rad[i - 1];
                var q = rad[i];
                if (!prikker[i - 1]) {
                    dc().drawLine(p[0], p[1], q[0], q[1]);
                    dc().fillCircle(q[0], q[1], w / 2.0);
                    continue;
                }
                var n = (Regning.avstand(p[0], p[1], q[0], q[1]) / (strek * 6.0)).toNumber();
                for (var j = 1; j < n && n < 60; j++) {
                    dc().fillCircle(p[0] + (q[0] - p[0]) * j / n, p[1] + (q[1] - p[1]) * j / n, w / 2.0);
                }
            }
        }
        var sti = _app.rute();
        if (sti != null) {
            for (var runde = 0; runde < 2; runde++) {
                dc().setPenWidth(b(runde == 0 ? strek * 3.4 : strek * 2.0));
                dc().setColor(runde == 0 ? HVIT : STRIPE, Graphics.COLOR_TRANSPARENT);
                var p = v.punkt(sti.punkter[0] * 10.0, sti.punkter[1] * 10.0);
                for (var i = 2; i < sti.punkter.size(); i += 2) {
                    var q = v.punkt(sti.punkter[i] * 10.0, sti.punkter[i + 1] * 10.0);
                    dc().drawLine(p[0], p[1], q[0], q[1]);
                    p = q;
                }
            }
        } else if (f.rett) { // luftlinja er prikker, så ingen tror den er en vei
            var e = v.punkt(f.rettX * 10.0, f.rettY * 10.0);
            var n = (Regning.avstand(c[0], c[1], e[0], e[1]) / (strek * 7.0)).toNumber();
            for (var runde = 0; runde < 2; runde++) {
                dc().setColor(runde == 0 ? HVIT : STRIPE, Graphics.COLOR_TRANSPARENT);
                for (var j = 1; j < n && n < 120; j++) {
                    dc().fillCircle(c[0] + (e[0] - c[0]) * j / n, c[1] + (e[1] - c[1]) * j / n, b(strek * (runde == 0 ? 2.0 : 1.3)));
                }
            }
        }
        dc().setPenWidth(1);
        if (_app.gpsBorte || f.rett) {
            return;
        }
        var s = f.sikte(25.0);
        var d = v.punkt(s[0] * 10.0, s[1] * 10.0);
        var a = Math.atan2(d[1] - c[1], d[0] - c[0]);
        for (var runde = 0; runde < 2; runde++) {
            dc().setColor(runde == 0 ? HVIT : SVART, Graphics.COLOR_TRANSPARENT);
            var r = _b * (runde == 0 ? 0.135 : 0.12);
            var bred = runde == 0 ? 0.52 : 0.42;
            var inn = _b * (runde == 0 ? 0.052 : 0.06);
            dc().fillPolygon([[c[0] + r * Math.cos(a), c[1] + r * Math.sin(a)], [c[0] + inn * 1.3 * Math.cos(a + bred * 1.6), c[1] + inn * 1.3 * Math.sin(a + bred * 1.6)], [c[0] + inn * 1.3 * Math.cos(a - bred * 1.6), c[1] + inn * 1.3 * Math.sin(a - bred * 1.6)]]);
        }
    }

    private function b(w as Float) as Float {
        return w < 2.0 ? 2.0 : w;
    }

    //! Den store pila. Rett opp er rett fram. Den vises aldri når klokka ikke vet hvor løperen er
    private function pila() as Void {
        var a = _app;
        var b = _b;
        var f = a.fot as Fotspor;
        var v = a.pil();
        var vei = a.rute();
        var borte = !a.brukbar();
        if (f.feilVei && !borte) {
            dc().setColor(ROD, ROD);
            dc().clear();
        }
        var farge = f.feilVei && !borte ? SVART : HVIT;
        ett(borte ? "Venter på GPS" : (f.feilVei ? "Feil vei. Snu!" : (f.gjetter ? "Se deg for" : (vei != null ? (a.utenfor ? "Utenfor stien" : "Gå dit pila peker") : f.rett ? "Velg vei selv" : (f.runde > 0 ? "Back: Kortere vei" : "Gå dit pila peker")))), b * 0.12, b * 0.08, borte ? GUL : (f.gjetter && !f.feilVei ? GUL : farge), true);
        if (borte) {
            avsnitt("Stå stille ute, uten tak over deg.", b * 0.42, b * 0.075, HVIT);
        } else if (v == null) {
            avsnitt("Gå noen skritt, så finner pila retningen.", b * 0.42, b * 0.075, HVIT);
        } else {
            var form = [[0.0, -0.24], [0.17, -0.02], [0.07, -0.02], [0.07, 0.2], [-0.07, 0.2], [-0.07, -0.02], [-0.17, -0.02]] as Array<Array<Float>>;
            var co = Math.cos(v);
            var si = Math.sin(v);
            var punkter = [] as Array<Graphics.Point2D>;
            for (var i = 0; i < form.size(); i++) {
                punkter.add([b * (0.5 + form[i][0] * co - form[i][1] * si), b * (0.42 + form[i][0] * si + form[i][1] * co)] as Graphics.Point2D);
            }
            dc().setColor(f.feilVei ? SVART : (f.gjetter ? GUL : GRONN), Graphics.COLOR_TRANSPARENT);
            dc().fillPolygon(punkter);
        }
        ett(f.gjetter ? "Klokka vet ikke veien her" : Klokke.langt(vei != null ? vei.igjen : (f.rett ? f.luftlinje() : f.igjen())), b * 0.72, b * (f.gjetter ? 0.075 : 0.13), farge, true);
        ett(f.gjetter ? "Gå rundt stup og vann" : (vei != null ? "på stien til " : (f.rett ? "luftlinje til " : "i sporet til ")) + Skrift.rent(a.stedsnavn(f.mot)), b * 0.825, b * 0.066, farge, false);
        ett(vei != null ? "etter kartet" : f.gjetter || f.rett ? "Start: Kart" : "luftlinje " + Klokke.langt(f.luftlinje()), b * 0.9, b * 0.055, farge, false);
        bue();
    }

    //! Streken fram til en post, gjennom punktene der den knekker, lagt til i ut som [x0, y0, x1, y1, …]. Den slutter ved ringene, og er lik hele tiden, også når løperen er forbi knekken
    private function streken(v as Utsnitt, k as Array<Float>?, fra as Array<Float>, til as Array<Float>, r as Float, ut as Array<Float>) as Void {
        var q = [fra[0], fra[1]] as Array<Float>;
        if (k != null) {
            v.linjen(k, q);
        }
        q.add(til[0]);
        q.add(til[1]);
        var n = q.size();
        if (n == 4 && Regning.avstand(fra[0], fra[1], til[0], til[1]) <= 2 * r) {
            return;
        }
        kort(q, 0, 2, r);
        kort(q, n - 2, n - 4, r);
        for (var j = 2; j < n; j += 2) {
            ut.add(q[j - 2]);
            ut.add(q[j - 1]);
            ut.add(q[j]);
            ut.add(q[j + 1]);
        }
    }

    //! Flytter punkt a i q så langt som r mot punkt b, men aldri forbi
    private function kort(q as Array<Float>, a as Number, b as Number, r as Float) as Void {
        var dx = q[b] - q[a];
        var dy = q[b + 1] - q[a + 1];
        var langt = Math.sqrt(dx * dx + dy * dy).toFloat();
        var f = langt > r ? r / langt : (langt > 0.0 ? 1.0 : 0.0);
        q[a] += dx * f;
        q[a + 1] += dy * f;
    }

    //! Først en hvit kant under alle, så fargen. Pennen stilles bare to ganger: en løype kan ha 260 biter, og klokka stopper en app som bruker for lang tid på et bilde
    private function tegnBiter(q as Array<Float>, w as Float, strek as Float, farge as Number) as Void {
        var d = dc();
        for (var i = 0; i < 2; i++) {
            d.setColor(i == 0 ? HVIT : farge, Graphics.COLOR_TRANSPARENT);
            d.setPenWidth((i == 0 ? w + strek * 0.9 : w) + 0.5);
            for (var j = 0; j < q.size(); j += 4) {
                d.drawLine(q[j], q[j + 1], q[j + 2], q[j + 3]);
            }
        }
    }

    //! Trekant for start, ring for post og to ringer for mål
    private function merke(slag as Number, c as Array<Float>, r as Float, w as Float, farge as Number, neste as Array<Float>?) as Void {
        dc().setColor(farge, Graphics.COLOR_TRANSPARENT);
        dc().setPenWidth(w + 0.5);
        if (slag == SLAG_START) {
            var a = neste == null ? -Math.PI / 2 : Math.atan2(neste[1] - c[1], neste[0] - c[0]);
            for (var k = 0; k < 3; k++) {
                var a0 = a + k * 2.0944;
                var a1 = a0 + 2.0944;
                dc().drawLine(c[0] + r * Math.cos(a0), c[1] + r * Math.sin(a0), c[0] + r * Math.cos(a1), c[1] + r * Math.sin(a1));
            }
            return;
        }
        dc().drawCircle(c[0], c[1], r);
        if (slag == SLAG_MAAL) {
            dc().drawCircle(c[0], c[1], r * 0.68);
        }
    }

    //! Løperen: en blå prikk, med ring så stor som GPS-en kan bomme. Er hun utenfor, står prikken i kanten på den siden hun er
    private function meg(v as Utsnitt, strek as Float) as Void {
        var s = _app.fersk();
        if (s == null) {
            return;
        }
        var b = _b;
        var c = v.punkt(s[0] * 10.0, s[1] * 10.0);
        var dx = c[0] - b / 2.0;
        var dy = c[1] - b / 2.0;
        var langt = Math.sqrt(dx * dx + dy * dy).toFloat();
        var kant = b * 0.36;
        if (langt > kant) {
            c = [b / 2.0 + dx * kant / langt, b / 2.0 + dy * kant / langt] as Array<Float>;
        }
        var ring = s[2] * v.skala;
        dc().setPenWidth(strek + 0.5);
        dc().setColor(BLAA, Graphics.COLOR_TRANSPARENT);
        dc().drawCircle(c[0], c[1], ring > b * 0.05 ? ring : b * 0.05);
        var kurs = _app.kurs();
        if (kurs != null) { // spissen peker dit løperen er på vei
            var a = kurs - v.vinkel - Math.PI / 2;
            for (var i = 0; i < 2; i++) {
                var ut = b * (i == 0 ? 0.105 : 0.09);
                var inn = b * (i == 0 ? 0.045 : 0.034);
                dc().setColor(i == 0 ? HVIT : BLAA, Graphics.COLOR_TRANSPARENT);
                dc().fillPolygon([[c[0] + ut * Math.cos(a), c[1] + ut * Math.sin(a)], [c[0] + inn * Math.cos(a + 1.5), c[1] + inn * Math.sin(a + 1.5)], [c[0] + inn * Math.cos(a - 1.5), c[1] + inn * Math.sin(a - 1.5)]]);
            }
        }
        dc().setColor(BLAA, Graphics.COLOR_TRANSPARENT);
        dc().fillCircle(c[0], c[1], b * 0.03);
        dc().setColor(HVIT, Graphics.COLOR_TRANSPARENT);
        dc().drawCircle(c[0], c[1], b * 0.03);
        dc().setPenWidth(1);
    }

    //! En N i kanten, i den retningen nord er
    private function nord(v as Utsnitt, r as Float, felt as Float, oppe as Array<Float>?, nede as Array<Float>?, tall as Array<Array<Number>?>) as Void {
        var b = _b;
        var m = b / 2.0;
        var a = -v.vinkel - Math.PI / 2;
        var x = m + Math.cos(a) * (m - b * 0.035);
        var y = m + Math.sin(a) * (m - b * 0.035);
        var kant = felt + b * 0.035;
        if (y <= kant || y >= b - kant) {
            y = y < m ? kant : b - kant;
            var c = y < m ? oppe : nede; // posten er ikke midt på når streken knekker
            var cx = c == null ? m : c[0];
            if ((x - cx).abs() < r + b * 0.05) { // aldri oppå ringen
                var side = x < cx ? -1 : 1;
                for (var i = 0; i < tall.size(); i++) { // og aldri oppå nummeret: da på den andre siden
                    var t = tall[i];
                    if (t != null && (t[1] - y).abs() < b * 0.08 && (t[0] - cx) * side > 0 && (t[0] - cx).abs() < r + b * 0.14) {
                        side = -side;
                        break;
                    }
                }
                x = cx + side * (r + b * 0.05);
            }
        }
        dc().setColor(BLAA, Graphics.COLOR_TRANSPARENT);
        dc().fillCircle(x, y, b * 0.03);
        skriv("N", x, y, Skrift.font(b * 0.045, true), HVIT, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
