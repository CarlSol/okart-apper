import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;

// Måler «Tilbake i sporet» med et langt spor. Ett GPS-sted for hvert drag, slik appen gjør. Siste linje før en stans sier hva som ble for mye
class Langt {
    private var _p as Pakke;
    private var _f as Fotspor;
    private var _g as Fotspor; // går den samme veien i det samme draget når prøven vil ha dobbelt arbeid
    private var _n as Number = 0;
    private var _hva as String = "";
    private var _resten as String; // «kart-500,hull-500»: én om gangen
    private var _l as Array<Postlop> = [] as Array<Postlop>;
    private var _i as Number = 0;
    private var _t as Number = 0;
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _sx as Float = 0.0;
    private var _sy as Float = 0.0;

    function initialize(p as Pakke, valg as String) {
        _p = p;
        _f = new Fotspor(p);
        _g = new Fotspor(p);
        _resten = valg;
        neste();
    }

    private function neste() as Void {
        var valg = _resten;
        if (valg.length() == 0) {
            System.println("LANGT ALT ER PROVD");
            return;
        }
        var c = valg.find(",");
        _resten = c == null ? "" : valg.substring(c + 1, valg.length()) as String;
        valg = c == null ? valg : valg.substring(0, c) as String;
        _f = new Fotspor(_p);
        _g = new Fotspor(_p);
        _i = 0;
        var k = valg.find("-") as Number;
        _hva = valg.substring(0, k) as String;
        _n = (valg.substring(k + 1, valg.length()) as String).toNumber() as Number;
        System.println("LANGT BEGYNNER " + valg);
        if (_hva.equals("tett")) { // mange poster på et lite felt: reglene for en måling, uten sporet
            _l = [new Postlop(_p), new Postlop(_p)] as Array<Postlop>;
            _l[0].begynn(0);
            _l[1].begynn(0);
            _timer.start(method(:tett), 50, true);
            return;
        }
        _timer.start(method(:fyll), 50, true);
    }

    //! Én måling i hvert drag tvers over feltet, så resten av postene med knappen, og til slutt resultatet
    function tett() as Void {
        var antall = Prove.dobbelt() ? 2 : 1;
        _i++;
        System.println("LANGT tett " + _n + " drag " + _i);
        for (var j = 0; j < antall; j++) {
            if (_i < 90) {
                _l[j].maaling((2400 + _i * 14) / 10.0, (2665 + (_i % 7) * 9) / 10.0, 5.0, _i * 1000);
            } else if (_i < 150) {
                _l[j].knapp(150 - _i, _i * 1000, null);
            } else if (_i == 150) {
                _l[j].resultat();
            }
        }
        if (_i >= 150) {
            _timer.stop();
            System.println("LANGT GIKK BRA tett " + _n + ", " + _l[0].resultat().size() + " rader");
            neste();
        }
    }

    private function vx(i as Number) as Float {
        var k = i % 60;
        return ((i / 60) % 2 == 1 ? 59 - k : k) * 11.0;
    }

    private function vy(i as Number) as Float {
        return (i / 60) * 14.0;
    }

    private function bilde() as Boolean {
        return _hva.equals("bilde");
    }

    //! «bilde-2000»: løpet går, sporet er langt, og GPS-en har vært borte. Da skal skjermen si at klokka regner
    private function vis() as Void {
        var app = (Application.getApp() as OkartApp).klokke();
        var t = _f.tilstand();
        t[9] = _f.x + 300.0; // et annet sted enn det løperen er på nå
        var ny = new Fotspor(_p);
        ny.fortsett(t, _f.deler);
        app.fot = ny;
        app.gaa(S_VEI);
        System.println("LANGT VISES");
        var dc = Graphics.createBufferedBitmap({:width => 8, :height => 8}).get().getDc();
        var b = System.getDeviceSettings().screenWidth;
        var f = Skrift.font(b * 0.08, true);
        var inn = b * 0.125 * 0.74;
        var plass = Skrift.smalest(b, inn - b * 0.0352, inn + b * 0.0352) + b * 0.04;
        var ord = b < 240 ? ["Ingen GPS", "Regner ut", "850 m sti", "12,3 km sti", "850 m spor", "22,9 km spor"] as Array<String> : ["Venter på GPS", "Regner ut veien", "12,3 km på stien", "22,9 km i sporet"] as Array<String>;
        ord.addAll(["Feil vei. Snu!", "Utenfor stien", "Velg vei selv", "Ukjent vei", "Rett 12,3 km", "Spor 9,8 km"] as Array<String>);
        for (var i = 0; i < ord.size(); i++) { // bare viktig der skriften ikke kan bli mindre
            var w = (dc as Graphics.Dc).getTextWidthInPixels(ord[i], f);
            System.println("BREDDE " + ord[i] + " " + w + " av " + plass.toNumber() + (w > plass ? " FOR BRED" : ""));
        }
    }

    function fyll() as Void {
        if (bilde() && _i == 0 && !(Application.getApp() as OkartApp).klokke().iGang()) {
            return;
        }
        for (var j = 0; j < 8 && _i < _n; j++) {
            _t += 6000;
            _f.gaatt(vx(_i), vy(_i), _t);
            if (Prove.dobbelt()) {
                _g.gaatt(vx(_i), vy(_i), _t);
            }
            _i++;
        }
        if (_i >= _n) {
            _timer.stop();
            _f.vis([MOT_START, 0, 0] as Array<Number>);
            if (Prove.dobbelt()) {
                _g.vis([MOT_START, 0, 0] as Array<Number>);
            }
            System.println("LANGT FYLT " + _f.antall + " steder, " + _f.lengde.toNumber() + " m");
            if (bilde()) {
                vis();
                return;
            }
            _i = 0;
            _sy = vy(_n - 1);
            _timer.start(method(:gaa), 50, true);
        }
    }

    function gaa() as Void {
        var antall = _hva.equals("hull") ? 60 : (_hva.equals("egen") ? 400 : 150);
        if (_i >= antall || !_f.viser()) {
            _timer.stop();
            System.println("LANGT GIKK BRA " + _hva + " " + _n + " etter " + _i + " drag, " + _f.antall + " steder igjen");
            neste();
            return;
        }
        if (_hva.equals("hull")) {
            _t += _i == 0 ? 60000 : 1000;
            _sx = 300.0;
            _sy = 200.0;
        } else if (_hva.equals("egen")) {
            _t += 6000;
            _sx = 330.0 + (_i * 7) % 40 - 20.0;
            _sy = _sy - (_i == 0 ? 30.0 : 6.0);
            _sy = _sy < 2.0 ? 2.0 : _sy;
        } else {
            _t += 6000;
            _sx = vx(_n - 1 - _i) + 3.0;
            _sy = vy(_n - 1 - _i) + 2.0;
        }
        System.println("LANGT " + _hva + " " + _n + " drag " + _i);
        folg(_f);
        if (Prove.dobbelt()) {
            folg(_g);
        }
        _i++;
    }

    private function folg(f as Fotspor) as Void {
        f.folg(_sx, _sy, 8.0, _t);
        if (_hva.equals("kart")) { // appen regner ut firkanten rundt veien én eller to ganger når kartet skal flyttes
            f.boks();
            f.boks();
        }
    }
}
