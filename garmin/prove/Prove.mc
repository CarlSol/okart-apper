import Toybox.Application.Storage;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;

// Bare i prøveutgaven (prove.jungle): tiden kan gå fort, løperen er oppdiktet, og løypa kommer fra prov/tjener.mjs på den samme PC-en. Ingenting av dette er med i den ekte appen.

(:prove)
const TJENER = "http://127.0.0.1:9141";

(:prove)
const HENGER = 500; // tikk() kommer hvert tidels sekund. Går det lenger enn dette, henger PC-en

(:prove)
module Tid {
    var _fart as Number = 1;
    var _ekte as Number = 0;
    var _regnet as Number = System.getTimer();

    //! Mens løperen er oppdiktet, står tiden stille når PC-en henger. Ellers hopper løperen over steder, og en post kan bli borte uten at appen gjør noe galt
    function ms() as Number {
        var gikk = System.getTimer() - (_ekte == 0 ? _regnet : _ekte);
        return _regnet + (gikk > HENGER && Prove.lopSelv() ? HENGER : gikk) * _fart;
    }

    function epoke() as Number {
        return Time.now().value() + Prove.ekstra() + (ms() - System.getTimer()) / 1000;
    }

    function steg() as Number {
        return 100;
    }

    function sett(fart as Number) as Void {
        _regnet = ms();
        _ekte = System.getTimer();
        _fart = fart;
    }
}

(:prove)
module Prove {
    var _ekstra as Number = -1; // så mange sekunder tiden har gått for fort før, så et løp kan fortsette etter en omstart
    var _spor as Array<Number>? = null; // [bredde, lengde, kvalitet, …] i ti milliondels grader, en måling i sekundet
    var _del as Array<Number> = [] as Array<Number>;
    var _pakke as Pakke? = null;
    var _spurt as Boolean = false;
    var _sist as Number = -1;
    var _fart as Number = 1;
    var _mest as Number = 0;
    var _lagret as Number = 0;
    var _svar as Svar = new Svar();

    function ekstra() as Number {
        if (_ekstra < 0) {
            var e = Storage.getValue("prove_ekstra");
            _ekstra = e instanceof Number ? e : 0;
        }
        return _ekstra;
    }

    function si(tekst as String) as Void {
        var m = System.getSystemStats();
        if (m.usedMemory > _mest) {
            _mest = m.usedMemory;
        }
        System.println(System.getTimer() % 1000000 + " " + tekst + "  [" + m.usedMemory / 1024 + " av " + m.totalMemory / 1024 + " kB, mest " + _mest / 1024 + "]");
    }

    function tegnet(app as Klokke) as Void {
        var m = System.getSystemStats().usedMemory;
        if (m > _mest) {
            _mest = m;
        }
    }

    //! Spør tjeneren om lov, så feil på nettet kan prøves, og bruker ruten som er bygd inn
    function hentRute(k as Number, i as Number) as Boolean {
        Communications.makeWebRequest(TJENER + "/prove/rute", {"k" => k, "i" => i}, {:method => Communications.HTTP_REQUEST_METHOD_GET, :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON, :context => [k, i]}, _svar.method(:fikkRute));
        return true;
    }

    function puls() as Number? {
        return 120 + System.getTimer() / 1000 % 80;
    }

    function lopSelv() as Boolean {
        return _spor != null && (_spor as Array).size() > 0;
    }

    // Veien til start og mål fra mange steder, regnet ut av klokka selv med stiene den har hentet. Svarene sammenlignes med nettsidens på PC-en
    var _steder as Array<Number>? = null; // [stedet i løypa hun skal til, x, y, …] i desimeter
    var _kjedeNr as Number = 0;
    var _kjede as Sti? = null;
    var _runder as Number = 0;
    var _brukt as Number = 0;
    var _lengst as Number = 0;

    function kjede(p as Pakke) as Void {
        var s = _steder as Array<Number>;
        var k = _kjede;
        if (k == null) {
            var stier = Lager.stier(p.id);
            if (stier == null || _kjedeNr * 3 >= s.size()) {
                si(stier == null ? "KJEDE UTEN STIER" : "KJEDE FERDIG");
                _steder = null;
                return;
            }
            var i = s[_kjedeNr * 3];
            _kjede = new Sti(stier, s[_kjedeNr * 3 + 1] / 10.0, s[_kjedeNr * 3 + 2] / 10.0, p.x[i], p.y[i]);
            _runder = 0;
            _brukt = 0;
            _lengst = 0;
            return;
        }
        var t = System.getTimer();
        k.steg();
        t = System.getTimer() - t;
        _runder++;
        _brukt += t;
        _lengst = t > _lengst ? t : _lengst;
        if (k.ferdig) {
            var v = k.vei();
            var ut = "";
            for (var i = 0; i < v.size(); i++) {
                ut += " " + (v[i] * 10.0 + 0.5).toNumber();
            }
            si("KJEDE " + _kjedeNr + " " + k.lengde.format("%.1f") + " " + (k.lengde < 0.0 || k.fritt() ? 1 : 0) + " " + _runder + " " + _brukt + " " + _lengst + " :" + ut);
            _kjede = null;
            _kjedeNr++;
        }
    }

