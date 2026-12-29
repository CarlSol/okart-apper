import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

const STREKER = 160; // så mange tall, fire for hver bit, regnes ut om gangen når strekene skal tegnes
const MEST_NAERE = 30; // så mange biter av streken ser vi etter når et nummer skal plasseres. Er det flere, er det trangt uansett

// Kartet bak løypa. Det tegnes én gang for hvert utsnitt i et lerret like stort som skjermen, med noen ruter om gangen: da trengs det bare plass til skjermen og én rute, og appen svarer mens kartet tegnes.
// Når løperen flytter på kartet, er det to lerreter: det gamle står på skjermen, flyttet eller forstørret, til det nye er ferdig. Da svarer kartet med en gang, og skjermen blir aldri svart.
class Kart {
    var tall as Array<Array<Number>?> = [] as Array<Array<Number>?>; // midten av nummeret ved hver post, eller null når det ikke er plassert ennå
    private var _app as Klokke;
    private var _lerret as Graphics.BufferedBitmap? = null; // det skjermen viser
    private var _bak as Graphics.BufferedBitmap? = null; // det neste. Bare mens løperen flytter på kartet eller følger veien tilbake
    private var _paa as Graphics.BufferedBitmap? = null; // det av dem rutene tegnes på nå
    private var _trangt as Boolean = false; // klokka har ikke plass til to
    private var _rute as Graphics.BufferedBitmap? = null;
    private var _v as Utsnitt? = null; // det vi tegner
    private var _vist as Utsnitt? = null; // det som er på _lerret
    private var _klart as Boolean = false; // og alle rutene er med
    private var _helt as Boolean = false; // alle rutene i _v er tegnet
    private var _sist as Number = -1; // skjermen vi tegnet for sist
    private var _biter as Array<Float> = [] as Array<Float>; // strekene i oversikten: [x0, y0, x1, y1, …]
    private var _biterFra as Array<Number> = [] as Array<Number>; // plass i: der streken fram til post i slutter
    private var _biterI as Utsnitt? = null; // utsnittet de gjelder
    private var _punkter as Array<Array<Float>> = [] as Array<Array<Float>>; // midten av alle postene i _v
    private var _nye as Array<Float> = [] as Array<Float>; // de samme for det vi tegner nå
    private var _nyeFra as Array<Number> = [] as Array<Number>;
    private var _ko as Array<Number> = [] as Array<Number>; // ruter som ikke er tegnet ennå
    private var _nr as Number = 0; // neste post som skal få nummer
    private var _timer as Timer.Timer = new Timer.Timer();
    private var _gaar as Boolean = false;

    function initialize(app as Klokke) {
        _app = app;
    }

    //! En annen løype
    function tom() as Void {
        _timer.stop();
        _gaar = false;
        _v = null;
        _vist = null;
        _lerret = null; // bildelageret er lite, så det gamle kartet slippes før det nye tegnes
        _bak = null;
        _paa = null;
        _biterI = null;
        _ko = [] as Array<Number>;
        tall = [] as Array<Array<Number>?>;
    }

