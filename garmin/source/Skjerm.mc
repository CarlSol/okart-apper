import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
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

// Tegner det Klokke sier skjermen skal vise.
class Skjerm extends WatchUi.View {
    private var _app as Klokke;
    private var _b as Number; // bredden, og høyden. Alle klokkene er runde
    private var _dc as Graphics.Dc? = null;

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
            liste(s == S_MENY ? "O-kart" : (s == S_VALG ? "Løpet går" : (s == S_HVILKEN ? "Hvilken post?" : "Ferdig")), a.valg as Array<Valg>, a.nr);
        } else if (s == S_ALDER) {
            tekst("", "O-kart", "For deg som har fylt 13 år. Yngre løpere bruker telefonen.", "Start: Jeg har fylt 13 år");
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
        } else if (s == S_LOP && a.visning == V_TALL) {
            tallene();
        } else {
            kartet();
        }
        _dc = null;
        Prove.tegnet(a);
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
        var f = Skrift.font(s, tykk);
        for (var i = 0; i < 4; i++) {
            var w = dc().getTextWidthInPixels(t, f);
            var plass = Skrift.smalest(_b, y - s * 0.4, y + s * 0.4);
            if (w <= plass || s < 10.0) {
                break;
            }
            s *= Visning.minst(0.95, plass / w);
            f = Skrift.font(s, tykk);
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
        a.addAll(d["om"] as Array);
        for (var i = 0; i < a.size(); i++) {
            if (i > 0) {
                alle.add("");
            }
            alle.addAll(Skrift.linjer(dc(), a[i] as String, f, b * 0.78));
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
        start("Start: Jeg har lest det", 0.87);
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
        if (!System.getDeviceSettings().vibrateOn) {
            hva = "Vibrasjon er av på klokka. Slå den på.";
        }
        avsnitt(hva, b * 0.455, b * 0.074);
        ett(a.mangler() > 0 ? (a.kartStopp.length() > 0 ? "Kartet mangler noe" : "Kartet: " + a.antallHentet + " av " + a.antallRuter) : (d["synfart"] == 1 ? "" : "Ikke synfart"), b * 0.63, b * 0.066, GUL, true);
        ett(kreditering(d), b * 0.735, b * 0.052, SVAK, false);
        start(s == null ? "" : "Start: Løp", 0.86);
    }

    //! Tekst på én eller to linjer rundt høyden y
    private function avsnitt(t as String, y as Float, s as Float) as Void {
        var f = Skrift.font(s, false);
        var l = Skrift.linjer(dc(), t, f, _b * 0.86);
        for (var i = 0; i < l.size(); i++) {
            skriv(l[i], _b / 2, y + (i - (l.size() - 1) / 2.0) * s * 1.2, f, HVIT, Graphics.TEXT_JUSTIFY_CENTER);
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
            avsnitt(a.beskrivelse(n), b * 0.62, b * 0.07);
        }
        if (a.gpsBorte) {
            ett("Dårlig GPS", b * 0.81, b * 0.075, GUL, true);
        } else {
            ett((a.fri() ? "Siden sist: " : "Strekket: ") + Regning.klokke(a.naa() - sist), b * 0.81, b * 0.075, HVIT, false);
        }
    }

    private function resultat() as Void {
        var a = _app;
        var b = _b;
        var l = a.lop as Postlop;
        var p = a.pakke as Pakke;
        var r = l.resultat();
        var side = 4;
        a.rullMaks = (r.size() + side - 1) / side;
        if (a.rull == 0) {
            var maal = r.size() > 0 && p.slag[r[r.size() - 1][0]] == SLAG_MAAL;
            ett(maal ? "I mål!" : "Avsluttet", b * 0.19, b * 0.11, GRONN, true);
            ett(Regning.klokke(l.slutt as Number), b * 0.42, b * 0.26, HVIT, true);
            ett(a.tatte() + " av " + Skrift.rent(Klokke.poster(a.antallPoster())), b * 0.62, b * 0.1, HVIT, true);
            var knapp = false;
            for (var i = 0; i < l.maate.size(); i++) {
                knapp = knapp || l.maate[i] == TATT_KNAPP;
            }
            if (knapp) {
                ett("* med knappen", b * 0.71, b * 0.055, SVAK, false);
            }
            if (l.hjelp.size() > 0) {
                ett("Du så hvor du var", b * (knapp ? 0.77 : 0.71), b * 0.055, SVAK, false);
            }
        } else {
            ett("Tid per strekk", b * 0.11, b * 0.065, SVAK, false);
            for (var i = 0; i < side && (a.rull - 1) * side + i < r.size(); i++) {
                var rad = r[(a.rull - 1) * side + i];
                var y = b * (0.24 + i * 0.155);
                var uten = rad[1] < 0;
                skriv(p.slag[rad[0]] == SLAG_MAAL ? "Mål" : (p.rekke ? rad[0] : p.kode[rad[0]]).toString(), b * 0.36, y, Skrift.font(b * 0.095, true), LYS, Graphics.TEXT_JUSTIFY_RIGHT);
                skriv(uten ? (l.maate[rad[0]] == TATT_HOPPET ? "hoppet over" : "mangler") : Regning.klokke(rad[1]) + (l.maate[rad[0]] == TATT_KNAPP ? " *" : ""), b * 0.44, y, Skrift.font(b * (uten ? 0.07 : 0.095), false), uten ? SVAK : HVIT, Graphics.TEXT_JUSTIFY_LEFT);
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
        a.kart.klargjor();
        a.kart.tegn(dc());
        var p = a.pakke as Pakke;
        var l = a.lop as Postlop;
        var n = p.slag.size();
        var fri = a.fri();
        var naa = l.neste();
        var hele = a.visning == V_HELE || a.skjerm == S_HER && a.herErHele;
        var r = Skrift.ring(b, v.skala);
        var strek = b / 145.0 > 2.0 ? b / 145.0 : 2.0;
        var lilla = a.kart.farge(13);
        var q = [] as Array<Array<Float>>;
        for (var i = 0; i < n; i++) {
            q.add(v.punkt(p.x[i] * 10.0, p.y[i] * 10.0));
        }
        for (var i = 1; i < n && !fri; i++) {
            if (hele || i == naa) {
                linje(q[i - 1], q[i], r, hele && i == naa ? strek * 1.9 : strek, strek, lilla);
            }
        }
        for (var i = 0; i < n; i++) {
            if (a.erMed(i)) {
                var f = fri && l.maate[i] != TATT_IKKE ? GRAA : lilla;
                merke(p.slag[i], q[i], r, strek * 1.9, HVIT, !fri && i + 1 < n ? q[i + 1] : null);
                merke(p.slag[i], q[i], r, strek, f, !fri && i + 1 < n ? q[i + 1] : null);
            }
        }
        dc().setPenWidth(1);
        var tall = a.kart.tall;
        var skrift = Skrift.font(Skrift.nummer(b, hele), true);
        for (var i = 0; i < tall.size(); i++) {
            var t = tall[i];
            if (t != null) {
                var ord = (p.rekke ? i : p.kode[i]).toString();
                var kant = b > 300 ? 2 : 1;
                for (var x = -kant; x <= kant; x += kant) {
                    for (var y = -kant; y <= kant; y += kant) {
                        skriv(ord, t[0] + x, t[1] + y, skrift, HVIT, Graphics.TEXT_JUSTIFY_CENTER);
                    }
                }
                skriv(ord, t[0], t[1], skrift, fri && l.maate[i] != TATT_IKKE ? GRAA : lilla, Graphics.TEXT_JUSTIFY_CENTER);
            }
        }
        if (a.skjerm == S_HER) {
            meg(v, strek);
        }
        // tiden øverst og neste post nederst. Feltene går akkurat til ringene, for strekket fyller tre firedeler av høyden
        var felt = b * 0.125;
        dc().setColor(a.gpsBorte ? GUL : SVART, Graphics.COLOR_TRANSPARENT);
        dc().fillRectangle(0, 0, b, felt);
        dc().setColor(SVART, Graphics.COLOR_TRANSPARENT);
        dc().fillRectangle(0, b - felt, b, felt + 1);
        ett(a.gpsBorte ? "Dårlig GPS" : Regning.klokke(a.naa()), felt * 0.56, b * 0.088, a.gpsBorte ? SVART : HVIT, true);
        ett(a.skjerm == S_HER ? (a.herUte ? "Utenfor kartet" : "Her er du") : neste(), b - felt * 0.56, b * 0.085, HVIT, true);
        if (v.vinkel != 0.0) {
            nord(v, r, felt);
        }
    }

    private function linje(fra as Array<Float>, til as Array<Float>, r as Float, w as Float, strek as Float, farge as Number) as Void {
        var dx = til[0] - fra[0];
        var dy = til[1] - fra[1];
        var langt = Math.sqrt(dx * dx + dy * dy).toFloat();
        if (langt <= 2 * r) {
            return;
        }
        dx = dx / langt * r;
        dy = dy / langt * r;
        for (var i = 0; i < 2; i++) {
            dc().setColor(i == 0 ? HVIT : farge, Graphics.COLOR_TRANSPARENT);
            dc().setPenWidth((i == 0 ? w + strek * 0.9 : w) + 0.5);
            dc().drawLine(fra[0] + dx, fra[1] + dy, til[0] - dx, til[1] - dy);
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
        dc().fillCircle(c[0], c[1], b * 0.03);
        dc().setColor(HVIT, Graphics.COLOR_TRANSPARENT);
        dc().drawCircle(c[0], c[1], b * 0.03);
        dc().setPenWidth(1);
    }

    //! En N i kanten, i den retningen nord er
    private function nord(v as Utsnitt, r as Float, felt as Float) as Void {
        var b = _b;
        var m = b / 2.0;
        var a = -v.vinkel - Math.PI / 2;
        var x = m + Math.cos(a) * (m - b * 0.035);
        var y = m + Math.sin(a) * (m - b * 0.035);
        var kant = felt + b * 0.035;
        if (y <= kant || y >= b - kant) {
            y = y < m ? kant : b - kant;
            if ((x - m).abs() < r + b * 0.05) { // aldri oppå ringen
                x = m + (x < m ? -1 : 1) * (r + b * 0.05);
            }
        }
        dc().setColor(BLAA, Graphics.COLOR_TRANSPARENT);
        dc().fillCircle(x, y, b * 0.03);
        skriv("N", x, y, Skrift.font(b * 0.045, true), HVIT, Graphics.TEXT_JUSTIFY_CENTER);
    }
}
