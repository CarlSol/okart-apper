import Toybox.Lang;

// Den korteste veien til start eller mål langs stiene på kartet. Formatet står i felles/pakke/format.md.
// Ingen skjerm, GPS eller lagring her, så det kan prøves på en PC uten Garmins program. Steder og avstander er meter, og alltid Float.
//
// Klokka stopper en app som regner for lenge om gangen. Derfor tar søket noen kryss om gangen (steg), og er ferdig etter noen få runder.

const STI_NAER = 12.0; // så nær en sti kan løperen være på den, for GPS-en bommer. Lenger unna må det være fritt bort til den
const STI_LANGT = 150.0; // lenger enn dette går klokka aldri rett fram til en sti
const STI_UENDELIG = 1000000.0;

//! Rutene det er trygt å gå rett over. Alt klokka ikke vet, er sperret
class Fare {
    private var _x as Float;
    private var _y as Float;
    private var _c as Float;
    private var _b as Number;
    private var _h as Number;
    private var _rad as Number;
    private var _r as Array<Number>;
    private var _bit as Array<Number>; // 1, 2, 4, 8 …

    function initialize(d as Dictionary) {
        _x = (d["x"] as Numeric).toFloat() / 10.0;
        _y = (d["y"] as Numeric).toFloat() / 10.0;
        _c = (d["c"] as Numeric).toFloat() / 10.0;
        _b = (d["b"] as Numeric).toNumber();
        _h = (d["h"] as Numeric).toNumber();
        _r = d["r"] as Array<Number>;
        _rad = (_b + 23) / 24;
        _bit = new [24] as Array<Number>;
        var v = 1;
        for (var i = 0; i < 24; i++) {
            _bit[i] = v;
            v *= 2;
        }
    }

    function sperret(x as Float, y as Float) as Boolean {
        var dx = x - _x;
        var dy = y - _y;
        if (dx < 0.0 || dy < 0.0) {
            return true;
        }
        var i = (dx / _c).toNumber();
        var j = (dy / _c).toNumber();
        return i >= _b || j >= _h || _r[j * _rad + i / 24] / _bit[i % 24] % 2 == 1;
    }

    //! Er hele streken fri? Ser hver tredjedel av en rute, og tar med begge endene
    function fri(ax as Float, ay as Float, bx as Float, by as Float) as Boolean {
        var n = (Regning.avstand(ax, ay, bx, by) * 3.0 / _c).toNumber() + 1;
        for (var i = 0; i <= n; i++) {
            if (sperret(ax + (bx - ax) * i / n, ay + (by - ay) * i / n)) {
                return false;
            }
        }
        return true;
    }
}

//! Der løperen kommer inn på stiene, eller går av
class Inn {
    var sti as Number = -1; // -1 til vi har funnet noe
    var langs as Float = 0.0; // meter fra begynnelsen av stien
    var x as Float = 0.0;
    var y as Float = 0.0;
    var bort as Float = STI_LANGT; // meter rett bort dit
    var fri as Boolean = true; // er det trygt å gå rett bort dit? Ellers kan det være et gjerde, vann eller en vei imellom
    var teller as Float = STI_LANGT; // så langt det teller når to stier sammenlignes: en det ikke er fritt til, må være mye nærmere

    function initialize() {
    }
}

class Sti {
    var ferdig as Boolean = false;
    var lengde as Float = -1.0; // meter fra løperen til stedet, eller -1 når det ikke finnes noen trygg vei
    private var _sti as Number = 0; // så mange stier er sett på
    private var _k as Array<Number>; // kryssene, i desimeter
    private var _e as Array<Array<Number>>; // stiene: [fra, til, x, y, x, y, …]
    private var _fare as Fare;
    private var _meter as Array<Float>; // hvor lang hver sti er
    private var _til as Array<Float>; // meter fra løperen til hvert kryss
    private var _gjennom as Array<Number>; // stien dit, eller -1 når det er den løperen begynner på
    private var _tatt as Array<Boolean>;
    private var _fra as Array<Float>; // [x, y] løperen
    private var _mot as Array<Float>; // og stedet
    private var _a as Inn; // her kommer løperen inn på stiene
    private var _z as Inn; // og her går hun av