    //! Begynner på utsnittet skjermen skal vise, hvis det ikke alt er tegnet
    function klargjor() as Void {
        var v = _app.utsnitt();
        if (v == null || v.likt(_v)) {
            return;
        }
        var foer = _v;
        _v = v;
        var u = _vist;
        var s = _app.skjerm;
        var l = u != null && (s == S_SE || s == S_VEI && _sist == S_VEI) ? bakerst(v.skjerm) : null;
        _sist = s;
        if (l == null) {
            u = null;
            l = _lerret;
            if (l == null) {
                l = lerret(v.skjerm);
                _lerret = l;
            }
            _vist = v;
            _klart = false;
            _bak = null;
            _biterI = null;
        }
        _helt = false;
        _paa = l;
        var dc = l.getDc();
        var bak = v.bilde < 0 ? Graphics.COLOR_WHITE : farge(1); // steder uten kart er svarte, aldri grå. Grått er bart fjell
        dc.setColor(bak, bak);
        dc.clear();
        _ko = [] as Array<Number>;
        var m = v.skjerm / 2.0;
        var n = (_app.pakke as Pakke).slag.size();
        var gamle = tall;
        tall = new [n] as Array<Array<Number>?>;
        if (u != null && u.skala == v.skala && u.vinkel == v.vinkel) { // bare flyttet: ta med det som alt er tegnet
            var o = v.punkt(u.x, u.y);
            var sx = Math.round(o[0] - m).toNumber();
            var sy = Math.round(o[1] - m).toNumber();
            if (foer != null && foer.skala == v.skala) { // numrene står der de sto på kartet til de er plassert på nytt
                var p = v.punkt(foer.x, foer.y);
                for (var i = 0; i < n && i < gamle.size(); i++) {
                    var t = gamle[i];
                    tall[i] = t == null ? null : [t[0] + (p[0] - m).toNumber(), t[1] + (p[1] - m).toNumber()] as Array<Number>;
                }
            }
            if (_klart && u.bilde == v.bilde && (o[0] - m - sx).abs() < 0.1 && (o[1] - m - sy).abs() < 0.1) {
                dc.drawBitmap(sx, sy, _lerret as Graphics.BufferedBitmap);
            } else {
                u = null;
            }
        } else {
            u = null;
        }
        if (v.bilde >= 0) {
            var alle = Visning.synlige(_app.d as Dictionary, v);
            for (var i = 0; i < alle.size(); i++) {
                if (_app.har[v.bilde][alle[i]] == 1 && (u == null || !Visning.inni(_app.d as Dictionary, u, alle[i]))) {
                    _ko.add(alle[i]);
                }
            }
            Prove.si("kart " + _ko.size() + " ruter");
        }
        _nr = 0;
        _nye = [] as Array<Float>;
        _nyeFra = [0] as Array<Number>;
        _punkter = [] as Array<Array<Float>>;
        neste();
    }

    private function lerret(side as Number) as Graphics.BufferedBitmap {
        return Graphics.createBufferedBitmap({:width => side, :height => side}).get() as Graphics.BufferedBitmap; // så lenge vi holder i selve bildet, tar ikke klokka det tilbake
    }

