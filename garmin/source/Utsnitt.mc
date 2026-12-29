import Toybox.Lang;
import Toybox.Math;

// Hvilken del av kartet skjermen viser. De samme reglene som siden bruker når den velger hvilke ruter klokka får med seg.
// Steder i pakken er desimeter, og y går nedover. Skjermen er rund.

const FYLL = 0.74; // strekket med 30 meter luft i hver ende fyller så mye av høyden
const LUFT = 60.0;
const NAERMEST = 1.6; // skjermpunkter per meter på det meste. På et kort strekk er det mer hjelp i å se rundt seg enn i tykkere streker
const RUNDT = 150.0; // så mange meter fra løypa er det alltid kart

// «Se på kartet»
const STORST = 3.0; // skjermpunkter per meter på det meste, omtrent som et kart i 1:4000. Kartet på klokka har 0,75, så større gir bare større prikker
const TRINN = 1.5; // så mye større eller mindre for hvert trykk
const SKRITT = 0.35; // så stor del av skjermen kartet flyttes for hvert trykk
const UTENFOR = 1000.0; // midten kan flyttes så mange desimeter utenfor løypa. Lenger ute er det ikke noe kart

class Utsnitt {
    var x as Float; // midten av skjermen, i desimeter
    var y as Float;
    var vinkel as Float; // fra nord til det som peker rett opp på skjermen, med klokka
    var skala as Float; // skjermpunkter per meter
    var bilde as Number; // nummeret i loype["b"], eller -1 når det ikke er noe kart
    var skjerm as Number;
    private var _co as Float;
    private var _si as Float;

    function initialize(px as Float, py as Float, v as Float, s as Float, nr as Number, bredde as Number) {
        x = px;
        y = py;
        vinkel = v;
        skala = s;
        bilde = nr;
        skjerm = bredde;
        _co = Math.cos(v).toFloat();
        _si = Math.sin(v).toFloat();
    }

    //! Fra midten til kanten av skjermen, i meter
    function radius() as Float {
        return skjerm / 2.0 / skala;
    }

    //! Fra desimeter i pakken til punkt på skjermen
    function punkt(px as Numeric, py as Numeric) as Array<Float> {
        var dx = (px - x) / 10.0 * skala;
        var dy = (py - y) / 10.0 * skala;
        var m = skjerm / 2.0;
        return [(m + dx * _co + dy * _si).toFloat(), (m - dx * _si + dy * _co).toFloat()] as Array<Float>;
    }

    //! Punktene [x, y, …] i meter som punkter på skjermen, lagt til i ut. Uten en ny liste for hvert punkt, for en løype kan ha 200
    function linjen(k as Array<Float>, ut as Array<Float>) as Void {
        var m = skjerm / 2.0;
        var c = _co * skala;
        var s = _si * skala;
        var x0 = x / 10.0;
        var y0 = y / 10.0;
        for (var j = 0; j < k.size(); j += 2) {
            var dx = k[j] - x0;
            var dy = k[j + 1] - y0;
            ut.add(m + dx * c + dy * s);
            ut.add(m - dx * s + dy * c);
        }
    }

    //! Fra skjermpunkter regnet fra midten til desimeter i pakken: det motsatte av punkt()
    function sted(sx as Numeric, sy as Numeric) as Array<Float> {
        return [(x + (sx * _co - sy * _si) / skala * 10.0).toFloat(), (y + (sx * _si + sy * _co) / skala * 10.0).toFloat()] as Array<Float>;
    }

    //! Der (sx, sy) i dette utsnittet, regnet fra midten, står på skjermen i utsnittet v
    function flyttet(v as Utsnitt, sx as Float, sy as Float) as Array<Float> {
        var s = sted(sx, sy);
        return v.punkt(s[0], s[1]);
    }

    function likt(u as Utsnitt?) as Boolean {
        return u != null && u.x == x && u.y == y && u.vinkel == vinkel && u.skala == skala && u.bilde == bilde;
    }
}

module Visning {
    //! Strekket fram til post i, med posten øverst
    function strekk(d as Dictionary, i as Number, skjerm as Number) as Utsnitt {
        var p = d["p"] as Array;
        var a = p[i - 1] as Array;
        var c = p[i] as Array;
        var dx = (c[2] - a[2]).toFloat();
        var dy = (c[3] - a[3]).toFloat();
        var langt = Math.sqrt(dx * dx + dy * dy).toFloat() / 10.0;
        var vinkel = langt < 1.0 ? 0.0 : Math.atan2(dx, -dy).toFloat();
        var k = Knekk.punkter(d, i);
        if (k != null) {
            return knekt(d, a, c, k, vinkel, skjerm);
        }
        var skala = minst(skjerm * FYLL / (langt + LUFT), NAERMEST);
        return new Utsnitt((a[2] + c[2]) / 2.0, (a[3] + c[3]) / 2.0, vinkel, skala, bilde(d, skala, 0.3), skjerm);
    }

