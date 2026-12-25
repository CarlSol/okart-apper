import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// Kartet bak løypa. Det tegnes én gang for hvert utsnitt i et lerret like stort som skjermen, med noen ruter om gangen: da trengs det bare plass til skjermen og én rute, og appen svarer mens kartet tegnes.
class Kart {
    var tall as Array<Array<Number>?> = [] as Array<Array<Number>?>; // midten av nummeret ved hver post, eller null når det ikke er plassert ennå
    private var _app as Klokke;
    private var _lerret as Graphics.BufferedBitmap? = null;
    private var _rute as Graphics.BufferedBitmap? = null;
    private var _v as Utsnitt? = null;
    private var _ko as Array<Number> = [] as Array<Number>; // ruter som ikke er tegnet ennå
    private var _nr as Number = 0; // neste post som skal få nummer
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _gaar as Boolean = false;

    function initialize(app as Klokke) {
        _app = app;
    }

    //! En annen løype
    function tom() as Void {
        _v = null;
        _ko = [] as Array<Number>;
        tall = [] as Array<Array<Number>?>;
    }

    //! Begynner på utsnittet skjermen skal vise, hvis det ikke alt er tegnet
    function klargjor() as Void {
        var v = _app.utsnitt();
        if (v == null || v.likt(_v)) {
            return;
        }
        _v = v;
        var l = _lerret;
        if (l == null) {
            l = Graphics.createBufferedBitmap({:width => v.skjerm, :height => v.skjerm}).get() as Graphics.BufferedBitmap; // så lenge vi holder i selve bildet, tar ikke klokka det tilbake
            _lerret = l;
        }
        var dc = l.getDc();
        var bak = v.bilde < 0 ? Graphics.COLOR_WHITE : farge(1); // steder uten kart er svarte, aldri grå. Grått er bart fjell
        dc.setColor(bak, bak);
        dc.clear();
        _ko = [] as Array<Number>;
        if (v.bilde >= 0) {
            var alle = Visning.synlige(_app.d as Dictionary, v);
            for (var i = 0; i < alle.size(); i++) {
                if (_app.har[v.bilde][alle[i]] == 1) {
                    _ko.add(alle[i]);
                }
            }
            Prove.si("kart " + _ko.size() + " ruter");
        }
        var n = (_app.pakke as Pakke).slag.size();
        tall = new [n] as Array<Array<Number>?>;
        _nr = 0;
        neste();
    }

    //! En av de 14 fargene i pakken
    function farge(i as Number) as Number {
        var f = (_app.d as Dictionary)[_app.amoled ? "fe" : "f"];
        return f instanceof Array && f.size() == 14 ? f[i] as Number : (i == 1 ? 0x000000 : 0xAA00AA);
    }

    //! En rute som kom mens kartet vises
    function nyRute(k as Number, i as Number) as Void {
        var v = _v;
        if (v != null && v.bilde == k && Visning.synlige(_app.d as Dictionary, v).indexOf(i) >= 0) {
            _ko.add(i);
            neste();
        }
    }

    private function neste() as Void {
        if (!_gaar && (_ko.size() > 0 || _nr < tall.size())) {
            _gaar = true;
            _timer.start(method(:litt), 50, false);
        }
    }

    //! Noen ruter eller tre nummer om gangen, så knappene og GPS-en ikke må vente
    function litt() as Void {
        _gaar = false;
        var v = _v;
        if (v == null) {
            return;
        }
        if (_ko.size() > 0) {
            var t = System.getTimer();
            do {
                var i = _ko[0];
                _ko = _ko.slice(1, null) as Array<Number>;
                try {
                    tegnRute(v, i);
                } catch (e) {
                    Prove.si("ruten feilet: " + e.getErrorMessage()); // et hull i kartet er bedre enn at løpet stopper
                }
            } while (_ko.size() > 0 && System.getTimer() - t < 60);
        } else if (_nr < tall.size()) {
            for (var n = 0; n < 3 && _nr < tall.size(); _nr++) {
                if (_app.visesNummer(_nr)) {
                    tall[_nr] = plasser(v, _nr);
                    n++;
                }
            }
        }
        if (_ko.size() == 0) {
            if (_nr >= tall.size()) {
                Prove.si("kart ferdig");
            }
            WatchUi.requestUpdate();
        }
        neste();
    }