    //! Det andre lerretet, eller null når klokka ikke har plass. Da blir kartet svart et øyeblikk hver gang det flyttes
    private function bakerst(side as Number) as Graphics.BufferedBitmap? {
        if (_bak == null && !_trangt) {
            try {
                _bak = lerret(side);
            } catch (e) {
                _trangt = true;
            }
        }
        return _bak;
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

    //! Er det streker som ikke er regnet ut?
    private function streketIgjen() as Boolean {
        return !_app.fri() && _nyeFra.size() < tall.size();
    }

    private function neste() as Void {
        if (!_gaar && (streketIgjen() || _ko.size() > 0 || _nr < tall.size())) {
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
        if (_punkter.size() < tall.size()) {
            var p = _app.pakke as Pakke;
            for (var i = 0; i < tall.size(); i++) {
                _punkter.add(v.punkt(p.x[i] * 10.0, p.y[i] * 10.0));
            }
        }
        if (streketIgjen()) {
            flere(v);
            if (!streketIgjen() && _paa == _lerret) {
                byttStreker();
                WatchUi.requestUpdate();
            }
            neste();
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
        }
        if (_ko.size() == 0 && !_helt) {
            _helt = true;
            _klart = true;
            if (_paa == _bak) { // det nye kartet er ferdig
                _bak = _lerret;
                _lerret = _paa;
                _vist = v;
                byttStreker();
            }
            WatchUi.requestUpdate();
        } else if (_nr < tall.size()) {
            var mange = tall.size() > 20 || (_app.pakke as Pakke).knekker ? 1 : 3; // med mange poster eller knekte streker er det mer å se etter for hvert nummer
            for (var n = 0; n < mange && _nr < tall.size(); _nr++) {
                if (_app.visesNummer(_nr, v)) {
                    tall[_nr] = plasser(v, _nr);
                    if (Prove.dobbelt()) {
                        tall[_nr] = plasser(v, _nr);
                    }
                    n++;
                } else {
                    tall[_nr] = null;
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
        ((_paa as Graphics.BufferedBitmap).getDc()).drawBitmap2(0, 0, r, {:transform => t, :filterMode => _app.amoled ? Graphics.FILTER_MODE_BILINEAR : Graphics.FILTER_MODE_POINT});
    }

    //! Tegner kartet, og svarer med det utsnittet løypa skal tegnes i oppå det
    function tegn(dc as Graphics.Dc, v as Utsnitt) as Utsnitt {
        var l = _lerret;
        var u = _vist;
        if (l == null || u == null) {
            return v;
        }
        if (v.likt(u) || _app.skjerm != S_SE) { // på veien tilbake blir det gamle utsnittet stående til det nye er klart
            dc.drawBitmap(0, 0, l);
            return u;
        }
        var bak = v.bilde < 0 ? Graphics.COLOR_WHITE : farge(1);
        dc.setColor(bak, bak);
        dc.clear();
        var f = v.skala / u.skala;
        var o = v.punkt(u.x, u.y);
        var m = v.skjerm / 2.0;
        if (f == 1.0) {
            dc.drawBitmap(Math.round(o[0] - m).toNumber(), Math.round(o[1] - m).toNumber(), l);
        } else {
            var t = new Graphics.AffineTransform();
            t.setMatrix([f, 0.0, o[0] - m * f, 0.0, f, o[1] - m * f] as [Float, Float, Float, Float, Float, Float]);
            dc.drawBitmap2(0, 0, l, {:transform => t, :filterMode => Graphics.FILTER_MODE_POINT});
        }
        return v;
    }

    //! Strekene i oversikten, uten den fram til post naa. De regnes ut litt om gangen i litt(), så de kan komme et øyeblikk etter ringene
    function streker(d as Graphics.Dc, v as Utsnitt, naa as Number, strek as Float, farge as Number) as Void {
        var u = _biterI;
        if (u == null) {
            return;
        }
        var q = _biter;
        if (!v.likt(u)) { // løperen flytter på kartet, og det nye er ikke ferdig: flytt strekene sammen med det gamle
            var o = u.flyttet(v, 0.0, 0.0);
            var x = u.flyttet(v, 1000.0, 0.0);
            var y = u.flyttet(v, 0.0, 1000.0);
            var a = (x[0] - o[0]) / 1000.0;
            var b = (x[1] - o[1]) / 1000.0;
            var c = (y[0] - o[0]) / 1000.0;
            var e = (y[1] - o[1]) / 1000.0;
            var m = u.skjerm / 2.0;
            var ny = new [q.size()] as Array<Float>;
            for (var j = 0; j < q.size(); j += 2) {
                var dx = q[j] - m;
                var dy = q[j + 1] - m;
                ny[j] = o[0] + dx * a + dy * c;
                ny[j + 1] = o[1] + dx * b + dy * e;
            }
            q = ny;
        }
        var med = naa > 0 && naa < _biterFra.size();
        tegnBiter(d, q, med ? _biterFra[naa - 1] : 0, med ? _biterFra[naa] : 0, strek, strek, farge);
    }

    //! De neste strekene, noen få om gangen. Løypa kan ha 60 poster og 200 knekkpunkter, og det er for mye i ett drag på Forerunner 255
    private function flere(v as Utsnitt) as Void {
        var p = _app.pakke as Pakke;
        var r = Skrift.ring(v.skjerm, v.skala);
        var foer = _nye.size();
        while (_nyeFra.size() < p.slag.size() && _nye.size() - foer < STREKER) {
            var i = _nyeFra.size();
            var fra = _punkter[i - 1];
            var til = _punkter[i];
            if (Prove.dobbelt()) {
                streken(v, p.knekk[i], fra, til, r, [] as Array<Float>);
            }
            streken(v, p.knekk[i], fra, til, r, _nye);
            _nyeFra.add(_nye.size());
        }
    }

    //! De nye strekene hører til kartet som står på skjermen nå
    private function byttStreker() as Void {
        _biter = _nye;
        _biterFra = _nyeFra;
        _biterI = _v;
    }

    //! Streken fram til en post, gjennom punktene der den knekker, lagt til i ut som [x0, y0, x1, y1, …]. Den slutter ved ringene, og er lik hele tiden, også når løperen er forbi knekken
    static function streken(v as Utsnitt, k as Array<Float>?, fra as Array<Float>, til as Array<Float>, r as Float, ut as Array<Float>) as Void {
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
    private static function kort(q as Array<Float>, a as Number, b as Number, r as Float) as Void {
        var dx = q[b] - q[a];
        var dy = q[b + 1] - q[a + 1];
        var langt = Math.sqrt(dx * dx + dy * dy).toFloat();
        var f = langt > r ? r / langt : (langt > 0.0 ? 1.0 : 0.0);
        q[a] += dx * f;
        q[a + 1] += dy * f;
    }

    //! Først en hvit kant under alle, så fargen. Bitene fra og med a og til b er ikke med. Pennen stilles bare to ganger: en løype kan ha 260 biter, og klokka stopper en app som bruker for lang tid på et bilde
    static function tegnBiter(d as Graphics.Dc, q as Array<Float>, a as Number, b as Number, w as Float, strek as Float, farge as Number) as Void {
        for (var i = 0; i < 2; i++) {
            d.setColor(i == 0 ? Graphics.COLOR_WHITE : farge, Graphics.COLOR_TRANSPARENT);
            d.setPenWidth((i == 0 ? w + strek * 0.9 : w) + 0.5);
            for (var j = 0; j < q.size(); j += 4) {
                if (j < a || j >= b) {
                    d.drawLine(q[j], q[j + 1], q[j + 2], q[j + 3]);
                }
            }
        }
    }

    //! Går streken gjennom et nummer med midten i (x, y)?
    private function dekker(x as Float, y as Float, w as Float, h as Float, q as Array<Float>) as Boolean {
        var ex = q[2] - q[0];
        var ey = q[3] - q[1];
        var l2 = ex * ex + ey * ey;
        var f = l2 > 0.0 ? ((x - q[0]) * ex + (y - q[1]) * ey) / l2 : 0.0;
        return f > 0.0 && f < 1.0 && (q[0] + f * ex - x).abs() < w && (q[1] + f * ey - y).abs() < h;
    }

    //! Nummeret der det dekker minst: ikke oppå en annen ring, streken eller et annet nummer
    private function plasser(v as Utsnitt, i as Number) as Array<Number> {
        var p = _app.pakke as Pakke;
        var b = v.skjerm;
        var hele = _app.alt();
        var s = Skrift.nummer(b, _app.smaatt(v));
        var dc = (_lerret as Graphics.BufferedBitmap).getDc();
        var w = dc.getTextWidthInPixels(_app.merket(i), Skrift.font(s, true)) / 2.0;
        var h = s * 0.4;
        var ring = Skrift.ring(b, v.skala);
        var c = v.punkt(p.x[i] * 10.0, p.y[i] * 10.0);
        var n = p.slag.size();
        var punkter = _punkter;
        // Bare det som er så nær at nummeret kan havne oppå det, er med videre. Forerunner 255 stopper en app etter 120 000 små utregninger, halvparten av de andre klokkene
        var langt = ring + s * 0.7 + 2.0 * w + 2.0 * h;
        var x0 = c[0] - langt;
        var x1 = c[0] + langt;
        var y0 = c[1] - langt;
        var y1 = c[1] + langt;
        var ringer = [] as Array<Number>;
        for (var k = 0; k < n; k++) {
            var q = punkter[k];
            if (q[0] > x0 && q[0] < x1 && q[1] > y0 && q[1] < y1) {
                ringer.add(k);
            }
        }
        var naere = [] as Array<Array<Float>>; // bitene av streken: [x0, y0, x1, y1]. De er alt regnet ut for dette utsnittet
        if (p.rekke && _biterFra.size() == n) {
            var til = hele || i + 1 >= n ? _biter.size() : _biterFra[i + 1];
            for (var m = hele || i == 0 ? 0 : _biterFra[i - 1]; m < til && naere.size() < MEST_NAERE; m += 4) {
                var ax = _biter[m];
                var bx = _biter[m + 2];
                if ((ax > x0 || bx > x0) && (ax < x1 || bx < x1)) {
                    var ay = _biter[m + 1];
                    var by = _biter[m + 3];
                    if ((ay > y0 || by > y0) && (ay < y1 || by < y1)) {
                        naere.add([ax, ay, bx, by] as Array<Float>);
                    }
                }
            }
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
            for (var o = 0; o < ringer.size() && pris < best; o++) {
                var j = ringer[o];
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
            }
            for (var j = 0; j < naere.size() && pris < best; j++) {
                pris += dekker(x, y, w, h, naere[j]) ? 4.0 : 0.0;
            }
            if (pris < best) {
                best = pris;
                svar = [x.toNumber(), y.toNumber()] as Array<Number>;
            }
        }
        return svar;
    }
}