    //! Når streken knekker, skal alle punktene synes. Tjeneren velger kartrutene etter det samme, se «Utsnittet» i felles/pakke/format.md
    function knekt(d as Dictionary, a as Array, c as Array, k as Array<Number>, vinkel as Float, skjerm as Number) as Utsnitt {
        var co = Math.cos(vinkel).toFloat();
        var si = Math.sin(vinkel).toFloat();
        var n = k.size() / 2 + 2;
        var u0 = 1000000.0;
        var v0 = 1000000.0;
        var u1 = -1000000.0;
        var v1 = -1000000.0;
        var px = new [n] as Array<Float>;
        var py = new [n] as Array<Float>;
        for (var j = 0; j < n; j++) { // dreid, så strekket peker rett opp
            var x = (j == 0 ? a[2] : (j == n - 1 ? c[2] : k[2 * j - 1])).toFloat();
            var y = (j == 0 ? a[3] : (j == n - 1 ? c[3] : k[2 * j])).toFloat();
            px[j] = x * co + y * si;
            py[j] = y * co - x * si;
            u0 = minst(u0, px[j]);
            v0 = minst(v0, py[j]);
            u1 = -minst(-u1, -px[j]);
            v1 = -minst(-v1, -py[j]);
        }
        var u = (u0 + u1) / 2.0;
        var v = (v0 + v1) / 2.0;
        var bort = 0.0;
        for (var j = 0; j < n; j++) {
            bort = -minst(-bort, -Regning.avstand(u, v, px[j], py[j]));
        }
        var skala = minst(minst(skjerm * FYLL / ((v1 - v0) / 10.0 + LUFT), skjerm * 0.88 / ((u1 - u0) / 10.0 + LUFT)), minst(skjerm * 0.88 / (2.0 * bort / 10.0 + LUFT), NAERMEST)).toFloat(); // det siste: skjermen er rund
        return new Utsnitt(u * co - v * si, u * si + v * co, vinkel, skala, bilde(d, skala, 0.3), skjerm);
    }

    //! Alle postene, og punktene der streken knekker: [[-, -, x, y], …]
    function steder(d as Dictionary) as Array<Array<Numeric>> {
        var ut = [] as Array<Array<Numeric>>;
        var p = d["p"] as Array<Array>;
        for (var i = 0; i < p.size(); i++) {
            ut.add([0, 0, p[i][2], p[i][3]] as Array<Numeric>);
        }
        var k = d["k"] as Array<Array<Number>>?;
        for (var i = 0; k != null && i < k.size(); i++) {
            for (var j = 1; j < k[i].size(); j += 2) {
                ut.add([0, 0, k[i][j], k[i][j + 1]] as Array<Numeric>);
            }
        }
        return ut;
    }

    //! Post i med det som er rundt den. Strekket peker fortsatt rett opp
    function posten(d as Dictionary, i as Number, skjerm as Number) as Utsnitt {
        var v = strekk(d, i, skjerm);
        var q = (d["p"] as Array)[i] as Array;
        return rundt(d, v, q[2].toFloat(), q[3].toFloat());
    }

    //! Som v, men så stort at alt som synes rundt (x, y), er innenfor der det er kart
    function rundt(d as Dictionary, v as Utsnitt, x as Float, y as Float) as Utsnitt {
        var trengs = v.skjerm / 2.0 / RUNDT;
        var skala = v.skala > trengs ? v.skala : trengs.toFloat();
        return new Utsnitt(x, y, v.vinkel, skala, bilde(d, skala, 0.3), v.skjerm);
    }

    //! Den minste firkanten med alle postene i, i desimeter: [x0, y0, x1, y1]
    function boks(p as Array<Array<Numeric>>) as Array<Float> {
        var x0 = 1000000.0;
        var y0 = 1000000.0;
        var x1 = -1000000.0;
        var y1 = -1000000.0;
        for (var i = 0; i < p.size(); i++) {
            var x = p[i][2].toFloat();
            var y = p[i][3].toFloat();
            x0 = minst(x0, x);
            y0 = minst(y0, y);
            x1 = -minst(-x1, -x);
            y1 = -minst(-y1, -y);
        }
        return [x0, y0, x1, y1] as Array<Float>;
    }

    //! Hele løypa med nord opp
    function hele(d as Dictionary, skjerm as Number) as Utsnitt {
        var p = steder(d);
        var q = boks(p);
        var mx = (q[0] + q[2]) / 2.0;
        var my = (q[1] + q[3]) / 2.0;
        var r = 0.0;
        for (var i = 0; i < p.size(); i++) {
            var a = Regning.avstand(mx, my, p[i][2].toFloat(), p[i][3].toFloat()) / 10.0;
            if (a > r) {
                r = a;
            }
        }
        var skala = minst(minst(skjerm / 2.0 * 0.88 / (r + LUFT / 2.0), skjerm * FYLL / ((q[3] - q[1]) / 10.0 + LUFT)), NAERMEST);
        return new Utsnitt(mx, my, 0.0, skala, bilde(d, skala, 0.375), skjerm);
    }