    //! Er feltene med, og hele? Uten dem viser klokka bare luftlinja
    static function finnes(d as Dictionary) as Boolean {
        if (!ordbok(d["sti"]) || !ordbok(d["fare"])) {
            return false;
        }
        var s = d["sti"] as Dictionary;
        var f = d["fare"] as Dictionary;
        if (!liste(s["k"]) || !liste(s["e"]) || !liste(f["r"]) || !tall(f["b"]) || !tall(f["h"]) || !tall(f["c"]) || !tall(f["x"]) || !tall(f["y"])) {
            return false;
        }
        var r = f["r"] as Array<Number>;
        var b = f["b"] as Number;
        var h = f["h"] as Number;
        var c = f["c"] as Number;
        return c > 0 && r.size() == (b + 23) / 24 * h;
    }

    private static function ordbok(v as Object?) as Boolean {
        return v instanceof Dictionary;
    }

    private static function liste(v as Object?) as Boolean {
        return v instanceof Array;
    }

    private static function tall(v as Object?) as Boolean {
        return v instanceof Number;
    }

    function initialize(d as Dictionary, fx as Float, fy as Float, tx as Float, ty as Float) {
        var s = d["sti"] as Dictionary;
        _k = s["k"] as Array<Number>;
        _e = s["e"] as Array<Array<Number>>;
        _fare = new Fare(d["fare"] as Dictionary);
        _fra = [fx, fy] as Array<Float>;
        _mot = [tx, ty] as Array<Float>;
        var n = _k.size() / 2;
        _til = new [n] as Array<Float>;
        _gjennom = new [n] as Array<Number>;
        _tatt = new [n] as Array<Boolean>;
        for (var i = 0; i < n; i++) {
            _til[i] = STI_UENDELIG;
            _gjennom[i] = -1;
            _tatt[i] = false;
        }
        _meter = new [_e.size()] as Array<Float>;
        _a = new Inn();
        _z = new Inn();
    }

    //! Regner et stykke. Kall den til ferdig er sann: først stiene, 15 om gangen, så kryssene
    function steg() as Void {
        if (ferdig) {
            return;
        }
        if (_sti == _e.size()) {
            kryss(8);
            return;
        }
        for (var n = 0; n < 15 && _sti < _e.size(); n++) {
            _meter[_sti] = maal(_sti);
            inn(_a, _sti, _fra[0], _fra[1]);
            inn(_z, _sti, _mot[0], _mot[1]);
            _sti++;
        }
        if (_sti == _e.size()) {
            begynn();
        }
    }

    private function begynn() as Void {
        if (_a.sti < 0 || _z.sti < 0) {
            ferdig = true;
            return;
        }
        var e = _e[_a.sti];
        var bort = _a.bort;
        _til[e[0]] = bort + _a.langs;
        var andre = bort + _meter[_a.sti] - _a.langs;
        if (andre < _til[e[1]]) {
            _til[e[1]] = andre;
        }
    }

    // ---------- stiene som streker ----------
    private function punkter(i as Number) as Number {
        return _e[i].size() / 2 + 1;
    }

    //! Punkt nr på sti i: krysset den begynner i, punktene på veien, og krysset den slutter i. [x, y]
    private function px(i as Number, nr as Number) as Float {
        var e = _e[i];
        var v = nr == 0 ? _k[e[0] * 2] : (nr == punkter(i) - 1 ? _k[e[1] * 2] : e[nr * 2]);
        return v / 10.0;
    }

    private function py(i as Number, nr as Number) as Float {
        var e = _e[i];
        var v = nr == 0 ? _k[e[0] * 2 + 1] : (nr == punkter(i) - 1 ? _k[e[1] * 2 + 1] : e[nr * 2 + 1]);
        return v / 10.0;
    }

