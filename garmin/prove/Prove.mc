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
module Tid {
    var _fart as Number = 1;
    var _ekte as Number = 0;
    var _regnet as Number = System.getTimer();

    function ms() as Number {
        return _regnet + (System.getTimer() - (_ekte == 0 ? _regnet : _ekte)) * _fart;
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

    function tikk(app as Klokke) as Void {
        var p = app.pakke;
        if (p == null) {
            return;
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
                System.println("spor " + (_spor as Array).size() / 3 + " s, fart " + _fart);
            }
        }
    }
}