    private function tegnRute(v as Utsnitt, i as Number) as Void {
        var d = _app.d as Dictionary;
        var bilde = Lager.hentRute(d["id"] as String, v.bilde, i);
        if (bilde == null) {
            return;
        }
        var q = (d["b"] as Array)[v.bilde] as Dictionary;
        var side = d["rute"] as Number;
        var p = q["p"] as Number;
        var kol = q["kol"] as Number;
        var o = v.punkt((i % kol) * side * 1000.0 / p, (i / kol) * side * 1000.0 / p);
        var m = 100.0 * v.skala / p * (side + 1.0) / side; // en halv prikk større på hver side, så det ikke blir sprekker mellom rutene
        var c = (m * Math.cos(v.vinkel)).toFloat();
        var s = (m * Math.sin(v.vinkel)).toFloat();
        var t = new Graphics.AffineTransform();
        t.setMatrix([c, s, o[0] - 0.5 * (c + s), -s, c, o[1] - 0.5 * (c - s)] as [Float, Float, Float, Float, Float, Float]);
        var r = _rute; // klokka kan ikke dreie et bilde med fargetabell, så ruten går innom et lite lerret
        if (r == null || r.getWidth() != side) {
            r = Graphics.createBufferedBitmap({:width => side, :height => side}).get() as Graphics.BufferedBitmap;
            _rute = r;
        }
        r.getDc().drawBitmap(0, 0, bilde);
        ((_lerret as Graphics.BufferedBitmap).getDc()).drawBitmap2(0, 0, r, {:transform => t, :filterMode => _app.amoled ? Graphics.FILTER_MODE_BILINEAR : Graphics.FILTER_MODE_POINT});
    }

    function tegn(dc as Graphics.Dc) as Void {
        if (_lerret != null) {
            dc.drawBitmap(0, 0, _lerret as Graphics.BufferedBitmap);
        }
    }

    //! Nummeret der det dekker minst: ikke oppå en annen ring, streken eller et annet nummer
    private function plasser(v as Utsnitt, i as Number) as Array<Number> {
        var p = _app.pakke as Pakke;
        var b = v.skjerm;
        var hele = _app.visning == V_HELE || _app.skjerm == S_HER && _app.herErHele;
        var s = Skrift.nummer(b, hele);
        var dc = (_lerret as Graphics.BufferedBitmap).getDc();
        var w = dc.getTextWidthInPixels(p.rekke ? i.toString() : p.kode[i].toString(), Skrift.font(s, true)) / 2.0;
        var h = s * 0.4;
        var ring = Skrift.ring(b, v.skala);
        var c = v.punkt(p.x[i] * 10.0, p.y[i] * 10.0);
        var n = p.slag.size();
        var punkter = [] as Array<Array<Float>>;
        for (var k = 0; k < n; k++) {
            punkter.add(v.punkt(p.x[k] * 10.0, p.y[k] * 10.0));
        }
        var best = 1000000.0;
        var svar = [0, 0] as Array<Number>;
        var steg = n > 20 ? 2 : 1;
        for (var k = 0; k < 16; k += steg) {
            var a = -Math.PI / 4 + k * Math.PI / 8;
            var ux = Math.cos(a).toFloat();
            var uy = Math.sin(a).toFloat();
            var r = ring + s * 0.12 + Visning.minst(w / (ux.abs() + 0.000001), h / (uy.abs() + 0.000001));
            var x = c[0] + ux * r;
            var y = c[1] + uy * r;
            var pris = (k < 8 ? k : 16 - k) * 0.1;
            if (y - h < b * 0.125 || y + h > b * 0.875 || (x - b / 2.0).abs() + w > Skrift.smalest(b, y - h, y + h) / 2.0) {
                pris += 20.0;
            }
            for (var j = 0; j < n && pris < best; j++) {
                var dx = (punkter[j][0] - x).abs() - w;
                var dy = (punkter[j][1] - y).abs() - h;
                dx = dx > 0.0 ? dx : 0.0;
                dy = dy > 0.0 ? dy : 0.0;
                if (dx * dx + dy * dy < ring * ring) {
                    pris += 6.0;
                }
                var t = tall[j];
                if (t != null && (t[0] - x).abs() < 2 * w && (t[1] - y).abs() < 2 * h) {
                    pris += 10.0;
                }
                if (p.rekke && j > 0 && (hele || j == i || j == i + 1)) { // streken: ligger den nærmere midten enn hjørnet av nummeret?
                    var ex = punkter[j][0] - punkter[j - 1][0];
                    var ey = punkter[j][1] - punkter[j - 1][1];
                    var l2 = ex * ex + ey * ey;
                    var f = l2 > 0.0 ? ((x - punkter[j - 1][0]) * ex + (y - punkter[j - 1][1]) * ey) / l2 : 0.0;
                    if (f > 0.0 && f < 1.0) {
                        var gx = (punkter[j - 1][0] + f * ex - x).abs();
                        var gy = (punkter[j - 1][1] + f * ey - y).abs();
                        if (gx < w && gy < h) {
                            pris += 4.0;
                        }
                    }
                }
            }
            if (pris < best) {
                best = pris;
                svar = [x.toNumber(), y.toNumber()] as Array<Number>;
            }
        }
        return svar;
    }
}