    private function maal(i as Number) as Float {
        var m = 0.0;
        for (var n = 1; n < punkter(i); n++) {
            m += Regning.avstand(px(i, n - 1), py(i, n - 1), px(i, n), py(i, n));
        }
        return m;
    }

    //! Er det et sted på sti i som er nærmere enn svar, og som det er trygt å gå rett bort til?
    private function inn(svar as Inn, i as Number, x as Float, y as Float) as Void {
        var m = 0.0;
        for (var n = 1; n < punkter(i); n++) {
            var ax = px(i, n - 1);
            var ay = py(i, n - 1);
            var bx = px(i, n);
            var by = py(i, n);
            var l = Regning.avstand(ax, ay, bx, by);
            var t = Strek.del(x, y, ax, ay, bx, by);
            var cx = ax + t * (bx - ax);
            var cy = ay + t * (by - ay);
            var d = Regning.avstand(x, y, cx, cy);
            if (d < svar.teller) {
                var fri = _fare.fri(x, y, cx, cy);
                var teller = fri ? d : d + STI_NAER;
                if (!fri && d > STI_NAER || teller >= svar.teller) {
                    m += l;
                    continue;
                }
                svar.fri = fri;
                svar.teller = teller;
                svar.sti = i;
                svar.langs = m + t * l;
                svar.x = cx;
                svar.y = cy;
                svar.bort = d;
            }
            m += l;
        }
    }

    // ---------- søket ----------
    private function kryss(antall as Number) as Void {
        for (var runde = 0; runde < antall && !ferdig; runde++) {
            var best = -1;
            for (var i = 0; i < _til.size(); i++) {
                if (!_tatt[i] && _til[i] < STI_UENDELIG && (best < 0 || _til[i] < _til[best])) {
                    best = i;
                }
            }
            if (best < 0) {
                slutt();
                return;
            }
            _tatt[best] = true;
            for (var i = 0; i < _e.size(); i++) {
                var e = _e[i];
                var andre = e[0] == best ? e[1] : (e[1] == best ? e[0] : -1);
                if (andre >= 0 && _til[best] + _meter[i] < _til[andre]) {
                    _til[andre] = _til[best] + _meter[i];
                    _gjennom[andre] = i;
                }
            }
        }
    }

    private function samme() as Float {
        var d = _a.langs - _z.langs;
        return _a.sti == _z.sti ? _a.bort + (d < 0.0 ? -d : d) : STI_UENDELIG;
    }

    private function slutt() as Void {
        ferdig = true;
        var i = _z.sti;
        var m = _til[_e[i][0]] + _z.langs;
        var n = _til[_e[i][1]] + _meter[i] - _z.langs;
        var best = m < n ? m : n;
        var s = samme();
        best = s < best ? s : best;
        if (best < STI_UENDELIG) {
            lengde = best + _z.bort;
        }
    }

    //! Er det fritt fra løperen bort til stien, og fra stien til stedet? Er det ikke det, må hun få vite det
    function fritt() as Boolean {
        return _a.fri && _z.fri;
    }

    //! Veien fra stedet til løperen, som [x, y, x, y, …]. Tom når det ikke finnes noen
    function vei() as Array<Float> {
        var ut = [] as Array<Float>;
        if (lengde < 0.0) {
            return ut;
        }
        if (_z.fri) { // aldri en strek over noe som er sperret
            legg(ut, _mot[0], _mot[1]);
        }
        var i = _z.sti;
        legg(ut, _z.x, _z.y);
        if (samme() + _z.bort <= lengde + 0.1) {
            del(ut, i, _z.langs, _a.langs);
        } else {
            var forst = _til[_e[i][0]] + _z.langs <= _til[_e[i][1]] + _meter[i] - _z.langs;
            del(ut, i, _z.langs, forst ? 0.0 : _meter[i]);
            var k = _e[i][forst ? 0 : 1];
            for (var n = 0; n < _til.size() && _gjennom[k] >= 0; n++) {
                var g = _gjennom[k];
                var fram = _e[g][0] == k;
                del(ut, g, fram ? 0.0 : _meter[g], fram ? _meter[g] : 0.0);
                k = _e[g][fram ? 1 : 0];
            }
            var a = _a.sti;
            del(ut, a, _e[a][0] == k ? 0.0 : _meter[a], _a.langs);
        }
        legg(ut, _a.x, _a.y);
        if (_a.fri) {
            legg(ut, _fra[0], _fra[1]);
        }
        return ut;
    }