    //! Gjør det samme mange ganger i ett drag, til klokka stopper appen. Det siste tallet i loggen sier hva én gang koster: grensen i prov/klokker.json delt på tallet
    function maal(hva as String, k as Klokke) as Void {
        var d = k.d as Dictionary;
        var p = k.pakke as Pakke;
        for (var i = 1; i < 100000; i++) {
            if (hva.equals("sjekk")) {
                Pakke.sjekk(d);
            } else if (hva.equals("les")) { // det appen gjør når den åpnes med en løype
                Pakke.sjekk(d);
                p = new Pakke(d);
            } else if (hva.equals("strekk")) {
                Visning.strekk(d, 3, 218);
            } else if (hva.equals("luft")) {
                Tider.luft(p, 0, p.slag.size() - 1);
            }
            System.println("MAAL " + hva + " " + i);
        }
    }

    var _langt as Langt? = null;
    var _dobbelt as Boolean = false;

    function dobbelt() as Boolean {
        return _dobbelt;
    }

    function tikk(app as Klokke) as Void {
        var p = app.pakke;
        if (p == null) {
            return;
        }
        if (_steder != null && p == _pakke && app.skjerm == S_KLAR) {
            kjede(p);
        }
        if (p != _pakke) {
            if (!_spurt && app.mangler() == 0) {
                _spurt = true;
                Communications.makeWebRequest(TJENER + "/prove", {"fra" => _del.size()}, {:method => Communications.HTTP_REQUEST_METHOD_GET, :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON}, _svar.method(:fikk));
            }
            return;
        }
        Tid.sett(app.iGang() && app.skjerm == S_LOP ? _fart : (app.skjerm == S_VEI && _fart > 3 ? 3 : 1)); // bare mellom postene går det fort, og litt på veien tilbake
        if (Tid.epoke() - _lagret > 5) {
            _lagret = Tid.epoke();
            Storage.setValue("prove_ekstra", _lagret - Time.now().value());
        }
        var s = _spor;
        if (s == null || s.size() == 0) {
            return;
        }
        var n = 0;
        if (app.lop != null) { // også etter mål
            n = app.naa() / 1000;
            if (n == _sist) {
                return;
            }
        } else if (app.fot != null) { // «Vis veien tilbake» fra menyen: løperen står der løpet sluttet
            n = _sist;
        }
        _sist = n;
        var i = n * 3 < s.size() ? n * 3 : s.size() - 3;
        if (s[i + 2] >= 0) {
            var j = i >= 9 ? i - 9 : 0;
            var dx = (s[i + 1] - s[j + 1]) * Math.cos(s[i] / 10000000.0 * Math.PI / 180);
            var dy = s[i] - s[j];
            app.retning = i >= 9 ? Math.atan2(dx, dy).toFloat() : null; // dit løperen har gått de siste tre sekundene
            app.maaling([s[i] / 10000000.0d, s[i + 1] / 10000000.0d] as Array<Double>, Plass.feil(s[i + 2] as Toybox.Position.Quality));
        }
    }

    class Svar {
        function fikkRute(svar as Number, data as Dictionary or String or Null, hvilken as Object) as Void {
            var h = hvilken as Array<Number>;
            Toybox.Application.getApp().klokke().fikkRute(svar, svar == 200 ? Ruter.rute(h[0], h[1]) : null);
        }

        function fikk(svar as Number, data as Dictionary or String or Null) as Void {
            _spurt = false;
            var app = Toybox.Application.getApp() as OkartApp;
            if (svar == 200 && data instanceof Dictionary) {
                _fart = data["fart"] as Number;
                _del.addAll(data["spor"] as Array<Number>);
                if (data["mer"] == 1) { // klokka tar ikke imot hele sporet på en gang
                    return;
                }
                _spor = _del;
                _del = [] as Array<Number>;
                _pakke = app.klokke().pakke;
                _dobbelt = data["dobbelt"] == 1;
                if (data["maal"] instanceof String) {
                    if ((data["maal"] as String).find("-") != null) { // «egen-500»: et langt spor
                        _langt = new Langt(app.klokke().pakke as Pakke, data["maal"] as String);
                    } else {
                        maal(data["maal"] as String, app.klokke());
                    }
                }
                if (data["steder"] instanceof Array) {
                    _steder = data["steder"] as Array<Number>;
                    _kjedeNr = 0;
                }
                System.println("spor " + (_spor as Array).size() / 3 + " s, fart " + _fart);
            }
        }
    }
}