    //! Det samme kartet, ett hakk større eller mindre. Aldri mindre enn hele løypa
    function zoom(d as Dictionary, v as Utsnitt, storre as Boolean) as Utsnitt {
        var ned = hele(d, v.skjerm).skala;
        var skala = storre ? v.skala * TRINN : v.skala / TRINN;
        if (skala > STORST * 0.9) {
            skala = STORST;
        } else if (skala < ned * 1.15) {
            skala = minst(ned, v.skala);
        }
        return new Utsnitt(v.x, v.y, v.vinkel, skala, bilde(d, skala, 0.3), v.skjerm);
    }

    //! Kartet flyttet, så det som var (sx, sy) punkter fra midten, kommer midt på. Midten holder seg ved løypa
    function flytt(d as Dictionary, v as Utsnitt, sx as Number, sy as Number) as Utsnitt {
        var q = boks(steder(d));
        var c = v.sted(sx, sy);
        return new Utsnitt(mellom(c[0], minst(v.x, q[0] - UTENFOR), -minst(-v.x, -q[2] - UTENFOR)), mellom(c[1], minst(v.y, q[1] - UTENFOR), -minst(-v.y, -q[3] - UTENFOR)), v.vinkel, v.skala, v.bilde, v.skjerm);
    }

    function mellom(a as Float, fra as Float, til as Float) as Float {
        return a < fra ? fra : (a > til ? til : a);
    }

    //! Rundt løperen på veien tilbake, med veien videre rett opp. Hun står litt under midten, for det er foran henne kartet trengs
    function veien(d as Dictionary, x as Float, y as Float, vinkel as Float, skjerm as Number) as Utsnitt {
        var skala = (skjerm / 2.0 / RUNDT).toFloat();
        var r = skjerm * 0.12 / skala * 10.0;
        return new Utsnitt(x + r * Math.sin(vinkel).toFloat(), y - r * Math.cos(vinkel).toFloat(), vinkel, skala, bilde(d, skala, 0.3), skjerm);
    }

    //! Alt innenfor en firkant i desimeter, med nord opp
    function rundtAlt(d as Dictionary, q as Array<Float>, skjerm as Number) as Utsnitt {
        var r = Regning.avstand(q[0], q[1], q[2], q[3]) / 20.0;
        var skala = minst(skjerm / 2.0 * 0.62 / (r + 10.0), NAERMEST); // så både løperen og stedet er godt innenfor stripene øverst og nederst
        return new Utsnitt((q[0] + q[2]) / 2.0, (q[1] + q[3]) / 2.0, 0.0, skala, bilde(d, skala, 0.375), skjerm);
    }

    function minst(a as Float, b as Float) as Float {
        return a < b ? a : b;
    }

    //! Oversikten når alt er smått, ellers det fine kartet
    function bilde(d as Dictionary, skala as Float, grense as Float) as Number {
        var n = (d["b"] as Array).size();
        return n == 0 ? -1 : (skala < grense ? 0 : n - 1);
    }

    //! Rutene som synes, og som finnes i pakken
    function synlige(d as Dictionary, v as Utsnitt) as Array<Number> {
        var ut = [] as Array<Number>;
        if (v.bilde < 0) {
            return ut;
        }
        var q = (d["b"] as Array)[v.bilde] as Dictionary;
        var m = (d["rute"] as Number) * 1000.0 / (q["p"] as Number); // desimeter langs en rute
        var r = v.radius() * 10.0;
        var kol = q["kol"] as Number;
        var l = q["l"] as Array;
        var k0 = innenfor((v.x - r) / m, kol);
        var k1 = innenfor((v.x + r) / m, kol);
        var r0 = innenfor((v.y - r) / m, q["rad"] as Number);
        var r1 = innenfor((v.y + r) / m, q["rad"] as Number);
        for (var j = r0; j <= r1; j++) {
            for (var k = k0; k <= k1; k++) {
                var i = j * kol + k;
                if (l[i] == 0) {
                    continue;
                }
                var dx = utenfor(k * m - v.x, m);
                var dy = utenfor(j * m - v.y, m);
                if (dx * dx + dy * dy <= r * r) {
                    ut.add(i);
                }
            }
        }
        return ut;
    }

    //! Syntes hele rute i i utsnittet v?
    function inni(d as Dictionary, v as Utsnitt, i as Number) as Boolean {
        var q = (d["b"] as Array)[v.bilde] as Dictionary;
        var m = (d["rute"] as Number) * 1000.0 / (q["p"] as Number);
        var kol = q["kol"] as Number;
        var dx = ((i % kol + 0.5) * m - v.x).abs() + m / 2.0;
        var dy = ((i / kol + 0.5) * m - v.y).abs() + m / 2.0;
        var r = v.radius() * 10.0;
        return dx * dx + dy * dy < r * r;
    }

    function innenfor(a as Float, antall as Number) as Number {
        var n = Math.floor(a).toNumber();
        return n < 0 ? 0 : (n >= antall ? antall - 1 : n);
    }

    //! Hvor langt 0 er fra strekningen som begynner i a og er m lang
    function utenfor(a as Float, m as Float) as Float {
        return a > 0.0 ? a : (a + m < 0.0 ? -(a + m) : 0.0);
    }
}