    private function legg(ut as Array<Float>, x as Float, y as Float) as Void {
        ut.add(x);
        ut.add(y);
    }

    //! Punktene på sti i mellom to steder på den, begge i meter fra begynnelsen
    private function del(ut as Array<Float>, i as Number, fra as Float, til as Float) as Void {
        var n = punkter(i);
        var m = 0.0;
        var hvor = [0.0] as Array<Float>;
        for (var j = 1; j < n; j++) {
            m += Regning.avstand(px(i, j - 1), py(i, j - 1), px(i, j), py(i, j));
            hvor.add(m);
        }
        for (var j = 0; j < n; j++) {
            var nr = fra <= til ? j : n - 1 - j;
            if (fra <= til ? hvor[nr] >= fra && hvor[nr] <= til : hvor[nr] <= fra && hvor[nr] >= til) {
                legg(ut, px(i, nr), py(i, nr));
            }
        }
    }
}

//! Veien løperen følger, og hvor på den hun er
class Rute {
    var punkter as Array<Float>; // [x, y, x, y, …] fra stedet til der løperen begynte
    var igjen as Float = 0.0; // meter langs veien
    var borte as Float = 0.0; // meter fra veien
    private var _ved as Array<Float>; // meter fra stedet til hvert punkt
    private var _nr as Number = 1; // hun er mellom punkt nr - 1 og nr
    private var _x as Float = 0.0; // det nærmeste stedet på veien
    private var _y as Float = 0.0;

    function initialize(vei as Array<Float>) {
        punkter = vei;
        _ved = [0.0] as Array<Float>;
        for (var i = 1; i < vei.size() / 2; i++) {
            _ved.add(_ved[i - 1] + Regning.avstand(vei[2 * i - 2], vei[2 * i - 1], vei[2 * i], vei[2 * i + 1]));
        }
        naa(vei[vei.size() - 2], vei[vei.size() - 1]);
    }

    function naa(x as Float, y as Float) as Void {
        var p = punkter;
        borte = STI_UENDELIG;
        for (var i = 1; i < _ved.size(); i++) {
            var ax = p[2 * i - 2];
            var ay = p[2 * i - 1];
            var t = Strek.del(x, y, ax, ay, p[2 * i], p[2 * i + 1]);
            var cx = ax + t * (p[2 * i] - ax);
            var cy = ay + t * (p[2 * i + 1] - ay);
            var d = Regning.avstand(x, y, cx, cy);
            if (d < borte) {
                borte = d;
                igjen = _ved[i - 1] + t * (_ved[i] - _ved[i - 1]);
                _nr = i;
                _x = cx;
                _y = cy;
            }
        }
    }

    //! Stedet så mange meter fram på veien. Er løperen langt fra veien, peker pila inn på den først
    function sikte(meter as Float) as Array<Float> {
        var x = _x;
        var y = _y;
        var rest = meter - borte;
        for (var i = _nr - 1; i >= 0 && rest > 0.0; i--) {
            var ax = punkter[2 * i];
            var ay = punkter[2 * i + 1];
            var l = Regning.avstand(x, y, ax, ay);
            if (l > rest) {
                return [x + (ax - x) * rest / l, y + (ay - y) * rest / l] as Array<Float>;
            }
            rest -= l;
            x = ax;
            y = ay;
        }
        return [x, y] as Array<Float>;
    }
}
